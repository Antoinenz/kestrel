import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Saves a picture that has arrived where the user says, under the name and in the format that they choose.
enum SaveImage {
    typealias Answer = (file: URL, type: UTType)

    /// The checks answer for themselves: a save panel is another program's window, which they can't keep off the screen.
    static var ask: (_ name: String, _ types: [UTType], _ folder: URL, _ window: NSWindow?) async -> Answer? = panel

    /// Where it went, or nothing if the user did not want it after all. `arrived` is left for the caller to remove.
    static func place(_ arrived: URL, folder: URL, over window: NSWindow?) async -> URL? {
        let (own, others) = types(of: arrived)
        guard let answer = await ask(arrived.lastPathComponent, [own] + others, folder, window) else { return nil }
        do {
            try await write(arrived, to: answer.file, as: answer.type == own ? nil : answer.type)
            return answer.file
        } catch {
            if let window { _ = await NSAlert(error: error).beginSheetModal(for: window) }
            return nil
        }
    }

    /// What it is, and what else it can be made into. A drawing that macOS can't read, such as an SVG, stays as it is.
    nonisolated private static func types(of file: URL) -> (UTType, [UTType]) {
        let source = CGImageSourceCreateWithURL(file as CFURL, nil)
        let read = source.flatMap(CGImageSourceGetType).flatMap { UTType($0 as String) }
        let own = read ?? UTType(filenameExtension: file.pathExtension) ?? .data
        guard read != nil else { return (own, []) }
        let can = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])
        return (own, [UTType.png, .jpeg, .heic, .tiff].filter { $0 != own && can.contains($0.identifier) })
    }

    private static func panel(_ name: String, _ types: [UTType], _ folder: URL, _ window: NSWindow?) async -> Answer? {
        let panel = NSSavePanel()
        panel.directoryURL = folder
        panel.allowedContentTypes = types
        // Its own menu of formats, which also changes the ending of the name.
        panel.showsContentTypes = types.count > 1
        panel.currentContentType = types.first
        panel.nameFieldStringValue = name
        (panel.canCreateDirectories, panel.isExtensionHidden) = (true, false)
        let answer = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        guard answer == .OK, let file = panel.url else { return nil }
        return (file, panel.currentContentType ?? types[0])
    }

    /// Nothing that is there already is lost if it goes wrong: the new file is made beside the one that arrived.
    @concurrent private static func write(_ arrived: URL, to file: URL, as type: UTType?) async throws {
        var new = arrived
        if let type {
            new = arrived.deletingLastPathComponent().appending(path: "converted")
            try convert(arrived, to: new, as: type)
        }
        if FileManager.default.fileExists(atPath: file.path) {
            _ = try FileManager.default.replaceItemAt(file, withItemAt: new)
        } else {
            try FileManager.default.moveItem(at: new, to: file)
        }
    }

    nonisolated private static func convert(_ from: URL, to: URL, as type: UTType) throws {
        guard let source = CGImageSourceCreateWithURL(from as CFURL, nil),
              let out = CGImageDestinationCreateWithURL(to as CFURL, type.identifier as CFString, 1, nil) else { throw CocoaError(.fileReadCorruptFile) }
        let how = [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary
        // A JPEG can't be seen through, and what could would turn black.
        if type == .jpeg, let image = CGImageSourceCreateImageAtIndex(source, 0, nil), ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo),
           let flat = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
            let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            flat.setFillColor(.white)
            flat.fill(all)
            flat.draw(image, in: all)
            guard let white = flat.makeImage() else { throw CocoaError(.fileWriteUnknown) }
            // Which way up it is goes along.
            let old = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            var kept = [kCGImageDestinationLossyCompressionQuality: 0.92 as Any]
            kept[kCGImagePropertyOrientation] = old?[kCGImagePropertyOrientation]
            CGImageDestinationAddImage(out, white, kept as CFDictionary)
        } else {
            CGImageDestinationAddImageFromSource(out, source, 0, how)
        }
        guard CGImageDestinationFinalize(out) else { throw CocoaError(.fileWriteUnknown) }
    }
}
