// Hallmark · component: fan status · theme: HyperMac native · pre-emit critique: P4 H4 E4 S5 R5 V4
import SwiftUI

/// Thẻ điều khiển quạt kiểu iStat Menus: System Controlled / Medium / High + thanh trượt %.
struct FanControlCardView: View {
    @ObservedObject var fan: FanManager

    var body: some View {
        if fan.fanCount > 0 {
            VStack(alignment: .leading, spacing: 7) {
                header
                modeRow
                if fan.mode == .curve || fan.isCurveEditorExpanded {
                    curveSection
                }
                sliderRow
                statusRow
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: Rad.md, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: Rad.md).stroke(Color.primary.opacity(0.06), lineWidth: 1))
            )
            .onAppear { syncSlider() }
            .onChange(of: fan.targetRPM) { if !fan.isDragging { syncSlider() } }
            .onChange(of: fan.mode) { if !fan.isDragging { syncSlider() } }
            // Ở chế độ System, thanh trượt bám theo tốc độ quạt thực tế (như iStat Menus).
            .onChange(of: fan.currentRPM) {
                if !fan.isDragging && fan.mode == .system { syncSlider() }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "fanblades.fill")
                    .font(.system(size: FS.title, weight: .bold))
                    .foregroundStyle(.secondary)
                Text(fan.fanCount > 1 ? tr("Quạt (\(fan.fanCount))", "Fans (\(fan.fanCount))") : tr("Quạt", "Fan"))
                    .font(.system(size: FS.body, weight: .bold))
                Spacer()
                Text(fan.isRPMAvailable ? "\(Self.fmt(fan.currentRPM)) RPM" : tr("Chưa đọc được RPM", "RPM unavailable"))
                    .font(.system(size: FS.body, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            rpmBar
        }
    }

