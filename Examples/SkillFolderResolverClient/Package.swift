// swift-tools-version: 6.1
import PackageDescription

// Isolated client-only consumer of this repository. `traits: []` disables SwiftACP's
// default `Server` trait, so the graph stays swift-nio-free the way an iOS app does.
// The target depends only on the SwiftACP product.

let package = Package(
    name: "SkillFolderResolverClient",
    platforms: [
        .iOS(.v15),
        .macOS(.v14)
    ],
    products: [
        .library(name: "SkillFolderResolverClient", targets: ["SkillFolderResolverClient"])
    ],
    dependencies: [
        // `name` fixes the package identity. A path dependency otherwise uses the
        // checkout directory's name, which is not stable across clones and worktrees.
        .package(name: "SwiftACP", path: "../..", traits: [])
    ],
    targets: [
        .target(
            name: "SkillFolderResolverClient",
            dependencies: [
                .product(name: "SwiftACP", package: "SwiftACP")
            ]
        )
    ]
)
