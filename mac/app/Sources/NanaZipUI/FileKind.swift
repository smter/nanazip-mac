import AppKit
import UniformTypeIdentifiers

/// Finder's icon and kind text for a file name, looked up by extension.
@MainActor
enum FileKind {
    private static var descriptions: [String: String] = [:]
    private static var icons: [String: NSImage] = [:]
    static let folderIcon = NSWorkspace.shared.icon(for: .folder)
    static let folderDescription = String(localized: "Folder")

    static func description(forFileNamed name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        if let known = descriptions[ext] { return known }
        let type = UTType(filenameExtension: ext)
        let text: String = if ext.isEmpty {
            String(localized: "Document")
        } else if let type, !type.isDynamic, let described = type.localizedDescription {
            // The system's descriptions start in lower case ("text"); Finder's do not.
            described.prefix(1).localizedUppercase + described.dropFirst()
        } else {
            String(localized: "\(ext.uppercased()) File")
        }
        descriptions[ext] = text
        return text
    }

    static func icon(forFileAt url: URL) -> NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }

    static func icon(forFileNamed name: String) -> NSImage {
        let ext = (name as NSString).pathExtension.lowercased()
        if let known = icons[ext] { return known }
        let icon = NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
        icons[ext] = icon
        return icon
    }
}
