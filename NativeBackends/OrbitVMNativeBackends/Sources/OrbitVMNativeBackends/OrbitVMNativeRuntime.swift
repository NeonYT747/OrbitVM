import Foundation
import Combine
import CoreGraphics
import CoreFoundation
import Darwin
import HengeNative

/// Shared JIT region and direct native-engine entry points used by OrbitVM.
@available(iOS 17.0, *)
@MainActor
public final class OrbitVMNativeRuntime: ObservableObject {
    public static let shared = OrbitVMNativeRuntime()
    public static let codeCacheBytes = 512 * 1024 * 1024

    @Published public private(set) var jitReady = false
    @Published public private(set) var jitMessage: String?
    @Published public private(set) var crateFrame: CGImage?

    private var crateSecurityScopedURLs: [URL] = []

    private init() {}

    /// Must be called at app startup before an unserviced BreakpointJIT trap can occur.
    public static func installTrapGuard() {
        henge_ios_jit_install_trap_handler()
    }

    /// The one dual-mapped region is shared by Henge and Crate. It is claimed once,
    /// while the debugger can still service JIT requests.
    @discardableResult
    public func prepareJIT() -> Bool {
        if henge_ios_jit_is_available() {
            jitReady = true
            jitMessage = nil
            return true
        }

        let bytes = Self.codeCacheBytes
        let success: Bool
        if henge_ios_jit_mapjit_works() {
            success = henge_ios_jit_prewarm_self(bytes)
        } else {
            success = henge_ios_jit_prewarm(bytes)
        }

        jitReady = success || henge_ios_jit_is_available()
        if jitReady {
            jitMessage = nil
        } else {
            jitMessage = "JIT could not be secured. Launch OrbitVM with a JIT-enabled debugger such as StikDebug, then try again."
        }
        return jitReady
    }

    // MARK: Crate (ARM64 Linux)

