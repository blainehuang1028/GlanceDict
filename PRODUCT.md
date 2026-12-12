# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

产品本体是 macOS 原生菜单栏应用（SwiftUI + AppKit，设计规范见 design/DESIGN.md）。这里记录的 web 指官网 website/，目标域名 glancedict.heyblaine.com。

## Users

中文母语、需要读写英文的 Mac 用户，场景是浏览网页、读文档、写作时遇到生词或句子，想快速查一下再回到手头的事。

作者 Blaine 做这个，主要是因为自己在备考雅思。

## Product Purpose

GlanceDict（一眼词典）只做查词和翻译。起因是有道这类词典加了越来越多 AI 和杂项功能，变得臃肿。成功的标准是按下快捷键马上看到结果，看完就回到原来的工作。

## Positioning

和有道、欧路、Bob、Easydict 这些工具比，GlanceDict 要让人记住的是"轻"：只查词和翻译，没有 AI，没有广告。

## Operating Context

- 在任意 App 中触发：⌘C+C、⌥D、⌥A、划词后的图标。
- 结果显示在浮窗里，也可以在主窗口打开。
- 常驻菜单栏，没有 Dock 图标。
- 用户在官网下载 DMG，自行安装（Developer ID 签名并经过公证，不走 App Store，没有自动更新）。

## Capabilities and Constraints

- 三种来源：在线词典、macOS 自带英英词典、ECDICT 离线词库（约 9 万词）。
- 自动区分单词和句子：单词查词典，句子走翻译。
- 生词本：可导出为 Anki 和 CSV。
- 间隔复习：间隔为 1、2、4、7、15、30 天，有三档反馈。
- iCloud 同步。
- 字号 12–22pt。
- 只申请辅助功能权限，不做追踪。
- 系统要求 macOS 15 及以上。
- 官网只有简体中文版。DMG 放在 /download/。
- 未决定：开源仓库地址（目前没有 git remote）。

## Brand Commitments

- 名称：GlanceDict / 一眼词典。
- 图标：design/app-icon/final/app-icon-1024.png。
- 不写口号式标语。
- 官网文案不点名有道、牛津等第三方词典（见 docs/website-plan.md）。
- 承诺一直免费。
- 作者身份可以露出：Blaine 做的，起因是备考雅思。

## Evidence on Hand

- 应用实机截图：website/assets/shots/，2x 分辨率，WebP 格式。
- 背景照片：Alexander Lunyov，来自 Unsplash，位于 website/assets/bg/。
- 公证记录：Build 21 已通过 Developer ID 公证。
- 会开源，GitHub 仓库建好后可以公开链接。
- 没有提供用户评价、用户数或下载量，官网不得编造任何社会证明。

## Product Principles

1. 只做查词和翻译，新功能先问是否会让产品变重。
2. 快捷键按下到看到结果要快，看完就能关掉。
3. 不加 AI，不放广告，不做追踪。
4. 对外只说能证明的事：功能用实机截图展示，不编数字和评价。
