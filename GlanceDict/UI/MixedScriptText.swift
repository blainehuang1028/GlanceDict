import Foundation

extension String {
    /// Display-only: puts a quarter-em space (U+2005, the print convention) between Han characters and adjacent Latin letters or digits,
    /// the usual Chinese–English typesetting convention. Stored text is never changed.
    var cjkSpaced: String {
        let gap = "\u{2005}"
        return replacing(#/(\p{Han})([A-Za-z0-9])/#) { "\($0.1)\(gap)\($0.2)" }
            .replacing(#/([A-Za-z0-9])(\p{Han})/#) { "\($0.1)\(gap)\($0.2)" }
    }
}
