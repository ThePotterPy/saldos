// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SaldoDeViaje",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "SaldoDeViaje", targets: ["SaldoApp"]),
        .library(name: "SaldoCore", targets: ["SaldoCore"])
    ],
    targets: [
        .target(name: "SaldoApp", dependencies: ["SaldoCore"]),
        .target(name: "SaldoCore"),
        .testTarget(name: "SaldoCoreTests", dependencies: ["SaldoCore"])
    ]
)
