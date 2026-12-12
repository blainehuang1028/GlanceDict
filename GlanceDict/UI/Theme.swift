// GLANCE DICT 一眼词典的设计令牌，来自 design/Theme.swift。所有颜色自动跟随系统深浅色。
// 阅读和控件的语义尺寸集中定义；appFont 按用户的全局字号设置等比缩放。
// 颜色和字体用 AppKit 实现，其余令牌与设计稿一致。

import SwiftUI
import AppKit
typealias PlatformColor = NSColor
typealias PlatformFont = NSFont
typealias PlatformFontDescriptor = NSFontDescriptor

extension PlatformColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255, green = CGFloat((hex >> 8) & 0xFF) / 255, blue = CGFloat(hex & 0xFF) / 255
        self.init(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

extension Color {
    /// 一个随深浅色切换的颜色。
    static func gd(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: dark, alpha: darkAlpha) : NSColor(hex: light, alpha: lightAlpha)
        })
    }
}

enum GD {
    enum Palette {
        // 背景
        static let window = Color.gd(light: 0xFBFBFA, dark: 0x1B1B1B)   // 主内容区
        static let sidebar = Color.gd(light: 0xF3F3F1, dark: 0x141414)  // 侧边栏（实色，不透出壁纸）
        static let rail = Color.gd(light: 0xF3F3F1, dark: 0x161616)     // 来源栏
        static let field = Color.gd(light: 0xFFFFFF, dark: 0x232323)    // 输入框底色
        static let card = Color.gd(light: 0xFFFFFF, dark: 0x1F1F1F)     // 卡片 / 列表容器

        // 文字
        static let text = Color.gd(light: 0x1A1A1A, dark: 0xEDEDED)
        static let text2 = Color.gd(light: 0x5E5E5B, dark: 0xA6A6A6)
        static let text3 = Color.gd(light: 0x6B6B67, dark: 0x8C8C8C)

