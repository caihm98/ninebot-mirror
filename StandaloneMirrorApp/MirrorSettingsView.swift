// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import SwiftUI
#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

/// Dedicated settings hub. Bluetooth-credential features, frame-rate controls and general
/// function/HUD settings each live in their own navigable page instead of one long home screen.
struct MirrorSettingsView: View {
    @ObservedObject var controller: MirrorAppController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("当前状态") {
                    SettingsStatusRow(controller: controller)
                        .listRowBackground(MirrorTheme.surface)
                }

                Section("独立设置页") {
                    NavigationLink {
                        BLEFeatureSettingsView(controller: controller)
                    } label: {
                        SettingsLinkRow(
                            icon: "lock.shield.fill",
                            tint: MirrorTheme.green,
                            title: "蓝牙凭证功能",
                            subtitle: "自动开屏、断连自动重连等常用凭证功能"
                        )
                    }
                    .listRowBackground(MirrorTheme.surface)

                    NavigationLink {
                        FrameRateSettingsView(controller: controller)
                    } label: {
                        SettingsLinkRow(
                            icon: "speedometer",
                            tint: MirrorTheme.accentText,
                            title: "帧率设置",
                            subtitle: "基础帧率；车速自适应等高级帧率选项在「高级选项」"
                        )
                    }
                    .listRowBackground(MirrorTheme.surface)

                    NavigationLink {
                        FunctionSettingsView(controller: controller)
                    } label: {
                        SettingsLinkRow(
                            icon: "slider.horizontal.3",
                            tint: MirrorTheme.amber,
                            title: "功能设置",
                            subtitle: "画面方向、适配、避让、HUD 区与最多 3 个信息小组件、投屏预览"
                        )
                    }
                    .listRowBackground(MirrorTheme.surface)

                    NavigationLink {
                        AdvancedSettingsView(controller: controller)
                    } label: {
                        SettingsLinkRow(
                            icon: "wrench.and.screwdriver.fill",
                            tint: MirrorTheme.textSecondary,
                            title: "高级选项",
                            subtitle: "目标仪表/IP、旋转方向、上电自动准备、下电结束、凭证门锁、车型预设、动态帧率、运行日志"
                        )
                    }
                    .listRowBackground(MirrorTheme.surface)

                    NavigationLink {
                        MirrorDiagnosticsView(controller: controller)
                    } label: {
                        SettingsLinkRow(
                            icon: "waveform.path.ecg",
                            tint: MirrorTheme.green,
                            title: "连接检查",
                            subtitle: "检查蓝牙、凭证、手机与仪表网络、投屏和 HUD 状态"
                        )
                    }
                    .listRowBackground(MirrorTheme.surface)
                }

                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NinebotMirror \(MirrorAppController.currentMarketingVersion)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MirrorTheme.textPrimary)
                            Text("检查 GitHub 上是否有新版本（只提示，不在 App 内下载）")
                                .font(.caption2)
                                .foregroundStyle(MirrorTheme.textTertiary)
                        }
                        Spacer(minLength: 0)
                        Button(controller.isCheckingUpdate ? "检查中…" : "检查更新") {
                            controller.checkForUpdates()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MirrorTheme.accentText)
                        .disabled(controller.isCheckingUpdate)
                    }
                    if !controller.updateCheckMessage.isEmpty {
                        Text(controller.updateCheckMessage)
                            .font(.caption)
                            .foregroundStyle(MirrorTheme.textSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    Text("关于与更新")
                }
                .listRowBackground(MirrorTheme.surface)

                Section("说明") {
                    Text("HUD 不再放在投屏画面上方，而是利用右上角原车小组件正下方的空区；最多放 3 个信息小组件，也可以只选 1 个。")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textSecondary)
                    Text("所有凭证专属功能都需要先在首页保存车辆蓝牙凭证，并由车辆在线验证后才会生效。")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textTertiary)
                }
                .listRowBackground(MirrorTheme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(MirrorTheme.bg.ignoresSafeArea())
            .tint(MirrorTheme.accent)
            .navigationTitle("设置")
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
}

private struct SettingsLinkRow: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(title))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(MirrorTheme.textPrimary)
                Text(LocalizedStringKey(subtitle))
                    .font(.caption)
                    .foregroundStyle(MirrorTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}

