import Foundation
import XCTest
@testable import WinBridgeCore

final class WindowsApplicationTests: XCTestCase {
    func testCatalogPersistsDistinctProfiles() throws {
        let root = try temporaryDirectory()
        let library = ApplicationLibrary(directory: root)
        XCTAssertEqual(try library.load(), [])
        var first = try library.makeApplication()
        first.name = "First profile"
        first.executable = "/fixtures/file.exe"
        let second = try library.makeApplication()
        try library.save([first, second])
        XCTAssertEqual(try library.load(), [first, second])
        XCTAssertNotEqual(first.prefix, second.prefix)
    }

    func testRegisteringPreviouslyOpenedExecutableReusesProfile() throws {
        let root = try temporaryDirectory()
        let library = ApplicationLibrary(directory: root)
        let file = root.appendingPathComponent("Sample App.exe")
        try image(machine: 0x8664, optionalSize: 112).write(to: file)
        let imported = try library.profile(forExecutable: file, in: [])
        XCTAssertEqual(imported.name, "Sample App")
        try library.save([imported])
        let reopened = try library.profile(forExecutable: file, in: library.load())
        XCTAssertEqual(reopened, imported)
        XCTAssertThrowsError(try library.profile(forExecutable: root.appendingPathComponent("fake.exe"), in: []))
    }

    func testInspectArchitecturesAndRejectMalformedPE() throws {
        let root = try temporaryDirectory()
        let file = root.appendingPathComponent("app.exe")
        for (machine, architecture, optionalSize) in [
            (0x014C, WindowsFile.Architecture.x86, 96), (0x8664, .x64, 112),
            (0x01C4, .arm32, 96), (0xAA64, .arm64, 112),
            (0xA641, .arm64ec, 112), (0xA64E, .arm64x, 112),
        ] {
            try image(machine: machine, optionalSize: optionalSize).write(to: file)
            XCTAssertEqual(try WindowsFile.inspect(file), .executable(architecture))
        }
        try image(machine: 0x8664, optionalSize: 96).write(to: file)
        XCTAssertThrowsError(try WindowsFile.inspect(file))
        try Data("Not a Windows file".utf8).write(to: file)
        XCTAssertThrowsError(try WindowsFile.inspect(file))
    }

    func testPlanRejectsARMAndUsesProfileLocalWineEnvironment() throws {
        let root = try temporaryDirectory()
        let file = root.appendingPathComponent("app.exe")
        var profile = WindowsApplication(name: "Test", location: root)
        profile.executable = file.path
        try image(machine: 0xAA64, optionalSize: 112).write(to: file)
        XCTAssertThrowsError(try profile.command(.run, bundledWine: "/usr/bin/true"))
        try image(machine: 0x014C, optionalSize: 96).write(to: file)
        let plan = try profile.command(.run, bundledWine: "/usr/bin/true", environment: [
            "WINEPREFIX": "/bad", "WINEARCH": "win32", "WINEPATH": "Z:\\unexpected"
        ])
        XCTAssertEqual(plan.arguments, [file.path])
        XCTAssertEqual(plan.environment["WINEPREFIX"], profile.prefix.path)
        XCTAssertNil(plan.environment["WINEARCH"])
        XCTAssertNil(plan.environment["WINEPATH"])
    }

