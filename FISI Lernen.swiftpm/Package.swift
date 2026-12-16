// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "FISI Lernen",
    platforms: [.iOS("16.0")],
    products: [
        .iOSApplication(
            name: "FISI Lernen",
            targets: ["AppModule"],
            bundleIdentifier: "de.fisi.lernen",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .pencil),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [.pad, .phone],
            supportedInterfaceOrientations: [.portrait, .landscapeLeft, .landscapeRight, .portraitUpsideDown(.when(deviceFamilies: [.pad]))]
        )
    ],
    targets: [
        .executableTarget(name: "AppModule", path: "Sources", resources: [.process("Resources")])
    ]
)
