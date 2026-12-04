import Foundation
import AppKit
import CoreAudio
import AudioToolbox
import Darwin
import Combine

// MARK: - Pure Real-Time Safe Audio DSP (Lock-Free, Zero Allocations)

public enum AppAudioDSP {
    @inline(__always)
    private static func shapeSample(_ sample: Float, gain: Float) -> Float {
        let scaled = sample * gain
        if gain > 1.0 {
            // Soft-knee limiter above +/-0.85 prevents harsh digital clipping during 100%-200% boost.
            if scaled > 0.85 {
                return 0.85 + 0.15 * tanhf((scaled - 0.85) / 0.15)
            } else if scaled < -0.85 {
                return -0.85 + 0.15 * tanhf((scaled + 0.85) / 0.15)
            }
            return scaled
        }
        return max(-1.0, min(1.0, scaled))
    }

    /// Applies smooth gain ramping (prevents zipper clicks) and soft-clipping when boosting > 100%.
    /// Safe to call directly inside a CoreAudio real-time IOProc callback.
    @inline(__always)
    public static func processFloat32Buffer(
        input: UnsafePointer<Float>,
        output: UnsafeMutablePointer<Float>,
        sampleCount: Int,
        startGain: Float,
        targetGain: Float
    ) -> Float {
        guard sampleCount > 0 else { return targetGain }
        if startGain == 0 && targetGain == 0 {
            output.initialize(repeating: 0, count: sampleCount)
            return 0
        }
        let step = (targetGain - startGain) / Float(sampleCount)
        var gain = startGain
        for i in 0..<sampleCount {
            gain += step
            output[i] = shapeSample(input[i], gain: gain)
        }
        return targetGain
    }

    /// Channel-aware interleaved Float32 DSP (handles Stereo->Stereo, Stereo->Mono AirPods HFP,
    /// Mono->Stereo, and Stereo->Multi-Channel DAC/HDMI without pitch/speed distortion).
    @inline(__always)
    public static func processInterleavedFrames(
        input: UnsafePointer<Float>,
        inChannels: Int,
        output: UnsafeMutablePointer<Float>,
        outChannels: Int,
        frameCount: Int,
        startGain: Float,
        targetGain: Float
    ) -> Float {
        guard frameCount > 0, inChannels > 0, outChannels > 0 else { return targetGain }
        if inChannels == outChannels {
            return processFloat32Buffer(
                input: input,
                output: output,
                sampleCount: frameCount * outChannels,
                startGain: startGain,
                targetGain: targetGain
            )
        }
        if startGain == 0 && targetGain == 0 {
            output.initialize(repeating: 0, count: frameCount * outChannels)
            return 0
        }
        let step = (targetGain - startGain) / Float(frameCount)
        var gain = startGain
        for f in 0..<frameCount {
            gain += step
            let inBase = f * inChannels
            let outBase = f * outChannels
            if outChannels == 1 {
                // Downmix Stereo/Multi-channel -> Mono (e.g. AirPods Bluetooth HFP call mode)
                let mono = inChannels >= 2 ? 0.5 * (input[inBase] + input[inBase + 1]) : input[inBase]
                output[outBase] = shapeSample(mono, gain: gain)
            } else if inChannels == 1 {
                // Upmix Mono -> Stereo/Multi-channel (L+R duplicated, extra channels silent)
                let sample = shapeSample(input[inBase], gain: gain)
                output[outBase] = sample
                output[outBase + 1] = sample
                if outChannels > 2 {
                    for c in 2..<outChannels {
                        output[outBase + c] = 0
                    }
                }
            } else {
                // Stereo -> Multi-channel (e.g. 4/6/8-ch DAC or HDMI): map L/R and zero extra channels
                let copyCh = min(inChannels, outChannels)
                for c in 0..<copyCh {
                    output[outBase + c] = shapeSample(input[inBase + c], gain: gain)
                }
                if outChannels > copyCh {
                    for c in copyCh..<outChannels {
                        output[outBase + c] = 0
                    }
                }
            }
        }
        return targetGain
    }
}

// MARK: - App Audio Item Model

public struct AudioAppItem: Identifiable, Equatable {
    public let id: String // Stable app key (bundleID or "pid:\(pid)")
    public let name: String
    public let bundleID: String?
    public let icon: NSImage
    public let processObjectIDs: [AudioObjectID]
    public var isPlayingAudio: Bool
    public var volume: Float // 0.0 ... 2.0 (1.0 = 100% native)
    public var isMuted: Bool

