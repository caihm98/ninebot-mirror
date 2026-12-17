// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

package com.zyfzsi.ninebotmirror

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import com.zyfzsi.ninebotdash.core.ble.VehicleBLETelemetry
import com.zyfzsi.ninebotdash.core.stream.NinebotDashboardModel
import com.zyfzsi.ninebotdash.core.telemetry.TirePressureReading
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

data class MirrorLayout(val safe: RectF, val hud: RectF)

object MirrorCompositor {
    fun layoutFor(model: NinebotDashboardModel, avoidKeepouts: Boolean): MirrorLayout {
        val full = RectF(0f, 0f, model.width.toFloat(), model.height.toFloat())
        if (!avoidKeepouts || model.brand == com.zyfzsi.ninebotdash.core.telemetry.DashboardBrand.ZEEHO) {
            val dockW = full.width() * 0.26f
            return MirrorLayout(full, RectF(full.right - dockW + 4f, 4f, full.right - 4f, full.bottom - 4f))
        }
        return when (model) {
            NinebotDashboardModel.FIVE_INCH -> MirrorLayout(
                RectF(4f, 48f, 638f, 476f),
                RectF(646f, 264f, 840f, 476f)
            )
            NinebotDashboardModel.FOUR_THREE_INCH -> MirrorLayout(
                RectF(4f, 32f, 344f, 268f),
                RectF(352f, 156f, 476f, 268f)
            )
            NinebotDashboardModel.SEVEN_INCH -> MirrorLayout(
                RectF(4f, 62f, 740f, 596f),
                RectF(748f, 336f, 1020f, 596f)
            )
            else -> MirrorLayout(full, RectF(full.right - full.width() * 0.26f + 4f, 4f, full.right - 4f, full.bottom - 4f))
        }
    }

