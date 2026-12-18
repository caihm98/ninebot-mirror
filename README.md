<div align="center">
  <img src="assets/ninebotmirror-icon.png" alt="NinebotMirror 图标" width="112" />
  <h1>NinebotMirror</h1>
  <p><strong>把手机屏幕投到九号仪表的独立 App（iOS / Android）</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Version-1.1.1-0ea5e9?style=flat-square" alt="Version 1.1.1" />
    <img src="https://img.shields.io/badge/Platform-iOS%20%7C%20Android-10b981?style=flat-square" alt="iOS and Android" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-GPL--3.0-22c55e?style=flat-square" alt="License: GPL-3.0" />
    </a>
  </p>
</div>

<p align="center">
  <a href="https://github.com/caihm98/ninebot-mirror/releases/download/v1.1.1/NinebotMirror-1.1.1-build4-unsigned.ipa">
    <img src="https://img.shields.io/badge/%E4%B8%8B%E8%BD%BD-iOS%20IPA%201.1.1%20%28%E6%9C%AA%E7%AD%BE%E5%90%8D%29-0ea5e9?style=for-the-badge&logo=apple&logoColor=white" alt="下载 iOS IPA 1.1.1（未签名）" />
  </a>
  &nbsp;
  <a href="https://github.com/caihm98/ninebot-mirror/releases/download/v1.1.1/NinebotMirror-Android-1.1.1-build4.apk">
    <img src="https://img.shields.io/badge/%E4%B8%8B%E8%BD%BD-Android%20APK%201.1.1-3ddc84?style=for-the-badge&logo=android&logoColor=white" alt="下载 Android APK 1.1.1" />
  </a>
</p>

## 📥 下载最新版 1.1.1

| 平台 | 安装包 | 说明 |
| --- | --- | --- |
| iOS（build 4） | [下载 IPA](https://github.com/caihm98/ninebot-mirror/releases/download/v1.1.1/NinebotMirror-1.1.1-build4-unsigned.ipa) · [SHA-256](https://github.com/caihm98/ninebot-mirror/releases/download/v1.1.1/NinebotMirror-1.1.1-build4-unsigned.ipa.sha256) | 未签名 IPA，需要用 Sideloadly / AltStore 等自签安装 |
| Android（build 4） | [下载 APK](https://github.com/caihm98/ninebot-mirror/releases/download/v1.1.1/NinebotMirror-Android-1.1.1-build4.apk) · [SHA-256](https://github.com/caihm98/ninebot-mirror/releases/download/v1.1.1/NinebotMirror-Android-1.1.1-build4.apk.sha256) | 可直接安装的 APK |
| 全部版本 | [GitHub Releases](https://github.com/caihm98/ninebot-mirror/releases) | 发布记录与历史版本 |

> **简短声明**
> NinebotMirror 是非官方开源投屏工具，与九号公司无任何关联。纯整屏镜像不需要蓝牙凭证，不读取车辆数据，也不向车辆发送指令；BLE 凭证功能是可选的附加功能，仅用于读取车辆状态和唤醒仪表投屏页。请勿用于解除限速、改动动力或控制器参数、刷写固件、绕过安全保护、商业分发，或任何违法违规及违反九号用户协议的行为。软件按“原样”提供，不附带担保，使用产生的车辆损坏、人身伤害、法律纠纷等后果由使用者承担；GPL-3.0 许可不包含专利授权。如不同意，请立即停止使用。

## 这是什么

NinebotMirror 是一个独立的手机投屏 App，可以把手机当前画面投到九号或极核仪表的屏幕上。它和 NinebotDash 是两个独立软件，凭证各自保存。当前版本为 **1.1.1**，提供 iOS 和 Android 版。

> **测试阶段说明**
> 当前版本还在测试阶段，可能会遇到一些 BUG。收到反馈后我会及时修复，感谢理解与支持。

> **1.1.1 修复**
> 修复竖屏转横屏时画面已经横过来、却又被自动方向再次旋转导致倒着显示的问题。横屏原始帧不再重复旋转；竖屏帧仍按方向信息正常转为横屏。

## 主要功能

- **整屏投屏**：把手机正在显示的导航、音乐或其他页面直接投到仪表。
- **避开原车小组件**：自动让开顶部状态栏和右上角的速度/功率/电量区域，投屏画面放在左边，不会挡住原车信息。
- **自选状态栏**：原车小组件下方空出来的位置，可以放 1–3 个常用信息，也可以只放一个。可选真实车速、功率、胎压、胎温、电量、续航、档位、里程等，默认关闭。
- **蓝牙凭证（可选）**：不保存凭证也能使用纯投屏；保存后可以查看车辆数据、自动开屏、断线重连等。支持扫描附近蓝牙，九号序列号会排在最上面。
- **横竖屏切换与手动校正**：支持自动、横屏、竖屏，还可以手动旋转 90°/180°、一键重置画面和锁定当前方向。
- **HUD 演示模式**：打开后不用连接车辆，直接用随时间变化的模拟车速、功率、电量等数据展示 HUD，适合测试布局和录制宣传视频。
- **多车辆档案**：可以保存多辆车的凭证，每辆单独加密保存，点一下切换。
- **画面微调**：缩放、左右/上下偏移都可以调整，适配不同手机和导航界面。
- **连接检查与更新**：App 内可以检查蓝牙、网络、投屏和 HUD 状态；可以检查 GitHub 是否有新版本（只提示，不在 App 内下载）。
- **中文 / English**：界面跟随系统语言，自动显示中文或英文。
- **更简单的首页**：设置按钮在首页右上角。常用功能留在外面，不常用的高级选项收在设置里。

## 支持设备

- 九号 5 寸、4.3 寸、7 寸仪表，以及极核车型
- iOS 16 及以上；Android 8 及以上
- 安装包见 [GitHub Releases v1.1.1](https://github.com/caihm98/ninebot-mirror/releases/tag/v1.1.1)：iOS 为未签名 IPA，Android 为可直接安装的 APK

> iOS 与 Android 1.1.1 都提供整屏投屏、蓝牙凭证、HUD、方向切换、手动旋转与微调、HUD 演示模式、多车辆档案、连接检查、检查更新及中文/英文界面。Android 的自动开屏、上电自动准备等 BLE 自动化功能会在后续版本补齐。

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

1. 安装 `NinebotMirror-Android-1.1.1-build4.apk`。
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
  - 产物：`NinebotMirror-unsigned-ipa` artifact，解压后为 `NinebotMirror-1.1.1-build4-unsigned.ipa`
- [`.github/workflows/build-android-mirror.yml`](.github/workflows/build-android-mirror.yml)
  - 产物：`NinebotMirror-android-apk` artifact，解压后为 `NinebotMirror-Android-1.1.1-build4.apk`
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
