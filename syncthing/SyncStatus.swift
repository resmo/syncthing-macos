import Foundation

/// The overall synchronisation state, shown by the menu bar icon.
enum SyncStatus: Equatable, Sendable {
    /// Syncthing's REST API cannot be reached.
    case offline
    /// Every folder is up to date.
    case idle
    /// At least one folder is scanning or syncing.
    case busy
    /// All remote devices are paused.
    case paused
    /// At least one folder reports an error.
    case error

    /// Derives the status from the latest state of each folder, as reported by
    /// Syncthing's `StateChanged` events (keyed by folder ID).
    ///
    /// An error in any folder outweighs activity, and activity outweighs idle.
    init(folderStates: [String: String]) {
        let states = folderStates.values
        if states.contains("error") {
            self = .error
        } else if states.contains(where: { $0 == "scanning" || $0 == "syncing" }) {
            self = .busy
        } else {
            self = .idle
        }
    }

    /// Name of the menu bar icon in the asset catalog.
    var iconName: String {
        switch self {
        case .idle: "StatusIconDefault"
        case .busy: "StatusIconSync"
        case .paused: "StatusIconPause"
        case .offline, .error: "StatusIconNotify"
        }
    }

    /// Short, localized description for the menu.
    var title: String {
        switch self {
        case .idle: String(localized: "Up to date", comment: "Status tooltip")
        case .busy: String(localized: "Synchronising", comment: "Status tooltip")
        case .paused: String(localized: "Pause", comment: "Status tooltip")
        case .offline: String(localized: "Not running", comment: "Status tooltip")
        case .error: String(localized: "Error", comment: "Status tooltip")
        }
    }
}

/// Traffic light state of an entry in the "Status" menu.
enum Availability: Sendable {
    case available, partiallyAvailable, unavailable
}

/// Combined health of the daemon process and its REST API, shown as the
/// title of the "Status" menu.
///
/// The two can disagree: the daemon may still be starting (running, API
/// offline), or a Syncthing instance not started by this app may answer
/// (daemon stopped, API online).
struct ServiceSummary: Equatable, Sendable {
    var daemonRunning: Bool
    var apiOnline: Bool

    var title: String {
        switch (daemonRunning, apiOnline) {
        case (true, true): String(localized: "Online", comment: "Connection status")
        case (true, false): String(localized: "Running (Offline)", comment: "Connection status")
        case (false, true): String(localized: "Unknown (Online)", comment: "Connection status")
        case (false, false): String(localized: "Unavailable", comment: "Connection status")
        }
    }

    var availability: Availability {
        switch (daemonRunning, apiOnline) {
        case (true, true): .available
        case (false, false): .unavailable
        default: .partiallyAvailable
        }
    }
}