    func testFinderSteamUsesOwningEnvironmentAndBrowserSettings() throws {
        let root = try temporaryDirectory()
        let profile = WindowsApplication(name: "Old Steam Setup", location: root)
        let folder = profile.prefix.appendingPathComponent("drive_c/Program Files (x86)/Steam")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: profile.prefix.appendingPathComponent("system.reg"))
        let client = folder.appendingPathComponent("Steam.exe")
        try image(machine: 0x014C, optionalSize: 96).write(to: client)
        let shortcut = root.appendingPathComponent("Shortcut.exe")
        try FileManager.default.createSymbolicLink(at: shortcut, withDestinationURL: client)
        let installation = try XCTUnwrap(SteamInstallation.containing(shortcut))
        XCTAssertEqual(installation.prefix.path, profile.prefix.path)
        XCTAssertEqual(installation.client.path, client.path)
        XCTAssertEqual(SteamInstallation.discover(prefixes: [root.path, profile.prefix.path, profile.prefix.path]), [installation])
        XCTAssertEqual(try SteamInstallation.resolve(prefix: profile.prefix.path, selected: ""), installation)
        XCTAssertThrowsError(try SteamInstallation.resolve(prefix: root.path, selected: client.path))
        let launch = try SteamCommand.make(wine: "/usr/bin/true", prefix: installation.prefix.path,
            windowsExecutable: installation.client.path, installing: false,
            softwareRendering: true, inProcessGraphics: true, environment: [:])
        XCTAssertEqual(launch.arguments, [client.path, "-cef-disable-gpu", "-cef-disable-gpu-compositing", "-cef-force-opaque-backgrounds"])
        XCTAssertEqual(launch.environment["WINEPREFIX"], profile.prefix.path)
        XCTAssertEqual(launch.environment["WINBRIDGE_STEAM_IN_PROCESS_GPU"], "1")
        XCTAssertEqual(launch.environment["WINEDEBUG"], "fixme-all,trace+winbridge")
    }

    func testDoNotMistakeHelpersAndSetupForInstalledSteam() throws {
        let root = try temporaryDirectory()
        for name in ["SteamSetup.exe", "steamwebhelper.exe", "SteamService.exe", "random.exe"] {
            let file = root.appendingPathComponent(name)
            try image(machine: 0x8664, optionalSize: 112).write(to: file)
            XCTAssertNil(SteamInstallation.containing(file))
            XCTAssertThrowsError(try SteamInstallation.resolve(prefix: root.path, selected: file.path))
        }
        XCTAssertEqual(SteamInstallation.FileRole(root.appendingPathComponent("SteamSetup.EXE")), .setup)
        XCTAssertEqual(SteamInstallation.FileRole(root.appendingPathComponent("steamwebhelper.exe")), .helper)
        XCTAssertNil(SteamInstallation.FileRole(root.appendingPathComponent("ordinary.exe")))
        let custom = root.appendingPathComponent("Steam.exe")
        try image(machine: 0x8664, optionalSize: 112).write(to: custom)
        XCTAssertNil(SteamInstallation.containing(custom))
        XCTAssertThrowsError(try SteamInstallation.resolve(prefix: root.path, selected: custom.path))
        try FileManager.default.createDirectory(at: root.appendingPathComponent("drive_c"), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("system.reg"))
        XCTAssertEqual(try SteamInstallation.resolve(prefix: root.path, selected: custom.path).client.path, custom.path)
        try Data().write(to: custom)
        XCTAssertThrowsError(try SteamInstallation.resolve(prefix: root.path, selected: custom.path))
    }

    func testRealWindowsRuntimeFixtures() throws {
        let environment = ProcessInfo.processInfo.environment
        let wine = try XCTUnwrapOrSkip(environment["WINBRIDGE_TEST_WINE"], "Run with a packaged Wine engine")
        let fixturePath = try XCTUnwrap(environment["WINBRIDGE_TEST_FIXTURES"])
        let fixtures = URL(fileURLWithPath: fixturePath)
        let root = try temporaryDirectory()
        var profile = WindowsApplication(name: "Windows fixtures", location: root)
        profile.executable = fixtures.appendingPathComponent("app/fixture.exe").path
        profile.installer = fixtures.appendingPathComponent("fixture.msi").path
        let other = WindowsApplication(name: "Isolated", location: root)
        let server = URL(fileURLWithPath: wine).deletingLastPathComponent().appendingPathComponent("wineserver")
        let testPrefix = profile.prefix.path
        defer {
            for flag in ["-k", "-w"] {
                let process = Process()
                process.executableURL = server
                process.arguments = [flag]
                process.environment = ["WINEPREFIX": testPrefix]
                if (try? process.run()) != nil { process.waitUntilExit() }
            }
        }

        func execute(_ action: WindowsApplication.Action, mono: Bool = false) throws -> Int32 {
            let plan = try profile.command(action, bundledWine: wine, silentMSI: true)
            let process = plan.makeProcess()
            var environment = plan.environment
            let extras = environment["WINEDLLOVERRIDES"].map { ";\($0)" } ?? ""
            environment["WINEDLLOVERRIDES"] = (mono ? "mshtml=" : "mscoree,mshtml=") + extras
            environment["WINEDEBUG"] = "-all,err+module,err+msi"
            process.environment = environment
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        }

        XCTAssertEqual(try execute(.initialize), 0)
        XCTAssertTrue(profile.isInitialized)
        XCTAssertFalse(other.isInitialized)
        XCTAssertNotEqual(try execute(.run), 0, "The fixture must fail before its DLL is installed")
        try WindowsComponents.importDLL(fixtures.appendingPathComponent("components/WinBridgeFixture.dll"), into: profile)
        XCTAssertEqual(try execute(.run), 0)

        XCTAssertEqual(try execute(.install), 0)
        let installed = ["Program Files", "Program Files (x86)"].map { dir in
            profile.prefix.appendingPathComponent("drive_c/\(dir)/WinBridge Fixture/fixture.txt")
        }
        XCTAssertTrue(installed.contains { FileManager.default.fileExists(atPath: $0.path) })
        XCTAssertEqual(try execute(.uninstall), 0)
        XCTAssertFalse(installed.contains { FileManager.default.fileExists(atPath: $0.path) })
        profile.executable = fixtures.appendingPathComponent("font-probe.exe").path
        XCTAssertEqual(try execute(.run), 0, "A Windows GDI program must obtain nonzero font metrics")
        profile.executable = fixtures.appendingPathComponent("mono-probe.exe").path
        XCTAssertEqual(try execute(.run, mono: true), 0, "A .NET Framework program must run on bundled Mono")
        let repair = try SteamCommand.repair(wine: wine, prefix: profile.prefix.path)
        let updater = repair.makeProcess()
        var repairEnvironment = repair.environment
        repairEnvironment["WINEDLLOVERRIDES"] = "mshtml="
        repairEnvironment["WINEDEBUG"] = "-all"
        updater.environment = repairEnvironment
        try updater.run()
        updater.waitUntilExit()
        XCTAssertEqual(updater.terminationStatus, 0)
        XCTAssertEqual(try execute(.run, mono: true), 0, "The repaired environment must still run the .NET program")

        let browser = root.appendingPathComponent("steamwebhelper.exe")
        let control = fixtures.appendingPathComponent("command-line.exe")
        try FileManager.default.copyItem(at: control, to: browser)
        func observe(_ image: URL, enabled: Bool, extra: [String] = []) throws -> Int32 {
            let plan = try SteamCommand.make(wine: wine, prefix: testPrefix, windowsExecutable: image.path,
                                             installing: false, inProcessGraphics: enabled)
            let process = plan.makeProcess()
            process.arguments = plan.arguments + extra
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        }
        XCTAssertEqual(try observe(browser, enabled: true), 20, "The browser must receive the graphics argument")
        XCTAssertEqual(try observe(browser, enabled: false), 0, "The workaround must be opt-in")
        XCTAssertEqual(try observe(browser, enabled: true, extra: ["--type=renderer"]), 0)
        XCTAssertEqual(try observe(control, enabled: true), 0, "Other executables must retain their original arguments")
    }

    private func temporaryDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }

    private func image(machine: Int, optionalSize: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: 64 + 24 + optionalSize + 40)
        func write(_ value: Int, at offset: Int) {
            bytes[offset] = UInt8(value & 255)
            bytes[offset + 1] = UInt8(value >> 8)
        }
        write(0x5A4D, at: 0)
        write(64, at: 60)
        write(0x4550, at: 64)
        write(machine, at: 68)
        write(1, at: 70)
        write(optionalSize, at: 84)
        write(2, at: 86)
        write(optionalSize == 96 ? 0x10B : 0x20B, at: 88)
        return Data(bytes)
    }

    private func XCTUnwrapOrSkip<T>(_ value: T?, _ reason: String) throws -> T {
        guard let value else { throw XCTSkip(reason) }
        return value
    }
}
