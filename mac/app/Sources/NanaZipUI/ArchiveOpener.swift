import AppKit
import NanaZipKit

/// Opens an archive off the main thread, asking for a password when the
/// archive's headers are encrypted.
@MainActor
enum ArchiveOpener {
    static func open(_ url: URL, completion: @escaping @MainActor (Result<Archive, ArchiveError>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var isRetry = false
            while true {
                var delegate = ArchiveDelegate()
                let retry = isRetry
                delegate.password = {
                    DispatchQueue.main.sync { askPassword(for: url, afterWrongPassword: retry) }
                }
                let result: Result<Archive, ArchiveError>
                do {
                    result = .success(try Archive(url: url, delegate: delegate))
                } catch ArchiveError.wrongPassword {
                    isRetry = true
                    continue
                } catch let error as ArchiveError {
                    result = .failure(error)
                } catch {
                    result = .failure(.failed(error.localizedDescription))
                }
                DispatchQueue.main.async { completion(result) }
                return
            }
        }
    }

    private static func askPassword(for url: URL, afterWrongPassword: Bool) -> String? {
        let alert = NSAlert()
        alert.icon = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)
        alert.messageText = String(localized: "Enter the password for “\(url.lastPathComponent)”")
        alert.informativeText = afterWrongPassword
            ? String(localized: "That password did not work. Try again.")
            : String(localized: "The contents of this archive are encrypted.")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = String(localized: "Password")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn, !field.stringValue.isEmpty else { return nil }
        return field.stringValue
    }
}
