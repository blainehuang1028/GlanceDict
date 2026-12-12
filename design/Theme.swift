// Theme.swift — GLANCE DICT 一眼词典 设计令牌
// macOS 14+ / SwiftUI。所有颜色自动跟随系统深浅色。
// 来源：设计画布「词典 App 重设计」

import SwiftUI
import AppKit

// MARK: - Color helpers

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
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

// MARK: - Tokens

enum GD {

    enum Palette {
        // 背景
        static let window      = Color.gd(light: 0xFBFBFA, dark: 0x1B1B1B)   // 主内容区
        static let sidebar     = Color.gd(light: 0xF3F3F1, dark: 0x141414)   // 侧边栏（实色，不透出壁纸）
        static let rail        = Color.gd(light: 0xF3F3F1, dark: 0x161616)   // 悬浮窗左侧来源栏
        static let field       = Color.gd(light: 0xFFFFFF, dark: 0x232323)   // 输入框底色
        static let card        = Color.gd(light: 0xFFFFFF, dark: 0x1F1F1F)   // 卡片 / 列表容器

        // 文字
        static let text        = Color.gd(light: 0x1A1A1A, dark: 0xEDEDED)   // 主文字
        static let text2       = Color.gd(light: 0x5E5E5B, dark: 0xA6A6A6)   // 次要文字、释义英文
        static let text3       = Color.gd(light: 0x6B6B67, dark: 0x8C8C8C)   // 分组标题、时间、计数

        // 线与面（半透明）
        static let separator   = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.07) // 分割线
        static let line        = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.10) // 输入框/按钮描边
        static let lineStrong  = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.14, darkAlpha: 0.14) // 发音按钮、下划线
        static let selection   = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.055, darkAlpha: 0.07) // 侧边栏选中
        static let chip        = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.07) // 次级按钮底色
        static let track       = Color.gd(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.08) // 进度条/熟练度底

        // 分段控件
        static let segmentTrack = Color.gd(light: 0xEFEFED, dark: 0x262626)
        static let segmentOn    = Color.gd(light: 0xFFFFFF, dark: 0x3A3A3A)

        // 主按钮（反色胶囊）
        static let ink         = Color.gd(light: 0x1A1A1A, dark: 0xEDEDED)
        static let onInk       = Color.gd(light: 0xFFFFFF, dark: 0x141414)

        // 唯一强调色：只用于待复习小圆点、例句里高亮的单词、待复习标签
        static let mark        = Color.gd(light: 0xB4602F, dark: 0xD08A5E)
    }

    /// 词性颜色：只给词性文字上色，不加底色块。
    enum POS {
        static let noun      = Color.gd(light: 0x3E63A8, dark: 0x8FA8D6) // n. 灰蓝
        static let verb      = Color.gd(light: 0x2F7A4B, dark: 0x8FC1A0) // v. / vt. / vi. 灰绿
        static let adjective = Color.gd(light: 0x8A6516, dark: 0xD4B06A) // adj. 赭黄
        static let adverb    = Color.gd(light: 0x6E4FA3, dark: 0xB9A2DB) // adv. 灰紫

        static func color(for pos: String) -> Color {
            switch pos.lowercased().replacingOccurrences(of: ".", with: "") {
            case "n": return noun
            case "v", "vt", "vi": return verb
            case "adj": return adjective
            case "adv": return adverb
            default: return Palette.text2
            }
        }
    }

    enum Typeface {
        /// 衬线展示字体：优先用打包进 App 的 Newsreader（SIL OFL 开源，可免费商用），
        /// 没有就退回系统衬线 New York。
        static func serif(_ size: CGFloat, weight: Font.Weight = .regular, italic: Bool = false) -> Font {
            let name: String
            switch (weight, italic) {
            case (.medium, false): name = "Newsreader-Medium"
            case (_, true):        name = "Newsreader-Italic"
            default:               name = "Newsreader-Regular"
            }
            if NSFont(name: name, size: size) != nil {
                return .custom(name, size: size)
            }
            let f = Font.system(size: size, weight: weight, design: .serif)
            return italic ? f.italic() : f
        }

        static func ui(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight)
        }

        // 字号表
        static let hero          = serif(52)                   // 首页标语「一眼，就懂。」 tracking +2
        static let headwordXL    = serif(60)                   // 查词结果页词头 tracking -1.2
        static let headwordReview = serif(56)                  // 复习卡片 tracking -1
        static let headwordPanel = serif(38)                   // 悬浮窗词头 tracking -0.8
        static let wordCard      = serif(21)                   // 生词本卡片
        static let wordRow       = serif(18)                   // 生词本列表行
        static let pageTitle     = serif(20, weight: .medium)  // 工具栏页面标题
        static let wordmark      = serif(19, weight: .medium)  // GLANCE DICT tracking +2.4
        static let example       = serif(19)                   // 例句（悬浮窗用 16）
        static let posLabel      = serif(15, italic: true)     // n. v. adj.
        static let stat          = serif(34)                   // 频次页数字

        static let definition    = ui(18)                      // 主释义（悬浮窗 15）
        static let body          = ui(15)
        static let bodySmall     = ui(14)
        static let control       = ui(13)                      // 侧边栏、按钮、列表
        static let caption       = ui(12)
        static let sectionLabel  = ui(11, weight: .medium)     // 「释义」「例句」等分组标题，配 text3
    }

    enum Metric {
        static let windowRadius: CGFloat = 12
        static let sidebarWidth: CGFloat = 240
        static let toolbarHeight: CGFloat = 52

        static let navRowHeight: CGFloat = 32
        static let navRowRadius: CGFloat = 8

        static let composerHeight: CGFloat = 58   // 首页大搜索框
        static let composerRadius: CGFloat = 18
        static let searchHeight: CGFloat = 32     // 工具栏搜索框
        static let searchRadius: CGFloat = 10

        static let chipHeight: CGFloat = 30       // 最近查过
        static let pillHeight: CGFloat = 32       // 主按钮胶囊
        static let buttonHeight: CGFloat = 28     // 工具栏次级按钮
        static let buttonRadius: CGFloat = 8

        static let cardRadius: CGFloat = 12
        static let contentMaxWidth: CGFloat = 700 // 查词结果正文最大宽度
        static let homeMaxWidth: CGFloat = 640    // 首页内容最大宽度

        static let panelSize = CGSize(width: 380, height: 720)
        static let panelRadius: CGFloat = 16
        static let panelRailWidth: CGFloat = 64
        static let panelRailItem = CGSize(width: 52, height: 54)
    }
}
