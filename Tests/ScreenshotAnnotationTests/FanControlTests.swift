import Testing
import Foundation
@testable import HyperMac

private final class MockFans: FanHardware, @unchecked Sendable {
    private let lock = NSLock()
    private var fans: [FanChannel]
    var version = PrivilegedHelper.requiredFanVersion
    var failSetID: Int?
    var failRestoreID: Int?
    var ignoreTargetID: Int?
    var noTemperature = false
    var peak = 40.0
    var age = 0.0
    var onSet: (@Sendable (Int) -> Void)?
    private(set) var events: [String] = []
    init(count: Int = 2) {
        fans = (0..<count).map { FanChannel(id: $0, minimum: 1000, maximum: 6000 + Double($0) * 1000,
            actual: 2000, target: 0, manual: false) }
    }
    func channels() -> [FanChannel] { lock.lock(); defer { lock.unlock() }; return fans }
    func helperVersion() -> Int { version }
    func temperature() -> FanThermalSample? {
        noTemperature ? nil : .init(peak: peak, timestamp: ProcessInfo.processInfo.systemUptime - age)
    }
    func setRPM(_ rpm: Int, fan: Int) -> Result<Void, FanWriteFailure> {
        onSet?(fan)
        lock.lock(); defer { lock.unlock() }
        events.append("set/\(fan)/\(rpm)")
        guard let i = fans.firstIndex(where: { $0.id == fan }) else { return .failure(.helper) }
        fans[i].manual = true // Simulate mode write succeeding before target write fails.
        if failSetID == fan { return .failure(.targetWrite) }
        if ignoreTargetID != fan { fans[i].target = Double(rpm) }
        return .success(())
    }
    func restoreAuto(fan: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        events.append("auto/\(fan)")
        guard failRestoreID != fan, let i = fans.firstIndex(where: { $0.id == fan }) else { return false }
        fans[i].manual = false
        return true
    }
    func autoIsConfirmed(fans ids: [Int]) -> Bool {
        let current = channels()
        return ids.allSatisfy { id in current.contains { $0.id == id && $0.manual == false } }
    }
    func replaceChannels(_ channels: [FanChannel]) {
        lock.lock(); defer { lock.unlock() }; fans = channels
    }
    func changeTelemetry(actual: Double?) {
        lock.lock(); defer { lock.unlock() }
        for i in fans.indices { fans[i].actual = actual }
    }
}

