import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Dà al testo Markdown l'aspetto di un testo formattato.
/// v0.1: i simboli (#, **, [[ ]] ...) restano visibili ma attenuati, stile Bear.
/// v0.2: li nasconderemo quando il cursore non è su quella riga.
enum MarkdownHighlighter {
    static var baseAttributes: [NSAttributedString.Key: Any] {
        [
            .font: EditorTheme.bodyFont,
            .foregroundColor: EditorTheme.text,
            .paragraphStyle: EditorTheme.paragraphStyle,
        ]
    }

    private static var codeBlockAttributes: [NSAttributedString.Key: Any] {
        [
            .font: EditorTheme.codeFont,
            .foregroundColor: EditorTheme.text,
            .backgroundColor: EditorTheme.codeBackground,
            .paragraphStyle: EditorTheme.paragraphStyle,
        ]
    }

    private static func regex(_ pattern: String,
                              _ options: NSRegularExpression.Options = [.anchorsMatchLines]) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let headingRegex = regex(#"^(#{1,6}[ \t]+).*$"#)
    private static let listRegex = regex(#"^[ \t]*([-*+]|\d+[.)])[ \t]+"#)
    private static let taskRegex = regex(#"^[ \t]*[-*+][ \t]+(\[[ xX]\])(?:[ \t]+(.*))?$"#)
    private static let quoteRegex = regex(#"^(>[ \t]?)(.*)$"#)
    private static let ruleRegex = regex(#"^[ \t]*([-*_])(?:[ \t]*\1){2,}[ \t]*$"#)
    private static let boldRegex = regex(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italicRegex = regex(#"(?<![\*_\w])([\*_])(?![\*_\s])(.+?)(?<![\*_\s])\1(?![\*_\w])"#)
    private static let strikeRegex = regex(#"(~~)(?=\S)(.+?)(?<=\S)~~"#)
    private static let inlineCodeRegex = regex(#"`[^`\n]+`"#)
    private static let wikiLinkRegex = regex(#"(\[\[)([^\[\]\n]+)(\]\])"#)
    private static let linkRegex = regex(#"(!?\[)([^\[\]\n]*)(\]\([^)\n]*\))"#)
    private static let urlRegex = regex(#"(?<![(<])https?://[^\s)>\]]+"#)
    private static let codeBlockRegex = regex(#"^```[^\n]*\n.*?^```[ \t]*$"#, [.anchorsMatchLines, .dotMatchesLineSeparators])

    static func apply(to storage: NSTextStorage) {
        let string = storage.string
        let nsString = string as NSString
        let full = NSRange(location: 0, length: nsString.length)

        storage.beginEditing()
        defer { storage.endEditing() }

        storage.setAttributes(baseAttributes, range: full)
        guard full.length > 0 else { return }

        each(headingRegex, in: string) { match in
            let marker = match.range(at: 1)
            let level = nsString.substring(with: marker).filter { $0 == "#" }.count
            storage.addAttribute(.font, value: EditorTheme.headingFont(level: level), range: match.range)
            storage.addAttribute(.foregroundColor, value: EditorTheme.marker, range: marker)
        }

        each(listRegex, in: string) { match in
            storage.addAttribute(.foregroundColor, value: EditorTheme.secondary, range: match.range(at: 1))
        }

        each(taskRegex, in: string) { match in
            let box = match.range(at: 1)
            storage.addAttribute(.foregroundColor, value: EditorTheme.accent, range: box)
            let isChecked = nsString.substring(with: box).lowercased().contains("x")
            let content = match.range(at: 2)
            if isChecked, content.location != NSNotFound {
                storage.addAttributes([
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .foregroundColor: EditorTheme.secondary,
                ], range: content)
            }
        }

        each(quoteRegex, in: string) { match in
            storage.addAttribute(.foregroundColor, value: EditorTheme.marker, range: match.range(at: 1))
            storage.addAttribute(.foregroundColor, value: EditorTheme.secondary, range: match.range(at: 2))
            addTrait(.italic, to: storage, in: match.range(at: 2))
        }

        each(ruleRegex, in: string) { match in
            storage.addAttribute(.foregroundColor, value: EditorTheme.marker, range: match.range)
        }

        each(boldRegex, in: string) { match in
            addTrait(.bold, to: storage, in: match.range(at: 2))
            dimMarkers(in: storage, around: match.range, length: match.range(at: 1).length)
        }

        each(italicRegex, in: string) { match in
            addTrait(.italic, to: storage, in: match.range(at: 2))
            dimMarkers(in: storage, around: match.range, length: 1)
        }

        each(strikeRegex, in: string) { match in
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: match.range(at: 2))
            dimMarkers(in: storage, around: match.range, length: 2)
        }

        for linkPattern in [wikiLinkRegex, linkRegex] {
            each(linkPattern, in: string) { match in
                storage.addAttribute(.foregroundColor, value: EditorTheme.marker, range: match.range(at: 1))
                storage.addAttribute(.foregroundColor, value: EditorTheme.link, range: match.range(at: 2))
                storage.addAttribute(.foregroundColor, value: EditorTheme.marker, range: match.range(at: 3))
            }
        }

        each(urlRegex, in: string) { match in
            storage.addAttribute(.foregroundColor, value: EditorTheme.link, range: match.range)
        }

        each(inlineCodeRegex, in: string) { match in
            storage.addAttributes([
                .font: EditorTheme.codeFont,
                .backgroundColor: EditorTheme.codeBackground,
                .foregroundColor: EditorTheme.text,
            ], range: match.range)
            dimMarkers(in: storage, around: match.range, length: 1)
        }

        // Per ultimi i blocchi di codice: dentro non vale nessun'altra formattazione.
        each(codeBlockRegex, in: string) { match in
            storage.setAttributes(codeBlockAttributes, range: match.range)
            let firstLine = nsString.lineRange(for: NSRange(location: match.range.location, length: 0))
            let lastLine = nsString.lineRange(for: NSRange(location: NSMaxRange(match.range) - 1, length: 0))
            storage.addAttribute(.foregroundColor, value: EditorTheme.marker, range: firstLine)
            storage.addAttribute(.foregroundColor, value: EditorTheme.marker, range: lastLine)
        }
    }

    // MARK: - Helper

    private static func each(_ regex: NSRegularExpression, in string: String, _ body: (NSTextCheckingResult) -> Void) {
        let range = NSRange(location: 0, length: (string as NSString).length)
        for match in regex.matches(in: string, options: [], range: range) {
            body(match)
        }
    }

    private static func dimMarkers(in storage: NSTextStorage, around range: NSRange, length: Int) {
        guard length > 0, range.length >= length * 2 else { return }
        storage.addAttribute(.foregroundColor, value: EditorTheme.marker,
                             range: NSRange(location: range.location, length: length))
        storage.addAttribute(.foregroundColor, value: EditorTheme.marker,
                             range: NSRange(location: NSMaxRange(range) - length, length: length))
    }

    private static func addTrait(_ trait: EditorTheme.FontTrait, to storage: NSTextStorage, in range: NSRange) {
        guard range.location != NSNotFound, range.length > 0 else { return }
        storage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
            guard let font = value as? PlatformFont else { return }
            storage.addAttribute(.font, value: EditorTheme.font(font, adding: trait), range: subrange)
        }
    }
}
