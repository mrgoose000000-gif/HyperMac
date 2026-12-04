import Foundation
import AppKit
import CryptoKit
import Testing
@testable import HyperMac

private final class InMemoryVaultKeyProvider: VaultKeyProviding, @unchecked Sendable {
    private let lock = NSLock()
    var key: SymmetricKey?
    var allowCreation = true

    init(key: SymmetricKey? = nil) { self.key = key }

    func loadKey() -> SymmetricKey? {
        lock.lock(); defer { lock.unlock() }
        return key
    }

    func createAndStoreKey() -> SymmetricKey? {
        lock.lock(); defer { lock.unlock() }
        guard allowCreation else { return nil }
        let k = SymmetricKey(size: .bits256)
        key = k
        return k
    }
}

@Suite("Clean-Room Pro Features Tests (Fan Curve, AES-256 Vault & Intel)")
struct ProFeaturesTests {

    // MARK: - Fan Curve Tests

    @Test func fanCurvePiecewiseLinearInterpolationAndBounds() {
        let profile = FanCurveProfile(
            source: .cpuPeak,
            nodes: [
                FanCurveNode(tempC: 40, speedPercent: 20),
                FanCurveNode(tempC: 60, speedPercent: 50),
                FanCurveNode(tempC: 80, speedPercent: 100),
            ]
        )

        #expect(profile.targetPercent(forTempC: 30) == 20)
        #expect(profile.targetPercent(forTempC: 40) == 20)
        #expect(abs(profile.targetPercent(forTempC: 50) - 35) < 0.01)
        #expect(profile.targetPercent(forTempC: 60) == 50)
        #expect(abs(profile.targetPercent(forTempC: 70) - 75) < 0.01)
        #expect(profile.targetPercent(forTempC: 80) == 100)
        #expect(profile.targetPercent(forTempC: 88) == 100)
    }

    @Test func fanCurveHysteresisPreventsChatter() {
        #expect(FanCurveProfile.shouldApplyNewTarget(currentPercent: nil, desiredPercent: 30) == true)
        #expect(FanCurveProfile.shouldApplyNewTarget(currentPercent: 40, desiredPercent: 41.5) == false)
        #expect(FanCurveProfile.shouldApplyNewTarget(currentPercent: 40, desiredPercent: 43.0) == true)
        #expect(FanCurveProfile.shouldApplyNewTarget(currentPercent: 40, desiredPercent: 36.5) == true)
    }

    @Test func fanThermalSampleSelectsRequestedSource() {
        let sample = FanThermalSample(
            peak: 82,
            timestamp: 100,
            cpuAverage: 55,
            cpuPeak: 71,
            hotspot: 82
        )
        #expect(sample.temperature(for: .cpuAverage) == 55)
        #expect(sample.temperature(for: .cpuPeak) == 71)
        #expect(sample.temperature(for: .hotspot) == 82)
    }

    // MARK: - AES-256-GCM Clipboard Vault Tests

