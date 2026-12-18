// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
//
// Screen-mirror bridge models shared by the iPhone app and the ReplayKit broadcast extension.
// The app exposes a loopback-only HTTP bridge while a mirror session is armed; the extension
// polls it for configuration / live BLE telemetry and reports stream health back to the app.

import Foundation

public enum MirrorFitMode: String, Codable, CaseIterable, Hashable, Sendable {
    case fit
    case fill

    public var displayName: String {
        switch self {
        case .fit: return "完整显示（留黑边）"
        case .fill: return "铺满屏幕（裁切边缘）"
        }
    }

    public var shortLabel: String {
        switch self {
        case .fit: return "完整"
        case .fill: return "铺满"
        }
    }
}

public enum MirrorHUDStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case minimal
    case racing
    case night

    public var displayName: String {
        switch self {
        case .minimal: return "极简"
        case .racing: return "赛道"
        case .night: return "夜间"
        }
    }
}

/// Output orientation of the mirrored phone screen on the dashboard canvas.
public enum MirrorOrientationMode: String, Codable, CaseIterable, Hashable, Sendable {
    /// Follow the orientation metadata supplied by ReplayKit.
    case auto
    /// Force landscape content (rotates a portrait source 90° by the chosen direction).
    case landscape
    /// Force portrait content (rotates a landscape source 90°; letterboxes on landscape dashboards).
    case portrait

    public var displayName: String {
        switch self {
        case .auto: return "自动（跟随手机）"
        case .landscape: return "横屏"
        case .portrait: return "竖屏"
        }
    }

    public var shortLabel: String {
        switch self {
        case .auto: return "自动"
        case .landscape: return "横屏"
        case .portrait: return "竖屏"
        }
    }
}

/// Direction used by the 90° rotation in the forced landscape/portrait modes.
public enum MirrorRotationDirection: String, Codable, CaseIterable, Hashable, Sendable {
    case clockwise
    case counterClockwise

    public var displayName: String {
        switch self {
        case .clockwise: return "顺时针旋转 90°"
        case .counterClockwise: return "逆时针旋转 90°"
        }
    }
}

/// Selectable information modules for the right-side HUD status dock (below the firmware widget).
public enum MirrorHUDModule: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case speed
    case power
    case tirePressure
    case battery
    case range
    case gear
    case tripDistance
    case tripDuration
    case voltage
    case maxSpeed
    case tireTemperature

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .speed: return "真实车速"
        case .power: return "实时功率 / 动能回收"
        case .tirePressure: return "前后胎压"
        case .battery: return "电量"
        case .range: return "剩余续航"
        case .gear: return "档位"
        case .tripDistance: return "本次里程"
        case .tripDuration: return "骑行时长"
        case .voltage: return "电池电压"
        case .maxSpeed: return "本程极速"
        case .tireTemperature: return "胎温"
        }
    }

    public var shortTitle: String {
        switch self {
        case .speed: return "车速"
        case .power: return "功率"
        case .tirePressure: return "胎压"
        case .battery: return "电量"
        case .range: return "续航"
        case .gear: return "档位"
        case .tripDistance: return "里程"
        case .tripDuration: return "时长"
        case .voltage: return "电压"
        case .maxSpeed: return "极速"
        case .tireTemperature: return "胎温"
        }
    }
}

/// Configuration for the BLE-credential-gated HUD status dock placed in the area vacated by the
/// native upper-right widget. `modules` is ordered, de-duplicated and capped at 3 items.
public struct MirrorHUDConfig: Codable, Equatable, Sendable {
    public var showHUD: Bool
    public var style: MirrorHUDStyle
    public var autoHideWhenIdle: Bool
    public var idleSpeedThresholdKmh: Double
    /// Legacy fields kept for backward-compatible decoding; the dock now uses `modules`.
    public var showTirePressure: Bool
    public var showTrip: Bool
    public var speedWarningKmh: Double
    public var modules: [MirrorHUDModule]
    /// Demo mode replaces real BLE telemetry with animated synthetic values (no vehicle data or
    /// credential required) so the HUD can be tested or used in promo recordings.
    public var demoMode: Bool

    public init(
        showHUD: Bool = false,
        style: MirrorHUDStyle = .minimal,
        autoHideWhenIdle: Bool = false,
        idleSpeedThresholdKmh: Double = 2.0,
        showTirePressure: Bool = true,
        showTrip: Bool = false,
        speedWarningKmh: Double = 0,
        modules: [MirrorHUDModule] = [.speed, .power, .battery],
        demoMode: Bool = false
    ) {
        self.showHUD = showHUD
        self.style = style
        self.autoHideWhenIdle = autoHideWhenIdle
        self.idleSpeedThresholdKmh = idleSpeedThresholdKmh
        self.showTirePressure = showTirePressure
        self.showTrip = showTrip
        self.speedWarningKmh = speedWarningKmh
        self.modules = Self.normalizedModules(modules)
        self.demoMode = demoMode
    }

