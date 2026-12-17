# NinebotMirror：独立手机屏幕镜像到九号 / 极核仪表

## 这是什么

`NinebotMirror` 是一个**独立 iOS App**（不是 NinebotDash 里的页面）：

- App 名：`NinebotMirror`
- Bundle ID：`com.zyfzsi.ninebotmirror`
- 广播扩展：`NinebotMirrorBroadcast.appex`（`com.zyfzsi.ninebotmirror.broadcast`，系统里显示为 **NinebotMirror 投屏**）
- 独立凭证页：填写车辆 SN / 蓝牙广播名 + 32/64 位十六进制密钥，保存到本 App 自己的 Keychain（service `com.zyfzsi.ninebotmirror.ble`），与 NinebotDash 的凭证互不读取。
- 原 NinebotDash（虚拟仪表）保持原样；新增的独立 App 和扩展只做“整机屏幕镜像 + 凭证专属功能”。

整机屏幕镜像通过 ReplayKit Broadcast Upload Extension 采集 iPhone 当前整屏（地图、音乐、其他 App），缩放 / 裁切到目标仪表分辨率，复用原有 `NinebotStreamer`（H.264 / UDP 5012/5013、JPEG/UDP、KCP、PXC/TCP）送到仪表。

## 架构

```
┌───────────────────────────── iPhone ─────────────────────────────┐
│                                                                   │
│  NinebotMirror App（保持后台运行）                                 │
│   ├─ 独立凭证输入 → Keychain（独立 service）                        │
│   ├─ 车辆 BLE 凭证连接 + 只读遥测                                  │
│   ├─ 凭证专属自动化：自动开屏 / 上电自动准备 / 下电结束 / 断连重连   │
│   ├─ 车速自适应帧率、凭证门锁、SN 绑定校验                         │
│   ├─ 回环 HTTP 桥接 127.0.0.1:50125                                │
│   │    GET /api/mirror/state  → 配置 + 脱敏遥测（0.5s 刷新）        │
│   │    GET /api/mirror/report ← 扩展回报推流状态                    │
│   └─ 静音后台保活                                                   │
│                                                                   │
│  NinebotMirrorBroadcast.appex（ReplayKit 广播扩展）                │
│   ├─ CMSampleBuffer（整机画面）→ 方向校正 / 缩放 / 裁切              │
│   ├─ 实车 HUD（默认关闭，可在 App 内打开；仅凭证在线时叠加）         │
│   ├─ 凭证门锁二次校验（可选：无有效凭证拒绝启动 / 断连 8 秒结束）    │
│   └─ NinebotStreamer → 仪表                                       │
└───────────────────────────────────────────────────────────────────┘
```

- 桥接只监听 `127.0.0.1:50125`，不向局域网暴露凭证或遥测。
- 桥接不传输 SN、MAC、蓝牙密钥或原始凭证；只传显示/联动所需的脱敏数值。
- 凭证由 App 自己保存到 Keychain，实测连接后 `credentialVerified=true` 才会解锁凭证专属功能。

## 独立凭证与附近蓝牙扫描

NinebotDash 的凭证保存在它自己的 iOS Keychain 访问组里；NinebotMirror 使用独立 Bundle ID 和独立 Keychain service，按 iOS 沙盒规则不会读取 NinebotDash 的 SN/密钥。两边凭证需要各自保存；手动把 NinebotDash 里的 SN 抄过来也可以。

为了减少手填 SN 的麻烦，NinebotMirror 启动/回到首页时会自动扫描附近蓝牙广播（也可点「重新扫描」，15 秒后自动停止）：

- 排序：**14 位九号序列号广播名置顶** → 其他 Ninebot 候选（厂商数据 / NUS 服务）→ 普通设备 → 按信号 RSSI 强弱；
- 每行显示广播名、RSSI、Ninebot/NUS 标记；若广播数据里带可打印 SN 字节也会显示 `SN: ...`；
- 点「填入」把该设备的 SN 或广播名放入上方输入框（同时停止扫描），之后仍需填写 32/64 位十六进制密钥并保存；
- 只读取广播名称/厂商数据，不连接设备、不发送配对或控制帧。

## 数据显示 HUD（默认关闭）

