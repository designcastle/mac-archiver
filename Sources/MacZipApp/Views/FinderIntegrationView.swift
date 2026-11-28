import AppKit
import MacZipCore
import SwiftUI

struct FinderIntegrationView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(MacZipTheme.icyBlue.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 20))
                        .foregroundStyle(MacZipTheme.icyBlueBright)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Finder Integration")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(MacZipTheme.textPrimary)
                    Text("Use Mac Zip directly from Finder's right-click menu, Open With, and Dock.")
                        .font(.subheadline)
                        .foregroundStyle(MacZipTheme.textSecondary)
                }

                Spacer()
            }

            EtchedDivider(.horizontal)

            // Section 1: Open With & Dock
            VStack(alignment: .leading, spacing: 8) {
                Label("Open With & Dock Drop", systemImage: "doc.zipper")
                    .font(.headline)
                    .foregroundStyle(MacZipTheme.textPrimary)

                Text("Mac Zip registers as a handler for .zip archives (public.zip-archive) and custom maczip:// handoff links.")
                    .font(.caption)
                    .foregroundStyle(MacZipTheme.textSecondary)

                HStack {
                    Button("Re-register App with Finder") {
                        appState.registerCurrentAppBundleWithFinder()
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))

                    Text("Bundle: \(Bundle.main.bundleURL.lastPathComponent)")
                        .font(.caption2)
                        .foregroundStyle(MacZipTheme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MacZipTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))

            // Section 2: Finder Quick Actions
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Finder Quick Actions (~/Library/Services)", systemImage: "bolt.circle.fill")
                        .font(.headline)
                        .foregroundStyle(MacZipTheme.textPrimary)
                    Spacer()
                    Text(appState.finderManager.areAllQuickActionsInstalled ? "All Installed" : "Not Installed")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appState.finderManager.areAllQuickActionsInstalled ? .green : .orange)
                }

                ForEach(appState.quickActionStatuses) { status in
                    HStack(spacing: 10) {
                        Image(systemName: status.isInstalled ? "checkmark.circle.fill" : "circle.dashed")
                            .foregroundStyle(status.isInstalled ? .green : MacZipTheme.textTertiary)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(status.definition.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(MacZipTheme.textPrimary)
                            Text(status.definition.description)
                                .font(.caption)
                                .foregroundStyle(MacZipTheme.textSecondary)
                        }
                        Spacer()
                    }
                }

                HStack(spacing: 10) {
                    Button("Install / Update Quick Actions") {
                        appState.installQuickActions()
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .bright, compact: true))

                    Button("Remove Quick Actions", role: .destructive) {
                        appState.uninstallQuickActions()
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                    .disabled(!appState.quickActionStatuses.contains(where: \.isInstalled))

                    Spacer()

                    Button("Extensions Settings…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                }
                .padding(.top, 4)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MacZipTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))

            // Section 3: Services Menu
            VStack(alignment: .leading, spacing: 6) {
                Label("Finder Services Menu", systemImage: "ellipsis.circle")
                    .font(.headline)
                    .foregroundStyle(MacZipTheme.textPrimary)
                Text("macOS also exposes Compress, Compress & Encrypt, Extract, and Extract Here under Finder → Services. If an item does not appear immediately, toggle it in System Settings → Keyboard → Keyboard Shortcuts → Services.")
                    .font(.caption)
                    .foregroundStyle(MacZipTheme.textSecondary)
            }

            HStack {
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 560)
        .background(MacZipTheme.inspectorFill)
    }
}
