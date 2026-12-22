import Testing

struct SyncStatusTests {
    @Test func noFoldersIsIdle() {
        #expect(SyncStatus(folderStates: [:]) == .idle)
    }

    @Test(arguments: ["scanning", "syncing"])
    func activeFolderMakesBusy(state: String) {
        #expect(SyncStatus(folderStates: ["a": "idle", "b": state]) == .busy)
    }

    @Test func errorOutweighsActivity() {
        #expect(SyncStatus(folderStates: ["a": "syncing", "b": "error", "c": "idle"]) == .error)
    }

    @Test func unknownStatesCountAsIdle() {
        #expect(SyncStatus(folderStates: ["a": "sync-preparing", "b": "idle"]) == .idle)
    }

    @Test func serviceSummaryCoversAllCombinations() {
        #expect(ServiceSummary(daemonRunning: true, apiOnline: true).availability == .available)
        #expect(ServiceSummary(daemonRunning: true, apiOnline: false).availability == .partiallyAvailable)
        #expect(ServiceSummary(daemonRunning: false, apiOnline: true).availability == .partiallyAvailable)
        #expect(ServiceSummary(daemonRunning: false, apiOnline: false).availability == .unavailable)
    }
}
