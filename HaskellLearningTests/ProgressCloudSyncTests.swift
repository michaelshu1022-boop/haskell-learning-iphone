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

    func testLocalBookmarkDeletionBeatsOlderCloudPresence() throws {
        let key = "haskell.bookmarkedChapterIds"
        defaults.set(try JSONEncoder().encode([1, 2]), forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 10)

        // Simulate prior cloud presence of both ids.
        let cloudMemberships: [String: ProgressCloudMembership] = [
            "1": .present(at: 5),
            "2": .present(at: 5),
        ]
        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(
                ProgressCloudEnvelope(
                    kind: .preference,
                    updatedAt: 5,
                    payload: .identifierSet(cloudMemberships)
                )
            ),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: key)
        )

        // Local un-bookmark 2 at write time (tombstone required).
        let newEncoded = try JSONEncoder().encode([1])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: defaults,
            localKey: key,
            newEncoded: newEncoded,
            at: 20
        )
        defaults.set(newEncoded, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 20)

        _ = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)

        let remaining = try JSONDecoder().decode(
            [Int].self,
            from: try XCTUnwrap(defaults.data(forKey: key))
        )
        XCTAssertEqual(remaining, [1])
        XCTAssertFalse(remaining.contains(2), "deleted bookmark must not resurrect from older cloud")
    }

    func testLocalHighlightDeletionBeatsOlderCloudPresence() throws {
        let key = "haskell.savedHighlightKeys"
        defaults.set(try JSONEncoder().encode(["h1", "h2"]), forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 10)

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(
                ProgressCloudEnvelope(
                    kind: .completion,
                    updatedAt: 8,
                    payload: .identifierSet([
                        "h1": .present(at: 8),
                        "h2": .present(at: 8),
                    ])
                )
            ),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: key)
        )

        let newEncoded = try JSONEncoder().encode(["h1"])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: defaults,
            localKey: key,
            newEncoded: newEncoded,
            at: 30
        )
        defaults.set(newEncoded, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 30)

        _ = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)
        let remaining = try JSONDecoder().decode(
            [String].self,
            from: try XCTUnwrap(defaults.data(forKey: key))
        )
        XCTAssertEqual(remaining, ["h1"])
    }

    func testUnmasteredRemovalBeatsOlderCloudPresence() throws {
        let key = "haskell.unmasteredCheckpointIds"
        defaults.set(try JSONEncoder().encode(["q1", "q2"]), forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 10)

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(
                ProgressCloudEnvelope(
                    kind: .completion,
                    updatedAt: 9,
                    payload: .identifierSet([
                        "q1": .present(at: 9),
                        "q2": .present(at: 9),
                    ])
                )
            ),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: key)
        )

        let newEncoded = try JSONEncoder().encode(["q1"])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: defaults,
            localKey: key,
            newEncoded: newEncoded,
            at: 40
        )
        defaults.set(newEncoded, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 40)

        _ = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)
        let remaining = try JSONDecoder().decode(
            [String].self,
            from: try XCTUnwrap(defaults.data(forKey: key))
        )
        XCTAssertEqual(remaining, ["q1"])
    }

    func testNewerCloudReaddBeatsOlderLocalTombstone() throws {
        let key = "haskell.bookmarkedHackageIds"
        defaults.set(try JSONEncoder().encode(["pkg.a"]), forKey: key)
        ProgressCloudTombstoneStore.noteMembershipChanges(
            defaults: defaults,
            localKey: key,
            removedIds: ["pkg.b"],
            addedIds: [],
            at: 10
        )
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 10)

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(
                ProgressCloudEnvelope(
                    kind: .preference,
                    updatedAt: 50,
                    payload: .identifierSet([
                        "pkg.a": .present(at: 5),
                        "pkg.b": .present(at: 50),
                    ])
                )
            ),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: key)
        )

        _ = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)
        let remaining = try JSONDecoder().decode(
            [String].self,
            from: try XCTUnwrap(defaults.data(forKey: key))
        )
        XCTAssertEqual(Set(remaining), Set(["pkg.a", "pkg.b"]))
    }

    func testDictionaryDeletionBeatsOlderCloudValue() throws {
        let key = "haskell.quizAnswers"
        defaults.set(try JSONEncoder().encode(["a": 1, "b": 2]), forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 10)

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(
                ProgressCloudEnvelope(
                    kind: .answer,
                    updatedAt: 8,
                    payload: .dictionaryEntries([
                        "a": ProgressCloudEntry(updatedAt: 8, json: try JSONEncoder().encode(1)),
                        "b": ProgressCloudEntry(updatedAt: 8, json: try JSONEncoder().encode(2)),
                    ])
                )
            ),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: key)
        )

        let newEncoded = try JSONEncoder().encode(["a": 1])
        ProgressCloudTombstoneStore.noteDictionaryWrite(
            defaults: defaults,
            localKey: key,
            newEncoded: newEncoded,
            at: 25
        )
        defaults.set(newEncoded, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 25)

        _ = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)
        let merged = try JSONDecoder().decode(
            [String: Int].self,
            from: try XCTUnwrap(defaults.data(forKey: key))
        )
        XCTAssertEqual(merged, ["a": 1])
        XCTAssertNil(merged["b"])
    }

    func testSuppressedCloudApplyDoesNotRestoreAfterReset() throws {
        ProgressCloudSyncEngine.suppressCloudApply = true
        defer { ProgressCloudSyncEngine.suppressCloudApply = false }

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(
                ProgressCloudEnvelope(
                    kind: .completion,
                    updatedAt: 99,
                    payload: .identifierSet(["1": .present(at: 99), "2": .present(at: 99)])
                )
            ),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: "haskell.completedChapterIds")
        )

        let report = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)
        XCTAssertTrue(report.skippedBecauseSuppressed)
        XCTAssertNil(defaults.data(forKey: "haskell.completedChapterIds"))
    }

    func testStoreRemoveBookmarkLeavesTombstoneThroughFlush() async throws {
        let store = AppStateStore(defaults: defaults)
        store.bookmarkedChapterIds = [3, 4]
        store.flushPendingSaves()

        store.bookmarkedChapterIds = [3]
        store.flushPendingSaves()

        let tombstones = ProgressCloudTombstoneStore.load(
            defaults: defaults,
            localKey: "haskell.bookmarkedChapterIds"
        )
        XCTAssertNotNil(tombstones["4"])

        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)
        cloud.setData(
            try JSONEncoder().encode(
                ProgressCloudEnvelope(
                    kind: .preference,
                    updatedAt: 1,
                    payload: .identifierSet([
                        "3": .present(at: 1),
                        "4": .present(at: 1),
                    ])
                )
            ),
            forKey: ProgressCloudSyncCatalog.cloudKey(for: "haskell.bookmarkedChapterIds")
        )

        let coordinator = ProgressCloudSyncCoordinator(cloud: cloud)
        _ = store.syncProgressWithiCloud(coordinator: coordinator)
        XCTAssertEqual(store.bookmarkedChapterIds, [3])
    }

    func testUnrelatedLocalAddDoesNotRefreshOtherPresenceTimes() throws {
        let key = "haskell.bookmarkedChapterIds"
        defaults.set(try JSONEncoder().encode([1, 2]), forKey: key)
        ProgressCloudTombstoneStore.savePresence(
            ["1": 5, "2": 5],
            defaults: defaults,
            localKey: key
        )
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 5)

        let newEncoded = try JSONEncoder().encode([1, 2, 3])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: defaults,
            localKey: key,
            newEncoded: newEncoded,
            at: 30
        )
        defaults.set(newEncoded, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: 30)

        let presence = ProgressCloudTombstoneStore.loadPresence(defaults: defaults, localKey: key)
        XCTAssertEqual(presence["1"], 5)
        XCTAssertEqual(presence["2"], 5)
        XCTAssertEqual(presence["3"], 30)
    }

    func testRemoteUnrelatedAddDoesNotResurrectDeletedBookmark() throws {
        let key = "haskell.bookmarkedChapterIds"
        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)

        // Device A: had [1,2], deletes 2, syncs first.
        let deviceAName = "icloud-a-\(UUID().uuidString)"
        let deviceA = try XCTUnwrap(UserDefaults(suiteName: deviceAName))
        defer { deviceA.removePersistentDomain(forName: deviceAName) }
        deviceA.set(try JSONEncoder().encode([1, 2]), forKey: key)
        ProgressCloudTombstoneStore.savePresence(["1": 5, "2": 5], defaults: deviceA, localKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceA, localKey: key, at: 5)
        let aDeleted = try JSONEncoder().encode([1])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: deviceA,
            localKey: key,
            newEncoded: aDeleted,
            at: 20
        )
        deviceA.set(aDeleted, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceA, localKey: key, at: 20)
        _ = ProgressCloudSyncEngine.sync(defaults: deviceA, cloud: cloud)

        // Device B: still has [1,2], adds 3 before pulling A's deletion.
        let deviceBName = "icloud-b-\(UUID().uuidString)"
        let deviceB = try XCTUnwrap(UserDefaults(suiteName: deviceBName))
        defer { deviceB.removePersistentDomain(forName: deviceBName) }
        deviceB.set(try JSONEncoder().encode([1, 2]), forKey: key)
        ProgressCloudTombstoneStore.savePresence(["1": 5, "2": 5], defaults: deviceB, localKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceB, localKey: key, at: 5)
        let bAdded = try JSONEncoder().encode([1, 2, 3])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: deviceB,
            localKey: key,
            newEncoded: bAdded,
            at: 30
        )
        deviceB.set(bAdded, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceB, localKey: key, at: 30)
        XCTAssertEqual(
            ProgressCloudTombstoneStore.loadPresence(defaults: deviceB, localKey: key)["2"],
            5,
            "unrelated add must not refresh bookmark 2's presence time"
        )

        _ = ProgressCloudSyncEngine.sync(defaults: deviceB, cloud: cloud)
        let bRemaining = try JSONDecoder().decode(
            [Int].self,
            from: try XCTUnwrap(deviceB.data(forKey: key))
        )
        XCTAssertEqual(Set(bRemaining), Set([1, 3]))
        XCTAssertFalse(bRemaining.contains(2))

        // Device A pulls B's new bookmark 3; 2 stays deleted.
        _ = ProgressCloudSyncEngine.sync(defaults: deviceA, cloud: cloud)
        let aRemaining = try JSONDecoder().decode(
            [Int].self,
            from: try XCTUnwrap(deviceA.data(forKey: key))
        )
        XCTAssertEqual(Set(aRemaining), Set([1, 3]))
        XCTAssertFalse(aRemaining.contains(2))
    }

    func testRemoteUnrelatedAddDoesNotResurrectDeletedHighlight() throws {
        let key = "haskell.savedHighlightKeys"
        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)

        let deviceAName = "icloud-ha-\(UUID().uuidString)"
        let deviceA = try XCTUnwrap(UserDefaults(suiteName: deviceAName))
        defer { deviceA.removePersistentDomain(forName: deviceAName) }
        deviceA.set(try JSONEncoder().encode(["h1", "h2"]), forKey: key)
        ProgressCloudTombstoneStore.savePresence(["h1": 5, "h2": 5], defaults: deviceA, localKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceA, localKey: key, at: 5)
        let aDeleted = try JSONEncoder().encode(["h1"])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: deviceA,
            localKey: key,
            newEncoded: aDeleted,
            at: 20
        )
        deviceA.set(aDeleted, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceA, localKey: key, at: 20)
        _ = ProgressCloudSyncEngine.sync(defaults: deviceA, cloud: cloud)

        let deviceBName = "icloud-hb-\(UUID().uuidString)"
        let deviceB = try XCTUnwrap(UserDefaults(suiteName: deviceBName))
        defer { deviceB.removePersistentDomain(forName: deviceBName) }
        deviceB.set(try JSONEncoder().encode(["h1", "h2"]), forKey: key)
        ProgressCloudTombstoneStore.savePresence(["h1": 5, "h2": 5], defaults: deviceB, localKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceB, localKey: key, at: 5)
        let bAdded = try JSONEncoder().encode(["h1", "h2", "h3"])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: deviceB,
            localKey: key,
            newEncoded: bAdded,
            at: 30
        )
        deviceB.set(bAdded, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceB, localKey: key, at: 30)

        _ = ProgressCloudSyncEngine.sync(defaults: deviceB, cloud: cloud)
        let bRemaining = try JSONDecoder().decode(
            [String].self,
            from: try XCTUnwrap(deviceB.data(forKey: key))
        )
        XCTAssertEqual(Set(bRemaining), Set(["h1", "h3"]))
        XCTAssertFalse(bRemaining.contains("h2"))
    }

    /// Legacy devices with no stamp / per-id presence: a late first sync must not
    /// mark stale present ids as "now" and resurrect an earlier remote tombstone.
    func testLateFirstSyncDoesNotResurrectDeletedBookmark() throws {
        let key = "haskell.bookmarkedChapterIds"
        let cloud = InMemoryProgressCloudStore(isAccountAvailable: true)

        // Device A: legacy [1, 2], no stamp/presence. Deletes 2, then syncs.
        let deviceAName = "icloud-late-a-\(UUID().uuidString)"
        let deviceA = try XCTUnwrap(UserDefaults(suiteName: deviceAName))
        defer { deviceA.removePersistentDomain(forName: deviceAName) }
        deviceA.set(try JSONEncoder().encode([1, 2]), forKey: key)
        let aDeleted = try JSONEncoder().encode([1])
        ProgressCloudTombstoneStore.noteIdentifierSetWrite(
            defaults: deviceA,
            localKey: key,
            newEncoded: aDeleted,
            at: 20
        )
        deviceA.set(aDeleted, forKey: key)
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: deviceA, localKey: key, at: 20)
        _ = ProgressCloudSyncEngine.sync(defaults: deviceA, cloud: cloud, clock: { 25 })

        // Device B: same legacy [1, 2], still no stamp/presence, no local writes.
        // First sync happens only after A's tombstone is already in the cloud.
        let deviceBName = "icloud-late-b-\(UUID().uuidString)"
        let deviceB = try XCTUnwrap(UserDefaults(suiteName: deviceBName))
        defer { deviceB.removePersistentDomain(forName: deviceBName) }
        deviceB.set(try JSONEncoder().encode([1, 2]), forKey: key)
        XCTAssertNil(deviceB.object(forKey: ProgressCloudSyncCatalog.stampKey(for: key)))
        XCTAssertTrue(
            ProgressCloudTombstoneStore.loadPresence(defaults: deviceB, localKey: key).isEmpty
        )

        _ = ProgressCloudSyncEngine.sync(defaults: deviceB, cloud: cloud, clock: { 100 })

        let bRemaining = try JSONDecoder().decode(
            [Int].self,
            from: try XCTUnwrap(deviceB.data(forKey: key))
        )
        XCTAssertEqual(Set(bRemaining), Set([1]))
        XCTAssertFalse(bRemaining.contains(2), "late first sync must not resurrect tombstoned bookmark 2")

        let bPresence = ProgressCloudTombstoneStore.loadPresence(defaults: deviceB, localKey: key)
        XCTAssertEqual(
            bPresence["1"],
            ProgressCloudSyncEngine.legacyPresenceFallback,
            "first sync must persist conservative presence, not sync-now"
        )
        XCTAssertNil(bPresence["2"])
        XCTAssertNotEqual(
            ProgressCloudSyncEngine.localStamp(defaults: deviceB, localKey: key),
            100,
            "identifier-set first sync must not adopt sync-now as the key stamp"
        )

        // Round-trip: A must not see bookmark 2 come back from B's push.
        _ = ProgressCloudSyncEngine.sync(defaults: deviceA, cloud: cloud, clock: { 110 })
        let aRemaining = try JSONDecoder().decode(
            [Int].self,
            from: try XCTUnwrap(deviceA.data(forKey: key))
        )
        XCTAssertEqual(Set(aRemaining), Set([1]))
        XCTAssertFalse(aRemaining.contains(2))
    }
}