    /** Owns [source]: the compositor recycles it and returns a new target bitmap. */
    fun compose(
        source: Bitmap,
        settings: MirrorSettings,
        telemetry: VehicleBLETelemetry,
        hudAllowed: Boolean
    ): Bitmap {
        val model = settings.targetModel
        var working = orient(source, settings)
        val manualDegrees = ((settings.manualRotationDegrees % 360) + 360) % 360
        if (manualDegrees != 0) {
            val rotated = rotateBitmap(working, manualDegrees.toFloat())
            if (rotated !== working) {
                working.recycle()
                working = rotated
            }
        }
        val target = Bitmap.createBitmap(model.width, model.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(target)
        canvas.drawColor(Color.BLACK)
        val layout = layoutFor(model, settings.avoidDashboardKeepouts)

        drawSource(
            canvas,
            working,
            layout.safe,
            settings.fitMode == "fill",
            settings.contentZoom,
            settings.contentOffsetX,
            settings.contentOffsetY
        )
        if (working !== target) working.recycle()

        val idle = settings.hudAutoHideIdle && (telemetry.speedKmh ?: 0.0) < 2.0
        val modules = settings.hudModules.take(3)
        if (settings.hudEnabled && hudAllowed && !idle && modules.isNotEmpty()) {
            drawHud(canvas, layout.hud, modules, telemetry, settings.hudStyle)
        }
        return target
    }

    private fun orient(source: Bitmap, settings: MirrorSettings): Bitmap {
        val wantsLandscape = settings.orientationMode == "landscape"
        val wantsPortrait = settings.orientationMode == "portrait"
        if (!wantsLandscape && !wantsPortrait) return source
        val currentlyLandscape = source.width > source.height
        val needsLandscape = wantsLandscape && !currentlyLandscape
        val needsPortrait = wantsPortrait && currentlyLandscape
        if (!needsLandscape && !needsPortrait) return source
        val degrees = if (settings.rotationDirection == "counterClockwise") -90f else 90f
        val rotated = rotateBitmap(source, degrees)
        if (rotated !== source) source.recycle()
        return rotated
    }

    private fun rotateBitmap(source: Bitmap, degrees: Float): Bitmap {
        if (degrees % 360f == 0f) return source
        val matrix = Matrix().apply { postRotate(degrees) }
        return Bitmap.createBitmap(source, 0, 0, source.width, source.height, matrix, true)
    }

    private fun drawSource(
        canvas: Canvas,
        source: Bitmap,
        safe: RectF,
        fill: Boolean,
        zoom: Float,
        offsetX: Float,
        offsetY: Float
    ) {
        if (source.width <= 0 || source.height <= 0) return
        val scaleX = safe.width() / source.width
        val scaleY = safe.height() / source.height
        val base = if (fill) max(scaleX, scaleY) else min(scaleX, scaleY)
        val scale = base * zoom.coerceIn(0.5f, 2.5f)
        val destW = source.width * scale
        val destH = source.height * scale
        val centerX = safe.centerX() + offsetX.coerceIn(-0.35f, 0.35f) * safe.width()
        val centerY = safe.centerY() + offsetY.coerceIn(-0.35f, 0.35f) * safe.height()
        val dest = RectF(
            centerX - destW / 2f,
            centerY - destH / 2f,
            centerX + destW / 2f,
            centerY + destH / 2f
        )
        val paint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
        canvas.save()
        canvas.clipRect(safe)
        canvas.drawBitmap(source, Rect(0, 0, source.width, source.height), dest, paint)
        canvas.restore()
    }

    private fun drawHud(
        canvas: Canvas,
        hud: RectF,
        modules: List<String>,
        telemetry: VehicleBLETelemetry,
        style: String
    ) {
        val count = modules.size
        val pad = 5f
        val gap = 4f
        val usableH = hud.height() - pad * 2
        val cardH = (usableH - gap * (count - 1)) / count
        val accent = when (style) {
            "night" -> Color.rgb(255, 183, 77)
            "racing" -> Color.rgb(43, 232, 255)
            else -> Color.rgb(42, 217, 255)
        }
        val bg = when (style) {
            "racing" -> Color.argb(220, 5, 10, 18)
            "night" -> Color.argb(220, 22, 17, 8)
            else -> Color.argb(200, 6, 10, 16)
        }
        val cardPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = bg }
        val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(80, Color.red(accent), Color.green(accent), Color.blue(accent))
            this.style = Paint.Style.STROKE
            strokeWidth = 1.5f
        }
        var y = hud.top + pad
        for (module in modules) {
            val rect = RectF(hud.left + pad, y, hud.right - pad, y + cardH)
            canvas.drawRoundRect(rect, 9f, 9f, cardPaint)
            canvas.drawRoundRect(rect, 9f, 9f, strokePaint)
            val content = moduleContent(module, telemetry)
            val titleSize = if (count == 1) 17f else if (count == 2) 13f else 10.5f
            val valueSize = if (count == 1) 42f else if (count == 2) 30f else 22f
            val textLeft = rect.left + 8f
            val textWidth = rect.width() - 16f
            drawFittedText(canvas, content.title, textLeft, rect.top + 6f + titleSize, textWidth, titleSize,
                Color.argb(210, 210, 220, 230), bold = false)
            val valueTop = rect.top + 8f + titleSize + valueSize
            drawFittedText(canvas, content.value, textLeft, min(valueTop, rect.bottom - 6f), textWidth, valueSize,
                content.color, bold = true)
            if (content.detail != null && count <= 2) {
                drawFittedText(canvas, content.detail, textLeft, rect.bottom - 5f, textWidth, 10f,
                    Color.argb(180, 190, 205, 220), bold = false)
            }
            y += cardH + gap
        }
    }

    private fun drawFittedText(
        canvas: Canvas,
        text: String,
        x: Float,
        baseline: Float,
        maxWidth: Float,
        preferredSize: Float,
        color: Int,
        bold: Boolean
    ) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color
            textSize = preferredSize
            typeface = if (bold) Typeface.create(Typeface.DEFAULT, Typeface.BOLD) else Typeface.DEFAULT
        }
        val measured = paint.measureText(text)
        if (measured > maxWidth && measured > 0f) {
            paint.textSize = preferredSize * (maxWidth / measured)
        }
        canvas.drawText(text, x, baseline, paint)
    }

    private data class HudContent(val title: String, val value: String, val detail: String? = null, val color: Int = Color.WHITE)

    private fun moduleContent(module: String, t: VehicleBLETelemetry): HudContent {
        return when (module) {
            "speed" -> HudContent("真实车速", t.speedKmh?.let { "${it.roundToInt()} km/h" } ?: "--")
            "power" -> HudContent("功率", powerText(t.powerWatts))
            "tirePressure" -> {
                val f = t.tirePressure.frontPressureBar
                val r = t.tirePressure.rearPressureBar
                if (f == null && r == null) HudContent("胎压", "--", "前 / 后")
                else HudContent("胎压", "${f?.let { "%.2f".format(it) } ?: "--"} / ${r?.let { "%.2f".format(it) } ?: "--"} bar", "前 / 后")
            }
            "battery" -> HudContent("电量", t.batteryPercent?.let { "$it%" } ?: "--")
            "range" -> HudContent("剩余续航", t.preferredRangeKm?.let { "${it.roundToInt()} km" } ?: "--")
            "gear" -> HudContent("档位", t.gearReading.label.ifBlank { "--" })
            "tripDistance" -> HudContent("本次里程", t.tripDistanceKm?.let { "%.1f km".format(it) } ?: "--")
            "tripDuration" -> HudContent("骑行时长", durationText(t.tripDurationSec))
            "voltage" -> HudContent("电池电压", t.packVoltageVolts?.let { "%.1f V".format(it) } ?: "--")
            "maxSpeed" -> HudContent("本程极速", t.tripMaxSpeedKmh?.let { "${it.roundToInt()} km/h" } ?: "--")
            "tireTemperature" -> {
                val f = t.tirePressure.frontTemperatureC
                val r = t.tirePressure.rearTemperatureC
                if (f == null && r == null) HudContent("胎温", "--", "前 / 后")
                else HudContent("胎温", "${f?.roundToInt() ?: "--"} / ${r?.roundToInt() ?: "--"} ℃", "前 / 后")
            }
            else -> HudContent(module, "--")
        }
    }

    fun demoTelemetry(nowSec: Double = System.currentTimeMillis() / 1000.0): VehicleBLETelemetry {
        val t = nowSec
        val speed = max(8.0, 26.0 + 9.0 * kotlin.math.sin(t * 0.55))
        val power = 520.0 + 360.0 * kotlin.math.sin(t * 0.75 + 0.6)
        val cycle = ((t / 8.0).toInt()) % 12
        val pct = 88 - cycle * 2
        val range = max(8.0, 58.0 - cycle * 4.2)
        val elapsed = t % 3600.0
        return VehicleBLETelemetry(
            speedKmh = speed,
            powerWatts = power,
            peakPowerWatts = 780.0,
            batteryPercent = pct,
            packVoltageVolts = 52.4 + 0.4 * kotlin.math.sin(t * 0.3),
            estimatedRangeKm = range,
            remainingRangeKm = range,
            tripMaxSpeedKmh = 58.0,
            tripDistanceKm = 12.6 + elapsed / 600.0,
            tripDurationSec = 1260.0 + elapsed,
            tirePressure = TirePressureReading(
                frontPressureBar = 2.20,
                frontTemperatureC = 28.0 + 2.0 * kotlin.math.sin(t * 0.2),
                rearPressureBar = 2.40,
                rearTemperatureC = 31.0 + 2.0 * kotlin.math.sin(t * 0.22 + 0.4)
            )
        )
    }

    private fun powerText(watts: Double?): String {
        if (watts == null) return "--"
        val abs = kotlin.math.abs(watts)
        val value = if (abs >= 1000) "%.1f kW".format(abs / 1000.0) else "${abs.roundToInt()} W"
        return if (watts < -30) "回收 $value" else value
    }

    private fun durationText(seconds: Double?): String {
        if (seconds == null || !seconds.isFinite() || seconds < 0) return "--"
        val total = seconds.toInt()
        return if (total >= 3600) "%d:%02d:%02d".format(total / 3600, (total % 3600) / 60, total % 60)
        else "%02d:%02d".format(total / 60, total % 60)
    }
}
