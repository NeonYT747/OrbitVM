// swift-tools-version: 5.9
import PackageDescription
import Foundation

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let nativeRoot = packageRoot.deletingLastPathComponent()
let hengeRoot = nativeRoot.appendingPathComponent("Henge")
let huskRoot = nativeRoot.appendingPathComponent("Husk")
let artifactsRoot = nativeRoot.appendingPathComponent("BuildArtifacts")
let crateHeaders = packageRoot.appendingPathComponent("Artifacts/Crate.xcframework/ios-arm64/CrateEngine.framework/Headers")
let hengeLibs = artifactsRoot.appendingPathComponent("Henge")
let crateGPU = artifactsRoot.appendingPathComponent("CrateGPU")
let huskLibs = huskRoot.appendingPathComponent("build/ios-arm64/sysroot/lib")

let package = Package(
    name: "OrbitVMNativeBackends",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "OrbitVMNativeBackends", targets: ["OrbitVMNativeBackends"])
    ],
    targets: [
        .binaryTarget(name: "CrateEngine", path: "Artifacts/Crate.xcframework"),
        .target(
            name: "HengeNative",
            dependencies: ["CrateEngine"],
            path: "Sources/HengeNative",
            publicHeadersPath: "include",
            cSettings: [
                .unsafeFlags([
                    "-I\(hengeRoot.appendingPathComponent("core").path)",
                    "-I\(hengeRoot.appendingPathComponent("host").path)",
                    "-I\(hengeRoot.appendingPathComponent("devices").path)",
                    "-I\(hengeRoot.appendingPathComponent("ios/Henge/Native").path)",
                    "-I\(huskRoot.appendingPathComponent("build/ios-arm64/sysroot/include").path)",
                    "-I\(huskRoot.appendingPathComponent("build/ios-arm64/sysroot/include/slirp").path)",
                    "-I\(crateHeaders.path)"
                ])
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-L\(hengeLibs.path)",
                    "-L\(huskLibs.path)",
                    "-lhengevm", "-lhengerestore", "-lslirp", "-lglib-2.0",
                    "-lintl", "-lpcre2-8", "-liconv", "-lresolv",
                    "-lcompression", "-lbz2", "-lz", "-ObjC",
                    "-framework", "Metal",
                    "-framework", "IOSurface",
                    "-framework", "AudioToolbox",
                    "-framework", "AVFAudio",
                    "-framework", "CoreFoundation",
                    "-framework", "QuartzCore",
                    "-framework", "CoreText",
                    "-framework", "ImageIO",
                    "-framework", "CoreVideo",
                    "-framework", "UniformTypeIdentifiers",
                    "-F\(crateGPU.path)",
                    "-weak_framework", "slirp",
                    "-weak_framework", "glib"
                ])
            ]
        ),
        .target(
            name: "OrbitVMNativeBackends",
            dependencies: ["HengeNative"],
            path: "Sources/OrbitVMNativeBackends"
        )
    ]
)
