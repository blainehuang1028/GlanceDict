<p align="center"><img src="website/assets/icon-512.png" width="104" alt="GlanceDict 图标"></p>

<h1 align="center">GlanceDict 一眼词典</h1>

<p align="center"><em>/ˈɡlɑːns dɪkt/</em></p>

<p align="center">Mac 菜单栏词典。<br>按下快捷键，读完释义，回到手头的事。</p>

<p align="center"><a href="README.md">English</a> · <strong>简体中文</strong> · <a href="README.zh-Hant.md">繁體中文</a></p>

<p align="center">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-1B365D">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-AD5B2C">
  <img alt="不收集数据" src="https://img.shields.io/badge/tracking-none-2F7A4B">
</p>

![GlanceDict 主窗口和浮窗](docs/images/hero.png)

## 出发点

Mac 上的词典常常长成学习平台：信息流、打卡、排名，再配一个想跟你聊天的助手。GlanceDict 只查词。
它待在菜单栏里，在光标旁边打开，读完释义就关掉。

没有账号，没有广告，没有 AI，没有统计。辅助功能权限只在你要用那些读取其他 App 的快捷键时才需要，通知权限只在你开启复习提醒时才需要。

## 不用切出去就能查

| 触发方式 | 默认 | 效果 |
|---|---|---|
| 选中文字 | `⌥D` | 通过辅助功能读取选中的文字。单词查词典，整句走翻译 |
| 连按复制 | `⌘C` `⌘C` | 查刚刚复制的内容。App 会确认这段文字确实来自这次连按 |
| 输入框 | `⌥A` | 打开浮窗并聚焦输入框，不需要任何权限 |
| 划词图标 | 关闭 | 用鼠标选中文字后出现一个小图标，点一下就查 |
| URL scheme | — | `glancedict://lookup?q=glance`，可给快捷指令、Raycast 或 PopClip 用 |

如果复制的来源无法确认，浮窗会把文字填进输入框等你按 Return，而不是去查别人留在剪贴板上的内容。
所有快捷键都能在设置里改。

## 三种来源，同一个词条

- **在线**（`dict.youdao.com`）取中英释义、例句和句子翻译。不需要 key，也不需要账号；接口不通时浮窗
  会说明，并回退到离线来源。
- **macOS 系统词典**通过 Dictionary Services 读取你 Mac 上已经装好的牛津词典，就地读取，不复制进 App。
- **ECDICT 离线词库**约 9 万条英汉词条，17 MB，随 App 打包，断网或飞行模式下照样能查。

词头、音标、释义和例句共用一套字号，换来源时页面不会跳来跳去。

## 值得留下的词

![生词本卡片和复习卡片](docs/images/vocabulary.png)

收藏一个词，它就进了生词本；标签可以分类，也能按词或释义筛选。复习用递增间隔（默认 1、2、4、
7、15、30 天）和三档反馈，每个词都能手动改期，卡片背面显示你上次读到的那条例句。

生词都能带走：CSV、给 Anki 的 TSV、通过 AnkiConnect 直接推进打开着的 Anki，或者给你的 flomo
地址逐词发一条 memo。

复习页下方是最近 12 周的墨色热力图，点某一天就能看到那天复习了哪些词。

## 现在的状态

- **1.2.0** 是今天可以下载的版本：Developer ID 签名，已通过 Apple 公证，免费。
- **2.0** 是当前开发线：同一个 Mac 版，带上 2.0 的复习与存储修复。2.0.0（Build 31）已作为预发布
  提供，但不会通过自动更新推送。
- App 界面是简体中文。
- 本仓库**只有 macOS 版**。iPhone 版不开源，也不在这个仓库里。

## 安装

从 [glancedict.heyblaine.com](https://glancedict.heyblaine.com/) 下载 1.2.0，打开 DMG，把
GlanceDict 拖进「应用程序」。第一次启动时，如果你要用 `⌥D`、连按复制和划词图标，就按提示打开
辅助功能权限。

**2.0.0（Build 31）** 已经作为预发布挂在
[Releases](https://github.com/blainehuang1028/GlanceDict/releases)，有签名和公证。官网现在仍然提供
1.2.0，App 内的更新源也不会推送这个预发布。从源码构建见下文。

**更新。** App 每天用 Sparkle 检查一次自己的更新源，有新版本就在 App 内提示。现在源里是 1.2.0
（Build 30）；源的 EdDSA 签名与 App 内置的公钥一致，它指向的 DMG 已通过 Apple 公证。

## 从源码构建

需要 macOS 15 或更新版本、Xcode 16 或更新版本，以及
[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```sh
brew install xcodegen
git clone https://github.com/blainehuang1028/GlanceDict.git
cd GlanceDict
xcodegen generate
```

项目以 `project.yml` 为准；`GlanceDict.xcodeproj` 是生成后一并提交的，装了 Xcode 就能直接打开。

```sh
./tools/dev.sh          # Release 签名构建，装进 /Applications 并启动
./tools/dev.sh test     # 单元测试
./tools/dev.sh debug    # Debug 签名构建，从 build/DerivedData 启动
```

要打自己的分发包，需要用你自己的开发者账号、iCloud 容器和 CloudKit 权限。签名前先改
`project.yml` 里的 `DEVELOPMENT_TEAM`、bundle identifier 和 entitlements；发布流程见
`docs/MAINTAINING.md`。

## 目录结构

| 路径 | 内容 |
|---|---|
| `GlanceDict/App` | 入口、菜单栏项、协调器、设置、Sparkle 更新、复习提醒 |
| `GlanceDict/Input` | 快捷键、连按复制的监听、读选区、划词图标 |
| `GlanceDict/Lookup` | 查询分类、有道客户端、持久缓存、系统词典、ECDICT、结果合并 |
| `GlanceDict/Data` | SwiftData 模型、记录存储、复习计划与统计、导出、AnkiConnect 与 flomo |
| `GlanceDict/UI` | 设计变量、共享组件、主窗口、浮窗、设置、复习 |
| `GlanceDictTests` | 单元测试 |
| `design/` | 设计说明、App 图标、社媒卡片及其构建脚本 |
| `website/` | glancedict.heyblaine.com 的站点 |
| `tools/` | 构建、备份和发布脚本 |

更细的行为说明在 [`docs/INTERNALS.md`](docs/INTERNALS.md)，视觉规范在 [`design/DESIGN.md`](design/DESIGN.md)。

## 隐私

在线查询会把要查的文字发给第三方词典服务；查词记录、生词本和复习进度留在你的设备上，开启同步时
也只存在你自己的 iCloud 里。没有统计、没有账号，也没有我们自己的服务器。逐条说明见
[`PRIVACY.md`](PRIVACY.md)。

## 许可

[MIT](LICENSE) © 2026 Blaine Huang，覆盖本仓库里的 macOS 源码。随包的字体、ECDICT 子集和 Sparkle
框架各自保留原有许可，见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。iPhone 版不包含在本
仓库里，也不在这个许可范围内。

App 会请求 `dict.youdao.com`，也会读取你 Mac 上已安装的词典；这两者都不在本仓库里分发，请求本身
受有道自己的条款约束。

感谢 [ECDICT](https://github.com/skywind3000/ECDICT) 提供离线词库，感谢 Newsreader 提供字体，感谢
[Sparkle](https://sparkle-project.org/) 提供更新，感谢 Unsplash 上的 Alexander Lunyov 拍下背景照片。
