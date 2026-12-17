// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CameraModules",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "CameraFeature", targets: ["CameraFeature"])
    ],
    targets: [
        .target(name: "DesignSystem", path: "DesignSystem"),
        .target(name: "CameraKit", path: "CameraKit"),
        .target(name: "SceneGuide", path: "SceneGuide"),
        .target(name: "Motion", path: "Motion"),
        .target(name: "PhotoEditing", path: "PhotoEditing"),
        .target(name: "Framing", path: "Framing"),
        .target(name: "Storage", path: "Storage"),
        .target(name: "CameraFeature", path: "Features/CameraFeature"),
        .target(name: "EditorFeature", path: "Features/EditorFeature"),
        .target(name: "OnboardingFeature", path: "Features/OnboardingFeature"),
        .target(name: "SettingsFeature", path: "Features/SettingsFeature"),
        .testTarget(
            name: "ModuleTests",
            dependencies: [
                "DesignSystem",
                "CameraKit",
                "SceneGuide",
                "Motion",
                "PhotoEditing",
                "Framing",
                "Storage",
                "CameraFeature",
                "EditorFeature",
                "OnboardingFeature",
                "SettingsFeature",
            ],
            path: "Tests"
        )
    ]
)
