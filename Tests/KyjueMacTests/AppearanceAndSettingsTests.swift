import XCTest
import SwiftUI
@testable import Kyjue

@MainActor
final class AppearanceAndSettingsTests: XCTestCase {

    // MARK: - Colors

    func testHexTextAcceptsWithOrWithoutHashAndIgnoresCase() {
        let expected = RGBColor(hex: 0xFFF7EE)
        XCTAssertEqual(RGBColor(hexText: "#FFF7EE"), expected)
        XCTAssertEqual(RGBColor(hexText: "fff7ee"), expected)
        XCTAssertEqual(RGBColor(hexText: "  #fff7ee  "), expected)
    }

    func testHexTextRejectsMalformedValues() {
        for bad in ["", "#FFF", "GG0000", "#1234567", "rgb(1,2,3)", "##000000"] {
            XCTAssertNil(RGBColor(hexText: bad), "\(bad.debugDescription) should be rejected")
        }
    }

    func testHexStringRoundTripsEveryChannelValue() {
        for value: UInt32 in [0x000000, 0xFFFFFF, 0x0B1B33, 0xD9702A, 0x4C8DFF] {
            let color = RGBColor(hex: value)
            XCTAssertEqual(RGBColor(hexText: color.hexString), color, "Round trip failed for \(value)")
        }
    }

    func testComponentAccessorsReadAndClampWrites() {
        var color = RGBColor(red: 0.2, green: 0.4, blue: 0.6)
        XCTAssertEqual(color.component(0), 0.2, accuracy: 0.0001)
        XCTAssertEqual(color.component(2), 0.6, accuracy: 0.0001)
        color.setComponent(1, to: 2.0)
        XCTAssertEqual(color.green, 1.0, "Values above 1 are clamped to 1.")
        color.setComponent(0, to: -1)
        XCTAssertEqual(color.red, 0.0, "Values below 0 are clamped to 0.")
    }

    // MARK: - Board width

    func testBoardWidthStylesOrderFromNarrowestToWidest() {
        XCTAssertLessThan(BoardWidthStyle.fit.minColumnWidth, BoardWidthStyle.comfortable.minColumnWidth)
        XCTAssertLessThan(BoardWidthStyle.comfortable.minColumnWidth, BoardWidthStyle.wide.minColumnWidth)
    }

    func testEveryBoardWidthStyleHasATitleAndDescription() {
        for style in BoardWidthStyle.allCases {
            XCTAssertFalse(style.title.isEmpty)
            XCTAssertFalse(style.detail.isEmpty)
        }
    }

    func testBoardWidthStyleRawValuesAreStableForSavedSettings() {
        XCTAssertEqual(BoardWidthStyle(rawValue: "fit"), .fit)
        XCTAssertEqual(BoardWidthStyle(rawValue: "comfortable"), .comfortable)
        XCTAssertEqual(BoardWidthStyle(rawValue: "wide"), .wide)
        XCTAssertNil(BoardWidthStyle(rawValue: "unknown"))
    }

    func testGridWidthIsTitleColumnPlusEveryColumn() {
        XCTAssertEqual(BoardLayout.gridWidth(columnWidth: 200, columnCount: 5), 220 + 1000)
    }

    // MARK: - Settings backup content

    func testCaptureCopiesOnlySettingsThatAreSet() {
        let defaults = TestSupport.makeDefaults()
        defaults.set("wide", forKey: KyjueSettingsKey.boardWidthStyle)
        defaults.set(true, forKey: KyjueSettingsKey.rememberMe)
        let captured = AppSettingsBackup.capture(from: defaults)
        XCTAssertEqual(captured.strings[KyjueSettingsKey.boardWidthStyle], "wide")
        XCTAssertEqual(captured.flags[KyjueSettingsKey.rememberMe], true)
        XCTAssertNil(captured.strings[KyjueSettingsKey.timelineScale], "Unset keys are left out.")
        XCTAssertNil(captured.appearance)
    }

    func testCaptureNeverIncludesTheSignedInSession() {
        XCTAssertFalse(AppSettingsBackup.stringKeys.contains("kyjue.currentUser"))
        XCTAssertTrue(AppSettingsBackup.stringKeys.contains(KyjueSettingsKey.boardWidthStyle), "Board width is a saved setting, so it must be backed up.")
    }

