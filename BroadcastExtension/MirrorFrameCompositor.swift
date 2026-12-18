// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import ReplayKit
import UIKit

/// Converts a ReplayKit video sample buffer into the exact BGRA frame size expected by
/// `NinebotStreamer`, aspect-fits/fills it, and composites the BLE-authenticated HUD overlay.
///
/// Runs exclusively on the extension's frame worker queue. Keeps a small CVPixelBufferPool and
/// caches the last rendered HUD overlay image so 15-30 FPS mirroring does not redraw text per frame.
final class MirrorFrameCompositor {
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private let designSize = CGSize(width: 848, height: 480)

    private var pool: CVPixelBufferPool?
    private var poolWidth = 0
    private var poolHeight = 0

    private var cachedOverlayKey: String = ""
    private var cachedOverlayImage: CGImage?
    private var cachedDockKey: String = ""
    private var cachedDockImage: CGImage?
    private let dockDesignSize = CGSize(width: 220, height: 240)

    func makePixelBuffer(
        from sampleBuffer: CMSampleBuffer,
        config: MirrorStreamConfig,
        telemetry: MirrorTelemetryPayload,
        now: TimeInterval
    ) -> CVPixelBuffer? {
        guard let sourcePixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        let width = config.model.width
        let height = config.model.height
        guard width > 0, height > 0 else { return nil }

        var image = CIImage(cvPixelBuffer: sourcePixelBuffer)
        image = applyOrientation(from: sampleBuffer, to: image, config: config)
        image = applyForcedOrientation(to: image, config: config)
        image = applyManualRotation(to: image, degrees: config.manualRotationDegrees)
        guard image.extent.width > 0, image.extent.height > 0 else { return nil }

        let targetRect = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        let safeRect = safeContentRect(in: targetRect, config: config)
        let extent = image.extent
        let zoom = max(0.5, min(2.5, CGFloat(config.contentZoom)))
        let scaleX = safeRect.width / extent.width
        let scaleY = safeRect.height / extent.height
        let scale = (config.fitMode == .fit ? min(scaleX, scaleY) : max(scaleX, scaleY)) * zoom
        let scaledWidth = extent.width * scale
        let scaledHeight = extent.height * scale
        let centerX = safeRect.midX + max(-0.35, min(0.35, CGFloat(config.contentOffsetX))) * safeRect.width
        let centerY = safeRect.midY + max(-0.35, min(0.35, CGFloat(config.contentOffsetY))) * safeRect.height
        let offsetX = centerX - scaledWidth * 0.5 - extent.minX * scale
        let offsetY = centerY - scaledHeight * 0.5 - extent.minY * scale
        let placement = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale,
            tx: offsetX, ty: offsetY
        )
        // Clip to the native safe rectangle (top status bar / upper-right firmware widget excluded).
        let placed = image.transformed(by: placement).cropped(to: safeRect)

