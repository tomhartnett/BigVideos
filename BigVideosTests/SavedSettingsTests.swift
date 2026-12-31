import Foundation
import Testing
@testable import BigVideos

/// Saving and loading the search settings, including settings saved by older
/// versions of the app. Each test uses its own settings store, never the app's.
final class SavedSettingsTests {
    private let suiteName = "BigVideosTests.\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }

    /// Stores raw JSON as if an older version of the app had saved it.
    private func store(_ json: String) {
        defaults.set(Data(json.utf8), forKey: "searchCriteria")
    }

    @Test func nothingSavedGivesTheDefaults() {
        #expect(SearchCriteria.loadSaved(from: defaults) == SearchCriteria())
    }

    @Test func savedSettingsComeBack() {
        var criteria = SearchCriteria()
        criteria.minimumSize = 500
        criteria.minimumUnit = .megabytes
        criteria.usesMaximumSize = true
        criteria.maximumSize = 8
        criteria.dateRange = .year
        criteria.year = 2019
        criteria.skipsAlbum = true
        criteria.excludedAlbum = AlbumInfo(id: "big", title: "Big Videos", assetCount: 3)
        criteria.includesSharedAlbums = true
        criteria.save(to: defaults)

        let loaded = SearchCriteria.loadSaved(from: defaults)
        #expect(loaded == criteria)
        #expect(loaded.excludedAlbum?.title == "Big Videos")
    }

    @Test func unreadableDataGivesTheDefaults() {
        defaults.set(Data("not json".utf8), forKey: "searchCriteria")
        #expect(SearchCriteria.loadSaved(from: defaults) == SearchCriteria())
    }

    @Test func missingSettingsKeepTheirDefaults() {
        store(#"{"minimumSize": 2, "minimumUnit": "GB"}"#)
        let loaded = SearchCriteria.loadSaved(from: defaults)
        #expect(loaded.minimumSize == 2)
        #expect(loaded.dateRange == .anyDate)
        #expect(!loaded.includesSharedAlbums)
    }

    @Test func oneBadValueDoesntLoseTheOthers() {
        store(#"{"minimumSize": 3, "minimumUnit": "TB", "includesSharedAlbums": true}"#)
        let loaded = SearchCriteria.loadSaved(from: defaults)
        #expect(loaded.minimumSize == 3)
        #expect(loaded.minimumUnit == .gigabytes)
        #expect(loaded.includesSharedAlbums)
    }

    @Test func oldDateSettingsAreIgnored() {
        // Before the date presets, the date filter was "older than" or "newer than".
        store(#"{"minimumSize": 2, "dateComparison": "Older Than", "dateAmount": 1, "dateUnit": "Years"}"#)
        let loaded = SearchCriteria.loadSaved(from: defaults)
        #expect(loaded.minimumSize == 2)
        #expect(loaded.dateRange == .anyDate)
    }

    @Test func oldCustomDatesBecomeAnyDate() {
        // Before By Year, there was a Custom range such as "the last 2 years".
        store(#"{"minimumSize": 2, "dateRange": "Custom", "customAmount": 2, "customUnit": "Years"}"#)
        let loaded = SearchCriteria.loadSaved(from: defaults)
        #expect(loaded.minimumSize == 2)
        #expect(loaded.dateRange == .anyDate)
    }

    @Test func albumSavedBeforeTheSkipSwitchTurnsItOn() {
        // Before the switch, choosing an album was what turned skipping on.
        store(#"{"excludedAlbum": {"id": "big", "title": "Big Videos", "assetCount": 3}}"#)
        let loaded = SearchCriteria.loadSaved(from: defaults)
        #expect(loaded.skipsAlbum)
        #expect(loaded.albumToSkip?.id == "big")
    }

    @Test func switchSavedOffStaysOff() {
        store(#"{"skipsAlbum": false, "excludedAlbum": {"id": "big", "title": "Big Videos", "assetCount": 3}}"#)
        let loaded = SearchCriteria.loadSaved(from: defaults)
        #expect(!loaded.skipsAlbum)
        #expect(loaded.excludedAlbum?.id == "big")
    }
}
