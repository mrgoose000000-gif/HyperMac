import Foundation
import AppKit
import Combine

@MainActor
public final class FanManager: ObservableObject {
    public static let shared = FanManager()
    public enum Mode: Equatable, Sendable { case system, medium, high, manual, curve, unknown }
    @Published public private(set) var fanCount = 0
    @Published public private(set) var minRPM = 0.0
    @Published public private(set) var maxRPM = 0.0
    @Published public private(set) var currentRPM = 0.0
    @Published public private(set) var isRPMAvailable = false
    @Published public private(set) var mode: Mode = .system
    @Published public private(set) var targetRPM = 0.0
    @Published public private(set) var isHelperReady = false
    @Published public private(set) var isBusy = false
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var safetyTripped = false
    @Published public var sliderPercent = 50.0
    @Published public var isDragging = false
    @Published public var curveProfile: FanCurveProfile = FanCurveProfile.load() {
        didSet { curveProfile.save() }
    }
    @Published public var isCurveEditorExpanded = false
    @Published public private(set) var lastCurveTempC: Double? = nil
    private var lastAppliedCurvePercent: Double? = nil

    public var isAvailable: Bool { fanCount > 0 && !channels.isEmpty && channels.allSatisfy(\.hasValidRange) }
    public var needsSafetyMonitoring: Bool { fanCount > 0 && (manualRequested || mode != .system || safetyTripped) }
    var isPolling: Bool { pollTimer != nil }
    private let core: FanControlCore
    private let queue = DispatchQueue(label: "com.hypermac.fan.control", qos: .userInitiated)
    private var channels: [FanChannel] = []
    private var token: UInt64 = 0
    private var pollTimer: Timer?
    private var pendingApply: DispatchWorkItem?
    private var isPopoverVisible = false
    private var manualRequested = false
    private var pollInFlight = false
    private var isSleeping = false
    private var shuttingDown = false
    private var ownsObservers = false

    init(hardware: any FanHardware = SMCFanHardware(), start: Bool = true) {
        core = FanControlCore(hardware: hardware)
        token = core.begin()
        if start {
            ownsObservers = true
            let nc = NSWorkspace.shared.notificationCenter
            nc.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
            nc.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
            refreshHardware(restore: true)
        }
    }
    deinit {
        pollTimer?.invalidate()
        pendingApply?.cancel()
        if ownsObservers { NSWorkspace.shared.notificationCenter.removeObserver(self) }
    }
    public func percent(forRPM rpm: Double) -> Int {
        guard maxRPM > 0, rpm.isFinite else { return 0 }
        return Int(min(max((rpm / maxRPM * 100).rounded(), 0), 100))
    }
    public var minPercent: Int { percent(forRPM: minRPM) }
    public func rpm(forPercent pct: Double) -> Double {
        guard pct.isFinite else { return minRPM }
        return min(max(maxRPM * min(max(pct, 0), 100) / 100, minRPM), maxRPM)
    }
    public var mediumRPM: Double { rpm(forPercent: 50) }
    public var highRPM: Double { rpm(forPercent: 80) }

    public func selectSystem() {
        guard !shuttingDown else { return }
        cancelPending()
        manualRequested = false
        lastAppliedCurvePercent = nil
        isBusy = fanCount > 0
        errorMessage = nil
        syncPolling()
        let captured = token, ids = channels.map(\.id), core = self.core
        queue.async { [weak self] in
            guard core.isCurrent(captured) else { return }
            let restored = core.restore(fans: ids)
            DispatchQueue.main.async {
                guard let self, core.isCurrent(captured) else { return }
                self.finishRestore(restored)
            }
        }
    }
    public func selectMedium() { lastAppliedCurvePercent = nil; request(rpm: mediumRPM, mode: .medium) }
    public func selectHigh() { lastAppliedCurvePercent = nil; request(rpm: highRPM, mode: .high) }
    public func setManual(rpm: Double) { lastAppliedCurvePercent = nil; request(rpm: rpm, mode: .manual, delay: 0.35) }

