import Foundation

/// Scheduling priority of the Syncthing daemon, chosen in the settings.
///
/// The raw values are what `DefaultsKey.daemonPriority` stores.
enum DaemonPriority: String, CaseIterable, Identifiable, Sendable {
    case normal = "default"
    case utility
    case background

    var id: Self { self }

    /// The priority macOS schedules the daemon process with.
    var qualityOfService: QualityOfService {
        switch self {
        case .normal: .default
        case .utility: .utility
        case .background: .background
        }
    }

    var title: String {
        switch self {
        case .normal: String(localized: "Normal")
        case .utility: String(localized: "Utility")
        case .background: String(localized: "Background")
        }
    }

    /// The stored priority, or `.background` (the default) when nothing or
    /// an unknown value is stored.
    init(storedValue: String?) {
        self = storedValue.flatMap(Self.init(rawValue:)) ?? .background
    }
}

/// How the daemon is launched: command line and environment.
///
/// Kept separate from `DaemonProcess` so it can be unit tested without
/// starting a process.
enum DaemonLaunchOptions {
    /// Hosts the daemon must always reach directly: the app talks to it there.
    static let proxyBypassHosts = ["127.0.0.1", "localhost"]

    /// Proxy variables Syncthing honours: `ALL_PROXY` for its own
    /// connections, `HTTP(S)_PROXY` and `NO_PROXY` for HTTP requests. All are
    /// cleared when the proxy setting is off, so a proxy inherited from the
    /// app's environment never applies behind the user's back.
    static let proxyVariables = [
        "all_proxy", "ALL_PROXY", "http_proxy", "HTTP_PROXY",
        "https_proxy", "HTTPS_PROXY", "no_proxy", "NO_PROXY",
    ]

    /// The daemon's command line: the options this app relies on, followed by
    /// the user's extra arguments (separated by whitespace).
    static func arguments(extra: String?) -> [String] {
        // --no-browser: the app opens the GUI itself.
        // --no-restart: the app restarts the daemon itself, see DaemonProcess.
        ["--no-browser", "--no-restart", "--logfile=default"]
            + (extra ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// The daemon's environment, derived from this app's environment.
    ///
    /// - Parameters:
    ///   - base: The app's own environment.
    ///   - useProxy: The "Use proxy for Syncthing" setting. A setting that
    ///     was never saved counts as off, as the unchecked box shows it.
    ///   - proxyURL: Proxy for outgoing connections.
    static func environment(base: [String: String], useProxy: Bool, proxyURL: String?) -> [String: String] {
        var environment = base
        // Updates come through this app (Sparkle), never through the daemon itself.
        environment["STNOUPGRADE"] = "true"

        let proxy = (proxyURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard useProxy, !proxy.isEmpty else {
            for name in proxyVariables {
                environment.removeValue(forKey: name)
            }
            return environment
        }

        // Go reads both spellings; set both so neither inherited one wins.
        for name in ["all_proxy", "ALL_PROXY"] {
            environment[name] = proxy
        }
        for name in ["no_proxy", "NO_PROXY"] {
            environment[name] = addingBypassHosts(to: environment[name])
        }
        return environment
    }

    /// Adds the `proxyBypassHosts` missing from a comma separated host list.
    private static func addingBypassHosts(to hostList: String?) -> String {
        var hosts = (hostList ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for host in proxyBypassHosts where !hosts.contains(host) {
            hosts.append(host)
        }
        return hosts.joined(separator: ",")
    }
}
