// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreGraphics
import Combine

public enum WindowDisplayTransferMode: String, CaseIterable, Identifiable {
    case keepSize
    case proportional
    public var id: String { rawValue }
}

/// One persisted preference, read only when a transfer is requested. No background monitoring.
@MainActor
final class WindowDisplayTransferSettings: ObservableObject {
    static let shared = WindowDisplayTransferSettings()
    static let preferencesKey = "window_snap_display_transfer_mode"
    private let defaults: UserDefaults

    @Published var mode: WindowDisplayTransferMode {
        didSet { defaults.set(mode.rawValue, forKey: Self.preferencesKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        mode = defaults.string(forKey: Self.preferencesKey)
            .flatMap(WindowDisplayTransferMode.init(rawValue:)) ?? .keepSize
    }
}

enum WindowDisplayTransfer {
    static func isValid(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite && rect.origin.y.isFinite &&
        rect.width.isFinite && rect.height.isFinite && rect.width > 0 && rect.height > 0
    }

    /// Preserve every window's dimensions in logical points, including maximized/edge-spanning
    /// windows. Only shrink an axis when it cannot fit on the destination. Edge contacts affect
    /// placement only; spanning both source edges centers that axis on the destination.
    static func keepingSize(window: CGRect, source: CGRect, destination: CGRect) -> CGRect {
        guard isValid(window), isValid(source), isValid(destination) else { return window }
        let tolerance: CGFloat = 4
        let left = window.minX - source.minX <= tolerance
        let right = source.maxX - window.maxX <= tolerance
        let top = window.minY - source.minY <= tolerance
        let bottom = source.maxY - window.maxY <= tolerance

        func axis(start: CGFloat, length: CGFloat, sourceStart: CGFloat, sourceLength: CGFloat,
                  targetStart: CGFloat, targetLength: CGFloat, nearStart: Bool, nearEnd: Bool) -> (CGFloat, CGFloat) {
            let startInset = max(0, start - sourceStart)
            let endInset = max(0, sourceStart + sourceLength - start - length)
            let size = min(length, targetLength)
            let slack = targetLength - size
            let offset: CGFloat
            if nearStart && nearEnd {
                offset = slack / 2
            } else if nearStart {
                offset = startInset
            } else if nearEnd {
                offset = slack - endInset
            } else {
                let centerFraction = (start + length / 2 - sourceStart) / sourceLength
                offset = centerFraction * targetLength - size / 2
            }
            return (targetStart + min(max(offset, 0), slack), size)
        }

        let x = axis(start: window.minX, length: window.width,
                     sourceStart: source.minX, sourceLength: source.width,
                     targetStart: destination.minX, targetLength: destination.width,
                     nearStart: left, nearEnd: right)
        let y = axis(start: window.minY, length: window.height,
                     sourceStart: source.minY, sourceLength: source.height,
                     targetStart: destination.minY, targetLength: destination.height,
                     nearStart: top, nearEnd: bottom)
        return CGRect(x: x.0, y: y.0, width: x.1, height: y.1)
    }
}
