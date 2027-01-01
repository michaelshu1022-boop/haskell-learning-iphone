import SwiftUI
import UIKit
import XCTest
@testable import HaskellLearning

@MainActor
final class FontScaleAndAppearanceTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let name = "FontScaleAndAppearanceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return defaults
    }

    func testDefaultSystemSizeKeepsTheDesignedSizes() {
        let scale = ReaderFontScale.standard.applying(.large)
        XCTAssertEqual(scale, .standard)
        XCTAssertEqual(scale.bodyPointSize, 17)
        XCTAssertEqual(scale.codePointSize, 14.5)
        XCTAssertEqual(scale.readerPoints(38), 38)
    }

    func testBodyGrowsWithEverySystemStepAndTitlesStayAboveIt() {
        let categories: [UIContentSizeCategory] = [
            .extraSmall, .small, .medium, .large, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge,
            .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge,
            .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge,
        ]
        let scales = categories.map { ReaderFontScale.standard.applying($0) }
        for (smaller, larger) in zip(scales, scales.dropFirst()) {
            XCTAssertLessThan(smaller.scaleMultiplier, larger.scaleMultiplier)
            XCTAssertLessThanOrEqual(smaller.bodyPointSize, larger.bodyPointSize)
        }
        for preference in ReaderFontScale.allCases {
            for category in categories {
                let scale = preference.applying(category)
                XCTAssertGreaterThan(scale.readerPoints(38), scale.bodyPointSize)
                XCTAssertGreaterThan(scale.scaledPoints(28), scale.scaledPoints(17))
                XCTAssertLessThanOrEqual(scale.scaleMultiplier, 2.001)
            }
        }
    }

    func testRenderedSizesNeverShareACacheKey() {
        let keys = ReaderFontScale.allCases.flatMap { preference in
            [UIContentSizeCategory.small, .large, .accessibilityLarge].map { preference.applying($0).rawValue }
        }
        XCTAssertEqual(Set(keys).count, keys.count)
    }

    func testOnlyThePreferenceIsStored() throws {
        let scale = ReaderFontScale.large.applying(.accessibilityLarge)
        XCTAssertEqual(try JSONDecoder().decode(ReaderFontScale.self, from: JSONEncoder().encode(scale)), .large)

        let defaults = makeDefaults()
        let store = AppStateStore(defaults: defaults)
        store.readerFontScale = .comfortable
        store.flushPendingSaves()
        XCTAssertEqual(AppStateStore(defaults: defaults).readerFontScale, .comfortable)
    }

    func testAppearanceFollowsTheSystemUntilTheReaderPicksOne() {
        let defaults = makeDefaults()
        let store = AppStateStore(defaults: defaults)
        XCTAssertEqual(store.readerAppearance, .system)
        XCTAssertEqual(store.resolvedTheme, SystemAppearanceMonitor.shared.isDark ? .dark : .light)

        store.readerAppearance = .dark
        XCTAssertEqual(store.resolvedTheme, .dark)
        store.flushPendingSaves()
        XCTAssertEqual(AppStateStore(defaults: defaults).readerAppearance, .dark)

        store.readerAppearance = .system
        store.flushPendingSaves()
        XCTAssertEqual(AppStateStore(defaults: defaults).readerAppearance, .system)
    }

    func testLegacyAppearanceValuesKeepTheirMeaning() {
        XCTAssertEqual(ReaderAppearance.fromStored("paper"), .light)
        XCTAssertEqual(ReaderAppearance.fromStored("ink"), .dark)
        XCTAssertEqual(ReaderAppearance.fromStored("system"), .system)
    }
}
