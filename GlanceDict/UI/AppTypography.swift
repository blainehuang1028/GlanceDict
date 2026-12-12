import SwiftUI

/// Design sizes scale from the persisted body size, with an optional cap for constrained text.
enum AppTypography {
    static func pointSize(_ baseSize: CGFloat, bodySize: Double, maximumSize: CGFloat = .infinity) -> CGFloat {
        let boundedBodySize = min(max(bodySize, AppSettings.fontSizeRange.lowerBound), AppSettings.fontSizeRange.upperBound)
        return min(baseSize * boundedBodySize / AppSettings.defaultFontSize, maximumSize)
    }
}

extension View {
    /// `size` is the design size at the default body size. `serif` uses the display face (Newsreader).
    func appFont(size: CGFloat = 13, weight: Font.Weight = .regular, design: Font.Design = .default,
                 serif: Bool = false, italic: Bool = false, maximumSize: CGFloat = .infinity) -> some View {
        modifier(AppFontModifier(baseSize: size, weight: weight, design: design, serif: serif, italic: italic,
                                 maximumSize: maximumSize))
    }
}

private struct AppFontModifier: ViewModifier {
    @AppStorage(AppSettings.fontSizeKey) private var bodySize = AppSettings.defaultFontSize
    let baseSize: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    let serif: Bool
    let italic: Bool
    let maximumSize: CGFloat

    func body(content: Content) -> some View {
        let size = AppTypography.pointSize(baseSize, bodySize: bodySize, maximumSize: maximumSize)
        if serif {
            content.font(GD.Typeface.serif(size, weight: weight, italic: italic))
        } else {
            content.font(.system(size: size, weight: weight, design: design))
        }
    }
}
