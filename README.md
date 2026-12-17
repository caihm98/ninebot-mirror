<div align="center">
  <img src="assets/ninebotmirror-icon.png" alt="NinebotMirror 图标" width="112" />
  <h1>NinebotMirror</h1>
  <p><strong>独立的九号仪表跨平台屏幕投屏 App（iOS / Android）：整屏镜像 + BLE 车辆凭证功能 + 自选 HUD 状态栏</strong></p>

  <p>
    <a href="https://github.com/caihm98/ninebot-mirror/actions/workflows/build-ios-mirror.yml">
      <img src="https://github.com/caihm98/ninebot-mirror/actions/workflows/build-ios-mirror.yml/badge.svg" alt="Build NinebotMirror iOS IPA" />
    </a>
    <img src="https://img.shields.io/badge/iOS-16.0%2B-10b981?style=flat-square" alt="iOS 16.0+" />
    <img src="https://img.shields.io/badge/Swift-SwiftUI-f05138?style=flat-square&logo=swift" alt="SwiftUI" />
    <img src="https://img.shields.io/badge/ReplayKit-Broadcast%20Upload-0ea5e9?style=flat-square" alt="ReplayKit Broadcast Upload" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-GPL--3.0-22c55e?style=flat-square" alt="License: GPL-3.0" />
    </a>
  </p>
</div>

## 这是什么

NinebotMirror 是一个**独立 iOS / Android App**（Bundle ID `com.zyfzsi.ninebotmirror`，独立凭证存储、独立 App 图标），把手机当前整块屏幕投到九号仪表。当前版本 **1.0.1**：

- iOS：`NinebotMirror` + 系统广播扩展 `NinebotMirror 投屏`（`PlugIns/NinebotMirrorBroadcast.appex`）
- Android：`NinebotMirror`（MediaProjection 前台服务 + 悬浮 HUD 合成）
- 支持目标车型：九号 5 寸（848×480）、九号 4.3 寸（480×272）、九号 7 寸（1024×600）及极核车型
- 推流协议沿用原项目：九号 5 寸 H.264/UDP、4.3 寸 JPEG/UDP、7 寸 KCP、极核 PXC/TCP

它不是 NinebotDash 的主题仪表 App，也不读取 NinebotDash 的凭证/SN；凭证在本 App 里单独填写、单独保存、单独验证。

Android 1.0.1 聚焦核心整屏镜像、BLE 凭证/附近蓝牙扫描、HUD 状态栏（1–3 个信息小组件）、方向切换、避让区、预览与高级设置；iOS 上的自动开屏/上电自动准备等凭证自动化功能在 Android 版中仍处于后续完善阶段。

## 核心功能

### 屏幕镜像

- iOS：ReplayKit Broadcast Upload Extension 捕获整块屏幕；Android：MediaProjection 前台服务捕获整块屏幕
- 目标 IP、车型、帧率、画面适配可配置
- 程序放在后台会继续运行（iOS 广播扩展 / 音频+BLE 保活；Android 前台服务）
- iOS 1.0.1 修复了 ReplayKit 方向附件读取：自动模式跟随设备横竖屏，手动横屏不再出现反向需要转手机的现象；Android 自动模式监听系统显示旋转
- 首页右上角齿轮进入设置；常用项留在「功能设置 / 帧率设置 / 蓝牙凭证功能」，「高级选项」收纳目标仪表、IP、旋转方向、自动化、动态帧率、日志等

### 独立蓝牙凭证

- 填写车辆 SN（或蓝牙广播名）+ 32/64 位十六进制密钥，保存到独立 Keychain
- 启动/回到首页自动扫描附近 BLE 广播，**九号 14 位序列号置顶**，其次 Ninebot 候选/NUS，再按 RSSI 排序
- 点「填入」把扫描到的 SN 或广播名放到输入框（只读广播，不连接设备）
- 凭证在线验证后才解锁凭证专属功能

### 凭证专属功能

