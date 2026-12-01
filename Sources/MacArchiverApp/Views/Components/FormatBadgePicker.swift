import MacArchiverCore
import SwiftUI

struct FormatBadgePicker: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings
    @State private var showPopover = false
    @State private var isHovered = false

    var body: some View {
        Button {
            appState.refreshTools()
            showPopover.toggle()
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    if appState.selectedFormat == .zip, let badge = AppAssets.image(named: "zip_badge_icon") {
                        Image(nsImage: badge)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 44, height: 48)
                    } else {
                        DynamicMetallicBadge(badgeText: appState.selectedFormat.shortBadge)
                    }
                }
                .shadow(color: (isHovered || showPopover) ? MacArchiverTheme.icyBlue.opacity(0.35) : .black.opacity(0.45), radius: 6, y: 2)

                HStack(spacing: 2) {
                    Text(appState.selectedFormat.shortBadge)
                        .font(.system(size: 9, weight: .bold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7.5, weight: .bold))
                }
                .foregroundStyle(isHovered || showPopover ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textSecondary)
            }
            .padding(4)
            .background(
                (isHovered || showPopover) ? MacArchiverTheme.hoverFill : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Choose archive format (\(appState.selectedFormat.displayName))")
        .popover(isPresented: $showPopover, arrowEdge: .leading) {
            FormatPickerPopover(selectedFormat: appState.selectedFormat, toolSnapshot: appState.toolSnapshot) { chosen in
                appState.selectFormat(chosen)
                showPopover = false
            } onOpenTools: {
                showPopover = false
                appState.settingsTab = .tools
                appState.refreshTools()
                appState.refreshFinderStatuses()
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
            .preferredColorScheme(appState.appearanceMode.preferredColorScheme)
        }
    }
}

private struct DynamicMetallicBadge: View {
    let badgeText: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [MacArchiverTheme.badgeBgTop, MacArchiverTheme.badgeBgBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 40, height: 46)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                )

            VStack(spacing: 4) {
                Rectangle()
                    .fill(Color(white: 0.25).opacity(0.7))
                    .frame(width: 6, height: 14)
                    .overlay(
                        VStack(spacing: 2) {
                            ForEach(0..<4, id: \.self) { _ in
                                Rectangle().fill(Color.white.opacity(0.75)).frame(height: 1)
                            }
                        }
                    )

                Text(badgeText)
                    .font(.system(size: badgeText.count > 3 ? 9.5 : 11.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(MacArchiverTheme.badgeText)
            }
        }
    }
}

private struct FormatPickerPopover: View {
    let selectedFormat: ArchiveFormat
    let toolSnapshot: ToolRegistrySnapshot
    let onSelect: (ArchiveFormat) -> Void
    let onOpenTools: () -> Void

    @State private var hoveredFormat: ArchiveFormat? = nil

    private let categories: [FormatCategory] = [.popularNative, .unixNative, .appleNative, .enhancedOptional]

    private var activeFormat: ArchiveFormat {
        hoveredFormat ?? selectedFormat
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Archive Format")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)
                Spacer()
                Button("Manage Tools…", action: onOpenTools)
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(MacArchiverTheme.icyBlueBright)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(MacArchiverTheme.chromeBottom)

            EtchedDivider(.horizontal)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(categories) { category in
                        let formats = ArchiveFormat.creatableFormats.filter { $0.category == category }
                        if !formats.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(category.title.uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .tracking(0.6)
                                    .foregroundStyle(MacArchiverTheme.textTertiary)

                                ForEach(formats) { fmt in
                                    FormatRowButton(
                                        format: fmt,
                                        isSelected: fmt == selectedFormat,
                                        isHighlighted: fmt == hoveredFormat,
                                        statusPill: statusPill(for: fmt),
                                        onHoverChanged: { hovering in
                                            withAnimation(.easeOut(duration: 0.12)) {
                                                if hovering {
                                                    hoveredFormat = fmt
                                                } else if hoveredFormat == fmt {
                                                    hoveredFormat = nil
                                                }
                                            }
                                        },
                                        action: {
                                            onSelect(fmt)
                                        }
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: 335)

            EtchedDivider(.horizontal)

            FormatGuideFooter(format: activeFormat)
        }
        .frame(width: 400)
        .background(MacArchiverTheme.inspectorFill)
    }

    private func statusPill(for fmt: ArchiveFormat) -> (text: String, color: Color) {
        switch fmt {
        case .sevenZip:
            return toolSnapshot.isInstalled(.sevenZip)
                ? ("7zz Ready", .green)
                : ("Built-in (No Enc)", MacArchiverTheme.icyBlue)
        case .rar:
            return toolSnapshot.canCreateRar
                ? ("rar Ready", .green)
                : ("Needs rar", .orange)
        default:
            return ("Built-in", .green)
        }
    }
}

private struct FormatGuideFooter: View {
    let format: ArchiveFormat

    var body: some View {
        let guide = format.guide

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(format.shortBadge)
                    .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                    .foregroundStyle(MacArchiverTheme.icyBlueBright)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(MacArchiverTheme.icyBlue.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))

                Text(format.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)

                Spacer()

                Text("Best for: \(guide.bestFor)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MacArchiverTheme.icyBlueBright)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(MacArchiverTheme.icyBlue.opacity(0.14), in: Capsule())
            }

            Text(guide.summary)
                .font(.system(size: 11))
                .foregroundStyle(MacArchiverTheme.textSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 34, alignment: .topLeading)

            HStack(spacing: 10) {
                GuideChip(icon: "gauge.with.needle", label: guide.speed)
                GuideChip(icon: "arrow.down.right.and.arrow.up.left", label: "\(guide.sizeRatio) Ratio")
                GuideChip(icon: "desktopcomputer", label: guide.compatibility)
                Spacer()
            }
        }
        .padding(12)
        .background(MacArchiverTheme.recessedFill.opacity(0.85))
    }
}

private struct GuideChip: View {
    let icon: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5))
                .foregroundStyle(MacArchiverTheme.icyBlue)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(MacArchiverTheme.textPrimary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 0.8))
    }
}

private struct FormatRowButton: View {
    let format: ArchiveFormat
    let isSelected: Bool
    let isHighlighted: Bool
    let statusPill: (text: String, color: Color)
    let onHoverChanged: (Bool) -> Void
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(format.shortBadge)
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle((isSelected || isHighlighted) ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textPrimary)
                    .frame(width: 40, height: 24)
                    .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 5))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder((isSelected || isHighlighted) ? MacArchiverTheme.icyBlue.opacity(0.6) : MacArchiverTheme.borderSubtle, lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(format.displayName) (.\(format.primaryExtension))")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                        .lineLimit(1)
                    Text(format.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(statusPill.text)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(statusPill.color)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(statusPill.color.opacity(0.14), in: Capsule())
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                isSelected
                    ? MacArchiverTheme.icyBlue.opacity(0.16)
                    : (isHighlighted ? MacArchiverTheme.hoverFill : MacArchiverTheme.cardFill.opacity(0.55)),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? MacArchiverTheme.icyBlue.opacity(0.55)
                            : (isHighlighted ? MacArchiverTheme.icyBlue.opacity(0.30) : MacArchiverTheme.borderSubtle),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover(perform: onHoverChanged)
        .help("\(format.displayName) — \(format.guide.summary)")
    }
}
