// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package com.zyfzsi.ninebotmirror

import java.util.Locale

/** Lightweight Chinese/English text for the Android UI; follows the system language. */
object MirrorText {
    private val english: Boolean = Locale.getDefault().language.equals("en", ignoreCase = true)

    private val map = mapOf(
        "设置" to "Settings",
        "‹ 返回" to "‹ Back",
        "独立整屏投屏 · 九号 / 极核仪表" to "Full-screen casting · Ninebot / ZEEHO dashboards",
        "屏幕镜像" to "Screen Mirroring",
        "凭证已认证" to "Credential verified",
        "凭证待连接" to "Credential saved",
        "纯镜像" to "Mirror only",
        "自动方向" to "Auto",
        "横屏" to "Landscape",
        "竖屏" to "Portrait",
        "自动" to "Auto",
        "↺ 90°" to "↺ 90°",
        "↻ 90°" to "↻ 90°",
        "翻转 180°" to "Flip 180°",
        "重置" to "Reset",
        "锁定当前方向" to "Lock orientation",
        "恢复自动方向" to "Auto orientation",
        "开始屏幕镜像" to "Start mirroring",
        "停止投屏" to "Stop mirroring",
        "预览" to "Preview",
        "预览投屏效果" to "Preview layout",
        "车辆蓝牙凭证" to "Vehicle BLE credential",
        "车辆 SN / 蓝牙广播名" to "Vehicle SN / BLE name",
        "32 / 64 位十六进制蓝牙密钥" to "32/64-digit hex BLE key",
        "档案名称（如：通勤车）" to "Profile name (e.g. Commuter)",
        "另存档案" to "Save as profile",
        "删除档案" to "Delete profile",
        "保存凭证" to "Save credential",
        "连接车辆" to "Connect vehicle",
        "断开车辆" to "Disconnect",
        "附近蓝牙" to "Nearby Bluetooth",
        "扫描" to "Scan",
        "停止" to "Stop",
        "填入" to "Fill",
        "未命名设备" to "Unnamed device",
        "凭证已保存" to "Credential saved",
        "凭证已保存并连接" to "Credential saved, connecting",
        "凭证格式有误" to "Invalid credential format",
        "请先保存有效的 SN 和密钥" to "Save a valid SN and key first",
        "请先授予蓝牙权限" to "Bluetooth permission required",
        "需要屏幕录制权限才能投屏" to "Screen recording permission is required",
        "已取消屏幕录制授权" to "Screen recording permission cancelled",
        "已切换车辆档案" to "Vehicle profile switched",
        "已删除档案" to "Profile deleted",
        "已删除当前档案并切换到下一辆" to "Profile deleted; switched to the next vehicle",
        "HUD 默认关闭；在右上角设置里打开。车辆蓝牙凭证在线时才显示实车数据。" to "HUD is off by default; enable it in Settings (top right). Real vehicle data requires an active BLE credential.",
        "常用功能" to "Common features",
        "显示 HUD 状态栏" to "Show HUD status dock",
        "放在原车小组件正下方，默认关闭；需凭证在线" to "Below the original widget; off by default; credential must be online",
        "HUD 演示模式（模拟数据）" to "HUD demo mode (simulated data)",
        "不连接车辆也能显示随时间变化的模拟车速/功率/电量，适合测试和拍视频" to "Animated simulated speed/power/battery without a vehicle; great for testing and promo videos",
        "HUD 风格" to "HUD style",
        "极简" to "Minimal",
        "赛道" to "Racing",
        "夜间" to "Night",
        "HUD 信息小组件（最多 3 个，也可只选 1 个）" to "HUD modules (up to 3, or just 1)",
        "HUD 区最多放 3 个小组件，请先取消一个。" to "The HUD dock holds at most 3 modules. Remove one first.",
        "屏幕方向" to "Screen orientation",
        "画面适配" to "Framing",
        "完整显示" to "Fit",
        "铺满裁切" to "Fill & crop",
        "避开原车状态栏和右上角小组件" to "Avoid original status bar and top-right widget",
        "九号 5 寸左侧安全区，小组件下方留给 HUD" to "9 5-inch: left safe area; space below the widget is reserved for HUD",
        "画面微调" to "Fine-tune framing",
        "重置微调" to "Reset fine-tune",
        "帧率设置" to "Frame rate",
        "基础帧率" to "Base frame rate",
        "蓝牙凭证功能" to "BLE credential features",
        "清除凭证" to "Clear credentials",
        "连接检查" to "Connection check",
        "连接检查与更新" to "Diagnostics & updates",
        "当前版本" to "Current version",
        "检查更新" to "Check for updates",
        "检查中…" to "Checking…",
        "正在检查更新…" to "Checking for updates…",
        "检查 GitHub 是否有新版本，只提示，不在 App 内下载。" to "Check GitHub for a newer version. Information only; no in-app download.",
        "重新检查" to "Check again",
        "关闭" to "Close",
        "排查顺序：车辆上电靠近车头 → 手机连接仪表 Wi-Fi → 保存凭证并连接车辆 → 开始屏幕镜像。" to "Check order: power on the scooter → connect phone to dashboard Wi-Fi → save credential and connect → start mirroring.",
        "高级选项" to "Advanced options",
        "展开" to "Expand",
        "收起" to "Collapse",
        "目标仪表" to "Target dashboard",
        "仪表 IP" to "Dashboard IP",
        "手动横竖屏旋转方向" to "Manual rotation direction",
        "顺时针 90°" to "Clockwise 90°",
        "逆时针 90°" to "Counter-clockwise 90°",
        "车辆静止时自动隐藏 HUD" to "Auto-hide HUD when stationary",
        "运行日志（最近 12 条，不含密钥）" to "Logs (latest 12, no secrets)",
        "投屏效果预览" to "Cast layout preview",
        "这是模拟布局预览：黄色为原车状态栏/右上角小组件，蓝框为手机画面安全区，紫框为 HUD 区。" to "Layout preview: yellow = original status bar/widget, blue = phone safe area, purple = HUD dock.",
        "手动旋转" to "Manual rotation",
        "微调" to "Fine-tune",
        "手动旋转：" to "Manual rotation: ",
        "目标：" to "Target: ",
        "投屏状态：" to "Cast status: ",
        "当前车辆档案：" to "Current vehicle profile: ",
        "画面微调 · 缩放" to "Framing · Zoom",
        "左右偏移" to "Offset X",
        "上下偏移" to "Offset Y",
        "正在扫描，九号序列号优先置顶…" to "Scanning; Ninebot serial numbers are pinned first…",
        "确认车辆已上电并靠近车头后重新扫描。" to "Power on the scooter, move closer, then scan again.",
        "已保存" to "Saved",
        "辆；点档案名切换，凭证分别加密保存。" to " vehicles; tap a profile to switch. Credentials are stored encrypted separately.",
        "当前车辆档案：" to "Current profile: ",
        "未选择档案" to "No profile selected",
        "未命名设备" to "Unnamed device"
    ).mapKeys { it.key }

