import Foundation

/// Run a bounded helper command without blocking main or waiting for a full stdout pipe.
struct FanCommandRunner: Sendable {
    let timeout: TimeInterval
    private let executable: String
    private let prefix: [String]
    init(timeout: TimeInterval = 4, executable: String = "/usr/bin/sudo",
         prefix: [String] = ["-n", PrivilegedHelper.powerPath]) {
        self.timeout = timeout; self.executable = executable; self.prefix = prefix
    }
    func run(arguments: [String]) -> (text: String, success: Bool) {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent("HyperMacFanCommand-" + UUID().uuidString)
        do { try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]) }
        catch { return ("", false) }
        defer { try? fm.removeItem(at: directory) }
        let output = directory.appendingPathComponent("status")
        guard fm.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let handle = try? FileHandle(forWritingTo: output) else { return ("", false) }
        defer { try? handle.close() }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = prefix + arguments
        task.standardOutput = handle; task.standardError = handle
        task.standardInput = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in finished.signal() }
        do { try task.run() } catch { return ("", false) }
        let timedOut = finished.wait(timeout: .now() + timeout) == .timedOut
        if timedOut { task.terminate(); _ = finished.wait(timeout: .now() + 0.25) }
        let data: Data
        if let reader = try? FileHandle(forReadingFrom: output) {
            data = (try? reader.read(upToCount: 8192)) ?? Data()
            try? reader.close()
        } else { data = Data() }
        return (String(decoding: data, as: UTF8.self), !timedOut && task.terminationStatus == 0)
    }
}

final class SMCFanHardware: FanHardware, @unchecked Sendable {
    private let smc = AppleSMCClient()
    private let runner = FanCommandRunner()
    // Accessed exclusively by FanManager's serial queue.
    private let thermal = FanSafetyTemperatureReader()

    static func decodeRPM(_ bytes: [UInt8]) -> Double? {
        let value: Double
        if bytes.count == 4 {
            let bits = bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            value = Double(Float(bitPattern: bits))
        } else if bytes.count == 2 {
            value = Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        } else { return nil }
        return value.isFinite && value >= 0 && value <= 100_000 ? value : nil
    }
    private func rpm(_ key: String) -> Double? { smc.readKeyBytes(key).flatMap(Self.decodeRPM) }
    private func savedNaturalMin(for fan: Int, liveMin: Double, maxRPM: Double) -> Double {
        guard liveMin.isFinite, maxRPM.isFinite, liveMin >= 0, liveMin <= maxRPM else { return liveMin }
        let prefKey = "hypermac.fan.naturalMin.\(fan)"
        let stored = UserDefaults.standard.double(forKey: prefKey)
        let natural = (stored > 0 && stored <= maxRPM && stored < liveMin) ? stored : liveMin
        if stored <= 0 || natural < stored {
            UserDefaults.standard.set(natural, forKey: prefKey)
        }
        return natural
    }
    func channels() -> [FanChannel] {
        guard let count = smc.readKeyBytes("FNum")?.first else { return [] }
        return (0..<min(Int(count), 4)).map { id in
            let hasMode = smc.keyExists("F\(id)Md")
            let liveMin = rpm("F\(id)Mn") ?? .nan
            let maxVal = rpm("F\(id)Mx") ?? .nan
            if hasMode {
                return FanChannel(
                    id: id,
                    minimum: liveMin,
                    maximum: maxVal,
                    actual: rpm("F\(id)Ac"),
                    target: rpm("F\(id)Tg"),
                    manual: smc.readKeyBytes("F\(id)Md")?.first.map { $0 != 0 }
                )
            } else {
                // Intel Macs without F*Md (e.g. Intel MacBook Air): clamp F*Mn above natural baseline.
                let baseline = savedNaturalMin(for: id, liveMin: liveMin, maxRPM: maxVal)
                let clampedUp = liveMin.isFinite && baseline.isFinite && (liveMin > baseline + 5)
                return FanChannel(
                    id: id,
                    minimum: baseline,
                    maximum: maxVal,
                    actual: rpm("F\(id)Ac"),
                    target: liveMin.isFinite ? liveMin : nil,
                    manual: liveMin.isFinite ? clampedUp : nil
                )
            }
        }
    }
    func helperVersion() -> Int {
        let result = runner.run(arguments: ["version"])
        guard result.success, let range = result.text.range(of: "HELPER_VERSION:") else { return 0 }
        return Int(result.text[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }
    func temperature() -> FanThermalSample? { thermal.sample() }
    static func setResult(_ result: (text: String, success: Bool), fan: Int) -> Result<Void, FanWriteFailure> {
        let lines = result.text.split(whereSeparator: \.isNewline)
        if result.success && lines.contains("FAN_SET_OK") { return .success(()) }
        let prefix = "FAN_SET_ERROR \(fan) "
        if let line = lines.first(where: { $0.hasPrefix(prefix) }),
           let reason = FanWriteFailure(rawValue: String(line.dropFirst(prefix.count))) {
            return .failure(reason)
        }
        return .failure(.helper)
    }
    func setRPM(_ rpm: Int, fan: Int) -> Result<Void, FanWriteFailure> {
        Self.setResult(runner.run(arguments: ["fan-set", String(fan), String(rpm)]), fan: fan)
    }
    func restoreAuto(fan: Int) -> Bool {
        let result = runner.run(arguments: ["fan-auto", String(fan)])
        return result.success && result.text.contains("FAN_AUTO_OK")
    }
    func autoIsConfirmed(fans: [Int]) -> Bool {
        let modesOK = fans.allSatisfy { id in
            if smc.keyExists("F\(id)Md") {
                return smc.readKeyBytes("F\(id)Md")?.first == 0
            }
            guard let liveMin = rpm("F\(id)Mn"), let maxVal = rpm("F\(id)Mx") else { return false }
            let baseline = savedNaturalMin(for: id, liveMin: liveMin, maxRPM: maxVal)
            return abs(liveMin - baseline) <= 5
        }
        let test = smc.readKeyBytes("Ftst")?.first
        return modesOK && (test == nil || test == 0)
    }
}
