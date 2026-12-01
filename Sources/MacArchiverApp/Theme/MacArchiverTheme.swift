import AppKit
import SwiftUI

public enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: return "Follow System"
        case .light: return "Light Mode"
        case .dark: return "Dark Mode"
        }
    }

    public var shortTitle: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public var symbolName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    public var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

public enum MacArchiverTheme {
    private static func dynamic(
        dark: @escaping @Sendable () -> NSColor,
        light: @escaping @Sendable () -> NSColor
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? dark() : light()
        })
    }

    private static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    // MARK: - Window & Chrome Surfaces
    // Dark: Obsidian Glass & Brushed Aluminum | Light: Frosted Silver & Brushed Aluminum

    public static let windowTop = dynamic(
        dark: { rgba(0.145, 0.161, 0.196) },
        light: { rgba(0.922, 0.937, 0.961) }
    )
    public static let windowBottom = dynamic(
        dark: { rgba(0.110, 0.122, 0.149) },
        light: { rgba(0.867, 0.886, 0.918) }
    )
    public static let chromeTop = dynamic(
        dark: { rgba(0.200, 0.220, 0.259) },
        light: { rgba(0.957, 0.965, 0.980) }
    )
    public static let chromeBottom = dynamic(
        dark: { rgba(0.153, 0.169, 0.204) },
        light: { rgba(0.894, 0.910, 0.937) }
    )

    public static let dropWellFill = dynamic(
        dark: { rgba(0.118, 0.133, 0.165, 0.92) },
        light: { rgba(0.973, 0.980, 0.992, 0.95) }
    )
    public static let inspectorFill = dynamic(
        dark: { rgba(0.133, 0.149, 0.184, 0.85) },
        light: { rgba(0.933, 0.945, 0.965, 0.92) }
    )
    public static let cardFill = dynamic(
        dark: { rgba(0.173, 0.192, 0.231) },
        light: { rgba(0.984, 0.988, 0.996) }
    )
    public static let recessedFill = dynamic(
        dark: { rgba(0.094, 0.106, 0.133) },
        light: { rgba(0.859, 0.882, 0.918) }
    )

    // MARK: - Accents (Icy Steel Blue)

    public static let icyBlue = dynamic(
        dark: { rgba(0.451, 0.722, 0.949) },
        light: { rgba(0.141, 0.459, 0.788) }
    )
    public static let icyBlueBright = dynamic(
        dark: { rgba(0.580, 0.808, 0.992) },
        light: { rgba(0.086, 0.376, 0.698) }
    )

    // MARK: - Machined Metal & Tactile Controls

    public static let steelTop = dynamic(
        dark: { rgba(0.86, 0.89, 0.93) },
        light: { rgba(0.99, 0.995, 1.0) }
    )
    public static let steelBottom = dynamic(
        dark: { rgba(0.62, 0.67, 0.73) },
        light: { rgba(0.83, 0.86, 0.91) }
    )
    public static let steelForeground = dynamic(
        dark: { rgba(0.08, 0.10, 0.13) },
        light: { rgba(0.098, 0.122, 0.169) }
    )

    public static let slateButtonTop = dynamic(
        dark: { rgba(0.282, 0.314, 0.369) },
        light: { rgba(0.988, 0.992, 0.998) }
    )
    public static let slateButtonBottom = dynamic(
        dark: { rgba(0.204, 0.227, 0.275) },
        light: { rgba(0.894, 0.914, 0.945) }
    )

    public static let ctaTop = dynamic(
        dark: { rgba(0.45, 0.49, 0.55) },
        light: { rgba(0.220, 0.545, 0.878) }
    )
    public static let ctaBottom = dynamic(
        dark: { rgba(0.30, 0.34, 0.39) },
        light: { rgba(0.133, 0.416, 0.745) }
    )
    public static let ctaDisabledTop = dynamic(
        dark: { rgba(0.22, 0.24, 0.28) },
        light: { rgba(0.835, 0.859, 0.898) }
    )
    public static let ctaDisabledBottom = dynamic(
        dark: { rgba(0.18, 0.20, 0.24) },
        light: { rgba(0.776, 0.804, 0.847) }
    )
    public static let ctaForegroundEnabled = dynamic(
        dark: { rgba(0.95, 0.96, 0.98) },
        light: { rgba(1.0, 1.0, 1.0) }
    )
    public static let ctaIconEnabled = dynamic(
        dark: { rgba(0.580, 0.808, 0.992) },
        light: { rgba(1.0, 1.0, 1.0, 0.96) }
    )

    public static let activeTabTop = dynamic(
        dark: { rgba(0.29, 0.32, 0.38) },
        light: { rgba(1.0, 1.0, 1.0) }
    )
    public static let activeTabBottom = dynamic(
        dark: { rgba(0.22, 0.24, 0.29) },
        light: { rgba(0.918, 0.937, 0.965) }
    )

    public static let toggleOnTop = dynamic(
        dark: { rgba(0.38, 0.56, 0.76) },
        light: { rgba(0.24, 0.56, 0.89) }
    )
    public static let toggleOnBottom = dynamic(
        dark: { rgba(0.24, 0.40, 0.58) },
        light: { rgba(0.14, 0.43, 0.76) }
    )
    public static let toggleOffTop = dynamic(
        dark: { rgba(0.13, 0.15, 0.18) },
        light: { rgba(0.78, 0.81, 0.86) }
    )
    public static let toggleOffBottom = dynamic(
        dark: { rgba(0.19, 0.21, 0.25) },
        light: { rgba(0.85, 0.88, 0.91) }
    )

    public static let sliderFillStart = dynamic(
        dark: { rgba(0.35, 0.62, 0.89) },
        light: { rgba(0.24, 0.56, 0.89) }
    )
    public static let sliderFillEnd = dynamic(
        dark: { rgba(0.58, 0.81, 0.99) },
        light: { rgba(0.12, 0.41, 0.75) }
    )

    public static let badgeBgTop = dynamic(
        dark: { rgba(0.90, 0.92, 0.95) },
        light: { rgba(0.99, 0.995, 1.0) }
    )
    public static let badgeBgBottom = dynamic(
        dark: { rgba(0.68, 0.72, 0.78) },
        light: { rgba(0.86, 0.89, 0.93) }
    )
    public static let badgeText = dynamic(
        dark: { rgba(0.12, 0.14, 0.18) },
        light: { rgba(0.12, 0.16, 0.23) }
    )

    // MARK: - Typography

    public static let textPrimary = dynamic(
        dark: { rgba(0.95, 0.96, 0.98) },
        light: { rgba(0.098, 0.122, 0.169) }
    )
    public static let textSecondary = dynamic(
        dark: { rgba(0.66, 0.70, 0.77) },
        light: { rgba(0.310, 0.357, 0.431) }
    )
    public static let textTertiary = dynamic(
        dark: { rgba(0.45, 0.49, 0.56) },
        light: { rgba(0.471, 0.514, 0.584) }
    )

    // MARK: - Borders, Dividers & Overlays

    public static let borderSubtle = dynamic(
        dark: { rgba(1.0, 1.0, 1.0, 0.08) },
        light: { rgba(0.06, 0.11, 0.20, 0.11) }
    )
    public static let borderStrong = dynamic(
        dark: { rgba(1.0, 1.0, 1.0, 0.16) },
        light: { rgba(0.06, 0.11, 0.20, 0.18) }
    )
    public static let dashedStroke = dynamic(
        dark: { rgba(1.0, 1.0, 1.0, 0.14) },
        light: { rgba(0.10, 0.18, 0.30, 0.22) }
    )
    public static let hoverFill = dynamic(
        dark: { rgba(1.0, 1.0, 1.0, 0.05) },
        light: { rgba(0.06, 0.11, 0.20, 0.05) }
    )
    public static let titleShadow = dynamic(
        dark: { rgba(0.0, 0.0, 0.0, 0.45) },
        light: { rgba(1.0, 1.0, 1.0, 0.70) }
    )

    public static let dividerDark = dynamic(
        dark: { rgba(0.0, 0.0, 0.0, 0.45) },
        light: { rgba(0.06, 0.11, 0.20, 0.14) }
    )
    public static let dividerLight = dynamic(
        dark: { rgba(1.0, 1.0, 1.0, 0.08) },
        light: { rgba(1.0, 1.0, 1.0, 0.75) }
    )

    public static var windowGradient: LinearGradient {
        LinearGradient(
            colors: [windowTop, windowBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    public static var chromeGradient: LinearGradient {
        LinearGradient(
            colors: [chromeTop, chromeBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

public struct EtchedDivider: View {
    public enum Axis {
        case horizontal
        case vertical
    }

    public let axis: Axis

    public init(_ axis: Axis = .horizontal) {
        self.axis = axis
    }

    public var body: some View {
        switch axis {
        case .vertical:
            HStack(spacing: 0) {
                Rectangle()
                    .fill(MacArchiverTheme.dividerDark)
                    .frame(width: 1)
                Rectangle()
                    .fill(MacArchiverTheme.dividerLight)
                    .frame(width: 1)
            }
        case .horizontal:
            VStack(spacing: 0) {
                Rectangle()
                    .fill(MacArchiverTheme.dividerDark)
                    .frame(height: 1)
                Rectangle()
                    .fill(MacArchiverTheme.dividerLight)
                    .frame(height: 1)
            }
        }
    }
}
