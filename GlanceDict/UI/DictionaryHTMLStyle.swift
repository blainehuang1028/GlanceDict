import SwiftUI

/// Both Oxford dictionaries are restyled to read like the Youdao entry: serif headword, muted phonetics,
/// coloured part of speech, the meaning as the loudest line, glosses and examples as quieter ones below it.
/// Sizes, spacing and colours all come from `GD.Reading` and `GD.Palette`, the same tokens Youdao uses.
enum DictionaryHTMLStyle {
    static func css(fontURL: String, bodySize: Double, style: LookupStyle) -> String {
        let reading = GD.Reading(style: style)
        func size(_ points: CGFloat) -> String {
            "calc(var(--app-font-size) * \(points / AppSettings.defaultFontSize))"
        }
        func colors(dark: Bool) -> String {
            let pairs: [(String, Color)] = [
                ("ink", GD.Palette.text), ("muted", GD.Palette.text2), ("faint", GD.Palette.text3),
                ("mark", GD.Palette.mark), ("line", GD.Palette.separator),
                ("pos-n", GD.POS.noun), ("pos-v", GD.POS.verb), ("pos-adj", GD.POS.adjective), ("pos-adv", GD.POS.adverb),
            ]
            return pairs.map { "--\($0.0): \(GD.cssColor($0.1, dark: dark));" }.joined(separator: " ")
        }
        // Latin and Han come from the same family tier so mixed lines keep one colour and weight:
        // sans = SF + PingFang SC, serif = Newsreader + Songti SC. Never leave Han to the generic fallback.
        let serif = "GlanceNewsreader, 'Songti SC', serif"
        let sans = "-apple-system, 'PingFang SC', sans-serif"
        return """
        @font-face { font-family: GlanceNewsreader; src: url('\(fontURL)'); }
        :root { color-scheme: light dark; --app-font-size: \(bodySize)px; \(colors(dark: false)) }
        @media (prefers-color-scheme: dark) { :root { \(colors(dark: true)) } }
        html, body { background: transparent !important; margin: 0 !important; padding: 0 !important;
          overflow: hidden; color: var(--ink) !important; }
        html { font-size: \(size(reading.definition)); line-height: 1.55; }
        body, body * { text-autospace: normal; font-family: \(sans) !important; color: inherit !important;
          font-size: inherit !important; font-weight: 400 !important; font-style: normal !important;
          letter-spacing: normal !important; line-height: inherit !important; }
        .entry, .sg { display: block !important; }
        .syl_txt, .hsb, .tg_df, .tg_eg, .tg_se2, .tg_msDict, .lbl { display: none !important; }

        /* Headword and phonetics */
        .hg, .hwg { display: block !important; padding-bottom: \(reading.sectionGap)px !important; }
        .hw { display: block !important; margin-bottom: 10px !important; font-family: \(serif) !important;
          font-size: \(size(reading.headword)) !important; line-height: 1.15 !important; }
        .ph, .prx, .pr { display: inline !important; color: var(--muted) !important;
          font-size: \(size(reading.phonetic)) !important; }
        .hw ~ .ph { font-size: \(size(reading.phonetic)) !important; }
        .hg > .prx { display: block !important; }
        .hg .pr + .pr, .hg .prx .pr + .pr { margin-left: 16px !important; }
        .ph::before, .ph::after { content: "/"; }

        /* Part-of-speech group: a separator above, then pos, then senses */
        .x_xd0 { display: block !important; margin: 0 !important; padding: \(reading.sectionGap)px 0 0 !important;
          border-top: 1px solid var(--line) !important; }
        .posg, .gramb > .x_xdh { display: block !important; margin-bottom: 14px !important; }
        .pos, .pos *, .ps, .ps * { font-family: \(serif) !important; font-style: italic !important; color: var(--muted) !important;
          font-size: \(size(reading.definition)) !important; }
        .tg_pos .tg_infg { display: none !important; }
        .infg, .inf { color: var(--muted) !important; font-size: \(size(reading.phonetic)) !important; }

        /* Sense: number gutter, meaning, then gloss and examples */
        .x_xd1 { margin-top: \(reading.sectionGap - 6)px !important; }
        .x_xd1.hasSn { display: grid !important; grid-template-columns: 28px 1fr; }
        .x_xd1.hasSn > * { grid-column: 2; }
        .x_xd1.hasSn > .sn { display: block !important; grid-column: 1; grid-row: 1; color: var(--faint) !important;
          font-size: \(size(reading.phonetic)) !important; padding-top: 2px; }
        .x_xd1sub { display: block !important; margin-top: \(reading.rowGap)px !important; }
        .x_xd1sub.t_first { margin-top: 0 !important; }
        .t_subsense { display: grid !important; grid-template-columns: 16px 1fr; }
        .t_subsense > * { grid-column: 2; }
        .t_subsense > .sn { display: block !important; grid-column: 1; grid-row: 1; color: var(--faint) !important; }
        .t_subsense { padding-left: 16px !important; }
        .df, .trans, .trg { font-size: inherit !important; }
        .gg, .fg, .f, .ind, .co, .gp.tg_ind, .ty_pinyin {
          color: var(--muted) !important; font-size: \(size(reading.phonetic)) !important; }
        .ty_pinyin { color: var(--faint) !important; }

        /* Examples: serif source line, quiet translation under it */
        .eg, .exg { display: block !important; margin-top: \(reading.rowGap - 2)px !important; }
        .exg > .x_xdh { display: block !important; }
        .exg .sn { display: none !important; }
        .ex, .con { font-family: \(serif) !important; font-size: \(size(reading.example - 2)) !important;
          line-height: 1.45 !important; color: var(--muted) !important; }
        .ex b, .eg b, .ex .bold { color: var(--ink) !important; font-weight: 600 !important; }
        .exg .trg { display: block !important; margin-top: 4px !important; }
        .exg .trans { color: var(--muted) !important; font-size: \(size(reading.translation)) !important; }
        .reg, .lev, .usageLbl, .note, .cnt { color: var(--faint) !important; font-size: \(size(reading.translation)) !important;
          font-family: \(sans) !important; font-style: normal !important; }
        .trgg > .trg { display: block !important; margin-top: 4px !important; }
        .trgg > .trg:first-child { margin-top: 0 !important; }
        .trgg .tg_trg { display: none !important; }

        .heading, .etym, .etym * { font-size: \(size(reading.phonetic)) !important; color: var(--muted) !important; }
        a { color: inherit !important; text-decoration-color: var(--line) !important; }
        img { max-width: 100%; height: auto; }
        """
    }

