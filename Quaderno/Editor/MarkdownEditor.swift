import SwiftUI

// Il campo di testo vero e proprio. SwiftUI da solo non basta per colorare
// il Markdown mentre scrivi, quindi usiamo i componenti di sistema:
// NSTextView su Mac e UITextView su iPhone.

#if os(macOS)
import AppKit

struct MarkdownEditor: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = CenteredTextView(frame: .zero)
        textView.delegate = context.coordinator
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.typingAttributes = MarkdownHighlighter.baseAttributes
        textView.string = text
        context.coordinator.highlight(textView)

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            textView.string = text
            context.coordinator.highlight(textView)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownEditor

        init(_ parent: MarkdownEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            if !textView.hasMarkedText() {
                highlight(textView)
            }
            parent.text = textView.string
        }

        func highlight(_ textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            MarkdownHighlighter.apply(to: storage)
            textView.typingAttributes = MarkdownHighlighter.baseAttributes
        }
    }
}

/// NSTextView che tiene il testo in una colonna centrata e incolla solo testo semplice.
final class CenteredTextView: NSTextView {
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let horizontal = EditorTheme.horizontalInset(forWidth: newSize.width)
        if textContainerInset.width != horizontal {
            textContainerInset = NSSize(width: horizontal, height: 8)
        }
    }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [.string]
    }
}

#else
import UIKit

struct MarkdownEditor: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let textView = CenteredUITextView(frame: .zero)
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.dataDetectorTypes = []
        textView.typingAttributes = MarkdownHighlighter.baseAttributes
        textView.text = text
        context.coordinator.highlight(textView)
        textView.inputAccessoryView = context.coordinator.makeAccessoryBar(for: textView)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        if textView.text != text {
            textView.text = text
            context.coordinator.highlight(textView)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MarkdownEditor

        init(_ parent: MarkdownEditor) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            if textView.markedTextRange == nil {
                highlight(textView)
            }
            parent.text = textView.text ?? ""
        }

        func highlight(_ textView: UITextView) {
            MarkdownHighlighter.apply(to: textView.textStorage)
            textView.typingAttributes = MarkdownHighlighter.baseAttributes
        }

        // MARK: Barra sopra la tastiera

        func makeAccessoryBar(for textView: UITextView) -> UIView {
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
            weak var weakTextView = textView

            func button(_ symbol: String, _ action: @escaping (UITextView) -> Void) -> UIBarButtonItem {
                UIBarButtonItem(image: UIImage(systemName: symbol), primaryAction: UIAction { _ in
                    guard let textView = weakTextView else { return }
                    action(textView)
                })
            }

            toolbar.items = [
                button("number") { [weak self] tv in self?.insertLinePrefix("# ", in: tv) },
                button("list.bullet") { [weak self] tv in self?.insertLinePrefix("- ", in: tv) },
                button("checklist") { [weak self] tv in self?.insertLinePrefix("- [ ] ", in: tv) },
                button("bold") { [weak self] tv in self?.wrap("**", "**", in: tv) },
                button("italic") { [weak self] tv in self?.wrap("*", "*", in: tv) },
                button("link") { [weak self] tv in self?.wrap("[[", "]]", in: tv) },
                .flexibleSpace(),
                button("keyboard.chevron.compact.down") { tv in _ = tv.resignFirstResponder() },
            ]
            toolbar.sizeToFit()
            return toolbar
        }

        private func insertLinePrefix(_ prefix: String, in textView: UITextView) {
            let nsText = (textView.text ?? "") as NSString
            let selection = textView.selectedRange
            let lineStart = nsText.lineRange(for: NSRange(location: selection.location, length: 0)).location
            textView.selectedRange = NSRange(location: lineStart, length: 0)
            textView.insertText(prefix)
            textView.selectedRange = NSRange(location: selection.location + (prefix as NSString).length,
                                             length: selection.length)
        }

        private func wrap(_ opening: String, _ closing: String, in textView: UITextView) {
            let nsText = (textView.text ?? "") as NSString
            let selection = textView.selectedRange
            let selected = nsText.substring(with: selection)
            textView.insertText(opening + selected + closing)
            textView.selectedRange = NSRange(location: selection.location + (opening as NSString).length,
                                             length: (selected as NSString).length)
        }
    }
}

/// UITextView che tiene il testo in una colonna centrata (utile su iPad).
final class CenteredUITextView: UITextView {
    override func layoutSubviews() {
        super.layoutSubviews()
        let horizontal = EditorTheme.horizontalInset(forWidth: bounds.width)
        if textContainerInset.left != horizontal {
            textContainerInset = UIEdgeInsets(top: 8, left: horizontal, bottom: 48, right: horizontal)
        }
    }
}
#endif
