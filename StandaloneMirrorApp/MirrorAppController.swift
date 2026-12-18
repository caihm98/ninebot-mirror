// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import Combine
import Foundation
import SwiftUI
import UIKit

#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

enum MirrorVehiclePreset: String, CaseIterable, Identifiable, Hashable, Sendable {
    case twoWheeler
    case scooterGT3

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .twoWheeler: return "两轮电动车（默认）"
        case .scooterGT3: return "滑板车 GT3 系列"
        }
    }

    var profile: NinebotVehicleProfile {
        switch self {
        case .twoWheeler: return .defaultTwoWheeler
        case .scooterGT3: return .scooterGT3
        }
    }
}

@MainActor
final class MirrorAppController: ObservableObject {
    // MARK: - Credential input

    @Published var snInput: String = ""
    @Published var keyInput: String = ""
    @Published var credential: NinebotBLECredentials?
    @Published var credentialFeedback: String = ""
    @Published var credentialFeedbackIsError: Bool = false
    @Published var discoveredBLEDevices: [BLEDiscoveredDevice] = []
    @Published var isScanningBLE: Bool = false
    @Published var bleScanStatusText: String = "尚未扫描附近蓝牙"

    // MARK: - Live BLE state

    @Published var bleState: NinebotBLEConnectionState = .disconnected
    @Published var bleTelemetry = VehicleBLETelemetry()
    @Published var activeCredentialSource: NinebotBLECredentialSource?
    @Published var tftProjectionState: NinebotTFTProjectionState = .idle

    // MARK: - Mirror output settings

    @Published var targetModel: NinebotDashboardModel = .fiveInch {
        didSet {
            guard oldValue != targetModel else { return }
            UserDefaults.standard.set(targetModel.rawValue, forKey: "nm_target_model")
            if NinebotDashboardModel.isKnownDefaultIP(targetIP) && targetIP != targetModel.defaultIP {
                targetIP = targetModel.defaultIP
            }
            if !targetFpsOptions.contains(targetFps) {
                targetFps = targetModel.recommendedFps
            }
            if dynamicIdleFPS > targetModel.maxFps { dynamicIdleFPS = targetModel.maxFps }
            if dynamicCruiseFPS > targetModel.maxFps { dynamicCruiseFPS = targetModel.maxFps }
            if isMirrorPrepared || mirrorBridgeActive {
                cancelMirrorPreparation(reason: "仪表机型已切换，请重新准备")
            }
        }
    }

    @Published var targetIP: String = "192.168.1.1" {
        didSet {
            UserDefaults.standard.set(targetIP, forKey: "nm_target_ip")
            if oldValue != targetIP, isMirrorPrepared {
                if mirrorBroadcastActive {
                    cancelMirrorPreparation(reason: "目标 IP 已变化，请重新准备")
                } else {
                    publishMirrorState()
                }
            }
        }
    }

    @Published var mirrorFitMode: MirrorFitMode = .fit {
        didSet {
            guard oldValue != mirrorFitMode else { return }
            UserDefaults.standard.set(mirrorFitMode.rawValue, forKey: "nm_fit_mode")
            mirrorSettingsDidChange()
        }
    }

    @Published var orientationMode: MirrorOrientationMode = .auto {
        didSet {
            guard oldValue != orientationMode else { return }
            // Auto mode must start from a clean upright frame; stale manual 90°/180° corrections
            // left over from the old auto-orientation bug would otherwise keep the picture inverted.
            if orientationMode == .auto, oldValue != .auto, manualRotationDegrees != 0 {
                manualRotationDegrees = 0
            }
            UserDefaults.standard.set(orientationMode.rawValue, forKey: "nm_orientation_mode")
            mirrorSettingsDidChange()
        }
    }

    @Published var rotationDirection: MirrorRotationDirection = .clockwise {
        didSet {
            guard oldValue != rotationDirection else { return }
            UserDefaults.standard.set(rotationDirection.rawValue, forKey: "nm_rotation_direction")
            mirrorSettingsDidChange()
        }
    }

    @Published var avoidDashboardKeepouts: Bool = true {
        didSet {
            guard oldValue != avoidDashboardKeepouts else { return }
            UserDefaults.standard.set(avoidDashboardKeepouts, forKey: "nm_avoid_keepouts")
            mirrorSettingsDidChange()
        }
    }

    @Published var manualRotationDegrees: Int = 0 {
        didSet {
            let normalized = ((manualRotationDegrees % 360) + 360) % 360
            if normalized != manualRotationDegrees {
                manualRotationDegrees = normalized
                return
            }
            guard oldValue != manualRotationDegrees else { return }
            UserDefaults.standard.set(manualRotationDegrees, forKey: "nm_manual_rotation")
            mirrorSettingsDidChange()
        }
    }

    @Published var contentZoom: Double = 1.0 {
        didSet {
            let clamped = max(0.5, min(2.5, contentZoom))
            if clamped != contentZoom { contentZoom = clamped; return }
            guard oldValue != contentZoom else { return }
            UserDefaults.standard.set(contentZoom, forKey: "nm_content_zoom")
            mirrorSettingsDidChange()
        }
    }

    @Published var contentOffsetX: Double = 0.0 {
        didSet {
            let clamped = max(-0.35, min(0.35, contentOffsetX))
            if clamped != contentOffsetX { contentOffsetX = clamped; return }
            guard oldValue != contentOffsetX else { return }
            UserDefaults.standard.set(contentOffsetX, forKey: "nm_content_offset_x")
            mirrorSettingsDidChange()
        }
    }

    @Published var contentOffsetY: Double = 0.0 {
        didSet {
            let clamped = max(-0.35, min(0.35, contentOffsetY))
            if clamped != contentOffsetY { contentOffsetY = clamped; return }
            guard oldValue != contentOffsetY else { return }
            UserDefaults.standard.set(contentOffsetY, forKey: "nm_content_offset_y")
            mirrorSettingsDidChange()
        }
    }

    @Published var vehicleProfiles: [MirrorVehicleProfile] = []
    @Published var activeProfileID: UUID?
    @Published var profileNameInput: String = ""
    @Published var isCheckingUpdate: Bool = false
    @Published var updateCheckMessage: String = ""

    @Published var targetFps: Int = 15 {
        didSet {
            guard oldValue != targetFps else { return }
            let clamped = max(8, min(targetModel.maxFps, targetFps))
            if clamped != targetFps {
                targetFps = clamped
                return
            }
            UserDefaults.standard.set(targetFps, forKey: "nm_target_fps")
            mirrorSettingsDidChange()
        }
    }

    // HUD data overlay is OFF by default (user explicitly asked for opt-in).
    @Published var hudEnabled: Bool = false {
        didSet {
            guard oldValue != hudEnabled else { return }
            UserDefaults.standard.set(hudEnabled, forKey: "nm_hud_enabled")
            mirrorSettingsDidChange()
        }
    }

    /// HUD demo mode: animated synthetic values for preview/testing/promo, no BLE data involved.
    @Published var hudDemoMode: Bool = false {
        didSet {
            guard oldValue != hudDemoMode else { return }
            UserDefaults.standard.set(hudDemoMode, forKey: "nm_hud_demo")
            mirrorSettingsDidChange()
        }
    }

