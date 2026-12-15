import CommonCrypto
import CryptoKit
import Foundation

/// Talks to Youdao's public web endpoints (the ones dict.youdao.com and fanyi.youdao.com use).
/// No API key. These endpoints are unofficial and can change without notice; every failure
/// surfaces as a `YoudaoError` so the panel can say "有道不可用" instead of showing nothing.
struct YoudaoClient {
    enum YoudaoError: LocalizedError {
        case http(Int)
        case badResponse(String)

        var errorDescription: String? {
            switch self {
            case .http(let code): return "在线词典返回 HTTP \(code)"
            case .badResponse(let detail): return "在线词典返回的数据无法解析：\(detail)"
            }
        }
    }

    private static let dictURL = URL(string: "https://dict.youdao.com/jsonapi_s?doctype=json&jsonversion=4")!
    private static let translateURL = URL(string: "https://dict.youdao.com/webtranslate")!
    private static let translateKeyURL = "https://dict.youdao.com/webtranslate/key"
    private static let dictSignKey = "Mk6hqtUp33DGGtoS63tTJbMUYjRrG1Lu"
    private static let translateKeyGetterKey = "asdjnjfenknafdfsdfsd"

    /// Every request here goes through a cookie-less configuration. Youdao's web endpoints set
    /// cookies, and `URLSession.shared` would replay whatever it stored, so neither sending nor
    /// keeping a cookie may depend on what the server or the system cookie store happens to hold.
    static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()

    var session: URLSession = YoudaoClient.defaultSession

    // MARK: Dictionary

    func lookUpWord(_ query: ClassifiedQuery) async throws -> WordEntry? {
        return try await Self.wordCache.entry(for: query, maxAge: WordLookupCache.defaultMaxAge) {
            try await fetchWord(query)
        }
    }

    private static let wordCache = WordLookupCache(directory: FileManager.default.urls(
        for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("com.blaine.glancedict/words", isDirectory: true))

    static func clearWordCache() async {
        await wordCache.clear()
    }

    static func wordCacheSizeBytes() async -> Int64 {
        await wordCache.diskUsageBytes()
    }

    private func fetchWord(_ query: ClassifiedQuery) async throws -> WordEntry? {
        let text = query.text
        let salted = text + "webdict"
        let time = salted.count % 10
        let sign = Self.md5("web\(text)\(time)\(Self.dictSignKey)\(Self.md5(salted))")
        let body = Self.formEncode([
            "q": text, "le": "en", "client": "web", "t": String(time), "sign": sign, "keyfrom": "webdict",
        ])
        var request = URLRequest(url: Self.dictURL)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let data = try await send(request)
        let response: YoudaoDictResponse
        do {
            response = try JSONDecoder().decode(YoudaoDictResponse.self, from: data)
        } catch {
            throw YoudaoError.badResponse(error.localizedDescription)
        }
        return response.wordEntry(for: text)
    }

    // MARK: Translation

    func translate(_ text: String) async throws -> SentenceTranslation {
        let keys = try await fetchTranslateKeys()
        let time = Self.millisecondsNow()
        var parameters = Self.translateBaseParameters
        parameters.merge([
            "i": text, "from": "auto", "to": "", "dictResult": "false", "keyid": "webfanyi",
            "sign": Self.translateSign(time: time, key: keys.secretKey), "mysticTime": time,
        ]) { $1 }
        var request = Self.translateRequest(url: Self.translateURL)
        request.httpMethod = "POST"
        request.httpBody = Data(Self.formEncode(parameters).utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let encrypted = try await send(request)

        guard let cipherText = String(data: encrypted, encoding: .utf8),
              let plain = Self.decrypt(cipherText, key: keys.aesKey, iv: keys.aesIv)
        else { throw YoudaoError.badResponse("翻译结果解密失败") }

        let decoded: TranslateResponse
        do {
            decoded = try JSONDecoder().decode(TranslateResponse.self, from: plain)
        } catch {
            throw YoudaoError.badResponse(error.localizedDescription)
        }
        guard decoded.code == 0, let pieces = decoded.translateResult else {
            throw YoudaoError.badResponse("错误码 \(decoded.code)")
        }
        let translated = pieces.map { line in line.map(\.tgt).joined() }.joined(separator: "\n")
        return SentenceTranslation(source: text, translated: translated)
    }

    private struct TranslateKeys: Decodable {
        let secretKey: String
        let aesKey: String
        let aesIv: String
    }

    private struct TranslateResponse: Decodable {
        struct Piece: Decodable { let tgt: String }
        let code: Int
        let translateResult: [[Piece]]?
    }

    private func fetchTranslateKeys() async throws -> TranslateKeys {
        struct Envelope: Decodable { let code: Int; let data: TranslateKeys? }
        let time = Self.millisecondsNow()
        var parameters = Self.translateBaseParameters
        parameters.merge([
            "keyid": "webfanyi-key-getter",
            "sign": Self.translateSign(time: time, key: Self.translateKeyGetterKey),
            "mysticTime": time,
        ]) { $1 }
        let url = URL(string: Self.translateKeyURL + "?" + Self.formEncode(parameters))!
        let data = try await send(Self.translateRequest(url: url))
        guard let keys = try? JSONDecoder().decode(Envelope.self, from: data).data else {
            throw YoudaoError.badResponse("获取翻译密钥失败")
        }
        return keys
    }

    private static let translateBaseParameters = [
        "client": "fanyideskweb", "product": "webfanyi", "appVersion": "1.0.0", "vendor": "web",
        "pointParam": "client,mysticTime,product", "keyfrom": "fanyi.web",
    ]

    private static func translateSign(time: String, key: String) -> String {
        md5("client=fanyideskweb&mysticTime=\(time)&product=webfanyi&key=\(key)")
    }

    private static func translateRequest(url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("https://fanyi.youdao.com", forHTTPHeaderField: "Referer")
        return request
    }

    /// AES-128-CBC with PKCS7 padding; key and IV are the MD5 digests of Youdao's strings.
    static func decrypt(_ urlSafeBase64: String, key: String, iv: String) -> Data? {
        let base64 = urlSafeBase64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard let cipher = Data(base64Encoded: base64) else { return nil }
        let keyData = Data(Insecure.MD5.hash(data: Data(key.utf8)))
        let ivData = Data(Insecure.MD5.hash(data: Data(iv.utf8)))
        var output = Data(count: cipher.count + kCCBlockSizeAES128)
        let outputCapacity = output.count
        var produced = 0
        let status = output.withUnsafeMutableBytes { out in
            cipher.withUnsafeBytes { input in
                keyData.withUnsafeBytes { k in
                    ivData.withUnsafeBytes { v in
                        CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                                k.baseAddress, kCCKeySizeAES128, v.baseAddress,
                                input.baseAddress, cipher.count, out.baseAddress, outputCapacity, &produced)
                    }
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        return output.prefix(produced)
    }

    // MARK: Audio

    /// type 2 = American, 1 = British.
    static func pronunciationURL(for word: String, american: Bool = true) -> URL? {
        var components = URLComponents(string: "https://dict.youdao.com/dictvoice")!
        components.queryItems = [URLQueryItem(name: "audio", value: word), URLQueryItem(name: "type", value: american ? "2" : "1")]
        return components.url
    }

    // MARK: Helpers

    private func send(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 8
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)",
                         forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw YoudaoError.http(http.statusCode)
        }
        return data
    }

    static func md5(_ text: String) -> String {
        Insecure.MD5.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func millisecondsNow() -> String {
        String(Int(Date().timeIntervalSince1970 * 1000))
    }

    private static func formEncode(_ parameters: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return parameters
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&")
    }
}
