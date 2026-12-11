import AppKit
import ExhaleCore
import SwiftUI

/// Design tokens from the feature report ("Tokens") and design report
/// ("Visual and motion system"). Views use these instead of literals.
public enum ExhaleSpacing {
    /// The 4 pt grid unit.
    public static let unit: CGFloat = 4
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    /// Content padding.
    public static let content: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
    /// Gutter between treemap cells.
    public static let treemapGutter: CGFloat = 2
}

public enum ExhaleRadius {
    public static let control: CGFloat = 6
    public static let treemapCell: CGFloat = 4
    /// Sheets and sheet-like surfaces such as cards.
    public static let sheet: CGFloat = 12
}

public enum ExhaleLayout {
    public static let sidebarWidth: CGFloat = 200
    public static let inspectorWidth: CGFloat = 280
    public static let minimumWindow = CGSize(width: 900, height: 600)
}

/// SF Pro at the specified sizes. Every style uses tabular figures so
/// storage measurements line up and don't jitter while a scan runs.
public enum ExhaleFont {
    /// Design report addition: 48 pt SF Pro Rounded semibold for hero figures.
    public static let display = Font.system(size: 48, weight: .semibold, design: .rounded).monospacedDigit()
    public static let largeTitle = Font.system(size: 26, weight: .bold).monospacedDigit()
    public static let title = Font.system(size: 20, weight: .semibold).monospacedDigit()
    public static let headline = Font.system(size: 13, weight: .semibold).monospacedDigit()
    public static let body = Font.system(size: 13).monospacedDigit()
    public static let caption = Font.system(size: 11).monospacedDigit()
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    /// Brand ultramarine #2F5BFF.
    public static let exhaleUltramarine = Color(hex: Brand.ultramarineHex)

    /// Category hue for storage data. Identical in light and dark mode.
    public static func category(_ category: StorageCategory) -> Color {
        Color(hex: category.hex)
    }
}

/// The app respects the user's chosen system accent colour. Ultramarine is
/// only the default: it applies when the user hasn't picked an accent
/// (macOS stores no `AppleAccentColor` value for the "Multicolor" setting).
/// Without Xcode there's no asset catalog for an AccentColor, so this is
/// applied as a tint at the window root.
public enum BrandAccent {
    @MainActor
    public static var tint: Color? {
        UserDefaults.standard.object(forKey: "AppleAccentColor") == nil ? .exhaleUltramarine : nil
    }
}
