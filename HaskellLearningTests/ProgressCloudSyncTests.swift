import XCTest
@testable import HaskellLearning

@MainActor
final class ProgressCloudSyncTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "icloud-sync-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testUnavailableCloudLeavesLocalProgressUntouched() throws {
        let quiz = ["ch1-q1": 2]
        let encoded = try JSONEncoder().encode(quiz)
        defaults.set(encoded, forKey: "haskell.quizAnswers")
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: "haskell.quizAnswers", at: 50)

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: false)
        let report = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)

        XCTAssertTrue(report.skippedBecauseUnavailable)
        XCTAssertEqual(defaults.data(forKey: "haskell.quizAnswers"), encoded)
        XCTAssertTrue(report.localKeysChanged.isEmpty)
        XCTAssertTrue(report.keysPushed.isEmpty)
    }

    func testEmptyCloudDoesNotWipeLocalLegacyKeys() throws {
        let completed = [1, 2, 3]
        let encoded = try JSONEncoder().encode(completed)
        defaults.set(encoded, forKey: "haskell.completedChapterIds")
        // No stamp → legacy local value must survive empty cloud.

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        let report = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)

        XCTAssertEqual(
            try JSONDecoder().decode([Int].self, from: try XCTUnwrap(defaults.data(forKey: "haskell.completedChapterIds"))),
            completed
        )
        XCTAssertTrue(report.keysPushed.contains("haskell.completedChapterIds"))
        XCTAssertFalse(report.localKeysChanged.contains("haskell.completedChapterIds"))
    }

    func testNewerCloudDictionaryEntryWinsPerRecord() throws {
        let localQuiz = ["a": 0, "b": 1]
        defaults.set(try JSONEncoder().encode(localQuiz), forKey: "haskell.quizAnswers")
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: "haskell.quizAnswers", at: 10)

        let cloudEntries: [String: ProgressCloudEntry] = [
            "a": ProgressCloudEntry(updatedAt: 20, json: try JSONEncoder().encode(3)),
            "c": ProgressCloudEntry(updatedAt: 20, json: try JSONEncoder().encode(1)),
        ]
        let envelope = ProgressCloudEnvelope(
            kind: .answer,
            updatedAt: 20,
            payload: .dictionaryEntries(cloudEntries)
        )
        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(envelope),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: "haskell.quizAnswers")
        )

        _ = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)

        let merged = try JSONDecoder().decode(
            [String: Int].self,
            from: try XCTUnwrap(defaults.data(forKey: "haskell.quizAnswers"))
        )
        XCTAssertEqual(merged["a"], 3, "newer cloud answer wins")
        XCTAssertEqual(merged["b"], 1, "local-only record kept")
        XCTAssertEqual(merged["c"], 1, "cloud-only record added")
    }

    func testNewerLocalWholeValueWinsOverOlderCloud() throws {
        defaults.set("large", forKey: "haskell.readerFontScale")
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: "haskell.readerFontScale", at: 100)

        let cloudEnvelope = ProgressCloudEnvelope(
            kind: .preference,
            updatedAt: 40,
            payload: .string("compact")
        )
        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(cloudEnvelope),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: "haskell.readerFontScale")
        )

        let report = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)
        XCTAssertEqual(defaults.string(forKey: "haskell.readerFontScale"), "large")
        XCTAssertTrue(report.keysPushed.contains("haskell.readerFontScale"))
    }

    func testSyncDoesNotRewriteLearningChapter() async throws {
        let store = AppStateStore(defaults: defaults)
        store.course.selectChapter(5, dateKey: "2027-01-01")
        store.activeChapterId = 8
        store.quizAnswers = ["q": 1]
        store.flushPendingSaves()

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        // Poison cloud with chapter-like keys that must be ignored by catalog exclusion.
        let fakeChapter = ProgressCloudEnvelope(kind: .preference, updatedAt: 999, payload: .int(99))
        cloud.setData(
            try JSONEncoder().encode(fakeChapter),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: "haskell.dailyChapterId")
        )

        let coordinator = ProgressCloudSyncCoordinator(cloud: cloud)
        let beforeCourse = store.course.chapterId
        let beforeActive = store.activeChapterId
        _ = store.syncProgressWithiCloud(coordinator: coordinator)

        XCTAssertEqual(store.course.chapterId, beforeCourse)
        XCTAssertEqual(store.activeChapterId, beforeActive)
        XCTAssertEqual(defaults.integer(forKey: "haskell.dailyChapterId"), 5)
        XCTAssertNotEqual(defaults.integer(forKey: "haskell.dailyChapterId"), 99)
    }

    func testExcludedKeysAreNotInCatalog() {
        for key in ProgressCloudSyncCatalog.excludedLocalKeys {
            XCTAssertFalse(ProgressCloudSyncCatalog.syncableLocalKeys.contains(key), key)
        }
    }
}
