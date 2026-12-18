// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

import CoreMedia
import Foundation
import ReplayKit

/// ReplayKit Broadcast Upload Extension entry point.
///
/// ReplayKit delivers the *entire* iPhone display here (not just this app), so this handler can
/// downscale/letterbox the screen to the selected Ninebot/ZEEHO dashboard resolution, composite the
/// BLE-credential-gated HUD, and feed frames into `NinebotStreamer` (H.264 / UDP / KCP / PXC).
///
/// The host app stays alive in the background, exposes a loopback-only JSON bridge carrying the
/// session config + sanitized BLE telemetry, and receives health reports from this extension.
final class SampleHandler: RPBroadcastSampleHandler {
    private let streamer = NinebotStreamer()
    private let compositor = MirrorFrameCompositor()
    private let stateQueue = DispatchQueue(label: "NinebotMirror.bridge", qos: .userInitiated)
    private let frameQueue = DispatchQueue(label: "NinebotMirror.frames", qos: .userInitiated)
    private let lock = NSLock()

    // Protected by `lock`.
    private var started = false
    private var finished = false
    private var activeConfig: MirrorStreamConfig?
    private var activeTelemetry = MirrorTelemetryPayload()
    private var activeFPS = 15
    private var pendingBuffer: CMSampleBuffer?
    private var workerScheduled = false
    private var lastAcceptedFrameUptime: TimeInterval = 0

    // Confined to `stateQueue`.
    private var pollTimer: DispatchSourceTimer?
    private var pollInFlight = false
    private var reportInFlight = false
    private var lastStatusReportUptime: TimeInterval = 0
    private var credentialLostSince: TimeInterval?

    deinit {
        pollTimer?.cancel()
        streamer.stop()
    }