    public var isModified: Bool {
        isMuted || abs(volume - 1.0) > 0.005
    }

    public var effectiveGain: Float {
        isMuted ? 0.0 : max(0.0, min(2.0, volume))
    }

    public static func == (lhs: AudioAppItem, rhs: AudioAppItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.name == rhs.name &&
        lhs.processObjectIDs == rhs.processObjectIDs &&
        lhs.isPlayingAudio == rhs.isPlayingAudio &&
        abs(lhs.volume - rhs.volume) < 0.001 &&
        lhs.isMuted == rhs.isMuted
    }
}

// MARK: - Real-Time Lock-Free Gain State Box

private final class AtomicGainBox: @unchecked Sendable {
    private let targetPtr: UnsafeMutablePointer<Float>
    private let currentPtr: UnsafeMutablePointer<Float>

    init(initialGain: Float) {
        targetPtr = UnsafeMutablePointer<Float>.allocate(capacity: 1)
        currentPtr = UnsafeMutablePointer<Float>.allocate(capacity: 1)
        targetPtr.initialize(to: initialGain)
        currentPtr.initialize(to: initialGain)
    }

    deinit {
        targetPtr.deinitialize(count: 1)
        currentPtr.deinitialize(count: 1)
        targetPtr.deallocate()
        currentPtr.deallocate()
    }

    func setTarget(_ value: Float) {
        targetPtr.pointee = value
    }