    /// Ordered HUD dock module selection, capped at 3 (visibility limit).
    @Published var hudModules: [MirrorHUDModule] = [.speed, .power, .battery] {
        didSet {
            guard oldValue != hudModules else { return }
            let normalized = MirrorHUDConfig.normalizedModules(hudModules)
            if normalized != hudModules {
                hudModules = normalized
                return
            }
            UserDefaults.standard.set(hudModules.map { $0.rawValue }, forKey: "nm_hud_modules")
            mirrorSettingsDidChange()
        }
    }

    @Published var hudStyle: MirrorHUDStyle = .minimal {
        didSet {
            guard oldValue != hudStyle else { return }
            UserDefaults.standard.set(hudStyle.rawValue, forKey: "nm_hud_style")
            mirrorSettingsDidChange()
        }
    }

    @Published var hudAutoHideIdle: Bool = false {
        didSet {
            guard oldValue != hudAutoHideIdle else { return }
            UserDefaults.standard.set(hudAutoHideIdle, forKey: "nm_hud_auto_hide")
            mirrorSettingsDidChange()
        }
    }

    @Published var hudShowTirePressure: Bool = true {
        didSet {
            guard oldValue != hudShowTirePressure else { return }
            UserDefaults.standard.set(hudShowTirePressure, forKey: "nm_hud_tire")
            mirrorSettingsDidChange()
        }
    }

    @Published var hudShowTrip: Bool = false {
        didSet {
            guard oldValue != hudShowTrip else { return }
            UserDefaults.standard.set(hudShowTrip, forKey: "nm_hud_trip")
            mirrorSettingsDidChange()
        }
    }

    @Published var hudSpeedWarningKmh: Double = 0 {
        didSet {
            guard oldValue != hudSpeedWarningKmh else { return }
            UserDefaults.standard.set(hudSpeedWarningKmh, forKey: "nm_hud_speed_warning")
            mirrorSettingsDidChange()
        }
    }

    // MARK: - BLE-credential-exclusive behavior features

    /// Wake the dashboard cast page on BLE connect / prepare (whitelisted 0x23:0x71).
    @Published var autoWakeDashboard: Bool = true {
        didSet {
            guard oldValue != autoWakeDashboard else { return }
            UserDefaults.standard.set(autoWakeDashboard, forKey: "nm_auto_wake")
            if credential?.isConfigured == true {
                bleClient.configureTFTProjection(enabled: autoWakeDashboard, mode: .simpleNavi)
                if autoWakeDashboard, isMirrorPrepared || mirrorBroadcastActive {
                    requestMirrorWake()
                }
            }
        }
    }

    /// When the vehicle powers on, automatically arm the mirror bridge and wake the dashboard.
    @Published var autoPrepareOnPowerOn: Bool = false {
        didSet {
            guard oldValue != autoPrepareOnPowerOn else { return }
            if autoPrepareOnPowerOn && credential?.isConfigured != true {
                autoPrepareOnPowerOn = false
                notice = "自动准备镜像需要先保存车辆蓝牙凭证。"
                return
            }
            UserDefaults.standard.set(autoPrepareOnPowerOn, forKey: "nm_auto_prepare_power_on")
        }
    }

    /// End an armed/broadcasting mirror session when the vehicle powers off / locks.
    @Published var autoStopOnPowerOff: Bool = false {
        didSet {
            guard oldValue != autoStopOnPowerOff else { return }
            if autoStopOnPowerOff && credential?.isConfigured != true {
                autoStopOnPowerOff = false
                notice = "车辆下电自动结束镜像需要先保存车辆蓝牙凭证。"
                return
            }
            UserDefaults.standard.set(autoStopOnPowerOff, forKey: "nm_auto_stop_power_off")
        }
    }

    /// Reconnect BLE and re-wake the dashboard if the authenticated link drops while mirroring.
    @Published var autoReconnectWatchdog: Bool = true {
        didSet {
            guard oldValue != autoReconnectWatchdog else { return }
            UserDefaults.standard.set(autoReconnectWatchdog, forKey: "nm_auto_reconnect")
        }
    }

    /// Speed-adaptive mirror profile: idle FPS when stopped, cruise FPS above the threshold.
    @Published var dynamicProfileEnabled: Bool = false {
        didSet {
            guard oldValue != dynamicProfileEnabled else { return }
            if dynamicProfileEnabled && credential?.isConfigured != true {
                dynamicProfileEnabled = false
                notice = "车速自适应帧率需要先保存车辆蓝牙凭证。"
                return
            }
            if !dynamicProfileEnabled { dynamicProfileHigh = false }
            UserDefaults.standard.set(dynamicProfileEnabled, forKey: "nm_dynamic_profile")
            mirrorSettingsDidChange()
        }
    }

    @Published var dynamicIdleFPS: Int = 15 {
        didSet {
            guard oldValue != dynamicIdleFPS else { return }
            UserDefaults.standard.set(dynamicIdleFPS, forKey: "nm_dynamic_idle_fps")
            mirrorSettingsDidChange()
        }
    }

    @Published var dynamicCruiseFPS: Int = 25 {
        didSet {
            guard oldValue != dynamicCruiseFPS else { return }
            UserDefaults.standard.set(dynamicCruiseFPS, forKey: "nm_dynamic_cruise_fps")
            mirrorSettingsDidChange()
        }
    }

    @Published var dynamicSpeedThresholdKmh: Double = 5 {
        didSet {
            guard oldValue != dynamicSpeedThresholdKmh else { return }
            UserDefaults.standard.set(dynamicSpeedThresholdKmh, forKey: "nm_dynamic_speed_threshold")
            mirrorSettingsDidChange()
        }
    }

    /// Credential lock: refuse to start mirroring (and end it after link loss) unless the vehicle
    /// BLE credential is live and verified.
    @Published var requireCredentialForMirror: Bool = false {
        didSet {
            guard oldValue != requireCredentialForMirror else { return }
            if requireCredentialForMirror && credential?.isConfigured != true {
                requireCredentialForMirror = false
                notice = "凭证门锁需要先保存车辆蓝牙凭证。"
                return
            }
            UserDefaults.standard.set(requireCredentialForMirror, forKey: "nm_require_credential")
            mirrorSettingsDidChange()
        }
    }

    /// Require the connected vehicle SN to match the saved credential SN.
    @Published var strictSNBinding: Bool = true {
        didSet {
            guard oldValue != strictSNBinding else { return }
            UserDefaults.standard.set(strictSNBinding, forKey: "nm_strict_sn_binding")
            mirrorSettingsDidChange()
        }
    }

    @Published var vehiclePreset: MirrorVehiclePreset = .twoWheeler {
        didSet {
            guard oldValue != vehiclePreset else { return }
            UserDefaults.standard.set(vehiclePreset.rawValue, forKey: "nm_vehicle_preset")
            bleClient.updateProfile(vehiclePreset.profile)
            vehicleProfile = vehiclePreset.profile
            appendLog("车型预设：\(vehiclePreset.displayName)")
        }
    }

    // MARK: - Mirror runtime

    @Published var isMirrorPrepared: Bool = false
    @Published var mirrorBroadcastActive: Bool = false
    @Published var mirrorBroadcastStatusText: String = "未开始"
    @Published var mirrorLastBroadcast: MirrorBroadcastReport?
    @Published var notice: String?
    @Published var logLines: [String] = []

    // MARK: - Private state

