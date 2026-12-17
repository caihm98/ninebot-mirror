// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package com.zyfzsi.ninebotmirror

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.zyfzsi.ninebotdash.ble.AndroidBleTransport
import com.zyfzsi.ninebotdash.ble.AndroidKeystoreCredentialStore
import com.zyfzsi.ninebotdash.core.ble.BLEDiscoveredDevice
import com.zyfzsi.ninebotdash.core.ble.NinebotBLECredentialParser
import com.zyfzsi.ninebotdash.core.ble.NinebotBLECredentials
import com.zyfzsi.ninebotdash.core.ble.NinebotBLETelemetryClient
import com.zyfzsi.ninebotdash.core.ble.NinebotBLETransportSwitch
import com.zyfzsi.ninebotdash.core.ble.NinebotVehicleProfile

object MirrorBleManager {
    private const val PREFS_NAME = "ninebotmirror_secure_creds"
    private const val KEY_ALIAS = "ninebotmirror_ble_cred_aes_gcm_v1"

    private var initialized = false
    private lateinit var transport: AndroidBleTransport
    private lateinit var transportSwitch: NinebotBLETransportSwitch
    private lateinit var client: NinebotBLETelemetryClient
    private lateinit var store: AndroidKeystoreCredentialStore
    private val mainHandler = Handler(Looper.getMainLooper())
    private var scanStopRunnable: Runnable? = null

    @Synchronized
    fun init(context: Context) {
        if (initialized) return
        val app = context.applicationContext
        MirrorGlobals.init(app)
        transport = AndroidBleTransport(app)
        transportSwitch = NinebotBLETransportSwitch(transport)
        client = NinebotBLETelemetryClient(transportSwitch.telemetryPort)
        store = AndroidKeystoreCredentialStore(app, keyAlias = KEY_ALIAS, prefsName = PREFS_NAME)

        client.onStateChanged = { state ->
            MirrorGlobals.bleState = state
            MirrorGlobals.addLog("BLE: ${state.statusText}")
        }
        client.onTelemetryUpdated = { telemetry ->
            MirrorGlobals.telemetry = telemetry
        }
        client.onLog = { message ->
            MirrorGlobals.addLog(message)
        }
        transport.onDiscoveredDevice = { device ->
            val current = MirrorGlobals.scannedDevices.toMutableList()
            val idx = current.indexOfFirst { it.id == device.id }
            if (idx >= 0) current[idx] = device else current.add(device)
            current.sortWith(::compareDevices)
            MirrorGlobals.scannedDevices = current
        }
        initialized = true
    }

    private fun compareDevices(lhs: BLEDiscoveredDevice, rhs: BLEDiscoveredDevice): Int {
        if (lhs.looksLikeNinebotSN != rhs.looksLikeNinebotSN) return if (lhs.looksLikeNinebotSN) -1 else 1
        if (lhs.isNinebotCandidate != rhs.isNinebotCandidate) return if (lhs.isNinebotCandidate) -1 else 1
        if (lhs.advertisesNUS != rhs.advertisesNUS) return if (lhs.advertisesNUS) -1 else 1
        return rhs.rssi.compareTo(lhs.rssi)
    }

    fun suggestedSN(device: BLEDiscoveredDevice): String? {
        if (device.looksLikeNinebotSN) return device.name.trim().uppercase()
        val bytes = device.ninebotAdvertisement?.advertisedSNBytes ?: return null
        val text = bytes.toString(Charsets.US_ASCII).trim()
        if (text.length >= 4 && text.all { it.code in 0x20..0x7E }) return text
        return null
    }

    fun loadCredentials(): NinebotBLECredentials? = store.loadCredentials()

    fun saveCredentialsFromInput(snInput: String, keyInput: String): NinebotBLECredentials {
        val sn = NinebotBLECredentialParser.validateSN(snInput)
        val parsed = NinebotBLECredentialParser.parseKeyInput(keyInput)
        val credentials = NinebotBLECredentials.manualOffline(sn = sn, bleKeyHex = parsed.bleKeyHex)
        store.saveCredentials(credentials)
        MirrorGlobals.addLog("凭证已保存（$sn）")
        return credentials
    }

    fun clearCredentials() {
        client.disconnect()
        store.deleteCredentials()
        MirrorGlobals.telemetry = com.zyfzsi.ninebotdash.core.ble.VehicleBLETelemetry()
        MirrorGlobals.addLog("已清除凭证")
    }

    fun connectCredentials(credentials: NinebotBLECredentials) {
        transportSwitch.setActiveMode(NinebotBLETransportSwitch.Mode.TELEMETRY)
        client.connect(credentials, NinebotVehicleProfile.DEFAULT_TWO_WHEELER)
    }

    fun disconnect() {
        client.disconnect()
    }

    fun startScan() {
        scanStopRunnable?.let { mainHandler.removeCallbacks(it) }
        MirrorGlobals.scannedDevices = emptyList()
        MirrorGlobals.isScanning = true
        transport.startScan()
        val stop = Runnable {
            if (MirrorGlobals.isScanning) {
                transport.stopScan()
                MirrorGlobals.isScanning = false
                MirrorGlobals.addLog("蓝牙扫描已停止，发现 ${MirrorGlobals.scannedDevices.size} 台")
            }
        }
        scanStopRunnable = stop
        mainHandler.postDelayed(stop, 15_000)
    }

    fun stopScan() {
        scanStopRunnable?.let { mainHandler.removeCallbacks(it) }
        scanStopRunnable = null
        transport.stopScan()
        MirrorGlobals.isScanning = false
    }
}
