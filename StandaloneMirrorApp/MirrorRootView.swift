// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import SwiftUI

#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

struct MirrorRootView: View {
    @StateObject private var controller = MirrorAppController()
    @State private var showSettings = false
    @State private var showPreview = false
    @State private var showLogs = false
    @State private var revealKey = false

    var body: some View {
        ZStack {
            MirrorTheme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    mirrorCard
                    credentialCard
                    nearbyBLECard
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            MirrorSettingsView(controller: controller)
        }
        .sheet(isPresented: $showPreview) {
            MirrorPreviewView(controller: controller)
        }
        .alert(
            "NinebotMirror",
            isPresented: Binding(
                get: { controller.notice != nil },
                set: { if !$0 { controller.notice = nil } }
            )
        ) {
            Button("知道了", role: .cancel) { controller.notice = nil }
        } message: {
            Text(controller.notice ?? "")
        }
        .onAppear {
            controller.startBLEScanIfNeeded()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [MirrorTheme.accent.opacity(0.95), MirrorTheme.purple.opacity(0.90)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 52, height: 52)
                Image(systemName: "rectangle.on.rectangle.angled")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(MirrorTheme.onAccent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("NinebotMirror")
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .foregroundStyle(MirrorTheme.textPrimary)
                Text("独立整机屏幕镜像 · 九号 / 极核仪表投屏")
                    .font(.footnote)
                    .foregroundStyle(MirrorTheme.textSecondary)
            }
            Spacer(minLength: 0)
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(MirrorTheme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(MirrorTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(MirrorTheme.border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
        }
        .padding(.top, 4)
    }

    // MARK: - Mirror

    private var mirrorCard: some View {
        let prepared = controller.isMirrorPrepared
        let active = controller.mirrorBroadcastActive
        return card {
            HStack(alignment: .top, spacing: 10) {
                iconTile("play.rectangle.fill", tint: MirrorTheme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("屏幕镜像")
                            .font(.headline)
                            .foregroundStyle(MirrorTheme.textPrimary)
                        badge(controller.mirrorCredentialGateActive ? "凭证已认证" : (controller.credentialConfigured ? "凭证待连接" : "纯镜像"),
                              color: controller.mirrorCredentialGateActive ? MirrorTheme.green : (controller.credentialConfigured ? MirrorTheme.amber : MirrorTheme.textSecondary))
                    }
                    Text(mirrorDetail(active: active, prepared: prepared))
                        .font(.footnote)
                        .foregroundStyle(active ? MirrorTheme.green : MirrorTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                Label("画面方向", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MirrorTheme.textSecondary)
                Spacer(minLength: 0)
                Picker("画面方向", selection: $controller.orientationMode) {
                    ForEach(MirrorOrientationMode.allCases, id: \.self) { mode in
                        Text(mode.shortLabel).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 186)
            }
            Text(controller.orientationMode == .auto
                 ? "自动：横握手机时投横屏画面，竖握时投竖屏画面（竖屏会在仪表上左右留黑边）。"
                 : (controller.orientationMode == .landscape
                    ? "强制横屏：竖屏源会按设置里的旋转方向转 90°，让画面以横屏铺到仪表。"
                    : "强制竖屏：横屏源会按设置里的旋转方向转 90°；在横屏仪表上显示为居中的竖屏。"))
                .font(.caption2)
                .foregroundStyle(MirrorTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                quickMirrorButton("↺ 90°") { controller.rotateManual(by: -90) }
                quickMirrorButton("↻ 90°") { controller.rotateManual(by: 90) }
                quickMirrorButton("翻转 180°") { controller.rotateManual(by: 180) }
                quickMirrorButton("重置画面") { controller.resetMirrorGeometry() }
            }
            HStack(spacing: 8) {
                Text(controller.manualRotationDegrees == 0 ? "手动微调旋转：0°" : "手动微调旋转：+\(controller.manualRotationDegrees)°")
                    .font(.caption2)
                    .foregroundStyle(MirrorTheme.textSecondary)
                Spacer(minLength: 0)
                Button {
                    if controller.orientationMode == .auto {
                        controller.lockCurrentOrientation()
                    } else {
                        controller.unlockOrientation()
                    }
                } label: {
                    Label(controller.orientationMode == .auto ? "锁定当前方向" : "恢复自动方向",
                          systemImage: controller.orientationMode == .auto ? "lock.fill" : "lock.open.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MirrorTheme.accentText)
                }
                .buttonStyle(.plain)
            }

            if active, let report = controller.mirrorLastBroadcast {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        badge(String(format: "%.1f FPS", report.fps), color: MirrorTheme.textSecondary, mono: true)
                        badge(String(format: "%.0f kbps", report.kbps), color: MirrorTheme.textSecondary, mono: true)
                        badge("已发 \(report.framesSent) 帧", color: MirrorTheme.textSecondary, mono: true)
                        badge(report.connected ? "仪表已回应" : "等待仪表回应", color: report.connected ? MirrorTheme.green : MirrorTheme.amber)
                    }
                }
            }

            Button {
                if prepared || controller.mirrorBroadcastActive {
                    controller.cancelMirrorPreparation()
                } else {
                    controller.prepareMirrorSession()
                }
            } label: {
                Label(
                    prepared || controller.mirrorBroadcastActive ? "停止并取消镜像" : "准备屏幕镜像",
                    systemImage: prepared || controller.mirrorBroadcastActive ? "stop.fill" : "play.fill"
                )
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(prepared || controller.mirrorBroadcastActive ? MirrorTheme.red : MirrorTheme.accent)
                .foregroundStyle(MirrorTheme.onAccent)
                .clipShape(RoundedRectangle(cornerRadius: MirrorTheme.smallRadius, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                showPreview = true
            } label: {
                Label("预览投屏效果（避让区 / 方向 / HUD）", systemImage: "eye")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .foregroundStyle(MirrorTheme.accentText)
                    .overlay(
                        RoundedRectangle(cornerRadius: MirrorTheme.smallRadius, style: .continuous)
                            .stroke(MirrorTheme.accentText.opacity(0.40), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if prepared && !active {
                SystemBroadcastPickerButton()
            }

            if prepared {
                Text(controller.credentialConfigured
                     ? "已准备。点「开始系统录屏」，在系统列表里选择「NinebotMirror 投屏」并确认；也可以从控制中心长按录屏按钮启动。请保持 NinebotMirror 在后台运行。"
                     : "已准备（纯镜像）。尚未保存车辆蓝牙凭证，凭证专属功能保持锁定。")
                    .font(.caption)
                    .foregroundStyle(MirrorTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if controller.targetModel.brand == .ninebot, controller.credentialConfigured {
                    Button {
                        controller.retryMirrorWake()
                    } label: {
                        Label("重新发送蓝牙开屏", systemImage: "antenna.radiowaves.left.and.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MirrorTheme.accentText)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func mirrorDetail(active: Bool, prepared: Bool) -> String {
        if active {
            let status = controller.mirrorBroadcastStatusText
            return status.isEmpty ? "正在镜像到 \(controller.targetModel.shortActionTitle)" : "\(status) · 目标 \(controller.targetIP)"
        }
        if prepared {
            return "镜像准备就绪，等待系统录屏广播开始"
        }
        let keepoutNote = controller.targetModel.brand == .ninebot && controller.avoidDashboardKeepouts
            ? " · 已避开右上角小组件"
            : ""
        return "将 iPhone 整屏投到 \(controller.targetModel.shortActionTitle)（\(controller.targetModel.resolutionText)）；HUD 默认关闭\(keepoutNote)"
    }

    // MARK: - Credential

    private var credentialCard: some View {
        card {
            HStack(alignment: .top, spacing: 10) {
                iconTile("key.fill", tint: MirrorTheme.amber)
                VStack(alignment: .leading, spacing: 3) {
                    Text("车辆蓝牙凭证")
                        .font(.headline)
                        .foregroundStyle(MirrorTheme.textPrimary)
                    Text(credentialSubtitle)
                        .font(.footnote)
                        .foregroundStyle(MirrorTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text("车辆档案")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MirrorTheme.textSecondary)
                    Spacer(minLength: 0)
                    Menu {
                        if controller.vehicleProfiles.isEmpty {
                            Text("暂无档案")
                        } else {
                            ForEach(controller.vehicleProfiles) { profile in
                                Button {
                                    controller.selectVehicleProfile(profile.id)
                                } label: {
                                    Text((controller.activeProfileID == profile.id ? "✓ " : "") + "\(profile.name) · \(profile.credentials.sn)")
                                }
                            }
                        }
                    } label: {
                        Label(controller.activeProfileName, systemImage: "car.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MirrorTheme.accentText)
                    }
                }
                HStack(spacing: 8) {
                    TextField("档案名称（如：通勤车）", text: $controller.profileNameInput)
                        .autocorrectionDisabled()
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 36)
                        .background(MirrorTheme.bg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(MirrorTheme.border, lineWidth: 1))
                    Button("另存档案") {
                        controller.saveCurrentProfileAsNew()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MirrorTheme.accentText)
                    if controller.activeProfileID != nil {
                        Button("删除") {
                            controller.deleteActiveVehicleProfile()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MirrorTheme.red)
                    }
                }
                if controller.vehicleProfiles.count > 1 {
                    Text("已保存 \(controller.vehicleProfiles.count) 辆车；点上方档案名可切换车辆，凭证分别加密保存。")
                        .font(.caption2)
                        .foregroundStyle(MirrorTheme.textTertiary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("车辆 SN / 蓝牙广播名")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MirrorTheme.textSecondary)
                TextField("例如：N4G... 或蓝牙广播名", text: $controller.snInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(MirrorTheme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 42)
                    .background(MirrorTheme.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(MirrorTheme.border, lineWidth: 1))

                HStack {
                    Text("32 / 64 位十六进制蓝牙密钥")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MirrorTheme.textSecondary)
                    Spacer()
                    Button(revealKey ? "隐藏" : "显示") { revealKey.toggle() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MirrorTheme.accentText)
                }
                Group {
                    if revealKey {
                        TextField("粘贴 32 位或 64 位 HEX 密钥", text: $controller.keyInput)
                    } else {
                        SecureField("粘贴 32 位或 64 位 HEX 密钥", text: $controller.keyInput)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(MirrorTheme.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                .background(MirrorTheme.bg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(MirrorTheme.border, lineWidth: 1))
            }

            HStack(spacing: 8) {
                Button {
                    controller.saveCredentialFromInput()
                } label: {
                    Label("保存凭证", systemImage: "square.and.arrow.down.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(MirrorTheme.accent)
                        .foregroundStyle(MirrorTheme.onAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)

                if controller.credentialConfigured {
                    Button {
                        if controller.isBLEActive {
                            controller.disconnectBLE()
                        } else {
                            controller.connectBLE()
                        }
                    } label: {
                        Label(controller.isBLEActive ? "断开" : "连接车辆", systemImage: controller.isBLEActive ? "wifi.slash" : "antenna.radiowaves.left.and.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .foregroundStyle(controller.isBLEActive ? MirrorTheme.red : MirrorTheme.accentText)
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke((controller.isBLEActive ? MirrorTheme.red : MirrorTheme.accentText).opacity(0.45), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            if controller.credentialConfigured {
                HStack(spacing: 8) {
                    badge("已保存 \(controller.credential?.sn ?? "")", color: MirrorTheme.green)
                    badge(controller.credential?.maskedBLEKey ?? "****", color: MirrorTheme.textSecondary, mono: true)
                    Spacer(minLength: 0)
                    Button("清除") { controller.clearCredential() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MirrorTheme.red)
                }
            }

            if !controller.credentialFeedback.isEmpty {
                Text(controller.credentialFeedback)
                    .font(.caption)
                    .foregroundStyle(controller.credentialFeedbackIsError ? MirrorTheme.red : MirrorTheme.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Nearby BLE

    private var nearbyBLECard: some View {
        card {
            HStack(alignment: .top, spacing: 10) {
                iconTile("dot.radiowaves.left.and.right", tint: MirrorTheme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("附近蓝牙")
                        .font(.headline)
                        .foregroundStyle(MirrorTheme.textPrimary)
                    Text(controller.bleScanStatusText)
                        .font(.footnote)
                        .foregroundStyle(controller.isScanningBLE ? MirrorTheme.accentText : MirrorTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(controller.isScanningBLE ? "停止" : "重新扫描") {
                    if controller.isScanningBLE {
                        controller.stopBLEScan()
                    } else {
                        controller.startBLEScanIfNeeded()
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(controller.isScanningBLE ? MirrorTheme.red : MirrorTheme.accentText)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background((controller.isScanningBLE ? MirrorTheme.red : MirrorTheme.accent).opacity(0.14), in: Capsule())
                .buttonStyle(.plain)
                .disabled(controller.isBLEActive)
            }

            if controller.isScanningBLE {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(MirrorTheme.accent)
                        .scaleEffect(0.85)
                    Text("正在扫描，九号序列号会排在列表最上面")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.textSecondary)
                }
            }

            if controller.discoveredBLEDevices.isEmpty {
                Text(controller.isScanningBLE
                     ? "等待附近蓝牙广播，请让车辆保持上电并靠近车头…"
                     : "没有发现附近设备。确认车辆已上电后点「重新扫描」。")
                    .font(.caption)
                    .foregroundStyle(MirrorTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(controller.discoveredBLEDevices.prefix(20))) { device in
                        nearbyDeviceRow(device)
                    }
                }
                if controller.discoveredBLEDevices.count > 20 {
                    Text("仅显示前 20 台；已按九号序列号 > Ninebot 候选 > 信号强度排序。")
                        .font(.caption2)
                        .foregroundStyle(MirrorTheme.textTertiary)
                }
            }

            Text("只读取蓝牙广播里的名称与数据，不连接设备。点「填入」把该设备的 SN/广播名放到上方输入框，再填写密钥并保存。")
                .font(.caption2)
                .foregroundStyle(MirrorTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func nearbyDeviceRow(_ device: BLEDiscoveredDevice) -> some View {
        let suggested = controller.suggestedSN(for: device)
        let fallbackName = device.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let canUse = suggested != nil || !fallbackName.isEmpty
        let savedSN = controller.credential?.sn.uppercased() ?? ""
        let matchesSaved = !savedSN.isEmpty && (
            (suggested?.uppercased() ?? "") == savedSN ||
            fallbackName.uppercased() == savedSN
        )
        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: device.looksLikeNinebotSN ? "checkmark.seal.fill" : (device.isNinebotCandidate ? "bolt.circle.fill" : "circle.dotted"))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(device.looksLikeNinebotSN ? MirrorTheme.green : (device.isNinebotCandidate ? MirrorTheme.accentText : MirrorTheme.textTertiary))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(fallbackName.isEmpty ? "未命名设备" : fallbackName)
                        .font(.system(.subheadline, design: .monospaced).weight(.bold))
                        .foregroundStyle(MirrorTheme.textPrimary)
                        .lineLimit(1)
                    if device.looksLikeNinebotSN {
                        badge("序列号", color: MirrorTheme.green)
                    } else if device.isNinebotCandidate {
                        badge("Ninebot", color: MirrorTheme.accentText)
                    }
                    if matchesSaved {
                        badge("当前凭证", color: MirrorTheme.amber)
                    }
                }
                if let suggested, suggested != fallbackName {
                    Text("SN: \(suggested)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(MirrorTheme.accentText)
                        .lineLimit(1)
                }
                Text("信号 \(device.rssi) dBm · \(device.id.prefix(8))…\(device.advertisesNUS ? " · NUS" : "")")
                    .font(.caption2)
                    .foregroundStyle(MirrorTheme.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("填入") {
                controller.useScannedDevice(device)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(canUse ? MirrorTheme.accentText : MirrorTheme.textTertiary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background((canUse ? MirrorTheme.accent : MirrorTheme.textTertiary).opacity(0.14), in: Capsule())
            .buttonStyle(.plain)
            .disabled(!canUse)
        }
        .padding(10)
        .background(MirrorTheme.bg.opacity(0.72), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(device.looksLikeNinebotSN ? MirrorTheme.green.opacity(0.30) : MirrorTheme.border, lineWidth: 1)
        )
    }

    private var credentialSubtitle: String {
        if !controller.credentialConfigured {
            return "在这里独立填写并保存你车辆的 SN 与蓝牙密钥；不读取 NinebotDash 的凭证。"
        }
        if controller.mirrorCredentialGateActive {
            return "凭证验证通过，车辆蓝牙已连接；专属功能全部按开关生效。"
        }
        if controller.bleState.isConnected {
            return "车辆已连接，但 SN 绑定校验未通过；检查「严格 SN 绑定」或凭证内容。"
        }
        return "凭证已加密保存在本机 Keychain；点「连接车辆」后验证并解锁专属功能。"
    }

    // MARK: - Live status

    private var liveStatusCard: some View {
        card {
            HStack(alignment: .top, spacing: 10) {
                iconTile("bolt.car.fill", tint: MirrorTheme.green)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("车辆连接")
                            .font(.headline)
                            .foregroundStyle(MirrorTheme.textPrimary)
                        badge(controller.mirrorCredentialGateActive ? "凭证在线" : "未认证",
                              color: controller.mirrorCredentialGateActive ? MirrorTheme.green : MirrorTheme.textSecondary)
                    }
                    Text(controller.bleStatusText)
                        .font(.footnote)
                        .foregroundStyle(controller.bleState.isConnected ? MirrorTheme.green : MirrorTheme.textSecondary)
                }
                Spacer(minLength: 0)
            }

            Text("App 内只显示凭证与连接状态，不默认显示实车数据。仪表画面上的数据显示 HUD 默认关闭，可在「镜像设置 → 数据显示 HUD」里单独打开。")
                .font(.caption)
                .foregroundStyle(MirrorTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Credential-only features overview

    private var credentialFeaturesCard: some View {
        card {
            HStack(alignment: .top, spacing: 10) {
                iconTile("lock.shield.fill", tint: MirrorTheme.purple)
                VStack(alignment: .leading, spacing: 3) {
                    Text("蓝牙凭证专属功能")
                        .font(.headline)
                        .foregroundStyle(MirrorTheme.textPrimary)
                    Text(controller.credentialConfigured
                         ? "以下功能只在车辆蓝牙凭证验证通过时生效；未连接时自动锁定。"
                         : "保存并连接车辆蓝牙凭证后解锁；纯屏幕镜像不受影响。")
                        .font(.footnote)
                        .foregroundStyle(MirrorTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            let features: [(String, String, String)] = [
                ("chart.line.uptrend.xyaxis", "实车 HUD 叠加", controller.hudEnabled ? "已开启" : "默认关闭"),
                ("lightning.and.outlet", "准备时自动开屏", controller.autoWakeDashboard ? "已开启" : "关闭"),
                ("power", "上电自动准备镜像", controller.autoPrepareOnPowerOn ? "已开启" : "关闭"),
                ("poweroff", "下电自动结束镜像", controller.autoStopOnPowerOff ? "已开启" : "关闭"),
                ("arrow.triangle.2.circlepath", "断连自动重连/补开屏", controller.autoReconnectWatchdog ? "已开启" : "关闭"),
                ("speedometer", "车速自适应帧率", controller.dynamicProfileEnabled ? "已开启" : "关闭"),
                ("lock.fill", "凭证门锁（无凭证不开播）", controller.requireCredentialForMirror ? "已开启" : "关闭"),
                ("checkmark.shield.fill", "车辆 SN 绑定校验", controller.strictSNBinding ? "已开启" : "关闭")
            ]
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Array(features.enumerated()), id: \.offset) { _, feature in
                    HStack(spacing: 8) {
                        Image(systemName: feature.0)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(controller.credentialConfigured ? MirrorTheme.accentText : MirrorTheme.textTertiary)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(feature.1)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MirrorTheme.textPrimary)
                                .lineLimit(1)
                            Text(controller.credentialConfigured ? feature.2 : "需凭证")
                                .font(.caption2)
                                .foregroundStyle(MirrorTheme.textTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .background(MirrorTheme.bg.opacity(0.72), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            Button {
                showSettings = true
            } label: {
                Label("镜像与凭证功能设置", systemImage: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(MirrorTheme.textPrimary)
                    .overlay(
                        RoundedRectangle(cornerRadius: MirrorTheme.smallRadius, style: .continuous)
                            .stroke(MirrorTheme.border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Logs

    private var logsCard: some View {
        card {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showLogs.toggle() }
            } label: {
                HStack(spacing: 10) {
                    iconTile("doc.text.magnifyingglass", tint: MirrorTheme.textSecondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("运行日志")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MirrorTheme.textPrimary)
                        Text("\(controller.logLines.count) 条 · 不含蓝牙密钥")
                            .font(.caption)
                            .foregroundStyle(MirrorTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(MirrorTheme.textTertiary)
                        .rotationEffect(.degrees(showLogs ? 180 : 0))
                }
            }
            .buttonStyle(.plain)

            if showLogs {
                VStack(alignment: .leading, spacing: 3) {
                    if controller.logLines.isEmpty {
                        Text("暂无日志")
                            .font(.caption2)
                            .foregroundStyle(MirrorTheme.textTertiary)
                    }
                    ForEach(Array(controller.logLines.suffix(40).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(MirrorTheme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
                .padding(10)
                .background(MirrorTheme.bg.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private func quickMirrorButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MirrorTheme.accentText)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(MirrorTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(MirrorTheme.accent.opacity(0.28), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("NinebotMirror · 独立屏幕镜像版")
                .font(.caption.weight(.semibold))
                .foregroundStyle(MirrorTheme.textTertiary)
            Text("整机录屏由 iOS 系统广播扩展完成，需要你在系统界面确认开始。车辆蓝牙遥测为只读；只复用白名单 0x23:0x71 唤醒仪表投屏页。")
                .font(.caption2)
                .foregroundStyle(MirrorTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    // MARK: - Helpers

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(14)
        .background(MirrorTheme.surface, in: RoundedRectangle(cornerRadius: MirrorTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MirrorTheme.cardRadius, style: .continuous)
                .stroke(MirrorTheme.border, lineWidth: 1)
        )
    }

    private func iconTile(_ systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 34, height: 34)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func badge(_ text: String, color: Color, mono: Bool = false) -> some View {
        Text(text)
            .font(mono ? .caption2.weight(.semibold).monospacedDigit() : .caption2.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }
}
#endif
