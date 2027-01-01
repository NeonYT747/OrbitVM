import Foundation
import Combine
import HengeNative

/// Shared JIT region and direct native-engine entry points used by OrbitVM.
@available(iOS 17.0, *)
@MainActor
public final class OrbitVMNativeRuntime: ObservableObject {
    public static let shared = OrbitVMNativeRuntime()
    public static let codeCacheBytes = 512 * 1024 * 1024

    @Published public private(set) var jitReady = false
    @Published public private(set) var jitMessage: String?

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
