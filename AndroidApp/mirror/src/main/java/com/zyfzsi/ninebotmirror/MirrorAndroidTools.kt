// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package com.zyfzsi.ninebotmirror

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import com.zyfzsi.ninebotdash.core.ble.NinebotBLEConnectionState
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.Inet4Address
import java.net.URL

const val MIRROR_VERSION_NAME = "1.1.1"

data class AndroidDiagnosticItem(val title: String, val ok: Boolean, val detail: String)

fun androidDiagnostics(context: Context, settings: MirrorSettings): List<AndroidDiagnosticItem> {
    val items = mutableListOf<AndroidDiagnosticItem>()
    val saved = MirrorBleManager.loadCredentials() != null
    items += AndroidDiagnosticItem(
        "蓝牙凭证",
        saved,
        if (saved) "已保存车辆凭证" else "尚未保存；纯投屏不受影响"
    )
    val bleOK = MirrorGlobals.bleState is NinebotBLEConnectionState.Connected
    val state = MirrorGlobals.bleState
    val stateText = when (state) {
        is NinebotBLEConnectionState.Connected -> "已连接车辆 ${state.sn}"
        else -> state.statusText
    }
    items += AndroidDiagnosticItem(
        "车辆蓝牙",
        bleOK,
        if (bleOK) stateText else "$stateText；HUD 与凭证功能需要连接并验证"
    )
    val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    val network = cm.activeNetwork
    val caps = if (network != null) cm.getNetworkCapabilities(network) else null
    val isWifi = caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
    val localIP = if (network != null) {
        cm.getLinkProperties(network)?.linkAddresses
            ?.map { it.address }
            ?.filterIsInstance<Inet4Address>()
            ?.firstOrNull { !it.isLoopbackAddress && !it.isLinkLocalAddress }
            ?.hostAddress
    } else null
    if (!isWifi || localIP == null) {
        items += AndroidDiagnosticItem("手机与仪表网络", false, "当前未连接 Wi-Fi；请先连接仪表热点")
    } else {
        val target = settings.targetIP.trim()
        val same = sameSubnet24(localIP, target)
        items += AndroidDiagnosticItem(
            "手机与仪表网络",
            same,
            if (same) "手机 IP $localIP，与仪表 $target 在同一网段"
            else "手机 IP $localIP，仪表 $target；请确认连接的是该仪表的 Wi-Fi"
        )
    }
    items += AndroidDiagnosticItem(
        "投屏连接",
        MirrorGlobals.captureActive,
        if (MirrorGlobals.captureActive) MirrorGlobals.captureStatus else "尚未开始投屏"
    )
    val hudOK = settings.hudEnabled && (settings.hudDemoMode || bleOK)
    val hudDetail = when {
        !settings.hudEnabled -> "HUD 已关闭（默认）"
        settings.hudDemoMode -> "HUD 演示模式已开启，使用模拟数据"
        bleOK -> if (settings.hudAutoHideIdle) "已开启；静止时会自动隐藏" else "已开启；车辆蓝牙在线"
        else -> "已开启，但车辆蓝牙凭证未在线"
    }
    items += AndroidDiagnosticItem("HUD 状态栏", hudOK, hudDetail)
    return items
}

private fun sameSubnet24(local: String, target: String): Boolean {
    val a = local.split(".").mapNotNull { it.toIntOrNull() }
    val b = target.split(".").mapNotNull { it.toIntOrNull() }
    if (a.size != 4 || b.size != 4) return false
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2]
}

private fun versionParts(raw: String): List<Int> =
    raw.trim().trimStart('v', 'V').split(".").map { part -> part.takeWhile { it.isDigit() }.toIntOrNull() ?: 0 }

private fun versionNewer(candidate: String, current: String): Boolean {
    val a = versionParts(candidate)
    val b = versionParts(current)
    val count = maxOf(a.size, b.size)
    for (i in 0 until count) {
        val x = a.getOrElse(i) { 0 }
        val y = b.getOrElse(i) { 0 }
        if (x != y) return x > y
    }
    return false
}

/** Checks GitHub Releases and reports only; no in-app download. Callback runs on the main thread. */
fun checkGitHubUpdate(callback: (String) -> Unit) {
    val main = Handler(Looper.getMainLooper())
    Thread {
        var result = "检查更新失败，请检查网络后重试。"
        try {
            val conn = URL("https://api.github.com/repos/caihm98/ninebot-mirror/releases/latest").openConnection() as HttpURLConnection
            conn.connectTimeout = 15000
            conn.readTimeout = 15000
            conn.setRequestProperty("User-Agent", "NinebotMirror-Android")
            conn.setRequestProperty("Accept", "application/vnd.github+json")
            try {
                if (conn.responseCode in 200..299) {
                    val body = conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                    val obj = JSONObject(body)
                    val tag = obj.optString("tag_name", "v?")
                    if (versionNewer(tag, MIRROR_VERSION_NAME)) {
                        val summary = obj.optString("body", "").lines().filter { it.isNotBlank() }.take(4).joinToString("\n")
                        result = "发现新版本 $tag（当前 $MIRROR_VERSION_NAME）\n${summary.ifBlank { "请前往 GitHub Releases 查看更新说明。" }}"
                    } else {
                        result = "已是最新版本（$MIRROR_VERSION_NAME）。"
                    }
                }
            } finally {
                conn.disconnect()
            }
        } catch (_: Throwable) {
        }
        main.post { callback(result) }
    }.start()
}
