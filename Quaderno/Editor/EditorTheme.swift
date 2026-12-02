#if os(macOS)
import AppKit
typealias PlatformFont = NSFont
typealias PlatformColor = NSColor
#else
import UIKit
typealias PlatformFont = UIFont
typealias PlatformColor = UIColor
#endif

/// Tutte le scelte grafiche dell'editor in un unico posto.
/// Se vuoi cambiare dimensioni, colori o margini, si cambia qui.
enum EditorTheme {
    /// Larghezza massima della colonna di testo (stile Craft/Notion).
    static let columnWidth: CGFloat = 720

    #if os(macOS)
    static let bodySize: CGFloat = 15
    static let titleSize: CGFloat = 30
    static let sideMargin: CGFloat = 28
    static let topMargin: CGFloat = 28
    static var text: PlatformColor { .labelColor }
    static var secondary: PlatformColor { .secondaryLabelColor }
    static var marker: PlatformColor { .tertiaryLabelColor }
    static var accent: PlatformColor { .controlAccentColor }
    static var link: PlatformColor { .linkColor }
    static var codeBackground: PlatformColor { .quaternaryLabelColor }
    #else
    static let bodySize: CGFloat = 17
    static let titleSize: CGFloat = 28
    static let sideMargin: CGFloat = 20
    static let topMargin: CGFloat = 12
    static var text: PlatformColor { .label }
    static var secondary: PlatformColor { .secondaryLabel }
    static var marker: PlatformColor { .tertiaryLabel }
    static var accent: PlatformColor { .systemBlue }
    static var link: PlatformColor { .link }
    static var codeBackground: PlatformColor { .secondarySystemFill }
    #endif

    /// Margine laterale del testo: si allarga per tenere la colonna centrata.
    static func horizontalInset(forWidth width: CGFloat) -> CGFloat {
        max(sideMargin, (width - columnWidth) / 2 + sideMargin)
    }

    static var bodyFont: PlatformFont { .systemFont(ofSize: bodySize) }

    static var codeFont: PlatformFont { .monospacedSystemFont(ofSize: (bodySize * 0.9).rounded(), weight: .regular) }

    static func headingFont(level: Int) -> PlatformFont {
        let scales: [CGFloat] = [1.75, 1.4, 1.2, 1.1, 1.0, 1.0]
        let scale = scales[max(0, min(level, 6) - 1)]
        return .systemFont(ofSize: (bodySize * scale).rounded(), weight: level <= 2 ? .bold : .semibold)
    }

    static var paragraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 6
        return style
    }

    enum FontTrait { case bold, italic }

    static func font(_ font: PlatformFont, adding trait: FontTrait) -> PlatformFont {
        #if os(macOS)
        var traits = font.fontDescriptor.symbolicTraits
        traits.insert(trait == .bold ? .bold : .italic)
        let descriptor = font.fontDescriptor.withSymbolicTraits(traits)
        return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
        #else
        var traits = font.fontDescriptor.symbolicTraits
        traits.insert(trait == .bold ? .traitBold : .traitItalic)
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(traits) else { return font }
        return UIFont(descriptor: descriptor, size: font.pointSize)
        #endif
    }
}
