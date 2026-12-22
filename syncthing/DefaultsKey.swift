/// Keys of the settings the app keeps in `UserDefaults`.
///
/// The names are the ones earlier (Objective-C) versions of the app used, so
/// existing settings carry over on update. Change them only with a migration.
enum DefaultsKey {
    /// Address of the Syncthing web GUI and REST API, e.g. `http://127.0.0.1:8384`.
    static let uri = "URI"
    /// API key for Syncthing's REST API.
    static let apiKey = "ApiKey"
    /// Optional path to a custom `syncthing` binary. Not shown in the UI;
    /// set with `defaults write com.github.xor-gate.syncthing-macosx Executable <path>`.
    static let executable = "Executable"
    /// Extra command line arguments for the daemon, separated by spaces. Not shown in the UI.
    static let arguments = "Arguments"
    /// Whether the daemon should use `proxyURL`.
    static let useProxy = "UseProxy"
    /// Proxy for the daemon's outgoing connections, e.g. `socks5://127.0.0.1:7890`.
    static let proxyURL = "ProxyURL"
    /// Scheduling priority of the daemon, see `DaemonPriority`.
    static let daemonPriority = "DaemonQualityOfService"
    /// Whether the status icon is shown in the menu bar.
    static let showInMenuBar = "ShowInMenuBar"
}
