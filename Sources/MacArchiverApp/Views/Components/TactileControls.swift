import AppKit
import MacArchiverCore
import SwiftUI

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DraggableNSView()
    }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DraggableNSView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}

struct TopChromeBar: View {
    @Environment(AppState.self) private var appState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var state = appState

        ZStack {
            MacArchiverTheme.chromeGradient
            WindowDragArea()

            HStack(spacing: 10) {
                Spacer().frame(width: 72)

                HStack(spacing: 4) {
                    ChromeModeTab(
                        title: "Create New Archive",
                        systemImage: "archivebox",
                        isSelected: state.mode == .compress
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            state.mode = .compress
                        }
                    }

                    ChromeModeTab(
                        title: "Inspect & Extract",
                        systemImage: "doc.zipper",
                        isSelected: state.mode == .extract
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            state.mode = .extract
                        }
                    }
                }

                Spacer()

                Text("MacArchiver")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)
                    .shadow(color: MacArchiverTheme.titleShadow, radius: 1, y: 1)
                    .allowsHitTesting(false)

                Spacer()

                ArchiveStatusWidget(
                    progress: state.statusRingProgress,
                    subtitle: state.statusSummaryText,
                    isBusy: state.isBusy
                )

                Button {
                    state.toggleLightDark(currentlyDark: colorScheme == .dark)
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: colorScheme == .dark ? "moon.fill" : "sun.max.fill")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 28, height: 26)
                            .foregroundStyle(colorScheme == .dark ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.icyBlue)

                        if state.appearanceMode == .system {
                            Circle()
                                .fill(MacArchiverTheme.icyBlue)
                                .frame(width: 5, height: 5)
                                .padding(4)
                        }
                    }
                    .background(MacArchiverTheme.recessedFill.opacity(0.9), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("Appearance: \(state.appearanceMode.title) — Click to toggle Light/Dark, right-click for System")
                .contextMenu {
                    ForEach(AppearanceMode.allCases) { mode in
                        Button {
                            state.appearanceMode = mode
                        } label: {
                            if state.appearanceMode == mode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(mode.title)
                            }
                        }
                    }
                }

                Button {
                    state.refreshTools()
                    state.refreshFinderStatuses()
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Settings")
                            .font(.system(size: 11.5, weight: .medium))
                        Circle()
                            .fill(state.finderManager.areAllQuickActionsInstalled ? Color.green : Color.orange)
                            .frame(width: 6, height: 6)
                            .shadow(color: (state.finderManager.areAllQuickActionsInstalled ? Color.green : Color.orange).opacity(0.7), radius: 3)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .foregroundStyle(MacArchiverTheme.textPrimary)
                    .background(MacArchiverTheme.recessedFill.opacity(0.9), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help("Open Settings — General, Formats & Tools, and Finder Integration (⌘,)")

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        state.showConsole.toggle()
                    }
                } label: {
                    Image(systemName: state.showConsole ? "terminal.fill" : "terminal")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 28, height: 26)
                        .foregroundStyle(state.showConsole ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textSecondary)
                        .background(
                            (state.showConsole ? MacArchiverTheme.icyBlue.opacity(0.16) : MacArchiverTheme.recessedFill.opacity(0.9)),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(state.showConsole ? MacArchiverTheme.icyBlue.opacity(0.5) : MacArchiverTheme.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help("Toggle live native CLI console (⌘L)")
            }
            .padding(.trailing, 14)
        }
        .frame(height: 64)
        .overlay(alignment: .bottom) {
            EtchedDivider(.horizontal)
        }
    }
}

