// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import Combine
import HengeNative

public struct OrbitVMHengeRelease: Identifiable, Hashable {
    public let id: String
    public let name: String
    public let url: URL
    public let downloadBytes: Int64
    public let installedBytes: Int64
    public let note: String

    public static let all: [OrbitVMHengeRelease] = [
        .init(id: "22G120", name: "macOS Ventura 13.6",
              url: URL(string: "https://updates.cdn-apple.com/2023FallFCS/fullrestores/042-55833/C0830847-A2F8-458F-B680-967991820931/UniversalMac_13.6_22G120_Restore.ipsw")!,
              downloadBytes: 12_297 << 20, installedBytes: 23 << 30,
              note: "Smallest restore image; approximately 35 GB including the installed Mac."),
        .init(id: "23G93", name: "macOS Sonoma 14.6.1",
              url: URL(string: "https://updates.cdn-apple.com/2024SummerFCS/fullrestores/062-52859/932E0A8F-6644-4759-82DA-F8FA8DEA806A/UniversalMac_14.6.1_23G93_Restore.ipsw")!,
              downloadBytes: 14_106 << 20, installedBytes: 26 << 30,
              note: "Approximately 40 GB including the installed Mac."),
        .init(id: "24G90", name: "macOS Sequoia 15.6.1",
              url: URL(string: "https://updates.cdn-apple.com/2025SummerFCS/fullrestores/093-10809/CFD6DD38-DAF0-40DA-854F-31AAD1294C6F/UniversalMac_15.6.1_24G90_Restore.ipsw")!,
              downloadBytes: 16_035 << 20, installedBytes: 24 << 30,
              note: "Recommended: the version Henge is tested with."),
        .init(id: "25G83", name: "macOS Tahoe 26.6.2",
              url: URL(string: "https://updates.cdn-apple.com/2026SummerFCS/fullrestores/140-75212/A2A24B94-1FC1-45A3-93F7-C51B02AF1F4D/UniversalMac_26.6.2_25G83_Restore.ipsw")!,
              downloadBytes: 18_856 << 20, installedBytes: 24 << 30,
              note: "Newer macOS release; initial setup may take longer.")
    ]

    public static let recommended = all.first { $0.id == "24G90" }!
}

public struct OrbitVMHengeMachine: Codable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var releaseID: String
    public var releaseName: String
    public var ecid: UInt64
    public var seed: UInt64
    public var ramMB: UInt64
    public var cpuCount: Int
    public var diskBytes: UInt64
    public var screenWidth: UInt32
    public var screenHeight: UInt32

    public var directory: URL { OrbitVMHengeStore.directory(for: id) }
    public var rom: URL { directory.appendingPathComponent("AVPBooter.vmapple2.bin") }
    public var disk: URL { directory.appendingPathComponent("disk.img") }
    public var auxiliary: URL { directory.appendingPathComponent("auxiliary.bin") }
    public var restoreWork: URL { directory.appendingPathComponent("restore", isDirectory: true) }
    public var isInstalled: Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("installed.txt").path)
    }
}

@MainActor
public final class OrbitVMHengeStore: ObservableObject {
    public static let shared = OrbitVMHengeStore()
    public static let diskSize: UInt64 = 64 << 30
    public static let installedMarker = "installed.txt"

    @Published public private(set) var machines: [OrbitVMHengeMachine] = []
    @Published public private(set) var installProgress: Double = 0
    @Published public private(set) var installMessage = ""
    @Published public private(set) var isInstalling = false
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var activeMachine: OrbitVMHengeMachine?

    private var ipswDirectory: URL { Self.root.appendingPathComponent("RestoreImages", isDirectory: true) }
    private var listURL: URL { Self.root.appendingPathComponent("machines.json") }

