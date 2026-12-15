<p align="center"><img src="website/assets/icon-512.png" width="104" alt="GlanceDict 圖示"></p>

<h1 align="center">GlanceDict 一眼詞典</h1>

<p align="center"><em>/ˈɡlɑːns dɪkt/</em></p>

<p align="center">Mac 選單列詞典。<br>按下快速鍵，讀完釋義，回到手邊的事。</p>

<p align="center"><a href="README.md">English</a> · <a href="README.zh-Hans.md">简体中文</a> · <strong>繁體中文</strong></p>

<p align="center">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-1B365D">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-AD5B2C">
  <img alt="不收集資料" src="https://img.shields.io/badge/tracking-none-2F7A4B">
</p>

![GlanceDict 主視窗與浮動視窗](docs/images/hero.png)

## 出發點

Mac 上的詞典常常長成學習平台：動態消息、連續打卡、排行榜，再配一個想跟你聊天的助理。GlanceDict
只查單字。它待在選單列裡，在游標旁邊打開，讀完釋義就關掉。

沒有帳號，沒有廣告，沒有 AI，沒有統計。輔助使用權限只在你要用那些讀取其他 App 的快速鍵時才需要，
通知權限只在你開啟複習提醒時才需要。

> App 介面目前只有簡體中文。

## 不用切換視窗就能查

| 觸發方式 | 預設 | 效果 |
|---|---|---|
| 選取文字 | `⌥D` | 透過輔助使用讀取選取的文字。單字查詞典，整句走翻譯 |
| 連按複製 | `⌘C` `⌘C` | 查剛剛複製的內容。App 會確認這段文字確實來自這次連按 |
| 輸入框 | `⌥A` | 打開浮動視窗並聚焦輸入框，不需要任何權限 |
| 選取圖示 | 關閉 | 用滑鼠選取文字後出現一個小圖示，點一下就查 |
| URL scheme | — | `glancedict://lookup?q=glance`，可給捷徑、Raycast 或 PopClip 使用 |

如果複製的來源無法確認，浮動視窗會把文字填進輸入框等你按 Return，而不是去查別人留在剪貼板上的
內容。所有快速鍵都能在設定裡改。

## 三種來源，同一個詞條

- **線上**（`dict.youdao.com`）取得中英釋義、例句和句子翻譯。不需要 key，也不需要帳號；介面不通時
  浮動視窗會說明，並退回離線來源。
- **macOS 系統詞典**透過 Dictionary Services 讀取你 Mac 上已經裝好的牛津詞典，就地讀取，不複製進 App。
- **ECDICT 離線詞庫**約 9 萬條英漢詞條，17 MB，隨 App 打包，斷網或飛航模式下照樣能查。

詞頭、音標、釋義和例句共用一套字級，換來源時頁面不會跳來跳去。

## 值得留下的單字

![生詞本卡片與複習卡片](docs/images/vocabulary.png)

收藏一個單字，它就進了生詞本；標籤可以分類，也能依單字或釋義篩選。複習用遞增間隔（預設 1、2、
4、7、15、30 天）和三段回饋，每個單字都能手動改期，卡片背面顯示你上次讀到的那句例句。

生詞都能帶走：CSV、給 Anki 的 TSV、透過 AnkiConnect 直接推進開著的 Anki，或對你的 flomo 位址
逐字送出一則 memo。

複習頁下方是最近 12 週的墨色熱力圖，點某一天就能看到那天複習了哪些單字。

## 現在的狀態

- **1.2.0** 是今天可以下載的版本：Developer ID 簽章，已通過 Apple 公證，免費。
- **2.0** 是目前開發線：同一個 Mac 版，帶上 2.0 的複習與儲存修正。2.0.0（Build 31）已以預發布
  提供，但不會透過自動更新推送。
- App 介面是簡體中文。
- 本倉庫**只有 macOS 版**。iPhone 版不開源，也不在這個倉庫裡。

## 安裝