用户明确要求数据显示**默认关闭**：

- `MirrorHUDConfig.showHUD` 默认 `false`；独立 App 的 `hudEnabled` 也默认 `false`。
- 在 App 的「镜像设置 → 数据显示 HUD（默认关闭）」里单独打开开关后才会叠加。
- 打开后也只有车辆蓝牙凭证处于已连接、已验证、遥测新鲜时才显示。
- HUD 内容：速度、档位、电量、功率/动能回收、续航、原厂胎压/胎温（可选）、本次里程/时长/极速（可选）、超速提醒；支持极简 / 赛道 / 夜间三种风格和静止自动隐藏。

## 屏幕方向（横屏 / 竖屏切换）

- **自动（默认）**：使用 ReplayKit 的 `RPVideoSampleOrientationKey` 方向元数据。横握手机（或 App 横屏）时输出横屏画面；竖屏时画面居中显示、左右留黑边。
- **横屏**：若源画面是竖屏，则按“横竖屏旋转方向”旋转 90°（默认顺时针），再按完整/铺满模式缩放到仪表横屏画布。
- **竖屏**：若源画面是横屏，则按所选方向旋转 90°，在横屏仪表上显示为居中的竖屏画面（左右留黑边）。
- 方向切换可在首页镜像卡片的分段控件中直接操作，也可在设置页修改；镜像进行中修改会实时生效。
- 旋转只作用于手机镜像画面；实车 HUD 仍按仪表横向坐标绘制并保持正向可读。

## 避开仪表原生状态栏与右上角小组件

NinebotDash 原生仪表投屏页面在九号车型上带有固件叠层：顶部状态栏 + 右上角原车小组件（显示速度/功率/电量）。NinebotMirror 默认在合成阶段避让：

- 九号 5 寸（848×480）：避开顶部 `y=0..44` 与右上角小组件 `x=642..844, y=44..260`；镜像画面和 HUD 只使用左侧最大安全矩形（含 4px 边距后约 `634×428`，位于 `x=4..638, y=48..476`），安全区外保持黑色，原生小组件正常显示。
- 九号 4.3 寸 / 7 寸使用对应的 `DashScreenProfile` 内的 `topInset` 与 `floatingKeepout` 计算同样的最大安全矩形；极核车型没有该叠层，仍使用完整画布。
- 宽高比按安全矩形计算：完整模式会在安全区内再留黑边；铺满模式只裁切安全区内的内容，右侧原生小组件区域和顶部状态栏不会被镜像内容或 HUD 覆盖。
- 设置页可关闭「避开仪表原生状态栏和右上角小组件」，关闭后恢复全画布镜像（HUD 也会铺到整个画布，可能与小组件重叠）。

## 投屏效果预览模式

首页镜像卡片新增「预览投屏效果（避让区 / 方向 / HUD）」：

- 按当前仪表型号（例如九号 5 寸 848×480）绘制真实比例画布；
- 用虚线框标出原车状态栏和右上角原车小组件（速度/功率/电量），并标出实际安全区（例如 5 寸约 `634×428 @ (4,48)`）；
- 在安全区内模拟一张手机地图画面，按「完整/铺满」与「自动/横屏/竖屏」实时缩放、裁切、旋转；可直观看到黑边位置；
- 可打开「显示 HUD 预览（模拟数据）」查看 HUD 在安全区内的位置；HUD 预览只用于看布局，实际数值仍需车辆蓝牙凭证在线；
- 预览里的方向、适配和避让开关会同步到实际镜像配置，关闭预览即可直接开始投屏。

## 蓝牙凭证专属功能（不止数据显示）

未保存凭证或未连接车辆时，纯整屏镜像仍可使用；以下功能在凭证验证通过后才生效，并在 App 内单独列出：