    // MARK: - Broadcast lifecycle

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        stateQueue.async { [weak self] in
            guard let self else { return }
            self.lock.withLock { self.finished = false }
            self.startPolling()
            self.stateQueue.asyncAfter(deadline: .now() + 5.0) { [weak self] in
                guard let self else { return }
                let isReady = self.lock.withLock { self.started || self.finished }
                if !isReady {
                    self.finishMirror(with: "未能连接到 NinebotMirror。请先在 App 中点击「准备屏幕镜像」，并保持 NinebotMirror 在后台运行。")
                }
            }
        }
    }

    override func broadcastFinished() {
        stateQueue.sync {
            guard !self.lock.withLock({ self.finished }) else { return }
            self.lock.withLock { self.finished = true }
            self.pollTimer?.cancel()
            self.pollTimer = nil
            self.streamer.stop()
            self.reportStatus(
                broadcasting: false,
                connected: false,
                status: "系统广播已结束",
                frames: 0,
                fps: 0,
                kbps: 0,
                error: nil,
                blocking: true
            )
        }
    }

    override func broadcastPaused() {
        // Keep the Ninebot UDP heartbeat alive while ReplayKit pauses frame delivery.
    }

    override func broadcastResumed() {
        stateQueue.async { [weak self] in
            self?.pollBridge()
        }
    }

    // MARK: - Video frames

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        let accepted: Bool = lock.withLock {
            guard started, !finished, activeConfig != nil else { return false }
            if workerScheduled {
                // Latest-frame-wins: never let ReplayKit buffers pile up behind a slow encode.
                pendingBuffer = sampleBuffer
                return false
            }
            workerScheduled = true
            pendingBuffer = sampleBuffer
            return true
        }
        guard accepted else { return }

        frameQueue.async { [weak self] in
            self?.drainFrames()
        }
    }

    private func drainFrames() {
        while true {
            let next: CMSampleBuffer? = lock.withLock {
                guard started, !finished, activeConfig != nil, let buffer = pendingBuffer else {
                    pendingBuffer = nil
                    workerScheduled = false
                    return nil
                }
                pendingBuffer = nil
                return buffer
            }
            guard let next else { return }
            autoreleasepool {
                self.processFrame(next)
            }
        }
    }

    private func processFrame(_ sampleBuffer: CMSampleBuffer) {
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let snapshot: (config: MirrorStreamConfig, telemetry: MirrorTelemetryPayload, minInterval: TimeInterval)? = lock.withLock {
            guard started, !finished, let config = activeConfig else { return nil }
            let fps = max(8, min(config.model.maxFps, activeFPS))
            return (config, activeTelemetry, 0.82 / Double(fps))
        }
        guard let snapshot else { return }

        let last = lock.withLock { lastAcceptedFrameUptime }
        guard nowUptime - last >= snapshot.minInterval else { return }
        lock.withLock { lastAcceptedFrameUptime = nowUptime }

        let now = Date().timeIntervalSince1970
        guard let pixelBuffer = compositor.makePixelBuffer(
            from: sampleBuffer,
            config: snapshot.config,
            telemetry: snapshot.telemetry,
            now: now
        ) else {
            return
        }
        streamer.submitFrame(pixelBuffer)
    }

    // MARK: - Loopback bridge polling

    private func startPolling() {
        pollTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: stateQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(450), leeway: .milliseconds(80))
        timer.setEventHandler { [weak self] in
            self?.pollBridge()
        }
        pollTimer = timer
        timer.resume()
    }

    private func pollBridge() {
        guard !pollInFlight, !lock.withLock({ finished }) else { return }
        pollInFlight = true

        var request = URLRequest(url: bridgeURL(path: MirrorBridge.statePath))
        request.httpMethod = "GET"
        request.timeoutInterval = 0.8
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(MirrorBridge.headerValue, forHTTPHeaderField: MirrorBridge.headerName)

        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let self else { return }
            let state: MirrorBridgeState? = {
                guard let data else { return nil }
                return try? JSONDecoder().decode(MirrorBridgeState.self, from: data)
            }()
            self.stateQueue.async {
                self.pollInFlight = false
                guard let state else { return }
                self.apply(state: state)
            }
        }.resume()
    }

    private func apply(state: MirrorBridgeState) {
        guard !lock.withLock({ finished }) else { return }
        let now = Date().timeIntervalSince1970

        guard !state.stopRequested, state.config.isArmed(at: now) else {
            finishMirror(with: "屏幕镜像已在 NinebotMirror 中结束。")
            return
        }

        let wasStarted = lock.withLock { started }
        if !wasStarted {
            beginStreaming(with: state.config, telemetry: state.telemetry)
            return
        }

        // Network identity is fixed for a broadcast session. HUD/fit/FPS/gates can change live.
        let current: MirrorStreamConfig? = lock.withLock { activeConfig }
        guard let current else { return }
        let requestedIP = state.config.targetIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if state.config.model != current.model || (!requestedIP.isEmpty && requestedIP != current.targetIP) {
            finishMirror(with: "仪表机型或目标 IP 已改变，请回到 NinebotMirror 重新准备屏幕镜像。")
            return
        }

        if state.config.requireCredentialForMirror {
            if state.telemetry.credentialGateActive(at: now) {
                credentialLostSince = nil
            } else if now - state.updatedAt < 2.0 {
                if credentialLostSince == nil {
                    credentialLostSince = now
                }
                if now - (credentialLostSince ?? now) > 8.0 {
                    finishMirror(with: "车辆蓝牙凭证连接已断开，按「凭证门锁」设置结束屏幕镜像。")
                    return
                }
            }
        } else {
            credentialLostSince = nil
        }

        let newFPS = state.config.resolvedFPS
        let oldFPS = lock.withLock { activeFPS }
        var updated = current
        updated.fitMode = state.config.fitMode
        updated.orientationMode = state.config.orientationMode
        updated.rotationDirection = state.config.rotationDirection
        updated.hostDeviceOrientationRaw = state.config.hostDeviceOrientationRaw
        updated.manualRotationDegrees = state.config.manualRotationDegrees
        updated.contentZoom = state.config.contentZoom
        updated.contentOffsetX = state.config.contentOffsetX
        updated.contentOffsetY = state.config.contentOffsetY
        updated.avoidDashboardKeepouts = state.config.avoidDashboardKeepouts
        updated.hud = state.config.hud
        updated.autoWakeDashboard = state.config.autoWakeDashboard
        updated.requireCredentialForMirror = state.config.requireCredentialForMirror
        updated.armedAt = state.config.armedAt
        updated.updatedAt = state.config.updatedAt
        lock.withLock {
            activeConfig = updated
            activeTelemetry = state.telemetry
            if newFPS != oldFPS {
                activeFPS = newFPS
            }
        }
        if newFPS != oldFPS {
            streamer.updateFps(newFPS)
        }
    }

    private func beginStreaming(with config: MirrorStreamConfig, telemetry: MirrorTelemetryPayload) {
        let targetIP = config.targetIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetIP.isEmpty || config.model.brand == .zeeho else {
            finishMirror(with: "目标仪表 IP 为空，请回到 NinebotMirror 填写后重新准备。")
            return
        }
        if config.requireCredentialForMirror {
            guard telemetry.credentialGateActive(at: Date().timeIntervalSince1970) else {
                finishMirror(with: "已开启「凭证门锁」：请先在 NinebotMirror 中验证车辆蓝牙凭证并保持连接，再开始屏幕镜像。")
                return
            }
        }

        let fps = config.resolvedFPS
        let bitrate = config.bitrateKbps.map { max(450, $0) * 1000 }
        lock.withLock {
            activeConfig = config
            activeTelemetry = telemetry
            activeFPS = fps
            started = true
            lastAcceptedFrameUptime = 0
        }

        streamer.onStats = { [weak self] stats in
            self?.stateQueue.async {
                self?.reportStats(stats)
            }
        }
        streamer.onFatalStartFailure = { [weak self] _, message in
            self?.stateQueue.async {
                self?.finishMirror(with: "启动投屏失败：\(message)")
            }
        }
        streamer.onLog = { _ in }

        _ = streamer.start(
            targetIP: targetIP,
            model: config.model,
            fps: fps,
            bitrate: bitrate
        )
        reportStatus(
            broadcasting: true,
            connected: false,
            status: "正在启动 \(config.model.displayName) 投屏…",
            frames: 0,
            fps: 0,
            kbps: 0,
            error: nil,
            blocking: false
        )
    }

    // MARK: - Reporting

    private func reportStats(_ stats: NinebotStreamStats) {
        guard !lock.withLock({ finished }) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastStatusReportUptime < 0.9 {
            return
        }
        lastStatusReportUptime = now
        reportStatus(
            broadcasting: true,
            connected: stats.isConnected,
            status: stats.statusText,
            frames: stats.framesSent,
            fps: stats.currentFps,
            kbps: stats.currentKbps,
            error: nil,
            blocking: false
        )
    }

    private func reportStatus(
        broadcasting: Bool,
        connected: Bool,
        status: String,
        frames: UInt64,
        fps: Double,
        kbps: Double,
        error: String?,
        blocking: Bool
    ) {
        if reportInFlight && !blocking { return }
        var components = URLComponents()
        components.scheme = "http"
        components.host = "127.0.0.1"
        components.port = Int(MirrorBridge.port)
        components.path = MirrorBridge.reportPath
        var items: [URLQueryItem] = [
            URLQueryItem(name: "broadcasting", value: broadcasting ? "1" : "0"),
            URLQueryItem(name: "connected", value: connected ? "1" : "0"),
            URLQueryItem(name: "status", value: String(status.prefix(200))),
            URLQueryItem(name: "frames", value: String(frames)),
            URLQueryItem(name: "fps", value: String(format: "%.1f", fps)),
            URLQueryItem(name: "kbps", value: String(format: "%.0f", kbps))
        ]
        if let error, !error.isEmpty {
            items.append(URLQueryItem(name: "error", value: String(error.prefix(200))))
        }
        components.queryItems = items
        guard let url = components.url else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 0.6
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(MirrorBridge.headerValue, forHTTPHeaderField: MirrorBridge.headerName)

        if !blocking {
            reportInFlight = true
        }
        let semaphore = blocking ? DispatchSemaphore(value: 0) : nil
        URLSession.shared.dataTask(with: request) { [weak self] _, _, _ in
            if blocking {
                semaphore?.signal()
                return
            }
            self?.stateQueue.async {
                self?.reportInFlight = false
            }
        }.resume()

        if let semaphore {
            _ = semaphore.wait(timeout: .now() + 0.35)
        }
    }

    // MARK: - Finish / error

    private func finishMirror(with message: String) {
        guard !lock.withLock({ finished }) else { return }
        lock.withLock { finished = true }
        pollTimer?.cancel()
        pollTimer = nil
        streamer.stop()
        reportStatus(
            broadcasting: false,
            connected: false,
            status: "已结束",
            frames: 0,
            fps: 0,
            kbps: 0,
            error: message,
            blocking: true
        )
        let nsError = NSError(
            domain: "NinebotMirrorBroadcast",
            code: 1001,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
        DispatchQueue.main.async { [weak self] in
            self?.finishBroadcastWithError(nsError)
        }
    }

    private func bridgeURL(path: String) -> URL {
        var components = URLComponents()
        components.scheme = "http"
        components.host = "127.0.0.1"
        components.port = Int(MirrorBridge.port)
        components.path = path
        return components.url ?? URL(string: "http://127.0.0.1:\(MirrorBridge.port)\(path)")!
    }
}
