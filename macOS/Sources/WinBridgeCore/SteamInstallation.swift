import Foundation

/// A Steam client and the Windows environment that owns its registry.
public struct SteamInstallation: Equatable {
    public let prefix: URL
    public let client: URL

    public enum FileRole: Equatable {
        case client, setup, helper

        public init?(_ file: URL) {
            switch file.lastPathComponent.lowercased() {
            case "steam.exe": self = .client
            case "steamsetup.exe": self = .setup
            case "steamwebhelper.exe", "steamservice.exe", "steamerrorreporter.exe",
                 "steamerrorreporter64.exe", "steam_monitor.exe": self = .helper
            default: return nil
            }
        }
    }

    /// Finder and Windows Apps must never invent an empty prefix for an installed client.
    public static func containing(_ file: URL) -> SteamInstallation? {
        let client = file.standardizedFileURL.resolvingSymlinksInPath()
        guard FileRole(client) == .client, isProgram(client) else { return nil }
        var folder = client.deletingLastPathComponent()
        while folder.path != "/" {
            let parent = folder.deletingLastPathComponent()
            if folder.lastPathComponent == "drive_c", WineInvocation.initialized(parent) {
                return SteamInstallation(prefix: parent, client: client)
            }
            if parent.path == folder.path { break }
            folder = parent
        }
        return nil
    }

    private static func isProgram(_ file: URL) -> Bool {
        guard case .executable(let arch)? = try? WindowsFile.inspect(file) else { return false }
        return arch.isIntel
    }

    public static func standard(in prefix: String) -> SteamInstallation? {
        guard let root = try? WineInvocation.absolutePath(prefix, label: "Steam environment") else { return nil }
        for directory in ["Program Files (x86)", "Program Files"] {
            let program = root.appendingPathComponent("drive_c/\(directory)/Steam/Steam.exe")
            if let install = containing(program), install.prefix.path == root.path { return install }
        }
        return nil
    }

    public static func resolve(prefix: String, selected: String) throws -> SteamInstallation {
        if selected.isEmpty {
            guard let install = standard(in: prefix) else {
                throw WindowsError("No installed Steam.exe found here. Choose Find Installed Steam or run Steam Setup.")
            }
            return install
        }
        let file = try WineInvocation.absolutePath(selected, label: "Steam.exe")
        guard FileRole(file) == .client else {
            throw WindowsError("Choose the installed Steam.exe. SteamSetup.exe installs Steam and steamwebhelper.exe only draws its windows.")
        }
        guard isProgram(file) else { throw WindowsError("Choose an existing x86 or x64 Steam.exe.") }
        let root = try WineInvocation.absolutePath(prefix, label: "Steam environment")
        if let owner = containing(file), owner.prefix.path != root.path {
            throw WindowsError("This Steam.exe belongs to another environment. Open it with WinBridge from Finder to use that environment.")
        }
        // Explicitly paired custom installations can live outside drive_c.
        try WineInvocation.preparePrefix(root, allowNew: false)
        return SteamInstallation(prefix: root, client: file)
    }

    public static func discover(prefixes: [String]) -> [SteamInstallation] {
        var seen = Set<String>()
        return prefixes.compactMap { prefix in
            guard let install = standard(in: prefix), seen.insert(install.client.path).inserted else { return nil }
            return install
        }
    }
}