    /// Thanh RPM thực tế (0 → max), như thanh quạt trong iStat Menus.
    private var rpmBar: some View {
        GeometryReader { geo in
            let ratio = fan.maxRPM > 0 ? min(max(fan.currentRPM / fan.maxRPM, 0), 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: max(ratio > 0 ? 4 : 0, geo.size.width * ratio))
                    .animation(.easeOut(duration: 0.25), value: ratio)
            }
        }
        .frame(height: 5)
        .accessibilityLabel(tr("Tốc độ quạt thực tế", "Actual fan speed"))
        .accessibilityValue("\(Self.fmt(fan.currentRPM)) RPM")
    }

    private static func fmt(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))"
    }

    private var modeRow: some View {
        HStack(spacing: 5) {
            modeButton(tr("Hệ thống", "System"), active: fan.mode == .system, isSystem: true) { fan.selectSystem() }
            modeButton("Medium", active: fan.mode == .medium) { fan.selectMedium() }
            modeButton("High", active: fan.mode == .high) { fan.selectHigh() }
            modeButton(tr("Đường cong", "Curve"), active: fan.mode == .curve) { fan.selectCurve() }
        }
    }

    private var curveSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: FS.caption, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(tr("Đường cong quạt (Pro)", "Fan Curve (Pro)"))
                    .font(.system(size: FS.caption, weight: .semibold))
                if let t = fan.lastCurveTempC, fan.mode == .curve {
                    Text("· \(Int(t.rounded()))°C")
                        .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.accentColor)
                }
                Spacer()
                Button {
                    fan.resetCurveToDefault()
                } label: {
                    Text(tr("Mặc định", "Reset"))
                        .font(.system(size: FS.caption))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            // Thermal Source Picker
            HStack(spacing: 4) {
                ForEach(FanThermalSource.allCases) { src in
                    let active = fan.curveProfile.source == src
                    Button {
                        fan.setCurveSource(src)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: src.iconName)
                                .font(.system(size: FS.caption))
                            Text(tr(src.labelVI, src.labelEN))
                                .font(.system(size: FS.caption, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3.5)
                        .background(RoundedRectangle(cornerRadius: Rad.sm).fill(active ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.05)))
                        .foregroundStyle(active ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Visual Curve Plot
            Canvas { ctx, size in
                let minT = 30.0, maxT = 95.0
                let nodes = fan.curveProfile.nodes
                guard nodes.count >= 2 else { return }

                func pt(_ temp: Double, _ pct: Double) -> CGPoint {
                    let x = CGFloat((temp - minT) / (maxT - minT)) * size.width
                    let y = size.height - CGFloat(pct / 100.0) * size.height
                    return CGPoint(x: min(max(x, 0), size.width), y: min(max(y, 0), size.height))
                }

                // Gridlines
                for gridY in [0.25, 0.5, 0.75] {
                    var g = Path()
                    g.move(to: CGPoint(x: 0, y: size.height * gridY))
                    g.addLine(to: CGPoint(x: size.width, y: size.height * gridY))
                    ctx.stroke(g, with: .color(.primary.opacity(0.07)), lineWidth: 1)
                }

                // Curve polyline
                var line = Path()
                line.move(to: pt(minT, nodes[0].speedPercent))
                for n in nodes { line.addLine(to: pt(n.tempC, n.speedPercent)) }
                line.addLine(to: pt(maxT, nodes.last?.speedPercent ?? 100))
                ctx.stroke(line, with: .color(.accentColor), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                // Nodes
                for n in nodes {
                    let p = pt(n.tempC, n.speedPercent)
                    let dot = CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)
                    ctx.fill(Path(ellipseIn: dot), with: .color(.accentColor))
                }
            }
            .frame(height: 56)
            .padding(4)
            .background(RoundedRectangle(cornerRadius: Rad.sm).fill(Color.primary.opacity(0.03)))

            // Editable Node Rows
            VStack(spacing: 4) {
                ForEach(fan.curveProfile.nodes) { node in
                    HStack(spacing: 6) {
                        HStack(spacing: 3) {
                            Button("-") { fan.updateCurveNode(id: node.id, tempC: node.tempC - 2) }
                                .buttonStyle(.plain).frame(width: 16, height: 16).background(Circle().fill(Color.primary.opacity(0.07)))
                            Text("\(Int(node.tempC))°C")
                                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                                .monospacedDigit().frame(width: 34)
                            Button("+") { fan.updateCurveNode(id: node.id, tempC: node.tempC + 2) }
                                .buttonStyle(.plain).frame(width: 16, height: 16).background(Circle().fill(Color.primary.opacity(0.07)))
                        }
                        Image(systemName: "arrow.right")
                            .font(.system(size: FS.caption))
                            .foregroundStyle(.tertiary)
                        HStack(spacing: 3) {
                            Button("-") { fan.updateCurveNode(id: node.id, speedPercent: node.speedPercent - 5) }
                                .buttonStyle(.plain).frame(width: 16, height: 16).background(Circle().fill(Color.primary.opacity(0.07)))
                            Text("\(Int(node.speedPercent))%")
                                .font(.system(size: FS.caption, weight: .semibold, design: .rounded))
                                .monospacedDigit().frame(width: 34)
                            Button("+") { fan.updateCurveNode(id: node.id, speedPercent: node.speedPercent + 5) }
                                .buttonStyle(.plain).frame(width: 16, height: 16).background(Circle().fill(Color.primary.opacity(0.07)))
                        }
                        Spacer()
                        Text("\(Self.fmt(fan.rpm(forPercent: node.speedPercent))) RPM")
                            .font(.system(size: FS.caption, design: .rounded))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: Rad.sm).fill(Color.primary.opacity(0.035)))
    }

    private func modeButton(_ title: String, active: Bool, isSystem: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: isSystem ? action : handleModeTap(action)) {
            Text(title)
                .font(.system(size: FS.label, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: Rad.sm).fill(active ? Color.accentColor : Color.primary.opacity(0.07)))
                .foregroundStyle(active ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .disabled(!isSystem && !fan.isAvailable)
    }

    /// Nếu chưa có helper thì bấm bất kỳ chế độ nào ngoài System sẽ mở cài đặt helper.
    private func handleModeTap(_ action: @escaping () -> Void) -> () -> Void {
        return {
            if !fan.isHelperReady {
                fan.installHelperIfNeeded()
            } else {
                action()
            }
        }
    }

    private var sliderRow: some View {
        VStack(spacing: 3) {
            HStack {
                Text(fan.mode == .unknown ? tr("Chưa xác nhận trạng thái quạt", "Fan state unconfirmed") : fan.mode == .system
                     ? tr("Tự động (hệ thống) · kéo để đặt tay", "Automatic (system) · drag to set manually")
                     : (fan.mode == .manual ? tr("Thủ công", "Manual") : tr("Tốc độ đặt", "Target speed")))
                    .font(.system(size: FS.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                if fan.targetRPM > 0 || fan.isDragging {
                    Text("\(Self.fmt(fan.rpm(forPercent: fan.sliderPercent))) RPM (\(Int(fan.sliderPercent.rounded()))%)")
                        .font(.system(size: FS.label, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
            Slider(
                value: $fan.sliderPercent,
                in: Double(fan.minPercent)...100,
                onEditingChanged: { editing in
                    fan.isDragging = editing
                    if !editing { commitSlider() }
                }
            )
            .controlSize(.small)
            .disabled(!fan.isHelperReady || !fan.isAvailable || fan.mode == .unknown)
            .accessibilityLabel(tr("Tốc độ quạt thủ công", "Manual fan speed"))
            .accessibilityValue("\(Int(fan.sliderPercent.rounded()))%")
            HStack {
                Text("\(Self.fmt(fan.minRPM)) RPM")
                Spacer()
                Text("\(Self.fmt(fan.maxRPM)) RPM")
            }
            .font(.system(size: FS.caption))
            .foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        if fan.isBusy {
            Label(tr("Đang áp dụng và xác minh…", "Applying and verifying…"), systemImage: "hourglass")
                .font(.system(size: FS.caption)).foregroundStyle(.secondary)
        }
        if let msg = fan.errorMessage {
            Label(msg, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: FS.caption))
                .foregroundStyle(.orange)
        } else if !fan.isHelperReady {
            Button {
                fan.installHelperIfNeeded()
            } label: {
                Label(tr("Cài/cập nhật helper để điều khiển quạt",
                         "Install/update helper to control the fan"),
                      systemImage: "lock.shield")
                    .font(.system(size: FS.caption, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        } else if fan.safetyTripped {
            Label(tr("Quá nóng: quạt do hệ thống điều khiển.", "Too hot: fan under system control."),
                  systemImage: "flame.fill")
                .font(.system(size: FS.caption))
                .foregroundStyle(.red)
        }
    }

    private func syncSlider() {
        if fan.mode == .system || fan.targetRPM <= 0 {
            fan.sliderPercent = max(Double(fan.minPercent), Double(fan.percent(forRPM: fan.currentRPM)))
        } else {
            fan.sliderPercent = Double(fan.percent(forRPM: fan.targetRPM))
        }
    }

    private func commitSlider() {
        guard fan.isHelperReady else { return }
        fan.setManual(rpm: fan.rpm(forPercent: fan.sliderPercent))
    }
}
