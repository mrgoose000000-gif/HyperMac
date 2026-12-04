import Foundation
import CryptoKit
import IOKit

// MARK: - Signed Token Payload & Pure Verifier

public struct LicenseTokenPayload: Codable, Equatable, Sendable {
    public let v: Int
    public let device_id: String
    public let license_key: String
    public let plan: String
    public let status: String
    public let expires_at: Int64
    public let grace_until: Int64
    public let lease_until: Int64?
    public let issued_at: Int64
    public let server_time: Int64

    public init(
        v: Int,
        device_id: String,
        license_key: String,
        plan: String,
        status: String,
        expires_at: Int64,
        grace_until: Int64,
        lease_until: Int64? = nil,
        issued_at: Int64,
        server_time: Int64
    ) {
        self.v = v
        self.device_id = device_id
        self.license_key = license_key
        self.plan = plan
        self.status = status
        self.expires_at = expires_at
        self.grace_until = grace_until
        self.lease_until = lease_until
        self.issued_at = issued_at
        self.server_time = server_time
    }
}

public enum LicenseAccessState: Equatable, Sendable {
    case checking
    case trial(daysLeft: Int, expiresAt: Date, licenseKey: String)
    case active(plan: String, daysLeft: Int, expiresAt: Date, licenseKey: String)
    case grace(plan: String, daysLeft: Int, graceUntil: Date, licenseKey: String)
    case expired(licenseKey: String?, message: String?)
    case revoked(licenseKey: String?, message: String?)

    public var isUnlocked: Bool {
        switch self {
        case .trial, .active, .grace:
            return true
        case .checking, .expired, .revoked:
            return false
        }
    }

    public var isRevoked: Bool {
        if case .revoked = self { return true }
        return false
    }

    public var licenseKey: String? {
        switch self {
        case .trial(_, _, let k), .active(_, _, _, let k), .grace(_, _, _, let k):
            return k
        case .expired(let k, _), .revoked(let k, _):
            return k
        case .checking:
            return nil
        }
    }

    public var isExpiringSoon: Bool {
        switch self {
        case .trial(let days, _, _): return days <= 2
        case .active(_, let days, _, _): return days <= 3
        case .grace: return true
        case .checking, .expired, .revoked: return false
        }
    }
}

public enum LicenseVerifyError: Error, Equatable {
    case malformedToken
    case invalidPublicKey
    case invalidSignature
    case unsupportedVersion
    case deviceMismatch
    case clockTampered
}

/// Pure, side-effect-free Ed25519 license token verifier (unit-testable offline).
public struct LicenseTokenVerifier: Sendable {
    /// XOR-obfuscated 32-byte Ed25519 public key (avoids embedding plaintext Base64 string in binary).
    private static let maskedPublicKeyBytes: [UInt8] = [
        59, 214, 130, 111, 108, 6, 168, 164, 82, 242, 166, 144, 70, 36, 133, 183,
        32, 97, 75, 3, 226, 240, 174, 64, 143, 147, 233, 184, 60, 254, 173, 51
    ]

    public static func reconstructedProductionPublicKeyData() -> Data {
        var out = [UInt8](repeating: 0, count: maskedPublicKeyBytes.count)
        for i in 0..<maskedPublicKeyBytes.count {
            let mask = UInt8((0x5A + i * 17) & 0xFF)
            out[i] = maskedPublicKeyBytes[i] ^ mask
        }
        return Data(out)
    }

    public static var productionPublicKeyBase64: String {
        reconstructedProductionPublicKeyData().base64EncodedString()
    }

    /// Tight 2-hour clock rollback tolerance (defeats system-clock freezing/rollback).
    public static let maxClockRollbackSeconds: TimeInterval = 7_200

    public let publicKeyData: Data

    public init(publicKeyBase64: String? = nil) {
        if let b64 = publicKeyBase64, let raw = Data(base64Encoded: b64) {
            self.publicKeyData = raw
        } else {
            self.publicKeyData = Self.reconstructedProductionPublicKeyData()
        }
    }

    public func verifyAndDecode(
        token: String,
        expectedDeviceId: String
    ) throws -> LicenseTokenPayload {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 else { throw LicenseVerifyError.malformedToken }

        let payloadB64 = String(parts[0])
        let sigB64 = String(parts[1])

        guard let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData) else {
            throw LicenseVerifyError.invalidPublicKey
        }
        guard let sigData = Self.base64URLDecode(sigB64), sigData.count == 64 else {
            throw LicenseVerifyError.invalidSignature
        }
        let signedBytes = Data(payloadB64.utf8)
        guard publicKey.isValidSignature(sigData, for: signedBytes) else {
            throw LicenseVerifyError.invalidSignature
        }

        guard let payloadData = Self.base64URLDecode(payloadB64),
              let payload = try? JSONDecoder().decode(LicenseTokenPayload.self, from: payloadData) else {
            throw LicenseVerifyError.malformedToken
        }