private struct SettingsStatusRow: View {
    @ObservedObject var controller: MirrorAppController

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: controller.credentialConfigured ? "checkmark.shield.fill" : "exclamationmark.shield")
                    .foregroundStyle(controller.credentialConfigured ? MirrorTheme.green : MirrorTheme.amber)
                Text(controller.credentialConfigured ? "车辆蓝牙凭证已保存" : "尚未保存车辆蓝牙凭证")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MirrorTheme.textPrimary)
            }
            Text(labelValue("目标仪表", "\(controller.targetModel.displayName) · \(controller.targetModel.width)×\(controller.targetModel.height)"))
            Text(labelValue("目标 IP", controller.targetIP.isEmpty ? "未填写" : controller.targetIP))
            Text(labelValue("连接状态", controller.bleState.statusText))
            Text(labelValue("基础帧率", "\(controller.targetFps) FPS"))
        }
    }

    private func labelValue(_ label: String, _ value: String) -> String {
        "\(label)：\(value)"
    }
}

// MARK: - Bluetooth credential features

private struct BLEFeatureSettingsView: View {
    @ObservedObject var controller: MirrorAppController

    var body: some View {
        Form {
            Section("蓝牙凭证") {
                SettingsStatusRow(controller: controller)
                    .listRowBackground(MirrorTheme.surface)
                if !controller.credentialConfigured {
                    Text("先回到首页保存车辆 SN 与密钥；下面的凭证专属开关在保存前不可开启。")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.amber)
                        .listRowBackground(MirrorTheme.surface)
                }
            }

            Section("常用凭证功能") {
                Toggle("准备镜像时自动开屏", isOn: $controller.autoWakeDashboard)
                    .disabled(!controller.credentialConfigured)
                Toggle("断连自动重连并补开屏", isOn: $controller.autoReconnectWatchdog)
                    .disabled(!controller.credentialConfigured)
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                Text("上电自动准备、下电自动结束、凭证门锁、严格 SN 绑定和车型预设已移到「高级选项」，日常使用保持默认即可。")
                    .font(.caption)
                    .foregroundStyle(MirrorTheme.textTertiary)
            }
            .listRowBackground(MirrorTheme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(MirrorTheme.bg.ignoresSafeArea())
        .tint(MirrorTheme.accent)
        .navigationTitle("蓝牙凭证功能")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Frame rate settings

private struct FrameRateSettingsView: View {
    @ObservedObject var controller: MirrorAppController

    private var idleOptions: [Int] {
        Array(Set([8, 10, 12, 15, 20, 25, 30].filter { $0 <= controller.targetModel.maxFps })).sorted()
    }

    private var cruiseOptions: [Int] {
        Array(Set([10, 15, 20, 25, 30, 45, 60].filter { $0 <= controller.targetModel.maxFps })).sorted()
    }

    var body: some View {
        Form {
            Section {
                Picker("基础帧率", selection: $controller.targetFps) {
                    ForEach(controller.targetFpsOptions, id: \.self) { fps in
                        Text("\(fps) FPS").tag(fps)
                    }
                }
            } header: {
                Text("基础帧率")
            } footer: {
                Text("基础帧率用于没有开启自适应帧率时；5 寸最高 60 FPS，4.3 寸图像协议上限较低。帧率越高，带宽与发热越大。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                Text("车速自适应帧率、停车/巡航帧率和切换阈值属于进阶玩法，已移到「高级选项」。")
                    .font(.caption)
                    .foregroundStyle(MirrorTheme.textTertiary)
            }
            .listRowBackground(MirrorTheme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(MirrorTheme.bg.ignoresSafeArea())
        .tint(MirrorTheme.accent)
        .navigationTitle("帧率设置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - General function settings (output, keepout, HUD dock)

private struct FunctionSettingsView: View {
    @ObservedObject var controller: MirrorAppController
    @State private var showPreview = false

    var body: some View {
        Form {
            Section {
                Picker("画面适配", selection: $controller.mirrorFitMode) {
                    ForEach(MirrorFitMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                Toggle("避开仪表原生状态栏和右上角小组件", isOn: $controller.avoidDashboardKeepouts)
                    .disabled(controller.targetModel.brand == .zeeho)
                Picker("屏幕方向", selection: $controller.orientationMode) {
                    ForEach(MirrorOrientationMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            } header: {
                Text("画面与避让")
            } footer: {
                Text("九号 5 寸会避开顶部 0–44 与右上角 642–844 × 44–260 的原车小组件，镜像画面放在左侧安全区；原车小组件正下方的空区留给 HUD 状态栏。目标仪表、IP、手动旋转方向等进阶项在「高级选项」。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("画面缩放：\(Int((controller.contentZoom * 100).rounded()))%")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textSecondary)
                    Slider(value: $controller.contentZoom, in: 0.5...2.5, step: 0.01)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("左右偏移：\(Int((controller.contentOffsetX * 100).rounded()))%")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textSecondary)
                    Slider(value: $controller.contentOffsetX, in: -0.35...0.35, step: 0.01)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("上下偏移：\(Int((controller.contentOffsetY * 100).rounded()))%")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textSecondary)
                    Slider(value: $controller.contentOffsetY, in: -0.35...0.35, step: 0.01)
                }
                Button("重置缩放与偏移") {
                    controller.resetContentFraming()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(MirrorTheme.accentText)
            } header: {
                Text("画面微调")
            } footer: {
                Text("用于适配不同手机屏幕比例和导航界面。数值会随配置保存，也参与一键重置。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                Toggle("显示 HUD 状态栏（默认关闭）", isOn: $controller.hudEnabled)
                    .disabled(!controller.credentialConfigured && !controller.hudDemoMode)
                Toggle("HUD 演示模式（模拟数据，不连接车辆）", isOn: $controller.hudDemoMode)
                if controller.hudEnabled && !controller.credentialConfigured && !controller.hudDemoMode {
                    Text("HUD 需要车辆蓝牙凭证在线验证后才会显示数值；也可开启上面的演示模式用模拟数据测试。")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.amber)
                }
                if controller.hudDemoMode {
                    Text("演示模式使用随时间变化的模拟车速、功率、电量等数据，不读取车辆信息，适合测试布局和录制宣传视频。")
                        .font(.caption2)
                        .foregroundStyle(MirrorTheme.textTertiary)
                }
                Picker("HUD 风格", selection: $controller.hudStyle) {
                    ForEach(MirrorHUDStyle.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
                }
            } header: {
                Text("数据显示 HUD")
            } footer: {
                Text("HUD 固定放在右上角原车小组件正下方，不再遮挡手机画面。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                HStack {
                    Text("已选信息小组件")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(controller.hudModuleCount) / 3")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(controller.hudModuleCount == 3 ? MirrorTheme.amber : MirrorTheme.accentText)
                }
                ForEach(MirrorHUDModule.allCases) { module in
                    Button {
                        controller.toggleHUDModule(module)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: controller.isHUDModuleSelected(module) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(controller.isHUDModuleSelected(module) ? MirrorTheme.accentText : MirrorTheme.textTertiary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(module.displayName)
                                    .font(.subheadline)
                                    .foregroundStyle(MirrorTheme.textPrimary)
                                Text("显示为「\(module.shortTitle)」卡片")
                                    .font(.caption2)
                                    .foregroundStyle(MirrorTheme.textTertiary)
                            }
                            Spacer(minLength: 0)
                            if let order = controller.hudModuleOrder(module) {
                                Text("第 \(order) 个")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(MirrorTheme.accentText)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(MirrorTheme.accent.opacity(0.12), in: Capsule())
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!controller.credentialConfigured && !controller.hudDemoMode)
                }
                if controller.hudModuleCount == 0 {
                    Text("当前没有选中的信息小组件，HUD 区不会显示卡片；选 1–3 个即可。")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.amber)
                }
            } header: {
                Text("HUD 信息小组件（最多 3 个）")
            } footer: {
                Text("按人眼可读性建议 1–3 个：只选一个也可以。可自选功率、真实车速、前后胎压/胎温、电量、续航、档位、本次里程/时长、电压、极速等；点选顺序就是从上到下的显示顺序。HUD 区在右上角原车小组件正下方，不再占用手机投屏画面。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                Button {
                    showPreview = true
                } label: {
                    Label("打开投屏效果预览", systemImage: "eye")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MirrorTheme.accentText)
                }
            } footer: {
                Text("预览按当前仪表真实比例绘制：虚线是原车状态栏/右上角小组件，蓝框是手机画面安全区，右上角小组件下方就是 HUD 区；可预览 1–3 个模拟小组件。")
            }
            .listRowBackground(MirrorTheme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(MirrorTheme.bg.ignoresSafeArea())
        .tint(MirrorTheme.accent)
        .navigationTitle("功能设置")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPreview) {
            MirrorPreviewView(controller: controller)
        }
    }
}

// MARK: - Advanced options (rare/deep settings tucked away)

private struct AdvancedSettingsView: View {
    @ObservedObject var controller: MirrorAppController

    private var idleOptions: [Int] {
        Array(Set([8, 10, 12, 15, 20, 25, 30].filter { $0 <= controller.targetModel.maxFps })).sorted()
    }

    private var cruiseOptions: [Int] {
        Array(Set([10, 15, 20, 25, 30, 45, 60].filter { $0 <= controller.targetModel.maxFps })).sorted()
    }

    var body: some View {
        Form {
            Section {
                Picker("目标仪表", selection: $controller.targetModel) {
                    ForEach(NinebotDashboardModel.allCases, id: \.self) { model in
                        Text(model.displayName).tag(model)
                    }
                }
                TextField("仪表 IP", text: $controller.targetIP)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("手动横竖屏旋转方向", selection: $controller.rotationDirection) {
                    ForEach(MirrorRotationDirection.allCases, id: \.self) { direction in
                        Text(direction.displayName).tag(direction)
                    }
                }
                .disabled(controller.orientationMode == .auto)
            } header: {
                Text("输出与画面高级")
            } footer: {
                Text("九号 5 寸 H.264/UDP、4.3 寸 JPEG/UDP、7 寸 KCP、极核 PXC/TCP。手动选择横屏/竖屏时才会用到旋转方向；自动模式直接跟随 ReplayKit 的方向元数据。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                Toggle("车辆上电自动准备镜像", isOn: $controller.autoPrepareOnPowerOn)
                    .disabled(!controller.credentialConfigured)
                Toggle("车辆下电/锁车自动结束镜像", isOn: $controller.autoStopOnPowerOff)
                    .disabled(!controller.credentialConfigured)
                Toggle("凭证门锁（无有效凭证时结束镜像）", isOn: $controller.requireCredentialForMirror)
                    .disabled(!controller.credentialConfigured)
                Toggle("严格 SN 绑定（防串台）", isOn: $controller.strictSNBinding)
                    .disabled(!controller.credentialConfigured)
                Picker("车型预设", selection: $controller.vehiclePreset) {
                    ForEach(MirrorVehiclePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
            } header: {
                Text("自动化与凭证高级")
            } footer: {
                Text("这些开关影响自动化与安全边界，平时保持默认即可。车型预设切换后建议重新连接车辆。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                Toggle("车速自适应帧率（凭证专属）", isOn: $controller.dynamicProfileEnabled)
                    .disabled(!controller.credentialConfigured)
                Picker("停车/低速帧率", selection: $controller.dynamicIdleFPS) {
                    ForEach(idleOptions, id: \.self) { fps in
                        Text("\(fps) FPS").tag(fps)
                    }
                }
                .disabled(!controller.credentialConfigured || !controller.dynamicProfileEnabled)
                Picker("高速巡航帧率", selection: $controller.dynamicCruiseFPS) {
                    ForEach(cruiseOptions, id: \.self) { fps in
                        Text("\(fps) FPS").tag(fps)
                    }
                }
                .disabled(!controller.credentialConfigured || !controller.dynamicProfileEnabled)
                Stepper(value: $controller.dynamicSpeedThresholdKmh, in: 1...80, step: 1) {
                    Text("切换车速阈值：\(Int(controller.dynamicSpeedThresholdKmh.rounded())) km/h")
                }
                .disabled(!controller.credentialConfigured || !controller.dynamicProfileEnabled)
            } header: {
                Text("动态帧率")
            } footer: {
                Text("需要车辆蓝牙实时速度；停车时用低速帧率省电，超过阈值后切到巡航帧率。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                Toggle("车辆静止时自动隐藏 HUD", isOn: $controller.hudAutoHideIdle)
                Picker("超速提醒", selection: $controller.hudSpeedWarningKmh) {
                    Text("关闭").tag(0.0)
                    Text("25 km/h").tag(25.0)
                    Text("40 km/h").tag(40.0)
                    Text("60 km/h").tag(60.0)
                }
            } header: {
                Text("HUD 高级")
            } footer: {
                Text("默认不因静止隐藏 HUD。如果车辆已连接但停着看不到 HUD，请确认这里的开关和凭证在线状态。")
            }
            .listRowBackground(MirrorTheme.surface)

            Section {
                if controller.logLines.isEmpty {
                    Text("暂无日志")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textTertiary)
                } else {
                    ForEach(Array(controller.logLines.suffix(30).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption2.monospaced())
                            .foregroundStyle(MirrorTheme.textSecondary)
                            .textSelection(.enabled)
                    }
                }
            } header: {
                Text("运行日志（最近 30 条，不含蓝牙密钥）")
            }
            .listRowBackground(MirrorTheme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(MirrorTheme.bg.ignoresSafeArea())
        .tint(MirrorTheme.accent)
        .navigationTitle("高级选项")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
