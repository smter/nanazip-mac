import AppKit
import SwiftUI

/// Draws windows into PNG files without a screen capture, which is how the
/// app's appearance is checked from a command line session.
@MainActor
public enum Snapshot {
    /// A window holding `content`, placed far off screen.
    public static func window<Content: View>(size: CGSize, @ViewBuilder content: () -> Content) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        let host = NSHostingController(rootView: content())
        host.sceneBridgingOptions = [.all]
        window.contentViewController = host
        window.setContentSize(size)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        return window
    }

    public static func settle(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// Writes `window` including its title bar as a PNG at the screen's scale.
    public static func write(_ window: NSWindow, to url: URL) throws {
        guard let frameView = window.contentView?.superview,
              let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds),
              let png = { frameView.cacheDisplay(in: frameView.bounds, to: rep); return rep.representation(using: .png, properties: [:]) }()
        else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: url)
    }
}
