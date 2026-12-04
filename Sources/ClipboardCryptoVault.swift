import Foundation
import CryptoKit
import Security

public enum ClipboardVaultError: Error, Equatable {
    case keyUnavailable
    case invalidEnvelope
    case authenticationFailed
    case unsafeFileName
}

/// Abstract symmetric key provider so unit tests never touch the user's real Login Keychain.
public protocol VaultKeyProviding: Sendable {
    func loadKey() -> SymmetricKey?
    func createAndStoreKey() -> SymmetricKey?
}

/// Hardware-bound file-backed key provider (AES-256-GCM wrapped with HKDF(IOPlatformUUID + user)).
/// Avoids macOS Login Keychain ACL password popups on every self-signed/ad-hoc app update while
/// keeping clipboard vault files encrypted at rest and tied to this physical Mac & user account.
public struct HardwareWrappedVaultKeyProvider: VaultKeyProviding, Sendable {
    private static let wrapMagic = Data([0x48, 0x4D, 0x4B, 0x31]) // "HMK1"
    public let keyFileURL: URL

    public init(baseDirectory: URL) {
        self.keyFileURL = baseDirectory.appendingPathComponent(".hm_vault.key")
    }

    private func wrappingKey() -> SymmetricKey {
        let deviceMaterial = HardwareDeviceID.current()
        let uidMaterial = "\(getuid()):\(NSUserName())"
        let ikm = SymmetricKey(data: Data("hypermac-vault-wrap-v1:\(deviceMaterial):\(uidMaterial)".utf8))
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: Data("com.opensource.hypermac.clipvault.wrap".utf8),
            info: Data("aes256-key-wrap".utf8),
            outputByteCount: 32
        )
    }

    public func loadKey() -> SymmetricKey? {
        guard let blob = try? Data(contentsOf: keyFileURL),
              blob.count > Self.wrapMagic.count + 28,
              blob.prefix(Self.wrapMagic.count) == Self.wrapMagic else {
            return nil
        }
        let payload = blob.dropFirst(Self.wrapMagic.count)
        guard let box = try? AES.GCM.SealedBox(combined: payload),
              let raw = try? AES.GCM.open(box, using: wrappingKey(), authenticating: Data("vault:master_key".utf8)),
              raw.count == 32 else {
            return nil
        }
        return SymmetricKey(data: raw)
    }

    public func createAndStoreKey() -> SymmetricKey? {
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        guard let sealed = try? AES.GCM.seal(raw, using: wrappingKey(), authenticating: Data("vault:master_key".utf8)),
              let combined = sealed.combined else {
            return nil
        }
        var out = Data(capacity: Self.wrapMagic.count + combined.count)
        out.append(Self.wrapMagic)
        out.append(combined)
        let fm = FileManager.default
        try? fm.createDirectory(at: keyFileURL.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        do {
            try out.write(to: keyFileURL, options: .atomic)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyFileURL.path)
            return key
        } catch {
            return nil
        }
    }
}

public struct KeychainVaultKeyProvider: VaultKeyProviding, Sendable {
    public let service: String
    public let account: String

    public init(
        service: String = "com.opensource.hypermac.clipvault.v2",
        account: String = "master_aes256_key"
    ) {
        self.service = service
        self.account = account
    }

    public func loadKey() -> SymmetricKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data, data.count == 32 else { return nil }
        return SymmetricKey(data: data)
    }

    public func createAndStoreKey() -> SymmetricKey? {
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        let attrs: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: raw,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        let status = SecItemAdd(attrs as CFDictionary, nil)
        return status == errSecSuccess ? key : loadKey()
    }
}

/// Bounded 64 MiB LRU cache for decrypted full-resolution clipboard images (prevents RAM bloat).
public final class BoundedImageMemoryCache: @unchecked Sendable {
    private let lock = NSLock()
    private let maxBytes: Int
    private var entries: [String: Data] = [:]
    private var lruOrder: [String] = []
    private var currentBytes: Int = 0

    public init(maxBytes: Int = 64 * 1024 * 1024) {
        self.maxBytes = maxBytes
    }

    public var totalBytes: Int {
        lock.lock(); defer { lock.unlock() }
        return currentBytes
    }

    public func data(for key: String) -> Data? {
        lock.lock(); defer { lock.unlock() }
        guard let d = entries[key] else { return nil }
        if let idx = lruOrder.firstIndex(of: key) {
            lruOrder.remove(at: idx)
            lruOrder.append(key)
        }
        return d
    }

