// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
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
        image = applyOrientation(from: sampleBuffer, to: image)
        image = applyForcedOrientation(to: image, config: config)
        guard image.extent.width > 0, image.extent.height > 0 else { return nil }

        let targetRect = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        let safeRect = safeContentRect(in: targetRect, config: config)
        let extent = image.extent
        let scaleX = safeRect.width / extent.width
        let scaleY = safeRect.height / extent.height
        let scale = config.fitMode == .fit ? min(scaleX, scaleY) : max(scaleX, scaleY)
        let scaledWidth = extent.width * scale
        let scaledHeight = extent.height * scale
        let offsetX = safeRect.midX - scaledWidth * 0.5 - extent.minX * scale
        let offsetY = safeRect.midY - scaledHeight * 0.5 - extent.minY * scale
        let placement = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale,
            tx: offsetX, ty: offsetY
        )
        // Clip to the native safe rectangle (top status bar / upper-right firmware widget excluded).
        let placed = image.transformed(by: placement).cropped(to: safeRect)

        let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: targetRect)
        var output = placed.composited(over: black).cropped(to: targetRect)

        if let overlay = overlayImage(config: config.hud, telemetry: telemetry, now: now) {
            let overlayScale = min(safeRect.width / designSize.width, safeRect.height / designSize.height)
            let overlayOffsetX = safeRect.midX - designSize.width * overlayScale * 0.5
            let overlayOffsetY = safeRect.midY - designSize.height * overlayScale * 0.5
            let overlayTransform = CGAffineTransform(
                a: overlayScale, b: 0, c: 0, d: overlayScale,
                tx: overlayOffsetX, ty: overlayOffsetY
            )
            let overlayCI = CIImage(cgImage: overlay).transformed(by: overlayTransform).cropped(to: safeRect)
            output = overlayCI.composited(over: output).cropped(to: targetRect)
        }

        guard let destination = makeDestinationPixelBuffer(width: width, height: height) else { return nil }
        ciContext.render(output, to: destination, bounds: targetRect, colorSpace: colorSpace)
        return destination
    }

    // MARK: - Orientation

    private func applyOrientation(from sampleBuffer: CMSampleBuffer, to image: CIImage) -> CIImage {
        guard
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]],
            let raw = attachments.first?["RPVideoSampleOrientationKey" as CFString] as? NSNumber,
            let orientation = CGImagePropertyOrientation(rawValue: raw.uint32Value)
        else {
            return image
        }
        return image.oriented(orientation)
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

    /// Largest axis-aligned rectangle of the dashboard that is not covered by the firmware's
    /// top status bar or upper-right floating widget (speed / power / battery). Returned in
    /// CoreImage bottom-left coordinates. For ZEEHO models (no keepouts) this is the full canvas.
    private func safeContentRect(in targetRect: CGRect, config: MirrorStreamConfig) -> CGRect {
        guard config.avoidDashboardKeepouts else { return targetRect }
        let sp = config.model.screenProfile
        let sx = targetRect.width / max(1, CGFloat(sp.width))
        let sy = targetRect.height / max(1, CGFloat(sp.height))
        let leftInset = CGFloat(sp.leftInset) * sx
        let rightInset = CGFloat(sp.rightInset) * sx
        let topInset = CGFloat(sp.topInset) * sy
        let bottomInset = CGFloat(sp.bottomInset) * sy
        let contentTopLeft = CGRect(
            x: targetRect.minX + leftInset,
            y: targetRect.minY + topInset,
            width: max(1, targetRect.width - leftInset - rightInset),
            height: max(1, targetRect.height - topInset - bottomInset)
        )
        var safeTopLeft = contentTopLeft

        if let keepout = sp.floatingKeepout, sp.floatingAnchor == .topRight {
            let keepoutX = targetRect.minX + CGFloat(keepout.x) * sx
            let keepoutTop = targetRect.minY + CGFloat(keepout.y) * sy
            let keepoutBottom = keepoutTop + CGFloat(keepout.height) * sy
            let leftRect = CGRect(
                x: contentTopLeft.minX,
                y: contentTopLeft.minY,
                width: max(0, keepoutX - contentTopLeft.minX),
                height: contentTopLeft.height
            )
            let belowTop = max(contentTopLeft.minY, keepoutBottom)
            let belowRect = CGRect(
                x: contentTopLeft.minX,
                y: belowTop,
                width: contentTopLeft.width,
                height: max(0, contentTopLeft.maxY - belowTop)
            )
            let leftArea = leftRect.width * leftRect.height
            let belowArea = belowRect.width * belowRect.height
            if leftRect.width > 1, leftRect.height > 1, leftArea >= belowArea {
                safeTopLeft = leftRect
            } else if belowRect.width > 1, belowRect.height > 1 {
                safeTopLeft = belowRect
            }
        }

        let hasKeepout = sp.topInset > 0 || sp.bottomInset > 0 || sp.leftInset > 0 || sp.rightInset > 0 || sp.floatingKeepout != nil
        if hasKeepout {
            let inset = safeTopLeft.insetBy(dx: 4, dy: 4)
            if inset.width > 1, inset.height > 1 {
                safeTopLeft = inset
            } else {
                safeTopLeft = contentTopLeft
            }
        }
        return CGRect(
            x: safeTopLeft.minX,
            y: targetRect.maxY - safeTopLeft.maxY,
            width: safeTopLeft.width,
            height: safeTopLeft.height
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

    // MARK: - HUD overlay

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
