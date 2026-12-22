import Sparkle
import SwiftUI

/// Entry point: a menu bar app (no Dock icon, see `LSUIElement` in Info.plist)
/// that runs Syncthing in the background.
@main
struct SyncthingApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @AppStorage(DefaultsKey.showInMenuBar) private var showInMenuBar = true

    var body: some Scene {
        // `isInserted` also lets the user remove the icon by Command-dragging
        // it out of the menu bar; the setting then turns off by itself.
        MenuBarExtra(isInserted: $showInMenuBar) {
            StatusMenu(model: appDelegate.model, updater: appDelegate.updaterController.updater)
        } label: {
            StatusIcon(model: appDelegate.model)
        }
    }
}

/// Handles app lifecycle events SwiftUI has no equivalent for, and owns the
/// objects that live as long as the app.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, SPUStandardUserDriverDelegate {
    let model = AppModel()

    /// Sparkle's updater with its standard update dialogs. It checks the feed
    /// in `SUFeedURL` (Info.plist) on the schedule the user agreed to.
    ///
    /// Lazy because it needs `self` as delegate; `applicationDidFinishLaunching`
    /// creates it, so scheduled checks start at launch.
    private(set) lazy var updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: self
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = updaterController
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    /// Called when the user opens the app while it is already running, e.g.
    /// by double-clicking it in the Finder. With the menu bar icon hidden this
    /// is the only way back into the app, so show the settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // Same default as the @AppStorage property in SyncthingApp.
        let showsIcon = UserDefaults.standard.object(forKey: DefaultsKey.showInMenuBar) as? Bool ?? true
        if !showsIcon {
            SettingsWindow.show(model: model)
        }
        return true
    }

    // MARK: SPUStandardUserDriverDelegate

    /// Background apps should opt into gentle reminders: Sparkle then shows
    /// scheduled update alerts without stealing focus from the user's work.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
}

/// The menu bar icon; it reflects the current `SyncStatus`.
private struct StatusIcon: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Image(model.status.iconName)
    }
}
