// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import Darwin

#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

// MARK: - Update check (information only; no in-app download)

private struct MirrorGitHubRelease: Decodable {
    let tag_name: String
    let html_url: String
    let body: String?
}

extension MirrorAppController {
    static let currentMarketingVersion = "1.1.1"

    private func normalizedVersion(_ raw: String) -> [Int] {
        raw.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            .split(separator: ".")
            .map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
    }

    private func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = normalizedVersion(candidate)
        let b = normalizedVersion(current)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    func checkForUpdates() {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        updateCheckMessage = "正在检查更新…"
        guard let url = URL(string: "https://api.github.com/repos/caihm98/ninebot-mirror/releases/latest") else {
            isCheckingUpdate = false
            updateCheckMessage = "检查更新失败"
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("NinebotMirror", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isCheckingUpdate = false
                guard error == nil, let data,
                      let release = try? JSONDecoder().decode(MirrorGitHubRelease.self, from: data) else {
                    self.updateCheckMessage = "检查更新失败，请检查网络后重试。"
                    return
                }
                let latest = release.tag_name
                if self.isVersion(latest, newerThan: Self.currentMarketingVersion) {
                    let summary = (release.body ?? "")
                        .split(separator: "\n")
                        .prefix(4)
                        .joined(separator: "\n")
                    self.updateCheckMessage = "发现新版本 \(latest)（当前 \(Self.currentMarketingVersion)）\n\(summary.isEmpty ? "请前往 GitHub Releases 查看更新说明。" : summary)"
                } else {
                    self.updateCheckMessage = "已是最新版本（\(Self.currentMarketingVersion)）。"
                }
            }
        }.resume()
    }
}

// MARK: - Connection diagnostics

struct MirrorDiagnosticItem: Identifiable {
    let id = UUID()
    let title: String
    let ok: Bool
    let detail: String
}

private func mirrorLocalWiFiIPv4() -> String? {
    var address: String?
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
    defer { freeifaddrs(ifaddr) }
    var ptr: UnsafeMutablePointer<ifaddrs>? = first
    while let current = ptr {
        defer { ptr = current.pointee.ifa_next }
        let interface = current.pointee
        guard let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
        let name = String(cString: interface.ifa_name)
        guard name.hasPrefix("en") else { continue }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let len = socklen_t(addr.pointee.sa_len)
        if getnameinfo(addr, len, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
            let ip = String(cString: host)
            if !ip.hasPrefix("169.254.") && ip != "0.0.0.0" {
                address = ip
                break
            }
        }
    }
    return address
}

private func mirrorSameSubnet24(_ a: String, _ b: String) -> Bool {
    let x = a.split(separator: ".").compactMap { Int($0) }
    let y = b.split(separator: ".").compactMap { Int($0) }
    guard x.count == 4, y.count == 4 else { return false }
    return x[0] == y[0] && x[1] == y[1] && x[2] == y[2]
}

extension MirrorAppController {
    func diagnosticItems() -> [MirrorDiagnosticItem] {
        var items: [MirrorDiagnosticItem] = []
        let saved = credentialConfigured
        items.append(MirrorDiagnosticItem(
            title: "蓝牙凭证",
            ok: saved,
            detail: saved ? "已保存，可在需要时连接车辆" : "尚未保存；纯投屏不受影响"
        ))
        let bleOK = mirrorCredentialGateActive
        let status: String
        if case .connected(let sn, _) = bleState {
            status = "已连接车辆 \(sn)"
        } else {
            status = bleState.statusText
        }
        items.append(MirrorDiagnosticItem(
            title: "车辆蓝牙",
            ok: bleOK,
            detail: bleOK ? status : "\(status)；HUD 与凭证专属功能需要连接并验证"
        ))
        let target = targetIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if let local = mirrorLocalWiFiIPv4() {
            let same = mirrorSameSubnet24(local, target)
            items.append(MirrorDiagnosticItem(
                title: "手机与仪表网络",
                ok: same,
                detail: same
                    ? "手机无线 IP \(local)，与仪表 \(target) 在同一网段"
                    : "手机无线 IP \(local)，仪表 \(target)；请确认手机已连接仪表热点"
            ))
        } else {
            items.append(MirrorDiagnosticItem(
                title: "手机与仪表网络",
                ok: false,
                detail: "没有检测到 Wi-Fi 地址；请先连接仪表热点（Wi-Fi 设置）"
            ))
        }
        items.append(MirrorDiagnosticItem(
            title: "投屏连接",
            ok: mirrorBroadcastActive || isMirrorPrepared,
            detail: mirrorBroadcastActive
                ? "系统广播进行中：\(mirrorBroadcastStatusText)"
                : (isMirrorPrepared ? "已准备，等待在系统录屏列表选择「NinebotMirror 投屏」" : "尚未准备；点首页「准备屏幕镜像」")
        ))
        let hudOK = hudEnabled && (hudDemoMode || mirrorCredentialGateActive)
        let hudDetail: String
        if !hudEnabled {
            hudDetail = "HUD 已关闭（默认）"
        } else if hudDemoMode {
            hudDetail = "HUD 演示模式已开启，使用模拟数据"
        } else if mirrorCredentialGateActive {
            hudDetail = hudAutoHideIdle ? "已开启；静止时会自动隐藏" : "已开启；车辆蓝牙在线，应正常显示"
        } else {
            hudDetail = "已开启，但车辆蓝牙凭证未在线"
        }
        items.append(MirrorDiagnosticItem(title: "HUD 状态栏", ok: hudOK, detail: hudDetail))
        return items
    }
}

struct MirrorDiagnosticsView: View {
    @ObservedObject var controller: MirrorAppController
    @State private var items: [MirrorDiagnosticItem] = []
    @State private var lastRun = Date()

    var body: some View {
        Form {
            Section {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: item.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(item.ok ? MirrorTheme.green : MirrorTheme.amber)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MirrorTheme.textPrimary)
                            Text(item.detail)
                                .font(.caption)
                                .foregroundStyle(MirrorTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .listRowBackground(MirrorTheme.surface)
                }
            } header: {
                Text("连接检查")
            } footer: {
                Text("检查时间：\(lastRun.formatted(date: .omitted, time: .shortened))。这是本地自检，不会修改车辆设置。")
            }

            Section("排查顺序") {
                Text("1. 车辆保持上电并靠近车头；2. 手机连接仪表 Wi-Fi 热点；3. 蓝牙凭证已保存并点击「连接车辆」；4. 回到首页点「准备屏幕镜像」；5. 从系统录屏按钮选择 NinebotMirror 投屏。")
                    .font(.caption)
                    .foregroundStyle(MirrorTheme.textSecondary)
                Button {
                    run()
                } label: {
                    Label("重新检查", systemImage: "arrow.clockwise")
                        .foregroundStyle(MirrorTheme.accentText)
                }
            }
            .listRowBackground(MirrorTheme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(MirrorTheme.bg.ignoresSafeArea())
        .tint(MirrorTheme.accent)
        .navigationTitle("连接检查")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { run() }
    }

    private func run() {
        items = controller.diagnosticItems()
        lastRun = Date()
    }
}
#endif