| 功能 | 说明 |
| --- | --- |
| 准备镜像时自动开屏 | 白名单指令唤醒仪表投屏页 |
| 车辆上电自动准备镜像 | 检测到车辆上电后自动启动镜像桥接与保活 |
| 车辆下电/锁车自动结束镜像 | 车辆下电时取消镜像准备并结束广播 |
| 断连自动重连补开屏 | 非手动断开时定时重连，并补发开屏 |
| 车速自适应帧率 | 停车/低速与高速巡航切换不同 FPS |
| 凭证门锁 | 无有效凭证时结束镜像，广播扩展侧二次校验 |
| 严格 SN 绑定 | 防止连接到的车辆与保存的凭证串台 |
| 车型预设 | 双轮电动车 / 滑板车 GT3 遥测解析 |

### 避开原车右上角小组件

九号仪表的原生投屏页会叠加顶部状态栏和右上角小组件（速度/功率/电量）。新版在合成阶段默认避让：

- 九号 5 寸：避开顶部 `y=0..44` 与右上角 `x=642..844, y=44..260`
- 镜像画面使用左侧安全区（约 `634×428 @ (4,48)`）
- 原车小组件正下方的空区留给 HUD 状态栏，不再被手机画面占用
- 极核车型没有原生叠层，使用完整画布
- 设置里保留开关，可关闭避让恢复全画布镜像

### 小组件下方 HUD 状态栏（默认关闭）

HUD 不再压在手机画面顶部，而是放在原车小组件正下方：

- 九号 5 寸 HUD 区约 `194×212 @ (646,264)`
- 用户自选 **1–3 个**信息小组件，也可以只选 1 个；超过 3 个会提示
- 可选信息：真实车速、实时功率/动能回收、前后胎压、前后胎温、电量、剩余续航、档位、本次里程、骑行时长、电池电压、本程极速
- 选择顺序即从上到下排列顺序
- 支持极简 / 赛道 / 夜间风格、超速提醒、静止自动隐藏
- HUD 默认关闭；打开后仍需车辆蓝牙凭证在线、遥测有效才显示

### 投屏效果预览

首页「预览投屏效果（避让区 / 方向 / HUD）」：

- 按当前车型真实比例绘制仪表画布
- 标出原车顶部状态栏、右上角小组件、手机安全区和右下 HUD 区
- 模拟手机地图画面按「完整/铺满」「自动/横屏/竖屏」实时缩放、裁切、旋转
- 可预览当前选中的 1–3 个 HUD 信息小组件在窄栏中的可读性
- 预览中的方向、适配、避让修改会同步到实际镜像配置

### 独立设置页

进入「设置」后分为三个独立页面：

1. **蓝牙凭证功能**：凭证状态、自动开屏、上电自动准备、下电自动结束、断连重连、凭证门锁、严格 SN 绑定、车型预设
2. **帧率设置**：基础帧率、动态帧率、停车/低速帧率、巡航帧率、切换阈值
3. **功能设置**：目标仪表、IP、画面适配、避让、方向、旋转方向、HUD 风格/开关、显示哪些 HUD 信息小组件、预览入口

### 屏幕方向

- **自动**：跟随 ReplayKit 方向元数据
- **横屏**：竖屏源按设置旋转 90°
- **竖屏**：横屏源按设置旋转 90°
- 支持顺时针 / 逆时针方向选择，镜像中修改可实时生效

## 使用流程

1. 安装已签名的 `NinebotMirror` IPA（当前 CI 产物是**未签名 IPA**，需用 Sideloadly / AltStore / SideStore 等以自己 Apple ID 重签）。
2. 首页「车辆蓝牙凭证」保存 SN 和密钥；可用「附近蓝牙」扫描并填入九号序列号。
3. 点「连接车辆」验证凭证，确认显示凭证验证通过。
4. 点「准备屏幕镜像」。
5. 点「开始系统录屏」右侧的**系统录屏图标**，在系统广播列表里选择 **NinebotMirror 投屏** 并确认。也可以从控制中心长按录屏按钮启动。
6. 切换到地图 / 音乐等其他 App 使用；需要实车数据时到「设置 → 功能设置」打开 HUD 并选择 1–3 个信息小组件。
7. 结束：在系统界面停止录屏，或在 App 内点「停止并取消镜像」。

