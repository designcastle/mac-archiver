import SwiftUI

public enum MacZipTheme {
    // Window & Chrome Surfaces
    public static let windowTop = Color(red: 0.145, green: 0.161, blue: 0.196)       // #252932
    public static let windowBottom = Color(red: 0.110, green: 0.122, blue: 0.149)    // #1C1F26
    public static let chromeTop = Color(red: 0.196, green: 0.216, blue: 0.255)       // #323741
    public static let chromeBottom = Color(red: 0.145, green: 0.161, blue: 0.192)    // #252931
    public static let dropWellFill = Color(red: 0.106, green: 0.118, blue: 0.137)    // #1B1E23
    public static let inspectorFill = Color(red: 0.133, green: 0.149, blue: 0.180)   // #22262E
    public static let cardFill = Color(red: 0.153, green: 0.173, blue: 0.208)        // #272C35
    public static let recessedFill = Color(red: 0.090, green: 0.102, blue: 0.122)    // #171A1F

    // Accents & Brushed Aluminum
    public static let icyBlue = Color(red: 0.384, green: 0.745, blue: 0.980)         // #62BEFA
    public static let icyBlueBright = Color(red: 0.541, green: 0.831, blue: 1.000)   // #8AD4FF
    public static let steelTop = Color(red: 0.557, green: 0.596, blue: 0.643)        // #8E98A4
    public static let steelBottom = Color(red: 0.412, green: 0.447, blue: 0.494)     // #69727E
    public static let slateButtonTop = Color(red: 0.298, green: 0.329, blue: 0.380)  // #4C5461
    public static let slateButtonBottom = Color(red: 0.212, green: 0.235, blue: 0.275) // #363C46

    // Typography & Etched Dividers
    public static let textPrimary = Color(red: 0.925, green: 0.945, blue: 0.973)     // #ECF1F8
    public static let textSecondary = Color(red: 0.620, green: 0.663, blue: 0.725)   // #9EA9B9
    public static let textTertiary = Color(red: 0.431, green: 0.467, blue: 0.525)    // #6E7786
    public static let dividerDark = Color.black.opacity(0.50)
    public static let dividerLight = Color.white.opacity(0.08)

    public static let windowGradient = LinearGradient(
        colors: [windowTop, windowBottom],
        startPoint: .top,
        endPoint: .bottom
    )

    public static let chromeGradient = LinearGradient(
        colors: [chromeTop, chromeBottom],
        startPoint: .top,
        endPoint: .bottom
    )
}

public struct EtchedDivider: View {
    public enum Axis {
        case horizontal
        case vertical
    }

    let axis: Axis

    public init(_ axis: Axis = .horizontal) {
        self.axis = axis
    }

    public var body: some View {
        switch axis {
        case .horizontal:
            VStack(spacing: 0) {
                Rectangle().fill(MacZipTheme.dividerDark).frame(height: 1)
                Rectangle().fill(MacZipTheme.dividerLight).frame(height: 1)
            }
        case .vertical:
            HStack(spacing: 0) {
                Rectangle().fill(MacZipTheme.dividerDark).frame(width: 1)
                Rectangle().fill(MacZipTheme.dividerLight).frame(width: 1)
            }
        }
    }
}
