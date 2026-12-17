// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if canImport(XCTest)
import Foundation
import XCTest
@testable import NinebotDashCore

final class ScreenMirrorTests: XCTestCase {
    func testHUDIsOffByDefault() {
        XCTAssertFalse(MirrorHUDConfig().showHUD)
        XCTAssertFalse(MirrorStreamConfig().hud.showHUD)
        XCTAssertFalse(MirrorStreamConfig().requireCredentialForMirror)
        XCTAssertEqual(MirrorStreamConfig().orientationMode, .auto)
        XCTAssertEqual(MirrorStreamConfig().rotationDirection, .clockwise)
        XCTAssertTrue(MirrorStreamConfig().avoidDashboardKeepouts)
        XCTAssertEqual(MirrorHUDConfig().modules, [.speed, .power, .battery])
        XCTAssertEqual(
            MirrorHUDConfig.normalizedModules([.speed, .speed, .power, .battery, .range]),
            [.speed, .power, .battery]
        )
    }

    func testStandaloneCredentialParserAccepts32And64HexKeys() throws {
        let key32 = String(repeating: "a1", count: 16)
        let parsed32 = try NinebotBLECredentialParser.parseKeyInput(key32)
        XCTAssertEqual(parsed32.bleKeyHex.count, 32)
        let short = NinebotBLECredentials.manualOffline(sn: "N4G0123456789", bleKeyHex: parsed32.bleKeyHex)
        XCTAssertTrue(short.isConfigured)
        XCTAssertEqual(short.protocolKind, .shortFrameAuth)

        let key64 = String(repeating: "b2", count: 32)
        let parsed64 = try NinebotBLECredentialParser.parseKeyInput(key64)
        XCTAssertEqual(parsed64.bleKeyHex.count, 64)
        let long = NinebotBLECredentials.manualOffline(sn: "N4G0123456789", bleKeyHex: parsed64.bleKeyHex)
        XCTAssertTrue(long.isConfigured)
        XCTAssertEqual(long.protocolKind, .v2Auth)
    }

    func testMirrorArmingExpiresAfterFifteenMinutes() {
        let armedAt = 1_000.0
        let config = MirrorStreamConfig(armedAt: armedAt, updatedAt: armedAt)
        XCTAssertTrue(config.isArmed(at: armedAt))
        XCTAssertTrue(config.isArmed(at: armedAt + 900))
        XCTAssertFalse(config.isArmed(at: armedAt + 900.1))
        XCTAssertFalse(config.isArmed(at: armedAt - 10))
        XCTAssertFalse(MirrorStreamConfig(armedAt: nil).isArmed(at: armedAt))
    }

    func testCredentialGateRequiresFreshVerifiedBLELink() {
        let payload = MirrorTelemetryPayload(
            updatedAt: 500,
            credentialSaved: true,
            credentialVerified: true,
            bleConnected: true,
            speedKmh: 20
        )
        XCTAssertTrue(payload.credentialGateActive(at: 501))
        XCTAssertTrue(payload.credentialGateActive(at: 503))
        XCTAssertFalse(payload.credentialGateActive(at: 503.1))

        var unverified = payload
        unverified.credentialVerified = false
        XCTAssertFalse(unverified.credentialGateActive(at: 501))

        var disconnected = payload
        disconnected.bleConnected = false
        XCTAssertFalse(disconnected.credentialGateActive(at: 501))

        var unsaved = payload
        unsaved.credentialSaved = false
        XCTAssertFalse(unsaved.credentialGateActive(at: 501))
    }

    func testHUDRequiresCredentialAndHonorsIdleAutoHide() {
        var hud = MirrorHUDConfig(showHUD: true, autoHideWhenIdle: true, idleSpeedThresholdKmh: 2.0)
        let moving = MirrorTelemetryPayload(
            updatedAt: 100,
            credentialSaved: true,
            credentialVerified: true,
            bleConnected: true,
            speedKmh: 18
        )
        XCTAssertTrue(moving.shouldShowHUD(config: hud, at: 101))

        var idle = moving
        idle.speedKmh = 0.4
        XCTAssertFalse(idle.shouldShowHUD(config: hud, at: 101))

        hud.autoHideWhenIdle = false
        XCTAssertTrue(idle.shouldShowHUD(config: hud, at: 101))

        hud.showHUD = false
        XCTAssertFalse(moving.shouldShowHUD(config: hud, at: 101))

        hud.showHUD = true
        var stale = moving
        stale.updatedAt = 0
        XCTAssertFalse(stale.shouldShowHUD(config: hud, at: 101))
    }

    func testBridgeStateRoundTripsThroughJSON() throws {
        let config = MirrorStreamConfig(
            armedAt: 1_700_000_000,
            targetIP: "192.168.1.1",
            model: .fiveInch,
            fps: 20,
            fitMode: .fill,
            orientationMode: .landscape,
            rotationDirection: .counterClockwise,
            hud: MirrorHUDConfig(showHUD: true, style: .racing, speedWarningKmh: 50),
            requireCredentialForMirror: true
        )
        let telemetry = MirrorTelemetryPayload(
            updatedAt: 1_700_000_000,
            credentialSaved: true,
            credentialVerified: true,
            bleConnected: true,
            vehiclePoweredOn: true,
            speedKmh: 36.5,
            powerWatts: 640,
            batteryPercent: 72
        )
        let state = MirrorBridgeState(sequence: 7, stopRequested: false, config: config, telemetry: telemetry)
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(MirrorBridgeState.self, from: data)
        XCTAssertEqual(decoded, state)
        XCTAssertEqual(decoded.config.model, .fiveInch)
        XCTAssertEqual(decoded.config.resolvedFPS, 20)
    }

    func testModelFallsBackForUnknownRawValue() {
        var config = MirrorStreamConfig()
        config.modelRawValue = "unknown-model"
        XCTAssertEqual(config.model, .fiveInch)
    }
}
#endif
