import AppKit
import UniformTypeIdentifiers

/// Finder's icon and kind text for a file name, looked up by extension.
@MainActor
enum FileKind {
    private static var descriptions: [String: String] = [:]
    private static var icons: [String: NSImage] = [:]
    static let folderIcon = NSWorkspace.shared.icon(for: .folder)
    static let folderDescription = UTType.folder.localizedDescription ?? "Folder"

    static func description(forFileNamed name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        if let known = descriptions[ext] { return known }
        let type = UTType(filenameExtension: ext)
        let text: String = if ext.isEmpty {
            "Document"
        } else if let type, !type.isDynamic, let described = type.localizedDescription {
            described
        } else {
            "\(ext.uppercased()) File"
        }
        descriptions[ext] = text
        return text
    }

    static func icon(forFileNamed name: String) -> NSImage {
        let ext = (name as NSString).pathExtension.lowercased()
        if let known = icons[ext] { return known }
        let icon = NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
        icons[ext] = icon
        return icon
    }
}
