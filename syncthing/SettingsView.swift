import ServiceManagement
import SwiftUI
import os

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "syncthing-macos", category: "Settings")

/// The settings: connection to Syncthing, login item, menu bar icon, proxy
/// and daemon priority. Values are stored in `UserDefaults` right away.
struct SettingsView: View {
    @ObservedObject var model: AppModel

    @AppStorage(DefaultsKey.uri) private var uri = ""
    @AppStorage(DefaultsKey.apiKey) private var apiKey = ""
    @AppStorage(DefaultsKey.showInMenuBar) private var showInMenuBar = true
    @AppStorage(DefaultsKey.useProxy) private var useProxy = false
    @AppStorage(DefaultsKey.proxyURL) private var proxyURL = ""
    @AppStorage(DefaultsKey.daemonPriority) private var priority = DaemonPriority.background

    /// Result of the last connection test; `nil` while none has finished.
    @State private var connectionWorks: Bool?
    @State private var startsAtLogin = SMAppService.mainApp.status == .enabled
    /// The proxy address the daemon was last (re)started with.
    @State private var appliedProxyURL = ""
    @FocusState private var proxyFieldFocused: Bool

    var body: some View {
        Form {
            Section {
                TextField("URI", text: $uri, prompt: Text(verbatim: "http://localhost:8384"))
                TextField("API key", text: $apiKey)
                Button(action: testConnection) {
                    Label {
                        Text("Test")
                    } icon: {
                        Image(nsImage: NSImage(named: testResultImage)!)
                    }
                }
            }

            Section {
                Toggle("Start at login", isOn: Binding(get: { startsAtLogin }, set: setStartsAtLogin))
                Toggle("Show in menu bar", isOn: $showInMenuBar)
            }

            Section {
                Toggle("Use proxy for Syncthing", isOn: $useProxy)
                TextField("Proxy", text: $proxyURL, prompt: Text(verbatim: "socks5://127.0.0.1:7890"))
                    .disabled(!useProxy)
                    .focused($proxyFieldFocused)
                    .onSubmit(applyProxyURL)
                hint("Supports socks5://, http:// and https://. Changes restart the Syncthing daemon automatically.")
            }

            Section {
                Picker("Priority", selection: $priority) {
                    ForEach(DaemonPriority.allCases) { priority in
                        Text(verbatim: priority.title).tag(priority)
                    }
                }
                .pickerStyle(.radioGroup)
                hint("Background saves energy but can make large scans slower. Changes restart Syncthing automatically.")
            }

            Section {
                HStack {
                    Button("Open Syncthing Web Interface") { model.openWebInterface() }
                    Button("Quit Syncthing") { NSApp.terminate(nil) }
                }
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear {
            appliedProxyURL = proxyURL
            testConnection()
        }
        // Proxy and priority are read when the daemon starts, so restart it.
        .onChange(of: useProxy) { _ in model.restartDaemon() }
        .onChange(of: priority) { _ in model.restartDaemon() }
        .onChange(of: proxyFieldFocused) { focused in
            if !focused { applyProxyURL() }
        }
    }

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Connection test

    private var testResultImage: NSImage.Name {
        switch connectionWorks {
        case nil: NSImage.statusNoneName
        case true?: NSImage.statusAvailableName
        case false?: NSImage.statusUnavailableName
        }
    }

    /// Pings Syncthing with the address and key as currently entered.
    private func testConnection() {
        connectionWorks = nil
        guard let client = SyncthingClient(uri: uri, apiKey: apiKey) else {
            connectionWorks = false
            return
        }
        Task { connectionWorks = await client.ping() }
    }

    // MARK: - Proxy

    /// Restarts the daemon once editing the proxy address is done.
    private func applyProxyURL() {
        guard proxyURL != appliedProxyURL else { return }
        appliedProxyURL = proxyURL
        model.restartDaemon()
    }

    // MARK: - Login item

    /// Adds or removes the app from the login items (System Settings >
    /// General > Login Items).
    private func setStartsAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            logger.error("Could not change login item: \(error.localizedDescription, privacy: .public)")
        }
        if service.status == .requiresApproval {
            // The user turned login items for this app off in System Settings.
            SMAppService.openSystemSettingsLoginItems()
        }
        startsAtLogin = service.status == .enabled
    }
}

/// Shows `SettingsView` in an ordinary window.
///
/// Not SwiftUI's `Settings` scene: on macOS 13 a menu bar app cannot reliably
/// open that scene from its menu and bring it to the front.
@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show(model: AppModel) {
        if window?.isVisible != true {
            // A new window each time, so the view starts from the current settings.
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            window.title = String(localized: "Syncthing Preferences")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        // Menu bar apps are never active on their own; without this the window
        // would open behind the frontmost app.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