struct FanControlTests {
    @Test func scalesEveryFanAndVerifiesEachTarget() {
        let hw = MockFans()
        let core = FanControlCore(hardware: hw, attempts: 1, pause: {})
        #expect(core.apply(ratio: 0.8, channels: hw.channels(), token: core.begin()) == .applied)
        #expect(hw.channels().map(\.target) == [4800, 5600])
        #expect(hw.channels().allSatisfy { $0.manual == true })
    }
    @Test func partialModeOrSecondFanWriteFailureRollsBackAllFans() {
        for id in [0, 1] {
            let hw = MockFans(); hw.failSetID = id
            let core = FanControlCore(hardware: hw, attempts: 1, pause: {})
            #expect(core.apply(ratio: 0.5, channels: hw.channels(), token: core.begin()) == .restoredAfterFailure(fan: id, reason: .targetWrite))
            #expect(hw.channels().allSatisfy { $0.manual == false })
            #expect(hw.events.contains("auto/0") && hw.events.contains("auto/1"))
        }
    }
    @Test func failedRollbackNeverClaimsAutomatic() {
        let hw = MockFans(); hw.failSetID = 1; hw.failRestoreID = 0
        let core = FanControlCore(hardware: hw, attempts: 1, pause: {})
        #expect(core.apply(ratio: 0.8, channels: hw.channels(), token: core.begin()) == .unconfirmed)
        #expect(hw.channels()[0].manual == true)
        #expect(hw.events.contains("auto/1")) // Do not skip later fans after a restore error.
    }
    @Test func verifiesSecondFanEvenWhenFirstIsCorrect() {
        let hw = MockFans(); hw.ignoreTargetID = 1
        let core = FanControlCore(hardware: hw, attempts: 1, pause: {})
        #expect(core.apply(ratio: 0.5, channels: hw.channels(), token: core.begin()) == .restoredAfterFailure(fan: 1, reason: .verification))
        #expect(hw.channels().allSatisfy { $0.manual == false })
    }
    @Test func rawHeatMissingAndStaleSamplesBlockManualWrites() {
        for scenario in 0..<3 {
            let hw = MockFans()
            if scenario == 0 { hw.peak = 100 }
            if scenario == 1 { hw.noTemperature = true }
            if scenario == 2 { hw.age = 20 }
            let core = FanControlCore(hardware: hw, attempts: 1, pause: {})
            #expect(core.apply(ratio: 0.5, channels: hw.channels(), token: core.begin()) == .unsafeTemperature)
            #expect(!hw.events.contains { $0.hasPrefix("set/") })
        }
    }
    @Test func staleQueuedCommandsNeverTouchHardware() {
        let hw = MockFans()
        let core = FanControlCore(hardware: hw, attempts: 1, pause: {})
        let old = core.begin(); _ = core.begin()
        #expect(core.apply(ratio: 0.5, channels: hw.channels(), token: old) == .superseded)
        #expect(hw.events.isEmpty)
    }
    @Test func cancelInFlightWriteRestoresBeforeReturning() {
        let hw = MockFans()
        let core = FanControlCore(hardware: hw, attempts: 1, pause: {})
        hw.onSet = { id in if id == 0 { _ = core.begin() } }
        #expect(core.apply(ratio: 0.5, channels: hw.channels(), token: core.begin()) == .superseded)
        #expect(hw.channels().allSatisfy { $0.manual == false })
        #expect(!hw.events.contains { $0.hasPrefix("set/1/") })
    }
    @Test func helperRunnerTimesOutAndReadsStatusWithoutPipeDeadlock() {
        let status = FanCommandRunner(executable: "/usr/bin/printf", prefix: []).run(arguments: ["HELPER_VERSION:4\n"])
        #expect(status.success && status.text.contains("HELPER_VERSION:4"))
        let start = ProcessInfo.processInfo.systemUptime
        let timed = FanCommandRunner(timeout: 0.05, executable: "/bin/sleep", prefix: []).run(arguments: ["5"])
        #expect(!timed.success)
        #expect(ProcessInfo.processInfo.systemUptime - start < 1)
    }
    @Test @MainActor func reopeningPopoverRediscoversFansAfterTransientProbeFailure() async throws {
        let hw = MockFans(count: 0)
        let manager = FanManager(hardware: hw, start: false)
        manager.checkHelper()
        try await Task.sleep(nanoseconds: 30_000_000)
        #expect(!manager.isAvailable)
        hw.replaceChannels(MockFans().channels())
        manager.setPopoverVisible(true)
        try await wait { manager.isAvailable && manager.isHelperReady }
        #expect(manager.mode == .system)
        manager.setPopoverVisible(false)
        #expect(!manager.isPolling)
    }

    @Test func decodeMissingAndBadRPMDoesNotTurnIntoZero() {
        #expect(SMCFanHardware.decodeRPM([]) == nil)
        #expect(SMCFanHardware.decodeRPM([0, 0, 0, 0]) == 0)
        #expect(SMCFanHardware.decodeRPM([0x2e, 0xe0]) == 3000)
        #expect(SMCFanHardware.decodeRPM([0, 0x80, 0x3b, 0x45]) == 3000)
        #expect(SMCFanHardware.decodeRPM([0, 0, 0x80, 0x7f]) == nil)
    }

