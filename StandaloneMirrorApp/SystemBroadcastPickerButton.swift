// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import ReplayKit
import SwiftUI
import UIKit

/// Styled entry point that wraps `RPSystemBroadcastPickerView`. Tapping it opens the system
/// broadcast picker; the user chooses "NinebotMirror 投屏" and confirms the start.
struct SystemBroadcastPickerButton: View {
    var title: String = "开始系统录屏"
    var systemImage: String = "record.circle"

    var body: some View {
        ZStack {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(MirrorTheme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(MirrorTheme.accent)
            .clipShape(RoundedRectangle(cornerRadius: MirrorTheme.smallRadius, style: .continuous))
            .allowsHitTesting(false)

            // nil preferredExtension => the system lists every installed broadcast extension.
            SystemBroadcastPickerRepresentable(preferredExtension: nil)
                .frame(width: 46, height: 46)
                .opacity(0.015)
        }
        .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
        .clipShape(RoundedRectangle(cornerRadius: MirrorTheme.smallRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }
}

private struct SystemBroadcastPickerRepresentable: UIViewRepresentable {
    let preferredExtension: String?

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: .zero)
        picker.preferredExtension = preferredExtension
        picker.showsMicrophoneButton = false
        picker.backgroundColor = .clear
        return picker
    }

    func updateUIView(_ picker: RPSystemBroadcastPickerView, context: Context) {
        if picker.preferredExtension != preferredExtension {
            picker.preferredExtension = preferredExtension
        }
    }
}
#endif