    public func insert(_ data: Data, for key: String) {
        guard data.count <= maxBytes else { return }
        lock.lock(); defer { lock.unlock() }
        if let old = entries.removeValue(forKey: key) {
            currentBytes -= old.count
            lruOrder.removeAll { $0 == key }
        }
        while currentBytes + data.count > maxBytes, let oldest = lruOrder.first {
            lruOrder.removeFirst()
            if let evicted = entries.removeValue(forKey: oldest) {
                currentBytes -= evicted.count
            }
        }
        entries[key] = data
        lruOrder.append(key)
        currentBytes += data.count
    }

    public func remove(for key: String) {
        lock.lock(); defer { lock.unlock() }
        if let old = entries.removeValue(forKey: key) {
            currentBytes -= old.count
            lruOrder.removeAll { $0 == key }
        }
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll()
        lruOrder.removeAll()
        currentBytes = 0
    }
}

/// Clean-room AES-256-GCM authenticated vault for Clipboard history & full-res images.
public final class ClipboardCryptoVault: @unchecked Sendable {
    private static let magic = Data([0x48, 0x4D, 0x56, 0x32]) // "HMV2"

    public let baseDirectory: URL
    public let vaultIndexURL: URL
    public let legacyIndexURL: URL
    public let imagesDirectory: URL
    public let imageCache: BoundedImageMemoryCache

    private let keyProvider: any VaultKeyProviding
    private let ioQueue = DispatchQueue(label: "com.opensource.hypermac.vault.io", qos: .utility)
    private let keyLock = NSLock()
    private var cachedKey: SymmetricKey?

    public init(
        baseDirectory: URL,
        keyProvider: (any VaultKeyProviding)? = nil,
        memoryCacheBudgetBytes: Int = 64 * 1024 * 1024
    ) {
        self.baseDirectory = baseDirectory
        self.vaultIndexURL = baseDirectory.appendingPathComponent("clipboard_vault.bin")
        self.legacyIndexURL = baseDirectory.appendingPathComponent("clipboard.json")
        self.imagesDirectory = baseDirectory.appendingPathComponent("ClipboardImages", isDirectory: true)
        self.keyProvider = keyProvider ?? HardwareWrappedVaultKeyProvider(baseDirectory: baseDirectory)
        self.imageCache = BoundedImageMemoryCache(maxBytes: memoryCacheBudgetBytes)

        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    /// Rejects path traversal or directory separators in image file names.
    public static func isSafeFileName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 128 else { return false }
        guard !name.contains("/"), !name.contains("\\"), !name.contains("\0"), !name.contains("..") else {
            return false
        }
        return name != "."
    }

    private func resolveKey(allowCreate: Bool) throws -> SymmetricKey {
        keyLock.lock()
        defer { keyLock.unlock() }
        if let k = cachedKey { return k }
        if let existing = keyProvider.loadKey() {
            cachedKey = existing
            return existing
        }
        // Fail-closed: never invent a replacement key if an encrypted vault already exists on disk!
        if !allowCreate || FileManager.default.fileExists(atPath: vaultIndexURL.path) {
            throw ClipboardVaultError.keyUnavailable
        }
        guard let created = keyProvider.createAndStoreKey() else {
            throw ClipboardVaultError.keyUnavailable
        }
        cachedKey = created
        return created
    }

