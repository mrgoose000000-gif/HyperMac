# HyperMac — Tiện ích menu bar cho macOS

[![Phiên bản mới nhất](https://img.shields.io/github/v/release/mrgoose000000-gif/HyperMac)](https://github.com/mrgoose000000-gif/HyperMac/releases/latest)
[![macOS 14 trở lên](https://img.shields.io/badge/macOS-14%2B-black.svg)](#tải-và-cài-đặt)
[![Universal 2](https://img.shields.io/badge/Universal%202-Apple%20Silicon%20%2F%20Intel-blue.svg)](#tải-và-cài-đặt)
[![GPLv3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Donate](https://img.shields.io/badge/Donate-Ủng%20hộ-ff69b4.svg)](#-ủng-hộ-phát-triển-donate)

HyperMac gom các tiện ích thường dùng vào một biểu tượng `⌘` trên thanh menu. Bạn có thể chia cửa sổ, chuyển cửa sổ bằng AltTab, quản lý clipboard, chụp màn hình và quét chữ, chỉnh màn hình, theo dõi phần cứng và dọn dẹp tệp. Từ v2.0.1, HyperMac miễn phí và mã nguồn mở. App không yêu cầu kích hoạt hoặc đăng ký bản quyền. Donate là ủng hộ tự nguyện.

## Tải và cài đặt

**Yêu cầu macOS 14 trở lên.** Bộ cài Universal 2 chạy trên Apple Silicon và Intel. Điều khiển quạt, cảm biến, giới hạn sạc và một số chức năng màn hình phụ thuộc phần cứng và phiên bản macOS. Chỉnh âm lượng từng ứng dụng cần macOS 14.2 trở lên.

[Tải HyperMac ZIP](https://github.com/mrgoose000000-gif/HyperMac/releases/latest/download/HyperMac.zip) · [Xem DMG, SHA-256 và mã nguồn theo phiên bản](https://github.com/mrgoose000000-gif/HyperMac/releases/latest)

1. Giải nén ZIP rồi kéo `HyperMac.app` vào **Applications**. Nếu tải DMG, mở DMG rồi kéo app vào **Applications**.
2. Mở HyperMac. Bảng điều khiển nằm ở biểu tượng `⌘` trên thanh menu.
3. Bản phát hành dùng chữ ký tự ký và chưa qua quy trình notarization của Apple. Nếu macOS báo không thể xác minh app, hãy kiểm tra bạn tải từ trang GitHub Releases chính thức, rồi vào **Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Vẫn mở (Open Anyway)** nếu tùy chọn xuất hiện. Xem [hướng dẫn của Apple](https://support.apple.com/en-us/102445).

Bạn có thể dùng `SHA256SUMS.txt` trên cùng trang phát hành để đối chiếu bộ cài. Chạy `shasum -a 256 HyperMac.zip` (hoặc thay bằng `HyperMac.dmg`) tại thư mục tải về và so sánh với dòng tương ứng.

### Cập nhật

Trong app, chọn **Cập nhật → Cập nhật ngay** khi có bản mới. Nếu đang dùng bản trả phí v2.0.0 hoặc cần cập nhật thủ công, hãy thoát HyperMac rồi thay `HyperMac.app` trong **Applications** bằng bản mới. Giữ dữ liệu ứng dụng để giữ cài đặt và mã bản quyền cũ phục vụ hoàn tiền.

## Quyền và dữ liệu

HyperMac hiển thị tình trạng cấp quyền trong tab **Màn hình**. Bạn có thể chọn quyền dựa trên tính năng mình dùng:

| Quyền hoặc thành phần | Dùng cho | Nếu bỏ qua |
| --- | --- | --- |
| **Trợ năng (Accessibility)** | Phím tắt toàn hệ thống, chia và chuyển cửa sổ, gom thanh menu, thao tác Finder. | Các tính năng cần đọc hoặc điều khiển giao diện sẽ bị giới hạn. |
| **Ghi màn hình (Screen Recording)** | Chụp màn hình, quét chữ từ ảnh chụp và xem trước cửa sổ trong AltTab. | AltTab vẫn có thể hiện biểu tượng ứng dụng. Chụp màn hình và OCR từ màn hình cần quyền này. |
| **Ghi âm thanh hệ thống** | Chỉnh hoặc tắt âm thanh đầu ra của từng ứng dụng. | Bộ trộn âm lượng không điều chỉnh được âm thanh của ứng dụng. |
| **Helper phần cứng (SMC)** | Điều khiển quạt và các chế độ giới hạn sạc cần ghi vào SMC. Cài helper cần xác thực quản trị. | Các chế độ cần helper không hoạt động. Khả năng giới hạn sạc qua hệ thống còn tùy máy. |
| **Tự động hóa (Automation)** | Một số thao tác của Dọn dẹp thông qua Finder. | Những thao tác cần Finder có thể không thực hiện được. |

OCR chạy trên máy qua Apple Vision. Lịch sử clipboard được lưu và mã hóa cục bộ. HyperMac có thể kiểm tra bản mới trên GitHub khi khởi động. Bạn có thể tắt tùy chọn này trong mục **Cập nhật**. Từ v2.0.1, app không đồng bộ với dịch vụ cấp phép cũ.

## Tính năng và phím tắt

Bạn có thể đổi phím tắt trong tab **Phím tắt**. Một số tổ hợp mặc định:

| Thao tác | Phím tắt |
| --- | --- |
| Chuyển cửa sổ | `⌘Tab` hoặc `⌥Tab` |
| Lịch sử Clipboard | `⇧⌘C` |
| Sao chép / Dán | `⌘C` / `⌘V`. Gán thêm phím trong **Tự gán phím → Sao chép và dán**. |
| Ngăn kéo Menu Bar | `⌥⌘B` |
| Chụp ảnh vùng chọn | `⇧⌘1` |
| Quét chữ OCR | `⇧⌘2` hoặc `⌘O` trong trình chụp ảnh |
| Chia cửa sổ theo nửa màn hình | `⌃⌥` + phím mũi tên |
| Phóng to cửa sổ trong vùng làm việc | `⌃⌥↵` |
| Căn giữa cửa sổ | `⌃⌥C` |
| Khôi phục kích thước trước khi HyperMac sắp xếp cửa sổ | `⌃⌥⌫` |
| Chuyển cửa sổ giữa các màn hình | `⌥⌘←` / `⌥⌘→` |
| Mở lại màn hình tích hợp | `⌃⌥⌘1` |

- **Cửa sổ và Finder:** Chọn **Giữ kích thước** hoặc **Co giãn theo màn hình** trong **Phím tắt → Chia cửa sổ**. Khi bật tính năng Cắt/Dán Finder, dùng `⌘X` rồi `⌘V` để di chuyển tệp.
- **Clipboard và ảnh chụp:** Tìm kiếm, ghim và dán từ lịch sử clipboard. Trình chụp màn hình hỗ trợ vẽ, chèn chữ, làm mờ kiểu pixel và hoàn tác.
- **Màn hình:** Chỉnh độ phân giải và tần số quét trong các chế độ macOS hỗ trợ, chỉnh sáng màn ngoài qua gamma, ngắt mềm màn và tạo màn hình ảo, gồm cấu hình ultrawide.
- **Phần cứng và âm thanh:** Xem nhiệt độ, mức sử dụng tài nguyên và tốc độ chép tệp. Trên phần cứng tương thích có thể chỉnh quạt, đặt giới hạn sạc hoặc sạc đầy tạm thời. Việc giữ ngưỡng sạc khi ngủ phụ thuộc cơ chế máy hỗ trợ. Bộ trộn âm lượng cho phép chỉnh và tắt âm từng ứng dụng.
- **Tiện ích khác:** Giữ máy thức, gom biểu tượng thanh menu, dọn cache, tìm tệp lớn và gỡ ứng dụng. Xem danh sách mục đã chọn trước khi dọn.

## Báo lỗi và hoàn tiền

- **Báo lỗi:** Bấm **Báo lỗi** cạnh **Hoàn tiền** hoặc mở [biểu mẫu báo lỗi](https://forms.gle/4xGBf4F5AsW4gajb8). Gửi mẫu Mac, phiên bản macOS và HyperMac, các bước tái hiện và thông báo lỗi nếu có.
- **Hoàn tiền v2.0.0:** Mở **Hoàn tiền → Sao chép mã → Điền link hoàn tiền**, hoặc mở [biểu mẫu hoàn tiền](https://forms.gle/qwS6U2UKSDUfdHGeA). HyperMac đọc mã đã lưu trên máy, kể cả khi mã hết hạn. Nếu đã mua nhưng không còn mã, liên hệ tác giả để đối chiếu giao dịch.

Biểu mẫu Google có thể yêu cầu đăng nhập. Chỉ gửi mã bản quyền và thông tin hoàn tiền qua kênh dành cho hoàn tiền.

## Tự biên dịch

Cần Xcode hoặc Xcode Command Line Tools tương thích với SDK macOS. Ví dụ, để đóng gói đúng mã nguồn của v2.0.6:

```bash
git clone https://github.com/mrgoose000000-gif/HyperMac.git
cd HyperMac
git switch --detach v2.0.6
./build.sh --no-run --universal
```

Gói build nằm trong `build/`. Tùy chọn `--no-run` chỉ đóng gói. Để biên dịch nhanh cho kiến trúc của máy đang dùng, có thể chạy `swift build -c release`.

## Nhật ký phiên bản

### [v2.0.6]

- Sửa lỗi chuyển quạt sang chế độ thủ công khi SMC phản hồi chậm hoặc bỏ qua lệnh. Nếu dùng chức năng này, hãy cập nhật helper v6 trong mục Quạt.
- Báo lỗi theo từng quạt và giữ nguyên cài đặt bảo vệ pin khi nâng cấp helper từ mục Quạt.
- Sửa lỗi Safari không xuất hiện trong danh sách chỉnh âm lượng từng ứng dụng khi dùng WebKit.

### [v2.0.5]

- Gỡ tính năng tự tắt/bật Bluetooth khi máy ngủ/thức.
- Gỡ mục cài đặt và khai báo quyền Bluetooth.
- Sleep Guard hiển thị báo cáo thời gian ngủ và thay đổi mức pin.

### [v2.0.4]

- Sửa lỗi màn hình ngoài vẫn tối dù thanh độ sáng đã ở 100%.
- Lấy mốc sáng từ profile ColorSync gốc của từng màn, giữ hiệu chỉnh màu dạng bảng và dạng công thức.
- Báo lỗi khi macOS từ chối chỉnh gamma và chỉ lưu mức sáng đã áp dụng thành công.

### [v2.0.3]

- Cho phép gán phím Sao chép và Dán, ví dụ `Ctrl+C` và `Ctrl+V`, song song với `⌘C` và `⌘V`.
- Mở Ngăn kéo Menu Bar bằng phím tắt tùy chỉnh, mặc định là `⌥⌘B`. Ngăn kéo không còn biểu tượng riêng trên thanh menu.

### [v2.0.2]

- Thêm nút **Báo lỗi** cạnh **Hoàn tiền** để mở biểu mẫu góp ý và báo sự cố.
- Bố trí lại thanh dưới để các nút vẫn đọc rõ khi có thông báo cập nhật.

### [v2.0.1]

- HyperMac trở lại mã nguồn mở và miễn phí cho tất cả. Bỏ kích hoạt, thời hạn dùng thử và thanh toán trong ứng dụng.
- Nút Donate đã trở lại để mọi người có thể ủng hộ tự nguyện.
- Đã mua bản v2.0.0? Mở HyperMac → Hoàn tiền để xem và sao chép mã bản quyền đã lưu trên máy. Bấm **Điền link hoàn tiền** để mở biểu mẫu đã gắn trong app.

### [v1.9.8] — 2026-11-15
- **🖥️ Chỉnh Độ Phân Giải & Tần Số Quét Từng Màn Hình (Resolution & Refresh Rate):**
  - Trực tiếp tùy chọn độ phân giải màn hình, chế độ HiDPI (Retina) / Low-res và tần số quét (60Hz, 120Hz ProMotion, 144Hz...) riêng biệt cho từng màn hình ngoài hoặc màn hình trong máy.
  - Tối ưu CoreGraphics native (`CGDisplayCopyAllDisplayModes`), tự động phát hiện các chế độ hiển thị an toàn, chuyển đổi mượt mà và lưu cấu hình tối ưu.
- **⌨️ Tùy Biến Phím Tắt Toàn Cầu (Customizable Shortcuts):**
  - Bổ sung giao diện cài đặt phím tắt riêng biệt, cho phép tùy ý thay đổi và gán phím tắt cho tất cả tính năng trong app (AltTab, Clipboard, Chụp màn hình, Chia cửa sổ, Chống ngủ, Khóa sạc, Ẩn Menu Bar...).
  - Tự động phát hiện xung đột phím bấm, hỗ trợ 1-click khôi phục phím tắt mặc định (`Reset to Defaults`), lưu trữ an toàn trong `UserDefaults`.
- **📸 Bộ Công Cụ Chú Thích & Che Mờ Ảnh Chụp Màn Hình (Text & Blur Tools):**
  - **Chèn văn bản (Text Tool):** Gõ chữ trực tiếp lên ảnh chụp màn hình, hỗ trợ mượt mà bộ gõ Tiếng Việt (Telex, VNI), tự do đổi màu sắc và cỡ chữ.
  - **Làm mờ kiểu pixel (Pixelate):** Khoanh vùng chi tiết cần làm mờ trên ảnh.
  - **Hoàn tác đa tầng & Xuất Retina:** Hỗ trợ hoàn tác `⌘Z` từng thao tác; bộ render `ScreenshotAnnotationRenderer` giữ trọn độ nét Retina 2x/3x nguyên bản pixel-perfect.
- **🌐 Màn Hình Ảo Siêu Rộng Ultrawide 21:9 & Chuẩn Hóa Tỉ Lệ:**
  - Bổ sung các độ phân giải màn ảo Ultrawide `2560×1080` và `3440×1440` mở rộng không gian làm việc.
  - Sửa lỗi lệch tỉ lệ khung hình (aspect ratio) vật lý trong `VirtualDisplayBridge`, hiển thị hình ảnh chuẩn xác 100% không bị méo tỉ lệ.
- **🪟 Cải Tiến Chia Cửa Sổ: Khôi Phục Kích Thước & Chuyển Màn Hình:**
  - **Khôi phục kích thước ban đầu (Restore Window Frame):** Tự động ghi nhớ frame cửa sổ trước khi snap, khôi phục nhanh chóng bằng phím tắt `⌥⌘0` hoặc menu.
  - **Chế độ chuyển màn hình (Window Transfer Mode):** Lựa chọn linh hoạt giữa **Giữ nguyên kích thước pixel** (`Keep Size`) hoặc **Co giãn theo tỉ lệ màn hình** (`Proportional`) khi chuyển cửa sổ giữa các màn hình khác độ phân giải.
- **🚨 Phím Tắt Khẩn Cấp Bật Riêng Màn Hình Chính (`⌃⌥⌘1`):**
  - Cứu hộ Ghost Mode: Khi tắt hết màn hình thật để dùng màn ảo từ xa (AnyDesk/Moonlight), bấm `⌃⌥⌘1` (`Control + Option + Command + 1`) để bật sáng lại riêng màn hình chính ngay lập tức, không lo kẹt màn đen.
- **🔋 Sửa Lỗi Giới Hạn Sạc Pin 90%:**
  - Cập nhật xử lý ngưỡng 90%. Khả năng thực thi giới hạn còn tùy máy.

### [v1.9.7] — 2026-11-11
- **🛠️ Sửa triệt để lỗi hiện hộp thoại cài Command Line Developer Tools ("swift"):**
  - Loại bỏ hoàn toàn lời gọi `/usr/bin/swift` khỏi `Resources/displaycontrol-power` (vì phần `PowerUI.framework` đã được xử lý trực tiếp bằng Swift trong `NativePowerUIClient`). Trên các máy Mac phổ thông chưa cài Xcode / Command Line Tools, `/usr/bin/swift` tồn tại dưới dạng file mồi (*stub*) nên việc gọi lệnh này từng khiến macOS bật hộp thoại yêu cầu cài CLT liên tục.
- **🔒 Nâng cấp Bảo mật Helper đặc quyền v3 (Đóng góp từ contributor [@thaupc](https://github.com/thaupc) — Hau Nguyen qua [PR #6](https://github.com/mrgoose000000-gif/HyperMac/pull/6)):**
  - Chuyển helper `com.opensource.hypermac.power` và `com.opensource.hypermac.smc` vào `/Library/PrivilegedHelperTools` (`root:wheel 755`), thay thế cho `/usr/local/bin/` cũ.
  - Siết chặt rule `/etc/sudoers.d/hypermac_power` chỉ cấp quyền cho **đúng user cài đặt** (kiểm tra cú pháp qua `visudo -cf`), tự động dọn dẹp rule `ALL ALL` và file helper cũ ở `/usr/local/bin`.
  - Cố định `PATH`, xác minh chủ sở hữu `root` (`stat -f %u == 0`, không theo symlink) cho `smc`, kiểm tra chặt số nguyên `20...100` trước khi tính toán `$(( ))` ở `charge-off`/`charge-on` và `0...3` ở `fan-info`, bỏ tìm tài nguyên trong thư mục làm việc hiện tại, và stage an toàn qua thư mục tạm riêng `0700`.
- **🔋 Giảm số lần kiểm tra pin và ghi SMC khi chạy nền:**
  - Đọc khóa SMC khóa sạc trực tiếp trong tiến trình app (`AppleSMCClient` dùng chung có `NSLock` + reconnect) thay cho gọi `sudo status` mỗi 3,5 giây; bỏ ép ghi `sudo charge-off` mỗi 25s; tự nhả *App Nap* khi dùng pin hoặc đã khóa sạc xong; dừng timer kiểm tra pin khi rút sạc (`0 wakeup`); gắn cơ chế tiết kiệm theo vòng đời Popover cho `ThermalManager`, `FanManager`, `PermissionsManager` và `DisplayManager`; tối ưu `ClipboardManager` (`1,5s` + `scheduleQuickCheck()` khi bấm `⌘C`/`⌘X`).
- **🎨 Giữ chuẩn màu ColorSync, Clipboard 5K mượt & Lọc cảm biến M1–M5 (Tích hợp từ PR #6 của [@thaupc](https://github.com/thaupc)):**
  - Chụp và nhân bảng gamma gốc khi chỉnh sáng màn ngoài (`min 15%`) giữ nguyên hiệu chỉnh màu ColorSync, tự khôi phục ColorSync khi thoát nếu HyperMac từng chỉnh sáng.
  - Lắng nghe tức thì thông báo `com.apple.accessibility.api`; đẩy nén PNG, ghi `.atomic` và tạo thumbnail 800px (`ImageIO`) của ảnh Clipboard 5K ra luồng nền; lọc trước cảm biến HID hỗ trợ đầy đủ cả Apple Silicon **M1–M5**.
- **📊 Hiển thị `% CPU` / `% RAM` & tùy chọn `% GPU` tách riêng trên Menu Bar:**
  - Bổ sung chỉ số `% CPU` (từng nhân qua `host_processor_info`) và `% RAM` (theo công thức Activity Monitor) ngay dưới dòng nhiệt độ trên thanh Menu Bar, kèm tùy chọn bật/tắt `% GPU` (`IOAccelerator`) tách riêng.
- **⚖️ Chuyển đổi giấy phép mã nguồn mở sang GNU GPLv3 (`LICENSE`).**
- **🙏 Tri ân Contributor:** Xin cảm ơn sâu sắc bạn **Hau Nguyen ([@thaupc](https://github.com/thaupc))** với **[PR #6](https://github.com/mrgoose000000-gif/HyperMac/pull/6)** về bảo mật Helper v3, ColorSync Gamma, Clipboard background ImageIO, Accessibility và tối ưu cảm biến HID!

### [v1.9.6] — 2026-11-09
- **🌡️ Đo nhiệt độ CPU/GPU chuẩn xác theo từng đời chip M1 / M2 / M3 / M4 / M5:**
  - Bản v1.9.5 quét mọi khóa SMC bắt đầu bằng `Tp*` / `Te*` / `Tg*`. Trên chip M2, trong đó có nhiều khóa **không phải cảm biến nhân CPU** (`Tp02`, `Tp06`, `Tp0A`, `Tp0E`, `Tp0g`, `Tp0k`, `Tp0o`, `Tp0s`...) và luôn cao hơn nhân thật 10–20°C, làm **"CPU Nóng nhất"** bị vọt ảo.
  - v1.9.6 chỉ đọc **đúng danh sách khóa cảm biến nhân đã được xác minh cho từng đời chip** (theo bảng chuẩn của ứng dụng mã nguồn mở *Stats*), tự bỏ qua khóa không có trên biến thể Air / Pro / Max / Ultra. Đời chip chưa xác minh sẽ dùng cảm biến HID làm dự phòng thay vì đoán bừa.
  - Lọc giá trị rác (0°C hoặc > 120°C mà cảm biến M2 thỉnh thoảng trả về), giữ lại giá trị hợp lệ gần nhất.
  - Khởi động nhanh hơn: không còn phải duyệt toàn bộ ~1.600 khóa SMC lúc mở app.
- **📊 Badge nhiệt độ & trạng thái hiển thị theo CPU Trung bình:**
  - Badge `🌡️` trên thanh tiêu đề, badge tab "Nhiệt độ & Cảm biến" và Menu Bar giờ cùng hiển thị **CPU Trung bình** (trước đây badge lấy nhân nóng nhất tức thời nên lúc 72°C lúc 53°C). Rê chuột vào badge để xem cả nhân nóng nhất.
  - Nhãn **Mát mẻ / Ấm / Nóng** tính theo CPU trung bình với ngưỡng phù hợp Apple Silicon: `< 65°C` Mát mẻ, `65–85°C` Ấm (Tải vừa), `> 85°C` Nóng.
  - Làm mượt nhẹ (EMA) để số không nhảy giật khi một nhân vừa thức dậy vài mili-giây.

### [v1.9.5] — 2026-11-09
- **🔋 Cải tiến giới hạn sạc trên Apple Silicon:**
  - Điều chỉnh cách áp dụng giới hạn sạc trên một số MacBook Pro.
  - Kết hợp PowerUI khi máy hỗ trợ và điều khiển sạc qua helper SMC.
  - Ở máy hỗ trợ lưu giới hạn sạc trong phần cứng, máy có thể tiếp tục áp dụng ngưỡng khi ngủ.
  - Lắng nghe sự kiện nguồn thời gian thực (`IOPSNotificationCreateRunLoopSource`) kết hợp chống *App Nap*, tự động khóa lại ngay lập tức khi rút/cắm cáp sạc MagSafe hoặc màn hình USB-C PD (tránh hiện tượng SMC tự reset các thanh ghi `CHTE`/`CH0B` khi đổi nguồn).
  - Tự động nhận diện máy Mac để bàn (**Mac mini, Mac Studio, iMac, Mac Pro**) không có pin để ẩn gọn các cảnh báo không cần thiết.
- **🌡️ Đọc nhiệt độ nhân CPU/GPU thật từ AppleSMC & Điều khiển đồng bộ đa quạt (PR #4 từ contributor [@dovantuit](https://github.com/dovantuit)):**
  - Tích hợp `SMCTempReader` đọc trực tiếp các khóa cảm biến nhân `Tp*` (P-Core), `Te*` (E-Core), `Tf*` (nhân M3 series) và `Tg*` (GPU) từ `AppleSMC` để hiển thị số liệu nhiệt độ từ các cảm biến hỗ trợ.
  - Hỗ trợ nhận diện tên dòng máy chính xác từ `IODeviceTree:/product` và bảng mã `hw.model` cho mọi thế hệ M1–M5.
  - Nâng cấp `FanManager` đọc tốc độ quạt trực tiếp qua IOKit `AppleSMC` trong tiến trình app và điều khiển đồng bộ toàn bộ các quạt (`F0`, `F1`...) trên các dòng MacBook Pro 14"/16" và Mac Studio có 2 quạt tản nhiệt.
- **🖱️ Khắc phục triệt để lỗi kẹt phím chuột khi mở Mission Control (Chuột Trái + Chuột Phải):**
  - Khi bấm đồng thời Chuột Trái + Chuột Phải, sự kiện nhấn của phím đầu tiên đã lọt xuống ứng dụng đang mở trước đó vài mili-giây. Bản v1.9.5 tự động phát bù sự kiện nhả chuột (`postSyntheticMouseUp`) cho phím đầu tiên ngay trước khi kích hoạt Mission Control, kết hợp kiểm tra trạng thái nút vật lý (`CGEventSource.buttonState`) và chặn sự kiện kéo chuột thừa (`MouseDragged`), chấm dứt hoàn toàn hiện tượng kẹt chuột trái/phải sau khi mở Mission Control.
- **🧠 Vá lỗ hổng rò rỉ bộ nhớ `IOHIDEvent` (Giảm ~28.7MB RAM rò rỉ):**
  - Chuyển đổi toàn bộ con trỏ hàm C `IOHIDServiceClientCopyEvent` / `IOHIDEventSystemClientCopyServices` / `IOHIDServiceClientCopyProperty` trong `AppleSiliconHIDReader` sang `Unmanaged<...>.takeRetainedValue()`, giúp ARC tự động giải phóng gần 200.000 đối tượng `<HIDEvent>` sau mỗi chu kỳ quét nhiệt độ.
- **🌐 Tự động Retry khi tải bản cập nhật gặp lỗi HTTP 502 / 503 / 504:**
  - Khi máy chủ CDN của GitHub Releases phản hồi lỗi gateway tạm thời (`502`, `503`, `504`), trình cập nhật tự động thử lại tối đa 2 lần kèm cơ chế chống lưu đệm (*cache-busting*) trước khi thông báo lỗi.

### [v1.9.4] — 2026-11-08
- **🧠 Khắc phục triệt để lỗi Memory Leak CGEvent (PR #3 từ contributor thaupc):** Sửa lỗi retain không giải phóng trong Event Tap Callback của hệ thống khi lắng nghe phím tắt. Đổi toàn bộ sang `Unmanaged.passUnretained(event)`, giúp giải phóng ngay lập tức các sự kiện bàn phím/chuột.
- **🚀 Tối ưu hoá bộ nhớ dài hạn:** Giảm bộ nhớ sử dụng trong quá trình chạy lâu.
- **🗄️ Kế thừa đầy đủ các nâng cấp Menu Bar Drawer và Notch Spacing Fix từ v1.9.3.**

### [v1.9.3] — 2026-11-08
- **🗄️ Cải tiến Ngăn kéo Menu Bar (Menu Bar Drawer):** Tích hợp trực tiếp qua macOS Accessibility API (`AXUIElement`), cho phép mở menu thật của từng ứng dụng trên Menu Bar ngay cả khi bị màn hình tai thỏ (MacBook Notch) che khuất.
- **🎯 Quản lý & Đồng bộ danh sách icon:** Tự động phát hiện và đồng bộ thứ tự ứng dụng trên thanh trạng thái theo thời gian thực, ghi nhớ cấu hình ứng dụng ổn định qua Bundle Identifier.
- **🔍 Tìm kiếm & Phím tắt nhanh ⌥⌘B:** Mở khay ứng dụng menu bar tức thì từ bất kỳ đâu bằng phím tắt `⌥⌘B` (Option + Command + B), hỗ trợ ô tìm kiếm lọc ứng dụng nhanh chóng.
- **⚙️ Tối ưu hoá hiệu năng & Giao diện Native:** Điều chỉnh giao diện bảng ứng dụng và giảm công việc chạy nền.

### [v1.9.2] — 2026-11-08
- **🗄️ Gom gọn Menu Bar (Menu Bar Hider):** Gom toàn bộ các biểu tượng ứng dụng trên thanh trạng thái vào một ô nhỏ, mở rộng/thu gọn tức thì chỉ với 1 click hoặc phím tắt `⌘⌥B`, hỗ trợ tự động ẩn sau 5s/10s.
- **🪟 Chuẩn hóa thứ tự Alt+Tab:** Đồng bộ 100% theo Z-order thời gian thực từ macOS WindowServer. Chuyển đổi qua lại giữa 2 cửa sổ gần nhất chính xác tuyệt đối, không còn bị nhảy lệch thứ tự khi chuyển tab nhanh.
- **🔋 Khắc phục triệt để lỗi hỏi mật khẩu liên tục khi Khóa sạc 80%:** Loại bỏ vòng lặp gọi chéo giữa trình quản lý Pin và Quạt tản nhiệt. Tích hợp Deep Probe nhận diện Helper v2 đã cài đặt để không bao giờ hỏi lại mật khẩu thừa.
- **🛡️ Hệ thống Quét Quyền Thực Tế (Deep Probe):** Bổ sung nút 'Quét lại quyền' và kiểm tra quyền thật (Accessibility, Ghi màn hình, Helper điều khiển phần cứng), hiển thị banner cảnh báo nổi bật màu cam nếu quyền bị thiếu hoặc bị bỏ qua.

### [v1.9.1] — 2026-11-07
- **📋 Clipboard Lưu ảnh gốc Lossless:** Lưu trữ ảnh chất lượng cao riêng biệt trong thư mục `ClipboardImages`, dán ra giữ nguyên 100% độ sắc nét và nền trong suốt PNG/TIFF, tự động xóa tệp ảnh tương ứng khi xóa mục trên Clipboard.
- **📌 Đổi thứ tự ghi chú ghim (⌘↑ / ⌘↓):** Cho phép hoán đổi vị trí ghi chú ghim nhanh chóng bằng phím tắt `⌘↑` / `⌘↓` hoặc nút bấm trực quan `▲` / `▼`, hiển thị rõ số phím tắt `1`–`9` kèm huy hiệu ghim cam để dán tức thì.
- **🔄 Fix lỗi Auto-Updater & Asset Release:** Trình cập nhật tự động chỉ nhận file ZIP, loại trừ nhầm file DMG, sửa lỗi hiển thị thừa ký tự 'vv' (`Có bản v1.9.1`) và gỡ bỏ file DMG khỏi release.

### [v1.9.0] — 2026-11-06
- **🛡️ Fix khóa sạc 80% trên MacBook Pro Apple Silicon:** Tích hợp Apple Native PowerUI MCL và bộ key SMC firmware mới (`bfF0`/`bfD0`/`bfE0`), để áp dụng giới hạn sạc trên máy hỗ trợ.
- **🖥️ Fix AltTab màn hình dọc:** Tự động co giãn 2 cột theo tỉ lệ màn hình, không còn bị cắt mép phải hay tràn badge tiêu đề.
- **🌀 Điều khiển quạt tản nhiệt:** Thẻ chỉnh quạt dành cho MacBook Pro (`System` / `Medium` / `High` / Slider `RPM`) với cơ chế bảo vệ nhiệt độ thông minh.
- **🎨 Giao diện mới:** Áp dụng `Theme.swift` tối giản, thanh lịch, chuẩn macOS hiện đại.
- **🌐 Đa ngôn ngữ:** Chuyển đổi nhanh Tiếng Việt (`vi`) / Tiếng Anh (`en`) toàn diện trên mọi màn hình.
- **📋 Tùy chọn phím tắt Clipboard:** Linh hoạt chuyển đổi giữa `⌘ + ⇧ + C` hoặc `⌘ + ⇧ + V`.
- **☀️ Phím F1/F2 linh hoạt:** Khi tắt tính năng chỉnh sáng theo trỏ chuột, F1/F2 tự động trả về mặc định điều khiển màn hình của hệ điều hành macOS.
- **📸 Tính năng Screenshot (Chụp màn hình LightShot):** Chụp màn hình chuyên nghiệp với phím tắt `⌘ + ⇧ + 1` (hoặc `F4`), hỗ trợ công cụ vẽ chú thích (bút vẽ, mũi tên, hình chữ nhật, bút dạ quang, bảng màu), `⌘C` sao chép nhanh, `⌘S` lưu vào thư mục Downloads.

### [v1.8.2] — 2026-11-02
- **🌐 Hỗ trợ đa ngôn ngữ Tiếng Việt & Tiếng Anh (i18n Localization):**
  - Bổ sung nút chuyển đổi ngôn ngữ nhanh **`vi` / `en`** trực tiếp tại thanh tiêu đề (bên phải badge phiên bản).
  - Tích hợp hộp thoại xác nhận an toàn trước khi chuyển đổi; ghi nhớ ngôn ngữ đã chọn vĩnh viễn qua `UserDefaults`.
  - Toàn bộ giao diện người dùng (4 tab chính, cài đặt phím tắt, menu dọn rác, overlay AltTab, Clipboard và thông báo pin SMC) được dịch song ngữ chuẩn xác, tự nhiên.
- **✨ Đồng bộ cập nhật & hoàn thiện giao diện:**
  - Tối ưu hóa kích thước và độ sắc nét cho nút chuyển ngôn ngữ và các bảng điều khiển overlay.

### [v1.8.1] — 2026-11-02
- **❤️ Tích hợp nút Donate ủng hộ tác giả:**
  - Bổ sung nút **❤️ Donate** ở thanh điều hướng dưới chân popover, mở modal quét mã QR ngân hàng tiện lợi với thông điệp tri ân người dùng.
- **📋 Tối ưu phím tắt mở Clipboard HUD:**
  - Chuẩn hóa dùng duy nhất tổ hợp phím **`⌘ + ⇧ + C`** để mở bảng lịch sử Clipboard, giải phóng hoàn toàn tổ hợp `⌘ + ⇧ + V` cho các tác vụ *Paste and Match Style* mặc định của macOS và ứng dụng khác.
- **🪟 Chuẩn hóa tính năng Căn giữa cửa sổ (Center Window - Rectangle Standard):**
  - Giữ nguyên 100% kích thước (width x height) ban đầu của cửa sổ khi căn giữa, không tự ý thu nhỏ cửa sổ về kích thước mặc định như trước.
  - Khắc phục triệt để hiện tượng cửa sổ bị co cụm lại "nhỏ xíu" ở giữa màn hình khi dùng màn hình ngoài độ phân giải cao hoặc đa màn hình trên Mac mini.
  - Hỗ trợ thêm tổ hợp phím tắt chuẩn `⌃⌥C` (bên cạnh `⌃⌥⌫ / ⌃⌥Delete`) để căn giữa nhanh 1-chạm.
- **⚡ Tối ưu hóa đo lường nguồn điện & khởi động:**
  - Sửa lỗi hiển thị nhầm "Nguồn AC trực tiếp" và công suất củ sạc khi đang dùng pin cắm màn hình ngoài.
  - Loại bỏ hoàn toàn hộp thoại hỏi mật khẩu quản trị ngoài ý muốn khi mở app.

### [v1.8.0] — 2026-11-02
- **🛡️ Trung tâm Cấp quyền phần mềm (Permissions Hub):**
  - Tích hợp thẻ quản lý quyền trực quan ngay đầu tab Màn hình.
  - Tự động báo đỏ nhẹ khi hệ thống chưa đủ quyền; bấm mũi tên xổ xuống hiển thị chi tiết trạng thái, lý do cần cấp cho từng quyền (Trợ năng, Ghi màn hình, SMC Helper).
  - Tích hợp các nút 1-chạm mở thẳng đúng trang Cài đặt tương ứng trong macOS System Settings, tự động chuyển màu xanh khi cấp đủ.
- **☕ Chuyển Chống sleep màn hình sang tab Phím tắt:**
  - Di dời thẻ Caffeinate sang tab Phím tắt, nằm cạnh mục Khởi động cùng macOS để gom gọn các tiện ích hệ thống vào cùng một nơi.
- **🧹 Tích hợp mô-đun Dọn dẹp & Gỡ ứng dụng (CleanMyMac & AppCleaner Replacement):**
  - Bổ sung tab thứ 4 **Dọn dẹp** trên thanh Menu Bar của HyperMac, chia làm 3 phân vùng chuyên sâu.
  - **✨ Dọn rác hệ thống (System Junk Cleaner):** Quét song song đa luồng toàn bộ Caches, Logs, Trash và Xcode DerivedData. Dọn dẹp sạch sẽ hàng chục GB dung lượng an toàn với thuật toán C-level `du`. Tích hợp làm sạch Thùng rác qua cầu nối Finder AppleScript không cần quyền Full Disk Access.
  - **📦 Gỡ bỏ ứng dụng tận gốc (Smart App Uninstaller):** Tự động phát hiện và bóc tách toàn bộ tệp tàn dư (*leftovers*) trong `Application Support` (kể cả thư mục lồng sâu 2 cấp của Google, Microsoft, Adobe...), `Caches`, `Preferences`, `Saved Application State`, `Containers`, `Group Containers`, `WebKit Data`, `HTTPStorages`.
  - **🛡️ Cơ chế Thùng rác an toàn & Fallback Finder:** Toàn bộ ứng dụng và tệp gỡ bỏ được đưa vào `~/.Trash` (thay vì xóa vĩnh viễn), có thể khôi phục lại dễ dàng. Tự động chuyển giao quyền qua Finder khi gỡ ứng dụng thuộc quyền sở hữu quản trị `root:wheel` (như OneDrive, MS Office).
  - **📂 Dò tìm tệp lớn & cũ (Large & Old Files Finder):** Lọc nhanh tệp `≥ 100MB`, `≥ 200MB`, `≥ 500MB`, `≥ 1GB` trong Downloads, Movies, Documents. Mở nhanh trong Finder hoặc đưa vào Thùng rác 1-chạm.

### [v1.7.0] — 2026-11-01
- **✂️ Cắt & Dán tệp trong Finder (⌘X ➔ ⌘V - Windows Style):**
  - Mang trải nghiệm Cut & Paste tệp / thư mục quen thuộc từ Windows lên Finder của macOS.
  * Bấm `⌘X` để cắt tệp, `⌘V` để di chuyển (thay thế tổ hợp `⌥⌘V` khó nhớ).
  * Hủy cắt tức thì khi bấm `esc` hoặc bấm `⌘C` (sao chép).
  * Tự động nhận diện khi người dùng đang đổi tên tệp (*rename*) hoặc tìm kiếm để giữ nguyên phím tắt cắt văn bản bình thường.
  * Hiển thị thông báo nổi (floating HUD Toast) phản hồi trực quan khi cắt, di chuyển hoặc hủy.
- **🪟 Nâng cấp AltTab đa hàng & Xem trước kích thước lớn:**
  * Phóng to kích thước thumbnail xem trước (260pt x 188pt), ảnh Retina sắc nét giúp nhìn rõ nội dung cửa sổ mà không cần nheo mắt.
  * Chuyển đổi từ bố cục 1 hàng duy nhất thành lưới nhiều hàng tự động cân đối (adaptive multi-row grid).
  * Hỗ trợ các phím mũi tên `↑↓←→` để duyệt linh hoạt qua các hàng và cột trong lưới.
  * Sửa dứt điểm hiện tượng nhiều viền xanh bị kẹt khi chuyển đổi tab nhanh liên tục (thay đổi cách cập nhật bố cục).
- **🖥️ Lọc cửa sổ theo màn hình hiện tại (AltTab Screen-Isolated Mode):**
  * Thêm tùy chọn "Chỉ hiện cửa sổ trên màn hình hiện tại".
  * Khi dùng 2 hoặc nhiều màn hình, AltTab sẽ chỉ hiển thị các cửa sổ đang nằm trên màn hình mà chuột đang đứng, kèm huy hiệu nhận biết `[ 🖥️ Màn hình này ]`.
- **📐 Tùy biến tổ hợp phím Window Snap (Rectangle):**
  * `⌃ + ⌥ + ↑`: Nửa trên (.topHalf)
  * `⌃ + ⌥ + ↓`: Nửa dưới (.bottomHalf)
  * `⌃ + ⌥ + return`: Toàn màn hình (.maximize)
  * `⌃ + ⌥ + delete`: Căn giữa màn hình (.center)
  * Chia 4 góc màn hình: Hỗ trợ chording phím mũi tên liên tiếp (`←↑`, `→↑`, `←↓`, `→↓`) và các phím trực tiếp `U, I, J, K` / Numpad `7, 9, 1, 3`.
  * Hỗ trợ scale cửa sổ theo tỷ lệ chuẩn khi di chuyển qua lại giữa các màn hình có kích thước/độ phân giải khác nhau (`⌥⌘←` / `⌥⌘→`).
- **🚀 Khởi động cùng macOS (Launch at Login):**
  * Tích hợp cơ chế nền kép `SMAppService` (macOS 13+) và AppleScript `System Events` fallback giúp app tự động chạy mượt mà ngay khi đăng nhập máy Mac.
  * Thêm thẻ bật/tắt tiện lợi trong tab *Phím tắt & Cửa sổ*.
- **📂 Giao diện thu gọn (Collapsible Cards):**
  * Bổ sung nút mũi tên chevron (`chevron.down` / `chevron.up`) trên tất cả các thẻ cài đặt lớn giúp bảng điều khiển luôn gọn gàng, thanh thoát.

### [v1.6.0] — 2026-10-28
- **💾 Ô "Chép file" — xem tốc độ truyền file theo thời gian thực:**
  - Nằm trong tab **Pin & Phần cứng**, ngay dưới thanh chọn Pin / Nhiệt độ.
  - **Mặc định tắt** — bật bằng switch trên ô khi cần đo; HyperMac chỉ đo lúc bảng đang mở nên không tốn RAM/CPU khi không dùng.
  - Hiển thị tổng tốc độ đọc `↓` và ghi `↑` (MB/s) của mọi ổ vật lý đang hoạt động.
  - Tự nhận diện tên ổ: SSD nội bộ, USB, thẻ nhớ, SSD ngoài (hiện tên volume đang mount).
  - Dòng chi tiết cho biết **nguồn → đích** của phiên chép, ví dụ `U280-Pro → SSD nội bộ`.
  - Rê chuột vào ô để xem chi tiết từng ổ — hữu ích khi chép thẻ nhớ → ổ rời.
  - Lấy số liệu trực tiếp từ bộ đếm IOKit của ổ vật lý nên không cộng trùng với các volume APFS.
- **🌐 Đo tốc độ NAS qua dây LAN:**
  - Tự dò các ổ mạng đang mount (SMB/AFP/NFS), dùng bảng định tuyến để biết dây LAN nào đang gánh đường tới NAS.
  - Hiển thị tốc độ lên/xuống của interface đó kèm nhãn `LAN en0` / `LAN en1`…
- **🔍 Biết tiến trình nào đang chép:** ô hiển thị tên tiến trình (Finder, `cp`, `rsync`…) khi nó thực sự chiếm phần lớn lưu lượng, tránh báo nhầm I/O nền.
- **Sửa lỗi giao diện header:** chữ "HyperMac" không còn bị bẻ dòng chữ "c" cuối khi nhãn pin/nhiệt độ dài; nhãn trạng thái pin được rút gọn (`🔋 78%`, `🔌 Cắm điện`).
- **🔐 Hết cảnh mất quyền Trợ năng sau mỗi lần cập nhật:**
  - Bản phát hành trên GitHub giờ được ký bằng **chứng chỉ cố định** (identifier + certificate root) thay vì ad-hoc → macOS giữ nguyên quyền qua các phiên bản.
  - App tự phát hiện quyền bị vô hiệu sau update, reset entry TCC bị kẹt và hiện lại hộp thoại xin quyền — không phải xoá app rồi thêm lại.

### [v1.5.2] — 2026-10-28
- **AltTab mở tức thì (hết delay ~0.5s):**
  - Bỏ bước chụp ảnh thu nhỏ cửa sổ đồng bộ trên main thread khi vừa bấm `⌘ + Tab`.
  - HUD hiện ngay lập tức bằng icon ứng dụng; ảnh xem trước được chụp nền và cập nhật dần sau đó.
- **Clipboard History linh hoạt hơn:**
  - Thêm giới hạn **500 mục** và **∞ Không giới hạn**.
  - Thêm mục **Tự động xoá** theo tuổi: Không / 7 / 30 / 90 ngày.
  - Thêm nút **Dọn ngay** và **Xoá tất cả** (giữ mục đã ghim).
- **Phím tắt Clipboard hoạt động chuẩn xác:** `1–9` dán nhanh, `↑/↓` di chuyển, `↵` dán mục đang chọn, `⌥P` ghim, `⌥⌫` xoá.

---

## 💖 Ủng Hộ Phát Triển (Donate)

HyperMac là dự án phần mềm mã nguồn mở hoàn toàn **miễn phí** và phi lợi nhuận. Nếu HyperMac giúp ích cho công việc và trải nghiệm sử dụng máy Mac hàng ngày của bạn, việc gửi tặng tác giả một ly cà phê là nguồn động viên vô cùng to lớn để mình tiếp tục duy trì và nâng cấp phần mềm! ☕✨

<div align="center">

<img src="Resources/donate_qr.jpg" alt="Mã QR Donate HyperMac" width="260" style="border-radius: 12px; box-shadow: 0 4px 16px rgba(0,0,0,0.12);" />

<br/>

**Nguyễn Khắc Đại**  
*Quét mã bằng mọi ứng dụng ngân hàng / ví điện tử*

> *"Thật sự cảm ơn bạn đã nhấn vào nút này, từ tận đáy lòng, mình luôn trân trọng số tiền mọi người ủng hộ kể cả ít hay nhiều, điều đó cho mình một động lực rất lớn để tiếp tục phát triển phần mềm này.*  
> *Mình xin chân thành cảm ơn tấm lòng của mọi người 😊😊😊.*  
> *Nếu được, rất mong bạn có thể nhắn cho mình thông tin donate qua FB để mình có thể gửi lời cảm ơn trực tiếp đến bạn ❤️"*

[![Nhắn tin Facebook cho tác giả](https://img.shields.io/badge/💬_Nhắn_tin_qua_Facebook_cho_tác_giả-1877F2?style=for-the-badge&logo=facebook&logoColor=white)](https://dub.sh/tL0ar4i)

</div>

---

## Tác giả và giấy phép

Copyright © 2026 Nguyễn Khắc Đại ([khacdai24](https://github.com/khacdai24), [mrgoose000000-gif](https://github.com/mrgoose000000-gif)). Cảm ơn các bạn đã đóng góp cho HyperMac.

Mã nguồn hiện tại được phát hành theo [GNU GPLv3](LICENSE). Bạn có thể sửa và dùng riêng. Nếu phân phối bản dựng hoặc bản chỉnh sửa, hãy giữ thông báo bản quyền, ghi rõ các thay đổi và cung cấp mã nguồn tương ứng theo điều kiện của giấy phép. Xem [GNU GPL FAQ](https://www.gnu.org/licenses/gpl-faq.html#GPLRequireSourcePostedPublic) để biết thêm.
