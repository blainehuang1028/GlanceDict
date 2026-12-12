import CoreServices
import Foundation

/// Reads the dictionaries built into macOS (Dictionary.app).
///
/// Rich XHTML entries come from private DictionaryServices functions loaded with dlsym,
/// the same approach Easydict uses. If those symbols disappear in a future macOS, `isPrivateAPIAvailable`
/// turns false and lookups fall back to the public `DCSCopyTextDefinition` (plain text, no
/// choice of dictionary). The caller reports that fallback to the user.
final class SystemDictionary {
    enum Book: String, CaseIterable {
        case englishEnglish = "com.apple.dictionary.NOAD"

        var displayName: String {
            switch self {
            case .englishEnglish: return "New Oxford American Dictionary"
            }
        }
    }

    static let shared = SystemDictionary()

    private typealias CopyAvailable = @convention(c) () -> Unmanaged<CFSet>?
    private typealias GetURL = @convention(c) (AnyObject) -> Unmanaged<CFURL>?
    private typealias CopyRecords = @convention(c) (AnyObject, CFString, CFIndex, CFIndex) -> Unmanaged<CFArray>?
    private typealias CopyData = @convention(c) (AnyObject, CFIndex) -> Unmanaged<CFString>?
    private typealias GetHeadword = @convention(c) (AnyObject) -> Unmanaged<CFString>?

    private struct PrivateAPI {
        let copyAvailable: CopyAvailable
        let getURL: GetURL
        let copyRecords: CopyRecords
        let copyData: CopyData
        let getHeadword: GetHeadword
    }

    private struct Installed {
        let dictionary: AnyObject
        let styleSheetURL: URL?
    }

    private let api: PrivateAPI?
    private lazy var installed: [Book: Installed] = loadInstalledBooks()

    var isPrivateAPIAvailable: Bool { api != nil }

    private init() {
        let path = "/System/Library/Frameworks/CoreServices.framework/Frameworks/DictionaryServices.framework/DictionaryServices"
        guard let handle = dlopen(path, RTLD_NOW),
              let available = dlsym(handle, "DCSCopyAvailableDictionaries"),
              let url = dlsym(handle, "DCSDictionaryGetURL"),
              let records = dlsym(handle, "DCSCopyRecordsForSearchString"),
              let data = dlsym(handle, "DCSRecordCopyData"),
              let headword = dlsym(handle, "DCSRecordGetHeadword")
        else {
            api = nil
            return
        }
        api = PrivateAPI(
            copyAvailable: unsafeBitCast(available, to: CopyAvailable.self),
            getURL: unsafeBitCast(url, to: GetURL.self),
            copyRecords: unsafeBitCast(records, to: CopyRecords.self),
            copyData: unsafeBitCast(data, to: CopyData.self),
            getHeadword: unsafeBitCast(headword, to: GetHeadword.self)
        )
    }

    func isInstalled(_ book: Book) -> Bool { installed[book] != nil }

    /// Returns nil when the book is not installed or has no entry for `text`.
    func entry(for text: String, in book: Book) -> SystemDictionaryEntry? {
        guard let api, let installedBook = installed[book] else { return nil }
        guard let records = api.copyRecords(installedBook.dictionary, text as CFString, 0, 0)?
            .takeRetainedValue() as? [AnyObject], !records.isEmpty
        else { return nil }

        let exact = records.first { record in
            let headword = api.getHeadword(record)?.takeUnretainedValue() as String?
            return headword?.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(text) == .orderedSame
        }
        guard let record = exact ?? records.first,
              let html = api.copyData(record, 0)?.takeRetainedValue() as String?
        else { return nil }
        return SystemDictionaryEntry(dictionaryName: book.displayName, html: html,
                                     styleSheetURL: installedBook.styleSheetURL, plainText: nil)
    }

    /// Public API: plain text from whichever dictionary macOS picks first.
    func plainTextEntry(for text: String) -> SystemDictionaryEntry? {
        let range = CFRange(location: 0, length: (text as NSString).length)
        guard let definition = DCSCopyTextDefinition(nil, text as CFString, range)?.takeRetainedValue() as String? else {
            return nil
        }
        return SystemDictionaryEntry(dictionaryName: "系统词典（纯文本）", html: nil, styleSheetURL: nil, plainText: definition)
    }

    private func loadInstalledBooks() -> [Book: Installed] {
        guard let api, let set = api.copyAvailable()?.takeRetainedValue() as NSSet? else { return [:] }
        var books: [Book: Installed] = [:]
        for dictionary in set.allObjects as [AnyObject] {
            guard let url = api.getURL(dictionary)?.takeUnretainedValue() as URL?,
                  let identifier = Bundle(url: url)?.bundleIdentifier,
                  let book = Book(rawValue: identifier)
            else { continue }
            let css = url.appendingPathComponent("Contents/Resources/DefaultStyle.css")
            books[book] = Installed(dictionary: dictionary,
                                    styleSheetURL: FileManager.default.fileExists(atPath: css.path) ? css : nil)
        }
        return books
    }
}