    private let vault = MirrorCredentialVault()
    private let bleTransport = CoreBluetoothTransport()
    private lazy var transportSwitch = NinebotBLETransportSwitch(underlying: bleTransport)
    private lazy var bleClient = NinebotBLETelemetryClient(transport: transportSwitch.telemetryPort)
    private let keepAlive = BackgroundKeepAlive()
    private let mirrorBridge = HTTPPreviewServer()

    private var vehicleProfile: NinebotVehicleProfile = .defaultTwoWheeler
    private var connectedSN: String = ""
    private var hasEverConnectedBLE: Bool = false
    private var userRequestedBLEDisconnect: Bool = false
    private var lastReconnectAttempt: Date = .distantPast
    private var lastAutoWakeAttempt: Date = .distantPast
    private var lastVehiclePoweredOn: Bool?
    private var dynamicProfileHigh: Bool = false
    private var hostDeviceOrientationRaw: Int = 0

    private var mirrorStateTimer: Timer?
    private var scanStopWorkItem: DispatchWorkItem?
    private var mirrorBridgeStopWorkItem: DispatchWorkItem?
    private var mirrorArmedAt: Date?
    private var mirrorStopRequested: Bool = false
    private var mirrorBridgeActive: Bool = false
    private var mirrorSequence: UInt64 = 0
    private var mirrorInactiveSince: Date?
    private var mirrorLastLoggedError: String?
    private var appInBackground: Bool = false
    private var lifecycleObservers: [NSObjectProtocol] = []

    private let tftMode: NinebotTFTProjectionMode = .simpleNavi

    init() {
        let d = UserDefaults.standard
        if let rawModel = d.string(forKey: "nm_target_model"),
           let model = NinebotDashboardModel(rawValue: rawModel) {
            targetModel = model
        }
        if let ip = d.string(forKey: "nm_target_ip"), !ip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            targetIP = ip
        } else {
            targetIP = targetModel.defaultIP
        }
        if d.object(forKey: "nm_target_fps") != nil {
            let saved = d.integer(forKey: "nm_target_fps")
            targetFps = max(8, min(targetModel.maxFps, saved))
        } else {
            targetFps = targetModel.recommendedFps
        }
        if let rawFit = d.string(forKey: "nm_fit_mode"), let fit = MirrorFitMode(rawValue: rawFit) {
            mirrorFitMode = fit
        }
        if let rawOrientation = d.string(forKey: "nm_orientation_mode"),
           let mode = MirrorOrientationMode(rawValue: rawOrientation) {
            orientationMode = mode
        }
        if let rawRotation = d.string(forKey: "nm_rotation_direction"),
           let direction = MirrorRotationDirection(rawValue: rawRotation) {
            rotationDirection = direction
        }
        if d.object(forKey: "nm_avoid_keepouts") != nil {
            avoidDashboardKeepouts = d.bool(forKey: "nm_avoid_keepouts")
        }
        if d.object(forKey: "nm_manual_rotation") != nil {
            manualRotationDegrees = d.integer(forKey: "nm_manual_rotation")
        }
        // Upgrade safety: an old manual flip used to counter the auto-orientation bug must not
        // keep flipping an already-correct auto frame after updating to 1.1.1.
        if orientationMode == .auto, manualRotationDegrees != 0 {
            manualRotationDegrees = 0
            UserDefaults.standard.set(0, forKey: "nm_manual_rotation")
        }
        if d.object(forKey: "nm_content_zoom") != nil {
            contentZoom = max(0.5, min(2.5, d.double(forKey: "nm_content_zoom")))
        }
        if d.object(forKey: "nm_content_offset_x") != nil {
            contentOffsetX = max(-0.35, min(0.35, d.double(forKey: "nm_content_offset_x")))
        }
        if d.object(forKey: "nm_content_offset_y") != nil {
            contentOffsetY = max(-0.35, min(0.35, d.double(forKey: "nm_content_offset_y")))
        }
        if d.object(forKey: "nm_hud_enabled") != nil {
            hudEnabled = d.bool(forKey: "nm_hud_enabled")
        }
        if d.object(forKey: "nm_hud_demo") != nil {
            hudDemoMode = d.bool(forKey: "nm_hud_demo")
        }
        if d.object(forKey: "nm_hud_modules") != nil {
            let rawModules = d.stringArray(forKey: "nm_hud_modules") ?? []
            hudModules = MirrorHUDConfig.normalizedModules(rawModules.compactMap { MirrorHUDModule(rawValue: $0) })
        }
        if let rawHUD = d.string(forKey: "nm_hud_style"), let style = MirrorHUDStyle(rawValue: rawHUD) {
            hudStyle = style
        }
        if d.object(forKey: "nm_hud_auto_hide") != nil {
            hudAutoHideIdle = d.bool(forKey: "nm_hud_auto_hide")
        }
        if d.object(forKey: "nm_hud_tire") != nil {
            hudShowTirePressure = d.bool(forKey: "nm_hud_tire")
        }
        if d.object(forKey: "nm_hud_trip") != nil {
            hudShowTrip = d.bool(forKey: "nm_hud_trip")
        }
        if d.object(forKey: "nm_hud_speed_warning") != nil {
            hudSpeedWarningKmh = max(0, min(200, d.double(forKey: "nm_hud_speed_warning")))
        }
        if d.object(forKey: "nm_auto_wake") != nil {
            autoWakeDashboard = d.bool(forKey: "nm_auto_wake")
        }
        if d.object(forKey: "nm_auto_prepare_power_on") != nil {
            autoPrepareOnPowerOn = d.bool(forKey: "nm_auto_prepare_power_on")
        }
        if d.object(forKey: "nm_auto_stop_power_off") != nil {
            autoStopOnPowerOff = d.bool(forKey: "nm_auto_stop_power_off")
        }
        if d.object(forKey: "nm_auto_reconnect") != nil {
            autoReconnectWatchdog = d.bool(forKey: "nm_auto_reconnect")
        }
        if d.object(forKey: "nm_dynamic_profile") != nil {
            dynamicProfileEnabled = d.bool(forKey: "nm_dynamic_profile")
        }
        if d.object(forKey: "nm_dynamic_idle_fps") != nil {
            dynamicIdleFPS = max(8, min(targetModel.maxFps, d.integer(forKey: "nm_dynamic_idle_fps")))
        }
        if d.object(forKey: "nm_dynamic_cruise_fps") != nil {
            dynamicCruiseFPS = max(8, min(targetModel.maxFps, d.integer(forKey: "nm_dynamic_cruise_fps")))
        }
        if dynamicIdleFPS > targetModel.maxFps { dynamicIdleFPS = targetModel.maxFps }
        if dynamicCruiseFPS > targetModel.maxFps { dynamicCruiseFPS = targetModel.maxFps }
        if d.object(forKey: "nm_dynamic_speed_threshold") != nil {
            dynamicSpeedThresholdKmh = max(1, min(80, d.double(forKey: "nm_dynamic_speed_threshold")))
        }
        if d.object(forKey: "nm_require_credential") != nil {
            requireCredentialForMirror = d.bool(forKey: "nm_require_credential")
        }
        if d.object(forKey: "nm_strict_sn_binding") != nil {
            strictSNBinding = d.bool(forKey: "nm_strict_sn_binding")
        }
        if let rawPreset = d.string(forKey: "nm_vehicle_preset"),
           let preset = MirrorVehiclePreset(rawValue: rawPreset) {
            vehiclePreset = preset
        }
        vehicleProfile = vehiclePreset.profile