    func testRestoreWritesEverySettingPresentInTheBackup() {
        let defaults = TestSupport.makeDefaults()
        var backup = SettingsBackup()
        backup.strings[KyjueSettingsKey.swimlaneGrouping] = "priority"
        backup.strings[KyjueSettingsKey.boardTitle] = "Release board"
        backup.flags[KyjueSettingsKey.rememberMe] = false
        AppSettingsBackup.restore(backup, into: defaults)
        XCTAssertEqual(defaults.string(forKey: KyjueSettingsKey.swimlaneGrouping), "priority")
        XCTAssertEqual(defaults.string(forKey: KyjueSettingsKey.boardTitle), "Release board")
        XCTAssertEqual(defaults.object(forKey: KyjueSettingsKey.rememberMe) as? Bool, false)
    }

    func testRestoreLeavesKeysAloneWhenTheBackupDoesNotMentionThem() {
        let defaults = TestSupport.makeDefaults()
        defaults.set("kept", forKey: KyjueSettingsKey.boardTitle)
        AppSettingsBackup.restore(SettingsBackup(), into: defaults)
        XCTAssertEqual(defaults.string(forKey: KyjueSettingsKey.boardTitle), "kept")
    }

    func testRestoreMapsSelectedProjectThroughTheRemapClosure() {
        let defaults = TestSupport.makeDefaults()
        var backup = SettingsBackup()
        backup.strings[KyjueSettingsKey.selectedProjectID] = "old-id"
        AppSettingsBackup.restore(backup, into: defaults) { _ in "new-id" }
        XCTAssertEqual(defaults.string(forKey: KyjueSettingsKey.selectedProjectID), "new-id")
        AppSettingsBackup.restore(backup, into: defaults) { _ in nil }
        XCTAssertEqual(defaults.string(forKey: KyjueSettingsKey.selectedProjectID), "", "An unknown project clears the selection.")
    }

    func testRestoreWritesAppearanceDataBack() {
        let defaults = TestSupport.makeDefaults()
        let payload = Data("appearance-json".utf8)
        var backup = SettingsBackup()
        backup.appearance = payload
        AppSettingsBackup.restore(backup, into: defaults)
        XCTAssertEqual(defaults.data(forKey: KyjueSettingsKey.appearance), payload)
    }

    func testSettingsBackupSurvivesAJSONRoundTrip() throws {
        var original = SettingsBackup()
        original.strings = [KyjueSettingsKey.boardWidthStyle: "comfortable"]
        original.flags = [KyjueSettingsKey.rememberMe: true]
        original.appearance = Data([1, 2, 3])
        let data = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(SettingsBackup.self, from: data), original)
    }

    // MARK: - Appearance store

    func testReloadingAppearanceAppliesStartsInDarkModeAndSizeClamp() {
        let store = AppearanceStore.shared
        store.sizeScale = 1.0
        store.reloadFromDefaults()
        XCTAssertEqual(store.mode, .dark, "The app starts in dark mode by default.")
        XCTAssertTrue(store.startsInDarkMode)
        XCTAssertGreaterThanOrEqual(store.sizeScale, 0.8)
        XCTAssertLessThanOrEqual(store.sizeScale, 1.4)
    }

    func testEveryColorModeHasAFullDefaultPalette() {
        for mode in AppearanceMode.allCases {
            let palette = AppearanceStore.defaultPalettes[mode]
            XCTAssertNotNil(palette, "\(mode) needs a default palette")
        }
    }

    func testLightModeIsTheSoftOrangeAgreedWithTheUser() {
        let light = AppearanceStore.defaultPalettes[.light]
        XCTAssertEqual(light?.background, RGBColor(hex: 0xFFF7EE))
        XCTAssertEqual(light?.accent, RGBColor(hex: 0xD9702A))
    }

    func testDarkModeIsBlueAgreedWithTheUser() {
        let dark = AppearanceStore.defaultPalettes[.dark]
        XCTAssertEqual(dark?.background, RGBColor(hex: 0x0B1B33))
        XCTAssertEqual(dark?.accent, RGBColor(hex: 0x4C8DFF))
    }

    func testAppearanceModeAndFontFamilyRawValuesAreStableForSavedSettings() {
        XCTAssertEqual(AppearanceMode.allCases.map(\.rawValue), ["light", "dark", "highContrast"])
        XCTAssertEqual(FontFamily.allCases.map(\.rawValue), ["system", "rounded", "serif", "monospaced"])
    }
}
