import SwiftUI
import TelekinCore

/// Shown above the mappings for as long as the Accessibility grant is missing.
/// Everything can still be set up; nothing reaches macOS.
struct PermissionBanner: View {
    let grant: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            Text("Telekin can't send input to macOS until it has Accessibility access.")
            Spacer()
            Button("Grant Access…", action: grant)
                .buttonStyle(.link)
        }
        .padding(10)
        .background(.yellow.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.yellow.opacity(0.4)))
    }
}
