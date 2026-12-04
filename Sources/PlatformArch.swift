import Foundation

/// Rosetta-safe runtime CPU architecture detection for Apple Silicon & Intel Macs.
public enum PlatformArch {
    public static let cpuBrand: String = readSysctl("machdep.cpu.brand_string") ?? ""
    public static let hwModel: String = readSysctl("hw.model") ?? ""

    /// True on Apple M1/M2/M3/M4/M5 Macs even if executed under Rosetta.
    public static var isAppleSilicon: Bool {
        cpuBrand.localizedCaseInsensitiveContains("Apple")
    }

    public static var isIntel: Bool {
        !isAppleSilicon
    }

    private static func readSysctl(_ name: String) -> String? {
        var length = 0
        guard sysctlbyname(name, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: length)
        guard sysctlbyname(name, &buffer, &length, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}