    @inline(__always)
    func render(inData: UnsafePointer<AudioBufferList>, outData: UnsafeMutablePointer<AudioBufferList>) {
        let inList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
        let outList = UnsafeMutableAudioBufferListPointer(outData)
        let target = targetPtr.pointee
        let startGain = currentPtr.pointee
        var lastGain = startGain

        // Case 1: Single interleaved buffer on both sides (standard CoreAudio stereo/mono/multi-ch)
        if inList.count == 1 && outList.count == 1 {
            let inBuf = inList[0]
            let outBuf = outList[0]
            if let inRaw = inBuf.mData, let outRaw = outBuf.mData {
                let inCh = max(1, Int(inBuf.mNumberChannels))
                let outCh = max(1, Int(outBuf.mNumberChannels))
                let inFrames = Int(inBuf.mDataByteSize) / (MemoryLayout<Float>.size * inCh)
                let outFrames = Int(outBuf.mDataByteSize) / (MemoryLayout<Float>.size * outCh)
                let frames = min(inFrames, outFrames)
                if frames > 0 {
                    lastGain = AppAudioDSP.processInterleavedFrames(
                        input: inRaw.assumingMemoryBound(to: Float.self),
                        inChannels: inCh,
                        output: outRaw.assumingMemoryBound(to: Float.self),
                        outChannels: outCh,
                        frameCount: frames,
                        startGain: startGain,
                        targetGain: target
                    )
                    outList[0].mDataByteSize = UInt32(frames * outCh * MemoryLayout<Float>.size)
                }
            }
            currentPtr.pointee = lastGain
            return
        }

        // Case 2: Interleaved input (e.g. stereo tap) -> Non-interleaved planar output buffers
        if inList.count == 1 && outList.count > 1 {
            let inBuf = inList[0]
            let inCh = max(1, Int(inBuf.mNumberChannels))
            if let inRaw = inBuf.mData {
                let inPtr = inRaw.assumingMemoryBound(to: Float.self)
                let inFrames = Int(inBuf.mDataByteSize) / (MemoryLayout<Float>.size * inCh)
                for b in 0..<outList.count {
                    guard let outRaw = outList[b].mData else { continue }
                    let outPtr = outRaw.assumingMemoryBound(to: Float.self)
                    let outFrames = Int(outList[b].mDataByteSize) / MemoryLayout<Float>.size
                    let frames = min(inFrames, outFrames)
                    if b < inCh && frames > 0 {
                        let step = (target - startGain) / Float(frames)
                        var gain = startGain
                        for f in 0..<frames {
                            gain += step
                            let s = inPtr[f * inCh + b] * gain
                            if gain > 1.0 {
                                if s > 0.85 { outPtr[f] = 0.85 + 0.15 * tanhf((s - 0.85) / 0.15) }
                                else if s < -0.85 { outPtr[f] = -0.85 + 0.15 * tanhf((s + 0.85) / 0.15) }
                                else { outPtr[f] = s }
                            } else {
                                outPtr[f] = max(-1.0, min(1.0, s))
                            }
                        }
                        lastGain = target
                        outList[b].mDataByteSize = UInt32(frames * MemoryLayout<Float>.size)
                    } else {
                        memset(outRaw, 0, Int(outList[b].mDataByteSize))
                    }
                }
            }
            currentPtr.pointee = lastGain
            return
        }

        // Case 3: Non-interleaved planar input -> Mono single buffer (downmix L+R)
        if inList.count >= 2 && outList.count == 1 && outList[0].mNumberChannels == 1 {
            if let lRaw = inList[0].mData, let rRaw = inList[1].mData, let outRaw = outList[0].mData {
                let lPtr = lRaw.assumingMemoryBound(to: Float.self)
                let rPtr = rRaw.assumingMemoryBound(to: Float.self)
                let outPtr = outRaw.assumingMemoryBound(to: Float.self)
                let lFrames = Int(inList[0].mDataByteSize) / MemoryLayout<Float>.size
                let rFrames = Int(inList[1].mDataByteSize) / MemoryLayout<Float>.size
                let oFrames = Int(outList[0].mDataByteSize) / MemoryLayout<Float>.size
                let frames = min(min(lFrames, rFrames), oFrames)
                if frames > 0 {
                    let step = (target - startGain) / Float(frames)
                    var gain = startGain
                    for f in 0..<frames {
                        gain += step
                        let s = 0.5 * (lPtr[f] + rPtr[f]) * gain
                        if gain > 1.0 {
                            if s > 0.85 { outPtr[f] = 0.85 + 0.15 * tanhf((s - 0.85) / 0.15) }
                            else if s < -0.85 { outPtr[f] = -0.85 + 0.15 * tanhf((s + 0.85) / 0.15) }
                            else { outPtr[f] = s }
                        } else {
                            outPtr[f] = max(-1.0, min(1.0, s))
                        }
                    }
                    lastGain = target
                    outList[0].mDataByteSize = UInt32(frames * MemoryLayout<Float>.size)
                }
            }
            currentPtr.pointee = lastGain
            return
        }

        // Case 4: Matching planar buffers (non-interleaved -> non-interleaved)
        let bufferCount = min(inList.count, outList.count)
        for b in 0..<bufferCount {
            let inBuf = inList[b]
            let outBuf = outList[b]
            guard let inRaw = inBuf.mData, let outRaw = outBuf.mData else { continue }
            let bytes = min(Int(inBuf.mDataByteSize), Int(outBuf.mDataByteSize))
            let sampleCount = bytes / MemoryLayout<Float>.size
            guard sampleCount > 0 else { continue }

            let inPtr = inRaw.assumingMemoryBound(to: Float.self)
            let outPtr = outRaw.assumingMemoryBound(to: Float.self)
            lastGain = AppAudioDSP.processFloat32Buffer(
                input: inPtr,
                output: outPtr,
                sampleCount: sampleCount,
                startGain: startGain,
                targetGain: target
            )
            outList[b].mDataByteSize = UInt32(sampleCount * MemoryLayout<Float>.size)
        }
        // Zero any extra output buffers if present
        if outList.count > bufferCount {
            for b in bufferCount..<outList.count {
                if let outRaw = outList[b].mData {
                    memset(outRaw, 0, Int(outList[b].mDataByteSize))
                }
            }
        }
        currentPtr.pointee = lastGain
    }
}

// MARK: - CoreAudio Process Tap Session (macOS 14.2+)

@available(macOS 14.2, *)
private final class CoreAudioProcessTapSession {
    let appKey: String
    let processObjectIDs: [AudioObjectID]
    let outputDeviceUID: String

    private var tapID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private let gainBox: AtomicGainBox
    private var isRunning = false

    init(appKey: String, appName: String, processObjectIDs: [AudioObjectID], outputDeviceUID: String, initialGain: Float) throws {
        self.appKey = appKey
        self.processObjectIDs = processObjectIDs
        self.outputDeviceUID = outputDeviceUID
        self.gainBox = AtomicGainBox(initialGain: initialGain)

        try start(appName: appName)
    }