從 [glancedict.heyblaine.com](https://glancedict.heyblaine.com/) 下載 1.2.0，打開 DMG，把
GlanceDict 拖進「應用程式」。第一次啟動時，如果你要用 `⌥D`、連按複製和選取圖示，就依提示開啟
輔助使用權限。

**2.0.0（Build 31）** 已經以預發布放在
[Releases](https://github.com/blainehuang1028/GlanceDict/releases)，有簽章和公證。官網目前仍然提供
1.2.0，App 內的更新來源也不會推送這個預發布。從原始碼建置見下文。

**更新。** App 每天用 Sparkle 檢查一次自己的更新來源，有新版本就在 App 內提示。目前來源裡是
1.2.0（Build 30）；來源的 EdDSA 簽章與 App 內建的公鑰一致，它指向的 DMG 已通過 Apple 公證。

## 從原始碼建置

需要 macOS 15 或更新版本、Xcode 16 或更新版本，以及
[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```sh
brew install xcodegen
git clone https://github.com/blainehuang1028/GlanceDict.git
cd GlanceDict
xcodegen generate
```

專案以 `project.yml` 為準；`GlanceDict.xcodeproj` 是產生後一併提交的，裝了 Xcode 就能直接打開。

```sh
./tools/dev.sh          # Release 簽章建置，裝進 /Applications 並啟動
./tools/dev.sh test     # 單元測試
./tools/dev.sh debug    # Debug 簽章建置，從 build/DerivedData 啟動
```

要打自己的散布包，需要你自己的開發者帳號、iCloud 容器和 CloudKit 權限。簽章前先改 `project.yml`
裡的 `DEVELOPMENT_TEAM`、bundle identifier 和 entitlements；發布流程見
`docs/MAINTAINING.md`。

## 目錄結構

| 路徑 | 內容 |
|---|---|
| `GlanceDict/App` | 入口、選單列項目、協調器、設定、Sparkle 更新、複習提醒 |
| `GlanceDict/Input` | 快速鍵、連按複製的監聽、讀取選取範圍、選取圖示 |
| `GlanceDict/Lookup` | 查詢分類、有道用戶端、持久快取、系統詞典、ECDICT、結果合併 |
| `GlanceDict/Data` | SwiftData 模型、記錄儲存、複習排程與統計、匯出、AnkiConnect 與 flomo |
| `GlanceDict/UI` | 設計變數、共用元件、主視窗、浮動視窗、設定、複習 |
| `GlanceDictTests` | 單元測試 |
| `design/` | 設計說明、App 圖示、社群卡片及其建置腳本 |
| `website/` | glancedict.heyblaine.com 的網站 |
| `tools/` | 建置、備份和發布腳本 |

更細的行為說明在 [`docs/INTERNALS.md`](docs/INTERNALS.md)，視覺規範在
[`design/DESIGN.md`](design/DESIGN.md)。

## 隱私

線上查詢會把要查的文字送給第三方詞典服務；查詞記錄、生詞本和複習進度留在你的裝置上，開啟同步時也
只存在你自己的 iCloud 裡。沒有統計、沒有帳號，也沒有我們自己的伺服器。逐條說明見
[`PRIVACY.md`](PRIVACY.md)。

## 授權

[MIT](LICENSE) © 2026 Blaine Huang，涵蓋本倉庫裡的 macOS 原始碼。隨附的字型、ECDICT 子集和 Sparkle
框架各自保留原有授權，見 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。iPhone 版不包含在本
倉庫裡，也不在這個授權範圍內。

App 會請求 `dict.youdao.com`，也會讀取你 Mac 上已安裝的詞典；這兩者都不在本倉庫裡散布，請求本身
受有道自己的條款約束。

感謝 [ECDICT](https://github.com/skywind3000/ECDICT) 提供離線詞庫，感謝 Newsreader 提供字型，感謝
[Sparkle](https://sparkle-project.org/) 提供更新，感謝 Unsplash 上的 Alexander Lunyov 拍下背景照片。