    /// Kích hoạt chế độ Đường cong nhiệt độ → tốc độ quạt (tự động điều tiết theo mẫu nhiệt thô mỗi 2.5s).
    public func selectCurve() {
        guard !shuttingDown, !isSleeping, isAvailable else { return }
        guard isHelperReady else {
            errorMessage = tr("Cần cập nhật helper để điều khiển quạt an toàn.", "Update the helper to control fans safely.")
            return
        }
        guard mode != .unknown else { errorMessage = unconfirmedMessage; return }
        guard !safetyTripped else {
            errorMessage = tr("Nhiệt độ chưa an toàn hoặc chưa đọc được cảm biến. Giữ quạt ở chế độ Hệ thống.",
                              "Temperature is unsafe or sensors are unavailable. Keep fans under system control.")
            return
        }
        cancelPending()
        mode = .curve
        isCurveEditorExpanded = true
        lastAppliedCurvePercent = nil
        errorMessage = nil
        syncPolling()
        evaluateCurveNow()
    }

    public func updateCurveNode(id: UUID, tempC: Double? = nil, speedPercent: Double? = nil) {
        var nodes = curveProfile.nodes
        guard let idx = nodes.firstIndex(where: { $0.id == id }) else { return }
        if let tempC { nodes[idx].tempC = min(max(tempC, 30), 89) }
        if let speedPercent { nodes[idx].speedPercent = min(max(speedPercent, 0), 100) }
        curveProfile = FanCurveProfile(source: curveProfile.source, nodes: nodes)
        if mode == .curve {
            lastAppliedCurvePercent = nil
            evaluateCurveNow()
        }
    }

    public func setCurveSource(_ source: FanThermalSource) {
        curveProfile.source = source
        if mode == .curve {
            lastAppliedCurvePercent = nil
            evaluateCurveNow()
        }
    }

    public func resetCurveToDefault() {
        curveProfile = .defaultProfile
        if mode == .curve {
            lastAppliedCurvePercent = nil
            evaluateCurveNow()
        }
    }

    private func evaluateCurveNow() {
        guard mode == .curve, !isBusy, !isSleeping, !shuttingDown, isAvailable else { return }
        let core = self.core, source = self.curveProfile.source, profile = self.curveProfile
        queue.async { [weak self] in
            let sample = core.hardware.temperature()
            DispatchQueue.main.async {
                guard let self, self.mode == .curve, !self.shuttingDown else { return }
                let fresh = sample?.isFresh(at: ProcessInfo.processInfo.systemUptime) == true
                guard let sample, fresh, sample.peak < 90,
                      let sourceTemp = sample.temperature(for: source) else {
                    self.safetyTripped = true
                    self.selectSystem()
                    self.errorMessage = tr("Nhiệt độ cao hoặc mất dữ liệu cảm biến: đang trả quạt về Hệ thống.",
                                           "High temperature or missing sensors: restoring automatic control.")
                    return
                }
                self.lastCurveTempC = sourceTemp
                let desiredPct = profile.targetPercent(forTempC: sourceTemp)
                guard FanCurveProfile.shouldApplyNewTarget(currentPercent: self.lastAppliedCurvePercent, desiredPercent: desiredPct) else {
                    return
                }
                self.lastAppliedCurvePercent = desiredPct
                self.request(rpm: self.rpm(forPercent: desiredPct), mode: .curve)
            }
        }
    }

