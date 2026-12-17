// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import SwiftUI

enum MirrorTheme {
    static let bg = Color(red: 0.035, green: 0.047, blue: 0.075)
    static let surface = Color(red: 0.075, green: 0.094, blue: 0.137)
    static let surfaceHigh = Color(red: 0.105, green: 0.129, blue: 0.180)
    static let border = Color.white.opacity(0.10)
    static let accent = Color(red: 0.16, green: 0.84, blue: 1.0)
    static let accentText = Color(red: 0.46, green: 0.91, blue: 1.0)
    static let green = Color(red: 0.28, green: 0.86, blue: 0.55)
    static let amber = Color(red: 1.0, green: 0.72, blue: 0.26)
    static let red = Color(red: 1.0, green: 0.35, blue: 0.32)
    static let purple = Color(red: 0.69, green: 0.52, blue: 1.0)
    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.64)
    static let textTertiary = Color.white.opacity(0.40)
    static let onAccent = Color(red: 0.02, green: 0.06, blue: 0.08)
    static let cardRadius: CGFloat = 20
    static let smallRadius: CGFloat = 12
}
#endif
