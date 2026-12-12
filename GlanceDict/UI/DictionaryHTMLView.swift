import SwiftUI
import WebKit

// MARK: - Dictionary HTML

/// Renders Dictionary.app content with the app's shared reading stylesheet, as tall as its content,
/// so the panel's scroll view does all the scrolling.
struct DictionaryHTMLView: NSViewRepresentable {
    let html: String
    let styleSheetURL: URL?
    let style: LookupStyle
    @Binding var contentHeight: CGFloat
    @AppStorage(AppSettings.fontSizeKey) private var bodySize = AppSettings.defaultFontSize

    func makeCoordinator() -> Coordinator { Coordinator(contentHeight: $contentHeight) }

    func makeNSView(context: Context) -> WKWebView {
        let webView = PassThroughScrollWebView()
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = context.coordinator
        webView.configuration.userContentController.add(context.coordinator, name: "contentHeight")
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.contentHeight = $contentHeight
        // Font changes update CSS in place, preserving selection and avoiding a page reload.
        if context.coordinator.fontSize != bodySize {
            context.coordinator.fontSize = bodySize
            webView.evaluateJavaScript("document.documentElement.style.setProperty('--app-font-size', '\(bodySize)px')")
        }
        // Reloading on every SwiftUI update would flash and reset the measured height.
        guard context.coordinator.loadedHTML != html || context.coordinator.style != style else { return }
        context.coordinator.loadedHTML = html
        context.coordinator.style = style
        // Keep dictionary content and asset URLs; replace its presentation completely.
        let fontURL = Bundle.main.url(forResource: "Newsreader", withExtension: "ttf")?.absoluteString ?? ""
        let overrides = DictionaryHTMLStyle.css(fontURL: fontURL, bodySize: bodySize, style: style)
        let page = "<html lang='zh-Hans'><head><meta charset='utf-8'><style>\(overrides)</style></head><body>\(Self.body(of: html))</body></html>"
        webView.loadHTMLString(page, baseURL: styleSheetURL?.deletingLastPathComponent())
    }

    /// Dictionary records are full XHTML documents; keep only what is inside <body>.
    static func body(of html: String) -> String {
        let body: String
        if let start = html.range(of: "<body", options: .caseInsensitive),
           let open = html[start.upperBound...].firstIndex(of: ">"),
           let end = html.range(of: "</body>", options: [.caseInsensitive, .backwards]) {
            body = String(html[html.index(after: open)..<end.lowerBound])
        } else {
            body = html
        }
        // XHTML's <span/> and dictionary namespaced tags are not self-closing in HTML.
        // Expand them so hidden syllable markers cannot swallow the rest of an entry.
        let pattern = #"<([A-Za-z][\w:.-]*)\b([^<>]*?)/\s*>"#
        let regex = try! NSRegularExpression(pattern: pattern)
        let voidTags: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]
        var expanded = body
        for match in regex.matches(in: body, range: NSRange(body.startIndex..., in: body)).reversed() {
            let tag = (body as NSString).substring(with: match.range(at: 1))
            guard !voidTags.contains(tag.lowercased()), let range = Range(match.range, in: expanded) else { continue }
            let attributes = (body as NSString).substring(with: match.range(at: 2))
            expanded.replaceSubrange(range, with: "<\(tag)\(attributes)></\(tag)>")
        }
        return expanded
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "contentHeight")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var contentHeight: Binding<CGFloat>
        var loadedHTML: String?
        var style: LookupStyle?
        var fontSize: Double?

        init(contentHeight: Binding<CGFloat>) { self.contentHeight = contentHeight }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // Observe the body rather than viewport height, so hidden preloads and window
            // width changes measure correctly without a resize / measurement feedback loop.
            webView.evaluateJavaScript(DictionaryHTMLStyle.script)
            webView.evaluateJavaScript("""
                new ResizeObserver(() => {
                    window.webkit.messageHandlers.contentHeight.postMessage(document.body.offsetHeight);
                }).observe(document.body);
                """)
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let height = message.body as? CGFloat, height > 0,
                  abs(contentHeight.wrappedValue - height) >= 1 else { return }
            contentHeight.wrappedValue = height
        }

        /// Cross-reference links inside entries point at x-dictionary: URLs the panel cannot open.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(action.navigationType == .linkActivated ? .cancel : .allow)
        }
    }

    private final class PassThroughScrollWebView: WKWebView {
        override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }
    }
}