    private func cancelPending() {
        pendingApply?.cancel(); pendingApply = nil
        token = core.begin()
    }
    private func request(rpm: Double, mode desired: Mode, delay: TimeInterval = 0) {
        guard !shuttingDown, !isSleeping, isAvailable, rpm.isFinite else { return }
        guard isHelperReady else {
            errorMessage = tr("Cần cập nhật helper để điều khiển quạt an toàn.", "Update the helper to control fans safely.")
            return
        }
        guard mode != .unknown else { errorMessage = unconfirmedMessage; return }
        guard !safetyTripped else {
            errorMessage = tr("Nhiệt độ chưa an toàn hoặc chưa đọc được cảm biến. Giữ quạt ở chế độ Hệ thống.",
                              "Temperature is unsafe or sensors are unavailable. Keep fans under system control.")
            return
        }
        cancelPending()
        let captured = token, snapshot = channels, ratio = maxRPM > 0 ? rpm / maxRPM : 0, core = self.core
        manualRequested = true
        isBusy = true
        errorMessage = nil
        syncPolling()
        let work = DispatchWorkItem { [weak self] in
            guard core.isCurrent(captured) else { return }
            self?.queue.async { [weak self] in
                let result = core.apply(ratio: ratio, channels: snapshot, token: captured)
                DispatchQueue.main.async {
                    guard let self, core.isCurrent(captured) else { return }
                    self.pendingApply = nil
                    self.manualRequested = false
                    self.isBusy = false
                    appLog("FanControl: operation=\(captured) result=\(result)")
                    switch result {
                    case .applied:
                        self.mode = desired
                        self.targetRPM = min(max(rpm.rounded(), self.minRPM), self.maxRPM)
                    case let .restoredAfterFailure(fan, reason):
                        self.mode = .system; self.targetRPM = 0
                        self.errorMessage = self.failureMessage(fan: fan, reason: reason)
                    case .unsafeTemperature:
                        self.mode = .system; self.targetRPM = 0
                        self.safetyTripped = true
                        self.errorMessage = tr("Nhiệt độ cao hoặc thiếu dữ liệu cảm biến. Đã trả quạt về Hệ thống.",
                                               "High temperature or missing sensor data. Automatic control restored.")
                    case .unconfirmed, .unsafeTemperatureUnconfirmed:
                        self.mode = .unknown; self.targetRPM = 0; self.safetyTripped = true
                        self.errorMessage = self.unconfirmedMessage
                    case .superseded, .automatic: break
                    }
                    self.syncPolling()
                }
            }
        }
        pendingApply = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func failureMessage(fan: Int?, reason: FanWriteFailure) -> String {
        let detail: String
        switch reason {
        case .modeWrite: detail = tr("Không ghi được chế độ thủ công", "Could not write manual mode")
        case .modeRead: detail = tr("Không đọc được chế độ quạt", "Could not read fan mode")
        case .modeIgnored: detail = tr("Quạt không chuyển sang chế độ thủ công", "Fan did not enter manual mode")
        case .testMode: detail = tr("Không bật được chế độ điều khiển SMC", "Could not enable SMC fan control")
        case .targetWrite: detail = tr("Không ghi được tốc độ", "Could not write fan speed")
        case .targetFormat: detail = tr("Không đọc được định dạng tốc độ", "Unsupported or unreadable speed format")
        case .range: detail = tr("Giới hạn tốc độ không hợp lệ", "Invalid speed limits")
        case .verification: detail = tr("Không xác nhận được chế độ hoặc tốc độ đã đặt", "Could not verify fan mode or target")
        case .helper: detail = tr("Helper không hoàn tất lệnh", "Helper command failed")
        }
        let channel = fan.map { " (F\($0))" } ?? ""
        return detail + channel + tr(". Đã trả quạt về Hệ thống.", ". Automatic control restored.")
    }

    private var unconfirmedMessage: String {
        tr("Chưa xác nhận được quạt về Hệ thống. Bấm Hệ thống để thử lại; kiểm tra helper.",
           "Could not confirm automatic fan control. Click System to retry and check the helper.")
    }
    private func finishRestore(_ confirmed: Bool) {
        isBusy = false; manualRequested = false; targetRPM = 0
        mode = confirmed ? .system : .unknown
        if !confirmed { errorMessage = unconfirmedMessage }
        else if !safetyTripped { errorMessage = nil }
        syncPolling()
    }
    public func installHelperIfNeeded() {
        guard !isHelperReady else { return }
        BatteryManager.shared.installHelper(enableBatteryProtection: false) { [weak self] _ in
            Task { @MainActor in self?.refreshHardware(restore: true) }
        }
    }
    public func checkHelper() { refreshHardware(restore: false) }

    private func refreshHardware(restore: Bool) {
        let captured = token, core = self.core
        queue.async { [weak self] in
            let list = core.hardware.channels()
            let version = list.isEmpty ? 0 : core.hardware.helperVersion()
            let confirmed = restore && !list.isEmpty ? core.restore(fans: list.map(\.id)) : nil
            DispatchQueue.main.async {
                guard let self, core.isCurrent(captured) else { return }
                self.publish(list)
                self.isHelperReady = version >= PrivilegedHelper.requiredFanVersion
                if let confirmed { self.finishRestore(confirmed) }
                self.syncPolling()
            }
        }
    }
    private func publish(_ list: [FanChannel]) {
        if list.isEmpty && fanCount > 0 { isRPMAvailable = false; return }
        channels = list
        fanCount = list.count
        minRPM = list.first?.minimum.isFinite == true ? list[0].minimum : 0
        maxRPM = list.first?.maximum.isFinite == true ? list[0].maximum : 0
        let values = list.compactMap(\.actual)
        isRPMAvailable = !list.isEmpty && values.count == list.count
        if isRPMAvailable { currentRPM = values.reduce(0, +) / Double(values.count) }
    }
    public func setPopoverVisible(_ visible: Bool) {
        isPopoverVisible = visible
        if visible {
            if fanCount == 0 { refreshHardware(restore: true) }
            else { poll() }
        }
        syncPolling()
    }
    private func syncPolling() {
        let needed = !shuttingDown && !isSleeping && fanCount > 0 && (isPopoverVisible || isBusy || needsSafetyMonitoring)
        guard needed else { pollTimer?.invalidate(); pollTimer = nil; return }
        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }
    func poll() {
        guard !pollInFlight, !isBusy, !isSleeping, !shuttingDown, fanCount > 0 else { return }
        pollInFlight = true
        let captured = token, core = self.core
        let needsSafety = needsSafetyMonitoring
        queue.async { [weak self] in
            let list = core.hardware.channels()
            let sample = needsSafety ? core.hardware.temperature() : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.pollInFlight = false
                guard core.isCurrent(captured) else { return }
                self.publish(list)
                if needsSafety {
                    let fresh = sample?.isFresh(at: ProcessInfo.processInfo.systemUptime) == true
                    let peak = sample?.peak ?? 125
                    let validTelemetry = !list.isEmpty && list.allSatisfy { $0.hasValidRange && $0.actual != nil && $0.manual != nil }
                    if !fresh || peak >= 90 || !validTelemetry {
                        self.safetyTripped = true
                        if self.mode != .system {
                            self.selectSystem()
                            self.errorMessage = tr("Nhiệt độ cao hoặc mất dữ liệu cảm biến: đang trả quạt về Hệ thống.",
                                                   "High temperature or missing sensors: restoring automatic control.")
                        }
                    } else {
                        if peak < 80, self.safetyTripped {
                            self.safetyTripped = false
                            if self.mode == .system { self.errorMessage = nil }
                        }
                        if self.mode == .curve, let sample,
                           let srcTemp = sample.temperature(for: self.curveProfile.source) {
                            self.lastCurveTempC = srcTemp
                            let desiredPct = self.curveProfile.targetPercent(forTempC: srcTemp)
                            if FanCurveProfile.shouldApplyNewTarget(currentPercent: self.lastAppliedCurvePercent, desiredPercent: desiredPct) {
                                self.lastAppliedCurvePercent = desiredPct
                                self.request(rpm: self.rpm(forPercent: desiredPct), mode: .curve)
                            }
                        }
                    }
                }
                self.syncPolling()
            }
        }
    }

    /// Drain older writes on the SAME queue before the final auto command. No callback waits on main.
    public func restoreSystemSync() {
        shuttingDown = true
        stopAndRestoreSync()
    }
    private func stopAndRestoreSync() {
        cancelPending()
        manualRequested = false
        pollTimer?.invalidate(); pollTimer = nil
        let core = self.core
        let knownIDs = channels.map(\.id)
        let confirmed = queue.sync {
            let ids = Array(Set(knownIDs + core.hardware.channels().map(\.id))).sorted()
            return core.restore(fans: ids)
        }
        isBusy = false; targetRPM = 0; mode = confirmed ? .system : .unknown
        if !confirmed { errorMessage = unconfirmedMessage; appLog("⚠️ FanControl: chưa xác nhận trả quạt về tự động.") }
    }
    @objc private func willSleep() { isSleeping = true; stopAndRestoreSync() }
    @objc private func didWake() { isSleeping = false; refreshHardware(restore: true) }

    nonisolated static func parseFloat(_ text: String) -> Double {
        guard let end = text.range(of: "]") else { return 0 }
        return Double(text[end.upperBound...].trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "") ?? 0
    }
}