| 功能 | 说明 |
| --- | --- |
| 准备镜像时自动开屏 | 复用原白名单 `0x23:0x71` 唤醒仪表投屏页；凭证连接后也可随时重发 |
| 车辆上电自动准备镜像 | BLE 检测到车辆由下电→上电时，自动启动镜像桥接、后台保活、目标 IP 对齐和开屏（系统录屏仍需用户确认开始） |
| 车辆下电/锁车自动结束镜像 | BLE 检测到车辆下电/锁车时，取消准备并让系统广播结束 |
| 断连自动重连并补开屏 | 凭证会话断开且不是用户手动断开时，每 5 秒尝试重连；镜像准备中若仪表退出投屏页，自动补发开屏 |
| 车速自适应帧率 | 用实车 BLE 速度（非 GPS）切换停车/低速帧率与高速巡航帧率，降低静止流量、提升骑行时地图流畅度；实时重建编码器 |
| 凭证门锁 | 开启后，未验证车辆蓝牙凭证时拒绝开始镜像；广播扩展侧再次校验，凭证断连超过 8 秒结束镜像 |
| 严格 SN 绑定（防串台） | 要求连上的车辆 SN 与已保存凭证 SN 一致；不一致时凭证专属功能锁定 |
| 实车 HUD 叠加 | 默认关闭；打开后显示实车数据/胎压/行程/超速提醒 |

自动化/门锁类开关默认值：自动开屏 ON、断连自动重连 ON；上电自动准备、下电自动结束、动态帧率、凭证门锁默认 OFF；HUD 默认 OFF。

## 使用步骤

1. 在首页「车辆蓝牙凭证」填写你的车辆 SN / 蓝牙广播名和 32/64 位十六进制密钥，点「保存凭证」。
2. 点「连接车辆」验证凭证并读取实车数据；连接成功后「凭证验证通过」。
3. 点「准备屏幕镜像」。App 会启动镜像桥接与后台保活；如已开启自动开屏，会通过 BLE 唤醒仪表投屏页。
4. 点「开始系统录屏」（`RPSystemBroadcastPickerView`），在系统广播列表里选择 **NinebotMirror 投屏** 并确认；也可以从控制中心长按录屏按钮启动。
5. 切换到地图 / 音乐等其他 App 使用；需要实车数据叠加时再在设置中打开 HUD。
6. 结束：在系统界面停止录屏，或在 App 内点「停止并取消镜像」。

## 构建（macOS / Xcode 16+）

```bash
bash Tools/build_unsigned_ipa.sh
```

会构建原 NinebotDash 和新的 NinebotMirror；脚本打包独立版并输出：

- `dist/NinebotMirror-1.0.0-build1-unsigned.ipa`

GitHub Actions 工作流会同时打包并上传 NinebotDash 与 NinebotMirror 两个 IPA。

工程内已包含两个共享 scheme：`NinebotDash` 与 `NinebotMirror`。`NinebotMirror` scheme 会自动构建并嵌入 `NinebotMirrorBroadcast.appex`。

手动构建：

```bash
python3 Tools/generate_xcodeproj.py
xcodebuild -project NinebotDash.xcodeproj -scheme NinebotMirror \
  -configuration Release -sdk iphoneos \
  -destination "generic/platform=iOS" -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

签名 / 侧载：

- 主 App 与扩展 Bundle ID 分别为 `com.zyfzsi.ninebotmirror` 与 `com.zyfzsi.ninebotmirror.broadcast`；
- 扩展必须保持 `<主 Bundle ID>.broadcast` 前缀，Sideloadly / AltStore / Xcode 需同时签主 App 和 `PlugIns/NinebotMirrorBroadcast.appex`；
- 扩展的 Info.plist 已配置 `com.apple.broadcast-services-upload` 和 `RPBroadcastProcessModeSampleBuffer`，无需 App Group；
- 不需要读取 NinebotDash 的凭证或数据。

## 已知限制

- iOS 要求用户在系统界面确认开始整机录屏；App 负责准备、凭证联动和开屏。
- 镜像期间请保持 NinebotMirror 在后台运行（音频 + BLE 后台模式）；App 被系统回收后，纯镜像可继续，BLE HUD / 自动化会因遥测过期失效。
- 广播开始后目标 IP / 仪表型号固定；准备期间修改会取消当前镜像，需要重新准备。
- 只推送视频画面，不采集/转发系统音频；DRM 保护内容会被系统采集为黑屏。
- 只读边界不变：蓝牙只发送认证帧、只读遥测和白名单 `0x23:0x71` 开屏，不发送改车、锁车或动力控制指令。
