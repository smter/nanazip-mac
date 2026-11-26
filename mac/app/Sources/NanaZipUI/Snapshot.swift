import AppKit
import SwiftUI

/// Draws a window into a PNG without putting it on screen. This is how the
/// app's appearance is checked where no screen capture is available.
@MainActor
public enum Snapshot {
    public static func window<Content: View>(
        size: CGSize, title: String = "", dark: Bool = false, toolbarStyle: NSWindow.ToolbarStyle = .unified,
        @ViewBuilder content: () -> Content
    ) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.title = title
        window.toolbarStyle = toolbarStyle
        let host = NSHostingController(rootView: content())
        host.sceneBridgingOptions = [.all]
        window.contentViewController = host
        window.setContentSize(size)
        return window
    }

    /// Lets the run loop spin so SwiftUI finishes layout, then writes `window`
    /// as a PNG at 2x.
    public static func write(_ window: NSWindow, to url: URL, settle: TimeInterval = 1.0) throws {
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        guard let frameView = window.contentView?.superview,
              let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        frameView.cacheDisplay(in: frameView.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }
}