    @MainActor private func wait(_ condition: @MainActor () -> Bool) async throws {
        for _ in 0..<300 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(condition())
    }
    @MainActor private func ready(_ hw: MockFans) async throws -> FanManager {
        let manager = FanManager(hardware: hw, start: false)
        manager.checkHelper()
        try await wait { manager.fanCount == hw.channels().count && (manager.isHelperReady || hw.version < PrivilegedHelper.requiredFanVersion) }
        return manager
    }
    @Test @MainActor func latestSpeedSurvivesOlderVerificationAndSystemStopsTimer() async throws {
        let hw = MockFans(), manager = try await ready(hw)
        manager.selectHigh()
        try await wait { !manager.isBusy }
        manager.selectMedium()
        try await wait { !manager.isBusy }
        try await Task.sleep(nanoseconds: 1_600_000_000)
        #expect(manager.mode == .medium)
        #expect(hw.channels().map(\.target) == [3000, 3500])
        #expect(manager.isPolling)
        manager.selectSystem()
        try await wait { !manager.isBusy }
        #expect(manager.mode == .system)
        #expect(!manager.isPolling)
    }
    @Test @MainActor func debounceCannotWriteAfterSystemOrQuit() async throws {
        let hw = MockFans(), manager = try await ready(hw)
        manager.setManual(rpm: 3000)
        manager.selectSystem()
        try await wait { !manager.isBusy }
        try await Task.sleep(nanoseconds: 450_000_000)
        #expect(!hw.events.contains { $0.hasPrefix("set/") })
        manager.setManual(rpm: 4000)
        manager.restoreSystemSync()
        try await Task.sleep(nanoseconds: 450_000_000)
        #expect(!hw.events.contains { $0.hasPrefix("set/") })
        #expect(!manager.isPolling)
    }
    @Test @MainActor func missingRPMIsUnavailableAndUnsafeSensorRecoversOnlyWhenCool() async throws {
        let hw = MockFans(), manager = try await ready(hw)
        manager.selectHigh(); try await wait { !manager.isBusy }
        hw.changeTelemetry(actual: nil)
        hw.noTemperature = true
        manager.poll()
        try await wait { manager.safetyTripped && !manager.isBusy && manager.mode == .system }
        #expect(!manager.isRPMAvailable)
        #expect(hw.channels().allSatisfy { $0.manual == false })
        hw.changeTelemetry(actual: 2000)
        hw.noTemperature = false; hw.peak = 85
        manager.poll(); try await Task.sleep(nanoseconds: 60_000_000)
        #expect(manager.safetyTripped)
        hw.peak = 70; manager.poll()
        try await wait { !manager.safetyTripped }
        #expect(!manager.isPolling)
    }
    @Test @MainActor func failedSystemRestoreIsExplicitlyUnknownAndCanBeRetried() async throws {
        let hw = MockFans(), manager = try await ready(hw)
        manager.selectHigh(); try await wait { !manager.isBusy }
        hw.failRestoreID = 0
        manager.selectSystem(); try await wait { !manager.isBusy }
        #expect(manager.mode == .unknown)
        #expect(manager.errorMessage != nil)
        #expect(manager.isPolling)
        hw.failRestoreID = nil
        manager.selectSystem(); try await wait { !manager.isBusy }
        #expect(manager.mode == .system)
        #expect(!manager.isPolling)
    }
    @Test @MainActor func systemWinsOverAnInFlightManualWrite() async throws {
        let hw = MockFans()
        let began = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        hw.onSet = { id in
            if id == 0 { began.signal(); _ = release.wait(timeout: .now() + 2) }
        }
        let manager = try await ready(hw)
        manager.selectHigh()
        try await wait { began.wait(timeout: .now()) == .success }
        manager.selectSystem()
        release.signal()
        try await wait { !manager.isBusy }
        #expect(manager.mode == .system)
        #expect(hw.channels().allSatisfy { $0.manual == false })
        #expect(!manager.isPolling)
    }
    @Test @MainActor func quitDrainsActiveWritesBeforeRestoringAuto() async throws {
        let hw = MockFans()
        let began = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        hw.onSet = { id in
            if id == 0 { began.signal(); _ = release.wait(timeout: .now() + 2) }
        }
        let manager = try await ready(hw)
        manager.selectHigh()
        try await wait { began.wait(timeout: .now()) == .success }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.03) { release.signal() }
        manager.restoreSystemSync()
        #expect(manager.mode == .system)
        #expect(hw.channels().allSatisfy { $0.manual == false })
        manager.selectHigh()
        #expect(!manager.isBusy)
        #expect(!manager.isPolling)
    }

    @Test @MainActor func oldHelperBlocksManualAndFanlessHasNoTimer() async throws {
        let hw = MockFans(); hw.version = 5
        let manager = try await ready(hw)
        manager.selectHigh()
        #expect(!manager.isHelperReady)
        #expect(!manager.isBusy)
        #expect(!hw.events.contains { $0.hasPrefix("set/") })
        let empty = MockFans(count: 0)
        let fanless = FanManager(hardware: empty, start: false)
        fanless.checkHelper()
        fanless.setPopoverVisible(true)
        #expect(!fanless.isAvailable)
        #expect(!fanless.isPolling)
    }
}
