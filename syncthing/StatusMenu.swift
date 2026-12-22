import Combine
import Sparkle
import SwiftUI

/// The menu shown when the menu bar icon is clicked.
struct StatusMenu: View {
    @ObservedObject var model: AppModel
    let updater: SPUUpdater

    var body: some View {
        // The menu bar icon has no tooltip in SwiftUI, so the first line of
        // the menu shows what the tooltip used to: version and status.
        Text(verbatim: statusLine)

        statusSubmenu

        Divider()

        Button("Open") { model.openWebInterface() }
        foldersSubmenu

        Divider()

        if model.allDevicesPaused {
            Button("Resume All Devices") { model.toggleAllDevices() }
        } else {
            Button("Pause All Devices") { model.toggleAllDevices() }
        }
        Button("Rescan All") { model.rescanAll() }

        Divider()

        Button("Preferences...") { SettingsWindow.show(model: model) }

        Divider()

        CheckForUpdatesButton(updater: updater)
        Button("About") { showAboutPanel() }

        Divider()

        Button("Quit Syncthing") { NSApp.terminate(nil) }
    }

    private var statusLine: String {
        guard let version = model.version else { return model.status.title }
        return "Syncthing \(version) – \(model.status.title)"
    }

    /// Health of daemon and API, with controls for the daemon.
    private var statusSubmenu: some View {
        Menu {
            Menu {
                Button("Start") { model.startDaemon() }
                    .disabled(model.daemonRunning)
                Button("Stop") { model.stopDaemon() }
                    .disabled(!model.daemonRunning)
                Button("Restart") { model.restartDaemon() }
                    .disabled(!model.daemonRunning)
            } label: {
                if model.daemonRunning {
                    StatusLabel("Syncthing Service (Running)", .available)
                } else {
                    StatusLabel("Syncthing Service (Stopped)", .unavailable)
                }
            }

            if model.apiOnline {
                StatusLabel("API (Online)", .available)
            } else {
                StatusLabel("API (Offline)", .unavailable)
            }
        } label: {
            StatusLabel(model.serviceSummary.title, model.serviceSummary.availability)
        }
    }

    /// One entry per synced folder; choosing it shows the folder in the Finder.
    private var foldersSubmenu: some View {
        Menu("Folders") {
            if model.folders.isEmpty {
                Text("None")
            }
            ForEach(model.folders) { folder in
                Button(folder.displayName) { model.reveal(folder) }
            }
        }
    }

    private func showAboutPanel() {
        let info = Bundle.main.infoDictionary ?? [:]
        var options: [NSApplication.AboutPanelOptionKey: Any] = [:]
        if let name = info["STBundleName"] as? String {
            options[.applicationName] = name
        }
        if let homepage = (info["STProjectHomepageURL"] as? String).flatMap(URL.init(string:)) {
            options[.credits] = NSAttributedString(
                string: String(localized: "Project page"),
                attributes: [.link: homepage, .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)]
            )
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: options)
    }
}

/// A menu entry with a traffic light in front of its title.
private struct StatusLabel: View {
    private let title: Text
    private let availability: Availability

    /// For titles written in code; they are looked up in Localizable.strings.
    init(_ title: LocalizedStringKey, _ availability: Availability) {
        self.title = Text(title)
        self.availability = availability
    }

    /// For titles that are already localized.
    init(_ title: String, _ availability: Availability) {
        self.title = Text(verbatim: title)
        self.availability = availability
    }

    var body: some View {
        Label {
            title
        } icon: {
            Image(nsImage: NSImage(named: imageName)!)
        }
    }

    private var imageName: NSImage.Name {
        switch availability {
        case .available: NSImage.statusAvailableName
        case .partiallyAvailable: NSImage.statusPartiallyAvailableName
        case .unavailable: NSImage.statusUnavailableName
        }
    }
}

/// "Check for updates" menu entry, disabled while Sparkle is busy.
///
/// This is the pattern Sparkle documents for SwiftUI:
/// https://sparkle-project.org/documentation/programmatic-setup/
private struct CheckForUpdatesButton: View {
    @StateObject private var viewModel: CheckForUpdatesViewModel
    private let updater: SPUUpdater

    init(updater: SPUUpdater) {
        self.updater = updater
        _viewModel = StateObject(wrappedValue: CheckForUpdatesViewModel(updater: updater))
    }

    var body: some View {
        Button("Check for updates") { updater.checkForUpdates() }
            .disabled(!viewModel.canCheckForUpdates)
    }
}

/// Publishes Sparkle's `canCheckForUpdates` so SwiftUI can observe it.
@MainActor
private final class CheckForUpdatesViewModel: ObservableObject {
    @Published var canCheckForUpdates = false

    init(updater: SPUUpdater) {
        updater.publisher(for: \.canCheckForUpdates)
            .assign(to: &$canCheckForUpdates)
    }
}
