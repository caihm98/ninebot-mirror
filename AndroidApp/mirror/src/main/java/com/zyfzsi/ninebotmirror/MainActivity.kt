// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package com.zyfzsi.ninebotmirror

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.ContextCompat
import com.zyfzsi.ninebotdash.ble.AndroidBleTransport
import com.zyfzsi.ninebotdash.core.ble.BLEDiscoveredDevice
import com.zyfzsi.ninebotdash.core.ble.NinebotBLECredentials
import com.zyfzsi.ninebotdash.core.ble.NinebotBLEConnectionState
import com.zyfzsi.ninebotdash.core.stream.NinebotDashboardModel
import kotlinx.coroutines.delay

private val BgColor = Color(0xFF050A12)
private val SurfaceColor = Color(0xFF0C1420)
private val SurfaceColor2 = Color(0xFF111D2B)
private val BorderColor = Color(0xFF1D2A3A)
private val AccentColor = Color(0xFF2AD9FF)
private val PurpleColor = Color(0xFF8B5CF6)
private val AmberColor = Color(0xFFFFB74D)
private val GreenColor = Color(0xFF3DDC97)
private val RedColor = Color(0xFFFF5A5F)
private val TextPrimaryColor = Color(0xFFF0F6FF)
private val TextSecondaryColor = Color(0xFF9FB0C3)

private val hudModuleOptions = listOf(
    "speed" to "车速",
    "power" to "功率",
    "battery" to "电量",
    "range" to "续航",
    "tirePressure" to "胎压",
    "tireTemperature" to "胎温",
    "gear" to "档位",
    "tripDistance" to "里程",
    "tripDuration" to "时长",
    "voltage" to "电压",
    "maxSpeed" to "极速"
)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        MirrorGlobals.init(applicationContext)
        MirrorBleManager.init(applicationContext)
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(primary = AccentColor, background = BgColor, surface = SurfaceColor)) {
                MirrorApp()
            }
        }
    }
}