    public static var root: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("OrbitVM/HengeMachines", isDirectory: true)
    }

    public static func directory(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private init() {
        load()
    }

    public func clearError() {
        errorMessage = nil
    }

    private func load() {
        guard let data = try? Data(contentsOf: listURL),
              let stored = try? JSONDecoder().decode([OrbitVMHengeMachine].self, from: data) else {
            return
        }
        machines = stored.filter { $0.isInstalled && FileManager.default.fileExists(atPath: $0.disk.path) }
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: Self.root, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var root = Self.root
        try? root.setResourceValues(values)
        let data = try JSONEncoder().encode(machines)
        try data.write(to: listURL, options: .atomic)
    }

    public func install(_ release: OrbitVMHengeRelease, name: String,
                        ramMB: UInt64 = 3072, cpus: Int = 4,
                        keepRestoreImage: Bool = true) async throws {
        guard !isInstalling else {
            throw NativeBackendError.configuration("A macOS installation is already running.")
        }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NativeBackendError.configuration("Enter a name for this Mac.")
        }
        guard (2048...8192).contains(ramMB), (1...8).contains(cpus) else {
            throw NativeBackendError.configuration("Choose between 2 and 8 GB RAM and 1 to 8 CPU cores.")
        }
        guard OrbitVMNativeRuntime.shared.prepareJIT() else {
            throw NativeBackendError.jit("Henge installation needs JIT. Enable JIT in your debugger and try again.")
        }

        isInstalling = true
        defer { isInstalling = false }
        installProgress = 0
        installMessage = "Checking available storage…"
        errorMessage = nil
        var createdMachine: OrbitVMHengeMachine?
        var installationStarted = false
        do {
            try checkSpace(for: release)
            installMessage = "Retrieving Apple's verified Mac boot ROM…"
            let romURL = try await BootROM.file()
            installProgress = 0.03

            installMessage = "Downloading \(release.name)…"
            let ipswURL = try await download(release)
            installProgress = 0.12

            installMessage = "Preparing virtual Mac storage…"
            let machine = try prepare(name: name, release: release, ramMB: ramMB,
                                      cpus: cpus, rom: romURL)
            createdMachine = machine
            installProgress = 0.15

            installMessage = "Installing \(release.name)…"
            try OrbitVMNativeRuntime.shared.installHenge(
                rom: machine.rom, disk: machine.disk, auxiliary: machine.auxiliary,
                ecid: machine.ecid, ipsw: ipswURL, workDirectory: machine.restoreWork,
                ramMB: min(max(ramMB, 2048), 4096), cpus: cpus
            )
            installationStarted = true

            var waitAfterExit = 0
            while true {
                try Task.checkCancellation()
                try await Task.sleep(nanoseconds: 1_000_000_000)
                let step = OrbitVMNativeRuntime.shared.hengeInstallStep
                installProgress = 0.15 + max(0, min(1, OrbitVMNativeRuntime.shared.hengeInstallProgress)) * 0.82
                installMessage = Self.stepName(step)
                if step == 100 { break }
                if step == 101 {
                    throw NativeBackendError.engine("The macOS restore failed. Check the Henge log and try again.")
                }
                if OrbitVMNativeRuntime.shared.hengeState == 2 && step < 100 {
                    waitAfterExit += 1
                    if waitAfterExit > 90 {
                        throw NativeBackendError.engine("The virtual Mac stopped before the restore completed.")
                    }
                }
            }

            try Data(release.name.utf8).write(
                to: machine.directory.appendingPathComponent(Self.installedMarker),
                options: .atomic
            )
            machines.removeAll { $0.id == machine.id }
            machines.append(machine)
            try save()
            if OrbitVMNativeRuntime.shared.hengeState == 1 {
                OrbitVMNativeRuntime.shared.stopHenge()
            }
            try? FileManager.default.removeItem(at: machine.restoreWork)
            if !keepRestoreImage {
                try? FileManager.default.removeItem(at: ipswURL)
            }
            installProgress = 1
            installMessage = "\(release.name) is installed and ready to start."
        } catch {
            if installationStarted {
                OrbitVMNativeRuntime.shared.stopHenge()
            }
            if let createdMachine {
                try? FileManager.default.removeItem(at: createdMachine.directory)
            }
            errorMessage = error.localizedDescription
            installMessage = "Installation failed."
            throw error
        }
    }

    public func start(_ machine: OrbitVMHengeMachine) throws {
        guard machine.isInstalled else {
            throw NativeBackendError.configuration("This Mac has not finished installing.")
        }
        try OrbitVMNativeRuntime.shared.startHenge(
            rom: machine.rom, disk: machine.disk, auxiliary: machine.auxiliary,
            ecid: machine.ecid, seed: machine.seed, ramMB: machine.ramMB,
            cpus: machine.cpuCount, width: machine.screenWidth, height: machine.screenHeight
        )
        activeMachine = machine
    }

    public func stopActiveMachine() {
        OrbitVMNativeRuntime.shared.stopHenge()
        activeMachine = nil
    }

    public func delete(_ machine: OrbitVMHengeMachine) throws {
        guard activeMachine?.id != machine.id else {
            throw NativeBackendError.configuration("Stop this Mac before deleting it.")
        }
        try FileManager.default.removeItem(at: machine.directory)
        machines.removeAll { $0.id != machine.id }
        try save()
    }

    private func checkSpace(for release: OrbitVMHengeRelease) throws {
        let image = ipswDirectory.appendingPathComponent("\(release.id).ipsw")
        let imageExists = FileManager.default.fileExists(atPath: image.path)
        let needed = (imageExists ? 0 : release.downloadBytes) + release.installedBytes + (4 << 30)
        let available = (try? Self.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage)
            ?? (try? URL(fileURLWithPath: NSHomeDirectory())
                .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                .volumeAvailableCapacityForImportantUsage)
        if let available, available < needed {
            let gbNeeded = Double(needed) / Double(1 << 30)
            let gbFree = Double(available) / Double(1 << 30)
            throw NativeBackendError.configuration(
                String(format: "This install needs about %.0f GB free, but only %.0f GB is available.", gbNeeded, gbFree)
            )
        }
    }

    private func download(_ release: OrbitVMHengeRelease) async throws -> URL {
        try FileManager.default.createDirectory(at: ipswDirectory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var excluded = ipswDirectory
        try? excluded.setResourceValues(values)

        let destination = ipswDirectory.appendingPathComponent("\(release.id).ipsw")
        if let attributes = try? FileManager.default.attributesOfItem(atPath: destination.path),
           let size = (attributes[.size] as? NSNumber)?.int64Value,
           size > release.downloadBytes / 2 {
            return destination
        }

        let (temporary, response) = try await URLSession.shared.download(from: release.url)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw NativeBackendError.engine("Apple's restore server did not return a valid download.")
        }
        let size = ((try? FileManager.default.attributesOfItem(atPath: temporary.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard size > release.downloadBytes / 2 else {
            throw NativeBackendError.engine("The downloaded macOS restore image is incomplete.")
        }
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }

    private func prepare(name: String, release: OrbitVMHengeRelease, ramMB: UInt64,
                         cpus: Int, rom: URL) throws -> OrbitVMHengeMachine {
        let id = UUID()
        let ecid = UInt64.random(in: (1 << 40)..<(1 << 62))
        let directory = Self.directory(for: id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var directoryValues = URLResourceValues()
        directoryValues.isExcludedFromBackup = true
        var excludedDirectory = directory
        try? excludedDirectory.setResourceValues(directoryValues)

        let machineROM = directory.appendingPathComponent("AVPBooter.vmapple2.bin")
        try FileManager.default.copyItem(at: rom, to: machineROM)
        let disk = directory.appendingPathComponent("disk.img")
        guard FileManager.default.createFile(atPath: disk.path, contents: nil) else {
            throw NativeBackendError.engine("Could not create the virtual Mac disk.")
        }
        let file = try FileHandle(forWritingTo: disk)
        try file.truncate(atOffset: Self.diskSize)
        try file.close()

        let auxiliary = directory.appendingPathComponent("auxiliary.bin")
        let auxResult = auxiliary.path.withCString { henge_make_aux($0) }
        guard auxResult == 0 else {
            throw NativeBackendError.engine("Henge could not create the Mac's auxiliary storage.")
        }

        let machine = OrbitVMHengeMachine(
            id: id, name: name, releaseID: release.id, releaseName: release.name,
            ecid: ecid, seed: 0, ramMB: ramMB, cpuCount: cpus,
            diskBytes: Self.diskSize, screenWidth: 1920, screenHeight: 1080
        )
        let metadata: [String: Any] = [
            "name": name, "ecid": ecid, "seed": 0, "ramMB": ramMB
        ]
        let data = try JSONSerialization.data(withJSONObject: metadata)
        try data.write(to: directory.appendingPathComponent("machine.json"), options: .atomic)
        return machine
    }

    private static func stepName(_ step: Int) -> String {
        switch step {
        case 0: return "Starting the restore environment…"
        case 100: return "macOS installation finished."
        case 101: return "The macOS restore failed."
        default: return "Installing macOS (step \(step))…"
        }
    }
}