        guard payload.v == 1 else { throw LicenseVerifyError.unsupportedVersion }
        guard payload.device_id.lowercased() == expectedDeviceId.lowercased() else {
            throw LicenseVerifyError.deviceMismatch
        }
        return payload
    }

    public func evaluate(
        token: String,
        expectedDeviceId: String,
        now: Date = Date(),
        lastSeenServerTime: TimeInterval = 0
    ) throws -> (payload: LicenseTokenPayload, state: LicenseAccessState) {
        let payload = try verifyAndDecode(token: token, expectedDeviceId: expectedDeviceId)
        let nowSec = now.timeIntervalSince1970
        let highWater = max(lastSeenServerTime, TimeInterval(payload.server_time))

        if highWater > 0 && nowSec < highWater - Self.maxClockRollbackSeconds {
            throw LicenseVerifyError.clockTampered
        }

        if payload.status == "revoked" {
            return (payload, .revoked(licenseKey: payload.license_key, message: "Bản quyền đã bị thu hồi."))
        }

        // Rolling offline lease check: forces periodic online check-in every 7 days to stop firewall key-sharing.
        if let lease = payload.lease_until, lease > 0, nowSec >= TimeInterval(lease) {
            return (payload, .expired(
                licenseKey: payload.license_key,
                message: "Cần kết nối Internet để đồng bộ lại bản quyền HyperMac Pro."
            ))
        }

        if payload.plan == "lifetime" && payload.status == "active" {
            return (payload, .active(
                plan: payload.plan,
                daysLeft: 9999,
                expiresAt: Date.distantFuture,
                licenseKey: payload.license_key
            ))
        }

        let expSec = TimeInterval(payload.expires_at)
        let graceSec = TimeInterval(payload.grace_until)
        let expDate = Date(timeIntervalSince1970: expSec)
        let graceDate = Date(timeIntervalSince1970: graceSec)

        if nowSec < expSec {
            let days = max(1, Int(ceil((expSec - nowSec) / 86_400.0)))
            if payload.plan == "trial" {
                return (payload, .trial(daysLeft: days, expiresAt: expDate, licenseKey: payload.license_key))
            } else {
                return (payload, .active(plan: payload.plan, daysLeft: days, expiresAt: expDate, licenseKey: payload.license_key))
            }
        }

        if payload.plan != "trial" && nowSec < graceSec {
            let days = max(1, Int(ceil((graceSec - nowSec) / 86_400.0)))
            return (payload, .grace(plan: payload.plan, daysLeft: days, graceUntil: graceDate, licenseKey: payload.license_key))
        }

        let msg = (payload.plan == "trial")
            ? "Đã hết 7 ngày dùng thử miễn phí."
            : "Gói HyperMac Pro của bạn đã hết hạn."
        return (payload, .expired(licenseKey: payload.license_key, message: msg))
    }

    public static func base64URLDecode(_ input: String) -> Data? {
        var s = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = s.count % 4
        if rem > 0 {
            s.append(String(repeating: "=", count: 4 - rem))
        }
        return Data(base64Encoded: s)
    }
}

// Read the v2.0.0 receipt locally. Dates and access status do not affect refunds.
enum RefundLicenseReceipt {
    static let authorContactURL = URL(string: "https://dub.sh/tL0ar4i")!

    static func savedCode() -> String? {
        let fileURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("HyperMac/.hm_license.dat")
        let fileToken = fileURL.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        let preferenceToken = UserDefaults.standard.string(forKey: "hypermac_pro_signed_token_v1")
        guard fileToken != nil || preferenceToken != nil else { return nil }

        let deviceID = HardwareDeviceID.current()
        for token in [fileToken, preferenceToken].compactMap({ $0 }) {
            if let code = verifiedCode(token: token, deviceID: deviceID) { return code }
        }
        return nil
    }

    static func verifiedCode(
        token: String, deviceID: String, verifier: LicenseTokenVerifier = LicenseTokenVerifier()
    ) -> String? {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let payload = try? verifier.verifyAndDecode(token: token, expectedDeviceId: deviceID) else {
            return nil
        }
        let code = payload.license_key.trimmingCharacters(in: .whitespacesAndNewlines)
        return code.isEmpty ? nil : code
    }
}

// MARK: - Hardware UUID Helper

public enum HardwareDeviceID {
    /// Returns a stable 64-char hex SHA-256 hash of macOS IOPlatformUUID (independent of iCloud/OS reinstall).
    public static func current() -> String {
        let rawUUID = readIOPlatformUUID() ?? readFallbackUUID()
        let digest = SHA256.hash(data: Data("hypermac-v2:\(rawUUID)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func readIOPlatformUUID() -> String? {
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("IOPlatformExpertDevice")
        )
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let cfVal = IORegistryEntryCreateCFProperty(
            service,
            kIOPlatformUUIDKey as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else {
            return nil
        }
        let s = (cfVal as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (s?.isEmpty == false) ? s : nil
    }

    private static func readFallbackUUID() -> String {
        let key = "hypermac_fallback_device_uuid"
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty {
            return existing
        }
        let generated = UUID().uuidString
        UserDefaults.standard.set(generated, forKey: key)
        return generated
    }
}