@Composable
private fun MirrorApp() {
    val context = LocalContext.current
    val configuration = LocalConfiguration.current
    var settings by remember { mutableStateOf(MirrorGlobals.settings) }
    var bleState by remember { mutableStateOf(MirrorGlobals.bleState) }
    var telemetry by remember { mutableStateOf(MirrorGlobals.telemetry) }
    var devices by remember { mutableStateOf(MirrorGlobals.scannedDevices) }
    var scanning by remember { mutableStateOf(MirrorGlobals.isScanning) }
    var captureActive by remember { mutableStateOf(MirrorGlobals.captureActive) }
    var captureStatus by remember { mutableStateOf(MirrorGlobals.captureStatus) }
    var logs by remember { mutableStateOf(MirrorGlobals.logLines) }
    var showSettings by remember { mutableStateOf(false) }
    var showPreview by remember { mutableStateOf(false) }
    var savedCredentials by remember { mutableStateOf(MirrorBleManager.loadCredentials()) }
    var snInput by remember { mutableStateOf(savedCredentials?.sn.orEmpty()) }
    var keyInput by remember { mutableStateOf("") }
    var message by remember { mutableStateOf("") }
    var moduleMessage by remember { mutableStateOf("") }
    var profiles by remember { mutableStateOf(MirrorBleManager.profiles()) }
    var activeProfileId by remember { mutableStateOf(MirrorBleManager.activeProfileId()) }
    var profileNameInput by remember { mutableStateOf(if (MirrorBleManager.profiles().isNotEmpty()) MirrorBleManager.activeProfileName() else "") }
    var showDiagnostics by remember { mutableStateOf(false) }
    var diagnostics by remember { mutableStateOf<List<AndroidDiagnosticItem>>(emptyList()) }
    var updateMessage by remember { mutableStateOf("") }
    var checkingUpdate by remember { mutableStateOf(false) }

    fun applySettings(newSettings: MirrorSettings) {
        settings = newSettings
        MirrorGlobals.updateSettings(newSettings)
    }

    fun hasBlePermission(): Boolean = AndroidBleTransport.hasPermissions(context)

    fun startScanWithPermission() {
        if (hasBlePermission()) MirrorBleManager.startScan()
        else Toast.makeText(context, "请先授予蓝牙权限", Toast.LENGTH_SHORT).show()
    }

    val blePermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { result ->
        if (result.values.all { it }) startScanWithPermission()
    }
    val notificationLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { }
    val projectionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result ->
        if (result.resultCode == Activity.RESULT_OK && result.data != null) {
            val intent = Intent(context, MirrorCaptureService::class.java).apply {
                action = MirrorCaptureService.ACTION_START
                putExtra(MirrorCaptureService.EXTRA_RESULT_CODE, result.resultCode)
                putExtra(MirrorCaptureService.EXTRA_RESULT_DATA, result.data)
            }
            ContextCompat.startForegroundService(context, intent)
        } else {
            MirrorGlobals.captureStatus = "已取消屏幕录制授权"
            Toast.makeText(context, "需要屏幕录制权限才能投屏", Toast.LENGTH_SHORT).show()
        }
    }

    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            notificationLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
        if (hasBlePermission()) {
            MirrorBleManager.startScan()
        } else {
            blePermissionLauncher.launch(AndroidBleTransport.requiredPermissions())
        }
    }

    LaunchedEffect(Unit) {
        while (true) {
            bleState = MirrorGlobals.bleState
            telemetry = MirrorGlobals.telemetry
            devices = MirrorGlobals.scannedDevices
            scanning = MirrorGlobals.isScanning
            captureActive = MirrorGlobals.captureActive
            captureStatus = MirrorGlobals.captureStatus
            logs = MirrorGlobals.logLines
            delay(350)
        }
    }

    fun refreshProfiles() {
        profiles = MirrorBleManager.profiles()
        activeProfileId = MirrorBleManager.activeProfileId()
        profileNameInput = if (profiles.isNotEmpty()) MirrorBleManager.activeProfileName() else ""
    }

    fun saveCredential() {
        try {
            val credentials = MirrorBleManager.saveCredentialsFromInput(snInput, keyInput, profileNameInput)
            savedCredentials = credentials
            snInput = credentials.sn
            keyInput = ""
            refreshProfiles()
            message = "凭证已保存"
        } catch (t: Throwable) {
            message = t.message ?: "凭证格式有误"
        }
    }

    fun toggleConnect() {
        if (bleState is NinebotBLEConnectionState.Connected) {
            MirrorBleManager.disconnect()
            return
        }
        var credentials = savedCredentials
        if (credentials == null || (keyInput.isNotBlank() && snInput.isNotBlank())) {
            try {
                credentials = MirrorBleManager.saveCredentialsFromInput(snInput, keyInput, profileNameInput)
                savedCredentials = credentials
                keyInput = ""
                refreshProfiles()
                message = "凭证已保存并连接"
            } catch (t: Throwable) {
                message = t.message ?: "请先保存有效的 SN 和密钥"
                return
            }
        }
        if (credentials != null) {
            if (!hasBlePermission()) {
                blePermissionLauncher.launch(AndroidBleTransport.requiredPermissions())
                return
            }
            MirrorBleManager.connectCredentials(credentials)
        }
    }

    fun selectProfile(id: String) {
        val credentials = MirrorBleManager.selectProfile(id)
        if (credentials != null) {
            savedCredentials = credentials
            snInput = credentials.sn
            keyInput = ""
            refreshProfiles()
            message = "已切换车辆档案"
        }
    }

    fun saveAsNewProfile() {
        val current = savedCredentials ?: return
        val saved = MirrorBleManager.saveCurrentProfileAsNew(profileNameInput)
        if (saved != null) {
            savedCredentials = saved
            refreshProfiles()
            message = "已另存为车辆档案（${current.sn}）"
        }
    }

    fun deleteActiveProfile() {
        val next = MirrorBleManager.deleteActiveProfile()
        savedCredentials = next
        snInput = next?.sn ?: ""
        keyInput = ""
        refreshProfiles()
        message = if (next != null) "已删除当前档案并切换到下一辆" else "已删除档案"
    }

    fun startOrStopCapture() {
        if (captureActive) {
            context.startService(Intent(context, MirrorCaptureService::class.java).setAction(MirrorCaptureService.ACTION_STOP))
        } else {
            val manager = context.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            projectionLauncher.launch(manager.createScreenCaptureIntent())
        }
    }

    if (showSettings) {
        SettingsScreen(
            settings = settings,
            bleState = bleState,
            captureStatus = captureStatus,
            logs = logs,
            moduleMessage = moduleMessage,
            previewHUD = settings.previewHUD,
            profiles = profiles,
            activeProfileId = activeProfileId,
            profileNameInput = profileNameInput,
            onProfileNameChange = { profileNameInput = it },
            onSelectProfile = { selectProfile(it) },
            onSaveAsNewProfile = { saveAsNewProfile() },
            onDeleteProfile = { deleteActiveProfile() },
            updateMessage = updateMessage,
            checkingUpdate = checkingUpdate,
            onCheckUpdate = {
                if (!checkingUpdate) {
                    checkingUpdate = true
                    updateMessage = "正在检查更新…"
                    checkGitHubUpdate { msg ->
                        checkingUpdate = false
                        updateMessage = msg
                    }
                }
            },
            onOpenDiagnostics = {
                diagnostics = androidDiagnostics(context, settings)
                showDiagnostics = true
            },
            onUpdate = ::applySettings,
            onModuleMessage = { moduleMessage = it },
            onPreview = { showPreview = true },
            onConnect = { toggleConnect() },
            onClearCredential = {
                MirrorBleManager.clearCredentials()
                savedCredentials = null
                snInput = ""
                keyInput = ""
                message = ""
                refreshProfiles()
            },
            onBack = { showSettings = false }
        )
    } else {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(BgColor)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("NinebotMirror", color = TextPrimaryColor, fontSize = 26.sp, fontWeight = FontWeight.Black)
                    Text("独立整屏投屏 · 九号 / 极核仪表", color = TextSecondaryColor, fontSize = 12.sp)
                }
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(14.dp))
                        .background(SurfaceColor)
                        .border(1.dp, BorderColor, RoundedCornerShape(14.dp))
                        .clickable { showSettings = true }
                        .padding(12.dp)
                ) {
                    Text("⚙", color = TextPrimaryColor, fontSize = 20.sp)
                }
            }

            SectionCard {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("屏幕镜像", color = TextPrimaryColor, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    StatusBadge(
                        when (bleState) {
                            is NinebotBLEConnectionState.Connected -> "凭证已认证"
                            else -> if (savedCredentials != null) "凭证待连接" else "纯镜像"
                        },
                        if (bleState is NinebotBLEConnectionState.Connected) GreenColor else AmberColor
                    )
                }
                Spacer(Modifier.height(6.dp))
                Text(captureStatus, color = TextSecondaryColor, fontSize = 13.sp)
                Spacer(Modifier.height(6.dp))
                Text("目标：${settings.targetModel.displayName} · ${settings.targetModel.width}×${settings.targetModel.height} · ${settings.targetFps} FPS", color = TextSecondaryColor, fontSize = 12.sp)
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Chip("自动方向", settings.orientationMode == "auto") {
                        applySettings(settings.copy(orientationMode = "auto", manualRotationDegrees = 0))
                    }
                    Chip("横屏", settings.orientationMode == "landscape") {
                        applySettings(settings.copy(orientationMode = "landscape"))
                    }
                    Chip("竖屏", settings.orientationMode == "portrait") {
                        applySettings(settings.copy(orientationMode = "portrait"))
                    }
                }
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Chip("↺ 90°", false) { applySettings(settings.copy(manualRotationDegrees = ((settings.manualRotationDegrees - 90 + 360) % 360))) }
                    Chip("↻ 90°", false) { applySettings(settings.copy(manualRotationDegrees = ((settings.manualRotationDegrees + 90) % 360))) }
                    Chip("翻转 180°", false) { applySettings(settings.copy(manualRotationDegrees = ((settings.manualRotationDegrees + 180) % 360))) }
                    Chip("重置", false) {
                        applySettings(settings.copy(manualRotationDegrees = 0, contentZoom = 1.0f, contentOffsetX = 0f, contentOffsetY = 0f, fitMode = "fit", orientationMode = "auto"))
                    }
                }
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("手动旋转：+${settings.manualRotationDegrees}°", color = TextSecondaryColor, fontSize = 11.sp, modifier = Modifier.weight(1f))
                    Button(
                        onClick = {
                            val mode = if (settings.orientationMode == "auto") {
                                if (configuration.orientation == Configuration.ORIENTATION_LANDSCAPE) "landscape" else "portrait"
                            } else "auto"
                            applySettings(settings.copy(orientationMode = mode))
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = AccentColor),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text(if (settings.orientationMode == "auto") "锁定当前方向" else "恢复自动方向", fontSize = 11.sp)
                    }
                }
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = { startOrStopCapture() },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = if (captureActive) RedColor else AccentColor,
                            contentColor = Color(0xFF04121C)
                        ),
                        shape = RoundedCornerShape(12.dp)
                    ) {
                        Text(if (captureActive) "停止投屏" else "开始屏幕镜像", fontWeight = FontWeight.Bold)
                    }
                    Button(
                        onClick = { showPreview = true },
                        colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = AccentColor),
                        shape = RoundedCornerShape(12.dp)
                    ) {
                        Text("预览")
                    }
                }
            }

            SectionCard {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("车辆蓝牙凭证", color = TextPrimaryColor, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    StatusBadge(bleState.statusText, if (bleState is NinebotBLEConnectionState.Connected) GreenColor else TextSecondaryColor)
                }
                if (profiles.isNotEmpty()) {
                    Spacer(Modifier.height(6.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        profiles.forEach { profile ->
                            Chip(
                                if (profile.id == activeProfileId) "${profile.name} ✓" else profile.name,
                                profile.id == activeProfileId
                            ) { selectProfile(profile.id) }
                        }
                    }
                    Text("已保存 ${profiles.size} 辆车；点档案名切换，凭证分别加密保存。", color = TextSecondaryColor, fontSize = 11.sp, modifier = Modifier.padding(top = 3.dp))
                }
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = profileNameInput,
                    onValueChange = { profileNameInput = it },
                    label = { Text("档案名称（如：通勤车）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Spacer(Modifier.height(4.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = { saveAsNewProfile() },
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = TextPrimaryColor)
                    ) { Text("另存档案", fontSize = 12.sp) }
                    if (activeProfileId != null) {
                        Button(
                            onClick = { deleteActiveProfile() },
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = RedColor)
                        ) { Text("删除档案", fontSize = 12.sp) }
                    }
                }
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(
                    value = snInput,
                    onValueChange = { snInput = it },
                    label = { Text("车辆 SN / 蓝牙广播名") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(
                    value = keyInput,
                    onValueChange = { keyInput = it },
                    label = { Text("32 / 64 位十六进制蓝牙密钥") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                    modifier = Modifier.fillMaxWidth()
                )
                if (message.isNotBlank()) {
                    Text(message, color = AmberColor, fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp))
                }
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = { saveCredential() }, shape = RoundedCornerShape(12.dp), colors = ButtonDefaults.buttonColors(containerColor = AccentColor, contentColor = Color(0xFF04121C))) {
                        Text("保存凭证")
                    }
                    Button(onClick = { toggleConnect() }, shape = RoundedCornerShape(12.dp), colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = TextPrimaryColor)) {
                        Text(if (bleState is NinebotBLEConnectionState.Connected) "断开车辆" else "连接车辆")
                    }
                }
            }

            SectionCard {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("附近蓝牙", color = TextPrimaryColor, fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    Button(
                        onClick = {
                            if (scanning) MirrorBleManager.stopScan()
                            else if (hasBlePermission()) MirrorBleManager.startScan()
                            else blePermissionLauncher.launch(AndroidBleTransport.requiredPermissions())
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = AccentColor),
                        shape = RoundedCornerShape(10.dp)
                    ) {
                        Text(if (scanning) "停止" else "扫描")
                    }
                }
                Text(
                    if (scanning) "正在扫描，九号序列号优先置顶…" else "发现 ${devices.size} 台，九号序列号优先显示",
                    color = TextSecondaryColor,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(top = 4.dp, bottom = 6.dp)
                )
                if (devices.isEmpty()) {
                    Text("确认车辆已上电并靠近车头后重新扫描。", color = TextSecondaryColor, fontSize = 12.sp)
                }
                devices.take(12).forEach { device ->
                    val suggested = MirrorBleManager.suggestedSN(device)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 3.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(SurfaceColor2)
                            .padding(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                device.name.ifBlank { "未命名设备" },
                                color = if (device.looksLikeNinebotSN) GreenColor else TextPrimaryColor,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                fontFamily = FontFamily.Monospace,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                buildString {
                                    append("信号 ${device.rssi} dBm")
                                    if (device.looksLikeNinebotSN) append(" · 九号序列号")
                                    else if (device.isNinebotCandidate) append(" · Ninebot")
                                    if (device.advertisesNUS) append(" · NUS")
                                    if (suggested != null && suggested != device.name) append(" · SN $suggested")
                                },
                                color = TextSecondaryColor,
                                fontSize = 11.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        Button(
                            onClick = { snInput = suggested ?: device.name.trim() },
                            colors = ButtonDefaults.buttonColors(containerColor = AccentColor, contentColor = Color(0xFF04121C)),
                            shape = RoundedCornerShape(10.dp)
                        ) {
                            Text("填入", fontSize = 12.sp)
                        }
                    }
                }
            }

            Text("HUD 默认关闭；在右上角设置里打开。车辆蓝牙凭证在线时才显示实车数据。", color = TextSecondaryColor, fontSize = 11.sp)
        }
    }

    if (showPreview) {
        MirrorPreviewDialog(settings = settings, onDismiss = { showPreview = false })
    }

    if (showDiagnostics) {
        DiagnosticsDialog(
            items = diagnostics,
            onRefresh = { diagnostics = androidDiagnostics(context, settings) },
            onDismiss = { showDiagnostics = false }
        )
    }
}

