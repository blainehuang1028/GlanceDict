# Privacy

GlanceDict keeps your data on your devices and in your own iCloud. There is no account, no analytics
and no server of ours. This page is the same policy as
[glancedict.heyblaine.com/privacy](https://glancedict.heyblaine.com/privacy/), in three languages.

## English

**Where data is stored.** Lookup history, the vocabulary book and review progress are stored on your
Mac at `~/Library/Application Support/GlanceDict/`. When iCloud sync is on (default, can be turned
off in Settings), the same data is mirrored into your own private iCloud database, which the
developer cannot read.

**What an online lookup sends.** An online lookup sends the word or sentence you looked up to Youdao
(`dict.youdao.com` and `fanyi.youdao.com`). GlanceDict uses those public web endpoints without an API
key; Youdao is a third party and its own terms apply. Along with the text it sends ordinary request
metadata: a fixed desktop browser user agent, a `Referer` header naming Youdao's own site, and the
signature parameters those endpoints require. It sends no cookie and stores none, and carries no
account, device identifier or advertising ID. Playing a word's pronunciation while online downloads
that word's audio file from Youdao too, also without a cookie. The offline dictionary and the system
dictionaries run on the device and do not use the network.

**Update checks.** Sparkle fetches the signed update feed from `glancedict.heyblaine.com` about once
a day, and downloads a new version only when one exists and you allow it. That is an ordinary HTTPS
download; it carries nothing about your lookups, history or vocabulary.

**Review reminder.** The daily reminder is scheduled and delivered by the system as a local
notification at the time you choose. Nothing is uploaded to schedule it.

**Export to Anki and flomo.** Nothing leaves the app until you press push in the export sheet.
Pushing to Anki talks only to AnkiConnect on your own Mac. Pushing to flomo sends the selected words
(word, phonetics, senses and tags) to the flomo endpoint you entered in Settings; that endpoint is
stored in your macOS Keychain.

**Feedback email.** "Send feedback…" drafts a message in your mail app with the app version, the OS
version and the device model below the line. You decide whether to send it and can edit anything.

**What the app collects.** Nothing. There is no analytics, advertising or tracking code and no
account system. The only server the app contacts on its own is the one serving the update feed, and
it receives no lookup history, vocabulary or review data. The website sets no analytics either; if
that changes, this page changes first.

**Contact.** [blainehuang@outlook.com](mailto:blainehuang@outlook.com)

## 简体中文

**数据存在哪里。** 查词记录、生词本和复习进度存在你的 Mac 上，位置是
`~/Library/Application Support/GlanceDict/`。开启 iCloud 同步时（默认开启，可以在设置里关闭），
这些数据也会镜像进你自己的 iCloud 私有数据库，开发者没有访问权限。

**在线查询会发送什么。** 联网查词时，要查的单词或句子会发给有道（`dict.youdao.com` 和
`fanyi.youdao.com`）。GlanceDict 用的是有道公开的网页接口，没有 API key；有道是第三方，它的条款同样
适用。随文字一起发送的是普通请求信息：一个固定的桌面浏览器 User-Agent、指向有道自己站点的
`Referer`，以及这些接口要求的签名参数。不发送 Cookie，也不保存 Cookie；不发送账号、设备标识或广告标识。
在线状态下点喇叭播放发音时，App 还会从有道下载这个单词的音频，同样不带 Cookie。离线词库和系统词典
都在本机运行，不联网。

**检查更新。** Sparkle 大约每天从 `glancedict.heyblaine.com` 取一次签名的更新清单，只有存在新版本
并且你允许时才下载。这是一次普通的 HTTPS 下载，不携带你的查词记录、历史或生词本内容。

**复习提醒。** 每日提醒由系统在本地按你设定的时间排程和发送，排程过程不上传任何数据。

**导出到 Anki 和 flomo（Mac）。** 只有你在导出窗口里点了推送，数据才会离开 App。推送到 Anki
只连本机的 AnkiConnect。推送到 flomo 时，选中的词（单词、音标、释义和标签）会发到你在设置里
填的 flomo 地址；这个地址存在你 Mac 的钥匙串里。

**反馈邮件。** 「发送反馈…」会用你的邮件 App 起草一封信，分隔线下方附上 App 版本、系统版本和
机型。发不发、改不改都由你决定。

**App 收集什么。** 什么都不收集。App 里没有统计、广告或追踪代码，也没有账号体系。App 自己会连的
服务器只有提供更新清单的那一台，它收不到你的查词记录、生词本或复习数据。网站本身也不放统计代码；
如果以后要加，会先改这一页。

**联系方式。** [blainehuang@outlook.com](mailto:blainehuang@outlook.com)

## 繁體中文

**資料存在哪裡。** 查詞記錄、生詞本和複習進度存在你的 Mac 上，位置是
`~/Library/Application Support/GlanceDict/`。開啟 iCloud 同步時（預設開啟，可以在設定裡關閉），
這些資料也會鏡像進你自己的 iCloud 私有資料庫，開發者沒有存取權限。

**線上查詢會傳送什麼。** 連網查詞時，要查的單字或句子會傳給有道（`dict.youdao.com` 和
`fanyi.youdao.com`）。GlanceDict 用的是有道公開的網頁介面，沒有 API key；有道是第三方，它的條款同樣
適用。隨文字一起傳送的是普通請求資訊：一個固定的桌面瀏覽器 User-Agent、指向有道自己站點的
`Referer`，以及這些介面要求的簽章參數。不傳送 Cookie，也不保存 Cookie；不傳送帳號、裝置識別碼或廣告
識別碼。連網狀態下點喇叭播放發音時，App 還會從有道下載這個單字的音訊，同樣不帶 Cookie。離線詞庫和
系統詞典都在本機執行，不連網。

**檢查更新。** Sparkle 大約每天從 `glancedict.heyblaine.com` 取一次簽章的更新清單，只有存在新版本
並且你允許時才下載。這是一次普通的 HTTPS 下載，不攜帶你的查詞記錄、歷史或生詞本內容。

**複習提醒。** 每日提醒由系統在本機依你設定的時間排程和傳送，排程過程不上傳任何資料。

**匯出到 Anki 和 flomo（Mac）。** 只有你在匯出視窗裡按下推送，資料才會離開 App。推送到 Anki
只連本機的 AnkiConnect。推送到 flomo 時，選取的詞（單字、音標、釋義和標籤）會傳到你設定裡
填的 flomo 位址；這個位址存在你 Mac 的鑰匙圈裡。

**回饋郵件。** 「傳送回饋…」會用你的郵件 App 起草一封信，分隔線下方附上 App 版本、系統版本和
機型。送不送、改不改都由你決定。

**App 收集什麼。** 什麼都不收集。App 裡沒有統計、廣告或追蹤程式碼，也沒有帳號系統。App 自己會連的
伺服器只有提供更新清單的那一台，它收不到你的查詞記錄、生詞本或複習資料。網站本身也不放統計程式碼；
如果以後要加，會先改這一頁。

**聯絡方式。** [blainehuang@outlook.com](mailto:blainehuang@outlook.com)