        let loadedCredential = (try? vault.loadCredentials()) ?? nil
        if let loaded = loadedCredential, loaded.isConfigured {
            credential = loaded
            snInput = loaded.sn
        } else if let savedSN = d.string(forKey: "nm_saved_sn") {
            snInput = savedSN
        }

        // Multi-vehicle credential profiles (encrypted in the same independent Keychain service).
        vehicleProfiles = vault.loadProfiles()
        if vehicleProfiles.isEmpty, let existing = loadedCredential, existing.isConfigured {
            let migrated = MirrorVehicleProfile(id: UUID(), name: "我的九号", credentials: existing)
            vehicleProfiles = [migrated]
            try? vault.saveProfiles(vehicleProfiles)
            activeProfileID = migrated.id
            profileNameInput = migrated.name
            UserDefaults.standard.set(migrated.id.uuidString, forKey: "nm_active_profile_id")
        } else if !vehicleProfiles.isEmpty {
            let savedID = d.string(forKey: "nm_active_profile_id").flatMap { UUID(uuidString: $0) }
            let active = vehicleProfiles.first(where: { $0.id == savedID }) ?? vehicleProfiles[0]
            activeProfileID = active.id
            credential = active.credentials
            snInput = active.credentials.sn
            profileNameInput = active.name
            try? vault.saveCredentials(active.credentials)
            UserDefaults.standard.set(active.id.uuidString, forKey: "nm_active_profile_id")
            UserDefaults.standard.set(active.credentials.sn, forKey: "nm_saved_sn")
        }
        if credential?.isConfigured != true {
            // Never leave credential-exclusive behavior armed without a saved credential.
            hudEnabled = false
            autoPrepareOnPowerOn = false
            autoStopOnPowerOff = false
            dynamicProfileEnabled = false
            requireCredentialForMirror = false
            strictSNBinding = true
            autoReconnectWatchdog = true
        }

        if d.object(forKey: "nm_has_ever_connected_ble") != nil {
            hasEverConnectedBLE = d.bool(forKey: "nm_has_ever_connected_ble")
        }

