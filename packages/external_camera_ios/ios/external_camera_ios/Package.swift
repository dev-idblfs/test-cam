// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "external_camera_ios",
    platforms: [.iOS(.v15)],
    products: [.library(name: "external-camera-ios", targets: ["external_camera_ios"])],
    dependencies: [.package(name: "FlutterFramework", path: "../FlutterFramework")],
    targets: [.target(name: "external_camera_ios", dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
    ])]
)