    @Test func clipboardVaultEncryptsDecryptsAndRejectsTamperingAndSwapping() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("HMVaultTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }

        let kp = InMemoryVaultKeyProvider()
        let vault = ClipboardCryptoVault(baseDirectory: dir, keyProvider: kp)

        let secretClip = ClipItem(
            type: .text,
            title: "Secret OTP 987654",
            detail: "17 ký tự",
            plainText: "Secret OTP 987654"
        )
        try vault.saveIndexSync([secretClip])

        // Raw file on disk must NOT contain plaintext!
        let onDisk = try Data(contentsOf: vault.vaultIndexURL)
        #expect(String(data: onDisk, encoding: .utf8)?.contains("987654") != true)

        // Reload with same key succeeds
        let reloaded = try vault.loadIndexSync()
        #expect(reloaded.count == 1)
        #expect(reloaded[0].plainText == "Secret OTP 987654")

        // Image encryption + anti-swap AAD check
        let imgBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4])
        try vault.saveImageSync(imgBytes, fileName: "a.enc")
        vault.imageCache.clear()
        let decrypted = try vault.loadImageSync(fileName: "a.enc")
        #expect(decrypted == imgBytes)

        // Swapping ciphertext of a.enc to b.enc must fail AAD authentication!
        let swappedURL = vault.imagesDirectory.appendingPathComponent("b.enc")
        try FileManager.default.copyItem(at: vault.imagesDirectory.appendingPathComponent("a.enc"), to: swappedURL)
        #expect(throws: ClipboardVaultError.authenticationFailed) {
            _ = try vault.loadImageSync(fileName: "b.enc")
        }

        // Path traversal rejected
        #expect(throws: ClipboardVaultError.unsafeFileName) {
            _ = try vault.loadImageSync(fileName: "../secret.enc")
        }

        // Lost key must FAIL CLOSED (never regenerate a new key to overwrite existing vault!)
        let emptyKeyVault = ClipboardCryptoVault(baseDirectory: dir, keyProvider: InMemoryVaultKeyProvider(key: nil))
        #expect(throws: ClipboardVaultError.keyUnavailable) {
            _ = try emptyKeyVault.loadIndexSync()
        }
    }

    @Test func clipboardVaultMigratesLegacyPlaintextSafely() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("HMVaultMigrate-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }

        let kp = InMemoryVaultKeyProvider()
        let vault = ClipboardCryptoVault(baseDirectory: dir, keyProvider: kp)

        let legacyItem = ClipItem(type: .text, title: "Legacy Note", detail: "11 ký tự", plainText: "Legacy Note")
        let legacyData = try JSONEncoder().encode([legacyItem])
        try legacyData.write(to: vault.legacyIndexURL, options: .atomic)

        let migrated = try vault.loadIndexSync()
        #expect(migrated.count == 1)
        #expect(migrated[0].plainText == "Legacy Note")
        #expect(FileManager.default.fileExists(atPath: vault.vaultIndexURL.path))
        #expect(!FileManager.default.fileExists(atPath: vault.legacyIndexURL.path))
    }

    @Test func boundedImageCacheEnforcesMemoryBudget() {
        let cache = BoundedImageMemoryCache(maxBytes: 100)
        cache.insert(Data(repeating: 1, count: 60), for: "first.enc")
        cache.insert(Data(repeating: 2, count: 60), for: "second.enc")
        #expect(cache.totalBytes == 60)
        #expect(cache.data(for: "first.enc") == nil)
        #expect(cache.data(for: "second.enc") != nil)
    }

    // MARK: - Intel SMC fpe2 Decoding

    @Test func intelFpe2RPMDecodingMatchesExpectedRPM() {
        // 2400 RPM in fpe2 = 2400 * 4 = 9600 = 0x2580
        let decoded = SMCFanHardware.decodeRPM([0x25, 0x80])
        #expect(decoded == 2400.0)
    }

    // MARK: - Clipboard Per-Clip Memory Safety Caps

    @Test @MainActor func clipboardCapsOversizedPlainTextAndRTFWithoutSplittingUTF8() {
        let shortVN = "Xin chào HyperMac Pro — tiếng Việt có dấu"
        let r1 = ClipboardManager.boundedPlainText(shortVN)
        #expect(r1.wasTruncated == false)
        #expect(r1.text == shortVN)

        // Multi-byte Vietnamese text exceeding 256 KB must truncate cleanly at UTF-8 character boundary
        let hugeVN = String(repeating: "Tiếng Việt 🚀 ", count: 25_000) // ~450 KB UTF-8
        let r2 = ClipboardManager.boundedPlainText(hugeVN)
        #expect(r2.wasTruncated == true)
        #expect(r2.text.utf8.count <= ClipboardManager.maxStoredPlainTextBytes)
        #expect(r2.text.utf8.count >= ClipboardManager.maxStoredPlainTextBytes - 16)

        // RTF cap: <= 512 KB preserved, > 512 KB dropped
        let smallRTF = Data(repeating: 0x41, count: 64 * 1024)
        let hugeRTF = Data(repeating: 0x42, count: 600 * 1024)
        #expect(ClipboardManager.boundedRTFData(smallRTF) != nil)
        #expect(ClipboardManager.boundedRTFData(hugeRTF) == nil)
    }

    // MARK: - Native Apple Vision OCR

    @Test func ocrReadingOrderGroupsSameLineLeftToRightAndTopToBottom() {
        let frags: [ScreenshotOCREngine.TextFragment] = [
            .init(text: "World", boundingBox: CGRect(x: 0.45, y: 0.70, width: 0.20, height: 0.08)),
            .init(text: "Bottom", boundingBox: CGRect(x: 0.10, y: 0.20, width: 0.25, height: 0.08)),
            .init(text: "Hello", boundingBox: CGRect(x: 0.10, y: 0.71, width: 0.20, height: 0.08)),
        ]
        let text = ScreenshotOCREngine.assembleReadingOrder(from: frags)
        #expect(text == "Hello World\nBottom")
    }

    @Test @MainActor func ocrRecognizesRenderedTextInCGImageOffline() throws {
        #expect(ShortcutConfiguration().match(19, flags: [.maskCommand, .maskShift])?.action == .screenshotOCR)
        let width = 720
        let height = 220
        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 42, weight: .semibold),
            .foregroundColor: NSColor.black,
        ]
        NSAttributedString(string: "HyperMac Pro 2026", attributes: attrs)
            .draw(at: NSPoint(x: 40, y: 120))
        NSAttributedString(string: "Xin chào Việt Nam", attributes: attrs)
            .draw(at: NSPoint(x: 40, y: 45))
        image.unlockFocus()

        let cg = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let recognized = try ScreenshotOCREngine.recognizeText(in: cg)
        #expect(recognized.contains("HyperMac"))
        #expect(recognized.contains("2026"))
        #expect(recognized.lowercased().contains("chào") || recognized.lowercased().contains("viet") || recognized.lowercased().contains("việt"))
    }

    @Test func hardwareWrappedVaultKeyPersistsAndDecryptsWithoutKeychain() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hm-hwkey-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let p1 = HardwareWrappedVaultKeyProvider(baseDirectory: dir)
        #expect(p1.loadKey() == nil)
        let created = try #require(p1.createAndStoreKey())
        let reloaded = try #require(p1.loadKey())
        #expect(created == reloaded)

        let vault = ClipboardCryptoVault(baseDirectory: dir)
        let secret = Data("HyperMac Pro Zero-Keychain-Popup".utf8)
        let sealed = try vault.seal(secret, context: "test:hw")
        let opened = try vault.open(sealed, context: "test:hw")
        #expect(opened == secret)
    }

    @Test @MainActor func altTabScrollKeepsFirstRowVisibleUntilSelectionLeavesViewport() {
        // 20 windows in 5 columns -> 4 rows total, 3 visible rows
        var top = 0
        for idx in 0..<15 {
            top = WindowManager.updatedTopVisibleRow(
                currentTopRow: top,
                selectedIndex: idx,
                columns: 5,
                totalRows: 4,
                visibleRows: 3
            )
            // Rows 0, 1, 2 are all visible; row 0 must NEVER scroll off-screen (including tab #3 / index 2)
            #expect(top == 0)
        }
        // Entering row 3 (index 15) advances viewport by exactly 1 row to show rows 1, 2, 3
        top = WindowManager.updatedTopVisibleRow(currentTopRow: top, selectedIndex: 15, columns: 5, totalRows: 4, visibleRows: 3)
        #expect(top == 1)
        // Moving back up into row 2 or row 1 stays at top == 1 (already visible)
        top = WindowManager.updatedTopVisibleRow(currentTopRow: top, selectedIndex: 5, columns: 5, totalRows: 4, visibleRows: 3)
        #expect(top == 1)
        // Wrapping or moving back to row 0 scrolls cleanly back to top == 0
        top = WindowManager.updatedTopVisibleRow(currentTopRow: top, selectedIndex: 0, columns: 5, totalRows: 4, visibleRows: 3)
        #expect(top == 0)
    }

    @Test @MainActor func menuBarPercentFormattingHasIdenticalRenderedWidth() {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let singleDigit = "GPU \(SystemMonitorManager.fixedWidthPercent(4))"
        let doubleDigit = "GPU \(SystemMonitorManager.fixedWidthPercent(45))"
        let w1 = (singleDigit as NSString).size(withAttributes: attrs).width
        let w2 = (doubleDigit as NSString).size(withAttributes: attrs).width
        #expect(abs(w1 - w2) < 0.01)
        #expect(SystemMonitorManager.fixedWidthPercent(100) == "100%")
    }

    // MARK: - Per-App Audio Mixer Real-Time DSP

    @Test func appAudioDSPMutesAttenuatesAndSoftLimitsBoost() {
        let input: [Float] = [0.5, -0.5, 0.9, -0.9]
        var out = [Float](repeating: 0, count: 4)

        // Mute (0%) -> exact zeros
        _ = input.withUnsafeBufferPointer { inPtr in
            out.withUnsafeMutableBufferPointer { outPtr in
                AppAudioDSP.processFloat32Buffer(
                    input: inPtr.baseAddress!,
                    output: outPtr.baseAddress!,
                    sampleCount: 4,
                    startGain: 0.0,
                    targetGain: 0.0
                )
            }
        }
        #expect(out.allSatisfy { $0 == 0 })

        // 50% steady attenuation -> exact halving
        _ = input.withUnsafeBufferPointer { inPtr in
            out.withUnsafeMutableBufferPointer { outPtr in
                AppAudioDSP.processFloat32Buffer(
                    input: inPtr.baseAddress!,
                    output: outPtr.baseAddress!,
                    sampleCount: 4,
                    startGain: 0.5,
                    targetGain: 0.5
                )
            }
        }
        #expect(abs(out[0] - 0.25) < 0.001)
        #expect(abs(out[1] + 0.25) < 0.001)

        // 200% boost -> amplifies quiet signals while soft-limiting peaks within [-1.0, 1.0]
        _ = input.withUnsafeBufferPointer { inPtr in
            out.withUnsafeMutableBufferPointer { outPtr in
                AppAudioDSP.processFloat32Buffer(
                    input: inPtr.baseAddress!,
                    output: outPtr.baseAddress!,
                    sampleCount: 4,
                    startGain: 2.0,
                    targetGain: 2.0
                )
            }
        }
        #expect(out[0] > 0.85 && out[0] <= 1.0)
        #expect(out[2] > out[0] && out[2] <= 1.0)
        #expect(out[3] >= -1.0 && out[3] < -0.85)
    }

    @Test func appAudioDSPDownmixesStereoToMonoAndMapsMultiChannel() {
        // 2 stereo frames: Frame 0 (L=0.8, R=0.2), Frame 1 (L=-0.6, R=0.2)
        let stereoIn: [Float] = [0.8, 0.2, -0.6, 0.2]

        // Stereo -> Mono (e.g. AirPods HFP call mode): average (L+R)*0.5 * gain
        var monoOut = [Float](repeating: 0, count: 2)
        _ = stereoIn.withUnsafeBufferPointer { inPtr in
            monoOut.withUnsafeMutableBufferPointer { outPtr in
                AppAudioDSP.processInterleavedFrames(
                    input: inPtr.baseAddress!,
                    inChannels: 2,
                    output: outPtr.baseAddress!,
                    outChannels: 1,
                    frameCount: 2,
                    startGain: 0.5,
                    targetGain: 0.5
                )
            }
        }
        #expect(abs(monoOut[0] - 0.25) < 0.001)  // 0.5*(0.8+0.2)*0.5 = 0.25
        #expect(abs(monoOut[1] + 0.10) < 0.001)  // 0.5*(-0.6+0.2)*0.5 = -0.10

        // Stereo -> 4-channel DAC/HDMI: L->ch0, R->ch1, ch2..3 zeroed
        var quadOut = [Float](repeating: 9.0, count: 8)
        _ = stereoIn.withUnsafeBufferPointer { inPtr in
            quadOut.withUnsafeMutableBufferPointer { outPtr in
                AppAudioDSP.processInterleavedFrames(
                    input: inPtr.baseAddress!,
                    inChannels: 2,
                    output: outPtr.baseAddress!,
                    outChannels: 4,
                    frameCount: 2,
                    startGain: 1.0,
                    targetGain: 1.0
                )
            }
        }
        #expect(abs(quadOut[0] - 0.8) < 0.001)
        #expect(abs(quadOut[1] - 0.2) < 0.001)
        #expect(quadOut[2] == 0.0 && quadOut[3] == 0.0)
        #expect(abs(quadOut[4] + 0.6) < 0.001)
        #expect(abs(quadOut[5] - 0.2) < 0.001)
        #expect(quadOut[6] == 0.0 && quadOut[7] == 0.0)
    }

    // MARK: - Cross-Architecture Battery Telemetry (Intel & Apple Silicon)

    @Test func batteryTemperatureAndIntelCapacityNormalizeAccurately() {
        // Apple Silicon VirtualTemperature takes priority (centi-Celsius)
        let vt = BatteryManager.parseBatteryTemperatureCelsius(virtualTemp: 2639, rawTemperature: 2996)
        #expect(vt != nil && abs(vt! - 26.39) < 0.01)

        // Raw SBS Temperature is deci-Kelvin on both Intel & Apple Silicon: 2996 dK = 26.45°C
        let dkRoom = BatteryManager.parseBatteryTemperatureCelsius(virtualTemp: nil, rawTemperature: 2996)
        #expect(dkRoom != nil && abs(dkRoom! - 26.45) < 0.01)

        // 40.05°C battery (3132 dK) must accurately exceed the 40°C overheating threshold!
        let dkHot = BatteryManager.parseBatteryTemperatureCelsius(virtualTemp: nil, rawTemperature: 3132)
        #expect(dkHot != nil && dkHot! >= 40.0 && dkHot! < 40.2)

        // Intel MaxCapacity in mAh (4850 / 5100) normalizes to 95%, not 4850%
        let intelPct = BatteryManager.normalizeMaxCapacityPercent(maxCapacity: 4850, nominalCapacity: 4850, designCapacity: 5100)
        #expect(intelPct == 95)

        // Apple Silicon MaxCapacity already in 0...100 stays unchanged
        let siliconPct = BatteryManager.normalizeMaxCapacityPercent(maxCapacity: 100, nominalCapacity: 4233, designCapacity: 4563)
        #expect(siliconPct == 100)
    }

    @Test func chargeLimitReachesExactTargetAndOnlyUsesHysteresisAfterLock() {
        // Charging UP from 50% -> 77% -> 78% -> 79% must NEVER stop early at 78% or 79%!
        var reached = false
        for lvl in [50, 77, 78, 79] {
            let decision = BatteryManager.evaluateChargeLimitAction(currentLevel: lvl, chargeLimit: 80, hasReachedLimit: reached)
            #expect(decision == .allowCharge(reachedLimit: false))
            if case .allowCharge(let r) = decision { reached = r }
        }

        // Hitting exact 80% locks charging and records reachedLimit = true
        let at80 = BatteryManager.evaluateChargeLimitAction(currentLevel: 80, chargeLimit: 80, hasReachedLimit: reached)
        #expect(at80 == .inhibit(reachedLimit: true, inHysteresisBand: false))
        reached = true

        // Natural self-discharge to 79% and 78% AFTER hitting 80% stays in AC Bypass (no trickle-charge wear)
        #expect(BatteryManager.evaluateChargeLimitAction(currentLevel: 79, chargeLimit: 80, hasReachedLimit: reached) == .inhibit(reachedLimit: true, inHysteresisBand: true))
        #expect(BatteryManager.evaluateChargeLimitAction(currentLevel: 78, chargeLimit: 80, hasReachedLimit: reached) == .inhibit(reachedLimit: true, inHysteresisBand: true))

        // Dropping to 77% (chargeLimit - 3) starts a clean recharge cycle back up to exact 80%
        let at77 = BatteryManager.evaluateChargeLimitAction(currentLevel: 77, chargeLimit: 80, hasReachedLimit: reached)
        #expect(at77 == .allowCharge(reachedLimit: false))
        reached = false
        #expect(BatteryManager.evaluateChargeLimitAction(currentLevel: 78, chargeLimit: 80, hasReachedLimit: reached) == .allowCharge(reachedLimit: false))
        #expect(BatteryManager.evaluateChargeLimitAction(currentLevel: 79, chargeLimit: 80, hasReachedLimit: reached) == .allowCharge(reachedLimit: false))
        #expect(BatteryManager.evaluateChargeLimitAction(currentLevel: 80, chargeLimit: 80, hasReachedLimit: reached) == .inhibit(reachedLimit: true, inHysteresisBand: false))
    }
}

