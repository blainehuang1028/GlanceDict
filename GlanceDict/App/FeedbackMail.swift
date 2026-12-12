import AppKit

/// 发送反馈: a mailto: link that opens the default mail app with a short template and this Mac's details.
enum FeedbackMail {
    static let recipient = "blainehuang@outlook.com"

    static func url(version: String, build: String, macOSVersion: String, model: String) -> URL {
        let subject = "GlanceDict 反馈（\(version) Build \(build)）"
        let body = [
            "遇到的问题 / 建议：", "", "", "",
            "复现步骤（如有）：", "", "", "",
            "----------",
            "环境信息（帮助定位问题）：",
            "GlanceDict \(version) (Build \(build))",
            "macOS \(macOSVersion)",
            "Mac 机型：\(model)",
        ].joined(separator: "\r\n")
        return URL(string: "mailto:\(recipient)?subject=\(encoded(subject))&body=\(encoded(body))")!
    }

    /// RFC 6068: everything but unreserved characters is percent-encoded, so `&`, `+`, `=` and line breaks survive.
    static func encoded(_ text: String) -> String {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return text.addingPercentEncoding(withAllowedCharacters: unreserved)!
    }

    /// Opens the mail app; without one, copies the address and says so.
    @MainActor
    static func send() {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let url = url(version: AppSettings.version, build: AppSettings.build,
                      macOSVersion: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)",
                      model: hardwareModel())
        guard !NSWorkspace.shared.open(url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(recipient, forType: .string)
        let alert = NSAlert()
        alert.messageText = "没能打开邮件 App"
        alert.informativeText = "反馈邮箱 \(recipient) 已复制到剪贴板，可以粘贴到任意邮件 App 里发送。"
        alert.runModal()
    }

    /// `hw.model`, for example "Mac16,1".
    static func hardwareModel() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &model, &size, nil, 0)
        return String(cString: model)
    }
}