@Composable
private fun SectionCard(content: @Composable () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(SurfaceColor)
            .border(1.dp, BorderColor, RoundedCornerShape(18.dp))
            .padding(14.dp)
    ) {
        content()
    }
}

@Composable
private fun StatusBadge(text: String, color: Color) {
    Text(
        text,
        color = color,
        fontSize = 11.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(CircleShape)
            .background(color.copy(alpha = 0.12f))
            .padding(horizontal = 8.dp, vertical = 4.dp),
        maxLines = 1,
        overflow = TextOverflow.Ellipsis
    )
}

@Composable
private fun Chip(label: String, selected: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .clip(CircleShape)
            .background(if (selected) AccentColor else SurfaceColor2)
            .clickable { onClick() }
            .padding(horizontal = 10.dp, vertical = 6.dp)
    ) {
        Text(
            label,
            color = if (selected) Color(0xFF04121C) else TextSecondaryColor,
            fontSize = 12.sp,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
            maxLines = 1
        )
    }
}

@Composable
private fun SettingsScreen(
    settings: MirrorSettings,
    bleState: NinebotBLEConnectionState,
    captureStatus: String,
    logs: List<String>,
    moduleMessage: String,
    previewHUD: Boolean,
    profiles: List<AndroidVehicleProfile>,
    activeProfileId: String?,
    profileNameInput: String,
    onProfileNameChange: (String) -> Unit,
    onSelectProfile: (String) -> Unit,
    onSaveAsNewProfile: () -> Unit,
    onDeleteProfile: () -> Unit,
    updateMessage: String,
    checkingUpdate: Boolean,
    onCheckUpdate: () -> Unit,
    onOpenDiagnostics: () -> Unit,
    onUpdate: (MirrorSettings) -> Unit,
    onModuleMessage: (String) -> Unit,
    onPreview: () -> Unit,
    onConnect: () -> Unit,
    onClearCredential: () -> Unit,
    onBack: () -> Unit
) {
    var showAdvanced by remember { mutableStateOf(false) }
    val model = settings.targetModel
    val fpsOptions = remember(model) {
        listOf(8, 10, 12, 15, 20, 25, 30, 45, 60).filter { it <= model.maxFps }
    }

    fun toggleModule(id: String) {
        val list = settings.hudModules.toMutableList()
        if (list.contains(id)) {
            list.remove(id)
            onModuleMessage("")
        } else if (list.size >= 3) {
            onModuleMessage("HUD 区最多放 3 个小组件，请先取消一个。")
            return
        } else {
            list.add(id)
            onModuleMessage("")
        }
        onUpdate(settings.copy(hudModules = list.take(3)))
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(BgColor)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(12.dp))
                    .background(SurfaceColor)
                    .clickable { onBack() }
                    .padding(horizontal = 12.dp, vertical = 9.dp)
            ) { Text("‹ 返回", color = AccentColor, fontSize = 14.sp) }
            Spacer(Modifier.width(12.dp))
            Text("设置", color = TextPrimaryColor, fontSize = 24.sp, fontWeight = FontWeight.Black)
        }

        SectionCard {
            Text("常用功能", color = TextPrimaryColor, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("显示 HUD 状态栏", color = TextPrimaryColor, fontSize = 14.sp)
                    Text("放在原车小组件正下方，默认关闭；需凭证在线", color = TextSecondaryColor, fontSize = 11.sp)
                }
                Switch(
                    checked = settings.hudEnabled,
                    onCheckedChange = { onUpdate(settings.copy(hudEnabled = it)) },
                    colors = SwitchDefaults.colors(checkedThumbColor = Color(0xFF04121C), checkedTrackColor = AccentColor)
                )
            }
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("HUD 演示模式（模拟数据）", color = TextPrimaryColor, fontSize = 14.sp)
                    Text("不连接车辆也能显示随时间变化的模拟车速/功率/电量，适合测试和拍视频", color = TextSecondaryColor, fontSize = 11.sp)
                }
                Switch(
                    checked = settings.hudDemoMode,
                    onCheckedChange = { onUpdate(settings.copy(hudDemoMode = it)) },
                    colors = SwitchDefaults.colors(checkedThumbColor = Color(0xFF04121C), checkedTrackColor = AccentColor)
                )
            }
            Spacer(Modifier.height(8.dp))
            Text("HUD 风格", color = TextSecondaryColor, fontSize = 12.sp)
            Spacer(Modifier.height(4.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("minimal" to "极简", "racing" to "赛道", "night" to "夜间").forEach { (id, label) ->
                    Chip(label, settings.hudStyle == id) { onUpdate(settings.copy(hudStyle = id)) }
                }
            }
            Spacer(Modifier.height(8.dp))
            Text("HUD 信息小组件（最多 3 个，也可只选 1 个）", color = TextSecondaryColor, fontSize = 12.sp)
            hudModuleOptions.chunked(2).forEach { pair ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 5.dp)) {
                    pair.forEach { (id, label) ->
                        val selected = settings.hudModules.contains(id)
                        val order = settings.hudModules.indexOf(id) + 1
                        Chip(if (selected) "${order} · $label" else label, selected) { toggleModule(id) }
                    }
                }
            }
            if (moduleMessage.isNotBlank()) {
                Text(moduleMessage, color = AmberColor, fontSize = 11.sp, modifier = Modifier.padding(top = 5.dp))
            }
            Spacer(Modifier.height(10.dp))
            Text("屏幕方向", color = TextSecondaryColor, fontSize = 12.sp)
            Spacer(Modifier.height(4.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Chip("自动", settings.orientationMode == "auto") { onUpdate(settings.copy(orientationMode = "auto", manualRotationDegrees = 0)) }
                Chip("横屏", settings.orientationMode == "landscape") { onUpdate(settings.copy(orientationMode = "landscape")) }
                Chip("竖屏", settings.orientationMode == "portrait") { onUpdate(settings.copy(orientationMode = "portrait")) }
            }
            Spacer(Modifier.height(8.dp))
            Text("画面适配", color = TextSecondaryColor, fontSize = 12.sp)
            Spacer(Modifier.height(4.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Chip("完整显示", settings.fitMode == "fit") { onUpdate(settings.copy(fitMode = "fit")) }
                Chip("铺满裁切", settings.fitMode == "fill") { onUpdate(settings.copy(fitMode = "fill")) }
            }
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("避开原车状态栏和右上角小组件", color = TextPrimaryColor, fontSize = 14.sp)
                    Text("九号 5 寸左侧安全区，小组件下方留给 HUD", color = TextSecondaryColor, fontSize = 11.sp)
                }
                Switch(
                    checked = settings.avoidDashboardKeepouts,
                    onCheckedChange = { onUpdate(settings.copy(avoidDashboardKeepouts = it)) },
                    enabled = model.brand != com.zyfzsi.ninebotdash.core.telemetry.DashboardBrand.ZEEHO,
                    colors = SwitchDefaults.colors(checkedThumbColor = Color(0xFF04121C), checkedTrackColor = AccentColor)
                )
            }
            Spacer(Modifier.height(8.dp))
            Text("画面微调 · 缩放 ${(settings.contentZoom * 100).toInt()}%", color = TextSecondaryColor, fontSize = 12.sp)
            Slider(
                value = settings.contentZoom,
                onValueChange = { onUpdate(settings.copy(contentZoom = it)) },
                valueRange = 0.5f..2.5f
            )
            Text("左右偏移 ${(settings.contentOffsetX * 100).toInt()}%", color = TextSecondaryColor, fontSize = 12.sp)
            Slider(
                value = settings.contentOffsetX,
                onValueChange = { onUpdate(settings.copy(contentOffsetX = it)) },
                valueRange = -0.35f..0.35f
            )
            Text("上下偏移 ${(settings.contentOffsetY * 100).toInt()}%", color = TextSecondaryColor, fontSize = 12.sp)
            Slider(
                value = settings.contentOffsetY,
                onValueChange = { onUpdate(settings.copy(contentOffsetY = it)) },
                valueRange = -0.35f..0.35f
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(
                    onClick = onPreview,
                    modifier = Modifier.weight(1f),
                    colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = AccentColor),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("预览投屏效果") }
                Button(
                    onClick = { onUpdate(settings.copy(contentZoom = 1.0f, contentOffsetX = 0f, contentOffsetY = 0f)) },
                    colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = TextSecondaryColor),
                    shape = RoundedCornerShape(12.dp)
                ) { Text("重置微调") }
            }
        }

        SectionCard {
            Text("帧率设置", color = TextPrimaryColor, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(6.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                fpsOptions.forEach { fps ->
                    Chip("$fps", settings.targetFps == fps) { onUpdate(settings.copy(targetFps = fps)) }
                }
            }
            Text("基础帧率；${model.displayName} 最高 ${model.maxFps} FPS。", color = TextSecondaryColor, fontSize = 11.sp, modifier = Modifier.padding(top = 6.dp))
        }

        SectionCard {
            Text("蓝牙凭证功能", color = TextPrimaryColor, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(6.dp))
            Text(bleState.statusText, color = TextSecondaryColor, fontSize = 12.sp)
            Text("当前车辆档案：${profiles.firstOrNull { it.id == activeProfileId }?.name ?: "未选择档案"}（共 ${profiles.size} 个）", color = TextSecondaryColor, fontSize = 12.sp)
            Text("投屏状态：$captureStatus", color = TextSecondaryColor, fontSize = 12.sp)
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = onConnect, shape = RoundedCornerShape(12.dp), colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = TextPrimaryColor)) {
                    Text(if (bleState is NinebotBLEConnectionState.Connected) "断开车辆" else "连接车辆")
                }
                Button(onClick = onClearCredential, shape = RoundedCornerShape(12.dp), colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = RedColor)) {
                    Text("清除凭证")
                }
            }
            Text("凭证专属自动化：自动开屏、上电自动准备等在当前 Android $MIRROR_VERSION_NAME 中为基础支持版本，核心镜像与 HUD 已可用。", color = TextSecondaryColor, fontSize = 11.sp, modifier = Modifier.padding(top = 6.dp))
        }

        SectionCard {
            Text("连接检查与更新", color = TextPrimaryColor, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(6.dp))
            Text("当前版本 $MIRROR_VERSION_NAME", color = TextSecondaryColor, fontSize = 12.sp)
            Spacer(Modifier.height(6.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(
                    onClick = onOpenDiagnostics,
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = GreenColor)
                ) { Text("连接检查") }
                Button(
                    onClick = onCheckUpdate,
                    enabled = !checkingUpdate,
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = AccentColor)
                ) { Text(if (checkingUpdate) "检查中…" else "检查更新") }
            }
            if (updateMessage.isNotBlank()) {
                Text(updateMessage, color = TextSecondaryColor, fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp))
            } else {
                Text("检查 GitHub 是否有新版本，只提示，不在 App 内下载。", color = TextSecondaryColor, fontSize = 11.sp, modifier = Modifier.padding(top = 6.dp))
            }
        }

        SectionCard {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { showAdvanced = !showAdvanced },
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("高级选项", color = TextPrimaryColor, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                Text(if (showAdvanced) "收起" else "展开", color = AccentColor, fontSize = 12.sp)
            }
            if (showAdvanced) {
                Spacer(Modifier.height(10.dp))
                Text("目标仪表", color = TextSecondaryColor, fontSize = 12.sp)
                Column(verticalArrangement = Arrangement.spacedBy(5.dp), modifier = Modifier.padding(top = 4.dp)) {
                    NinebotDashboardModel.entries.forEach { item ->
                        Chip(item.displayName, settings.targetModelRaw == item.rawValue) {
                            val newFps = settings.targetFps.coerceAtMost(item.maxFps)
                            val newIp = if (settings.targetIP == model.defaultIp || settings.targetIP.isBlank()) item.defaultIp else settings.targetIP
                            onUpdate(settings.copy(targetModelRaw = item.rawValue, targetFps = newFps, targetIP = newIp))
                        }
                    }
                }
                Spacer(Modifier.height(8.dp))
                var ipText by remember(settings.targetIP) { mutableStateOf(settings.targetIP) }
                OutlinedTextField(
                    value = ipText,
                    onValueChange = {
                        ipText = it
                        onUpdate(settings.copy(targetIP = it))
                    },
                    label = { Text("仪表 IP") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Spacer(Modifier.height(8.dp))
                Text("手动横竖屏旋转方向", color = TextSecondaryColor, fontSize = 12.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 4.dp)) {
                    Chip("顺时针 90°", settings.rotationDirection == "clockwise") { onUpdate(settings.copy(rotationDirection = "clockwise")) }
                    Chip("逆时针 90°", settings.rotationDirection == "counterClockwise") { onUpdate(settings.copy(rotationDirection = "counterClockwise")) }
                }
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("车辆静止时自动隐藏 HUD", color = TextPrimaryColor, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Switch(
                        checked = settings.hudAutoHideIdle,
                        onCheckedChange = { onUpdate(settings.copy(hudAutoHideIdle = it)) },
                        colors = SwitchDefaults.colors(checkedThumbColor = Color(0xFF04121C), checkedTrackColor = AccentColor)
                    )
                }
                Spacer(Modifier.height(8.dp))
                Text("运行日志（最近 12 条，不含密钥）", color = TextSecondaryColor, fontSize = 12.sp)
                logs.takeLast(12).forEach { line ->
                    Text(line, color = TextSecondaryColor, fontSize = 10.sp, fontFamily = FontFamily.Monospace, modifier = Modifier.padding(top = 3.dp))
                }
            }
        }
    }
}