    deinit {
        stop()
    }

    func updateGain(_ gain: Float) {
        gainBox.setTarget(gain)
    }

    private func start(appName: String) throws {
        // 1. Create private stereo Process Tap that mutes only this app's original output
        let tapDesc = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        tapDesc.name = "HyperMac Mixer - \(appName)"
        tapDesc.isPrivate = true
        tapDesc.muteBehavior = .mutedWhenTapped

        var createdTapID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &createdTapID)
        guard tapStatus == noErr, createdTapID != AudioObjectID(kAudioObjectUnknown) else {
            throw NSError(
                domain: "HyperMacAudioTap",
                code: Int(tapStatus),
                userInfo: [NSLocalizedDescriptionKey: "AudioHardwareCreateProcessTap failed (\(tapStatus))"]
            )
        }
        self.tapID = createdTapID

        // 2. Read Tap UID
        guard let tapUID = CoreAudioHelpers.copyStringProperty(
            objectID: createdTapID,
            selector: kAudioTapPropertyUID
        ) else {
            stop()
            throw NSError(domain: "HyperMacAudioTap", code: -1, userInfo: [NSLocalizedDescriptionKey: "Missing tap UID"])
        }

        // 3. Create private Aggregate Device pairing real default output + Process Tap
        let aggUID = "com.opensource.hypermac.agg.\(UUID().uuidString)"
        let aggDesc: [String: Any] = [
            kAudioAggregateDeviceNameKey: "HyperMac Audio Tap",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceMainSubDeviceKey: outputDeviceUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [
                    kAudioSubDeviceUIDKey: outputDeviceUID,
                    kAudioSubDeviceDriftCompensationKey: false,
                ]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapUID,
                    kAudioSubTapDriftCompensationKey: true,
                ]
            ],
        ]

        var aggID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
        let aggStatus = AudioHardwareCreateAggregateDevice(aggDesc as CFDictionary, &aggID)
        guard aggStatus == noErr, aggID != AudioObjectID(kAudioObjectUnknown) else {
            stop()
            throw NSError(
                domain: "HyperMacAudioTap",
                code: Int(aggStatus),
                userInfo: [NSLocalizedDescriptionKey: "AudioHardwareCreateAggregateDevice failed (\(aggStatus))"]
            )
        }
        self.aggregateDeviceID = aggID

        // 4. Attach lock-free IOProc that scales tapped audio and outputs to default device
        let box = self.gainBox
        var procID: AudioDeviceIOProcID?
        let ioStatus = AudioDeviceCreateIOProcIDWithBlock(&procID, aggID, nil) { _, inInputData, _, outOutputData, _ in
            box.render(inData: inInputData, outData: outOutputData)
        }
        guard ioStatus == noErr, let validProcID = procID else {
            stop()
            throw NSError(
                domain: "HyperMacAudioTap",
                code: Int(ioStatus),
                userInfo: [NSLocalizedDescriptionKey: "AudioDeviceCreateIOProcIDWithBlock failed (\(ioStatus))"]
            )
        }
        self.ioProcID = validProcID

        let startStatus = AudioDeviceStart(aggID, validProcID)
        guard startStatus == noErr else {
            stop()
            throw NSError(
                domain: "HyperMacAudioTap",
                code: Int(startStatus),
                userInfo: [NSLocalizedDescriptionKey: "AudioDeviceStart failed (\(startStatus))"]
            )
        }
        self.isRunning = true
    }

    func stop() {
        if isRunning, aggregateDeviceID != AudioObjectID(kAudioObjectUnknown), let proc = ioProcID {
            _ = AudioDeviceStop(aggregateDeviceID, proc)
            isRunning = false
        }
        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown), let proc = ioProcID {
            _ = AudioDeviceDestroyIOProcID(aggregateDeviceID, proc)
            ioProcID = nil
        }
        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown) {
            _ = AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != AudioObjectID(kAudioObjectUnknown) {
            _ = AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }
}

// MARK: - CoreAudio Low-Level Property Helpers

