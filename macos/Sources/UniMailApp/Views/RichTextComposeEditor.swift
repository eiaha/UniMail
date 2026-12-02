import SwiftUI
import AppKit
import UniMailCore

/// Native macOS AppKit `NSTextView` WYSIWYG rich-text editor controller supporting
/// bold/italic/underline/strikethrough, font sizing, text & highlight colors, alignment,
/// bullet lists, native tables, hyperlinks, inline images, and clean HTML + CID export.
@MainActor
final class RichTextEditorController {
    weak var textView: NSTextView?

    private var defaultParagraphStyle: NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 4
        return p
    }

    private var defaultFont: NSFont {
        NSFont.systemFont(ofSize: 14)
    }

    private func activeTypingFont() -> NSFont {
        guard let tv = textView else { return defaultFont }
        if tv.selectedRange().length > 0,
           let storage = tv.textStorage,
           let f = storage.attribute(.font, at: tv.selectedRange().location, effectiveRange: nil) as? NSFont {
            return f
        }
        return (tv.typingAttributes[.font] as? NSFont) ?? defaultFont
    }

    private func applyToSelectionOrTyping(_ mutate: (NSMutableDictionary) -> Void) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let range = tv.selectedRange()
        if range.length > 0 {
            storage.beginEditing()
            storage.enumerateAttributes(in: range, options: []) { attrs, subRange, _ in
                let mutable = NSMutableDictionary(dictionary: attrs)
                mutate(mutable)
                if let converted = mutable as? [NSAttributedString.Key: Any] {
                    storage.setAttributes(converted, range: subRange)
                }
            }
            storage.endEditing()
            tv.didChangeText()
        } else {
            let mutable = NSMutableDictionary(dictionary: tv.typingAttributes)
            if mutable[NSAttributedString.Key.font] == nil {
                mutable[NSAttributedString.Key.font] = defaultFont
            }
            mutate(mutable)
            if let converted = mutable as? [NSAttributedString.Key: Any] {
                tv.typingAttributes = converted
            }
        }
        tv.window?.makeFirstResponder(tv)
    }

    func toggleBold() {
        let fm = NSFontManager.shared
        let currentlyBold = fm.traits(of: activeTypingFont()).contains(.boldFontMask)
        applyToSelectionOrTyping { attrs in
            let base = (attrs[NSAttributedString.Key.font] as? NSFont) ?? self.defaultFont
            attrs[NSAttributedString.Key.font] = currentlyBold
                ? fm.convert(base, toNotHaveTrait: .boldFontMask)
                : fm.convert(base, toHaveTrait: .boldFontMask)
        }
    }

    func toggleItalic() {
        let fm = NSFontManager.shared
        let currentlyItalic = fm.traits(of: activeTypingFont()).contains(.italicFontMask)
        applyToSelectionOrTyping { attrs in
            let base = (attrs[NSAttributedString.Key.font] as? NSFont) ?? self.defaultFont
            attrs[NSAttributedString.Key.font] = currentlyItalic
                ? fm.convert(base, toNotHaveTrait: .italicFontMask)
                : fm.convert(base, toHaveTrait: .italicFontMask)
        }
    }

    func toggleUnderline() {
        guard let tv = textView else { return }
        let hasUnderline: Bool
        if tv.selectedRange().length > 0, let storage = tv.textStorage {
            hasUnderline = ((storage.attribute(.underlineStyle, at: tv.selectedRange().location, effectiveRange: nil) as? Int) ?? 0) != 0
        } else {
            hasUnderline = ((tv.typingAttributes[.underlineStyle] as? Int) ?? 0) != 0
        }
        applyToSelectionOrTyping { attrs in
            attrs[NSAttributedString.Key.underlineStyle] = hasUnderline ? 0 : NSUnderlineStyle.single.rawValue
        }
    }

    func toggleStrikethrough() {
        guard let tv = textView else { return }
        let hasStrike: Bool
        if tv.selectedRange().length > 0, let storage = tv.textStorage {
            hasStrike = ((storage.attribute(.strikethroughStyle, at: tv.selectedRange().location, effectiveRange: nil) as? Int) ?? 0) != 0
        } else {
            hasStrike = ((tv.typingAttributes[.strikethroughStyle] as? Int) ?? 0) != 0
        }
        applyToSelectionOrTyping { attrs in
            attrs[NSAttributedString.Key.strikethroughStyle] = hasStrike ? 0 : NSUnderlineStyle.single.rawValue
        }
    }

    func setFontSize(_ size: CGFloat) {
        let fm = NSFontManager.shared
        applyToSelectionOrTyping { attrs in
            let base = (attrs[NSAttributedString.Key.font] as? NSFont) ?? self.defaultFont
            attrs[NSAttributedString.Key.font] = fm.convert(base, toSize: size)
        }
    }

    func setTextColor(_ color: NSColor) {
        applyToSelectionOrTyping { attrs in
            attrs[NSAttributedString.Key.foregroundColor] = color
        }
    }

    func setHighlightColor(_ color: NSColor?) {
        applyToSelectionOrTyping { attrs in
            if let color {
                attrs[NSAttributedString.Key.backgroundColor] = color
            } else {
                attrs.removeObject(forKey: NSAttributedString.Key.backgroundColor)
            }
        }
    }

    func setAlignment(_ alignment: NSTextAlignment) {
        guard let tv = textView else { return }
        tv.setAlignment(alignment, range: tv.selectedRange())
        tv.didChangeText()
        tv.window?.makeFirstResponder(tv)
    }

    func insertBulletList() {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let range = tv.selectedRange()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: defaultFont,
            .foregroundColor: NSColor.textColor,
            .paragraphStyle: defaultParagraphStyle
        ]
        let prefix = (range.location > 0 && !(storage.string as NSString).substring(to: range.location).hasSuffix("\n")) ? "\n" : ""
        let bulletText = NSAttributedString(string: "\(prefix)• ", attributes: attrs)
        storage.replaceCharacters(in: range, with: bulletText)
        tv.setSelectedRange(NSRange(location: range.location + bulletText.length, length: 0))
        tv.didChangeText()
        tv.window?.makeFirstResponder(tv)
    }

    func insertTable(rows: Int = 3, columns: Int = 3) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let table = NSTextTable()
        table.numberOfColumns = columns
        table.collapsesBorders = true
        table.hidesEmptyCells = false

        let result = NSMutableAttributedString()
        let insertLoc = tv.selectedRange().location
        if insertLoc > 0 && !(storage.string as NSString).substring(to: insertLoc).hasSuffix("\n") {
            result.append(NSAttributedString(string: "\n"))
        }

        for r in 0..<rows {
            for c in 0..<columns {
                let block = NSTextTableBlock(
                    table: table,
                    startingRow: r,
                    rowSpan: 1,
                    startingColumn: c,
                    columnSpan: 1
                )
                block.setWidth(1.0, type: .absoluteValueType, for: .border)
                block.setBorderColor(NSColor.separatorColor)
                block.setWidth(6.0, type: .absoluteValueType, for: .padding)
                if r == 0 {
                    block.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.09)
                }

                let style = NSMutableParagraphStyle()
                style.textBlocks = [block]
                style.lineSpacing = 3
                let cellText = (r == 0) ? "列 \(c + 1)\n" : "内容\n"
                let cellAttrs: [NSAttributedString.Key: Any] = [
                    .font: r == 0 ? NSFont.boldSystemFont(ofSize: 13) : NSFont.systemFont(ofSize: 13),
                    .foregroundColor: NSColor.textColor,
                    .paragraphStyle: style
                ]
                result.append(NSAttributedString(string: cellText, attributes: cellAttrs))
            }
        }
        result.append(NSAttributedString(string: "\n", attributes: [
            .font: defaultFont,
            .foregroundColor: NSColor.textColor,
            .paragraphStyle: defaultParagraphStyle
        ]))

        storage.replaceCharacters(in: tv.selectedRange(), with: result)
        tv.didChangeText()
        tv.window?.makeFirstResponder(tv)
    }

    func insertLink(title: String, urlString: String) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURLStr = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: cleanURLStr), !cleanTitle.isEmpty else { return }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: activeTypingFont(),
            .link: url,
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]
        let linkAttr = NSMutableAttributedString(string: cleanTitle, attributes: attrs)
        linkAttr.append(NSAttributedString(string: " ", attributes: [
            .font: defaultFont,
            .foregroundColor: NSColor.textColor
        ]))
        let range = tv.selectedRange()
        storage.replaceCharacters(in: range, with: linkAttr)
        tv.setSelectedRange(NSRange(location: range.location + linkAttr.length, length: 0))
        tv.didChangeText()
        tv.window?.makeFirstResponder(tv)
    }

    func insertInlineImage(_ image: NSImage, filename: String = "inline-image.png") {
        guard let tv = textView, let storage = tv.textStorage else { return }
        // Scale display dimensions cleanly for readability while keeping crisp PNG data
        let maxDisplayWidth: CGFloat = 520
        let displaySize: NSSize
        if image.size.width > maxDisplayWidth && image.size.width > 0 {
            let ratio = maxDisplayWidth / image.size.width
            displaySize = NSSize(width: maxDisplayWidth, height: image.size.height * ratio)
        } else {
            displaySize = image.size
        }

        let attachment = NSTextAttachment()
        if let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let pngData = rep.representation(using: .png, properties: [:]) {
            let wrapper = FileWrapper(regularFileWithContents: pngData)
            wrapper.preferredFilename = filename
            attachment.fileWrapper = wrapper
        }
        attachment.image = image
        attachment.bounds = NSRect(origin: .zero, size: displaySize)

        let attrImg = NSMutableAttributedString(attachment: attachment)
        attrImg.append(NSAttributedString(string: "\n", attributes: [
            .font: defaultFont,
            .foregroundColor: NSColor.textColor,
            .paragraphStyle: defaultParagraphStyle
        ]))
        let range = tv.selectedRange()
        storage.replaceCharacters(in: range, with: attrImg)
        tv.setSelectedRange(NSRange(location: range.location + attrImg.length, length: 0))
        tv.didChangeText()
        tv.window?.makeFirstResponder(tv)
    }

    func setPlainText(_ text: String) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: defaultFont,
            .foregroundColor: NSColor.textColor,
            .paragraphStyle: defaultParagraphStyle
        ]
        storage.setAttributedString(NSAttributedString(string: text, attributes: attrs))
        tv.typingAttributes = attrs
    }

    func replacePlainSubstring(_ oldText: String, with newText: String) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let fullStr = storage.string as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: defaultFont,
            .foregroundColor: NSColor.textColor,
            .paragraphStyle: defaultParagraphStyle
        ]
        if !oldText.isEmpty {
            let found = fullStr.range(of: oldText, options: .backwards)
            if found.location != NSNotFound {
                storage.replaceCharacters(in: found, with: NSAttributedString(string: newText, attributes: attrs))
                tv.didChangeText()
                return
            }
        }
        if !newText.isEmpty {
            storage.append(NSAttributedString(string: newText, attributes: attrs))
            tv.didChangeText()
        }
    }

    /// Exports clean, email-safe HTML + plain text fallback + RFC 2387 `cid:` inline image attachments.
    func exportPayload() -> (plainText: String, htmlBody: String, inlineAttachments: [OutgoingAttachment]) {
        guard let tv = textView, let storage = tv.textStorage else {
            return ("", "", [])
        }
        let plainText = storage.string.replacingOccurrences(of: "\u{FFFC}", with: "")
        let working = NSMutableAttributedString(attributedString: storage)
        var inlineAttachments: [OutgoingAttachment] = []
        var placeholderToCID: [(placeholder: String, cid: String, width: Int)] = []

        // 1. Replace every NSTextAttachment image with a unique placeholder token & extract PNG data
        var attachmentRanges: [(NSRange, NSTextAttachment)] = []
        working.enumerateAttribute(.attachment, in: NSRange(location: 0, length: working.length), options: []) { val, range, _ in
            if let att = val as? NSTextAttachment {
                attachmentRanges.append((range, att))
            }
        }
        for (idx, (range, att)) in attachmentRanges.reversed().enumerated() {
            let pngData: Data?
            if let wrapperData = att.fileWrapper?.regularFileContents, !wrapperData.isEmpty {
                pngData = wrapperData
            } else if let img = att.image,
                      let tiff = img.tiffRepresentation,
                      let rep = NSBitmapImageRep(data: tiff) {
                pngData = rep.representation(using: .png, properties: [:])
            } else {
                pngData = nil
            }
            guard let data = pngData else { continue }
            let cid = "inline-\(idx)-\(UUID().uuidString.prefix(8))@unimail.local"
            let filename = att.fileWrapper?.preferredFilename ?? "image-\(idx + 1).png"
            inlineAttachments.append(OutgoingAttachment(
                filename: filename,
                mimeType: "image/png",
                data: data,
                contentId: cid,
                isInline: true
            ))
            let token = "__UNIMAIL_CID_\(idx)_\(UUID().uuidString.prefix(6))__"
            let width = att.bounds.width > 0 ? Int(att.bounds.width.rounded()) : 480
            placeholderToCID.append((token, cid, width))
            working.replaceCharacters(in: range, with: NSAttributedString(string: token))
        }

        // 2. Convert rich NSAttributedString to standards-compliant HTML
        let fullRange = NSRange(location: 0, length: working.length)
        var html = ""
        if let htmlData = try? working.data(
            from: fullRange,
            documentAttributes: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ]
        ), let rawHTML = String(data: htmlData, encoding: .utf8) {
            html = rawHTML
        } else {
            html = MarkdownEmailRenderer.renderHTML(from: plainText)
        }

        // 3. Swap placeholder tokens into responsive inline `cid:` `<img>` tags
        for item in placeholderToCID {
            let imgTag = #"<img src="cid:\#(item.cid)" style="max-width:100%;width:\#(item.width)px;height:auto;border-radius:6px;display:block;margin:8px 0;" alt="image">"#
            html = html.replacingOccurrences(of: item.placeholder, with: imgTag)
        }

        return (plainText, html, inlineAttachments)
    }
}

