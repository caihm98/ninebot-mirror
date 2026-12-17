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
import com.zyfzsi.ninebotdash.core.ble.VehicleBLETelemetry
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

data class AndroidVehicleProfile(val id: String, val name: String, val sn: String)

object MirrorBleManager {
    private const val PREFS_NAME = "ninebotmirror_secure_creds"
    private const val KEY_ALIAS = "ninebotmirror_ble_cred_aes_gcm_v1"
    private const val PROFILE_PREFS = "ninebotmirror_profiles"

    private var initialized = false
    private lateinit var appContext: Context
    private lateinit var transport: AndroidBleTransport
    private lateinit var transportSwitch: NinebotBLETransportSwitch
    private lateinit var client: NinebotBLETelemetryClient
    private lateinit var store: AndroidKeystoreCredentialStore
    private val profileStores = mutableMapOf<String, AndroidKeystoreCredentialStore>()
    private var profileList: List<AndroidVehicleProfile> = emptyList()
    private var activeId: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var scanStopRunnable: Runnable? = null

    @Synchronized
    fun init(context: Context) {
        if (initialized) return
        appContext = context.applicationContext
        MirrorGlobals.init(appContext)
        transport = AndroidBleTransport(appContext)
        transportSwitch = NinebotBLETransportSwitch(transport)
        client = NinebotBLETelemetryClient(transportSwitch.telemetryPort)
        store = AndroidKeystoreCredentialStore(appContext, keyAlias = KEY_ALIAS, prefsName = PREFS_NAME)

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
        loadProfileMetadata()
        migrateOrActivateOnInit()
        initialized = true
    }

    private fun loadProfileMetadata() {
        val prefs = appContext.getSharedPreferences(PROFILE_PREFS, Context.MODE_PRIVATE)
        activeId = prefs.getString("active_id", null)?.takeIf { it.isNotBlank() }
        val out = mutableListOf<AndroidVehicleProfile>()
        val raw = prefs.getString("profiles_json", null)
        if (!raw.isNullOrBlank()) {
            try {
                val array = JSONArray(raw)
                for (i in 0 until array.length()) {
                    val obj = array.getJSONObject(i)
                    val id = obj.optString("id")
                    val name = obj.optString("name")
                    val sn = obj.optString("sn")
                    if (id.isNotBlank() && sn.isNotBlank()) {
                        out.add(AndroidVehicleProfile(id, name.ifBlank { "车辆 ${i + 1}" }, sn))
                    }
                }
            } catch (_: Throwable) {
            }
        }
        profileList = out
        if (profileList.isEmpty() || profileList.none { it.id == activeId }) {
            activeId = profileList.firstOrNull()?.id
        }
    }

    private fun persistProfileMetadata() {
        val array = JSONArray()
        profileList.forEach { p ->
            array.put(JSONObject().put("id", p.id).put("name", p.name).put("sn", p.sn))
        }
        appContext.getSharedPreferences(PROFILE_PREFS, Context.MODE_PRIVATE).edit()
            .putString("profiles_json", array.toString())
            .putString("active_id", activeId ?: "")
            .apply()
    }

    private fun profileStore(id: String): AndroidKeystoreCredentialStore {
        return profileStores.getOrPut(id) {
            val safe = id.replace("-", "")
            AndroidKeystoreCredentialStore(
                appContext,
                keyAlias = "ninebotmirror_profile_${safe}_aes",
                prefsName = "ninebotmirror_profile_$safe"
            )
        }
    }

    private fun migrateOrActivateOnInit() {
        if (profileList.isEmpty()) {
            val legacy = store.loadCredentials()
            if (legacy != null && legacy.isConfigured) {
                val id = UUID.randomUUID().toString()
                val profile = AndroidVehicleProfile(id, "我的九号", legacy.sn)
                profileStore(id).saveCredentials(legacy)
                profileList = listOf(profile)
                activeId = id
                persistProfileMetadata()
                MirrorGlobals.addLog("已把原凭证迁移到车辆档案：我的九号")
            }
            return
        }
        val active = profileList.firstOrNull { it.id == activeId } ?: profileList.first()
        activeId = active.id
        val creds = profileStore(active.id).loadCredentials()
        if (creds != null && creds.isConfigured) {
            store.saveCredentials(creds)
            MirrorGlobals.addLog("当前车辆档案：${active.name}（${active.sn}）")
        }
    }

