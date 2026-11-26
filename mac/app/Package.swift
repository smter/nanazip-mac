// swift-tools-version:6.0
import PackageDescription

// libNanaZipEngine.a comes from `make -C mac`; see mac/README.md.
let engineLibraryDirectory = Context.packageDirectory + "/../../build/mac/lib"

let package = Package(
    name: "NanaZip",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CNanaZipEngine",
            linkerSettings: [
                .unsafeFlags(["-L" + engineLibraryDirectory]),
                .linkedLibrary("NanaZipEngine"),
                .linkedLibrary("c++"),
            ]
        ),
        .target(name: "NanaZipKit", dependencies: ["CNanaZipEngine"]),
        .target(name: "NanaZipUI", dependencies: ["NanaZipKit"]),
        .executableTarget(name: "NanaZip", dependencies: ["NanaZipUI"]),
        .executableTarget(name: "nanazip-ui-check", dependencies: ["NanaZipUI"]),
        .executableTarget(name: "nanazip-kit-check", dependencies: ["NanaZipKit"]),
    ],
    swiftLanguageModes: [.v5]
)
