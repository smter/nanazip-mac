import NanaZipKit
import SwiftUI

// PROTOTYPE (ticket 07).
@MainActor
public func prototypeLayout(_ name: String, session: ArchiveSession) -> AnyView {
    switch name {
    case "a": AnyView(LayoutA(session: session))
    case "b": AnyView(LayoutB(session: session))
    default: AnyView(LayoutC(session: session))
    }
}
