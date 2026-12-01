//
//  FeatureIntroTests.swift
//  BeautyCRMTests
//
//  Знайомство з функціями: показ один раз, «Показати підказки знову», вимкнення для UI-тестів, тексти в 5 мовах.
//

import XCTest
@testable import BeautyCRM

final class FeatureIntroTests: XCTestCase {

    private let suite = "FeatureIntroTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
    }


    func testEachIntroShownOnceAndIndependently() {
        for intro in FeatureIntro.allCases {
            XCTAssertTrue(FeatureIntroStore.shouldShow(intro, defaults: defaults), "\(intro)")
        }

        FeatureIntroStore.markSeen(.calendar, defaults: defaults)

        XCTAssertFalse(FeatureIntroStore.shouldShow(.calendar, defaults: defaults))
        XCTAssertTrue(FeatureIntroStore.shouldShow(.analytics, defaults: defaults), "Інші вікна не зачеплено")
    }

    func testShowTipsAgainResetsEverything() {
        FeatureIntroStore.markAllSeen(defaults: defaults)
        XCTAssertTrue(FeatureIntro.allCases.allSatisfy { !FeatureIntroStore.shouldShow($0, defaults: defaults) })

        FeatureIntroStore.resetAll(defaults: defaults)

        XCTAssertTrue(FeatureIntro.allCases.allSatisfy { FeatureIntroStore.shouldShow($0, defaults: defaults) })
    }

    func testSkipFlagHidesIntrosForUITests() {
        defaults.set(true, forKey: FeatureIntroStore.skipKey)

        XCTAssertFalse(FeatureIntroStore.shouldShow(.postpone, defaults: defaults))
        XCTAssertFalse(FeatureIntroStore.hasSeen(.postpone, defaults: defaults), "Прапорець не позначає вікно як побачене")
    }

    func testEveryIntroHasTwoOrThreePointsWithUniqueKeys() {
        let keys = FeatureIntro.allCases.flatMap { [$0.titleKey, $0.subtitleKey] + $0.points.map(\.key) }
        XCTAssertEqual(Set(keys).count, keys.count)

        for intro in FeatureIntro.allCases {
            XCTAssertTrue((2...3).contains(intro.points.count), "\(intro): \(intro.points.count) пунктів")
        }
    }

    func testTextsInAllLanguages() {
        let keys = FeatureIntro.allCases.flatMap { [$0.titleKey, $0.subtitleKey] + $0.points.map(\.key) }
            + ["intro.gotIt", "settings.showTipsAgain", "settings.showTipsAgain.done"]

        for language in SupportedLanguage.all.map(\.code) {
            let path = Bundle.main.path(forResource: language, ofType: "lproj")
            let bundle = path.flatMap(Bundle.init(path:))
            XCTAssertNotNil(bundle, language)
            for key in keys {
                let text = bundle?.localizedString(forKey: key, value: nil, table: "Localizable")
                XCTAssertNotEqual(text, key, "\(language): \(key)")
            }
        }
    }
}