private struct ChromeModeTab: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSelected ? MacArchiverTheme.icyBlueBright : (isHovered ? MacArchiverTheme.textPrimary : MacArchiverTheme.textSecondary))
                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? MacArchiverTheme.textPrimary : MacArchiverTheme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [MacArchiverTheme.activeTabTop, MacArchiverTheme.activeTabBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(MacArchiverTheme.borderStrong, lineWidth: 1)
                        )
                        .shadow(color: MacArchiverTheme.dividerDark.opacity(0.75), radius: 3, y: 1)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(MacArchiverTheme.hoverFill)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct ArchiveStatusWidget: View {
    let progress: Double
    let subtitle: String
    let isBusy: Bool

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .stroke(MacArchiverTheme.borderStrong, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: max(0.04, min(1.0, progress)))
                    .stroke(
                        AngularGradient(
                            colors: [MacArchiverTheme.icyBlue, MacArchiverTheme.icyBlueBright, MacArchiverTheme.icyBlue],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: MacArchiverTheme.icyBlue.opacity(isBusy || progress > 0.05 ? 0.55 : 0.15), radius: 4)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text("Archive Status")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(MacArchiverTheme.recessedFill)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [MacArchiverTheme.icyBlue, MacArchiverTheme.icyBlueBright],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, geo.size.width * max(0.05, min(1.0, progress))))
                    }
                }
                .frame(width: 92, height: 4)

                Text(subtitle)
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(MacArchiverTheme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(MacArchiverTheme.recessedFill.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1)
        )
    }
}

struct BrushedMetalButtonStyle: ButtonStyle {
    enum Variant {
        case bright
        case subtle
    }

    var variant: Variant = .bright
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let top = variant == .bright ? MacArchiverTheme.steelTop : MacArchiverTheme.slateButtonTop
        let bottom = variant == .bright ? MacArchiverTheme.steelBottom : MacArchiverTheme.slateButtonBottom
        let fg = variant == .bright ? MacArchiverTheme.steelForeground : MacArchiverTheme.textPrimary

        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, compact ? 10 : 16)
            .padding(.vertical, compact ? 5 : 8)
            .background(
                LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: compact ? 6 : 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 6 : 8, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [MacArchiverTheme.borderStrong, MacArchiverTheme.dividerDark],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.18), radius: configuration.isPressed ? 1 : 3, y: configuration.isPressed ? 0 : 1.5)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct PrimaryArchiveCTAButton: View {
    let title: String
    let systemImage: String
    let isEnabled: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isEnabled ? MacArchiverTheme.ctaIconEnabled : MacArchiverTheme.textTertiary)
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(isEnabled ? MacArchiverTheme.ctaForegroundEnabled : MacArchiverTheme.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                LinearGradient(
                    colors: isEnabled
                        ? [MacArchiverTheme.ctaTop, MacArchiverTheme.ctaBottom]
                        : [MacArchiverTheme.ctaDisabledTop, MacArchiverTheme.ctaDisabledBottom],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isEnabled
                            ? (isHovered ? MacArchiverTheme.icyBlueBright.opacity(0.85) : MacArchiverTheme.icyBlue.opacity(0.50))
                            : MacArchiverTheme.borderSubtle,
                        lineWidth: 1.2
                    )
            )
            .shadow(
                color: isEnabled ? MacArchiverTheme.icyBlue.opacity(isHovered ? 0.35 : 0.18) : .clear,
                radius: isHovered ? 10 : 6
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovered = $0 }
    }
}

struct MachinedCompressionSlider: View {
    @Binding var level: CompressionLevel
    var format: ArchiveFormat = .zip
    var isEnabled: Bool = true

    private let levels = CompressionLevel.allCases

    private var selectedIndex: Int {
        levels.firstIndex(of: level) ?? 2
    }

    private var activeBadgeText: String {
        if !isEnabled {
            return "Uncompressed"
        }
        switch format {
        case .tarZst:
            return "Zstd Level \(level.zstdLevel)"
        case .appleArchive, .appleEncryptedArchive:
            return "\(level.appleArchiveAlgorithm.uppercased())"
        default:
            return level.displayName
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let knobSize: CGFloat = 26
                let usableWidth = max(1, geo.size.width - knobSize)
                let effectiveIdx = isEnabled ? selectedIndex : 0
                let progress = CGFloat(effectiveIdx) / CGFloat(max(1, levels.count - 1))
                let knobX = usableWidth * progress

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(MacArchiverTheme.recessedFill)
                        .frame(height: 6)
                        .overlay(Capsule().strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 0.8))

                    if isEnabled {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [MacArchiverTheme.sliderFillStart, MacArchiverTheme.sliderFillEnd],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: knobX + knobSize * 0.5, height: 6)
                            .shadow(color: MacArchiverTheme.icyBlue.opacity(0.35), radius: 4)
                    }