@Composable
private fun DiagnosticsDialog(
    items: List<AndroidDiagnosticItem>,
    onRefresh: () -> Unit,
    onDismiss: () -> Unit
) {
    Dialog(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(SurfaceColor)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(9.dp)
        ) {
            Text("连接检查", color = TextPrimaryColor, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            items.forEach { item ->
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(SurfaceColor2)
                        .padding(10.dp)
                ) {
                    Text((if (item.ok) "✓ " else "! ") + item.title, color = if (item.ok) GreenColor else AmberColor, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    Text(item.detail, color = TextSecondaryColor, fontSize = 11.sp, modifier = Modifier.padding(top = 2.dp))
                }
            }
            Text("排查顺序：车辆上电靠近车头 → 手机连接仪表 Wi-Fi → 保存凭证并连接车辆 → 开始屏幕镜像。", color = TextSecondaryColor, fontSize = 11.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = onRefresh, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = SurfaceColor2, contentColor = AccentColor), shape = RoundedCornerShape(12.dp)) { Text("重新检查") }
                Button(onClick = onDismiss, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AccentColor, contentColor = Color(0xFF04121C)), shape = RoundedCornerShape(12.dp)) { Text("关闭") }
            }
        }
    }
}

@Composable
private fun MirrorPreviewDialog(settings: MirrorSettings, onDismiss: () -> Unit) {
    val model = settings.targetModel
    val layout = remember(settings.targetModelRaw, settings.avoidDashboardKeepouts) {
        MirrorCompositor.layoutFor(model, settings.avoidDashboardKeepouts)
    }
    val widgetRect = when (model) {
        NinebotDashboardModel.FIVE_INCH -> listOf(642f, 44f, 844f, 260f)
        NinebotDashboardModel.FOUR_THREE_INCH -> listOf(348f, 28f, 478f, 152f)
        NinebotDashboardModel.SEVEN_INCH -> listOf(744f, 58f, 1020f, 332f)
        else -> null
    }
    Dialog(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(SurfaceColor)
                .padding(16.dp)
        ) {
            Text("投屏效果预览", color = TextPrimaryColor, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(8.dp))
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(model.width.toFloat() / model.height.toFloat())
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color.Black)
            ) {
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val sx = size.width / model.width
                    val sy = size.height / model.height
                    if (model.brand != com.zyfzsi.ninebotdash.core.telemetry.DashboardBrand.ZEEHO && settings.avoidDashboardKeepouts) {
                        val topInset = when (model) {
                            NinebotDashboardModel.FIVE_INCH -> 44f
                            NinebotDashboardModel.FOUR_THREE_INCH -> 28f
                            NinebotDashboardModel.SEVEN_INCH -> 58f
                            else -> 0f
                        }
                        if (topInset > 0f) {
                            drawRect(AmberColor.copy(alpha = 0.14f), Offset(0f, 0f), Size(size.width, topInset * sy))
                        }
                        widgetRect?.let { r ->
                            drawRect(
                                AmberColor.copy(alpha = 0.16f),
                                Offset(r[0] * sx, r[1] * sy),
                                Size((r[2] - r[0]) * sx, (r[3] - r[1]) * sy)
                            )
                            drawRect(
                                AmberColor.copy(alpha = 0.8f),
                                Offset(r[0] * sx, r[1] * sy),
                                Size((r[2] - r[0]) * sx, (r[3] - r[1]) * sy),
                                style = Stroke(1.5f)
                            )
                        }
                    }
                    drawRect(
                        AccentColor.copy(alpha = 0.16f),
                        Offset(layout.safe.left * sx, layout.safe.top * sy),
                        Size(layout.safe.width() * sx, layout.safe.height() * sy)
                    )
                    drawRect(
                        AccentColor,
                        Offset(layout.safe.left * sx, layout.safe.top * sy),
                        Size(layout.safe.width() * sx, layout.safe.height() * sy),
                        style = Stroke(2f)
                    )
                    drawRect(
                        PurpleColor,
                        Offset(layout.hud.left * sx, layout.hud.top * sy),
                        Size(layout.hud.width() * sx, layout.hud.height() * sy),
                        style = Stroke(2f)
                    )
                    if (settings.hudEnabled) {
                        val modules = settings.hudModules.take(3)
                        val count = modules.size.coerceAtLeast(1)
                        val cardH = (layout.hud.height() - 10f - 4f * (count - 1)) / count
                        var y = layout.hud.top + 5f
                        repeat(modules.size) {
                            drawRect(
                                PurpleColor.copy(alpha = 0.35f),
                                Offset((layout.hud.left + 5f) * sx, y * sy),
                                Size((layout.hud.width() - 10f) * sx, cardH * sy)
                            )
                            y += cardH + 4f
                        }
                    }
                }
            }
            Spacer(Modifier.height(8.dp))
            Text(
                "黄色：原车状态栏 / 右上角小组件；蓝框：手机画面安全区；紫框：HUD 区。安全区大小 ${layout.safe.width().toInt()}×${layout.safe.height().toInt()}。",
                color = TextSecondaryColor,
                fontSize = 11.sp
            )
            Spacer(Modifier.height(10.dp))
            Button(
                onClick = onDismiss,
                modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = AccentColor, contentColor = Color(0xFF04121C)),
                shape = RoundedCornerShape(12.dp)
            ) { Text("关闭") }
        }
    }
}

@Composable
private fun Text(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = Color.Unspecified,
    fontSize: TextUnit = TextUnit.Unspecified,
    fontWeight: FontWeight? = null,
    fontFamily: FontFamily? = null,
    maxLines: Int = Int.MAX_VALUE,
    overflow: TextOverflow = TextOverflow.Clip
) {
    androidx.compose.material3.Text(
        text = MirrorText.translate(text),
        modifier = modifier,
        color = color,
        fontSize = fontSize,
        fontWeight = fontWeight,
        fontFamily = fontFamily,
        maxLines = maxLines,
        overflow = overflow
    )
}