    public func seal(_ plaintext: Data, context: String, allowCreateKey: Bool = true) throws -> Data {
        let key = try resolveKey(allowCreate: allowCreateKey)
        let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: Data(context.utf8))
        guard let combined = sealed.combined else { throw ClipboardVaultError.invalidEnvelope }
        var out = Data(capacity: Self.magic.count + combined.count)
        out.append(Self.magic)
        out.append(combined)
        return out
    }

    public func open(_ ciphertext: Data, context: String) throws -> Data {
        guard ciphertext.count > Self.magic.count + 28,
              ciphertext.prefix(Self.magic.count) == Self.magic else {
            throw ClipboardVaultError.invalidEnvelope
        }
        let key = try resolveKey(allowCreate: false)
        let payload = ciphertext.dropFirst(Self.magic.count)
        do {
            let box = try AES.GCM.SealedBox(combined: payload)
            return try AES.GCM.open(box, using: key, authenticating: Data(context.utf8))
        } catch {
            throw ClipboardVaultError.authenticationFailed
        }
    }

    // MARK: - Index Persistence (Encrypted + Safe Legacy Migration)

    public func saveIndexAsync(_ items: [ClipItem]) {
        ioQueue.async { [self] in
            try? self.saveIndexSync(items)
        }
    }

    public func saveIndexSync(_ items: [ClipItem]) throws {
        let json = try JSONEncoder().encode(items)
        let encrypted = try seal(json, context: "index:clipboard_vault.bin", allowCreateKey: true)
        try encrypted.write(to: vaultIndexURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: vaultIndexURL.path)
    }

    public func loadIndexSync() throws -> [ClipItem] {
        let fm = FileManager.default
        if fm.fileExists(atPath: vaultIndexURL.path) {
            let blob = try Data(contentsOf: vaultIndexURL)
            let plain = try open(blob, context: "index:clipboard_vault.bin")
            return try JSONDecoder().decode([ClipItem].self, from: plain)
        }

        // Safe verified migration from legacy plaintext clipboard.json -> encrypted vault
        guard fm.fileExists(atPath: legacyIndexURL.path) else { return [] }
        let legacyData = try Data(contentsOf: legacyIndexURL)
        var items = try JSONDecoder().decode([ClipItem].self, from: legacyData)

        var legacyImagesToRemove: [URL] = []
        for i in 0..<items.count where items[i].type == .image {
            let oldName = items[i].imageFileName ?? "\(items[i].id.uuidString).png"
            let encName = "\(items[i].id.uuidString).enc"
            if Self.isSafeFileName(oldName) {
                let oldURL = imagesDirectory.appendingPathComponent(oldName)
                if fm.fileExists(atPath: oldURL.path), let rawImg = try? Data(contentsOf: oldURL) {
                    try saveImageSync(rawImg, fileName: encName)
                    items[i].imageFileName = encName
                    if oldName != encName { legacyImagesToRemove.append(oldURL) }
                } else if let inline = items[i].imageData {
                    try saveImageSync(inline, fileName: encName)
                    items[i].imageFileName = encName
                }
            }
        }

        // Write & verify encrypted vault BEFORE deleting legacy plaintext!
        try saveIndexSync(items)
        let verifyBlob = try Data(contentsOf: vaultIndexURL)
        _ = try open(verifyBlob, context: "index:clipboard_vault.bin")

        try? fm.removeItem(at: legacyIndexURL)
        for u in legacyImagesToRemove { try? fm.removeItem(at: u) }
        return items
    }

    // MARK: - Encrypted Image Files (Per-File AAD + 64 MiB LRU RAM Cache)

    public func saveImageSync(_ rawData: Data, fileName: String) throws {
        guard Self.isSafeFileName(fileName) else { throw ClipboardVaultError.unsafeFileName }
        let encrypted = try seal(rawData, context: "image:\(fileName)", allowCreateKey: true)
        let url = imagesDirectory.appendingPathComponent(fileName)
        try encrypted.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        imageCache.insert(rawData, for: fileName)
    }

    public func loadImageSync(fileName: String) throws -> Data {
        guard Self.isSafeFileName(fileName) else { throw ClipboardVaultError.unsafeFileName }
        if let cached = imageCache.data(for: fileName) {
            return cached
        }
        let url = imagesDirectory.appendingPathComponent(fileName)
        let blob = try Data(contentsOf: url)
        let raw = try open(blob, context: "image:\(fileName)")
        imageCache.insert(raw, for: fileName)
        return raw
    }

    public func loadImageAsync(fileName: String, completion: @escaping @Sendable (Data?) -> Void) {
        if let cached = imageCache.data(for: fileName) {
            completion(cached)
            return
        }
        ioQueue.async { [self] in
            let data = try? self.loadImageSync(fileName: fileName)
            completion(data)
        }
    }

    public func deleteImage(fileName: String) {
        guard Self.isSafeFileName(fileName) else { return }
        imageCache.remove(for: fileName)
        ioQueue.async { [self] in
            let url = self.imagesDirectory.appendingPathComponent(fileName)
            try? FileManager.default.removeItem(at: url)
        }
    }

    public func cleanupOrphans(validFileNames: Set<String>) {
        ioQueue.async { [self] in
            guard let files = try? FileManager.default.contentsOfDirectory(atPath: self.imagesDirectory.path) else { return }
            for file in files where file.hasSuffix(".enc") || file.hasSuffix(".png") || file.hasSuffix(".jpg") || file.hasSuffix(".tiff") {
                if !validFileNames.contains(file) {
                    try? FileManager.default.removeItem(at: self.imagesDirectory.appendingPathComponent(file))
                }
            }
        }
    }

    /// Blocks until all queued encrypted writes finish (called during normal app termination).
    public func flushSync() {
        ioQueue.sync {}
    }
}

