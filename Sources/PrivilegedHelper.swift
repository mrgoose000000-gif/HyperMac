import Foundation

/// Cấu hình vị trí cài đặt helper đặc quyền cho khóa sạc & quạt.
///
/// `/Library/PrivilegedHelperTools` luôn thuộc `root:wheel` (755), user thường không thể ghi đè.
enum PrivilegedHelper {
    static let powerPath = "/Library/PrivilegedHelperTools/com.opensource.hypermac.power"
    static let smcPath = "/Library/PrivilegedHelperTools/com.opensource.hypermac.smc"
    static let sudoersPath = "/etc/sudoers.d/hypermac_power"
    static let legacyPowerPath = "/usr/local/bin/displaycontrol-power"

    /// v3: đặt helper trong `/Library/PrivilegedHelperTools`, sudoers giới hạn đúng user cài, kiểm tra tham số đầu vào.
    static let requiredVersion = 3
    /// v5 supports both Apple Silicon float32 fan targets and Intel fpe2 / F*Mn minimum-clamp rollback.
    static let requiredFanVersion = 5

    /// Lệnh `sudo` gọi helper theo đường dẫn tuyệt đối (không phụ thuộc `$PATH`).
    static func sudo(_ arguments: String) -> String {
        "sudo -n \(powerPath) \(arguments)"
    }
}