    /// De-duplicates while preserving selection order and enforces the 1–3 module visibility limit
    /// (empty is allowed when the user wants the HUD off).
    public static func normalizedModules(_ input: [MirrorHUDModule]) -> [MirrorHUDModule] {
        var seen = Set<MirrorHUDModule>()
        var out: [MirrorHUDModule] = []
        for module in input where !seen.contains(module) {
            seen.insert(module)
            out.append(module)
            if out.count == 3 { break }
        }
        return out
    }
}

/// Mirror session configuration sent from the host app to the broadcast extension.
public struct MirrorStreamConfig: Codable, Equatable, Sendable {
    /// Unix epoch seconds when the user tapped "准备屏幕镜像"; nil means not armed.
    public var armedAt: TimeInterval?
    public var targetIP: String
    public var modelRawValue: String
    public var fps: Int
    public var bitrateKbps: Int?
    public var fitMode: MirrorFitMode
    public var orientationMode: MirrorOrientationMode
    public var rotationDirection: MirrorRotationDirection
    /// Physical device orientation supplied by the host app (UIDeviceOrientation rawValue).
    /// Used to disambiguate ReplayKit frames that are already rotated with the interface.
    public var hostDeviceOrientationRaw: Int
    /// Extra manual rotation applied after auto/forced orientation: 0, 90, 180 or 270 degrees.
    public var manualRotationDegrees: Int
    /// User zoom multiplier (1.0 = default fit/fill) and normalized offset within the safe area.
    public var contentZoom: Double
    public var contentOffsetX: Double
    public var contentOffsetY: Double
    /// Keep mirrored content + HUD inside the dashboard's native safe rectangle (below the top
    /// status bar and left of / below the upper-right firmware widget such as speed/power/battery).
    public var avoidDashboardKeepouts: Bool
    public var hud: MirrorHUDConfig
    public var autoWakeDashboard: Bool
    /// Credential gate: when true, the broadcast extension only starts while the vehicle BLE
    /// credential is verified and live, and ends if the live link drops for more than 8 seconds.
    public var requireCredentialForMirror: Bool
    public var updatedAt: TimeInterval

    public init(
        armedAt: TimeInterval? = nil,
        targetIP: String = "192.168.1.1",
        model: NinebotDashboardModel = .fiveInch,
        fps: Int = 15,
        bitrateKbps: Int? = nil,
        fitMode: MirrorFitMode = .fit,
        orientationMode: MirrorOrientationMode = .auto,
        rotationDirection: MirrorRotationDirection = .clockwise,
        hostDeviceOrientationRaw: Int = 0,
        manualRotationDegrees: Int = 0,
        contentZoom: Double = 1.0,
        contentOffsetX: Double = 0.0,
        contentOffsetY: Double = 0.0,
        avoidDashboardKeepouts: Bool = true,
        hud: MirrorHUDConfig = MirrorHUDConfig(),
        autoWakeDashboard: Bool = true,
        requireCredentialForMirror: Bool = false,
        updatedAt: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.armedAt = armedAt
        self.targetIP = targetIP
        self.modelRawValue = model.rawValue
        self.fps = fps
        self.bitrateKbps = bitrateKbps
        self.fitMode = fitMode
        self.orientationMode = orientationMode
        self.rotationDirection = rotationDirection
        self.hostDeviceOrientationRaw = hostDeviceOrientationRaw
        self.manualRotationDegrees = ((manualRotationDegrees % 360) + 360) % 360
        self.contentZoom = contentZoom
        self.contentOffsetX = contentOffsetX
        self.contentOffsetY = contentOffsetY
        self.avoidDashboardKeepouts = avoidDashboardKeepouts
        self.hud = hud
        self.autoWakeDashboard = autoWakeDashboard
        self.requireCredentialForMirror = requireCredentialForMirror
        self.updatedAt = updatedAt
    }

    public var model: NinebotDashboardModel {
        NinebotDashboardModel(rawValue: modelRawValue) ?? .fiveInch
    }

    /// Armed sessions can be started from Control Center for 15 minutes.
    public func isArmed(at now: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        guard let armedAt else { return false }
        let age = now - armedAt
        return age >= -5.0 && age <= 900.0
    }

    public var resolvedFPS: Int {
        max(8, min(model.maxFps, fps))
    }
}

/// Sanitized BLE telemetry published to the broadcast extension. No SN/MAC/key material is included.
public struct MirrorTelemetryPayload: Codable, Equatable, Sendable {
    public var updatedAt: TimeInterval
    public var credentialSaved: Bool
    public var credentialVerified: Bool
    public var bleConnected: Bool
    public var vehiclePoweredOn: Bool?
    public var speedKmh: Double?
    public var powerWatts: Double?
    public var peakPowerWatts: Double?
    public var batteryPercent: Int?
    public var rangeKm: Double?
    public var voltageVolts: Double?
    public var gearLabel: String?
    public var tireFrontBar: Double?
    public var tireFrontTempC: Double?
    public var tireRearBar: Double?
    public var tireRearTempC: Double?
    public var tripDistanceKm: Double?
    public var tripDurationSec: TimeInterval?
    public var tripMaxSpeedKmh: Double?

