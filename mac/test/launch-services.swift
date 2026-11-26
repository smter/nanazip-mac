import AppKit
import UniformTypeIdentifiers

// Prints, for each extension, the app that opens it by default and whether
// the given app is offered under Open With, as "ext<TAB>default<TAB>yes|no".
// usage: launch-services <NanaZip.app> <extension>...

let app = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
for ext in CommandLine.arguments.dropFirst(2) {
    guard let type = UTType(filenameExtension: ext) else {
        print("\(ext)\tnone\tno")
        continue
    }
    let offered = NSWorkspace.shared.urlsForApplications(toOpen: type).map { $0.resolvingSymlinksInPath() }
    let standard = NSWorkspace.shared.urlForApplication(toOpen: type)?.lastPathComponent ?? "none"
    print("\(ext)\t\(standard)\t\(offered.contains(app) ? "yes" : "no")")
}
