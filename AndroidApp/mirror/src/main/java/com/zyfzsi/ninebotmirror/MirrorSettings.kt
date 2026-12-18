// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package com.zyfzsi.ninebotmirror

import android.content.Context
import com.zyfzsi.ninebotdash.core.ble.BLEDiscoveredDevice
import com.zyfzsi.ninebotdash.core.ble.NinebotBLEConnectionState
import com.zyfzsi.ninebotdash.core.ble.VehicleBLETelemetry
import com.zyfzsi.ninebotdash.core.stream.NinebotDashboardModel

data class MirrorSettings(
    val targetModelRaw: String = NinebotDashboardModel.FIVE_INCH.rawValue,
    val targetIP: String = "192.168.1.1",
    val targetFps: Int = 15,
    val orientationMode: String = "auto",
    val rotationDirection: String = "clockwise",
    val manualRotationDegrees: Int = 0,
    val contentZoom: Float = 1.0f,
    val contentOffsetX: Float = 0.0f,
    val contentOffsetY: Float = 0.0f,
    val fitMode: String = "fit",
    val avoidDashboardKeepouts: Boolean = true,
    val hudEnabled: Boolean = false,
    val hudDemoMode: Boolean = false,
    val hudStyle: String = "minimal",
    val hudModules: List<String> = listOf("speed", "power", "battery"),
    val hudAutoHideIdle: Boolean = false,
    val previewHUD: Boolean = false
) {
    val targetModel: NinebotDashboardModel
        get() = NinebotDashboardModel.entries.firstOrNull { it.rawValue == targetModelRaw }
            ?: NinebotDashboardModel.FIVE_INCH
}

object MirrorGlobals {
    @Volatile private var initialized = false
    @Volatile lateinit var appContext: Context
        private set
    @Volatile var settings: MirrorSettings = MirrorSettings()
    @Volatile var telemetry: VehicleBLETelemetry = VehicleBLETelemetry()
    @Volatile var bleState: NinebotBLEConnectionState = NinebotBLEConnectionState.Disconnected
    @Volatile var scannedDevices: List<BLEDiscoveredDevice> = emptyList()
    @Volatile var isScanning: Boolean = false
    @Volatile var captureActive: Boolean = false
    @Volatile var captureStatus: String = "未开始投屏"
    @Volatile var logLines: List<String> = emptyList()

    @Synchronized
    fun init(context: Context) {
        if (initialized) return
        appContext = context.applicationContext
        settings = loadSettings(appContext)
        initialized = true
    }

    fun addLog(line: String) {
        val trimmed = line.trim()
        if (trimmed.isEmpty()) return
        logLines = (logLines + trimmed).takeLast(80)
    }

    fun updateSettings(newSettings: MirrorSettings) {
        settings = newSettings
        saveSettings(appContext, newSettings)
    }

    private fun loadSettings(context: Context): MirrorSettings {
        val p = context.getSharedPreferences("ninebotmirror_settings", Context.MODE_PRIVATE)
        val model = p.getString("target_model", NinebotDashboardModel.FIVE_INCH.rawValue) ?: NinebotDashboardModel.FIVE_INCH.rawValue
        val modules = p.getStringSet("hud_modules", emptySet())?.toList() ?: listOf("speed", "power", "battery")
        val orderedModules = p.getString("hud_modules_ordered", null)
            ?.split(",")?.filter { it.isNotBlank() }
            ?: modules
        val orientationMode = p.getString("orientation_mode", "auto") ?: "auto"
        val manualRotation = ((p.getInt("manual_rotation", 0) % 360) + 360) % 360
        return MirrorSettings(
            targetModelRaw = model,
            targetIP = p.getString("target_ip", "192.168.1.1") ?: "192.168.1.1",
            targetFps = p.getInt("target_fps", 15),
            orientationMode = orientationMode,
            rotationDirection = p.getString("rotation_direction", "clockwise") ?: "clockwise",
            // Auto mode must start upright; ignore a stale manual 90°/180° fix from old versions.
            manualRotationDegrees = if (orientationMode == "auto") 0 else manualRotation,
            contentZoom = p.getFloat("content_zoom", 1.0f).coerceIn(0.5f, 2.5f),
            contentOffsetX = p.getFloat("content_offset_x", 0.0f).coerceIn(-0.35f, 0.35f),
            contentOffsetY = p.getFloat("content_offset_y", 0.0f).coerceIn(-0.35f, 0.35f),
            fitMode = p.getString("fit_mode", "fit") ?: "fit",
            avoidDashboardKeepouts = p.getBoolean("avoid_keepouts", true),
            hudEnabled = p.getBoolean("hud_enabled", false),
            hudDemoMode = p.getBoolean("hud_demo", false),
            hudStyle = p.getString("hud_style", "minimal") ?: "minimal",
            hudModules = orderedModules.take(3),
            hudAutoHideIdle = p.getBoolean("hud_auto_hide", false),
            previewHUD = p.getBoolean("preview_hud", false)
        )
    }

    private fun saveSettings(context: Context, s: MirrorSettings) {
        context.getSharedPreferences("ninebotmirror_settings", Context.MODE_PRIVATE).edit()
            .putString("target_model", s.targetModelRaw)
            .putString("target_ip", s.targetIP)
            .putInt("target_fps", s.targetFps)
            .putString("orientation_mode", s.orientationMode)
            .putString("rotation_direction", s.rotationDirection)
            .putInt("manual_rotation", s.manualRotationDegrees)
            .putFloat("content_zoom", s.contentZoom)
            .putFloat("content_offset_x", s.contentOffsetX)
            .putFloat("content_offset_y", s.contentOffsetY)
            .putString("fit_mode", s.fitMode)
            .putBoolean("avoid_keepouts", s.avoidDashboardKeepouts)
            .putBoolean("hud_enabled", s.hudEnabled)
            .putBoolean("hud_demo", s.hudDemoMode)
            .putString("hud_style", s.hudStyle)
            .putString("hud_modules_ordered", s.hudModules.joinToString(","))
            .putBoolean("hud_auto_hide", s.hudAutoHideIdle)
            .putBoolean("preview_hud", s.previewHUD)
            .apply()
    }
}