struct RichTextComposeEditor: NSViewRepresentable {
    let controller: RichTextEditorController
    @Binding var plainTextMirror: String
    var initialText: String

    func makeCoordinator() -> Coordinator {
        Coordinator(plainTextMirror: $plainTextMirror)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.isRichText = true
        textView.importsGraphics = true
        textView.allowsImageEditing = true
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.usesFontPanel = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 18, height: 14)
        textView.autoresizingMask = [.width]
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = context.coordinator

        let pStyle = NSMutableParagraphStyle()
        pStyle.lineSpacing = 4
        let defaultAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14),
            .foregroundColor: NSColor.textColor,
            .paragraphStyle: pStyle
        ]
        textView.typingAttributes = defaultAttrs
        if !initialText.isEmpty {
            textView.textStorage?.setAttributedString(NSAttributedString(string: initialText, attributes: defaultAttrs))
        }

        scrollView.documentView = textView
        controller.textView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        if let tv = nsView.documentView as? NSTextView {
            controller.textView = tv
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var plainTextMirror: String

        init(plainTextMirror: Binding<String>) {
            _plainTextMirror = plainTextMirror
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let clean = tv.string.replacingOccurrences(of: "\u{FFFC}", with: "")
            if plainTextMirror != clean {
                plainTextMirror = clean
            }
        }
    }
}
