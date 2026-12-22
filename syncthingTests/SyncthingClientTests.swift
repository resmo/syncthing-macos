import Foundation
import Testing

struct SyncthingClientTests {
    @Test func rejectsUnusableAddresses() {
        #expect(SyncthingClient(uri: "", apiKey: "k") == nil)
        #expect(SyncthingClient(uri: "localhost:8384", apiKey: "k") == nil)
        #expect(SyncthingClient(uri: "http://127.0.0.1:8384", apiKey: "k")?.baseURL.port == 8384)
    }

    @Test(arguments: [("true", "https://"), ("false", "http://"), ("TRUE", "https://")])
    func readsAddressAndKeyFromConfigFile(tls: String, scheme: String) throws {
        let file = try writeConfig("""
            <configuration version="51">
                <gui enabled="true" tls="\(tls)" sendBasicAuthPrompt="false">
                    <address>127.0.0.1:8384</address>
                    <apikey>secret-key</apikey>
                </gui>
            </configuration>
            """)
        let settings = try SyncthingClient.guiSettings(fromConfigFile: file)
        #expect(settings.uri == scheme + "127.0.0.1:8384")
        #expect(settings.apiKey == "secret-key")
    }

    @Test func missingConfigFileThrows() {
        let missing = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        #expect(throws: (any Error).self) { try SyncthingClient.guiSettings(fromConfigFile: missing) }
    }

    @Test func decodesStateChangedAndIgnoresOtherEventData() throws {
        let json = """
            [
              {"id": 7, "type": "StateChanged", "time": "2026-01-01T00:00:00Z",
               "data": {"folder": "abcd-1234", "from": "idle", "to": "syncing"}},
              {"id": 8, "type": "ConfigSaved", "data": {"version": 51, "folders": []}},
              {"id": 9, "type": "DevicePaused", "data": null}
            ]
            """
        let events = try JSONDecoder().decode([SyncthingClient.Event].self, from: Data(json.utf8))
        #expect(events.map(\.id) == [7, 8, 9])
        #expect(events[0].folder == "abcd-1234")
        #expect(events[0].newState == "syncing")
        #expect(events[1].newState == nil)
    }

    @Test func folderWithoutLabelIsNamedByID() {
        #expect(SyncthingClient.Folder(id: "abcd-1234", label: "", path: "~/Sync").displayName == "abcd-1234")
        #expect(SyncthingClient.Folder(id: "abcd-1234", label: "Photos", path: "~/Sync").displayName == "Photos")
    }

    private func writeConfig(_ xml: String) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appending(path: "config-\(UUID().uuidString).xml")
        try xml.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
