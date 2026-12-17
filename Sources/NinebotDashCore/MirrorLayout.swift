// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

import CoreGraphics
import Foundation

public extension DashScreenProfile {
    /// Largest axis-aligned rectangle of the dashboard usable by NinebotMirror, in top-left origin
    /// coordinates matching `DashScreenProfile` (points/pixels for vehicle casting). The top status
    /// bar and upper-right firmware widget are excluded; ZEEHO profiles without keepouts return
    /// the full canvas. A 4 pt safety margin is applied only when native keepouts exist.
    var mirrorSafeContentRectTopLeft: CGRect {
        let fullW = CGFloat(width)
        let fullH = CGFloat(height)
        let content = CGRect(
            x: CGFloat(leftInset),
            y: CGFloat(topInset),
            width: max(1, fullW - CGFloat(leftInset) - CGFloat(rightInset)),
            height: max(1, fullH - CGFloat(topInset) - CGFloat(bottomInset))
        )
        var safe = content

        if let keepout = floatingKeepout, floatingAnchor == .topRight {
            let leftRect = CGRect(
                x: content.minX,
                y: content.minY,
                width: max(0, CGFloat(keepout.x) - content.minX),
                height: content.height
            )
            let belowTop = max(content.minY, CGFloat(keepout.y + keepout.height))
            let belowRect = CGRect(
                x: content.minX,
                y: belowTop,
                width: content.width,
                height: max(0, content.maxY - belowTop)
            )
            let leftArea = leftRect.width * leftRect.height
            let belowArea = belowRect.width * belowRect.height
            if leftRect.width > 1, leftRect.height > 1, leftArea >= belowArea {
                safe = leftRect
            } else if belowRect.width > 1, belowRect.height > 1 {
                safe = belowRect
            }
        }

        let hasKeepout = topInset > 0 || bottomInset > 0 || leftInset > 0 || rightInset > 0 || floatingKeepout != nil
        if hasKeepout {
            let inset = safe.insetBy(dx: 4, dy: 4)
            if inset.width > 1, inset.height > 1 {
                safe = inset
            } else {
                safe = content
            }
        }
        return safe
    }
}