> 签名时需要同时签主 App 和 `PlugIns/NinebotMirrorBroadcast.appex`。签名工具若只签主 App，系统广播列表里不会出现「NinebotMirror 投屏」。

### Android 使用

1. 安装 `NinebotMirror-Android-1.0.1-build2.apk`。
2. 授予附近设备/蓝牙、通知权限；首页会自动扫描附近 BLE，点设备的「填入」可把九号序列号放到 SN 输入框。
3. 保存 SN + 32/64 位密钥，点「连接车辆」验证。
4. 手机先连上仪表热点（5 寸默认 `192.168.1.1`），点「开始屏幕镜像」并允许系统屏幕录制。
5. 需要 HUD 时点右上角设置，打开「显示 HUD 状态栏」并选择 1–3 个信息小组件；HUD 放在原车小组件正下方。
6. 安卓端的「高级选项」包含目标仪表、IP、手动旋转方向、静止隐藏 HUD 与运行日志。

## 后台运行说明

开始系统录屏后可以把 NinebotMirror 放后台并锁屏：

- ReplayKit 扩展接管抓屏和推流
- 主 App 使用静音后台音频 + BLE 后台模式保活，以维持 HUD、自动开屏、自动重连与动态帧率
- 建议不要从多任务上滑强制退出主 App
- 长时间低电量模式、内存压力、来电/其他音频抢占可能让主 App 被挂起；此时纯镜像通常继续，但 HUD 和自动功能会停止更新，回到 App 重新准备即可恢复

## 构建

仓库自带两个独立工作流：

- [`.github/workflows/build-ios-mirror.yml`](.github/workflows/build-ios-mirror.yml)
  - 产物：`NinebotMirror-unsigned-ipa` artifact，解压后为 `NinebotMirror-1.0.1-build2-unsigned.ipa`
- [`.github/workflows/build-android-mirror.yml`](.github/workflows/build-android-mirror.yml)
  - 产物：`NinebotMirror-android-apk` artifact，解压后为 `NinebotMirror-Android-1.0.1-build2.apk`
- 触发方式：推送到 `main`，或在 GitHub Actions 手动 `workflow_dispatch`

本地 macOS 也可以运行原有构建脚本（会同时构建 NinebotDash 与 NinebotMirror）：

```bash
bash Tools/build_unsigned_ipa.sh
```

源码中与独立投屏 App 相关的主要目录：

```text
StandaloneMirrorApp/         独立 App UI、凭证库、蓝牙扫描、设置页、预览页
BroadcastExtension/          ReplayKit 广播扩展与镜像合成/HUD 渲染
Sources/NinebotDashCore/     共享协议与核心（投屏、BLE、屏幕 Safe Area）
docs/SCREEN_MIRROR.md        屏幕镜像功能文档
```

## 已知限制

- 当前 CI 只产出未签名 IPA，安装需要自备签名工具/证书
- HUD 和凭证专属功能依赖车辆蓝牙凭证在线；纯整屏镜像不需要凭证
- 按 iOS 沙盒隔离，不读取 NinebotDash 的 Keychain 凭证；两个 App 的凭证需各自保存
- 九号车型的 HUD 区位于右上角原车小组件下方；关闭避让时 HUD 会叠在手机画面上
- 极核车型没有原车小组件避让区，HUD 使用右侧约 26% 宽度栏位
- 镜像期间 App 被系统回收后，BLE HUD / 自动化会因遥测过期失效

## 致谢与许可

NinebotMirror 基于 [zyfzsi/NinebotDash](https://github.com/zyfzsi/NinebotDash) 的投屏协议、BLE 凭证与仪表模型二次开发，遵循 **GPL-3.0** 许可。原始版权与许可信息见 `LICENSE`、`NOTICE` 及源文件头部。

本项目与九号公司（Ninebot）无官方关联；请仅在合法合规的车辆与场景中使用。