                    HStack {
                        ForEach(0..<levels.count, id: \.self) { idx in
                            Circle()
                                .fill(isEnabled && idx <= effectiveIdx ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.borderStrong)
                                .frame(width: 4, height: 4)
                            if idx < levels.count - 1 { Spacer() }
                        }
                    }
                    .padding(.horizontal, knobSize * 0.5 - 2)

                    ZStack {
                        Circle()
                            .fill(
                                AngularGradient(
                                    colors: [
                                        Color(white: 0.95),
                                        Color(white: 0.62),
                                        Color(white: 0.88),
                                        Color(white: 0.50),
                                        Color(white: 0.95)
                                    ],
                                    center: .center
                                )
                            )
                        Circle().strokeBorder(Color.white.opacity(0.65), lineWidth: 1)
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [Color.white.opacity(0.45), Color.clear],
                                    center: .topLeading,
                                    startRadius: 1,
                                    endRadius: knobSize * 0.5
                                )
                            )
                        Circle().strokeBorder(Color.black.opacity(0.28), lineWidth: 0.8).padding(6)
                    }
                    .frame(width: knobSize, height: knobSize)
                    .shadow(color: .black.opacity(0.55), radius: 4, y: 2)
                    .offset(x: knobX)
                }
                .frame(height: knobSize)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard isEnabled else { return }
                            let clamped = min(max(0, value.location.x - knobSize * 0.5), usableWidth)
                            let fraction = clamped / usableWidth
                            let index = Int((fraction * CGFloat(levels.count - 1)).rounded())
                            let next = levels[min(max(0, index), levels.count - 1)]
                            if next != level {
                                withAnimation(.spring(response: 0.2, dampingFraction: 0.85)) {
                                    level = next
                                }
                            }
                        }
                )
            }
            .frame(height: 26)
            .opacity(isEnabled ? 1.0 : 0.45)

            HStack {
                Text("Fastest")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MacArchiverTheme.textSecondary)
                Spacer()
                Text(activeBadgeText)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isEnabled ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background((isEnabled ? MacArchiverTheme.icyBlue : MacArchiverTheme.textTertiary).opacity(0.14), in: Capsule())
                Spacer()
                Text("Maximum")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MacArchiverTheme.textSecondary)
            }
        }
    }
}

struct TactilePillToggle: View {
    @Binding var isOn: Bool
    var thumbSystemImage: String? = nil

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(
                        isOn
                            ? LinearGradient(
                                colors: [MacArchiverTheme.toggleOnTop, MacArchiverTheme.toggleOnBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [MacArchiverTheme.toggleOffTop, MacArchiverTheme.toggleOffBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
                    .frame(width: 44, height: 23)
                    .overlay(
                        Capsule()
                            .strokeBorder(isOn ? MacArchiverTheme.icyBlue.opacity(0.55) : MacArchiverTheme.borderStrong, lineWidth: 1)
                    )

                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(white: 0.94), Color(white: 0.72)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 0.7))
                        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)

                    if let thumbSystemImage {
                        Image(systemName: thumbSystemImage)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(isOn ? Color(red: 0.14, green: 0.34, blue: 0.52) : Color(white: 0.35))
                    }
                }
                .frame(width: 19, height: 19)
                .padding(2)
            }
        }
        .buttonStyle(.plain)
    }
}

struct GlowingFieldContainer<Content: View>: View {
    let isFocused: Bool
    @ViewBuilder let content: Content

    init(isFocused: Bool = false, @ViewBuilder content: () -> Content) {
        self.isFocused = isFocused
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isFocused ? MacArchiverTheme.icyBlue : MacArchiverTheme.borderSubtle,
                        lineWidth: isFocused ? 1.4 : 1
                    )
            )
            .shadow(color: isFocused ? MacArchiverTheme.icyBlue.opacity(0.28) : .clear, radius: 6)
    }
}
