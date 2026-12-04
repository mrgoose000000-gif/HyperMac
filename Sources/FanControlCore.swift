import Foundation

struct FanChannel: Equatable, Sendable {
    let id: Int
    let minimum: Double
    let maximum: Double
    var actual: Double?
    var target: Double?
    var manual: Bool?
    var hasValidRange: Bool {
        minimum.isFinite && maximum.isFinite && minimum >= 0 && maximum > 0 && minimum <= maximum && maximum <= 100_000
    }
}

struct FanThermalSample: Sendable {
    let peak: Double
    let timestamp: TimeInterval
    let cpuAverage: Double?
    let cpuPeak: Double?
    let hotspot: Double?

    init(
        peak: Double,
        timestamp: TimeInterval,
        cpuAverage: Double? = nil,
        cpuPeak: Double? = nil,
        hotspot: Double? = nil
    ) {
        self.peak = peak
        self.timestamp = timestamp
        self.cpuAverage = cpuAverage
        self.cpuPeak = cpuPeak
        self.hotspot = hotspot
    }

    func isFresh(at now: TimeInterval) -> Bool {
        peak.isFinite && peak >= 10 && peak < 125 && now >= timestamp && now - timestamp <= 6
    }

    func temperature(for source: FanThermalSource) -> Double? {
        switch source {
        case .cpuAverage: return cpuAverage ?? cpuPeak ?? peak
        case .cpuPeak: return cpuPeak ?? peak
        case .hotspot: return hotspot ?? peak
        }
    }
}

protocol FanHardware: Sendable {
    func channels() -> [FanChannel]
    func helperVersion() -> Int
    func temperature() -> FanThermalSample?
    func setRPM(_ rpm: Int, fan: Int) -> Bool
    func restoreAuto(fan: Int) -> Bool
    func autoIsConfirmed(fans: [Int]) -> Bool
}

enum FanOperationResult: Equatable {
    case applied
    case automatic
    case restoredAfterFailure
    case unconfirmed
    case unsafeTemperature
    case unsafeTemperatureUnconfirmed
    case superseded
}

/// This object is driven on one serial queue. Only the cancellation counter crosses threads.
final class FanControlCore: @unchecked Sendable {
    private let lock = NSLock()
    private var generation: UInt64 = 0
    let hardware: any FanHardware
    private let attempts: Int
    private let pause: @Sendable () -> Void
    init(hardware: any FanHardware, attempts: Int = 15,
         pause: @escaping @Sendable () -> Void = { Thread.sleep(forTimeInterval: 0.1) }) {
        self.hardware = hardware; self.attempts = attempts; self.pause = pause
    }
    func begin() -> UInt64 { lock.lock(); defer { lock.unlock() }; generation &+= 1; return generation }
    func isCurrent(_ token: UInt64) -> Bool { lock.lock(); defer { lock.unlock() }; return token == generation }

    /// Always attempt every fan, even if one restore fails. A successful command alone is insufficient.
    func restore(fans: [Int]) -> Bool {
        guard !fans.isEmpty else { return true }
        var writesOK = true
        for id in fans { if !hardware.restoreAuto(fan: id) { writesOK = false } }
        for attempt in 0..<attempts {
            if hardware.autoIsConfirmed(fans: fans) { return writesOK }
            if attempt + 1 < attempts { pause() }
        }
        return false
    }

    func apply(ratio: Double, channels: [FanChannel], token: UInt64) -> FanOperationResult {
        guard isCurrent(token) else { return .superseded }
        let ids = channels.map(\.id)
        func fail(unsafe: Bool = false) -> FanOperationResult {
            let restored = restore(fans: ids)
            if !isCurrent(token) { return .superseded }
            return unsafe ? (restored ? .unsafeTemperature : .unsafeTemperatureUnconfirmed)
                : (restored ? .restoredAfterFailure : .unconfirmed)
        }
        guard !channels.isEmpty, channels.allSatisfy(\.hasValidRange), ratio.isFinite else { return fail() }
        guard let sample = hardware.temperature(), sample.isFresh(at: ProcessInfo.processInfo.systemUptime), sample.peak < 90 else {
            return fail(unsafe: true)
        }
        let targets = channels.map { Int(min(max(($0.maximum * min(max(ratio, 0), 1)).rounded(), $0.minimum), $0.maximum)) }
        for (channel, target) in zip(channels, targets) {
            guard isCurrent(token) else { _ = restore(fans: ids); return .superseded }
            guard let sample = hardware.temperature(), sample.isFresh(at: ProcessInfo.processInfo.systemUptime), sample.peak < 90 else {
                return fail(unsafe: true)
            }
            guard hardware.setRPM(target, fan: channel.id) else { return fail() }
        }
        // Verify all channels on the same queue. No old delayed callback can affect a newer command.
        for attempt in 0..<attempts {
            guard isCurrent(token) else { _ = restore(fans: ids); return .superseded }
            guard let sample = hardware.temperature(), sample.isFresh(at: ProcessInfo.processInfo.systemUptime), sample.peak < 90 else {
                return fail(unsafe: true)
            }
            let actual = hardware.channels()
            if zip(channels, targets).allSatisfy({ channel, target in
                actual.contains { $0.id == channel.id && $0.manual == true &&
                    $0.target.map { abs($0 - Double(target)) <= 5 } == true }
            }) { return .applied }
            if attempt + 1 < attempts { pause() }
        }
        return fail()
    }
}