    /// Runs once after load: colours the part of speech like Youdao, writes phonetic labels as 英 / 美,
    /// and sets Chinese next to Latin with a quarter-em gap.
    static let script = """
    (() => {
      const posColor = t => /^(noun|n\\.?)$/i.test(t) ? 'n' : /verb|^vt?i?\\.?$/i.test(t) ? 'v'
        : /^(adjective|adj\\.?|a\\.?)$/i.test(t) ? 'adj' : /^(adverb|adv\\.?)$/i.test(t) ? 'adv' : null;
      document.querySelectorAll('.pos, .ps').forEach(e => {
        const key = posColor(e.textContent.trim());
        if (key) e.style.setProperty('color', `var(--pos-${key})`, 'important');
      });
      const texts = root => {
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
        const nodes = [];
        while (walker.nextNode()) nodes.push(walker.currentNode);
        return nodes;
      };
      document.querySelectorAll('.hg > .prx[dialect]').forEach(e =>
        e.insertAdjacentText('afterbegin', e.getAttribute('dialect') === 'BrE' ? '英 ' : '美 '));
      document.querySelectorAll('.infg').forEach(e => texts(e).forEach(n => {
        n.nodeValue = n.nodeValue.replace(/^,\\s*$/, '').replace(/\\s+\\)/, ')');
      }));
      document.querySelectorAll('.prx, .pr').forEach(e => texts(e).forEach(n => {
        n.nodeValue = n.nodeValue.replace(/\\|/g, '').replace(/^\\s+$/, '').replace(/\\bBrE\\b/, '英').replace(/\\bAmE\\b/, '\\u2003美').replace(/^,\\s*/, '');
      }));
      const gap = '\\u2005';
      texts(document.body).forEach(n => {
        n.nodeValue = n.nodeValue.replace(/(\\p{Script=Han})([A-Za-z0-9])/gu, `$1${gap}$2`)
          .replace(/([A-Za-z0-9])(\\p{Script=Han})/gu, `$1${gap}$2`);
      });
    })();
    """
}