    fun profiles(): List<AndroidVehicleProfile> = profileList
    fun activeProfileId(): String? = activeId
    fun activeProfileName(): String = profileList.firstOrNull { it.id == activeId }?.name ?: "未选择档案"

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

    fun saveCredentialsFromInput(snInput: String, keyInput: String, profileName: String? = null): NinebotBLECredentials {
        val sn = NinebotBLECredentialParser.validateSN(snInput)
        val parsed = NinebotBLECredentialParser.parseKeyInput(keyInput)
        val credentials = NinebotBLECredentials.manualOffline(sn = sn, bleKeyHex = parsed.bleKeyHex)
        // Prefer an explicit active profile; otherwise update the first profile with the same SN.
        val existing = profileList.firstOrNull { it.id == activeId } ?: profileList.firstOrNull { it.sn == sn }
        if (existing != null) {
            val newName = profileName?.trim().takeUnless { it.isNullOrEmpty() } ?: existing.name
            val updated = existing.copy(name = newName, sn = sn)
            profileList = profileList.map { if (it.id == existing.id) updated else it }
            activeId = updated.id
            profileStore(updated.id).saveCredentials(credentials)
        } else {
            val id = UUID.randomUUID().toString()
            val name = profileName?.trim().takeUnless { it.isNullOrEmpty() }
                ?: if (profileList.isEmpty()) "我的九号" else "车辆 ${profileList.size + 1}"
            profileList = profileList + AndroidVehicleProfile(id, name, sn)
            activeId = id
            profileStore(id).saveCredentials(credentials)
        }
        store.saveCredentials(credentials)
        persistProfileMetadata()
        MirrorGlobals.addLog("凭证已保存（$sn）")
        return credentials
    }

    fun saveCurrentProfileAsNew(name: String?): NinebotBLECredentials? {
        val current = store.loadCredentials() ?: return null
        if (!current.isConfigured) return null
        val id = UUID.randomUUID().toString()
        val cleanName = name?.trim().takeUnless { it.isNullOrEmpty() } ?: "车辆 ${profileList.size + 1}"
        profileList = profileList + AndroidVehicleProfile(id, cleanName, current.sn)
        activeId = id
        profileStore(id).saveCredentials(current)
        persistProfileMetadata()
        MirrorGlobals.addLog("另存车辆档案：$cleanName")
        return current
    }

    fun selectProfile(id: String): NinebotBLECredentials? {
        val profile = profileList.firstOrNull { it.id == id } ?: return null
        val creds = profileStore(id).loadCredentials() ?: return null
        if (!creds.isConfigured) return null
        client.disconnect()
        store.saveCredentials(creds)
        activeId = id
        persistProfileMetadata()
        MirrorGlobals.addLog("切换到车辆档案：${profile.name}")
        return creds
    }

    fun deleteActiveProfile(): NinebotBLECredentials? {
        val id = activeId ?: return null
        val removed = profileList.firstOrNull { it.id == id }
        profileList = profileList.filterNot { it.id == id }
        try { profileStore(id).deleteCredentials() } catch (_: Throwable) {}
        profileStores.remove(id)
        activeId = profileList.firstOrNull()?.id
        persistProfileMetadata()
        if (removed != null) MirrorGlobals.addLog("已删除车辆档案：${removed.name}")
        val next = activeId
        if (next != null) return selectProfile(next)
        store.deleteCredentials()
        return null
    }

    fun clearCredentials() {
        client.disconnect()
        profileList.forEach { p -> try { profileStore(p.id).deleteCredentials() } catch (_: Throwable) {} }
        profileStores.clear()
        profileList = emptyList()
        activeId = null
        persistProfileMetadata()
        store.deleteCredentials()
        MirrorGlobals.telemetry = VehicleBLETelemetry()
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