        let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: targetRect)
        var output = placed.composited(over: black).cropped(to: targetRect)

        if let overlay = dockOverlayImage(config: config.hud, telemetry: telemetry, now: now) {
            let hudRect = hudDockRect(in: targetRect, config: config)
            let overlayScale = min(hudRect.width / dockDesignSize.width, hudRect.height / dockDesignSize.height)
            let overlayOffsetX = hudRect.midX - dockDesignSize.width * overlayScale * 0.5
            let overlayOffsetY = hudRect.midY - dockDesignSize.height * overlayScale * 0.5
            let overlayTransform = CGAffineTransform(
                a: overlayScale, b: 0, c: 0, d: overlayScale,
                tx: overlayOffsetX, ty: overlayOffsetY
            )
            let overlayCI = CIImage(cgImage: overlay).transformed(by: overlayTransform).cropped(to: hudRect)
            output = overlayCI.composited(over: output).cropped(to: targetRect)
        }

        guard let destination = makeDestinationPixelBuffer(width: width, height: height) else { return nil }
        ciContext.render(output, to: destination, bounds: targetRect, colorSpace: colorSpace)
        return destination
    }

    // MARK: - Orientation

    private func applyOrientation(
        from sampleBuffer: CMSampleBuffer,
        to image: CIImage,
        config: MirrorStreamConfig
    ) -> CIImage {
        let extent = image.extent
        let rawIsLandscape = extent.width > extent.height
        let hostRaw = config.hostDeviceOrientationRaw
        let hostKnown = (1...4).contains(hostRaw)
        let hostIsLandscape = hostRaw == 3 || hostRaw == 4
        let fallbackRotation: CGImagePropertyOrientation = config.rotationDirection == .clockwise ? .right : .left

        // ReplayKit attaches the live capture orientation to every video sample buffer. On newer
        // iOS versions the pixel buffer can already be rotated with the interface while the
        // attachment still reports a 90°/180° orientation. Applying it again double-rotates and
        // makes a correctly landscape picture upside down. The host-published physical device
        // orientation tells us whether the raw buffer already matches the desired orientation.
        let rawOrientation: CGImagePropertyOrientation? = {
            guard
                let raw = CMGetAttachment(
                    sampleBuffer,
                    key: RPVideoSampleOrientationKey as CFString,
                    attachmentModeOut: nil
                ) as? NSNumber,
                let orientation = CGImagePropertyOrientation(rawValue: raw.uint32Value)
            else { return nil }
            return orientation
        }()

        // A landscape raw buffer is already rotated by ReplayKit on current iOS; applying the
        // sensor-relative attachment again is what turned a correct landscape picture upside down.
        // Never rotate an already-landscape buffer in auto orientation — regardless of a possibly
        // stale host hint.
        if rawIsLandscape {
            return image
        }

        // Raw buffer is portrait. A quarter-turn attachment is needed to turn it into landscape.
        if let rawOrientation, isQuarterTurn(rawOrientation) {
            return image.oriented(rawOrientation)
        }
        // Attachment is missing/identity/down while the physical device is landscape: use the
        // host hint to make sure the portrait raw buffer still becomes landscape.
        if hostKnown, hostIsLandscape {
            return image.oriented(fallbackRotation)
        }
        // Portrait buffer + portrait device: keep upright as delivered (ignore a spurious 180°).
        return image
    }

    private func isQuarterTurn(_ orientation: CGImagePropertyOrientation) -> Bool {
        switch orientation {
        case .left, .right, .leftMirrored, .rightMirrored:
            return true
        default:
            return false
        }
    }

    /// Applies the user's explicit landscape / portrait override after ReplayKit orientation.
    /// `.auto` keeps the physical-device orientation; forced modes rotate only when the source
    /// content currently has the opposite aspect ratio, so an already-correct frame stays untouched.
    private func applyForcedOrientation(to image: CIImage, config: MirrorStreamConfig) -> CIImage {
        guard config.orientationMode != .auto else { return image }
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return image }
        let isPortrait = extent.height > extent.width
        let isLandscape = extent.width > extent.height
        let wantsLandscape = config.orientationMode == .landscape
        let needsRotation = wantsLandscape ? isPortrait : isLandscape
        guard needsRotation else { return image }
        let orientation: CGImagePropertyOrientation = config.rotationDirection == .clockwise ? .right : .left
        return image.oriented(orientation)
    }

    /// Manual user correction (90° steps) applied after auto/forced orientation.
    private func applyManualRotation(to image: CIImage, degrees: Int) -> CIImage {
        let normalized = ((degrees % 360) + 360) % 360
        let orientation: CGImagePropertyOrientation
        switch normalized {
        case 90: orientation = .right
        case 180: orientation = .down
        case 270: orientation = .left
        default: return image
        }
        return image.oriented(orientation)
    }

    /// Largest axis-aligned rectangle of the dashboard that is not covered by the firmware's
    /// top status bar or upper-right floating widget (speed / power / battery). Returned in
    /// CoreImage bottom-left coordinates. For ZEEHO models (no keepouts) this is the full canvas.
    private func safeContentRect(in targetRect: CGRect, config: MirrorStreamConfig) -> CGRect {
        guard config.avoidDashboardKeepouts else { return targetRect }
        let sp = config.model.screenProfile
        let safeTopLeft = sp.mirrorSafeContentRectTopLeft
        let sx = targetRect.width / max(1, CGFloat(sp.width))
        let sy = targetRect.height / max(1, CGFloat(sp.height))
        let scaled = CGRect(
            x: safeTopLeft.minX * sx,
            y: safeTopLeft.minY * sy,
            width: safeTopLeft.width * sx,
            height: safeTopLeft.height * sy
        )
        // Convert top-left safe rect to CoreImage bottom-left coordinates.
        return CGRect(
            x: targetRect.minX + scaled.minX,
            y: targetRect.maxY - scaled.maxY,
            width: scaled.width,
            height: scaled.height
        )
    }

    // MARK: - Pixel buffer pool

    private func makeDestinationPixelBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        if pool == nil || poolWidth != width || poolHeight != height {
            let poolAttributes: [CFString: Any] = [
                kCVPixelBufferPoolMinimumBufferCountKey: 3
            ]
            let bufferAttributes: [CFString: Any] = [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey: width,
                kCVPixelBufferHeightKey: height,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
            ]
            var newPool: CVPixelBufferPool?
            if CVPixelBufferPoolCreate(
                kCFAllocatorDefault,
                poolAttributes as CFDictionary,
                bufferAttributes as CFDictionary,
                &newPool
            ) == kCVReturnSuccess, let newPool {
                pool = newPool
                poolWidth = width
                poolHeight = height
            }
        }
        guard let pool else { return nil }
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }

    // MARK: - HUD status dock (area below the native upper-right widget)

    private func hudDockRect(in targetRect: CGRect, config: MirrorStreamConfig) -> CGRect {
        let sp = config.model.screenProfile
        let rectTopLeft = sp.mirrorHUDRectTopLeft
        let sx = targetRect.width / max(1, CGFloat(sp.width))
        let sy = targetRect.height / max(1, CGFloat(sp.height))
        let scaled = CGRect(
            x: rectTopLeft.minX * sx,
            y: rectTopLeft.minY * sy,
            width: rectTopLeft.width * sx,
            height: rectTopLeft.height * sy
        )
        return CGRect(
            x: targetRect.minX + scaled.minX,
            y: targetRect.maxY - scaled.maxY,
            width: scaled.width,
            height: scaled.height
        )
    }

    private func dockOverlayImage(
        config: MirrorHUDConfig,
        telemetry: MirrorTelemetryPayload,
        now: TimeInterval
    ) -> CGImage? {
        let modules = MirrorHUDConfig.normalizedModules(config.modules)
        let effectiveTelemetry = config.demoMode ? Self.demoTelemetry(at: now) : telemetry
        let visible = config.demoMode || telemetry.shouldShowHUD(config: config, at: now)
        guard config.showHUD, !modules.isEmpty, visible else {
            cachedDockKey = "off"
            cachedDockImage = nil
            return nil
        }
        let key = dockCacheKey(config: config, modules: modules, telemetry: effectiveTelemetry)
        if key == cachedDockKey, let cachedDockImage {
            return cachedDockImage
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: dockDesignSize, format: format).image { _ in
            let count = modules.count
            let padding: CGFloat = 6
            let gap: CGFloat = 8
            let usableHeight = self.dockDesignSize.height - padding * 2
            var cardHeight = (usableHeight - gap * CGFloat(max(0, count - 1))) / CGFloat(max(1, count))
            if count == 1 {
                cardHeight = min(cardHeight, 156)
            }
            let stackHeight = cardHeight * CGFloat(count) + gap * CGFloat(max(0, count - 1))
            var y = padding + (usableHeight - stackHeight) * 0.5
            for module in modules {
                let content = self.dockModuleContent(module, telemetry: effectiveTelemetry, config: config)
                let cardRect = CGRect(
                    x: padding,
                    y: y,
                    width: self.dockDesignSize.width - padding * 2,
                    height: cardHeight
                )
                self.drawDockCard(rect: cardRect, content: content, style: config.style, count: count)
                y += cardHeight + gap
            }
        }
        cachedDockKey = key
        cachedDockImage = image.cgImage
        return cachedDockImage
    }

    /// Animated synthetic telemetry used only when the user explicitly enables HUD demo mode.
    /// It never reads or mixes real vehicle data.
    private static func demoTelemetry(at now: TimeInterval) -> MirrorTelemetryPayload {
        let t = now
        let speed = max(8.0, 26.0 + 9.0 * sin(t * 0.55))
        let power = 520.0 + 360.0 * sin(t * 0.75 + 0.6)
        let cycle = Int(t / 8.0) % 12
        let pct = 88 - cycle * 2
        let range = 58.0 - Double(cycle) * 4.2
        let trip = 12.6 + (t.truncatingRemainder(dividingBy: 3600)) / 600.0
        let duration = 1260.0 + t.truncatingRemainder(dividingBy: 3600)
        return MirrorTelemetryPayload(
            updatedAt: t,
            credentialSaved: true,
            credentialVerified: true,
            bleConnected: true,
            vehiclePoweredOn: true,
            speedKmh: speed,
            powerWatts: power,
            peakPowerWatts: 780,
            batteryPercent: pct,
            rangeKm: max(range, 8),
            voltageVolts: 52.4 + 0.4 * sin(t * 0.3),
            gearLabel: "D",
            tireFrontBar: 2.20,
            tireFrontTempC: 28 + 2 * sin(t * 0.2),
            tireRearBar: 2.40,
            tireRearTempC: 31 + 2 * sin(t * 0.22 + 0.4),
            tripDistanceKm: trip,
            tripDurationSec: duration,
            tripMaxSpeedKmh: 58
        )
    }

    private func dockCacheKey(
        config: MirrorHUDConfig,
        modules: [MirrorHUDModule],
        telemetry: MirrorTelemetryPayload
    ) -> String {
        let speed = telemetry.speedKmh.map { String(format: "%.1f", $0) } ?? "-"
        let power = telemetry.powerWatts.map { String(format: "%.0f", $0) } ?? "-"
        let battery = telemetry.batteryPercent.map { String($0) } ?? "-"
        let range = telemetry.rangeKm.map { String(format: "%.1f", $0) } ?? "-"
        let front = telemetry.tireFrontBar.map { String(format: "%.2f", $0) } ?? "-"
        let rear = telemetry.tireRearBar.map { String(format: "%.2f", $0) } ?? "-"
        let frontTemp = telemetry.tireFrontTempC.map { String(format: "%.0f", $0) } ?? "-"
        let rearTemp = telemetry.tireRearTempC.map { String(format: "%.0f", $0) } ?? "-"
        let trip = telemetry.tripDistanceKm.map { String(format: "%.1f", $0) } ?? "-"
        let duration = telemetry.tripDurationSec.map { String(Int($0)) } ?? "-"
        let maxSpeed = telemetry.tripMaxSpeedKmh.map { String(format: "%.0f", $0) } ?? "-"
        let voltage = telemetry.voltageVolts.map { String(format: "%.1f", $0) } ?? "-"
        let gear = telemetry.gearLabel ?? "-"
        return ([config.style.rawValue, String(format: "w%.0f", config.speedWarningKmh)]
            + modules.map { $0.rawValue }
            + [speed, power, battery, range, front, rear, frontTemp, rearTemp, trip, duration, maxSpeed, voltage, gear])
            .joined(separator: "|")
    }

    private func dockModuleContent(
        _ module: MirrorHUDModule,
        telemetry: MirrorTelemetryPayload,
        config: MirrorHUDConfig
    ) -> (title: String, value: String, detail: String?, color: UIColor) {
        let white = UIColor.white
        let cyan = UIColor(red: 0.16, green: 0.90, blue: 1.0, alpha: 1.0)
        let warning = UIColor(red: 1.0, green: 0.32, blue: 0.26, alpha: 1.0)

        switch module {
        case .speed:
            let speed = telemetry.speedKmh
            let over = config.speedWarningKmh > 0 && (speed ?? 0) > config.speedWarningKmh
            return (title: "真实车速",
                    value: speed.map { String(format: "%.0f km/h", max(0, $0)) } ?? "--",
                    detail: nil,
                    color: over ? warning : white)
        case .power:
            guard let watts = telemetry.powerWatts else {
                return (title: "功率", value: "--", detail: nil, color: white)
            }
            return (title: "功率", value: powerText(watts), detail: nil, color: watts < -30 ? cyan : white)
        case .tirePressure:
            let front = telemetry.tireFrontBar
            let rear = telemetry.tireRearBar
            guard front != nil || rear != nil else {
                return (title: "胎压", value: "--", detail: "前 / 后", color: white)
            }
            let f = front.map { String(format: "%.2f", $0) } ?? "--"
            let r = rear.map { String(format: "%.2f", $0) } ?? "--"
            let low = [front, rear].compactMap { $0 }.contains { $0 > 0 && $0 < 1.80 }
            let high = [front, rear].compactMap { $0 }.contains { $0 > 3.20 }
            return (title: "胎压", value: "\(f) / \(r) bar", detail: "前 / 后",
                    color: (low || high) ? warning : white)
        case .battery:
            let pct = telemetry.batteryPercent
            let low = (pct ?? 100) <= 15
            return (title: "电量", value: pct.map { "\($0)%" } ?? "--", detail: nil,
                    color: low ? warning : white)
        case .range:
            let range = telemetry.rangeKm
            return (title: "剩余续航",
                    value: range.map { String(format: "%.0f km", max(0, $0)) } ?? "--",
                    detail: nil, color: white)
        case .gear:
            return (title: "档位", value: telemetry.gearLabel ?? "--", detail: nil, color: cyan)
        case .tripDistance:
            let trip = telemetry.tripDistanceKm
            return (title: "本次里程",
                    value: trip.map { String(format: "%.1f km", max(0, $0)) } ?? "--",
                    detail: nil, color: white)
        case .tripDuration:
            return (title: "骑行时长", value: dockDurationText(telemetry.tripDurationSec), detail: nil, color: white)
        case .voltage:
            let volts = telemetry.voltageVolts
            return (title: "电池电压",
                    value: volts.map { String(format: "%.1f V", $0) } ?? "--",
                    detail: nil, color: white)
        case .maxSpeed:
            let speed = telemetry.tripMaxSpeedKmh
            return (title: "本程极速",
                    value: speed.map { String(format: "%.0f km/h", max(0, $0)) } ?? "--",
                    detail: nil, color: white)
        case .tireTemperature:
            let front = telemetry.tireFrontTempC
            let rear = telemetry.tireRearTempC
            guard front != nil || rear != nil else {
                return (title: "胎温", value: "--", detail: "前 / 后", color: white)
            }
            let f = front.map { String(format: "%.0f", $0) } ?? "--"
            let r = rear.map { String(format: "%.0f", $0) } ?? "--"
            let high = [front, rear].compactMap { $0 }.contains { $0 > 65 }
            return (title: "胎温", value: "\(f) / \(r) ℃", detail: "前 / 后", color: high ? warning : white)
        }
    }

    private func dockDurationText(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "--" }
        let total = Int(seconds)
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func drawDockCard(
        rect: CGRect,
        content: (title: String, value: String, detail: String?, color: UIColor),
        style: MirrorHUDStyle,
        count: Int
    ) {
        let background: UIColor
        let accent: UIColor
        let titleColor = UIColor(white: 0.82, alpha: 0.88)
        let detailColor = UIColor(white: 0.72, alpha: 0.80)
        switch style {
        case .minimal:
            background = UIColor(white: 0.025, alpha: 0.75)
            accent = UIColor(red: 0.14, green: 0.90, blue: 1.0, alpha: 1.0)
        case .racing:
            background = UIColor(red: 0.02, green: 0.04, blue: 0.065, alpha: 0.82)
            accent = UIColor(red: 0.17, green: 0.91, blue: 1.0, alpha: 1.0)
        case .night:
            background = UIColor(red: 0.035, green: 0.028, blue: 0.012, alpha: 0.82)
            accent = UIColor(red: 1.0, green: 0.71, blue: 0.22, alpha: 1.0)
        }

        fillRoundedRect(rect, color: background, radius: 13, stroke: accent.withAlphaComponent(0.28), lineWidth: 1)
        if style == .racing {
            fillRoundedRect(CGRect(x: rect.minX + 5, y: rect.minY + 9, width: 3, height: max(8, rect.height - 18)),
                            color: accent, radius: 1.5)
        }

        let extraLeft: CGFloat = style == .racing ? 5 : 0
        let padding: CGFloat = count == 1 ? 12 : 9
        let titleFontSize: CGFloat = count == 1 ? 13 : (count == 2 ? 11.5 : 10.5)
        let valueFontSize: CGFloat = count == 1 ? 38 : (count == 2 ? 28 : 21)
        let detailFontSize: CGFloat = count == 1 ? 12 : 10
        let x = rect.minX + padding + extraLeft
        let width = rect.width - padding * 2 - extraLeft

        drawText(content.title, in: CGRect(x: x, y: rect.minY + padding - 3, width: width, height: titleFontSize + 6),
                 font: UIFont.systemFont(ofSize: titleFontSize, weight: .semibold), color: titleColor)
        let hasDetail: Bool = {
            guard let detail = content.detail else { return false }
            return !detail.isEmpty
        }()
        let detailHeight: CGFloat = hasDetail ? detailFontSize + 4 : 0
        let valueTop = rect.minY + padding + titleFontSize + (count == 1 ? 2 : 0)
        let valueHeight = max(14, rect.maxY - padding - detailHeight - valueTop)
        drawText(content.value, in: CGRect(x: x, y: valueTop, width: width, height: valueHeight),
                 font: UIFont.monospacedDigitSystemFont(ofSize: valueFontSize, weight: .heavy),
                 color: content.color)
        if let detail = content.detail, !detail.isEmpty {
            drawText(detail, in: CGRect(x: x, y: rect.maxY - padding - detailHeight + 1, width: width, height: detailHeight),
                     font: UIFont.systemFont(ofSize: detailFontSize, weight: .medium), color: detailColor)
        }
    }

    // MARK: - HUD overlay (legacy renderer kept for compatibility)

    private func overlayImage(
        config: MirrorHUDConfig,
        telemetry: MirrorTelemetryPayload,
        now: TimeInterval
    ) -> CGImage? {
        guard telemetry.shouldShowHUD(config: config, at: now) else {
            cachedOverlayKey = "off"
            cachedOverlayImage = nil
            return nil
        }

        let key = overlayCacheKey(config: config, telemetry: telemetry)
        if key == cachedOverlayKey, let cachedOverlayImage {
            return cachedOverlayImage
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: designSize, format: format)
        let image = renderer.image { rendererContext in
            let cg = rendererContext.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            switch config.style {
            case .minimal:
                drawMinimalHUD(telemetry: telemetry, config: config, size: designSize)
            case .racing:
                drawRacingHUD(telemetry: telemetry, config: config, size: designSize)
            case .night:
                drawNightHUD(telemetry: telemetry, config: config, size: designSize)
            }
        }
        cachedOverlayKey = key
        cachedOverlayImage = image.cgImage
        return cachedOverlayImage
    }

    private func overlayCacheKey(config: MirrorHUDConfig, telemetry: MirrorTelemetryPayload) -> String {
        let speed = telemetry.speedKmh.map { String(format: "%.1f", $0) } ?? "-"
        let power = telemetry.powerWatts.map { String(format: "%.0f", $0) } ?? "-"
        let battery = telemetry.batteryPercent.map { String($0) } ?? "-"
        let range = telemetry.rangeKm.map { String(format: "%.1f", $0) } ?? "-"
        let front = telemetry.tireFrontBar.map { String(format: "%.2f", $0) } ?? "-"
        let rear = telemetry.tireRearBar.map { String(format: "%.2f", $0) } ?? "-"
        let frontTemp = telemetry.tireFrontTempC.map { String(format: "%.0f", $0) } ?? "-"
        let rearTemp = telemetry.tireRearTempC.map { String(format: "%.0f", $0) } ?? "-"
        let trip = telemetry.tripDistanceKm.map { String(format: "%.1f", $0) } ?? "-"
        let duration = telemetry.tripDurationSec.map { String(Int($0)) } ?? "-"
        let maxSpeed = telemetry.tripMaxSpeedKmh.map { String(format: "%.0f", $0) } ?? "-"
        let gear = telemetry.gearLabel ?? "-"
        return [
            config.style.rawValue,
            config.showTirePressure ? "t1" : "t0",
            config.showTrip ? "r1" : "r0",
            String(format: "w%.0f", config.speedWarningKmh),
            speed, power, battery, range, front, rear, frontTemp, rearTemp, trip, duration, maxSpeed, gear
        ].joined(separator: "|")
    }

    // MARK: - HUD styles

    private func drawMinimalHUD(telemetry: MirrorTelemetryPayload, config: MirrorHUDConfig, size: CGSize) {
        let bg = UIColor(white: 0.025, alpha: 0.72)
        let soft = UIColor(white: 0.025, alpha: 0.56)
        let white = UIColor.white
        let secondary = UIColor(white: 0.86, alpha: 0.88)
        let accent = UIColor(red: 0.14, green: 0.90, blue: 1.0, alpha: 1.0)
        let warning = UIColor(red: 1.0, green: 0.32, blue: 0.26, alpha: 1.0)
        let batteryColor = lowBattery(telemetry.batteryPercent) ? warning : white

        let speedRect = CGRect(x: 16, y: 14, width: 236, height: 70)
        fillRoundedRect(speedRect, color: bg, radius: 18, stroke: accent.withAlphaComponent(0.45), lineWidth: 1.5)
        let speedColor = speedWarningActive(telemetry: telemetry, config: config) ? warning : white
        drawText(speedText(telemetry.speedKmh), in: CGRect(x: 30, y: 17, width: 120, height: 58),
                 font: UIFont.monospacedDigitSystemFont(ofSize: 48, weight: .heavy), color: speedColor)
        drawText("km/h", in: CGRect(x: 140, y: 44, width: 48, height: 22),
                 font: UIFont.systemFont(ofSize: 13, weight: .semibold), color: secondary)
        if let gear = telemetry.gearLabel, !gear.isEmpty {
            let gearRect = CGRect(x: 184, y: 26, width: 52, height: 42)
            fillRoundedRect(gearRect, color: accent.withAlphaComponent(0.20), radius: 12,
                            stroke: accent.withAlphaComponent(0.70), lineWidth: 1.2)
            drawText(gear, in: gearRect.insetBy(dx: 4, dy: 2),
                     font: UIFont.systemFont(ofSize: 23, weight: .heavy), color: accent, alignment: .center)
        }

        let batteryRect = CGRect(x: size.width - 150, y: 14, width: 134, height: 42)
        fillRoundedRect(batteryRect, color: bg, radius: 14)
        drawText(telemetry.batteryPercent.map { "\($0)%" } ?? "--", in: batteryRect.insetBy(dx: 10, dy: 4),
                 font: UIFont.monospacedDigitSystemFont(ofSize: 23, weight: .bold), color: batteryColor, alignment: .right)
        drawBLEBadge(in: CGRect(x: batteryRect.minX + 12, y: batteryRect.midY - 6, width: 34, height: 12), color: accent)

        var nextRightY = batteryRect.maxY + 8
        if let range = telemetry.rangeKm {
            let rangeRect = CGRect(x: size.width - 174, y: nextRightY, width: 158, height: 30)
            fillRoundedRect(rangeRect, color: soft, radius: 11)
            drawText(String(format: "续航 %.0f km", range), in: rangeRect.insetBy(dx: 10, dy: 2),
                     font: UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold), color: secondary, alignment: .right)
            nextRightY += 36
        }

        if let power = telemetry.powerWatts, abs(power) >= 30 {
            let powerRect = CGRect(x: 16, y: speedRect.maxY + 8, width: 170, height: 30)
            fillRoundedRect(powerRect, color: soft, radius: 11)
            drawText(powerText(power), in: powerRect.insetBy(dx: 10, dy: 2),
                     font: UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold),
                     color: power < -30 ? accent : secondary)
        }

        if config.showTirePressure, telemetry.tireFrontBar != nil || telemetry.tireRearBar != nil {
            let tireRect = CGRect(x: 16, y: size.height - 52, width: 286, height: 38)
            fillRoundedRect(tireRect, color: soft, radius: 13)
            drawTireText(telemetry: telemetry, in: tireRect.insetBy(dx: 12, dy: 6))
        }
        if config.showTrip, telemetry.tripDistanceKm != nil || telemetry.tripDurationSec != nil {
            let tripRect = CGRect(x: size.width - 254, y: size.height - 52, width: 238, height: 38)
            fillRoundedRect(tripRect, color: soft, radius: 13)
            drawTripText(telemetry: telemetry, in: tripRect.insetBy(dx: 12, dy: 6))
        }
        drawSpeedWarningPillIfNeeded(telemetry: telemetry, config: config, size: size)
    }

    private func drawRacingHUD(telemetry: MirrorTelemetryPayload, config: MirrorHUDConfig, size: CGSize) {
        let bg = UIColor(red: 0.02, green: 0.04, blue: 0.065, alpha: 0.76)
        let soft = UIColor(red: 0.02, green: 0.04, blue: 0.065, alpha: 0.60)
        let white = UIColor.white
        let secondary = UIColor(white: 0.82, alpha: 0.86)
        let accent = UIColor(red: 0.17, green: 0.91, blue: 1.0, alpha: 1.0)
        let warning = UIColor(red: 1.0, green: 0.28, blue: 0.22, alpha: 1.0)
        let purple = UIColor(red: 0.72, green: 0.48, blue: 1.0, alpha: 1.0)
        let speedColor = speedWarningActive(telemetry: telemetry, config: config) ? warning : white

        let heroRect = CGRect(x: 16, y: 16, width: 304, height: 148)
        fillRoundedRect(heroRect, color: bg, radius: 20, stroke: accent.withAlphaComponent(0.58), lineWidth: 1.8)
        let stripe = UIBezierPath(roundedRect: CGRect(x: 16, y: 16, width: 6, height: 148), cornerRadius: 3)
        accent.setFill()
        stripe.fill()

        drawText(speedText(telemetry.speedKmh), in: CGRect(x: 36, y: 24, width: 178, height: 96),
                 font: UIFont.monospacedDigitSystemFont(ofSize: 86, weight: .heavy), color: speedColor)
        drawText("km/h", in: CGRect(x: 208, y: 98, width: 70, height: 24),
                 font: UIFont.systemFont(ofSize: 15, weight: .bold), color: secondary)
        if let gear = telemetry.gearLabel, !gear.isEmpty {
            let gearRect = CGRect(x: 250, y: 34, width: 54, height: 46)
            fillRoundedRect(gearRect, color: accent.withAlphaComponent(0.18), radius: 12,
                            stroke: accent.withAlphaComponent(0.72), lineWidth: 1.2)
            drawText(gear, in: gearRect.insetBy(dx: 4, dy: 2),
                     font: UIFont.systemFont(ofSize: 25, weight: .heavy), color: accent, alignment: .center)
        }

        let barRect = CGRect(x: 48, y: 140, width: 250, height: 8)
        let track = UIBezierPath(roundedRect: barRect, cornerRadius: 4)
        white.withAlphaComponent(0.16).setFill()
        track.fill()
        let watts = telemetry.powerWatts ?? 0
        let ratio = CGFloat(min(1.0, max(0.0, abs(watts) / 6000.0)))
        if ratio > 0.005 {
            let fillRect = CGRect(x: barRect.minX, y: barRect.minY, width: max(4, barRect.width * ratio), height: barRect.height)
            let fillPath = UIBezierPath(roundedRect: fillRect, cornerRadius: 4)
            (watts < 0 ? accent : purple).setFill()
            fillPath.fill()
        }
        drawText(powerText(watts), in: CGRect(x: 190, y: 119, width: 116, height: 18),
                 font: UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold), color: watts < 0 ? accent : secondary, alignment: .right)

        let batteryRect = CGRect(x: size.width - 178, y: 16, width: 162, height: 54)
        fillRoundedRect(batteryRect, color: bg, radius: 16)
        drawBLEBadge(in: CGRect(x: batteryRect.minX + 14, y: batteryRect.minY + 21, width: 34, height: 12), color: accent)
        drawText(telemetry.batteryPercent.map { "\($0)%" } ?? "--", in: CGRect(x: batteryRect.minX + 52, y: batteryRect.minY + 6, width: 98, height: 40),
                 font: UIFont.monospacedDigitSystemFont(ofSize: 26, weight: .heavy),
                 color: lowBattery(telemetry.batteryPercent) ? warning : white, alignment: .right)

        var rightY = batteryRect.maxY + 10
        if let range = telemetry.rangeKm {
            let rect = CGRect(x: size.width - 178, y: rightY, width: 162, height: 34)
            fillRoundedRect(rect, color: soft, radius: 11)
            drawText(String(format: "续航 %.0f km", range), in: rect.insetBy(dx: 10, dy: 2),
                     font: UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold), color: secondary, alignment: .right)
            rightY += 42
        }
        if let maxSpeed = telemetry.tripMaxSpeedKmh {
            let rect = CGRect(x: size.width - 178, y: rightY, width: 162, height: 34)
            fillRoundedRect(rect, color: soft, radius: 11)
            drawText(String(format: "极速 %.0f km/h", maxSpeed), in: rect.insetBy(dx: 10, dy: 2),
                     font: UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold), color: secondary, alignment: .right)
        }

        if config.showTirePressure, telemetry.tireFrontBar != nil || telemetry.tireRearBar != nil {
            let tireRect = CGRect(x: 16, y: size.height - 60, width: 320, height: 42)
            fillRoundedRect(tireRect, color: bg, radius: 14)
            drawTireText(telemetry: telemetry, in: tireRect.insetBy(dx: 14, dy: 8))
        }
        if config.showTrip, telemetry.tripDistanceKm != nil || telemetry.tripDurationSec != nil {
            let tripRect = CGRect(x: size.width - 270, y: size.height - 60, width: 254, height: 42)
            fillRoundedRect(tripRect, color: bg, radius: 14)
            drawTripText(telemetry: telemetry, in: tripRect.insetBy(dx: 14, dy: 8))
        }
        drawSpeedWarningPillIfNeeded(telemetry: telemetry, config: config, size: size)
    }

    private func drawNightHUD(telemetry: MirrorTelemetryPayload, config: MirrorHUDConfig, size: CGSize) {
        let bg = UIColor(red: 0.035, green: 0.028, blue: 0.012, alpha: 0.80)
        let amber = UIColor(red: 1.0, green: 0.71, blue: 0.22, alpha: 1.0)
        let white = UIColor(white: 0.98, alpha: 1.0)
        let secondary = UIColor(white: 0.82, alpha: 0.86)
        let warning = UIColor(red: 1.0, green: 0.30, blue: 0.24, alpha: 1.0)

        let barRect = CGRect(x: 14, y: size.height - 90, width: size.width - 28, height: 72)
        fillRoundedRect(barRect, color: bg, radius: 20, stroke: amber.withAlphaComponent(0.48), lineWidth: 1.5)
        drawBLEBadge(in: CGRect(x: barRect.minX + 18, y: barRect.minY + 30, width: 34, height: 12), color: amber)
        drawText(speedText(telemetry.speedKmh), in: CGRect(x: barRect.minX + 62, y: barRect.minY + 10, width: 118, height: 52),
                 font: UIFont.monospacedDigitSystemFont(ofSize: 44, weight: .heavy),
                 color: speedWarningActive(telemetry: telemetry, config: config) ? warning : white)
        drawText("km/h", in: CGRect(x: barRect.minX + 162, y: barRect.minY + 38, width: 58, height: 20),
                 font: UIFont.systemFont(ofSize: 13, weight: .bold), color: secondary)

        var x = barRect.minX + 232
        if let gear = telemetry.gearLabel, !gear.isEmpty {
            let gearRect = CGRect(x: x, y: barRect.minY + 17, width: 54, height: 40)
            fillRoundedRect(gearRect, color: amber.withAlphaComponent(0.18), radius: 12)
            drawText(gear, in: gearRect.insetBy(dx: 4, dy: 2),
                     font: UIFont.systemFont(ofSize: 22, weight: .heavy), color: amber, alignment: .center)
            x += 68
        }

        let items: [(String, String, UIColor)] = [
            ("电量", telemetry.batteryPercent.map { "\($0)%" } ?? "--", lowBattery(telemetry.batteryPercent) ? warning : white),
            ("功率", telemetry.powerWatts.map { powerText($0) } ?? "--", secondary),
            ("续航", telemetry.rangeKm.map { String(format: "%.0f km", $0) } ?? "--", secondary),
            ("里程", telemetry.tripDistanceKm.map { String(format: "%.1f km", $0) } ?? "--", secondary)
        ]
        let remaining = barRect.maxX - x - 14
        let itemWidth = max(70, remaining / CGFloat(items.count))
        for item in items {
            let rect = CGRect(x: x, y: barRect.minY + 8, width: itemWidth - 8, height: 56)
            drawText(item.0, in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 18),
                     font: UIFont.systemFont(ofSize: 12, weight: .semibold), color: secondary)
            drawText(item.1, in: CGRect(x: rect.minX, y: rect.minY + 20, width: rect.width, height: 32),
                     font: UIFont.monospacedDigitSystemFont(ofSize: 19, weight: .bold), color: item.2)
            x += itemWidth
        }

        if config.showTirePressure, telemetry.tireFrontBar != nil || telemetry.tireRearBar != nil {
            let tireRect = CGRect(x: 14, y: size.height - 128, width: 286, height: 34)
            fillRoundedRect(tireRect, color: bg.withAlphaComponent(0.62), radius: 12)
            drawTireText(telemetry: telemetry, in: tireRect.insetBy(dx: 12, dy: 5))
        }
        drawSpeedWarningPillIfNeeded(telemetry: telemetry, config: config, size: size)
    }

    // MARK: - HUD text helpers

    private func speedText(_ speed: Double?) -> String {
        guard let speed, speed.isFinite else { return "--" }
        return String(format: "%.0f", max(0, speed))
    }

    private func powerText(_ watts: Double) -> String {
        let rounded = watts.rounded()
        let absValue = abs(rounded)
        let magnitude: String
        if absValue >= 1000 {
            magnitude = String(format: "%.1f kW", absValue / 1000.0)
        } else {
            magnitude = String(format: "%.0f W", absValue)
        }
        return watts < -30 ? "回收 \(magnitude)" : magnitude
    }

    private func lowBattery(_ percent: Int?) -> Bool {
        guard let percent else { return false }
        return percent <= 15
    }

    private func speedWarningActive(telemetry: MirrorTelemetryPayload, config: MirrorHUDConfig) -> Bool {
        guard config.speedWarningKmh > 0, let speed = telemetry.speedKmh else { return false }
        return speed > config.speedWarningKmh
    }

    private func drawBLEBadge(in rect: CGRect, color: UIColor) {
        fillRoundedRect(rect, color: color.withAlphaComponent(0.20), radius: rect.height * 0.5,
                        stroke: color.withAlphaComponent(0.72), lineWidth: 1)
        drawText("BLE", in: rect.insetBy(dx: 2, dy: 1),
                 font: UIFont.systemFont(ofSize: 8.5, weight: .heavy), color: color, alignment: .center)
    }

    private func drawTireText(telemetry: MirrorTelemetryPayload, in rect: CGRect) {
        let warning = UIColor(red: 1.0, green: 0.32, blue: 0.26, alpha: 1.0)
        let normal = UIColor(white: 0.88, alpha: 0.90)
        var parts: [String] = []
        if let front = telemetry.tireFrontBar {
            parts.append(String(format: "前 %.2f bar", front))
        }
        if let frontTemp = telemetry.tireFrontTempC {
            parts.append(String(format: "%.0f℃", frontTemp))
        }
        if let rear = telemetry.tireRearBar {
            parts.append(String(format: "后 %.2f bar", rear))
        }
        if let rearTemp = telemetry.tireRearTempC {
            parts.append(String(format: "%.0f℃", rearTemp))
        }
        let text = "胎压 " + parts.joined(separator: " · ")
        let lowPressure = [telemetry.tireFrontBar, telemetry.tireRearBar].compactMap { $0 }.contains { $0 > 0 && $0 < 1.80 }
        let highTemp = [telemetry.tireFrontTempC, telemetry.tireRearTempC].compactMap { $0 }.contains { $0 > 65 }
        drawText(text, in: rect,
                 font: UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold),
                 color: lowPressure || highTemp ? warning : normal, alignment: .left)
    }

    private func drawTripText(telemetry: MirrorTelemetryPayload, in rect: CGRect) {
        let normal = UIColor(white: 0.88, alpha: 0.90)
        var parts: [String] = []
        if let dist = telemetry.tripDistanceKm {
            parts.append(String(format: "里程 %.1f km", dist))
        }
        if let seconds = telemetry.tripDurationSec {
            let total = max(0, Int(seconds))
            let label = total >= 3600
                ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
                : String(format: "%02d:%02d", total / 60, total % 60)
            parts.append("时长 \(label)")
        }
        if let maxSpeed = telemetry.tripMaxSpeedKmh {
            parts.append(String(format: "极速 %.0f", maxSpeed))
        }
        drawText(parts.joined(separator: " · "), in: rect,
                 font: UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold),
                 color: normal, alignment: .right)
    }

    private func drawSpeedWarningPillIfNeeded(
        telemetry: MirrorTelemetryPayload,
        config: MirrorHUDConfig,
        size: CGSize
    ) {
        guard config.speedWarningKmh > 0, let speed = telemetry.speedKmh, speed > config.speedWarningKmh else { return }
        let text = String(format: "超速 %.0f km/h", speed)
        let rect = CGRect(x: size.width * 0.5 - 85, y: 16, width: 170, height: 34)
        let red = UIColor(red: 1.0, green: 0.27, blue: 0.22, alpha: 1.0)
        fillRoundedRect(rect, color: red.withAlphaComponent(0.86), radius: 17)
        drawText(text, in: rect.insetBy(dx: 10, dy: 4),
                 font: UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .heavy),
                 color: .white, alignment: .center)
    }

    // MARK: - Drawing primitives

    private func fillRoundedRect(
        _ rect: CGRect,
        color: UIColor,
        radius: CGFloat,
        stroke: UIColor? = nil,
        lineWidth: CGFloat = 1
    ) {
        let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
        color.setFill()
        path.fill()
        if let stroke {
            stroke.setStroke()
            path.lineWidth = lineWidth
            path.stroke()
        }
    }

    private func drawText(
        _ text: String,
        in rect: CGRect,
        font: UIFont,
        color: UIColor,
        alignment: NSTextAlignment = .left
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        var target = rect
        if target.height > size.height {
            target.origin.y += (target.height - size.height) * 0.5
            target.size.height = size.height
        }
        (text as NSString).draw(in: target, withAttributes: attributes)
    }
}
