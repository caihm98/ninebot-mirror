// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import Foundation
#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

/// A saved vehicle credential profile. Multiple profiles live encrypted in the app's independent
/// Keychain service; switching a profile copies its credentials to the legacy single-credential
/// account used by the broadcast bridge.
struct MirrorVehicleProfile: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var credentials: NinebotBLECredentials
}
#endif
