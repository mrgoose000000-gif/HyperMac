// SPDX-License-Identifier: GPL-3.0-only
import ColorSync
import CoreGraphics
import Foundation

struct DisplayGammaTable: Equatable, Sendable {
    let red: [CGGammaValue]
    let green: [CGGammaValue]
    let blue: [CGGammaValue]

    static func colorSync(for displayID: CGDirectDisplayID) -> Self? {
        guard let profile = ColorSyncProfileCreateWithDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return colorSync(profile: profile)
    }

    static func colorSync(profile: ColorSyncProfile) -> Self? {
        var count = 0
        if let data = ColorSyncProfileCreateDisplayTransferTablesFromVCGT(profile, &count)?.takeRetainedValue() {
            return Self(calibrationData: data as Data, samplesPerChannel: count)
        }
        var redMin: Float = 0, redMax: Float = 0, redGamma: Float = 0
        var greenMin: Float = 0, greenMax: Float = 0, greenGamma: Float = 0
        var blueMin: Float = 0, blueMax: Float = 0, blueGamma: Float = 0
        if ColorSyncProfileGetDisplayTransferFormulaFromVCGT(profile,
            &redMin, &redMax, &redGamma, &greenMin, &greenMax, &greenGamma, &blueMin, &blueMax, &blueGamma) {
            guard let red = channel(minimum: redMin, maximum: redMax, gamma: redGamma),
                  let green = channel(minimum: greenMin, maximum: greenMax, gamma: greenGamma),
                  let blue = channel(minimum: blueMin, maximum: blueMax, gamma: blueGamma) else { return nil }
            return Self(red: red, green: green, blue: blue)
        }
        // Display colour conversion still uses the ICC profile. A profile without
        // video-card calibration uses an identity hardware transfer table.
        guard !ColorSyncProfileContainsTag(profile, "vcgt" as CFString) else { return nil }
        let ramp = (0..<256).map { CGGammaValue($0) / 255 }
        return Self(red: ramp, green: ramp, blue: ramp)
    }

    private static func channel(minimum: Float, maximum: Float, gamma: Float) -> [CGGammaValue]? {
        guard minimum.isFinite, maximum.isFinite, gamma.isFinite,
              minimum >= 0, maximum <= 1, maximum > minimum, gamma > 0 else { return nil }
        return (0..<256).map { minimum + (maximum - minimum) * pow(Float($0) / 255, gamma) }
    }

    init(red: [CGGammaValue], green: [CGGammaValue], blue: [CGGammaValue]) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init?(calibrationData: Data, samplesPerChannel count: Int) {
        guard count >= 2, count <= calibrationData.count / (3 * MemoryLayout<CGGammaValue>.size) else { return nil }
        var values = [CGGammaValue](repeating: 0, count: count * 3)
        let bytes = count * 3 * MemoryLayout<CGGammaValue>.size
        _ = values.withUnsafeMutableBytes { calibrationData.copyBytes(to: $0, count: bytes) }
        guard values.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return nil }
        self.init(red: Array(values[..<count]), green: Array(values[count..<(2 * count)]), blue: Array(values[(2 * count)...]))
    }

    func scaled(to brightness: Double) -> Self {
        let factor = CGGammaValue(max(0.15, min(1, brightness)))
        return Self(red: red.map { $0 * factor }, green: green.map { $0 * factor }, blue: blue.map { $0 * factor })
    }

    func apply(to displayID: CGDirectDisplayID) -> CGError {
        CGSetDisplayTransferByTable(displayID, UInt32(red.count), red, green, blue)
    }
}
