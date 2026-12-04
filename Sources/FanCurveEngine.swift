import Foundation

/// Nguồn cảm biến nhiệt dùng cho Đường cong Quạt (Fan Curve).
public enum FanThermalSource: String, CaseIterable, Codable, Identifiable, Sendable {
    case cpuAverage = "cpu_avg"
    case cpuPeak = "cpu_peak"
    case hotspot = "hotspot"

    public var id: String { rawValue }

    public var labelVI: String {
        switch self {
        case .cpuAverage: return "CPU TB"
        case .cpuPeak: return "CPU Nóng nhất"
        case .hotspot: return "Hotspot"
        }
    }

    public var labelEN: String {
        switch self {
        case .cpuAverage: return "CPU Avg"
        case .cpuPeak: return "CPU Peak"
        case .hotspot: return "Hotspot"
        }
    }

    public var iconName: String {
        switch self {
        case .cpuAverage: return "cpu"
        case .cpuPeak: return "flame"
        case .hotspot: return "thermometer.high"
        }
    }
}

/// Một mốc (nhiệt độ °C → % tốc độ quạt) trên đường cong quạt.
public struct FanCurveNode: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var tempC: Double
    public var speedPercent: Double

    public init(id: UUID = UUID(), tempC: Double, speedPercent: Double) {
        self.id = id
        self.tempC = min(max(tempC, 30), 89)
        self.speedPercent = min(max(speedPercent, 0), 100)
    }
}

/// Hồ sơ đường cong tốc độ quạt: nội suy tuyến tính mượt + vùng trễ chống dao động tốc độ.
public struct FanCurveProfile: Codable, Equatable, Sendable {
    public static let storageKey = "hypermac.fan.curve.profile.v1"

    public var source: FanThermalSource
    public var nodes: [FanCurveNode]

    public static let defaultProfile = FanCurveProfile(
        source: .cpuAverage,
        nodes: [
            FanCurveNode(tempC: 45, speedPercent: 20),
            FanCurveNode(tempC: 65, speedPercent: 45),
            FanCurveNode(tempC: 78, speedPercent: 75),
            FanCurveNode(tempC: 86, speedPercent: 100),
        ]
    )

    public init(source: FanThermalSource = .cpuAverage, nodes: [FanCurveNode]) {
        self.source = source
        self.nodes = Self.normalized(nodes)
    }

    /// Chuẩn hóa: sắp xếp theo nhiệt độ tăng dần, đảm bảo tối thiểu 2 mốc hợp lệ.
    public static func normalized(_ raw: [FanCurveNode]) -> [FanCurveNode] {
        let clamped = raw.map { FanCurveNode(id: $0.id, tempC: $0.tempC, speedPercent: $0.speedPercent) }
            .sorted { $0.tempC < $1.tempC }
        guard clamped.count >= 2 else { return defaultProfile.nodes }
        return clamped
    }

    /// Nội suy tuyến tính phần trăm tốc độ quạt [0...100] tương ứng với mẫu nhiệt độ thô (°C).
    public func targetPercent(forTempC tempC: Double) -> Double {
        let sorted = Self.normalized(nodes)
        guard tempC.isFinite else { return sorted.last?.speedPercent ?? 100 }
        if tempC <= sorted[0].tempC {
            return sorted[0].speedPercent
        }
        if let last = sorted.last, tempC >= last.tempC {
            return last.speedPercent
        }
        for i in 0..<(sorted.count - 1) {
            let a = sorted[i]
            let b = sorted[i + 1]
            if tempC >= a.tempC && tempC <= b.tempC {
                let span = b.tempC - a.tempC
                guard span > 0.001 else { return max(a.speedPercent, b.speedPercent) }
                let fraction = (tempC - a.tempC) / span
                let value = a.speedPercent + fraction * (b.speedPercent - a.speedPercent)
                return min(max(value, 0), 100)
            }
        }
        return sorted.last?.speedPercent ?? 100
    }

    /// Chỉ gửi lệnh điều chỉnh quạt mới nếu chênh lệch % đủ lớn (tránh quạt nhảy RPM liên tục).
    public static func shouldApplyNewTarget(currentPercent: Double?, desiredPercent: Double, minDelta: Double = 3.0) -> Bool {
        guard let currentPercent, currentPercent.isFinite else { return true }
        return abs(desiredPercent - currentPercent) >= minDelta
    }

    public static func load() -> FanCurveProfile {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(FanCurveProfile.self, from: data) else {
            return .defaultProfile
        }
        return FanCurveProfile(source: decoded.source, nodes: decoded.nodes)
    }

    public func save() {
        let clean = FanCurveProfile(source: source, nodes: nodes)
        if let data = try? JSONEncoder().encode(clean) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}

