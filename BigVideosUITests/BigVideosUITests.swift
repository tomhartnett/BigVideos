import XCTest

/// Taps through the app running on its sample library (see `UITestLaunch` in
/// the app), so these never touch the photo library or its system prompts.
///
/// These use XCTest rather than Swift Testing: with Swift Testing, the cleanup
/// after one test quit the app that the next test had just launched.
///
/// The sample library's videos that are 1 GB or larger and not in shared albums:
/// IMG_4821.MOV (7.8 GB), Graduation.mov (5.2 GB), IMG_3307.MOV (3.4 GB),
/// Beach Day.mp4 (2.1 GB) and IMG_5012.MOV (1.6 GB). Its shared-album videos are
/// Recital 2024.mov (4.4 GB) and Holiday Concert.mov (1.2 GB). The last-used
/// album is "Big Videos".
@MainActor
final class BigVideosUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(access: String = "authorized", arguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-UITestSampleLibrary", "-UITestAccess", access] + arguments
        app.launch()
    }

    // MARK: Searching

    func testSearchFindsLargeVideos() {
        launch()
        search()
        XCTAssertTrue(text("5 videos · 20.1 GB").exists)
        XCTAssertTrue(text("IMG_4821.MOV").exists)
        XCTAssertFalse(text("Recital 2024.mov").exists, "Shared-album videos are off by default")
    }

    func testIncludingSharedAlbumsMarksTheirVideos() {
        launch()
        toggle("Include Shared Albums")
        search()
        XCTAssertTrue(text("7 videos · 25.7 GB · 2 in shared albums").exists)
        XCTAssertTrue(text("Shared Album").exists)
    }

    func testDateRangeNarrowsTheResults() {
        launch()
        button(startingWith: "Date").tap()
        app.buttons["Last Year"].tap()
        goBack()
        XCTAssertTrue(app.buttons["Date, Last Year"].waitForExistence(timeout: 5))
        search()
        XCTAssertTrue(text("3 videos · 10.2 GB").exists)
    }

    func testSearchingByYear() {
        launch()
        button(startingWith: "Date").tap()
        app.buttons["By Year"].tap()
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        // Beach Day.mp4 is 700 days old: the oldest sample video that isn't in a
        // shared album, and never from the same year as the 10-day-old IMG_5012.MOV.
        let calendar = Calendar(identifier: .gregorian)
        let beachDay = calendar.date(byAdding: .day, value: -700, to: .now)!
        let year = String(calendar.component(.year, from: beachDay))
        wheel.adjust(toPickerWheelValue: year)
        XCTAssertTrue(text("Finds videos created in \(year). Only years with videos are shown.").waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
        goBack()
        XCTAssertTrue(app.buttons["Date, \(year)"].waitForExistence(timeout: 5))
        search()
        XCTAssertTrue(text("Beach Day.mp4").exists)
        XCTAssertFalse(text("IMG_5012.MOV").exists)
    }

    func testSavedYearWithNoVideosMovesToOneThatHasThem() {
        launch(arguments: savedYear(1999))
        app.buttons["Date, 1999"].tap()
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        // The newest sample video is 10 days old.
        let calendar = Calendar(identifier: .gregorian)
        let newest = calendar.date(byAdding: .day, value: -10, to: .now)!
        let year = String(calendar.component(.year, from: newest))
        XCTAssertEqual(wheel.value as? String, year)
        goBack()
        XCTAssertTrue(app.buttons["Date, \(year)"].waitForExistence(timeout: 5))
    }

    func testByYearWithNoVideos() {
        launch(arguments: ["-UITestNoVideos"])
        button(startingWith: "Date").tap()
        app.buttons["By Year"].tap()
        XCTAssertTrue(text("No videos found in your library.").waitForExistence(timeout: 5))
        XCTAssertFalse(app.pickerWheels.firstMatch.exists)
    }

    func testByYearWithNoVideosAllowed() {
        launch(access: "limited", arguments: ["-UITestNoVideos"])
        button(startingWith: "Date").tap()
        app.buttons["By Year"].tap()
        XCTAssertTrue(text("None of the items you\u{2019}ve allowed Big Videos to see are videos.").waitForExistence(timeout: 5))
        XCTAssertFalse(app.pickerWheels.firstMatch.exists)
    }

    // MARK: Albums

    func testAddingToTheLastAlbumThenSkippingIt() {
        launch()
        search()
        app.buttons["Add All to Album"].tap()
        // The sheet starts with the last-used album.
        let add = app.buttons["Add 5 Videos to \u{201C}Big Videos\u{201D}"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        dismissAlert("Added to \u{201C}Big Videos\u{201D}")

        goBack()
        // Skip Videos switched on and follows the album just used.
        XCTAssertEqual(app.switches["Skip Videos Already in an Album"].value as? String, "1")
        search(expectingResults: false)
        XCTAssertTrue(text("No Matching Videos").waitForExistence(timeout: 10))
    }

    func testCreatingANewAlbum() {
        launch()
        search()
        app.buttons["Select"].tap()
        text("IMG_3307.MOV").tap()
        app.toolbars.buttons["Add to Album"].tap()
        XCTAssertTrue(app.navigationBars["Add 1 Video"].waitForExistence(timeout: 5))

        // The album row in the sheet, not the Back button behind it.
        button(startingWith: "Big Videos,").tap()
        XCTAssertTrue(app.navigationBars["Choose Album"].waitForExistence(timeout: 5))
        XCTAssertTrue(text("Shared albums aren't listed because apps can't add videos to them. To add videos to a shared album, use the Photos app.").exists)
        app.buttons["New Album\u{2026}"].tap()

        let name = app.textFields["Album Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "Soccer")
        app.buttons["Create Album and Add 1 Video"].tap()
        dismissAlert("Added to \u{201C}Soccer\u{201D}")
    }

    // MARK: Selecting and deleting

    func testDeletingSelectedVideos() {
        launch()
        search()
        app.buttons["Select"].tap()
        text("IMG_4821.MOV").tap()
        text("Beach Day.mp4").tap()
        XCTAssertTrue(text("2 of 5 videos selected · 9.9 GB").exists)

        app.toolbars.buttons["Delete"].tap()
        XCTAssertTrue(text("3 videos · 10.2 GB").waitForExistence(timeout: 5))
        XCTAssertFalse(text("IMG_4821.MOV").exists)
    }

    func testSelectAllLeavesOutSharedAlbumVideos() {
        launch()
        toggle("Include Shared Albums")
        search()
        app.buttons["Select"].tap()
        app.buttons["Select All"].tap()
        XCTAssertTrue(text("5 of 7 videos selected · 20.1 GB").exists)
        XCTAssertTrue(app.buttons["Deselect All"].exists)
    }

    // MARK: Video details

    func testVideoDetails() {
        launch()
        search()
        text("IMG_4821.MOV").tap()
        XCTAssertTrue(app.navigationBars["7.8 GB"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollTo(app.buttons["Delete Video"]).isEnabled)
        XCTAssertTrue(app.buttons["Add to Album\u{2026}"].isEnabled)
    }

    func testSharedAlbumVideosCantBeChanged() {
        launch()
        toggle("Include Shared Albums")
        search()
        text("Recital 2024.mov").tap()
        XCTAssertTrue(app.navigationBars["4.4 GB"].waitForExistence(timeout: 5))
        XCTAssertFalse(scrollTo(app.buttons["Delete Video"]).isEnabled)
        XCTAssertFalse(app.buttons["Add to Album\u{2026}"].isEnabled)
    }

    // MARK: Photo access

    func testAllowingAccessShowsTheSearchScreen() {
        launch(access: "notDetermined")
        XCTAssertTrue(text("Allow Photo Access").waitForExistence(timeout: 5))
        app.buttons["Allow Photo Library Access"].tap()
        XCTAssertTrue(app.buttons["Search"].waitForExistence(timeout: 5))
    }

    func testDeniedAccessOffersSettings() {
        launch(access: "denied")
        XCTAssertTrue(text("Photo Access Is Off").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Open Settings"].exists)
    }

    func testRestrictedAccessHasNoButton() {
        launch(access: "restricted")
        XCTAssertTrue(text("Photo Access Is Restricted").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Open Settings"].exists)
    }

    func testLimitedAccessShowsTheBanner() {
        launch(access: "limited")
        XCTAssertTrue(app.buttons["Select More Videos"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Allow Full Access in Settings"].exists)
    }

    func testLimitedAccessExplainsMissingYears() {
        launch(access: "limited")
        button(startingWith: "Date").tap()
        app.buttons["By Year"].tap()
        let explanation = app.staticTexts.matching(NSPredicate(
            format: "label ENDSWITH %@", "Only years with videos you\u{2019}ve allowed Big Videos to see are shown."
        )).firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    // MARK: Helpers

    /// Launch arguments that stand in for saved settings with By Year chosen.
    /// Settings are saved as JSON data, which launch arguments write in hex.
    private func savedYear(_ year: Int) -> [String] {
        let json = #"{"dateRange": "By Year", "year": \#(year)}"#
        let hex = json.utf8.map { String(format: "%02x", $0) }.joined()
        return ["-searchCriteria", "<\(hex)>"]
    }

    private func text(_ label: String) -> XCUIElement {
        app.staticTexts[label].firstMatch
    }

    private func button(startingWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// Runs a search and waits for the results screen.
    private func search(expectingResults: Bool = true) {
        let button = app.buttons["Search"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(app.navigationBars["Results"].waitForExistence(timeout: 10))
        if expectingResults {
            XCTAssertTrue(app.buttons["Select"].waitForExistence(timeout: 5))
        }
    }

    private func goBack() {
        app.navigationBars.buttons["BackButton"].tap()
    }

    /// Scrolls down until the element is on screen; lists only expose visible rows.
    @discardableResult
    private func scrollTo(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(element.exists)
        return element
    }

    /// Flips a switch in a form. Tapping the row's center can land on its label,
    /// which doesn't toggle it, so this taps the switch control itself.
    private func toggle(_ label: String) {
        let row = app.switches[label]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let control = row.switches.firstMatch
        (control.exists ? control : row).tap()
        XCTAssertEqual(row.value as? String, "1")
    }

    private func dismissAlert(_ title: String) {
        let alert = app.alerts[title]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Done"].tap()
    }
}
