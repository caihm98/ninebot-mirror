// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import SwiftUI

@main
struct NinebotMirrorApp: App {
    var body: some Scene {
        WindowGroup {
            MirrorRootView()
        }
    }
}
#endif
