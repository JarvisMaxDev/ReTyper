import Foundation
import ServiceManagement

/// What macOS reports about starting ReTyper at the next login.
enum LoginItemState: String {
    case enabled, disabled
    /// Registered, but the user turned it off in System Settings and only the user can turn it on.
    case needsApproval
    case unknown
}

/// A way to start ReTyper at login. The state is always read from the system, never remembered.
struct LoginItem {
    let state: () -> LoginItemState
    let register: () throws -> Void
    let unregister: () throws -> Void

    /// Returns the state after the attempt: an error alone does not tell what macOS will do.
    func set(enabled: Bool, log: (String) -> Void) -> LoginItemState {
        do {
            if enabled { try register() } else { try unregister() }
        } catch {
            log("Login item update failed (code=\((error as NSError).code))")
        }
        let result = state()
        log("Login item: requested=\(enabled ? "enabled" : "disabled") state=\(result.rawValue)")
        return result
    }

    static let system: LoginItem = {
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
        let agent = launchAgent(directory: directory, executable: Bundle.main.executablePath)
        guard #available(macOS 13.0, *) else { return agent }
        // Here the user can also turn the agent off in System Settings, the file does not show that.
        let checkedAgent = LoginItem(state: {
            let file = agent.state()
            return file == .enabled ? state(of: SMAppService.statusForLegacyPlist(at: agentFile(in: directory))) : file
        }, register: agent.register, unregister: agent.unregister)
        return service(LoginItem(state: { state(of: SMAppService.mainApp.status) },
                                 register: { try SMAppService.mainApp.register() },
                                 unregister: { try SMAppService.mainApp.unregister() }), replacing: checkedAgent)
    }()

    /// macOS 13+. An agent file written by ReTyper on macOS 12 keeps working after a system update,
    /// so it counts as autostart until the service replaces it.
    static func service(_ service: LoginItem, replacing agent: LoginItem) -> LoginItem {
        LoginItem(state: {
            let current = service.state()
            let old = agent.state()
            return current == .enabled || old == .disabled ? current : old
        }, register: {
            if service.state() != .enabled { try service.register() }
            try agent.unregister()
        }, unregister: {
            try agent.unregister()
            if service.state() != .disabled { try service.unregister() }
        })
    }

    private static let agentLabel = "com.retyper.app"
    private static func agentFile(in directory: URL) -> URL { directory.appendingPathComponent("\(agentLabel).plist") }

    /// macOS 12: a property list in ~/Library/LaunchAgents.
    static func launchAgent(directory: URL, executable: String?) -> LoginItem {
        let file = agentFile(in: directory)
        return LoginItem(state: {
            guard FileManager.default.fileExists(atPath: file.path) else { return .disabled }
            guard let data = try? Data(contentsOf: file),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let program = (plist["ProgramArguments"] as? [String])?.first else { return .unknown }
            // The app may have been moved or deleted since the file was written.
            return FileManager.default.isExecutableFile(atPath: program) ? .enabled : .disabled
        }, register: {
            guard let executable else { throw CocoaError(.fileNoSuchFile) }
            let plist: [String: Any] = ["Label": agentLabel, "ProgramArguments": [executable],
                                        "RunAtLoad": true, "KeepAlive": false]
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                .write(to: file, options: .atomic)
        }, unregister: {
            guard FileManager.default.fileExists(atPath: file.path) else { return }
            try FileManager.default.removeItem(at: file)
        })
    }

    @available(macOS 13.0, *)
    static func state(of status: SMAppService.Status) -> LoginItemState {
        switch status {
        case .enabled: return .enabled
        case .requiresApproval: return .needsApproval
        // The main app is "not found" until its first registration.
        case .notRegistered, .notFound: return .disabled
        @unknown default: return .unknown
        }
    }
}