    public init(
        updatedAt: TimeInterval = Date().timeIntervalSince1970,
        credentialSaved: Bool = false,
        credentialVerified: Bool = false,
        bleConnected: Bool = false,
        vehiclePoweredOn: Bool? = nil,
        speedKmh: Double? = nil,
        powerWatts: Double? = nil,
        peakPowerWatts: Double? = nil,
        batteryPercent: Int? = nil,
        rangeKm: Double? = nil,
        voltageVolts: Double? = nil,
        gearLabel: String? = nil,
        tireFrontBar: Double? = nil,
        tireFrontTempC: Double? = nil,
        tireRearBar: Double? = nil,
        tireRearTempC: Double? = nil,
        tripDistanceKm: Double? = nil,
        tripDurationSec: TimeInterval? = nil,
        tripMaxSpeedKmh: Double? = nil
    ) {
        self.updatedAt = updatedAt
        self.credentialSaved = credentialSaved
        self.credentialVerified = credentialVerified
        self.bleConnected = bleConnected
        self.vehiclePoweredOn = vehiclePoweredOn
        self.speedKmh = speedKmh
        self.powerWatts = powerWatts
        self.peakPowerWatts = peakPowerWatts
        self.batteryPercent = batteryPercent
        self.rangeKm = rangeKm
        self.voltageVolts = voltageVolts
        self.gearLabel = gearLabel
        self.tireFrontBar = tireFrontBar
        self.tireFrontTempC = tireFrontTempC
        self.tireRearBar = tireRearBar
        self.tireRearTempC = tireRearTempC
        self.tripDistanceKm = tripDistanceKm
        self.tripDurationSec = tripDurationSec
        self.tripMaxSpeedKmh = tripMaxSpeedKmh
    }

    /// BLE-gated features are live only while the credential-verified vehicle link is fresh and not simulated.
    public func credentialGateActive(at now: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        guard credentialSaved, credentialVerified, bleConnected else { return false }
        let age = now - updatedAt
        return age >= -5.0 && age <= 3.0
    }

    /// HUD visibility also respects the user's idle auto-hide setting.
    public func shouldShowHUD(
        config: MirrorHUDConfig,
        at now: TimeInterval = Date().timeIntervalSince1970
    ) -> Bool {
        guard config.showHUD, credentialGateActive(at: now) else { return false }
        if config.autoHideWhenIdle {
            let speed = speedKmh ?? 0
            if speed < max(0, config.idleSpeedThresholdKmh) {
                return false
            }
        }
        return true
    }
}

/// One complete state snapshot served by the host app's loopback mirror bridge.
public struct MirrorBridgeState: Codable, Equatable, Sendable {
    public var sequence: UInt64
    public var stopRequested: Bool
    public var config: MirrorStreamConfig
    public var telemetry: MirrorTelemetryPayload
    public var updatedAt: TimeInterval

    public init(
        sequence: UInt64 = 0,
        stopRequested: Bool = false,
        config: MirrorStreamConfig,
        telemetry: MirrorTelemetryPayload,
        updatedAt: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.sequence = sequence
        self.stopRequested = stopRequested
        self.config = config
        self.telemetry = telemetry
        self.updatedAt = updatedAt
    }
}

/// Health report posted by the broadcast extension to the host app.
public struct MirrorBroadcastReport: Codable, Equatable, Sendable {
    public var updatedAt: TimeInterval
    public var broadcasting: Bool
    public var connected: Bool
    public var statusText: String
    public var framesSent: UInt64
    public var fps: Double
    public var kbps: Double
    public var lastError: String?

    public init(
        updatedAt: TimeInterval = Date().timeIntervalSince1970,
        broadcasting: Bool,
        connected: Bool = false,
        statusText: String = "",
        framesSent: UInt64 = 0,
        fps: Double = 0,
        kbps: Double = 0,
        lastError: String? = nil
    ) {
        self.updatedAt = updatedAt
        self.broadcasting = broadcasting
        self.connected = connected
        self.statusText = statusText
        self.framesSent = framesSent
        self.fps = fps
        self.kbps = kbps
        self.lastError = lastError
    }
}

/// Constants for the loopback bridge. The bridge is bound to 127.0.0.1 only.
public enum MirrorBridge {
    public static let port: UInt16 = 50125
    public static let statePath = "/api/mirror/state"
    public static let reportPath = "/api/mirror/report"
    public static let headerName = "X-NinebotDash-Mirror"
    public static let headerValue = "mirror-v1"
}
