// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

enum SupportPanel {
    case refund
    case donate
}

/* Hallmark · component: support modal · theme: macOS system tokens · pre-emit critique: P5 H5 E4 S5 R5 V4 */
struct SupportModalView: View {
    let onClose: () -> Void

    @State private var licenseCode: String?
    @State private var showCopyResult = false
    @State private var copySucceeded = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(tr("Hoàn tiền bản v2.0.0", "Refund for v2.0.0"))
                        .font(.system(size: FS.subhead, weight: .semibold))
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Đóng", "Close"))
                    .keyboardShortcut(.cancelAction)
                }

                refundContent
            }
            .font(.system(size: FS.body))
            .padding(16)
            .frame(width: 304)
            .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: Rad.md))
            .overlay(RoundedRectangle(cornerRadius: Rad.md).strokeBorder(.quaternary))
            .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
        }
        .onAppear {
            licenseCode = RefundLicenseReceipt.savedCode()
        }
    }

    private var refundContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Nếu đã mua HyperMac, hãy dùng mã bản quyền cũ để điền biểu mẫu hoàn tiền bên dưới.",
                    "If you purchased HyperMac, enter your old license code in the refund form below."))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let licenseCode {
                LabeledContent(tr("Mã đã lưu", "Saved code")) {
                    Text(licenseCode)
                        .font(.system(size: FS.body, weight: .medium, design: .monospaced))
                }
                Button {
                    copySucceeded = ClipboardManager.shared.copySensitiveText(licenseCode)
                    showCopyResult = true
                } label: {
                    Label(
                        showCopyResult && copySucceeded ? tr("Đã sao chép", "Copied") : tr("Sao chép mã", "Copy code"),
                        systemImage: showCopyResult && copySucceeded ? "checkmark" : "doc.on.doc"
                    )
                }
                if showCopyResult && !copySucceeded {
                    Text(tr("Chưa sao chép được. Bạn có thể nhập mã bằng tay.", "Copy failed. You can type the code manually."))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(tr("Không tìm thấy mã trên máy này. Nếu đã mua, hãy mở biểu mẫu bên dưới để xem cách đối chiếu giao dịch.",
                        "No license code was found on this Mac. If you purchased HyperMac, open the form below for help finding your payment."))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Link(tr("Điền link hoàn tiền", "Fill out the refund form"),
                 destination: URL(string: "https://forms.gle/qwS6U2UKSDUfdHGeA")!)
        }
    }
}

/* Hallmark · restored Donate dialog · theme: macOS system tokens · pre-emit critique: P5 H5 E4 S5 R4 V4 */
struct DonateModalView: View {
    let onClose: () -> Void

    var body: some View {
        ZStack {
            // Dimmed semi-transparent backdrop
            Color.black.opacity(0.45)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    onClose()
                }

            // Modal Dialog Card
            VStack(spacing: 8) {
                // Header Bar
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "heart.circle.fill")
                            .font(.system(size: FS.value, weight: .bold))
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 0) {
                            Text(tr("Ủng hộ tác giả (Donate)", "Support Author (Donate)"))
                                .font(.system(size: FS.body, weight: .semibold))
                            Text(tr("Tiếp thêm động lực phát triển HyperMac", "Fuel HyperMac's continuous development"))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    Button {
                        onClose()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: FS.title))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(tr("Đóng", "Close"))
                    .accessibilityLabel(tr("Đóng", "Close"))
                    .keyboardShortcut(.cancelAction)
                }

                Divider()

                // Content
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 8) {
                        // QR Code Image
                        if let url = Bundle.main.url(forResource: "donate_qr", withExtension: "jpg"),
                           let qrImg = NSImage(contentsOf: url) {
                            VStack(spacing: 4) {
                                Image(nsImage: qrImg)
                                    .resizable()
                                    .accessibilityLabel(tr("Mã QR ủng hộ HyperMac", "HyperMac donation QR code"))
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxWidth: 205, maxHeight: 255)
                                    .clipShape(RoundedRectangle(cornerRadius: Rad.md, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                                            .stroke(Color.accentColor.opacity(0.3), lineWidth: 1.2)
                                    )
                                    .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 3)

                                Text(tr("Quét mã bằng mọi app ngân hàng", "Scan QR with any banking app"))
                                    .font(.system(size: FS.caption, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 1)
                        }

                        // Message Box
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr(
                                "Thật sự cảm ơn bạn đã nhấn vào nút này, từ tận đáy lòng, mình luôn trân trọng số tiền mọi người ủng hộ kể cả ít hay nhiều, điều đó cho mình một động lực rất lớn để tiếp tục phát triển phần mềm này.",
                                "Thank you so much for clicking this button. From the bottom of my heart, I truly appreciate any contribution, big or small. It gives me great motivation to keep maintaining and improving this app."
                            ))
                                .font(.system(size: FS.label))
                                .lineSpacing(2.5)
                                .foregroundStyle(.primary.opacity(0.92))
                                .fixedSize(horizontal: false, vertical: true)

                            Text(tr(
                                "Mình xin chân thành cảm ơn tấm lòng của mọi người 😊😊😊.",
                                "I sincerely thank each and every one of you for your support 😊😊😊."
                            ))
                                .font(.system(size: FS.label, weight: .semibold))
                                .lineSpacing(2.5)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(tr(
                                "Nếu được, rất mong bạn có thể nhắn cho mình thông tin donate qua FB để mình có thể gửi lời cảm ơn trực tiếp đến bạn ❤️",
                                "If possible, please send me a quick message on Facebook so I can thank you personally ❤️"
                            ))
                                .font(.system(size: FS.label))
                                .lineSpacing(2.5)
                                .foregroundStyle(.primary.opacity(0.92))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                                .fill(Color.accentColor.opacity(0.07))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                                .stroke(Color.accentColor.opacity(0.10), lineWidth: 1)
                        )

                        // Facebook Link Button
                        Button {
                            NSWorkspace.shared.open(RefundLicenseReceipt.authorContactURL)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "bubble.left.and.bubble.right.fill")
                                    .font(.system(size: FS.label))
                                Text(tr("Nhắn tin qua Facebook cho tác giả ↗", "Message author on Facebook ↗"))
                                    .font(.system(size: FS.label, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                            .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 2)
                }
                .frame(maxHeight: 515)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: Rad.md)
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: Color.black.opacity(0.28), radius: 16, x: 0, y: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Rad.md)
                    .stroke(Color.primary.opacity(0.1), lineWidth: 1)
            )
            .padding(.horizontal, 16)
        }
    }
}
