import SwiftUI
import AppKit

// Hallmark · component: app audio mixer card · genre: modern-minimal · theme: HyperMac native
// Hallmark · pre-emit critique: P5 H5 E5 S5 R5 V4
// Uses existing FS / Rad / Tone tokens, single-line controls, zero idle CPU via lazy Process Taps.

struct AppAudioMixerCardView: View {
    @ObservedObject var manager: AppAudioMixerManager = AppAudioMixerManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow

            if manager.isExpanded {
                Divider().opacity(0.35)

                if !manager.isSupportedOS {
                    Text(tr("Tính năng chỉnh âm lượng từng ứng dụng yêu cầu macOS 14.2 trở lên.", "Per-app volume mixer requires macOS 14.2 or later."))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    if let err = manager.errorMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: FS.caption))
                                .foregroundStyle(Tone.warn)
                            Text(err)
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Button(tr("Mở Cài đặt", "Settings")) {
                                manager.openAudioCapturePrivacySettings()
                            }
                            .font(.system(size: FS.caption, weight: .semibold))
                            .controlSize(.mini)
                        }
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: Rad.sm).fill(Tone.warn.opacity(0.12)))
                    }

                    if manager.apps.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "speaker.slash")
                                .font(.system(size: FS.body))
                                .foregroundStyle(.secondary)
                            Text(tr("Chưa có ứng dụng nào đang phát âm thanh. Hãy phát nhạc/video để chỉnh riêng.", "No apps are currently playing audio. Start media playback to mix per app."))
                                .font(.system(size: FS.caption))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                    } else {
                        VStack(spacing: 7) {
                            ForEach(manager.apps) { app in
                                appRow(app)
                            }
                        }
                    }
                }
            }
        }
        .padding(10)
        .cardBackground()
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: FS.body, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(tr("Âm lượng từng ứng dụng", "Per-App Volume Mixer"))
                        .font(.system(size: FS.label, weight: .semibold))
                        .lineLimit(1)
                    if manager.activeModifiedCount > 0 {
                        Text("\(manager.activeModifiedCount)")
                            .font(.system(size: FS.caption, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text(manager.defaultOutputName.isEmpty
                     ? tr("Chỉnh 0–200% & tắt tiếng riêng từng app", "Adjust 0–200% & mute each app independently")
                     : tr("Đầu ra: \(manager.defaultOutputName)", "Output: \(manager.defaultOutputName)"))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if manager.activeModifiedCount > 0 {
                Button {
                    manager.resetAll()
                } label: {
                    Text(tr("Đặt lại", "Reset"))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: Rad.sm).fill(Color.primary.opacity(0.06)))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(tr("Trả toàn bộ ứng dụng về 100%", "Reset all apps to 100%"))
            }

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    manager.isExpanded.toggle()
                }
            } label: {
                Image(systemName: manager.isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.primary.opacity(manager.isExpanded ? 0.08 : 0.04)))
            }
            .buttonStyle(.plain)
        }
    }

    private func appRow(_ app: AudioAppItem) -> some View {
        let pct = app.isMuted ? 0 : Int((app.volume * 100).rounded())
        let isBoost = !app.isMuted && app.volume > 1.02

        return VStack(spacing: 4) {
            HStack(spacing: 7) {
                Image(nsImage: app.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                Text(app.name)
                    .font(.system(size: FS.label, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if app.isPlayingAudio {
                    Circle()
                        .fill(Tone.good)
                        .frame(width: 5, height: 5)
                }

                Spacer(minLength: 4)

                Text("\(pct)%")
                    .font(.system(size: FS.caption, weight: .semibold, design: .monospaced))
                    .foregroundStyle(app.isMuted ? Tone.bad : (isBoost ? Tone.warn : .secondary))
                    .frame(minWidth: 34, alignment: .trailing)

                Button {
                    manager.toggleMute(for: app.id)
                } label: {
                    Image(systemName: app.isMuted ? "speaker.slash.fill" : (pct > 100 ? "speaker.wave.3.fill" : "speaker.wave.2.fill"))
                        .font(.system(size: FS.caption, weight: .semibold))
                        .foregroundStyle(app.isMuted ? Tone.bad : .secondary)
                        .frame(width: 22, height: 20)
                        .background(RoundedRectangle(cornerRadius: Rad.sm).fill(app.isMuted ? Tone.bad.opacity(0.14) : Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)
                .help(app.isMuted ? tr("Bật tiếng lại", "Unmute") : tr("Tắt tiếng ứng dụng này", "Mute this app"))

                if app.isModified {
                    Button {
                        manager.resetApp(app.id)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: FS.caption - 1, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help(tr("Về mặc định 100%", "Reset to 100%"))
                }
            }

            Slider(
                value: Binding<Double>(
                    get: { Double(app.isMuted ? 0 : app.volume) },
                    set: { manager.setVolume(Float($0), for: app.id) }
                ),
                in: 0.0...2.0,
                step: 0.05
            )
            .controlSize(.mini)
            .tint(app.isMuted ? Tone.bad : (isBoost ? Tone.warn : Color.accentColor))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: Rad.sm, style: .continuous)
                .fill(app.isModified ? Color.accentColor.opacity(0.06) : Color.primary.opacity(0.03))
        )
    }
}

