// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GenUI",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "GenUI", targets: ["GenUI"]),
    ],
    targets: [
        // 图纸的格式、检查和交互逻辑。不含界面,可以单独测试。
        .target(name: "GenUICore"),
        // 请模型写图纸:提示词、模型的接口、密钥存放。
        .target(name: "GenUIAgent", dependencies: ["GenUICore"], resources: [.copy("Resources")]),
        // 窗口、设备、组件和系统自己的几个界面。
        .executableTarget(name: "GenUI", dependencies: ["GenUICore", "GenUIAgent"], resources: [.copy("Resources")]),
        // 测试用的几个画好的界面。不进应用。
        .target(name: "Fixtures", dependencies: ["GenUICore"], path: "Tests/Fixtures", resources: [.copy("Screens")]),
        .testTarget(name: "GenUICoreTests", dependencies: ["GenUICore", "Fixtures"]),
        .testTarget(name: "GenUIAgentTests", dependencies: ["GenUIAgent", "GenUICore"]),
        .testTarget(name: "GenUITests", dependencies: ["GenUI", "GenUIAgent", "GenUICore", "Fixtures"]),
    ]
)
