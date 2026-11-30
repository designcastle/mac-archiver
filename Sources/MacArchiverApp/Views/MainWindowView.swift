import AppKit
import MacArchiverCore
import SwiftUI
import UniformTypeIdentifiers

struct MainWindowView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        ZStack {
            MacArchiverTheme.windowGradient
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TopChromeBar()

                if let banner = state.banner {
                    StatusBannerView(banner: banner) {
                        if let url = banner.revealURL {
                            state.revealInFinder(url)
                        }
                    } onDismiss: {
                        withAnimation(.easeOut(duration: 0.15)) {
                            state.banner = nil
                        }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                Group {
                    switch state.mode {
                    case .compress:
                        CompressView()
                    case .extract:
                        ExtractView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if state.showConsole {
                    CLIConsoleDrawer()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            if state.isBusy {
                ProgressOverlayView(
                    title: state.busyTitle,
                    detail: state.busyDetail,
                    fraction: state.progressFraction,
                    onCancel: {
                        state.cancelActiveOperation()
                    }
                )
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $state.showPasswordSheet) {
            PasswordSheetView()
                .environment(appState)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $state.showSettingsSheet) {
            SettingsAndToolsView()
                .environment(appState)
                .preferredColorScheme(.dark)
        }
    }
}

private struct StatusBannerView: View {
    let banner: StatusBanner
    let onReveal: () -> Void
    let onDismiss: () -> Void

    private var iconName: String {
        switch banner.style {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    private var accentColor: Color {
        switch banner.style {
        case .success: return .green
        case .info: return MacArchiverTheme.icyBlue
        case .error: return .red
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: iconName)
                    .font(.title3)
                    .foregroundStyle(accentColor)

                VStack(alignment: .leading, spacing: 1) {
                    Text(banner.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                    if let detail = banner.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(MacArchiverTheme.textSecondary)
                            .lineLimit(2)
                    }
                }

                Spacer()

                if banner.revealURL != nil {
                    Button("Reveal in Finder", action: onReveal)
                        .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                }

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(accentColor.opacity(0.14))

            EtchedDivider(.horizontal)
        }
    }
}

enum DropURLHelper {
    static func extractFileURLs(
        from providers: [NSItemProvider],
        completion: @escaping @MainActor ([URL]) -> Void
    ) {
        let group = DispatchGroup()
        final class CollectedURLs: @unchecked Sendable {
            private let lock = NSLock()
            var urls: [URL] = []
            func append(_ url: URL) {
                lock.lock()
                urls.append(url)
                lock.unlock()
            }
        }
        let box = CollectedURLs()

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    box.append(url)
                } else if let url = item as? URL {
                    box.append(url)
                }
            }
        }

        group.notify(queue: .main) {
            let urls = box.urls
            Task { @MainActor in
                completion(urls)
            }
        }
    }
}
