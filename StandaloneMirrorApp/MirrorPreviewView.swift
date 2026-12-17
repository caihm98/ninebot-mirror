// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import SwiftUI
import UIKit

#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

/// Layout-accurate preview of how the phone screen and HUD will land on the selected dashboard:
/// native top bar / upper-right widget keepouts, safety rectangle, orientation, fit/fill and HUD.
struct MirrorPreviewView: View {
    @ObservedObject var controller: MirrorAppController
    @Environment(\.dismiss) private var dismiss
    @State private var previewHUDOverride: Bool?

    private var showPreviewHUD: Bool {
        previewHUDOverride ?? controller.hudEnabled
    }

    private var previewLandscape: Bool {
        let base: Bool
        switch controller.orientationMode {
        case .landscape: base = true
        case .portrait: base = false
        case .auto:
            let orientation = UIDevice.current.orientation
            if orientation.isLandscape { base = true }
            else if orientation.isPortrait { base = false }
            else { base = UIScreen.main.bounds.width > UIScreen.main.bounds.height }
        }
        let rotated90 = controller.manualRotationDegrees % 180 == 90
        return rotated90 ? !base : base
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    previewCard
                    controlsCard
                    infoCard
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
            .background(MirrorTheme.bg.ignoresSafeArea())
            .navigationTitle("投屏效果预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(MirrorTheme.accentText)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Canvas

    private var previewCard: some View {
        let profile = controller.targetModel.screenProfile
        let aspect = CGFloat(controller.targetModel.width) / CGFloat(max(1, controller.targetModel.height))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("\(controller.targetModel.displayName) · \(controller.targetModel.resolutionText)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MirrorTheme.textSecondary)
                Spacer(minLength: 0)
                Text("模拟手机画面")
                    .font(.caption2)
                    .foregroundStyle(MirrorTheme.textTertiary)
            }

            GeometryReader { geo in
                let canvasW = geo.size.width
                let canvasH = geo.size.height
                let sx = canvasW / CGFloat(max(1.0, profile.width))
                let sy = canvasH / CGFloat(max(1.0, profile.height))
                let safeTL: CGRect = {
                    if !controller.avoidDashboardKeepouts {
                        return CGRect(x: 0, y: 0, width: CGFloat(profile.width), height: CGFloat(profile.height))
                    }
                    return profile.mirrorSafeContentRectTopLeft
                }()
                let safeRect = CGRect(
                    x: safeTL.minX * sx,
                    y: safeTL.minY * sy,
                    width: safeTL.width * sx,
                    height: safeTL.height * sy
                )
                let hudTL = profile.mirrorHUDRectTopLeft
                let hudRect = CGRect(
                    x: hudTL.minX * sx,
                    y: hudTL.minY * sy,
                    width: hudTL.width * sx,
                    height: hudTL.height * sy
                )

                ZStack(alignment: .topLeading) {
                    Color.black

                    mockPhoneContent(in: safeRect)

                    hudDockPreview(in: hudRect)

                    Rectangle()
                        .stroke(MirrorTheme.accent.opacity(0.55), lineWidth: 1)
                        .frame(width: max(0, safeRect.width), height: max(0, safeRect.height))
                        .position(x: safeRect.midX, y: safeRect.midY)

                    if profile.topInset > 0 {
                        let bar = CGRect(x: 0, y: 0, width: canvasW, height: CGFloat(profile.topInset) * sy)
                        keepoutBox(rect: bar, title: "原车状态栏", detail: "")
                    }
                    if let fk = profile.floatingKeepout {
                        let keep = CGRect(
                            x: CGFloat(fk.x) * sx,
                            y: CGFloat(fk.y) * sy,
                            width: CGFloat(fk.width) * sx,
                            height: CGFloat(fk.height) * sy
                        )
                        keepoutBox(rect: keep, title: "原车小组件", detail: "速度 · 功率 · 电量")
                    }
                }
                .frame(width: canvasW, height: canvasH)
            }
            .aspectRatio(aspect, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(MirrorTheme.border, lineWidth: 1)
            )

            Text("黄色虚线是仪表固件的原生状态栏和右上角小组件；蓝框是手机画面安全区；原车小组件正下方的虚线框是 HUD 状态区（1–3 个信息小组件）。HUD 预览为模拟数据，实际显示需要车辆蓝牙凭证在线。")
                .font(.caption2)
                .foregroundStyle(MirrorTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(MirrorTheme.surface, in: RoundedRectangle(cornerRadius: MirrorTheme.cardRadius, style: .continuous))
    }

    private func mockPhoneContent(in safe: CGRect) -> some View {
        let landscape = previewLandscape
        let mockW: CGFloat = landscape ? 16 : 9
        let mockH: CGFloat = landscape ? 9 : 16
        let fit = controller.mirrorFitMode == .fit
        let scaleX = safe.width / mockW
        let scaleY = safe.height / mockH
        let zoom = max(0.5, min(2.5, controller.contentZoom))
        let scale = (fit ? min(scaleX, scaleY) : max(scaleX, scaleY)) * zoom
        let drawW = mockW * scale
        let drawH = mockH * scale
        let centerX = safe.midX + max(-0.35, min(0.35, controller.contentOffsetX)) * safe.width
        let centerY = safe.midY + max(-0.35, min(0.35, controller.contentOffsetY)) * safe.height
        return ZStack {
            MockPhoneScreen(landscape: landscape)
                .frame(width: drawW, height: drawH)
        }
        .frame(width: max(0, safe.width), height: max(0, safe.height))
        .clipped()
        .position(x: centerX, y: centerY)
    }

    private func hudDockPreview(in rect: CGRect) -> some View {
        let modules = Array(controller.hudModules.prefix(3))
        return ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(MirrorTheme.accent.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))

            if showPreviewHUD && !modules.isEmpty {
                VStack(spacing: 3) {
                    ForEach(Array(modules.enumerated()), id: \.offset) { _, module in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(module.shortTitle)
                                .font(.system(size: max(6, rect.width * 0.045), weight: .semibold))
                                .lineLimit(1)
                                .foregroundStyle(.white.opacity(0.62))
                            Text(previewValue(for: module))
                                .font(.system(size: max(8, rect.width * 0.075), weight: .bold, design: .rounded).monospacedDigit())
                                .lineLimit(1)
                                .minimumScaleFactor(0.45)
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(.horizontal, max(4, rect.width * 0.03))
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
                .padding(3)
            } else {
                VStack(spacing: 2) {
                    Text("HUD 区")
                        .font(.system(size: max(7, rect.width * 0.075), weight: .semibold))
                        .lineLimit(1)
                    Text(modules.isEmpty ? "未选小组件" : "1–3 个小组件")
                        .font(.system(size: max(6, rect.width * 0.055), weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(MirrorTheme.accentText.opacity(0.88))
            }
        }
        .frame(width: max(0, rect.width), height: max(0, rect.height))
        .position(x: rect.midX, y: rect.midY)
        .allowsHitTesting(false)
    }

    private func previewValue(for module: MirrorHUDModule) -> String {
        switch module {
        case .speed: return "36 km/h"
        case .power: return "1.2 kW"
        case .tirePressure: return "2.2 / 2.4 bar"
        case .battery: return "78%"
        case .range: return "42 km"
        case .gear: return "D"
        case .tripDistance: return "12.6 km"
        case .tripDuration: return "18:32"
        case .voltage: return "52.4 V"
        case .maxSpeed: return "58 km/h"
        case .tireTemperature: return "28 / 30℃"
        }
    }

    private func keepoutBox(rect: CGRect, title: String, detail: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(MirrorTheme.amber.opacity(0.12))
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(MirrorTheme.amber.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            VStack(spacing: 1) {
                Text(title)
                    .font(.system(size: rect.height > 44 ? 9 : 7, weight: .semibold))
                    .lineLimit(1)
                if !detail.isEmpty, rect.height > 60 {
                    Text(detail)
                        .font(.system(size: 7, weight: .medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(MirrorTheme.amber)
            .padding(2)
        }
        .frame(width: max(0, rect.width), height: max(0, rect.height))
        .position(x: rect.midX, y: rect.midY)
    }

    // MARK: - Controls

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("预览设置")
                .font(.headline)
                .foregroundStyle(MirrorTheme.textPrimary)

            Picker("屏幕方向", selection: $controller.orientationMode) {
                ForEach(MirrorOrientationMode.allCases, id: \.self) { mode in
                    Text(mode.shortLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Picker("画面适配", selection: $controller.mirrorFitMode) {
                ForEach(MirrorFitMode.allCases, id: \.self) { mode in
                    Text(mode.shortLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Toggle("避开原车状态栏和右上角小组件", isOn: $controller.avoidDashboardKeepouts)
                .disabled(controller.targetModel.brand == .zeeho)
                .tint(MirrorTheme.accent)

            Toggle("显示 HUD 预览（模拟数据）", isOn: Binding(
                get: { showPreviewHUD },
                set: { previewHUDOverride = $0 }
            ))
            .tint(MirrorTheme.accent)

            Text("这里改方向/适配/避让会同步到实际镜像配置；HUD 预览开关只影响本预览，实际显示仍由「数据显示 HUD」和蓝牙凭证在线状态决定。放哪些信息到「设置 → 功能设置 → HUD 信息小组件」里选择（最多 3 个，也可以只选 1 个）。")
                .font(.caption2)
                .foregroundStyle(MirrorTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(MirrorTheme.surface, in: RoundedRectangle(cornerRadius: MirrorTheme.cardRadius, style: .continuous))
    }

    // MARK: - Info

    private var infoCard: some View {
        let profile = controller.targetModel.screenProfile
        let safe = controller.avoidDashboardKeepouts
            ? profile.mirrorSafeContentRectTopLeft
            : CGRect(x: 0, y: 0, width: CGFloat(profile.width), height: CGFloat(profile.height))
        let keepoutText: String = {
            if controller.targetModel.brand != .ninebot {
                return "极核车型没有原车小组件避让区，使用完整画布。"
            }
            if !controller.avoidDashboardKeepouts {
                return "避让已关闭：手机画面会铺满整个画布，右上角原车小组件会覆盖画面；HUD 仍放在其正下方区域（会叠在画面上）。"
            }
            return "安全区：\(Int(safe.width.rounded()))×\(Int(safe.height.rounded()))，起点 (\(Int(safe.minX.rounded())), \(Int(safe.minY.rounded())))；区域外保持黑色。"
        }()
        let hudSummary: String = {
            guard controller.hudEnabled else { return "关闭（默认）" }
            let names = controller.hudModules.map { $0.shortTitle }.joined(separator: " / ")
            return names.isEmpty ? "开启，但未选信息小组件" : "开启：\(names)（需车辆蓝牙凭证在线）"
        }()
        return VStack(alignment: .leading, spacing: 7) {
            previewRow("仪表", "\(controller.targetModel.displayName) · \(controller.targetModel.width)×\(controller.targetModel.height)")
            previewRow("方向", controller.orientationMode.displayName)
            previewRow("手动旋转", "+\(controller.manualRotationDegrees)°")
            previewRow("微调", "缩放 \(Int((controller.contentZoom * 100).rounded()))% · 偏移 (\(Int((controller.contentOffsetX * 100).rounded()))%, \(Int((controller.contentOffsetY * 100).rounded()))%)")
            previewRow("适配", controller.mirrorFitMode.displayName)
            previewRow("HUD", hudSummary)
            previewRow("避让", keepoutText)
        }
        .padding(14)
        .background(MirrorTheme.surface, in: RoundedRectangle(cornerRadius: MirrorTheme.cardRadius, style: .continuous))
    }

    private func previewRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MirrorTheme.textTertiary)
                .frame(width: 34, alignment: .leading)
            Text(value)
                .font(.caption)
                .foregroundStyle(MirrorTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Lightweight sample "phone screen" used only for the layout preview.
private struct MockPhoneScreen: View {
    let landscape: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.05, green: 0.15, blue: 0.20), Color(red: 0.03, green: 0.08, blue: 0.13)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Canvas { context, size in
                    var grid = Path()
                    for i in 1..<6 {
                        let x = size.width * CGFloat(i) / 6.0
                        let y = size.height * CGFloat(i) / 6.0
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(grid, with: .color(.white.opacity(0.06)), lineWidth: 1)

                    var route = Path()
                    route.move(to: CGPoint(x: size.width * 0.28, y: size.height * 0.92))
                    route.addCurve(
                        to: CGPoint(x: size.width * 0.55, y: size.height * 0.55),
                        control1: CGPoint(x: size.width * 0.32, y: size.height * 0.70),
                        control2: CGPoint(x: size.width * 0.50, y: size.height * 0.68)
                    )
                    route.addCurve(
                        to: CGPoint(x: size.width * 0.76, y: size.height * 0.20),
                        control1: CGPoint(x: size.width * 0.60, y: size.height * 0.42),
                        control2: CGPoint(x: size.width * 0.74, y: size.height * 0.36)
                    )
                    context.stroke(
                        route,
                        with: .color(MirrorTheme.accent),
                        style: StrokeStyle(lineWidth: max(2.5, size.width * 0.012), lineCap: .round, lineJoin: .round)
                    )
                    context.fill(
                        Path(ellipseIn: CGRect(x: size.width * 0.24, y: size.height * 0.86, width: 12, height: 12)),
                        with: .color(.white)
                    )
                    context.fill(
                        Path(ellipseIn: CGRect(x: size.width * 0.72, y: size.height * 0.14, width: 12, height: 12)),
                        with: .color(MirrorTheme.green)
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("9:41")
                            .font(.system(size: max(8, min(14, w * 0.035)), weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Image(systemName: "location.fill")
                            .font(.system(size: max(8, min(13, w * 0.03))))
                            .foregroundStyle(MirrorTheme.accentText)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "location.north.fill")
                            .font(.system(size: max(11, min(18, w * 0.045)), weight: .bold))
                            .foregroundStyle(MirrorTheme.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("手机画面预览")
                                .font(.system(size: max(10, min(16, w * 0.04)), weight: .bold))
                                .foregroundStyle(.white.opacity(0.95))
                            Text(landscape ? "横屏地图 / 导航" : "竖屏地图 / 导航")
                                .font(.system(size: max(8, min(12, w * 0.028)), weight: .medium))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer(minLength: 0)
                    }
                }
                .padding(max(8, min(16, w * 0.035)))
            }
            .frame(width: w, height: h)
        }
    }
}
#endif
