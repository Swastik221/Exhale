// swift-tools-version: 6.0
//
// Exhale — native macOS storage intelligence.
//
// Module layout follows the feature report's five-package architecture
// (ScanKit, TreeStore, RulesKit, SweepKit, AppUI), plus:
//   • ExhaleCore — small shared domain vocabulary (tiers, categories, byte sizes)
//   • CScanShim  — the "small C shim" around getattrlistbulk(2), private to ScanKit
//   • ExhaleApp  — the @main entry point (composition root)
//   • ExhaleBench — a command-line scanner benchmark
// See DEVELOPMENT.md for the dependency rules.
import PackageDescription

let package = Package(
    name: "Exhale",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Exhale", targets: ["ExhaleApp"]),
        .executable(name: "exhale-bench", targets: ["ExhaleBench"]),
    ],
    targets: [
        // Shared domain vocabulary. Depends on nothing but Foundation.
        .target(name: "ExhaleCore"),

        // getattrlistbulk(2) parsing in C. Only ScanKit may depend on this.
        .target(name: "CScanShim"),

        // Parallel, read-only traversal. Never removes anything.
        .target(name: "ScanKit", dependencies: ["ExhaleCore", "CScanShim"]),

        // Compact struct-of-arrays tree built from ScanKit's event stream.
        .target(name: "TreeStore", dependencies: ["ExhaleCore", "ScanKit"]),

        // Rule model (data, not code). Matching and signatures come later.
        .target(name: "RulesKit", dependencies: ["ExhaleCore", "TreeStore"]),

        // The only module that will ever be allowed to remove files.
        // In milestone 1 it contains safety checks only — no removal code.
        .target(name: "SweepKit", dependencies: ["ExhaleCore", "RulesKit"]),

        // SwiftUI presentation and design system.
        .target(
            name: "AppUI",
            dependencies: ["ExhaleCore", "ScanKit", "TreeStore", "RulesKit", "SweepKit"]
        ),

        .executableTarget(name: "ExhaleApp", dependencies: ["AppUI"]),
        .executableTarget(name: "ExhaleBench", dependencies: ["ScanKit", "TreeStore", "ExhaleCore"]),

        .testTarget(name: "ExhaleCoreTests", dependencies: ["ExhaleCore"]),
        .testTarget(name: "ScanKitTests", dependencies: ["ScanKit", "ExhaleCore"]),
        .testTarget(name: "TreeStoreTests", dependencies: ["TreeStore", "ScanKit", "ExhaleCore"]),
        .testTarget(name: "RulesKitTests", dependencies: ["RulesKit", "ExhaleCore"]),
        .testTarget(name: "SweepKitTests", dependencies: ["SweepKit", "ExhaleCore"]),
    ]
)