private enum CoreAudioHelpers {
    static func defaultOutputDeviceID() -> AudioDeviceID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var devID: AudioDeviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID)
        guard status == noErr, devID != AudioDeviceID(kAudioObjectUnknown) else { return nil }
        return devID
    }

    static func copyStringProperty(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &cfStr)
        guard status == noErr, let str = cfStr?.takeRetainedValue() else { return nil }
        return str as String
    }

    static func readUInt32Property(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> UInt32? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &val)
        return status == noErr ? val : nil
    }

    static func readPIDProperty(objectID: AudioObjectID) -> pid_t? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pid: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        let status = AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &pid)
        return status == noErr ? pid : nil
    }

    static func allAudioProcessObjectIDs() -> [AudioObjectID] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var ids = [AudioObjectID](repeating: 0, count: count)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize, &ids)
        return status == noErr ? ids : []
    }

    static func parentPID(of pid: pid_t) -> pid_t {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        let ret = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size)
        guard ret == size else { return 0 }
        return pid_t(info.pbi_ppid)
    }

    /// Walks up the process tree (max 4 hops) so helper processes (e.g., Chrome Audio Helper, WebKit GPU)
    /// resolve cleanly to their user-facing parent application.
    static func resolveOwningApplication(pid: pid_t) -> NSRunningApplication? {
        var current = pid
        var fallback: NSRunningApplication?
        for _ in 0..<5 {
            guard current > 1 else { break }
            if let app = NSRunningApplication(processIdentifier: current) {
                if fallback == nil { fallback = app }
                if app.activationPolicy == .regular {
                    return app
                }
            }
            let parent = parentPID(of: current)
            if parent <= 1 || parent == current { break }
            current = parent
        }
        return fallback
    }
}

// MARK: - App Audio Mixer Manager

@MainActor
public final class AppAudioMixerManager: ObservableObject {
    public static let shared = AppAudioMixerManager()

    @Published public var apps: [AudioAppItem] = []
    @Published public var isExpanded: Bool = true {
        didSet {
            UserDefaults.standard.set(isExpanded, forKey: "audio_mixer_expanded")
        }
    }
    @Published public var errorMessage: String? = nil
    @Published public var defaultOutputName: String = ""

    public var isSupportedOS: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    public var activeModifiedCount: Int {
        apps.filter(\.isModified).count
    }

    private var savedSettings: [String: (volume: Float, isMuted: Bool)] = [:]
    private var activeTapSessions: [String: AnyObject] = [:] // holds CoreAudioProcessTapSession on macOS 14.2+
    private var isPopoverVisible = false
    private var isLicenseLocked = false
    private var listenersInstalled = false
    private var processListListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultOutputListenerBlock: AudioObjectPropertyListenerBlock?
    private var popoverRefreshTimer: Timer?

    private init() {
        if UserDefaults.standard.object(forKey: "audio_mixer_expanded") != nil {
            self.isExpanded = UserDefaults.standard.bool(forKey: "audio_mixer_expanded")
        }
        refreshDefaultOutputName()
    }

    // MARK: - Lifecycle

    public func setPopoverVisible(_ visible: Bool) {
        isPopoverVisible = visible
        if visible {
            refreshDefaultOutputName()
            refreshAudioApps()
            installAudioListenersIfNeeded()
            startPopoverRefreshTimer()
        } else {
            stopPopoverRefreshTimer()
            if activeTapSessions.isEmpty {
                removeAudioListeners()
            }
        }
    }

    public func setLicenseLocked(_ locked: Bool) {
        isLicenseLocked = locked
        if locked {
            teardownAllTapsSync()
        }
    }

