// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ExoKey",
    platforms: [.macOS(.v13)],
    dependencies: [
        // Calculator engine (units, currencies, crypto, dates, times): github.com/jandiradmin/ExoCalc
        .package(url: "https://github.com/jandiradmin/ExoCalc.git", branch: "main"),
    ],
    targets: [
        .executableTarget(
            name: "ExoKey",
            dependencies: [.product(name: "ExoCalcCore", package: "ExoCalc")],
            path: "Sources/ExoKey",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
    ]
)
