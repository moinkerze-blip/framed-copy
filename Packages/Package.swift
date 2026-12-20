// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CameraModules",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CameraFeature", targets: ["CameraFeature"])
    ],
    targets: [
        .target(name: "DesignSystem", path: "DesignSystem"),
        // Basis: Bildraum-Geometrie, Kamerabilder, Kamera-Schnittstelle.
        .target(name: "CameraKit", path: "CameraKit"),
        // Bildführung: reine Logik, hängt nur von CameraKit ab.
        .target(name: "SceneGuide", dependencies: ["CameraKit"], path: "SceneGuide"),
        .target(name: "Motion", path: "Motion"),
        .target(
            name: "PhotoEditing",
            dependencies: ["CameraKit"],
            path: "PhotoEditing",
            resources: [.copy("Resources/Looks")]
        ),
        .target(name: "Framing", dependencies: ["CameraKit", "PhotoEditing"], path: "Framing"),
        .target(name: "Storage", path: "Storage"),
        .target(
            name: "CameraFeature",
            dependencies: ["DesignSystem", "CameraKit", "SceneGuide", "Motion", "EditorFeature", "PhotoEditing"],
            path: "Features/CameraFeature",
            resources: [.copy("Resources/guidance.mp4")]
        ),
        .target(
            name: "EditorFeature",
            dependencies: ["DesignSystem", "CameraKit", "PhotoEditing", "Framing", "Storage"],
            path: "Features/EditorFeature"
        ),
        .target(name: "OnboardingFeature", dependencies: ["DesignSystem"], path: "Features/OnboardingFeature"),
        .target(name: "SettingsFeature", dependencies: ["DesignSystem"], path: "Features/SettingsFeature"),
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
            path: "Tests/ModuleTests"
        ),
        .testTarget(name: "CameraFeatureTests", dependencies: ["CameraFeature", "SceneGuide", "PhotoEditing"], path: "Tests/CameraFeatureTests"),
        .testTarget(name: "CameraKitTests", dependencies: ["CameraKit"], path: "Tests/CameraKitTests"),
        .testTarget(name: "SceneGuideTests", dependencies: ["SceneGuide", "CameraKit"], path: "Tests/SceneGuideTests"),
        .testTarget(name: "PhotoEditingTests", dependencies: ["PhotoEditing"], path: "Tests/PhotoEditingTests"),
        .testTarget(name: "MotionTests", dependencies: ["Motion"], path: "Tests/MotionTests"),
        .testTarget(name: "FramingTests", dependencies: ["Framing", "CameraKit"], path: "Tests/FramingTests"),
    ]
)