    private func configureCrateGPUFrameworks() throws {
        guard #available(iOS 18.0, *) else {
            throw NativeBackendError.configuration("Crate's bundled 3D GPU frameworks require iOS 18 or later. Use QEMU on this iOS version.")
        }
        let frameworks = Bundle.main.privateFrameworksURL
            ?? Bundle.main.bundleURL.appendingPathComponent("Frameworks", isDirectory: true)
        let renderer = frameworks.appendingPathComponent("CrateVirgl.framework/CrateVirgl")
        let egl = frameworks.appendingPathComponent("CrateEGL.framework/CrateEGL")
        guard FileManager.default.fileExists(atPath: renderer.path),
              FileManager.default.fileExists(atPath: egl.path) else {
            throw NativeBackendError.engine("Crate's isolated GPU frameworks are missing from the app. Rebuild OrbitVM with the native backend build script.")
        }
        setenv("CRATE_VIRGLRENDERER", renderer.path, 1)
        setenv("CRATE_EGL", egl.path, 1)
        setenv("CRATE_ANGLE_PLATFORM", "vulkan", 1)
    }

    /// Starts Crate's ARM64 Linux engine. The file URLs must remain security-scoped
    /// until stopCrate() because the engine keeps the disk open while the VM runs.
    public func startCrate(kernel: URL, initrd: URL?, disk: URL,
                           commandLine: String = "console=ttyAMA0 root=/dev/vda rw",
                           cpus: Int = 4, memoryMB: UInt64 = 3072) throws {
        guard prepareJIT() else {
            throw NativeBackendError.jit(jitMessage ?? "JIT is not available.")
        }
        guard cpus > 0 else {
            throw NativeBackendError.configuration("At least one CPU is required.")
        }
        try configureCrateGPUFrameworks()

        var scoped: [URL] = []
        for url in [kernel, disk] + (initrd.map { [$0] } ?? []) {
            if url.startAccessingSecurityScopedResource() {
                scoped.append(url)
            }
        }

        var error = [CChar](repeating: 0, count: 512)
        let result: Int32
        if let initrd {
            result = kernel.path.withCString { kernelPath in
                initrd.path.withCString { initrdPath in
                    disk.path.withCString { diskPath in
                        commandLine.withCString { args in
                            ovm_crate_start(kernelPath, initrdPath, diskPath, args,
                                            UInt32(cpus), memoryMB * 1024 * 1024,
                                            &error, error.count)
                        }
                    }
                }
            }
        } else {
            result = kernel.path.withCString { kernelPath in
                disk.path.withCString { diskPath in
                    commandLine.withCString { args in
                        ovm_crate_start(kernelPath, nil, diskPath, args,
                                        UInt32(cpus), memoryMB * 1024 * 1024,
                                        &error, error.count)
                    }
                }
            }
        }

        guard result == 0 else {
            for url in scoped { url.stopAccessingSecurityScopedResource() }
            throw NativeBackendError.engine(error.withUnsafeBufferPointer {
                $0.baseAddress.map { String(cString: $0) } ?? "Crate failed to start."
            })
        }
        crateSecurityScopedURLs = scoped
        crateFrame = nil
    }

    public var crateState: Int { Int(ovm_crate_state()) }
    public var crateIsRunning: Bool { crateState == 1 }

    /// Copies the most recently rendered RGBA frame out of Crate's GPU callback.
    /// Crate's callback buffer is only valid during the callback, so the C bridge
    /// owns a separate copy before Swift reads it.
    @discardableResult
    public func refreshCrateFrame() -> CGImage? {
        var width: UInt32 = 0
        var height: UInt32 = 0
        var stride: UInt32 = 0
        let required = ovm_crate_copy_frame(nil, 0, &width, &height, &stride)
        guard required > 0, width > 0, height > 0, stride >= width * 4 else {
            return crateFrame
        }

        var pixels = Data(count: required)
        let copied = pixels.withUnsafeMutableBytes { rawBuffer -> Int in
            guard let base = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return ovm_crate_copy_frame(base, rawBuffer.count, &width, &height, &stride)
        }
        guard copied == required,
              let provider = CGDataProvider(data: pixels as CFData),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
            return crateFrame
        }

        let bitmapInfo = CGBitmapInfo.byteOrder32Big.union(
            CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
        )
        let image = CGImage(
            width: Int(width), height: Int(height),
            bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: Int(stride),
            space: colorSpace, bitmapInfo: bitmapInfo,
            provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent
        )
        crateFrame = image
        return image
    }

    public func setCrateDisplayActive(_ active: Bool) {
        ovm_crate_display_active(active)
    }

    public func sendCrateKey(_ linuxKeyCode: UInt16, down: Bool) {
        ovm_crate_key(linuxKeyCode, down)
    }

    public func sendCratePointer(x: UInt32, y: UInt32, buttons: UInt32) {
        ovm_crate_pointer(x, y, buttons)
    }

    public func sendCrateScroll(dx: Int32, dy: Int32) {
        ovm_crate_scroll(dx, dy)
    }

    public func stopCrate() {
        ovm_crate_stop()
        crateFrame = nil
        for url in crateSecurityScopedURLs {
            url.stopAccessingSecurityScopedResource()
        }
        crateSecurityScopedURLs.removeAll()
    }

    // MARK: Henge (ARM64 macOS)

    public func startHenge(rom: URL, disk: URL, auxiliary: URL, ecid: UInt64,
                           seed: UInt64, ramMB: UInt64, cpus: Int,
                           width: UInt32 = 1920, height: UInt32 = 1080) throws {
        guard prepareJIT() else {
            throw NativeBackendError.jit(jitMessage ?? "JIT is not available.")
        }
        guard cpus > 0 else { throw NativeBackendError.configuration("At least one CPU is required.") }

        henge_vm_set_display(width, height)
        var error = [CChar](repeating: 0, count: 512)
        let result = rom.path.withCString { romPath in
            disk.path.withCString { diskPath in
                auxiliary.path.withCString { auxPath in
                    henge_vm_boot(romPath, diskPath, auxPath, ecid, seed, ramMB,
                                  Int32(cpus), &error, error.count)
                }
            }
        }
        guard result == 0 else {
            throw NativeBackendError.engine(String(cString: error))
        }
    }

    public func installHenge(rom: URL, disk: URL, auxiliary: URL, ecid: UInt64,
                             ipsw: URL, workDirectory: URL, ramMB: UInt64,
                             cpus: Int) throws {
        guard prepareJIT() else {
            throw NativeBackendError.jit(jitMessage ?? "JIT is not available.")
        }
        try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        var error = [CChar](repeating: 0, count: 512)
        let result = rom.path.withCString { romPath in
            disk.path.withCString { diskPath in
                auxiliary.path.withCString { auxPath in
                    ipsw.path.withCString { ipswPath in
                        workDirectory.path.withCString { workPath in
                            henge_vm_install(romPath, diskPath, auxPath, ecid,
                                             ipswPath, workPath, ramMB,
                                             Int32(cpus), &error, error.count)
                        }
                    }
                }
            }
        }
        guard result == 0 else {
            throw NativeBackendError.engine(String(cString: error))
        }
    }

    public var hengeInstallStep: Int { Int(henge_install_step()) }
    public var hengeInstallProgress: Double { henge_install_progress() }
    public var hengeState: Int { Int(henge_vm_state()) }

    public func stopHenge() {
        henge_vm_set_display_layer(nil)
        henge_vm_stop()
    }

    public func attachHengeMetalLayer(_ layer: UnsafeMutableRawPointer?) {
        henge_vm_set_display_layer(layer)
    }

    public func sendHengeKey(_ key: UInt16, down: Bool) {
        henge_vm_key(key, down ? 1 : 0)
    }

    public func sendHengeMouseMove(dx: Int32, dy: Int32) {
        henge_vm_mouse_move(dx, dy)
    }

    public func sendHengeMouseButton(_ button: Int32, down: Bool) {
        henge_vm_mouse_button(button, down ? 1 : 0)
    }

    public func createHengeAuxiliary(at url: URL) throws {
        let result = url.path.withCString { henge_make_aux($0) }
        guard result == 0 else {
            throw NativeBackendError.engine("Henge could not create auxiliary storage.")
        }
    }
}

public enum NativeBackendError: LocalizedError {
    case jit(String)
    case configuration(String)
    case engine(String)

    public var errorDescription: String? {
        switch self {
        case .jit(let value), .configuration(let value), .engine(let value): return value
        }
    }
}