        // 线与面（半透明）
        static let separator = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.07)
        static let line = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.10)
        static let lineStrong = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.14, darkAlpha: 0.14)
        static let selection = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.055, darkAlpha: 0.07)
        static let chip = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.07)
        static let track = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.08)

        // 分段控件
        static let segmentTrack = Color.gd(light: 0xEFEFED, dark: 0x262626)
        static let segmentOn = Color.gd(light: 0xFFFFFF, dark: 0x3A3A3A)

        // 主按钮（反色胶囊）
        static let ink = Color.gd(light: 0x1A1A1A, dark: 0xEDEDED)
        static let onInk = Color.gd(light: 0xFFFFFF, dark: 0x141414)
        /// A switch that is on. In dark mode `ink` is near white and would hide the switch's white knob.
        static let switchOn = Color.gd(light: 0x1A1A1A, dark: 0x8C8C8C)

        /// 首页输入框的投影。
        static let composerShadow = Color.gd(light: 0x000000, dark: 0x000000, lightAlpha: 0.04, darkAlpha: 0.25)

        /// 唯一强调色：只用于待复习小圆点、例句里高亮的单词、待复习标签。
        static let mark = Color.gd(light: 0xB4602F, dark: 0xD08A5E)
    }

    static func cssColor(_ color: Color, dark: Bool) -> String {
        var value = ""
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let rgb = NSColor(color).usingColorSpace(.sRGB)!
            value = "rgba(\(Int((rgb.redComponent * 255).rounded())),\(Int((rgb.greenComponent * 255).rounded())),\(Int((rgb.blueComponent * 255).rounded())),\(rgb.alphaComponent))"
        }
        return value
    }

    /// 词性颜色：只给词性文字上色，不加底色块。
    enum POS {
        static let noun = Color.gd(light: 0x3E63A8, dark: 0x8FA8D6)      // n. 灰蓝
        static let verb = Color.gd(light: 0x2F7A4B, dark: 0x8FC1A0)      // v. / vt. / vi. 灰绿
        static let adjective = Color.gd(light: 0x8A6516, dark: 0xD4B06A) // adj. 赭黄
        static let adverb = Color.gd(light: 0x6E4FA3, dark: 0xB9A2DB)    // adv. 灰紫

        static func color(for pos: String) -> Color {
            switch pos.lowercased().replacingOccurrences(of: ".", with: "") {
            case "n": return noun
            case "v", "vt", "vi": return verb
            case "adj", "a": return adjective
            case "adv": return adverb
            default: return Palette.text2
            }
        }
    }

    enum Typeface {
        /// 打包进 App 的 Newsreader 可变字体（SIL OFL）；Core Text 按字号自动选光学尺寸。
        /// Newsreader 没有汉字，中文退到宋体（Songti SC），和设计稿的衬线中文一致。
        /// 字体缺失时退回系统衬线 New York。
        private static let hasNewsreader = PlatformFont(name: "Newsreader", size: 12) != nil

        static func serif(_ size: CGFloat, weight: Font.Weight = .regular, italic: Bool = false) -> Font {
            guard hasNewsreader else {
                let font = Font.system(size: size, weight: weight, design: .serif)
                return italic ? font.italic() : font
            }
            let traits: [PlatformFontDescriptor.TraitKey: Any] = [.weight: platformWeight(weight)]
            let chinese = PlatformFontDescriptor(fontAttributes: [.family: "Songti SC", .traits: traits])
            var descriptor = PlatformFontDescriptor(fontAttributes: [.family: "Newsreader", .traits: traits,
                                                                     .cascadeList: [chinese]])
            if italic { descriptor = descriptor.withSymbolicTraits(.italic) }
            return Font(NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size))
        }

        private static func platformWeight(_ weight: Font.Weight) -> PlatformFont.Weight {
            switch weight {
            case .light: return .light
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            default: return .regular
            }
        }
    }

    /// 同一场景中的主、次按钮共享尺寸，只改变颜色与描边。
    enum ControlSize {
        case compact, regular, large, chip
        var height: CGFloat {
            switch self { case .compact: 28; case .regular: 32; case .large: 36; case .chip: 30 }
        }
        var fontSize: CGFloat { self == .large ? 14 : 13 }
        var horizontalPadding: CGFloat { self == .compact ? 12 : 16 }
    }

    enum Spacing {
        static let small: CGFloat = 8
        static let row: CGFloat = 12
        static let section: CGFloat = 24
    }

    enum Dialog {
        static let width: CGFloat = 520
        static let padding: CGFloat = 28
        static let titleSize: CGFloat = 28
    }

    /// Native Youdao and system-dictionary HTML use the same reading scale.
    struct Reading {
        let style: LookupStyle
        var headword: CGFloat { style == .page ? 60 : 38 }
        var definition: CGFloat { style == .page ? 18 : 16 }
        var phonetic: CGFloat { style == .page ? 14 : 13 }
        var example: CGFloat { style == .page ? 19 : 16 }
        var translation: CGFloat { 13 }
        var rowGap: CGFloat { 10 }
        var sectionGap: CGFloat { style == .page ? 22 : 20 }
        var lineSpacing: CGFloat { 3 }
        var labelColumn: CGFloat { style == .page ? 88 : 0 }
    }

    enum Metric {
        static let sidebarWidth: CGFloat = 240
        static let toolbarHeight: CGFloat = 52
        /// Sidebar containers sit 12 pt from the edge and their content 10 pt inside, so every icon, label and the
        /// traffic lights share one left axis at 22 pt.
        static let sidebarInset: CGFloat = 12
        static let sidebarContentInset: CGFloat = 22
        static let navRowHeight: CGFloat = 32
        static let navRowRadius: CGFloat = 8
        static let buttonRadius: CGFloat = 10
        static let cardRadius: CGFloat = 12
        static let contentMaxWidth: CGFloat = 700
        /// Library pages (history, vocabulary, review) share one column: title row and content use the same
        /// 40 pt side inset and 760 pt max width.
        static let pageInset: CGFloat = 40
        static let pageMaxWidth: CGFloat = 760
        static let pageTitleBottom: CGFloat = 20
        static let homeMaxWidth: CGFloat = 640
        static let panelWidth: CGFloat = 380
        static let panelMaxHeight: CGFloat = 720
        static let panelRailWidth: CGFloat = 64
    }
}