    public func teardownAllTapsSync() {
        stopPopoverRefreshTimer()
        if #available(macOS 14.2, *) {
            for (_, obj) in activeTapSessions {
                if let session = obj as? CoreAudioProcessTapSession {
                    session.stop()
                }
            }
        }
        activeTapSessions.removeAll()
        savedSettings.removeAll()
        for i in apps.indices {
            apps[i].volume = 1.0
            apps[i].isMuted = false
        }
        if !isPopoverVisible {
            removeAudioListeners()
        }
    }

    // MARK: - User Controls

    public func setVolume(_ volume: Float, for appID: String) {
        guard !isLicenseLocked else { return }
        let clamped = max(0.0, min(2.0, volume))
        let prev = savedSettings[appID] ?? (volume: 1.0, isMuted: false)
        // Automatically unmute if user drags slider up from 0 while muted
        let nextMuted = (clamped > 0.01 && prev.isMuted) ? false : prev.isMuted
        savedSettings[appID] = (volume: clamped, isMuted: nextMuted)
        if let idx = apps.firstIndex(where: { $0.id == appID }) {
            apps[idx].volume = clamped
            apps[idx].isMuted = nextMuted
            syncTap(for: apps[idx])
        }
    }

    public func toggleMute(for appID: String) {
        guard !isLicenseLocked else { return }
        let prev = savedSettings[appID] ?? (volume: 1.0, isMuted: false)
        let nextMuted = !prev.isMuted
        savedSettings[appID] = (volume: prev.volume, isMuted: nextMuted)
        if let idx = apps.firstIndex(where: { $0.id == appID }) {
            apps[idx].isMuted = nextMuted
            syncTap(for: apps[idx])
        }
    }

    public func resetApp(_ appID: String) {
        savedSettings.removeValue(forKey: appID)
        if let idx = apps.firstIndex(where: { $0.id == appID }) {
            apps[idx].volume = 1.0
            apps[idx].isMuted = false
            syncTap(for: apps[idx])
        }
    }

    public func resetAll() {
        errorMessage = nil
        teardownAllTapsSync()
        refreshAudioApps()
    }

    public func openAudioCapturePrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Process Discovery & Tap Synchronization

    public func refreshAudioApps() {
        guard isSupportedOS else { return }
        let myPID = ProcessInfo.processInfo.processIdentifier
        let rawProcessObjects = CoreAudioHelpers.allAudioProcessObjectIDs()

        struct GroupAccumulator {
            let id: String
            let name: String
            let bundleID: String?
            let icon: NSImage
            var objectIDs: [AudioObjectID]
            var isRunningOutput: Bool
        }

        var grouped: [String: GroupAccumulator] = [:]

        for objID in rawProcessObjects {
            guard let pid = CoreAudioHelpers.readPIDProperty(objectID: objID), pid > 0, pid != myPID else {
                continue
            }
            let isRunning = (CoreAudioHelpers.readUInt32Property(objectID: objID, selector: kAudioProcessPropertyIsRunningOutput) ?? 0) != 0
            let procBundleID = CoreAudioHelpers.copyStringProperty(objectID: objID, selector: kAudioProcessPropertyBundleID)
            let owner = CoreAudioHelpers.resolveOwningApplication(pid: pid)

            // Skip system daemons without a user-facing app unless they are actively producing audio and have a saved override
            guard let app = owner, app.activationPolicy == .regular else {
                continue
            }

            let appBundle = app.bundleIdentifier ?? procBundleID
            let key = appBundle ?? "pid:\(app.processIdentifier)"
            let hasSavedOverride = savedSettings[key].map { $0.isMuted || abs($0.volume - 1.0) > 0.005 } ?? false

            // Only show apps currently outputting audio OR with an active custom volume/mute setting
            guard isRunning || hasSavedOverride else { continue }

            if var existing = grouped[key] {
                if !existing.objectIDs.contains(objID) {
                    existing.objectIDs.append(objID)
                }
                existing.isRunningOutput = existing.isRunningOutput || isRunning
                grouped[key] = existing
            } else {
                let name = app.localizedName ?? appBundle ?? "App"
                let icon = app.icon ?? NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: nil)!
                grouped[key] = GroupAccumulator(
                    id: key,
                    name: name,
                    bundleID: appBundle,
                    icon: icon,
                    objectIDs: [objID],
                    isRunningOutput: isRunning
                )
            }
        }

        let nextApps: [AudioAppItem] = grouped.values
            .map { acc in
                let saved = savedSettings[acc.id] ?? (volume: 1.0, isMuted: false)
                return AudioAppItem(
                    id: acc.id,
                    name: acc.name,
                    bundleID: acc.bundleID,
                    icon: acc.icon,
                    processObjectIDs: acc.objectIDs.sorted(),
                    isPlayingAudio: acc.isRunningOutput,
                    volume: saved.volume,
                    isMuted: saved.isMuted
                )
            }
            .sorted { a, b in
                if a.isPlayingAudio != b.isPlayingAudio { return a.isPlayingAudio }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }

        self.apps = nextApps

        // Reconcile active taps (teardown apps that quit, update taps whose helper PIDs changed)
        let validKeys = Set(nextApps.map(\.id))
        let staleKeys = activeTapSessions.keys.filter { !validKeys.contains($0) }
        for k in staleKeys {
            stopTap(forKey: k)
        }
        for app in nextApps {
            if app.isModified {
                syncTap(for: app)
            }
        }
    }

    private func syncTap(for app: AudioAppItem) {
        guard #available(macOS 14.2, *) else { return }

        if !app.isModified {
            stopTap(forKey: app.id)
            if activeTapSessions.isEmpty && !isPopoverVisible {
                removeAudioListeners()
            }
            return
        }

        guard let outputDevID = CoreAudioHelpers.defaultOutputDeviceID(),
              let outputUID = CoreAudioHelpers.copyStringProperty(objectID: outputDevID, selector: kAudioDevicePropertyDeviceUID) else {
            errorMessage = tr("Không tìm thấy thiết bị phát âm thanh mặc định.", "No default audio output device found.")
            return
        }

        if let existing = activeTapSessions[app.id] as? CoreAudioProcessTapSession,
           existing.processObjectIDs == app.processObjectIDs,
           existing.outputDeviceUID == outputUID {
            existing.updateGain(app.effectiveGain)
            return
        }

        stopTap(forKey: app.id)
        installAudioListenersIfNeeded()

        do {
            let session = try CoreAudioProcessTapSession(
                appKey: app.id,
                appName: app.name,
                processObjectIDs: app.processObjectIDs,
                outputDeviceUID: outputUID,
                initialGain: app.effectiveGain
            )
            activeTapSessions[app.id] = session
            errorMessage = nil
            appLog("🔊 AudioMixer: Started process tap for \(app.name) (gain=\(Int(app.effectiveGain * 100))%)")
        } catch {
            errorMessage = tr(
                "Cần cấp quyền Ghi âm thanh hệ thống cho HyperMac trong Cài đặt hệ thống.",
                "Grant System Audio Recording permission to HyperMac in System Settings."
            )
            appLog("⚠️ AudioMixer: Could not start tap for \(app.name): \(error.localizedDescription)")
        }
    }

    private func stopTap(forKey key: String) {
        if #available(macOS 14.2, *),
           let existing = activeTapSessions.removeValue(forKey: key) as? CoreAudioProcessTapSession {
            existing.stop()
        }
    }

    private func rebuildAllActiveTapsForNewOutputDevice() {
        refreshDefaultOutputName()
        guard !activeTapSessions.isEmpty else { return }
        for app in apps where app.isModified {
            syncTap(for: app)
        }
    }

    private func refreshDefaultOutputName() {
        guard let devID = CoreAudioHelpers.defaultOutputDeviceID() else {
            defaultOutputName = ""
            return
        }
        defaultOutputName = CoreAudioHelpers.copyStringProperty(objectID: devID, selector: kAudioObjectPropertyName) ?? ""
    }

    // MARK: - Event-Driven CoreAudio Listeners (Zero Idle Polling)

    private func installAudioListenersIfNeeded() {
        guard !listenersInstalled else { return }
        listenersInstalled = true

        var procAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let procBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.refreshAudioApps()
            }
        }
        processListListenerBlock = procBlock
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &procAddr, DispatchQueue.main, procBlock)

        var outAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let outBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.rebuildAllActiveTapsForNewOutputDevice()
            }
        }
        defaultOutputListenerBlock = outBlock
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &outAddr, DispatchQueue.main, outBlock)
    }

    private func removeAudioListeners() {
        guard listenersInstalled else { return }
        listenersInstalled = false

        if let procBlock = processListListenerBlock {
            var procAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyProcessObjectList,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &procAddr, DispatchQueue.main, procBlock)
            processListListenerBlock = nil
        }

        if let outBlock = defaultOutputListenerBlock {
            var outAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &outAddr, DispatchQueue.main, outBlock)
            defaultOutputListenerBlock = nil
        }
    }

    private func startPopoverRefreshTimer() {
        stopPopoverRefreshTimer()
        // Lightweight 2s refresh ONLY while popover is open so newly playing YouTube/Spotify apps appear instantly.
        popoverRefreshTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAudioApps()
            }
        }
    }

    private func stopPopoverRefreshTimer() {
        popoverRefreshTimer?.invalidate()
        popoverRefreshTimer = nil
    }
}

