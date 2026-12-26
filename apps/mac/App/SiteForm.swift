import AppKit
import BrowserCore

/// Asks for the name and the address of a site or a bookmark.
final class SiteForm: NSObject, NSTextFieldDelegate {
    private let name = NSTextField(), address = NSTextField(), alert = NSAlert(), core: Core, old: String

    private init(_ title: String, name: String, url: String, core: Core) {
        (self.core, old) = (core, url)
        super.init()
        (self.name.stringValue, address.stringValue) = (name, url)
        let labels = [String(localized: "Name"), String(localized: "Address")]
        let grid = NSGridView(views: zip(labels, [self.name, address]).map { [NSTextField(labelWithString: $0), $1] })
        (grid.rowSpacing, grid.columnSpacing, grid.rowAlignment) = (8, 8, .firstBaseline)
        grid.column(at: 0).xPlacement = .trailing
        for (label, field) in zip(labels, [self.name, address]) {
            field.setAccessibilityLabel(label)
            field.widthAnchor.constraint(equalToConstant: 230).isActive = true
            // Only the end of a long address would be seen.
            field.usesSingleLineMode = true
            field.cell?.isScrollable = true
        }
        address.delegate = self
        grid.setFrameSize(grid.fittingSize)
        alert.messageText = title
        alert.accessoryView = grid
        alert.window.initialFirstResponder = self.name
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    }

    /// Where the address leads, if it is one. Words to search for are none.
    private var url: String? {
        let text = address.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if text == old, !old.isEmpty { return old }
        guard let to = core.resolve(text: text) else { return nil }
        if !to.isSearch { return to.url }
        // Here it can only be an address, so a name that is not known on the web is one of the user's own network.
        guard text.contains("."), !text.contains(where: { $0.isWhitespace || "@!".contains($0) }), let own = core.resolve(text: "http://" + text), !own.isSearch else { return nil }
        return own.url
    }
    func controlTextDidChange(_ notification: Notification) { alert.buttons[0].isEnabled = url != nil }

    /// Nothing if the user changed their mind.
    static func ask(_ title: String, name: String = "", url: String = "", core: Core, in window: NSWindow) async -> (name: String, url: String)? {
        guard window.attachedSheet == nil else { return nil }
        let form = SiteForm(title, name: name, url: url, core: core)
        guard await form.alert.beginSheetModal(for: window) == .alertFirstButtonReturn, let url = form.url else { return nil }
        return (form.name.stringValue.split(whereSeparator: \.isWhitespace).joined(separator: " "), url)
    }
}
