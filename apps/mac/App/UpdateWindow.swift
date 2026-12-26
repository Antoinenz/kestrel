import AppKit

/// What a newer version brings, and the choice of having it now.
final class UpdateView: NSView {
    private let sign = NSImageView(), title: NSTextField, about = NSTextField(wrappingLabelWithString: String(localized: "Your tabs come back after relaunching."))
    let notes = NSTextView.scrollableTextView()
    private var later: NSButton!, now: NSButton!
    private let answer: (_ now: Bool) -> Void

    static func window(for release: Updater.Release, answer: @escaping (_ now: Bool) -> Void) -> NSWindow {
        let view = UpdateView(release, answer: answer)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        window.contentView = view
        window.contentMinSize = NSSize(width: 420, height: 300)
        window.title = String(localized: "Software Update")
        (window.titleVisibility, window.titlebarAppearsTransparent) = (.hidden, true)
        return window
    }

    private init(_ release: Updater.Release, answer: @escaping (Bool) -> Void) {
        title = NSTextField(wrappingLabelWithString: String(localized: "Version \(release.version) is ready"))
        self.answer = answer
        super.init(frame: .zero)
        sign.image = NSApp.applicationIconImage
        sign.setAccessibilityElement(false)
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        about.textColor = .secondaryLabelColor
        let text = notes.documentView as! NSTextView, words = Self.formatted(release.notes)
        text.isEditable = false
        text.textContainerInset = NSSize(width: 12, height: 14)
        text.textStorage?.setAttributedString(words)
        notes.wantsLayer = true
        notes.layer?.cornerRadius = 10
        notes.layer?.masksToBounds = true
        later = NSButton(title: String(localized: "Later"), target: self, action: #selector(putOff))
        now = NSButton(title: String(localized: "Relaunch Now"), target: self, action: #selector(relaunch))
        (later.keyEquivalent, now.keyEquivalent) = ("\u{1b}", "\r")
        for button in [later!, now!] { button.controlSize = .large }
        for view in [sign, title, about, notes, later!, now!] { addSubview(view) }
        // As tall as there is something to read, up to a point.
        let height = words.boundingRect(with: NSSize(width: 438, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        setFrameSize(NSSize(width: 520, height: 152 + min(380, max(110, height.rounded(.up) + 30))))
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func putOff() { answer(false) }
    @objc private func relaunch() { answer(true) }

    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        let width = bounds.width
        lay(sign, 18, 14, 56, 56)
        lay(title, 84, 22, width - 104, 20)
        lay(about, 84, 44, width - 104, 18)
        lay(notes, 20, 84, width - 40, bounds.height - 152)
        var end = width - 20
        for button in [now!, later!] {
            let size = NSSize(width: max(90, button.intrinsicContentSize.width + 12), height: button.intrinsicContentSize.height)
            lay(button, end - size.width, bounds.height - 20 - size.height, size.width, size.height)
            end -= size.width + 10
        }
    }

    /// The part of CHANGELOG.md that is about a version, made readable. It knows what that file uses: headings, lists,
    /// and words in bold or code.
    static func formatted(_ markdown: String) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for line in markdown.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !line.isEmpty {
            let isHeading = line.hasPrefix("#"), isItem = line.hasPrefix("- ")
            let style = NSMutableParagraphStyle()
            (style.paragraphSpacing, style.paragraphSpacingBefore) = (6, isHeading && out.length > 0 ? 10 : 0)
            if isItem { (style.headIndent, style.tabStops) = (14, [NSTextTab(textAlignment: .natural, location: 14)]) }
            let words = isHeading ? String(line.drop { $0 == "#" || $0 == " " }) : isItem ? String(line.dropFirst(2)) : line
            func add(_ text: String, _ font: NSFont, _ colour: NSColor = .labelColor) {
                out.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: colour, .paragraphStyle: style]))
            }
            if out.length > 0 { out.append(NSAttributedString(string: "\n", attributes: out.attributes(at: out.length - 1, effectiveRange: nil))) }
            if isItem { add("•\t", .systemFont(ofSize: 13), .secondaryLabelColor) }
            guard let parsed = try? AttributedString(markdown: words, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else {
                add(words, .systemFont(ofSize: 13))
                continue
            }
            for run in parsed.runs {
                let kind = run.inlinePresentationIntent ?? []
                let font: NSFont = isHeading ? .systemFont(ofSize: 13, weight: .bold) : kind.contains(.code) ? .monospacedSystemFont(ofSize: 12, weight: .regular)
                    : .systemFont(ofSize: 13, weight: kind.contains(.stronglyEmphasized) ? .semibold : .regular)
                add(String(parsed[run.range].characters), font)
            }
        }
        return out
    }
}
