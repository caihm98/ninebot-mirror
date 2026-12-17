// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import ReplayKit
import SwiftUI
import UIKit

/// Starts the "NinebotMirror 投屏" ReplayKit broadcast through a *visible* system broadcast
/// picker button. Keeping `RPSystemBroadcastPickerView` visible and at normal alpha is important:
/// a nearly transparent overlay can lose the system button's touch area on some iOS versions.
/// The system picker owns the actual start confirmation (and tapping it opens the extension list).
struct SystemBroadcastPickerButton: View {
    var title: String = "开始系统录屏"
    var systemImage: String = "record.circle"

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(MirrorTheme.accentText)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MirrorTheme.textPrimary)
                Text("点右侧系统录屏图标；也可从控制中心长按录屏启动")
                    .font(.caption2)
                    .foregroundStyle(MirrorTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            SystemBroadcastPickerRepresentable(preferredExtension: nil)
                .frame(width: 46, height: 46)
                .background(MirrorTheme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(MirrorTheme.accent.opacity(0.50), lineWidth: 1)
                )
                .accessibilityLabel("打开系统录屏广播列表")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(MirrorTheme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: MirrorTheme.smallRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MirrorTheme.smallRadius, style: .continuous)
                .stroke(MirrorTheme.accent.opacity(0.28), lineWidth: 1)
        )
    }
}

private struct SystemBroadcastPickerRepresentable: UIViewRepresentable {
    let preferredExtension: String?

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 46, height: 46))
        picker.preferredExtension = preferredExtension
        picker.showsMicrophoneButton = false
        picker.backgroundColor = .clear
        picker.isUserInteractionEnabled = true
        return picker
    }

    func updateUIView(_ picker: RPSystemBroadcastPickerView, context: Context) {
        if picker.preferredExtension != preferredExtension {
            picker.preferredExtension = preferredExtension
        }
        picker.isUserInteractionEnabled = true
    }
}
#endif
