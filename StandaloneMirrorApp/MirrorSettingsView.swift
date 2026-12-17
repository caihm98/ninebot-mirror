// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import SwiftUI

#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

struct MirrorSettingsView: View {
    @ObservedObject var controller: MirrorAppController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("目标仪表", selection: $controller.targetModel) {
                        ForEach(NinebotDashboardModel.allCases) { model in
                            Text(model.displayName).tag(model)
                        }
                    }
                    TextField("仪表 IP / 网段地址", text: $controller.targetIP)
                        .keyboardType(.numbersAndPunctuation)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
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
                    Picker("横竖屏旋转方向", selection: $controller.rotationDirection) {
                        ForEach(MirrorRotationDirection.allCases, id: \.self) { direction in
                            Text(direction.displayName).tag(direction)
                        }
                    }
                    .disabled(controller.orientationMode == .auto)
                    Picker("基础帧率", selection: $controller.targetFps) {
                        ForEach(controller.targetFpsOptions, id: \.self) { fps in
                            Text("\(fps) FPS").tag(fps)
                        }
                    }
                } header: {
                    Text("画面与推流")
                } footer: {
                    Text("「避开仪表原生状态栏和右上角小组件」默认开启：九号 5 寸会避开顶部 0–44 与右上角 x642–844 / y44–260 的原车速度/功率/电量小组件，把镜像画面和 HUD 放进左侧最大安全区（约 634×428）；关闭后恢复铺满整个画布。「自动」跟随 ReplayKit 提供的手机方向；选「横屏」会把竖屏源按所选方向旋转 90°，选「竖屏」则把横屏源旋转 90°（在横屏仪表上会左右留黑边）。推流协议与原来一致（九号 5 寸 H.264/UDP、4.3 寸 JPEG/UDP、7 寸 KCP、极核 PXC/TCP）。")
                }

                Section {
                    Toggle("在仪表画面上叠加实车 HUD", isOn: $controller.hudEnabled)
                        .disabled(!controller.credentialConfigured)
                    Picker("HUD 风格", selection: $controller.hudStyle) {
                        ForEach(MirrorHUDStyle.allCases, id: \.self) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .disabled(!controller.credentialConfigured || !controller.hudEnabled)
                    Toggle("静止时自动隐藏 HUD", isOn: $controller.hudAutoHideIdle)
                        .disabled(!controller.credentialConfigured || !controller.hudEnabled)
                    Toggle("显示原厂胎压 / 胎温", isOn: $controller.hudShowTirePressure)
                        .disabled(!controller.credentialConfigured || !controller.hudEnabled)
                    Toggle("显示本次里程 / 时长 / 极速", isOn: $controller.hudShowTrip)
                        .disabled(!controller.credentialConfigured || !controller.hudEnabled)
                    Picker("超速提醒", selection: $controller.hudSpeedWarningKmh) {
                        Text("关闭").tag(0.0)
                        Text("25 km/h").tag(25.0)
                        Text("50 km/h").tag(50.0)
                        Text("80 km/h").tag(80.0)
                        Text("120 km/h").tag(120.0)
                    }
                    .disabled(!controller.credentialConfigured || !controller.hudEnabled)
                } header: {
                    Text("数据显示 HUD（默认关闭）")
                } footer: {
                    Text("这是唯一的数据叠加显示功能，默认关闭。只有在车辆蓝牙凭证已连接且验证通过时才会叠加；断连、凭证失效或车辆未认证时自动隐藏。")
                }

                Section {
                    Toggle("准备镜像时自动开屏", isOn: $controller.autoWakeDashboard)
                        .disabled(!controller.credentialConfigured)
                    Toggle("车辆上电自动准备镜像", isOn: $controller.autoPrepareOnPowerOn)
                        .disabled(!controller.credentialConfigured)
                    Toggle("车辆下电 / 锁车自动结束镜像", isOn: $controller.autoStopOnPowerOff)
                        .disabled(!controller.credentialConfigured)
                    Toggle("断连自动重连并补开屏", isOn: $controller.autoReconnectWatchdog)
                        .disabled(!controller.credentialConfigured)
                } header: {
                    Label("凭证专属：自动化", systemImage: "lock.shield.fill")
                } footer: {
                    Text("自动开屏复用原白名单 0x23:0x71；上电自动准备仅启动镜像桥接与后台保活，系统录屏仍需你确认开始；下电自动结束会向系统广播发送结束指令。")
                }

                Section {
                    Toggle("车速自适应帧率", isOn: $controller.dynamicProfileEnabled)
                        .disabled(!controller.credentialConfigured)
                    Picker("停车 / 低速帧率", selection: $controller.dynamicIdleFPS) {
                        ForEach(controller.targetFpsOptions, id: \.self) { fps in
                            Text("\(fps) FPS").tag(fps)
                        }
                    }
                    .disabled(!controller.credentialConfigured || !controller.dynamicProfileEnabled)
                    Picker("高速巡航帧率", selection: $controller.dynamicCruiseFPS) {
                        ForEach(controller.targetFpsOptions, id: \.self) { fps in
                            Text("\(fps) FPS").tag(fps)
                        }
                    }
                    .disabled(!controller.credentialConfigured || !controller.dynamicProfileEnabled)
                    Stepper(value: $controller.dynamicSpeedThresholdKmh, in: 1...80, step: 1) {
                        Text("切换车速阈值：\(Int(controller.dynamicSpeedThresholdKmh)) km/h")
                    }
                    .disabled(!controller.credentialConfigured || !controller.dynamicProfileEnabled)
                } header: {
                    Label("凭证专属：动态画质", systemImage: "speedometer")
                } footer: {
                    Text("使用实车速度（非 GPS）在低速与高速档取景之间切换推流帧率：静止时更省流量，骑行时地图更流畅。帧率变化会实时重建编码器。")
                }

                Section {
                    Toggle("凭证门锁（无有效凭证拒绝开始镜像）", isOn: $controller.requireCredentialForMirror)
                        .disabled(!controller.credentialConfigured)
                    Toggle("严格 SN 绑定（防串台）", isOn: $controller.strictSNBinding)
                        .disabled(!controller.credentialConfigured)
                    Picker("车型预设", selection: $controller.vehiclePreset) {
                        ForEach(MirrorVehiclePreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                } header: {
                    Label("凭证专属：门锁与绑定", systemImage: "checkmark.shield.fill")
                } footer: {
                    Text("凭证门锁在广播扩展侧再次校验；开启后凭证断开超过 8 秒会结束镜像。严格 SN 绑定要求车辆连接 SN 与已保存凭证一致，防止连到别的车。")
                }

                Section {
                    step(1, "在首页填写车辆 SN 与 32/64 位十六进制蓝牙密钥并保存。")
                    step(2, "点「连接车辆」验证凭证并读取实车数据；连接成功后凭证专属功能生效。")
                    step(3, "点「准备屏幕镜像」，再点「开始系统录屏」，在系统列表里选择「NinebotMirror 投屏」。")
                    step(4, "保持 NinebotMirror 在后台运行；在系统界面或 App 内停止录屏。")
                } header: {
                    Text("使用步骤")
                } footer: {
                    Text("整机屏幕采集由 iOS ReplayKit 广播扩展完成，需要用户在系统界面确认；NinebotMirror 仅向本机回环地址提供配置与脱敏遥测，不上传钥匙。")
                }
            }
            .scrollContentBackground(.hidden)
            .background(MirrorTheme.bg.ignoresSafeArea())
            .tint(MirrorTheme.accent)
            .navigationTitle("镜像与凭证功能设置")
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

    private func step(_ index: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(index)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(MirrorTheme.onAccent)
                .frame(width: 22, height: 22)
                .background(MirrorTheme.accent, in: Circle())
            Text(text)
                .font(.subheadline)
                .foregroundStyle(MirrorTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}
#endif
