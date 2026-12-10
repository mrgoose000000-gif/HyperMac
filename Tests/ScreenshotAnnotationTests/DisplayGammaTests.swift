import ColorSync
import CoreGraphics
import Foundation
import Testing
@testable import HyperMac

struct DisplayGammaTests {
    private func calibratedProfile() throws -> ColorSyncProfile {
        let base = try #require(ColorSyncProfileCreateWithName("com.apple.ColorSync.sRGB" as CFString)?.takeRetainedValue())
        let profile = try #require(ColorSyncProfileCreateMutableCopy(base)?.takeRetainedValue())
        // ICC vcgt table with 256 samples and different RGB curves to catch lost calibration.
        var tag = Data("vcgt".utf8)
        tag.append(contentsOf: [0, 0, 0, 0, 0, 0, 0, 0, 0, 3, 1, 0, 0, 2])
        for maximum: UInt16 in [65535, 60000, 56000] {
            for sample in 0..<256 {
                let value = UInt16(Double(sample) / 255 * Double(maximum))
                tag.append(UInt8(value >> 8))
                tag.append(UInt8(value & 255))
            }
        }
        ColorSyncProfileSetTag(profile, "vcgt" as CFString, tag as CFData)
        return profile
    }

    @Test func dimmingThenMaximumRestoresOriginalCalibrationWithoutCompounding() throws {
        let profile = try calibratedProfile()
        let baseline = try #require(DisplayGammaTable.colorSync(profile: profile))
        #expect(baseline.red != baseline.green)
        #expect(baseline.green != baseline.blue)
        let dimmed = baseline.scaled(to: 0.4375)
        #expect(dimmed.red.last! < 0.44)
        let restored = try #require(DisplayGammaTable.colorSync(profile: profile)).scaled(to: 1)
        #expect(restored == baseline)
        #expect(restored != dimmed)
        // Multiple slider changes always start from the immutable baseline.
        for brightness in [0.7, 0.15, 0.9, 0.4375] {
            let frame = baseline.scaled(to: brightness)
            #expect(abs(frame.red.last! - baseline.red.last! * Float(brightness)) < 0.0001)
        }
        #expect(baseline.scaled(to: 1) == baseline)
        #expect(baseline.scaled(to: 0).red.last! == baseline.red.last! * 0.15)
    }

    @Test func profileWithoutCalibrationUsesFullRangeHardwareTable() throws {
        let profile = try #require(ColorSyncProfileCreateWithName("com.apple.ColorSync.sRGB" as CFString)?.takeRetainedValue())
        let table = try #require(DisplayGammaTable.colorSync(profile: profile))
        #expect(table.red.first == 0)
        #expect(table.red.last == 1)
        #expect(table.red == table.green)
        #expect(table.green == table.blue)
    }

    @Test func formulaCalibrationPreservesEachChannelsGammaAndWhitePoint() throws {
        let base = try #require(ColorSyncProfileCreateWithName("com.apple.ColorSync.sRGB" as CFString)?.takeRetainedValue())
        let profile = try #require(ColorSyncProfileCreateMutableCopy(base)?.takeRetainedValue())
        var tag = Data("vcgt".utf8)
        tag.append(contentsOf: [0, 0, 0, 0, 0, 0, 0, 1])
        // Formula channels use big-endian 16.16 gamma, minimum and maximum.
        for component: UInt32 in [65536, 0, 65536, 131072, 0, 60000, 65536, 4096, 56000] {
            tag.append(UInt8((component >> 24) & 255))
            tag.append(UInt8((component >> 16) & 255))
            tag.append(UInt8((component >> 8) & 255))
            tag.append(UInt8(component & 255))
        }
        ColorSyncProfileSetTag(profile, "vcgt" as CFString, tag as CFData)
        let table = try #require(DisplayGammaTable.colorSync(profile: profile))
        #expect(table.red.first == 0)
        #expect(table.red.last == 1)
        #expect(table.green.last == Float(60000) / 65536)
        #expect(table.blue.first == Float(4096) / 65536)
        let midpoint = Float(128) / 255
        #expect(abs(table.green[128] - Float(60000) / 65536 * midpoint * midpoint) < 0.0001)
        #expect(table.scaled(to: 1) == table)
    }

    @Test func malformedCalibrationFailsInsteadOfInventingSuccessfulBrightness() {
        #expect(DisplayGammaTable(calibrationData: Data(), samplesPerChannel: 3) == nil)
        #expect(DisplayGammaTable(calibrationData: Data(count: 12), samplesPerChannel: Int.max) == nil)
        var values: [Float] = [0, 1, 0, 1, 0, .nan]
        let data = values.withUnsafeMutableBytes { Data($0) }
        #expect(DisplayGammaTable(calibrationData: data, samplesPerChannel: 2) == nil)
    }
}
