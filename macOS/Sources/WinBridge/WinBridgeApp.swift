import AppKit
import Sparkle
import SwiftUI
import WinBridgeCore

@main
@MainActor
struct WinBridgeApp: App {
    private let updates = AppUpdates()
    @StateObject private var launcher = Launcher()
    @StateObject private var preferences = EnginePreferences()
    @NSApplicationDelegateAdaptor(FinderFiles.self) private var finderFiles
    @State private var tab = "apps"
    @State private var steamRequest: SteamFileRequest?

    var body: some Scene {
        Window("WinBridge", id: "main") {
            Group {
                if preferences.finishedSetup {
                    TabView(selection: $tab) {
                        ApplicationsView(launcher: launcher, preferences: preferences, finderFiles: finderFiles) { file, profile in
                            steamRequest = SteamFileRequest(file: file, profilePrefix: profile.prefix)
                        }
                            .tabItem { Label("Windows Apps", systemImage: "square.grid.2x2") }
                            .tag("apps")
                        SetupView(launcher: launcher, preferences: preferences, request: $steamRequest)
                            .tabItem { Label("Steam", systemImage: "gamecontroller") }
                            .tag("steam")
                    }
                } else {
                    EngineSettingsView(preferences: preferences, onboarding: true)
                }
            }
            .onChange(of: finderFiles.pending) { _, files in
                if !files.isEmpty { tab = "apps" }
            }
            .onChange(of: steamRequest?.id) { _, request in
                if request != nil { tab = "steam" }
            }
            .safeAreaInset(edge: .bottom) { LauncherStatus(launcher: launcher) }
            .frame(minWidth: 660, idealWidth: 820, minHeight: 560, idealHeight: 760)
            .task { updates.start() }
        }
        .commands {
            CommandGroup(after: .appInfo) {
                if let controller = updates.controller {
                    Button("Check for Updates…") { controller.checkForUpdates(nil) }
                } else {
                    Link("View WinBridge Releases…", destination: AppUpdates.releases)
                }
            }
        }
        Settings { EngineSettingsView(preferences: preferences).frame(width: 580) }
    }
}

@MainActor
private final class AppUpdates {
    static let releases = URL(string: "https://github.com/b9nnpnvrdm-wq/WinBridge/releases")!
    let controller: SPUStandardUpdaterController?
    private var started = false

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        if let key = info["SUPublicEDKey"] as? String,
           Data(base64Encoded: key)?.count == 32,
           let feed = info["SUFeedURL"] as? String,
           let url = URL(string: feed), url.scheme == "https", url.host != nil {
            controller = SPUStandardUpdaterController(
                startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
            )
        } else {
            controller = nil
        }
    }

    func start() {
        guard !started, let controller else { return }
        started = true
        controller.startUpdater()
        if controller.updater.automaticallyChecksForUpdates {
            controller.updater.checkForUpdatesInBackground()
        }
    }
}

private struct SteamFileRequest {
    let id = UUID()
    let file: URL
    let profilePrefix: URL
}

private let steamHome = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/WinBridge")

private struct SetupView: View {
    @AppStorage("prefix") private var prefix = steamHome.appendingPathComponent("Steam").path
    @AppStorage("steamClient") private var steamClient = ""
    @AppStorage("steamAppID") private var appID = ""
    @AppStorage("metalHUD") private var metalHUD = false
    @State private var installer = ""
    @State private var matches: [SteamInstallation] = []
    @State private var choosing = false
    @ObservedObject var launcher: Launcher
    @ObservedObject var preferences: EnginePreferences
    @Binding var request: SteamFileRequest?
    @AppStorage("steamSoftwareRendering") private var steamSoftwareRendering = true
    @AppStorage("steamInProcessGraphics") private var steamInProcessGraphics = true

