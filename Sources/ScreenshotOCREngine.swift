import Foundation
import CoreGraphics
import Vision

/// Native macOS Apple Vision OCR Engine (100% offline, 0 extra bundle size, VI + EN accurate recognition).
public enum ScreenshotOCREngine {
    public struct TextFragment: Sendable, Equatable {
        public let text: String
        /// Normalized Vision bounding box (origin bottom-left, 0...1).
        public let boundingBox: CGRect

        public init(text: String, boundingBox: CGRect) {
            self.text = text
            self.boundingBox = boundingBox
        }
    }

    public enum OCRError: Error, Equatable {
        case invalidImage
        case recognitionFailed(String)
    }

    /// Runs accurate offline text recognition (Vietnamese + English + automatic language detection) on a CGImage.
    public static func recognizeText(
        in cgImage: CGImage,
        preferredLanguages: [String] = ["vi-VN", "en-US"]
    ) throws -> String {
        guard cgImage.width >= 4, cgImage.height >= 4 else {
            throw OCRError.invalidImage
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        request.recognitionLanguages = preferredLanguages

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw OCRError.recognitionFailed(error.localizedDescription)
        }

        let observations = request.results ?? []
        let fragments: [TextFragment] = observations.compactMap { obs in
            guard let candidate = obs.topCandidates(1).first else { return nil }
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return TextFragment(text: trimmed, boundingBox: obs.boundingBox)
        }

        return assembleReadingOrder(from: fragments)
    }

    /// Groups recognized text fragments into natural top-to-bottom, left-to-right lines.
    /// Vision uses bottom-left normalized coordinates (higher midY = higher on screen).
    public static func assembleReadingOrder(from fragments: [TextFragment]) -> String {
        guard !fragments.isEmpty else { return "" }

        // Sort top-to-bottom first (descending midY), then left-to-right (ascending minX).
        let sorted = fragments.sorted { a, b in
            if abs(a.boundingBox.midY - b.boundingBox.midY) > 0.001 {
                return a.boundingBox.midY > b.boundingBox.midY
            }
            return a.boundingBox.minX < b.boundingBox.minX
        }

        var lines: [[TextFragment]] = []
        for frag in sorted {
            if let lastIdx = lines.indices.last,
               let anchor = lines[lastIdx].first,
               isSameVisualLine(anchor.boundingBox, frag.boundingBox) {
                lines[lastIdx].append(frag)
            } else {
                lines.append([frag])
            }
        }

        let joinedLines = lines.map { line -> String in
            let ordered = line.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            return ordered.map(\.text).joined(separator: " ")
        }

        return joinedLines.joined(separator: "\n")
    }

    private static func isSameVisualLine(_ a: CGRect, _ b: CGRect) -> Bool {
        let minHeight = max(0.005, min(a.height, b.height))
        let verticalDelta = abs(a.midY - b.midY)
        return verticalDelta <= minHeight * 0.5
    }
}

