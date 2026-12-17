# 没有 Mac 时用 GitHub Actions 生成 NinebotMirror IPA

## 先看结论

Xcode 只有 macOS 版本。Windows 本机要直接产出 IPA，需要 macOS 环境（本地 macOS 虚拟机或远程 Mac）。最省事、免费且可重复的方式是 **GitHub Actions 的 `macos-15` runner**：

- 公开仓库：标准 runner 免费；
- 私有仓库：使用账户包含的 Actions 分钟数，macOS runner 的计费倍率高于 Linux；
- 本仓库已带只构建 iOS 的工作流：`.github/workflows/build-ios-mirror.yml`。

其他方式仍然需要 macOS，只是换一种付费/托管形式：

- [Codemagic](https://codemagic.io/)：有免费额度，适合从 Git 仓库构建；签名/团队配置对纯未签名包略繁琐。
- [MacinCloud](https://www.macincloud.com/)：按小时/按天租真实远程 Mac（其对比页标注 Pay-As-You-Go 约 $1/小时、$4/天）。
- [Revyl](https://revyl.com/compare/run-macos-in-browser/)：浏览器里的远程 Mac，有试用/付费方案。
- AWS EC2 Mac、MacStadium：按小时/月租实体 Mac，成本更高。
- 一些 Windows 端“iOS 构建器”（如 `ios-builder`）实际仍是把你的仓库交给 GitHub Actions 构建，等于换了一层工具壳。

结论：**直接用 GitHub Actions**。

## 准备

源码目录已在本机：

```text
C:\Users\Administrator\Documents\deepseek-harness\default-workspace\NinebotDash-src
```

当前本地 Git 状态：

- 分支：`main`
- `origin` 指向原上游 `https://github.com/zyfzsi/NinebotDash.git`（你对该仓库没有写权限，推送前需要改指向自己的仓库或 fork）
- 修改尚未提交（当前共 15 个改动/新增文件或目录，已包含独立 App、扩展和方案）
- 已有 `.gitignore` 会忽略 `build/`、`dist/`、`Payload/`、`*.ipa`，不会把构建产物推到仓库

## 方式 A：GitHub CLI（推荐）

### 1. 安装 GitHub CLI

```powershell
winget install --id GitHub.cli --exact --source winget
```

安装后重新打开一个 PowerShell 窗口，确认：

```powershell
gh --version
```

### 2. 登录 GitHub

```powershell
gh auth login
```

按提示选择：

1. `GitHub.com`
2. `HTTPS`
3. `Authenticate Git with your GitHub credentials?` → `Yes`
4. `Login with a web browser`
5. 浏览器打开提示的网址，输入终端里显示的 8 位设备码，授权

确认登录成功：

```powershell
gh auth status
```

### 3. 提交并推送（可让助手代做，也可以自己运行）

如果希望我继续操作，登录完成后直接回复 **“已登录”**。我会执行以下步骤并把 IPA 下载回本机。

手动执行版本：

```powershell
cd C:\Users\Administrator\Documents\deepseek-harness\default-workspace\NinebotDash-src

git config user.name "你的GitHub用户名"
git config user.email "你的GitHub noreply邮箱"

# 当前 origin 是上游，先保留为 upstream
git remote rename origin upstream
git add -A
git commit -m "Add standalone NinebotMirror with ReplayKit screen mirroring"

# 创建你自己的公开仓库并推送 main；名字可改
gh repo create ninebot-mirror --public --source . --remote origin --push
```

> 如果 `git remote rename origin upstream` 报 origin 不存在，跳过这一行即可。  
> 如果 `gh repo create` 提示已存在，换一个仓库名（例如 `ninebot-mirror-ipa`）。  
> 仓库设为 public 最省事；private 也可以，但会消耗私有仓库 Actions 分钟数。

### 4. 等待构建

推送后工作流 `Build NinebotMirror iOS IPA (iOS only)` 会自动运行：

```powershell
gh run list --workflow "Build NinebotMirror iOS IPA (iOS only)" --limit 5
```

找到最新一次运行，查看并等待结束：

```powershell
gh run watch <RUN_ID> --exit-status
```

也可以打开 GitHub 仓库网页 → **Actions** → 左侧 **Build NinebotMirror iOS IPA (iOS only)** → 最新一次运行。

成功时日志末尾会看到：

```text
Built: dist/NinebotMirror-1.0.0-build1-unsigned.ipa
```

### 5. 下载 IPA

在 GitHub 网页：

1. 打开仓库
2. 点 **Actions**
3. 点最新一次成功的 `Build NinebotMirror iOS IPA (iOS only)`
4. 页面底部 **Artifacts** → 点击 `NinebotMirror-unsigned-ipa` 下载 zip
5. 解压后得到 `NinebotMirror-1.0.0-build1-unsigned.ipa`

或者用 CLI：

```powershell
mkdir C:\Users\Administrator\Desktop\NinebotMirror-ipa -Force
gh run download <RUN_ID> -n NinebotMirror-unsigned-ipa -D C:\Users\Administrator\Desktop\NinebotMirror-ipa
```

## 方式 B：GitHub 网页 + 普通 Git（不用 gh）

1. 浏览器打开 GitHub，注册/登录。
2. 新建空仓库（不要勾选 README / .gitignore / license），例如 `ninebot-mirror`。
3. 在本机运行：

```powershell
cd C:\Users\Administrator\Documents\deepseek-harness\default-workspace\NinebotDash-src

git config user.name "你的GitHub用户名"
git config user.email "你的GitHub noreply邮箱"
git remote rename origin upstream
git add -A
git commit -m "Add standalone NinebotMirror with ReplayKit screen mirroring"
git remote add origin https://github.com/<你的用户名>/ninebot-mirror.git
git push -u origin main
```

Windows 的 Git Credential Manager 会弹出浏览器让你登录 GitHub；登录后完成推送。

推送后进入 GitHub 仓库的 **Actions** 页面，等 `Build NinebotMirror iOS IPA (iOS only)` 成功，再按上面的方式下载 Artifact。

## 常见问题

- **Actions 没有自动运行**：确认推送到的是 `main` 分支；也可以进 Actions 页面手动点 `Run workflow`。
- **找不到 `NinebotMirror-unsigned-ipa` 产物**：确认运行的是 `.github/workflows/build-ios-mirror.yml`，不是 Android 工作流。
- **Workflow 失败**：点开失败步骤，保留 `xcodebuild.log` 的前几条 `error:`；把日志贴回来即可继续修。
- **push 被拒**：确认 `git remote -v` 的 origin 指向你自己的仓库，而不是 `zyfzsi/NinebotDash`。
- **`git commit` 提示身份未配置**：执行上面的 `git config user.name/email`。
- **仓库太大**：源码约 26 MB（主要是主题素材）；如遇限制，仍应推送源码，不要推送 `build/`、`dist/`、`*.ipa`。
