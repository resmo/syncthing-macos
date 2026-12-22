import AppKit
import os

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "syncthing-macos", category: "App")

/// The app's state and actions, shared by the menu and the settings window.
///
/// It owns the Syncthing daemon and watches it with two loops:
/// - an **event long-poll** that learns which folders are scanning or
///   syncing, and when the configuration or paused devices change, and
/// - a **ping every five seconds** that notices when the API goes on- or
///   offline and refreshes the folder and device lists while idle.
@MainActor
final class AppModel: ObservableObject {
    /// What the menu bar icon shows.
    @Published private(set) var status: SyncStatus = .offline
    /// Whether the daemon process started by this app is running.
    @Published private(set) var daemonRunning = false
    /// Whether the REST API answered the last ping.
    @Published private(set) var apiOnline = false
    /// Version of the running Syncthing, once known.
    @Published private(set) var version: String?
    /// Configured folders, sorted by name.
    @Published private(set) var folders: [SyncthingClient.Folder] = []
    /// Whether every remote device is paused.
    @Published private(set) var allDevicesPaused = false

    private var daemon: DaemonProcess?
    /// Latest state of each folder (by ID) from `StateChanged` events.
    private var folderStates: [String: String] = [:]
    private var monitoringTasks: [Task<Void, Never>] = []

    /// Client for the address and API key currently in the settings.
    ///
    /// Built anew on each use so changes in the settings apply right away.
    /// `nil` while the address is not a valid URL.
    var client: SyncthingClient? {
        let defaults = UserDefaults.standard
        return SyncthingClient(
            uri: defaults.string(forKey: DefaultsKey.uri) ?? "",
            apiKey: defaults.string(forKey: DefaultsKey.apiKey) ?? ""
        )
    }

    var serviceSummary: ServiceSummary {
        ServiceSummary(daemonRunning: daemonRunning, apiOnline: apiOnline)
    }

    // MARK: - Lifecycle

    /// Launches the daemon and starts watching it. Call once at app launch.
    func start() {
        let defaults = UserDefaults.standard
        let daemon = DaemonProcess(
            executable: Self.daemonExecutable(),
            extraArguments: defaults.string(forKey: DefaultsKey.arguments),
            onRunningChanged: { [weak self] running in self?.daemonRunning = running }
        )
        self.daemon = daemon
        daemon.launch()

        monitoringTasks = [
            Task { [weak self] in
                await self?.loadMissingConnectionSettings()
                await self?.pollEvents()
            },
            Task { [weak self] in await self?.pingPeriodically() },
        ]
    }

    /// Stops watching and stops the daemon. Call when the app quits.
    func stop() {
        monitoringTasks.forEach { $0.cancel() }
        daemon?.terminate()
    }

    // MARK: - Actions

    func startDaemon() { daemon?.launch() }
    func stopDaemon() { daemon?.terminate() }
    func restartDaemon() { daemon?.restart() }

    /// Opens the Syncthing web GUI in the default browser.
    func openWebInterface() {
        guard let client else { return }
        NSWorkspace.shared.open(client.baseURL)
    }

    /// Shows a synced folder in the Finder.
    func reveal(_ folder: SyncthingClient.Folder) {
        let path = (folder.path as NSString).expandingTildeInPath
        NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
    }

    /// Pauses all devices, or resumes them if all are paused.
    func toggleAllDevices() {
        let resume = allDevicesPaused
        perform { resume ? try await $0.resumeAllDevices() : try await $0.pauseAllDevices() }
    }

    func rescanAll() {
        perform { try await $0.rescanAll() }
    }

    /// Runs an API call in the background and logs a failure; the next
    /// refresh shows the outcome either way.
    private func perform(_ action: @escaping @Sendable (SyncthingClient) async throws -> Void) {
        guard let client else { return }
        Task {
            do {
                try await action(client)
            } catch {
                logger.error("Syncthing API call failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Monitoring

    /// Long-polls Syncthing's event stream until the task is cancelled.
    private func pollEvents() async {
        var lastSeenID = 0
        while !Task.isCancelled {
            guard let client else {
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            do {
                for event in try await client.events(since: lastSeenID) {
                    lastSeenID = event.id
                    await handle(event)
                }
            } catch {
                // Syncthing is not (yet) reachable. A restarted Syncthing
                // counts its events from 1 again, so start over from the latest.
                lastSeenID = 0
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func handle(_ event: SyncthingClient.Event) async {
        switch event.type {
        case "StateChanged":
            if let folder = event.folder, let state = event.newState {
                folderStates[folder] = state
                status = SyncStatus(folderStates: folderStates)
            }
        case "ConfigSaved", "DevicePaused", "DeviceResumed":
            await refresh()
        default:
            break
        }
    }

    /// Checks every five seconds whether the API answers.
    private func pingPeriodically() async {
        while !Task.isCancelled {
            await ping()
            try? await Task.sleep(for: .seconds(5))
        }
    }

    private func ping() async {
        guard let client, await client.ping() else {
            apiOnline = false
            status = .offline
            // Folder states from before do not apply to a restarted daemon.
            folderStates = [:]
            return
        }
        let cameOnline = !apiOnline
        apiOnline = true

        if cameOnline {
            status = SyncStatus(folderStates: folderStates)
            version = try? await client.version()
        }
        if cameOnline || status == .idle {
            await refresh()
        }
    }

    /// Reloads folders and devices from Syncthing's configuration.
    private func refresh() async {
        guard let client, let config = try? await client.config() else { return }

        folders = config.folders.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        // Without devices there is nothing to pause, and "all paused" would be vacuously true.
        guard !config.devices.isEmpty else { return }
        allDevicesPaused = config.devices.allSatisfy(\.paused)
        status = allDevicesPaused ? .paused : SyncStatus(folderStates: folderStates)
    }

    // MARK: - Settings

    /// The `syncthing` binary to run: the one set with `DefaultsKey.executable`
    /// if it is executable, otherwise the one bundled with the app.
    private static func daemonExecutable() -> URL {
        if let path = UserDefaults.standard.string(forKey: DefaultsKey.executable) {
            if FileManager.default.isExecutableFile(atPath: path) {
                return URL(filePath: path)
            }
            logger.warning("Ignoring Syncthing executable \(path, privacy: .public): it does not exist or is not executable")
        }
        return Bundle.main.resourceURL!.appending(path: "syncthing/syncthing")
    }

    /// On first launch, takes address and API key from Syncthing's own
    /// `config.xml`, so the app works without any setup.
    private func loadMissingConnectionSettings() async {
        let defaults = UserDefaults.standard
        let uri = defaults.string(forKey: DefaultsKey.uri) ?? ""
        let apiKey = defaults.string(forKey: DefaultsKey.apiKey) ?? ""
        guard uri.isEmpty && apiKey.isEmpty else { return }

        // A freshly started Syncthing may not have written config.xml yet.
        for attempt in 1...4 {
            if let settings = try? SyncthingClient.guiSettings() {
                defaults.set(settings.uri, forKey: DefaultsKey.uri)
                defaults.set(settings.apiKey, forKey: DefaultsKey.apiKey)
                return
            }
            if attempt < 4 {
                try? await Task.sleep(for: .seconds(5))
            }
        }
        logger.warning("Could not read Syncthing's config.xml; using the default address")
        defaults.set("http://localhost:8384", forKey: DefaultsKey.uri)
    }
}