    fun translate(text: String): String {
        if (!english) return text
        map[text]?.let { return it }
        return when {
            text.startsWith("手动旋转：+") -> "Manual rotation: +" + text.removePrefix("手动旋转：+")
            text.startsWith("投屏状态：") -> "Cast status: " + text.removePrefix("投屏状态：")
            text.startsWith("信号 ") -> "Signal " + text.removePrefix("信号 ")
            text.startsWith("已保存 ") && text.endsWith(" 辆车；点档案名切换，凭证分别加密保存。") -> {
                val n = text.removePrefix("已保存 ").substringBefore(" 辆车")
                "$n vehicle(s) saved; tap a profile to switch. Credentials are encrypted separately."
            }
            text.startsWith("已另存为车辆档案（") -> "Saved as a new vehicle profile (" + text.removePrefix("已另存为车辆档案（")
            text.startsWith("手动旋转：") -> "Manual rotation: " + text.removePrefix("手动旋转：")
            text.startsWith("画面微调 · 缩放 ") -> "Framing · Zoom " + text.removePrefix("画面微调 · 缩放 ")
            text.startsWith("左右偏移 ") -> "Offset X " + text.removePrefix("左右偏移 ")
            text.startsWith("上下偏移 ") -> "Offset Y " + text.removePrefix("上下偏移 ")
            else -> text
        }
    }
}