        appInBackground = UIApplication.shared.applicationState == .background
        hostDeviceOrientationRaw = UIDevice.current.orientation.rawValue
        setupCallbacks()
        setupLifecycleObservers()
        bleClient.updateProfile(vehicleProfile)
        bleClient.configureTFTProjection(enabled: false, mode: tftMode)
        bleTransport.setAppBackgroundState(
            inBackground: appInBackground,
            pauseXiaoha: true,
            allowBackgroundConnectScan: true
        )

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onTimerTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        mirrorStateTimer = timer
    }

    deinit {
        mirrorStateTimer?.invalidate()
        scanStopWorkItem?.cancel()
        mirrorBridgeStopWorkItem?.cancel()
        for token in lifecycleObservers {
            NotificationCenter.default.removeObserver(token)
        }
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
    }

    // MARK: - Credential management

    func saveCredentialFromInput() {
        let sn = snInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let rawKey = keyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard sn.count >= 4 else {
            credentialFeedback = "请输入有效的车辆 SN / 蓝牙广播名（至少 4 位）。"
            credentialFeedbackIsError = true
            return
        }
        guard !rawKey.isEmpty else {
            credentialFeedback = "请输入 32 位或 64 位十六进制蓝牙密钥。"
            credentialFeedbackIsError = true
            return
        }
        do {
            let parsed = try NinebotBLECredentialParser.parseKeyInput(rawKey)
            let saved = NinebotBLECredentials.manualOffline(sn: sn, bleKeyHex: parsed.bleKeyHex)
            guard saved.isConfigured else {
                credentialFeedback = "凭证格式未通过校验：SN 至少 8 位且 32 位密钥对应短帧协议，或 SN 至少 4 位且密钥为 16/32 字节。"
                credentialFeedbackIsError = true
                return
            }
            try vault.saveCredentials(saved)
            if let previous = credential, previous.sn != saved.sn {
                bleClient.disconnect()
                activeCredentialSource = nil
                connectedSN = ""
                hasEverConnectedBLE = false
                UserDefaults.standard.set(false, forKey: "nm_has_ever_connected_ble")
            }
            credential = saved
            snInput = saved.sn
            keyInput = ""
            let requestedName = profileNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
            if let idx = vehicleProfiles.firstIndex(where: { $0.id == activeProfileID }) {
                vehicleProfiles[idx].credentials = saved
                if !requestedName.isEmpty { vehicleProfiles[idx].name = requestedName }
                profileNameInput = vehicleProfiles[idx].name
            } else {
                let name = requestedName.isEmpty ? "我的九号" : requestedName
                let profile = MirrorVehicleProfile(id: UUID(), name: name, credentials: saved)
                vehicleProfiles.append(profile)
                activeProfileID = profile.id
                profileNameInput = name
            }
            try? vault.saveProfiles(vehicleProfiles)
            if let activeProfileID { UserDefaults.standard.set(activeProfileID.uuidString, forKey: "nm_active_profile_id") }
            UserDefaults.standard.set(saved.sn, forKey: "nm_saved_sn")
            if !strictSNBinding { strictSNBinding = true }
            credentialFeedback = "已保存到本机 Keychain：\(saved.sn) · \(saved.maskedBLEKey) · \(saved.authorizationStatusSummary())"
            credentialFeedbackIsError = false
            appendLog("已保存独立车辆蓝牙凭证 SN=\(saved.sn)；连接后解锁凭证专属功能")
        } catch {
            credentialFeedback = "凭证解析失败：\(error.localizedDescription)"
            credentialFeedbackIsError = true
        }
    }

    func clearCredential() {
        if isMirrorPrepared || mirrorBridgeActive {
            cancelMirrorPreparation(reason: "已清除蓝牙凭证")
        }
        bleClient.disconnect()
        userRequestedBLEDisconnect = true
        activeCredentialSource = nil
        connectedSN = ""
        do {
            try vault.deleteCredentials()
        } catch {
            appendLog("删除 Keychain 凭证失败：\(error.localizedDescription)")
        }
        credential = nil
        keyInput = ""
        snInput = ""
        vehicleProfiles = []
        activeProfileID = nil
        profileNameInput = ""
        try? vault.deleteProfiles()
        UserDefaults.standard.removeObject(forKey: "nm_active_profile_id")
        hasEverConnectedBLE = false
        UserDefaults.standard.removeObject(forKey: "nm_saved_sn")
        UserDefaults.standard.set(false, forKey: "nm_has_ever_connected_ble")
        hudEnabled = false
        autoPrepareOnPowerOn = false
        autoStopOnPowerOff = false
        dynamicProfileEnabled = false
        requireCredentialForMirror = false
        autoReconnectWatchdog = false
        dynamicProfileHigh = false
        credentialFeedback = "已清除本机保存的蓝牙凭证。"
        credentialFeedbackIsError = false
        appendLog("已清除本机蓝牙凭证")
    }

    // MARK: - Multi-vehicle profiles

    var activeProfileName: String {
        vehicleProfiles.first(where: { $0.id == activeProfileID })?.name ?? "未选择档案"
    }

    func selectVehicleProfile(_ id: UUID) {
        guard let profile = vehicleProfiles.first(where: { $0.id == id }) else { return }
        if isMirrorPrepared || mirrorBridgeActive {
            cancelMirrorPreparation(reason: "已切换车辆档案，请重新准备屏幕镜像")
        }
        bleClient.disconnect()
        userRequestedBLEDisconnect = true
        activeCredentialSource = nil
        connectedSN = ""
        hasEverConnectedBLE = false
        activeProfileID = profile.id
        credential = profile.credentials
        snInput = profile.credentials.sn
        keyInput = ""
        profileNameInput = profile.name
        try? vault.saveCredentials(profile.credentials)
        try? vault.saveProfiles(vehicleProfiles)
        UserDefaults.standard.set(profile.id.uuidString, forKey: "nm_active_profile_id")
        UserDefaults.standard.set(profile.credentials.sn, forKey: "nm_saved_sn")
        credentialFeedback = "已切换到车辆档案：\(profile.name)（\(profile.credentials.sn)）"
        credentialFeedbackIsError = false
        appendLog("切换车辆档案：\(profile.name)")
    }

    func saveCurrentProfileAsNew() {
        guard let credential, credential.isConfigured else {
            credentialFeedback = "请先填写并保存一组有效的车辆凭证。"
            credentialFeedbackIsError = true
            return
        }
        let requestedName = profileNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = requestedName.isEmpty ? "车辆 \(vehicleProfiles.count + 1)" : requestedName
        let profile = MirrorVehicleProfile(id: UUID(), name: name, credentials: credential)
        vehicleProfiles.append(profile)
        activeProfileID = profile.id
        profileNameInput = name
        try? vault.saveProfiles(vehicleProfiles)
        UserDefaults.standard.set(profile.id.uuidString, forKey: "nm_active_profile_id")
        credentialFeedback = "已另存为车辆档案：\(name)"
        credentialFeedbackIsError = false
        appendLog("另存车辆档案：\(name)")
    }

    func deleteActiveVehicleProfile() {
        guard let activeProfileID else {
            clearCredential()
            return
        }
        vehicleProfiles.removeAll(where: { $0.id == activeProfileID })
        try? vault.saveProfiles(vehicleProfiles)
        if let next = vehicleProfiles.first {
            selectVehicleProfile(next.id)
        } else {
            clearCredential()
        }
    }

    // MARK: - Manual rotation / content framing

    func rotateManual(by degrees: Int) {
        manualRotationDegrees = ((manualRotationDegrees + degrees) % 360 + 360) % 360
        appendLog("手动旋转画面：\(manualRotationDegrees)°")
    }

    func resetMirrorGeometry() {
        manualRotationDegrees = 0
        contentZoom = 1.0
        contentOffsetX = 0.0
        contentOffsetY = 0.0
        mirrorFitMode = .fit
        orientationMode = .auto
        appendLog("已重置画面方向与位置")
    }

    func resetContentFraming() {
        contentZoom = 1.0
        contentOffsetX = 0.0
        contentOffsetY = 0.0
    }

    private var deviceIsLandscape: Bool {
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            return scene.interfaceOrientation.isLandscape
        }
        let orientation = UIDevice.current.orientation
        if orientation.isLandscape { return true }
        if orientation.isPortrait { return false }
        return UIScreen.main.bounds.width > UIScreen.main.bounds.height
    }

    /// Remember the current physical orientation as a locked landscape/portrait mode.
    func lockCurrentOrientation() {
        orientationMode = deviceIsLandscape ? .landscape : .portrait
        notice = "已锁定当前方向：\(orientationMode.displayName)"
        appendLog("锁定当前方向：\(orientationMode.displayName)")
    }

    func unlockOrientation() {
        orientationMode = .auto
        notice = "已恢复自动方向"
    }

    // MARK: - Nearby BLE scan (Ninebot SNs pinned to the top)

    func startBLEScanIfNeeded() {
        guard !isScanningBLE, !isBLEActive else { return }
        startBLEScan()
    }

    func startBLEScan() {
        guard !isBLEActive else {
            notice = "已连接车辆时不需要扫描；断开车辆蓝牙后再扫描其他车辆。"
            return
        }
        scanStopWorkItem?.cancel()
        discoveredBLEDevices.removeAll()
        isScanningBLE = true
        bleScanStatusText = "正在扫描附近蓝牙，九号序列号会置顶…"
        bleTransport.startScan()
        appendLog("开始扫描附近蓝牙（九号序列号优先置顶）")

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.stopBLEScan(autoStopped: true)
            }
        }
        scanStopWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: item)
    }

    func stopBLEScan(autoStopped: Bool = false) {
        scanStopWorkItem?.cancel()
        scanStopWorkItem = nil
        bleTransport.stopScan()
        guard isScanningBLE else { return }
        isScanningBLE = false
        if discoveredBLEDevices.isEmpty {
            bleScanStatusText = "未发现附近蓝牙设备"
        } else {
            let snCount = discoveredBLEDevices.filter { $0.looksLikeNinebotSN }.count
            bleScanStatusText = "发现 \(discoveredBLEDevices.count) 台设备，九号序列号 \(snCount) 个已置顶"
        }
        if !autoStopped {
            appendLog("已停止蓝牙扫描")
        }
    }

    private func handleDiscoveredBLEDevice(_ device: BLEDiscoveredDevice) {
        if let idx = discoveredBLEDevices.firstIndex(where: { $0.id == device.id }) {
            discoveredBLEDevices[idx] = device
        } else {
            discoveredBLEDevices.append(device)
        }
        discoveredBLEDevices.sort { lhs, rhs in
            // 1) 九号 14 位序列号广播名置顶（最容易用来直接填凭证）
            if lhs.looksLikeNinebotSN != rhs.looksLikeNinebotSN {
                return lhs.looksLikeNinebotSN
            }
            // 2) 其他九号候选（有 Ninebot 厂商数据 / NUS 服务）
            if lhs.isNinebotCandidate != rhs.isNinebotCandidate {
                return lhs.isNinebotCandidate
            }
            if lhs.advertisesNUS != rhs.advertisesNUS {
                return lhs.advertisesNUS
            }
            return lhs.rssi > rhs.rssi
        }
        if isScanningBLE {
            bleScanStatusText = "发现 \(discoveredBLEDevices.count) 台，九号序列号优先显示…"
        }
    }

    /// Best-effort serial number from the advertisement. A 14-character SN name is preferred;
    /// otherwise use printable serial bytes from Ninebot manufacturer data.
    func suggestedSN(for device: BLEDiscoveredDevice) -> String? {
        if device.looksLikeNinebotSN {
            return device.name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        }
        if let data = device.ninebotAdvertisement?.advertisedSNBytes,
           let text = String(data: data, encoding: .ascii)?.trimmingCharacters(in: .whitespacesAndNewlines),
           text.count >= 4,
           text.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value <= 0x7E }) {
            return text
        }
        return nil
    }

    func useScannedDevice(_ device: BLEDiscoveredDevice) {
        let sn = suggestedSN(for: device)
        let fallback = device.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let chosen = sn ?? (fallback.isEmpty ? nil : fallback) else {
            notice = "该设备没有可用的广播名或序列号。"
            return
        }
        snInput = chosen
        credentialFeedback = "已从附近蓝牙填入：\(chosen)。请继续填写 32/64 位十六进制密钥并保存。"
        credentialFeedbackIsError = false
        stopBLEScan(autoStopped: true)
        appendLog("已选取附近蓝牙设备名称作为 SN：\(chosen)")
    }

    // MARK: - BLE connection

    var credentialConfigured: Bool {
        credential?.isConfigured == true
    }

    var connectedSNMatchesCredential: Bool {
        guard let credential else { return false }
        guard strictSNBinding else { return true }
        let conn = connectedSN.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let saved = credential.sn.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !conn.isEmpty, !saved.isEmpty else { return false }
        return conn == saved || conn.contains(saved) || saved.contains(conn)
    }

    /// Live credential gate used by all credential-exclusive features.
    var mirrorCredentialGateActive: Bool {
        credentialConfigured
            && bleState.isConnected
            && activeCredentialSource != nil
            && connectedSNMatchesCredential
    }

    var bleStatusText: String {
        switch bleState {
        case .disconnected: return "未连接车辆蓝牙"
        case .connecting: return "正在连接车辆蓝牙…"
        case .authenticating: return "正在验证蓝牙凭证…"
        case .connected(let sn, _): return "已认证 · \(sn)"
        case .reconnecting(let attempt, _): return "重连中（第 \(attempt) 次）"
        case .keyInvalid(let message): return message
        case .error(let message): return message
        }
    }

    func connectBLE() {
        guard let credential, credential.isConfigured else {
            notice = "请先填写并保存车辆蓝牙凭证，再连接车辆。"
            return
        }
        guard !credential.isExpired() else {
            notice = "当前凭证已过期，请重新填写有效密钥。"
            return
        }
        if isScanningBLE {
            stopBLEScan(autoStopped: true)
        }
        userRequestedBLEDisconnect = false
        transportSwitch.setActiveMode(.telemetry)
        bleClient.updateProfile(vehicleProfile)
        bleClient.configureTFTProjection(enabled: autoWakeDashboard, mode: tftMode)
        bleClient.setBackgroundStandbyMode(appInBackground && !isMirrorPrepared)
        bleTransport.setAppBackgroundState(
            inBackground: appInBackground,
            pauseXiaoha: true,
            allowBackgroundConnectScan: true
        )
        bleClient.connect(credentials: credential, profile: vehicleProfile)
        lastReconnectAttempt = Date()
        appendLog("开始连接车辆蓝牙（SN=\(credential.sn)）")
    }

    func disconnectBLE() {
        userRequestedBLEDisconnect = true
        bleClient.disconnect()
        activeCredentialSource = nil
        connectedSN = ""
        appendLog("已手动断开车辆蓝牙")
    }

    // MARK: - Callbacks and lifecycle

    private func setupCallbacks() {
        mirrorBridge.onMirrorReport = { [weak self] report in
            Task { @MainActor [weak self] in
                self?.handleMirrorReport(report)
            }
        }
        mirrorBridge.onLog = { [weak self] msg in
            Task { @MainActor [weak self] in
                self?.appendLog(msg, prefix: "BRIDGE")
            }
        }
        bleTransport.onDiscoveredDevice = { [weak self] device in
            Task { @MainActor [weak self] in
                self?.handleDiscoveredBLEDevice(device)
            }
        }
        bleClient.onStateChanged = { [weak self] newState in
            Task { @MainActor [weak self] in
                self?.handleBLEState(newState)
            }
        }
        bleClient.onActiveCredentialSourceChanged = { [weak self] source in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeCredentialSource = source
                if self.isMirrorPrepared { self.publishMirrorState() }
            }
        }
        bleClient.onTelemetryUpdated = { [weak self] data in
            Task { @MainActor [weak self] in
                self?.handleTelemetry(data)
            }
        }
        bleClient.onTFTProjectionStateChanged = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.tftProjectionState = state
            }
        }
        bleClient.onTFTDashboardExited = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isMirrorPrepared, self.autoWakeDashboard else { return }
                self.appendLog("仪表已退出投屏页，尝试通过蓝牙重新开屏")
                self.requestMirrorWake(force: true)
            }
        }
        bleClient.onLog = { [weak self] msg in
            Task { @MainActor [weak self] in
                self?.appendLog(msg, prefix: "BLE")
            }
        }
    }

    private func setupLifecycleObservers() {
        let nc = NotificationCenter.default
        let bg = nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.appInBackground = true
                self.syncBackgroundState()
                if self.isMirrorPrepared {
                    self.appendLog("应用进入后台，屏幕镜像会话与 BLE 遥测保持运行")
                }
            }
        }
        let fg = nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.appInBackground = false
                self.syncBackgroundState()
                if self.isMirrorPrepared, !self.keepAlive.isRunning {
                    self.keepAlive.start()
                }
            }
        }
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        let orientation = nc.addObserver(forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let raw = UIDevice.current.orientation.rawValue
                guard raw != self.hostDeviceOrientationRaw else { return }
                self.hostDeviceOrientationRaw = raw
                // Publish the new physical orientation to the broadcast extension immediately.
                if self.isMirrorPrepared || self.mirrorBridgeActive {
                    self.publishMirrorState()
                }
            }
        }
        lifecycleObservers = [bg, fg, orientation]
    }

    private func syncBackgroundState() {
        bleTransport.setAppBackgroundState(
            inBackground: appInBackground,
            pauseXiaoha: true,
            allowBackgroundConnectScan: isMirrorPrepared
        )
        bleClient.setBackgroundStandbyMode(appInBackground && !isMirrorPrepared)
    }

    private func handleBLEState(_ newState: NinebotBLEConnectionState) {
        let wasConnected = bleState.isConnected
        bleState = newState
        switch newState {
        case .connected(let sn, _):
            if isScanningBLE {
                stopBLEScan(autoStopped: true)
            }
            connectedSN = sn
            if activeCredentialSource == nil {
                activeCredentialSource = bleClient.activeCredentialSource ?? .manualOffline
            }
            if !wasConnected {
                hasEverConnectedBLE = true
                UserDefaults.standard.set(true, forKey: "nm_has_ever_connected_ble")
                credentialFeedback = connectedSNMatchesCredential
                    ? "凭证验证成功：\(bleState.statusText)"
                    : "已连接，但车辆 SN 与已保存凭证不一致；凭证专属功能保持锁定。"
                credentialFeedbackIsError = !connectedSNMatchesCredential
                appendLog("车辆蓝牙已连接：\(bleState.statusText)")
                if autoWakeDashboard && isMirrorPrepared {
                    requestMirrorWake(force: true)
                }
            }
            if isMirrorPrepared { publishMirrorState() }
        case .disconnected, .error, .keyInvalid:
            activeCredentialSource = nil
            connectedSN = ""
            if isMirrorPrepared {
                appendLog("车辆蓝牙连接中断：\(bleState.statusText)")
                publishMirrorState()
            }
        default:
            break
        }
    }

    private func handleTelemetry(_ data: VehicleBLETelemetry) {
        bleTelemetry = data

        guard let powered = data.effectiveVehiclePoweredOn else { return }
        let previous = lastVehiclePoweredOn
        lastVehiclePoweredOn = powered
        guard let previous else {
            if powered,
               autoPrepareOnPowerOn,
               mirrorCredentialGateActive,
               !isMirrorPrepared,
               !mirrorBroadcastActive {
                prepareMirrorSession(reason: "检测到车辆已上电，自动准备屏幕镜像")
            }
            return
        }
        guard previous != powered else { return }

        if powered {
            appendLog("检测到车辆上电")
            if autoPrepareOnPowerOn && mirrorCredentialGateActive && !isMirrorPrepared && !mirrorBroadcastActive {
                prepareMirrorSession(reason: "检测到车辆上电，自动准备屏幕镜像")
            } else if isMirrorPrepared && autoWakeDashboard {
                requestMirrorWake(force: true)
            }
        } else {
            appendLog("检测到车辆下电/锁车")
            if autoStopOnPowerOff && isMirrorPrepared {
                cancelMirrorPreparation(reason: "检测到车辆下电/锁车，自动结束屏幕镜像")
            }
        }
    }

    // MARK: - Mirror bridge / session

    var targetFpsOptions: [Int] {
        let options = [8, 10, 12, 15, 20, 25, 30, 60].filter { $0 <= targetModel.maxFps }
        return options.isEmpty ? [max(8, targetModel.maxFps)] : options
    }

    var mirrorHUDConfig: MirrorHUDConfig {
        MirrorHUDConfig(
            showHUD: hudEnabled,
            style: hudStyle,
            autoHideWhenIdle: hudAutoHideIdle,
            idleSpeedThresholdKmh: 2.0,
            showTirePressure: hudShowTirePressure,
            showTrip: hudShowTrip,
            speedWarningKmh: hudSpeedWarningKmh,
            modules: hudModules,
            demoMode: hudDemoMode
        )
    }

    var hudModuleCount: Int { hudModules.count }

    func isHUDModuleSelected(_ module: MirrorHUDModule) -> Bool {
        hudModules.contains(module)
    }

    func hudModuleOrder(_ module: MirrorHUDModule) -> Int? {
        hudModules.firstIndex(of: module).map { $0 + 1 }
    }

    /// Adds/removes a HUD dock module. The visibility limit is 3 (1–3 recommended, 1 also valid).
    func toggleHUDModule(_ module: MirrorHUDModule) {
        if let idx = hudModules.firstIndex(of: module) {
            hudModules.remove(at: idx)
        } else if hudModules.count >= 3 {
            notice = "HUD 区最多放 3 个小组件（建议 1–3 个，人眼可读性优先）；请先取消一个再添加。"
        } else {
            hudModules.append(module)
        }
    }

    private func mirrorSettingsDidChange() {
        if isMirrorPrepared || mirrorBridgeActive {
            publishMirrorState()
        }
    }

    private func resolveEffectiveFPS() -> Int {
        let base = max(8, min(targetModel.maxFps, targetFps))
        guard dynamicProfileEnabled, mirrorCredentialGateActive else {
            dynamicProfileHigh = false
            return base
        }
        let fresh = bleClient.telemetry.freshReadings(at: ProcessInfo.processInfo.systemUptime)
        let speed = fresh.speedKmh ?? 0
        if dynamicProfileHigh {
            if speed <= max(0, dynamicSpeedThresholdKmh - 2.0) {
                dynamicProfileHigh = false
            }
        } else if speed >= dynamicSpeedThresholdKmh {
            dynamicProfileHigh = true
        }
        let chosen = dynamicProfileHigh ? dynamicCruiseFPS : dynamicIdleFPS
        return max(8, min(targetModel.maxFps, chosen))
    }

    private func currentMirrorConfig(armedAt: TimeInterval?) -> MirrorStreamConfig {
        MirrorStreamConfig(
            armedAt: armedAt,
            targetIP: targetIP.trimmingCharacters(in: .whitespacesAndNewlines),
            model: targetModel,
            fps: resolveEffectiveFPS(),
            bitrateKbps: nil,
            fitMode: mirrorFitMode,
            orientationMode: orientationMode,
            rotationDirection: rotationDirection,
            hostDeviceOrientationRaw: hostDeviceOrientationRaw,
            manualRotationDegrees: manualRotationDegrees,
            contentZoom: contentZoom,
            contentOffsetX: contentOffsetX,
            contentOffsetY: contentOffsetY,
            avoidDashboardKeepouts: avoidDashboardKeepouts,
            hud: mirrorHUDConfig,
            autoWakeDashboard: autoWakeDashboard,
            requireCredentialForMirror: requireCredentialForMirror,
            updatedAt: Date().timeIntervalSince1970
        )
    }

    private func currentMirrorTelemetry() -> MirrorTelemetryPayload {
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let fresh = bleClient.telemetry.freshReadings(at: nowUptime)
        let isConnected = bleState.isConnected
        let verified = isConnected
            && credentialConfigured
            && activeCredentialSource != nil
            && connectedSNMatchesCredential
        let gearLabel: String? = fresh.gearReading.hasData ? fresh.gearReading.label : nil
        let tire = fresh.tirePressure
        let battery: Int? = fresh.batteryPercent
        return MirrorTelemetryPayload(
            updatedAt: Date().timeIntervalSince1970,
            credentialSaved: credentialConfigured,
            credentialVerified: verified,
            bleConnected: isConnected,
            vehiclePoweredOn: fresh.effectiveVehiclePoweredOn,
            speedKmh: fresh.speedKmh,
            powerWatts: fresh.powerWatts,
            peakPowerWatts: fresh.peakPowerWatts,
            batteryPercent: battery,
            rangeKm: fresh.preferredRangeKm(mode: vehicleProfile.rangeMode),
            voltageVolts: fresh.packVoltageVolts,
            gearLabel: gearLabel,
            tireFrontBar: tire.frontPressureBar,
            tireFrontTempC: tire.frontTemperatureC,
            tireRearBar: tire.rearPressureBar,
            tireRearTempC: tire.rearTemperatureC,
            tripDistanceKm: fresh.tripDistanceKm,
            tripDurationSec: fresh.tripDurationSec,
            tripMaxSpeedKmh: fresh.tripMaxSpeedKmh
        )
    }

    func publishMirrorState() {
        guard isMirrorPrepared || mirrorBridgeActive else { return }
        let now = Date()

        if isMirrorPrepared {
            if let armedAt = mirrorArmedAt,
               now.timeIntervalSince(armedAt) > 900,
               !mirrorBroadcastActive {
                cancelMirrorPreparation(reason: "镜像准备已超过 15 分钟，已自动取消")
                return
            }
            if mirrorBroadcastActive,
               let lastReport = mirrorLastBroadcast,
               now.timeIntervalSince1970 - lastReport.updatedAt > 3.0 {
                mirrorBroadcastActive = false
                mirrorBroadcastStatusText = "系统录屏广播已结束"
                mirrorInactiveSince = now
                appendLog("超过 3 秒未收到扩展回报，判定系统录屏广播已结束")
            }
            if !mirrorBroadcastActive,
               let inactiveSince = mirrorInactiveSince,
               now.timeIntervalSince(inactiveSince) > 60 {
                cancelMirrorPreparation(reason: "镜像广播结束后长时间未重新开始，已自动取消准备")
                return
            }
        }

        mirrorSequence &+= 1
        let state = MirrorBridgeState(
            sequence: mirrorSequence,
            stopRequested: mirrorStopRequested,
            config: currentMirrorConfig(armedAt: isMirrorPrepared ? mirrorArmedAt?.timeIntervalSince1970 : nil),
            telemetry: currentMirrorTelemetry(),
            updatedAt: now.timeIntervalSince1970
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        mirrorBridge.updateMirrorState(data)
    }

    func prepareMirrorSession(reason: String? = nil) {
        guard !isMirrorPrepared else { return }
        guard !mirrorBroadcastActive else { return }
        if requireCredentialForMirror && !mirrorCredentialGateActive {
            notice = "已开启「凭证门锁」：请先连接车辆并确认蓝牙凭证验证成功，再准备屏幕镜像。"
            appendLog("凭证门锁阻止了本次镜像准备（当前未验证车辆蓝牙凭证）")
            return
        }

        refreshTargetIPFromDashboardWiFi()

        let cleanedIP = targetIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedIP.isEmpty || targetModel.brand == .zeeho else {
            notice = "请先填写有效的仪表 IP 地址。"
            return
        }

        mirrorBridgeStopWorkItem?.cancel()
        mirrorBridgeStopWorkItem = nil
        mirrorStopRequested = false
        mirrorInactiveSince = nil
        mirrorLastBroadcast = nil
        mirrorBroadcastActive = false
        mirrorLastLoggedError = nil
        mirrorArmedAt = Date()
        isMirrorPrepared = true
        mirrorBroadcastStatusText = "已准备，等待开始系统录屏"
        mirrorBridgeActive = true
        mirrorSequence &+= 1
        publishMirrorState()
        mirrorBridge.start(port: MirrorBridge.port, loopbackOnly: true)

        keepAlive.start()
        UIApplication.shared.isIdleTimerDisabled = true
        syncBackgroundState()

        if targetModel.brand == .ninebot, credentialConfigured {
            userRequestedBLEDisconnect = false
            bleClient.configureTFTProjection(enabled: autoWakeDashboard, mode: tftMode)
            if bleState.isConnected {
                if autoWakeDashboard { requestMirrorWake(force: true) }
            } else if !isBLEActive {
                appendLog("准备镜像：使用已保存凭证连接车辆")
                connectBLE()
            }
        } else if targetModel.brand == .ninebot {
            appendLog("未保存蓝牙凭证：本次仅纯屏幕镜像，凭证专属功能保持锁定")
        }
        syncBackgroundState()
        let trigger = reason ?? "手动准备"
        appendLog("已准备手机屏幕镜像（\(trigger)，\(targetModel.displayName) → \(cleanedIP.isEmpty ? "自动发现" : cleanedIP)）")
    }

    func cancelMirrorPreparation(reason: String? = nil) {
        guard isMirrorPrepared || mirrorBridgeActive else { return }
        let wasBroadcasting = mirrorBroadcastActive
        if isMirrorPrepared || wasBroadcasting {
            mirrorStopRequested = true
            isMirrorPrepared = false
            mirrorArmedAt = nil
            mirrorBroadcastActive = false
            mirrorInactiveSince = nil
            publishMirrorState()
        }

        UIApplication.shared.isIdleTimerDisabled = false
        mirrorBridgeStopWorkItem?.cancel()
        let delay: TimeInterval = wasBroadcasting ? 2.0 : 1.2
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.finishMirrorBridgeShutdown()
            }
        }
        mirrorBridgeStopWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)

        if let reason, !reason.isEmpty {
            appendLog("已取消屏幕镜像准备：\(reason)")
        } else {
            appendLog("已取消屏幕镜像准备")
        }
        syncBackgroundState()
    }

    private func finishMirrorBridgeShutdown() {
        mirrorBridgeStopWorkItem = nil
        guard !isMirrorPrepared else { return }
        mirrorBridge.updateMirrorState(nil)
        mirrorBridge.stop()
        mirrorBridgeActive = false
        mirrorStopRequested = false
        mirrorBroadcastActive = false
        mirrorLastBroadcast = nil
        mirrorBroadcastStatusText = "未开始"
        keepAlive.stop()
        syncBackgroundState()
    }

    func retryMirrorWake() {
        requestMirrorWake(force: true)
    }

    private func requestMirrorWake(force: Bool = false) {
        guard targetModel.brand == .ninebot,
              credentialConfigured,
              bleState.isConnected,
              activeCredentialSource != nil,
              connectedSNMatchesCredential,
              autoWakeDashboard else { return }
        let now = Date()
        if !force, now.timeIntervalSince(lastAutoWakeAttempt) < 8.0 { return }
        lastAutoWakeAttempt = now
        if bleTelemetry.effectiveVehiclePoweredOn == false {
            appendLog("车辆处于下电/锁车状态，暂不发送开屏")
            return
        }
        bleClient.configureTFTProjection(enabled: true, mode: tftMode)
        bleClient.requestTFTProjectionStart(mode: tftMode, resetDashboardExit: true, delaySec: 0)
        appendLog("通过蓝牙凭证发送仪表开屏（0x23:0x71）")
    }

    private func refreshTargetIPFromDashboardWiFi() {
        guard targetModel.brand == .ninebot else { return }
        guard let detected = LocalNetworkAddress.detectDashboardWiFi(
            wifiIP: LocalNetworkAddress.wifiIPv4(),
            configuredTargetIP: targetIP
        ) else { return }
        if (NinebotDashboardModel.isKnownDefaultIP(targetIP) || detected.isUnambiguousDashboardSubnet),
           detected.gatewayIP != targetIP {
            targetIP = detected.gatewayIP
            appendLog("按仪表 Wi-Fi 自动对齐目标 IP -> \(detected.gatewayIP)")
        }
    }

    private func onTimerTick() {
        if isMirrorPrepared {
            publishMirrorState()
            runCredentialWatchdog()
        } else if mirrorBridgeActive {
            publishMirrorState()
        }
    }

    /// Credential-exclusive watchdog: reconnect the BLE link and re-wake the dashboard while a
    /// mirror session is armed/broadcasting. Never runs after an explicit user disconnect.
    private func runCredentialWatchdog() {
        guard autoReconnectWatchdog || autoWakeDashboard else { return }
        guard credentialConfigured, !userRequestedBLEDisconnect else { return }
        let now = Date()

        if autoReconnectWatchdog, !bleState.isConnected, !isBLEActive {
            switch bleState {
            case .keyInvalid:
                return
            case .disconnected, .error:
                if now.timeIntervalSince(lastReconnectAttempt) > 5.0 {
                    lastReconnectAttempt = now
                    appendLog("凭证看护：检测到蓝牙断开，自动重连")
                    connectBLE()
                }
            default:
                break
            }
            return
        }

        if autoWakeDashboard,
           mirrorCredentialGateActive,
           !tftProjectionState.isActiveOrStarting,
           now.timeIntervalSince(lastAutoWakeAttempt) > 15.0 {
            requestMirrorWake(force: true)
        }
    }

    private func handleMirrorReport(_ report: MirrorBroadcastReport) {
        guard isMirrorPrepared else { return }
        mirrorLastBroadcast = report
        mirrorBroadcastActive = report.broadcasting
        mirrorBroadcastStatusText = report.statusText.isEmpty ? (report.broadcasting ? "镜像中" : "未开始") : report.statusText
        if report.broadcasting {
            mirrorInactiveSince = nil
        } else if mirrorInactiveSince == nil {
            mirrorInactiveSince = Date()
        }
        if let error = report.lastError, !error.isEmpty {
            if error != mirrorLastLoggedError {
                mirrorLastLoggedError = error
                appendLog("广播扩展提示：\(error)")
            }
        } else if report.broadcasting {
            mirrorLastLoggedError = nil
        }
    }

    var isBLEActive: Bool {
        switch bleState {
        case .connecting, .authenticating, .connected, .reconnecting:
            return true
        case .disconnected, .keyInvalid, .error:
            return false
        }
    }

    func appendLog(_ message: String, prefix: String = "APP") {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let line = "[\(formatter.string(from: Date()))][\(prefix)] \(message)"
        logLines.append(line)
        if logLines.count > 120 {
            logLines.removeFirst(logLines.count - 120)
        }
    }

}
#endif
