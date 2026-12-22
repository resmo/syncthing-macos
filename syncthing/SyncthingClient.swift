import Foundation

/// A small client for the parts of Syncthing's REST API this app uses.
///
/// See https://docs.syncthing.net/dev/rest.html for the API itself.
struct SyncthingClient: Sendable {
    /// Address of the Syncthing GUI and API, e.g. `http://127.0.0.1:8384`.
    let baseURL: URL
    /// API key, sent with every request as `X-API-Key`.
    let apiKey: String

    /// Seconds Syncthing may hold an event request open before it answers
    /// with an empty list.
    static let eventTimeout: TimeInterval = 60

    /// Event types the app reacts to. Asking only for these keeps Syncthing
    /// from sending its whole event stream.
    static let watchedEvents = ["StateChanged", "ConfigSaved", "DevicePaused", "DeviceResumed"]

    /// One session for all requests. It trusts the self-signed certificate
    /// Syncthing uses for HTTPS on localhost, see `LocalhostTLSDelegate`.
    private static let session = URLSession(
        configuration: .ephemeral,
        delegate: LocalhostTLSDelegate(),
        delegateQueue: nil
    )

    /// Creates a client, or returns `nil` if `uri` is not a usable URL.
    init?(uri: String, apiKey: String) {
        guard let url = URL(string: uri), url.scheme != nil, url.host() != nil else { return nil }
        self.baseURL = url
        self.apiKey = apiKey
    }

    // MARK: - Endpoints

    /// Whether Syncthing answers and accepts the API key.
    func ping() async -> Bool {
        struct Pong: Decodable { let ping: String }
        let pong: Pong? = try? await get("rest/system/ping")
        return pong?.ping == "pong"
    }

    /// The running Syncthing version, e.g. `v2.2.0`.
    func version() async throws -> String {
        struct Version: Decodable { let version: String }
        let response: Version = try await get("rest/system/version")
        return response.version
    }

    /// The folders and devices Syncthing is configured with.
    func config() async throws -> Config {
        try await get("rest/config")
    }

    /// Waits for the `watchedEvents` that happen after the event `since`.
    ///
    /// With `since == 0` it returns just the latest event, which tells the
    /// caller where to continue. Otherwise Syncthing holds the request open for
    /// up to `eventTimeout` seconds until something happens.
    func events(since: Int) async throws -> [Event] {
        var query = [URLQueryItem(name: "events", value: Self.watchedEvents.joined(separator: ","))]
        if since > 0 {
            query.append(URLQueryItem(name: "since", value: String(since)))
            query.append(URLQueryItem(name: "timeout", value: String(Int(Self.eventTimeout))))
        } else {
            query.append(URLQueryItem(name: "limit", value: "1"))
        }
        // A little longer than Syncthing's own timeout, so Syncthing answers first.
        return try await get("rest/events", query: query, timeout: Self.eventTimeout + 5)
    }

    /// Pauses all remote devices.
    func pauseAllDevices() async throws {
        _ = try await send("POST", "rest/system/pause")
    }

    /// Resumes all remote devices.
    func resumeAllDevices() async throws {
        _ = try await send("POST", "rest/system/resume")
    }

    /// Asks Syncthing to rescan every folder.
    func rescanAll() async throws {
        _ = try await send("POST", "rest/db/scan")
    }

    // MARK: - Models

    /// The part of Syncthing's configuration the app shows.
    struct Config: Decodable, Sendable {
        let folders: [Folder]
        let devices: [Device]
    }

    struct Folder: Decodable, Identifiable, Hashable, Sendable {
        let id: String
        let label: String
        /// Path on disk; Syncthing may store it with a leading `~`.
        let path: String

        /// The label, or the ID for folders without one.
        var displayName: String { label.isEmpty ? id : label }
    }

    struct Device: Decodable, Sendable {
        let paused: Bool
    }

    /// An entry of Syncthing's event stream.
    struct Event: Decodable, Sendable {
        let id: Int
        let type: String
        /// Set for `StateChanged`: the folder and its new state, e.g. `syncing`.
        let folder: String?
        let newState: String?

        private enum CodingKeys: String, CodingKey { case id, type, data }
        private struct StateChange: Decodable {
            let folder: String?
            let to: String?
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(Int.self, forKey: .id)
            type = try container.decode(String.self, forKey: .type)
            // `data` looks different for every event type; only StateChanged
            // matters here, so anything else is ignored rather than failing.
            let change = try? container.decodeIfPresent(StateChange.self, forKey: .data)
            folder = change?.folder
            newState = change?.to
        }
    }

    /// The HTTP request failed or Syncthing answered with an error status.
    struct RequestError: Error, CustomStringConvertible {
        let description: String
    }

    // MARK: - Requests

    private func get<Response: Decodable>(
        _ path: String, query: [URLQueryItem] = [], timeout: TimeInterval = 10
    ) async throws -> Response {
        let data = try await send("GET", path, query: query, timeout: timeout)
        return try JSONDecoder().decode(Response.self, from: data)
    }

    private func send(
        _ method: String, _ path: String, query: [URLQueryItem] = [], timeout: TimeInterval = 10
    ) async throws -> Data {
        var url = baseURL.appending(path: path)
        if !query.isEmpty {
            url.append(queryItems: query)
        }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")

        let (data, response) = try await Self.session.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw RequestError(description: "\(method) \(path) failed with HTTP status \(status)")
        }
        return data
    }
}

// MARK: - Local configuration file

extension SyncthingClient {
    /// Where Syncthing keeps its configuration on macOS.
    static var defaultConfigFile: URL {
        URL.applicationSupportDirectory.appending(path: "Syncthing/config.xml")
    }

    /// Reads the GUI address and API key from Syncthing's `config.xml`.
    ///
    /// Used on first launch, so the app can talk to Syncthing without the
    /// user copying the API key over by hand.
    static func guiSettings(fromConfigFile file: URL = defaultConfigFile) throws -> (uri: String, apiKey: String) {
        let document = try XMLDocument(contentsOf: file)
        guard let gui = try document.nodes(forXPath: "/configuration/gui").first as? XMLElement else {
            throw RequestError(description: "\(file.path) has no <gui> element")
        }
        let usesTLS = gui.attribute(forName: "tls")?.stringValue?.lowercased() == "true"
        let address = try gui.nodes(forXPath: "address").first?.stringValue ?? ""
        let apiKey = try gui.nodes(forXPath: "apikey").first?.stringValue ?? ""
        return ((usesTLS ? "https://" : "http://") + address, apiKey)
    }
}

// MARK: - TLS

/// Accepts any server certificate from this Mac itself.
///
/// Syncthing serves its GUI over HTTPS with a self-signed certificate. That is
/// safe to trust on the loopback interface only; every other host gets the
/// normal certificate checks.
final class LocalhostTLSDelegate: NSObject, URLSessionDelegate, Sendable {
    private static let loopbackHosts: Set<String> = ["localhost", "127.0.0.1", "::1"]

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              Self.loopbackHosts.contains(space.host),
              let trust = space.serverTrust
        else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}