    var body: some View {
        let result = resolution
        let client = try? result.get()
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 16) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .background(.indigo.gradient, in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WinBridge").font(.largeTitle.bold())
                        Text("Windows Steam setup").foregroundStyle(.secondary)
                    }
                }
                step("Steam environment", icon: "gearshape.2") {
                    Text(preferences.useBundled ? "Using built-in Wine 11.0" : "Using external Wine")
                    SettingsLink { Text("Change Wine Engine…") }
                    PathField(label: "Steam environment", value: Binding(get: { prefix }, set: {
                        prefix = $0
                        steamClient = ""
                    }), directory: true)
                    Text("First launch can take longer while Wine creates this environment.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                step("Install Windows Steam", icon: "arrow.down.circle") {
                    Text("Use SteamSetup.exe only to install Steam. If Steam opens to a black window after setup, quit it and use Open Steam below.")
                    Link("Get Windows Steam", destination: URL(string: "https://store.steampowered.com/about/")!)
                    PathField(label: "SteamSetup.exe", value: $installer)
                    Button("Run Steam Setup") {
                        start(installer, installing: true)
                    }.disabled(launcher.isRunning(prefix) || installer.isEmpty)
                }
                step("Open Steam or launch a game", icon: "play.circle") {
                    Button("Find Installed Steam") { findInstalledSteam() }
                        .confirmationDialog("Choose the Steam installation to use", isPresented: $choosing) {
                            ForEach(matches, id: \.client.path) { match in
                                Button(match.client.path) { select(match) }
                            }
                        }
                    PathField(label: "Steam.exe", value: $steamClient)
                    switch result {
                    case .success(let install):
                        Label(install.client.path, systemImage: "checkmark.circle")
                            .textSelection(.enabled).font(.caption)
                    case .failure(let error):
                        Text(error.localizedDescription).foregroundStyle(.secondary).font(.callout)
                    }
                    Text("Leave the App ID blank to open Steam.")
                    TextField("Steam App ID", text: $appID, prompt: Text("Optional, e.g. 271590"))
                        .textFieldStyle(.roundedBorder)
                    Toggle("Show Metal Performance HUD", isOn: $metalHUD)
                    Toggle("Use software rendering for the Steam interface", isOn: $steamSoftwareRendering)
                    if preferences.useBundled {
                        Toggle("Use alternative Steam sign-in rendering", isOn: $steamInProcessGraphics)
                        Text("Keep both rendering options on for the tested sign-in mode. Quit and reopen Steam after changing these options. They affect the Steam interface only.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button("Quit Steam") { quitSteam() }
                            .disabled(!launcher.canQuitSteam(prefix) || client == nil)
                        if let client, let logs = steamLogs(for: client) {
                            Button("Open Steam Logs") { NSWorkspace.shared.open(logs) }
                        }
                    }
                    if preferences.useBundled {
                        Text("This Wine build still lacks some TLS and media features. If Steam cannot update or sign in, try a compatible external Wine build in Settings.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button(appID.isEmpty ? "Open Steam" : "Launch Game") { start(steamClient) }
                            .buttonStyle(.borderedProminent)
                            .disabled(!launcher.canStart(launchKind, in: prefix) || client == nil)
                    }
                    if preferences.useBundled {
                        Button("Open Steam for Sign-In") {
                            steamSoftwareRendering = true
                            steamInProcessGraphics = true
                            start(steamClient, signInOnly: true)
                        }
                        .disabled(launcher.isRunning(prefix) || client == nil)
                        Text("Black window? Quit Steam completely first. This turns on both rendering options and skips any saved game ID.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Text("GTA V Legacy Story Mode is a test target. Gameplay through WinBridge is still unverified.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                step("Repair the Steam environment", icon: "wrench.and.screwdriver") {
                    Text("Close Steam and any running games before repair. WinBridge backs up the Windows registry and updates the environment in place.")
                    Button("Repair Steam Environment") { repairSteam() }
                        .disabled(launcher.isRunning(prefix))
                }
            }
            .padding(28)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task(id: request?.id) {
            guard let incoming = request else { return }
            request = nil
            handle(incoming)
        }
    }

    private var resolution: Result<SteamInstallation, Error> {
        Result { try SteamInstallation.resolve(prefix: prefix, selected: steamClient) }
    }

    private var resolvedSteam: String? {
        (try? resolution.get())?.client.path
    }

    private func select(_ install: SteamInstallation) {
        prefix = install.prefix.path
        steamClient = install.client.path
    }

    private func findInstalledSteam() {
        do {
            let profiles = try ApplicationLibrary(directory: steamHome).load()
            var locations = [prefix, steamHome.appendingPathComponent("Steam").path]
            locations += profiles.map { $0.prefix.path }
            // Finder may have registered a client that lives in another profile.
            locations += profiles.compactMap { profile in
                guard profile.executable.hasPrefix("/") else { return nil }
                return SteamInstallation.containing(URL(fileURLWithPath: profile.executable))?.prefix.path
            }
            matches = SteamInstallation.discover(prefixes: locations)
            if matches.count == 1, let install = matches.first {
                select(install)
            } else if matches.isEmpty {
                launcher.inform("No standard Steam installation found. Select your installed Steam.exe or run Steam Setup.")
            } else {
                choosing = true
            }
        } catch { launcher.report(error) }
    }

    private func handle(_ incoming: SteamFileRequest) {
        switch SteamInstallation.FileRole(incoming.file) {
        case .client:
            let configured = try? resolution.get()
            guard let install = SteamInstallation.containing(incoming.file)
                ?? configured.flatMap({ $0.client.path == incoming.file.path ? $0 : nil }) else {
                launcher.inform("Cannot identify the environment for this Steam.exe. Use Find Installed Steam or select the environment and client here.")
                return
            }
            select(install)
            start(install.client.path, signInOnly: true, selectedInstall: install)
        case .setup:
            installer = incoming.file.path
            if let existing = SteamInstallation.standard(in: incoming.profilePrefix.path) {
                select(existing)
            }
            launcher.inform("SteamSetup.exe is the installer. Choose Open Steam for an existing installation or Run Steam Setup to install.")
        case .helper:
            launcher.inform("This is a Steam background process. Use Find Installed Steam and open Steam.exe.")
        case nil:
            break
        }
    }

    private func steamLogs(for install: SteamInstallation) -> URL? {
        let folder = install.client.deletingLastPathComponent().appendingPathComponent("logs")
        return FileManager.default.fileExists(atPath: folder.path) ? folder : nil
    }

    private var launchKind: CommandKind {
        appID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .steamClient : .steamGame
    }

    private func start(_ executable: String, installing: Bool = false, signInOnly: Bool = false,
                       selectedInstall: SteamInstallation? = nil) {
        if installing {
            let file = URL(fileURLWithPath: NSString(string: executable).expandingTildeInPath).resolvingSymlinksInPath()
            if let role = SteamInstallation.FileRole(file), role != .setup {
                launcher.inform("Use SteamSetup.exe to install Steam. Use Open Steam for an installed client.")
                return
            }
        }
        let game = signInOnly ? "" : appID.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind: CommandKind = installing ? .standard : (game.isEmpty ? .steamClient : .steamGame)
        let location = selectedInstall?.prefix.path ?? prefix
        let program = installing ? executable : (selectedInstall?.client.path ?? resolvedSteam ?? "")
        if !installing { steamClient = program }
        let forceRendering = signInOnly && selectedInstall == nil
        launcher.start(
            runningMessage: installing ? "Running Steam Setup…" :
                (kind == .steamGame ? "Requesting game from Steam…" : "Opening Steam…"),
            completionMessage: installing ? "Steam Setup exited. Open Steam to continue." :
                (kind == .steamGame ? "The game request finished. Check Steam for game status." :
                 "If the update closed Steam, choose Open Steam again."),
            kind: kind
        ) {
            try SteamCommand.make(
                wine: preferences.engine ?? "",
                prefix: location, windowsExecutable: program, installing: installing,
                appID: game, metalHUD: !installing && !signInOnly && metalHUD,
                softwareRendering: !installing && (forceRendering || steamSoftwareRendering),
                inProcessGraphics: preferences.useBundled && (forceRendering || steamInProcessGraphics)
            )
        }
    }

    private func quitSteam() {
        guard let client = resolvedSteam else { return }
        launcher.start(
            runningMessage: "Asking Steam to quit…",
            completionMessage: "The Steam quit command finished. Reopen Steam after it closes.",
            kind: .steamShutdown
        ) {
            try SteamCommand.quit(wine: preferences.engine ?? "", prefix: prefix, client: client)
        }
    }

    private func repairSteam() {
        launcher.start(
            runningMessage: "WinBridge is updating the Steam environment…",
            completionMessage: "WinBridge finished the Steam environment update."
        ) {
            try SteamCommand.repair(wine: preferences.engine ?? "", prefix: prefix)
        }
    }

    private func step<Content: View>(
        _ title: String, icon: String, @ViewBuilder content: () -> Content
    ) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
        } label: {
            Label(title, systemImage: icon).font(.headline)
        }
    }


}

var bundledWine: String? {
    guard let url = Bundle.main.sharedSupportURL?.appendingPathComponent("Wine/bin/wine"),
          FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
    return url.path
}

struct LauncherStatus: View {
    @ObservedObject var launcher: Launcher

    var body: some View {
        HStack(spacing: 10) {
            if launcher.running { ProgressView().controlSize(.small) }
            Text(launcher.status).font(.callout).textSelection(.enabled)
            Spacer()
            if let log = launcher.log {
                Button("Open Log") { NSWorkspace.shared.open(log) }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.regularMaterial)
    }
}

@MainActor
final class Launcher: ObservableObject {
    private struct CommandKey: Hashable {
        let prefix: String
        let kind: CommandKind
    }

    @Published private(set) var status = "Choose an application to begin."
    @Published private(set) var log: URL?
    @Published private var active: [CommandKey: Process] = [:]
    var running: Bool { !active.isEmpty }

    func isRunning(_ prefix: String) -> Bool {
        let path = normalized(prefix)
        return active.keys.contains { $0.prefix == path }
    }

    func canQuitSteam(_ prefix: String) -> Bool {
        canStart(.steamShutdown, in: prefix)
    }

    func canStart(_ kind: CommandKind, in prefix: String) -> Bool {
        let path = normalized(prefix)
        let kinds = active.keys.filter { $0.prefix == path }.map(\.kind)
        return kind.canStart(alongside: Set(kinds))
    }

    private func normalized(_ path: String) -> String {
        URL(fileURLWithPath: NSString(string: path).expandingTildeInPath)
            .standardizedFileURL.resolvingSymlinksInPath().path
    }

    func inform(_ message: String) { status = message }

    func report(_ error: Error) { status = error.localizedDescription }

    func start(
        runningMessage: String, completionMessage: String,
        kind: CommandKind = .standard, command: () throws -> WineInvocation
    ) {
        do {
            let invocation = try command()
            let prefix = normalized(invocation.environment["WINEPREFIX"] ?? "")
            let key = CommandKey(prefix: prefix, kind: kind)
            guard canStart(kind, in: prefix) else {
                status = "A Windows command is already running in this environment."
                return
            }
            let child = invocation.makeProcess()
            let startTime = ProcessInfo.processInfo.systemUptime
            let files = FileManager.default
            let folder = try files.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true
            ).appendingPathComponent("WinBridge/Logs", isDirectory: true)
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("\(UUID().uuidString).log")
            try Data().write(to: url)
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }

            child.standardOutput = handle
            child.standardError = handle
            child.terminationHandler = { [weak self] result in
                let code = result.terminationStatus
                let terminated = result.terminationReason == .uncaughtSignal
                Task { @MainActor in
                    guard let self else { return }
                    self.active.removeValue(forKey: key)
                    if kind == .steamClient && !self.canQuitSteam(prefix) { return }
                    if terminated {
                        self.status = "WinBridge detected a process stop (signal \(code)). Open the log for details."
                    } else if code != 0 {
                        self.status = "The Windows command exited with status \(code). Open the log for details."
                    } else {
                        let seconds = ProcessInfo.processInfo.systemUptime - startTime
                        self.status = "\(completionMessage) Process time \(seconds.formatted(.number.precision(.fractionLength(1)))) s."
                    }
                }
            }
            log = url
            try child.run()
            active[key] = child
            status = runningMessage
        } catch {
            let failure = error as NSError
            if failure.domain == NSPOSIXErrorDomain && failure.code == 86 {
                status = "WinBridge could not start the engine for this CPU. The built-in engine requires Rosetta."
            } else {
                status = error.localizedDescription
            }
        }
    }
}
