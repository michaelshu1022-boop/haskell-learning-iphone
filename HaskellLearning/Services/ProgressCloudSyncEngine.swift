import Foundation

/// Pure merge/push helper for progress sync.
/// Local UserDefaults remains the source of truth when cloud is unavailable or fails.
public enum ProgressCloudSyncEngine {
    /// When true (UITest `-uiTestResetProgress`), skip cloud apply/push so wiped local stays empty.
    public static var suppressCloudApply: Bool = false

    /// Conservative presence time for legacy ids that lack per-id metadata.
    /// Never use "sync now" here — that would beat earlier remote deletion tombstones.
    public static let legacyPresenceFallback: TimeInterval = 1

    public static func now() -> TimeInterval {
        Date().timeIntervalSince1970
    }

    public static func localStamp(defaults: UserDefaults, localKey: String) -> TimeInterval {
        let stampKey = ProgressCloudSyncCatalog.stampKey(for: localKey)
        if defaults.object(forKey: stampKey) != nil {
            return defaults.double(forKey: stampKey)
        }
        // Legacy local value without a stamp: treat as present so empty cloud never wipes it.
        if defaults.object(forKey: localKey) != nil {
            return legacyPresenceFallback
        }
        return 0
    }

    public static func bumpLocalStamp(
        defaults: UserDefaults,
        localKey: String,
        at time: TimeInterval = now()
    ) {
        defaults.set(time, forKey: ProgressCloudSyncCatalog.stampKey(for: localKey))
    }

    /// Build a cloud envelope from the current local UserDefaults value.
    public static func makeEnvelope(
        entry: ProgressCloudSyncCatalog.Entry,
        defaults: UserDefaults,
        updatedAt: TimeInterval
    ) -> ProgressCloudEnvelope? {
        guard !ProgressCloudSyncCatalog.excludedLocalKeys.contains(entry.localKey) else {
            return nil
        }
        switch entry.mergeStyle {
        case .wholeValue:
            guard let payload = wholeValuePayload(defaults: defaults, key: entry.localKey) else {
                return nil
            }
            return ProgressCloudEnvelope(kind: entry.kind, updatedAt: updatedAt, payload: payload)
        case .identifierSet:
            let map = ProgressCloudSyncCodec.localIdentifierMemberships(
                defaults: defaults,
                key: entry.localKey,
                stamp: updatedAt
            )
            guard !map.isEmpty
                    || defaults.object(forKey: entry.localKey) != nil
                    || !ProgressCloudTombstoneStore.load(defaults: defaults, localKey: entry.localKey).isEmpty else {
                return nil
            }
            let envelopeStamp = map.values.map(\.updatedAt).max() ?? updatedAt
            return ProgressCloudEnvelope(
                kind: entry.kind,
                updatedAt: envelopeStamp,
                payload: .identifierSet(map)
            )
        case .dictionaryEntries:
            let entries = ProgressCloudSyncCodec.localDictionaryEntries(
                defaults: defaults,
                key: entry.localKey,
                stamp: updatedAt
            )
            guard !entries.isEmpty || defaults.object(forKey: entry.localKey) != nil else {
                return nil
            }
            let envelopeStamp = entries.values.map(\.updatedAt).max() ?? updatedAt
            return ProgressCloudEnvelope(
                kind: entry.kind,
                updatedAt: envelopeStamp,
                payload: .dictionaryEntries(entries)
            )
        }
    }

    /// Merge one key. Never clears local when cloud is missing or decode fails.
    public static func mergeKey(
        entry: ProgressCloudSyncCatalog.Entry,
        defaults: UserDefaults,
        cloudData: Data?,
        now: TimeInterval = now()
    ) -> ProgressCloudKeyMergeResult {
        let localKey = entry.localKey
        if ProgressCloudSyncCatalog.excludedLocalKeys.contains(localKey) {
            return ProgressCloudKeyMergeResult(
                localKey: localKey,
                didChangeLocal: false,
                shouldPush: false,
                envelope: nil
            )
        }

        let localStamp = localStamp(defaults: defaults, localKey: localKey)
        let localEnvelope = makeEnvelope(entry: entry, defaults: defaults, updatedAt: max(localStamp, 1))

        guard let cloudData else {
            return ProgressCloudKeyMergeResult(
                localKey: localKey,
                didChangeLocal: false,
                shouldPush: localEnvelope != nil,
                envelope: localEnvelope
            )
        }

        guard let cloudEnvelope = try? JSONDecoder().decode(ProgressCloudEnvelope.self, from: cloudData) else {
            return ProgressCloudKeyMergeResult(
                localKey: localKey,
                didChangeLocal: false,
                shouldPush: localEnvelope != nil,
                envelope: localEnvelope
            )
        }

        switch entry.mergeStyle {
        case .wholeValue:
            if localEnvelope == nil || cloudEnvelope.updatedAt > localStamp {
                applyWholeValue(cloudEnvelope.payload, to: defaults, key: localKey)
                bumpLocalStamp(defaults: defaults, localKey: localKey, at: cloudEnvelope.updatedAt)
                return ProgressCloudKeyMergeResult(
                    localKey: localKey,
                    didChangeLocal: true,
                    shouldPush: false,
                    envelope: cloudEnvelope
                )
            }
            if localStamp > cloudEnvelope.updatedAt {
                return ProgressCloudKeyMergeResult(
                    localKey: localKey,
                    didChangeLocal: false,
                    shouldPush: true,
                    envelope: localEnvelope
                )
            }
            return ProgressCloudKeyMergeResult(
                localKey: localKey,
                didChangeLocal: false,
                shouldPush: false,
                envelope: localEnvelope
            )

        case .identifierSet:
            let merged = ProgressCloudSyncCodec.mergeIdentifierSets(
                local: ProgressCloudSyncCodec.localIdentifierMemberships(
                    defaults: defaults,
                    key: localKey,
                    stamp: localStamp
                ),
                cloud: {
                    if case .identifierSet(let map) = cloudEnvelope.payload { return map }
                    return [:]
                }()
            )
            let changed = ProgressCloudSyncCodec.writeIdentifierSet(merged, to: defaults, key: localKey)
            let envelopeStamp = merged.values.map(\.updatedAt).max()
                ?? max(localStamp, cloudEnvelope.updatedAt)
            if changed {
                bumpLocalStamp(defaults: defaults, localKey: localKey, at: envelopeStamp)
            }
            let out = ProgressCloudEnvelope(
                kind: entry.kind,
                updatedAt: envelopeStamp,
                payload: .identifierSet(merged)
            )
            return ProgressCloudKeyMergeResult(
                localKey: localKey,
                didChangeLocal: changed,
                shouldPush: true,
                envelope: out
            )

        case .dictionaryEntries:
            let localEntries = ProgressCloudSyncCodec.localDictionaryEntries(
                defaults: defaults,
                key: localKey,
                stamp: localStamp
            )
            let cloudEntries: [String: ProgressCloudEntry] = {
                if case .dictionaryEntries(let map) = cloudEnvelope.payload { return map }
                return [:]
            }()
            let merged = ProgressCloudSyncCodec.mergeDictionaryEntries(local: localEntries, cloud: cloudEntries)
            let changed = ProgressCloudSyncCodec.writeDictionaryEntries(merged, to: defaults, key: localKey)
            let envelopeStamp = merged.values.map(\.updatedAt).max()
                ?? max(localStamp, cloudEnvelope.updatedAt)
            if changed {
                bumpLocalStamp(defaults: defaults, localKey: localKey, at: envelopeStamp)
            }
            let out = ProgressCloudEnvelope(
                kind: entry.kind,
                updatedAt: envelopeStamp,
                payload: .dictionaryEntries(merged)
            )
            return ProgressCloudKeyMergeResult(
                localKey: localKey,
                didChangeLocal: changed,
                shouldPush: true,
                envelope: out
            )
        }
    }

    /// Full sync pass. If cloud is unavailable or synchronize fails, local defaults are left alone.
    @discardableResult
    public static func sync(
        defaults: UserDefaults,
        cloud: ProgressCloudStore,
        entries: [ProgressCloudSyncCatalog.Entry] = ProgressCloudSyncCatalog.entries,
        clock: () -> TimeInterval = { now() }
    ) -> ProgressCloudSyncReport {
        if suppressCloudApply {
            return ProgressCloudSyncReport(
                cloudAvailable: cloud.isAccountAvailable,
                skippedBecauseSuppressed: true
            )
        }

        guard cloud.isAccountAvailable else {
            return ProgressCloudSyncReport(
                cloudAvailable: false,
                skippedBecauseUnavailable: true
            )
        }

        _ = cloud.synchronize()

        var report = ProgressCloudSyncReport(cloudAvailable: true)
        report.keysConsidered = entries.count
        let timestamp = clock()

        for entry in entries {
            if ProgressCloudSyncCatalog.excludedLocalKeys.contains(entry.localKey) {
                continue
            }

            prepareMissingLocalStamp(
                entry: entry,
                defaults: defaults,
                syncNow: timestamp
            )

            let cloudKey = ProgressCloudSyncCatalog.cloudKey(for: entry.localKey)
            let result = mergeKey(
                entry: entry,
                defaults: defaults,
                cloudData: cloud.data(forKey: cloudKey),
                now: timestamp
            )
            if result.didChangeLocal {
                report.localKeysChanged.append(entry.localKey)
            }
            if result.shouldPush, let envelope = result.envelope,
               let encoded = try? JSONEncoder().encode(envelope) {
                cloud.setData(encoded, forKey: cloudKey)
                report.keysPushed.append(entry.localKey)
            }
        }

        _ = cloud.synchronize()
        return report
    }

    // MARK: - Whole-value helpers

    private static func wholeValuePayload(defaults: UserDefaults, key: String) -> ProgressCloudPayload? {
        if let data = defaults.data(forKey: key) {
            return .data(data)
        }
        if let string = defaults.string(forKey: key) {
            return .string(string)
        }
        if let number = defaults.object(forKey: key) as? NSNumber {
            let objCType = String(cString: number.objCType)
            if objCType == "c" || objCType == "B"
                || key == "haskell.liveActivitiesEnabled"
                || key == FirstPocketExperienceGate.completedStorageKey {
                return .bool(defaults.bool(forKey: key))
            }
            return .int(number.intValue)
        }
        return nil
    }

    private static func applyWholeValue(
        _ payload: ProgressCloudPayload,
        to defaults: UserDefaults,
        key: String
    ) {
        switch payload {
        case .data(let data):
            defaults.set(data, forKey: key)
        case .bool(let value):
            defaults.set(value, forKey: key)
        case .string(let value):
            defaults.set(value, forKey: key)
        case .int(let value):
            defaults.set(value, forKey: key)
        case .identifierSet, .dictionaryEntries:
            break
        }
    }

    /// First sync of a legacy local value with no key stamp.
    /// Whole-value prefs may take `syncNow` so empty cloud cannot clear them.
    /// Identifier sets / dictionaries must NOT — mark present ids with a
    /// conservative old time and persist per-id presence immediately.
    private static func prepareMissingLocalStamp(
        entry: ProgressCloudSyncCatalog.Entry,
        defaults: UserDefaults,
        syncNow: TimeInterval
    ) {
        guard defaults.object(forKey: entry.localKey) != nil,
              defaults.object(forKey: ProgressCloudSyncCatalog.stampKey(for: entry.localKey)) == nil else {
            return
        }

        switch entry.mergeStyle {
        case .wholeValue:
            bumpLocalStamp(defaults: defaults, localKey: entry.localKey, at: syncNow)
        case .identifierSet:
            bumpLocalStamp(defaults: defaults, localKey: entry.localKey, at: legacyPresenceFallback)
            let ids = Set(ProgressCloudSyncCodec.decodeStringArray(defaults: defaults, key: entry.localKey) ?? [])
            ProgressCloudTombstoneStore.seedMissingPresence(
                defaults: defaults,
                localKey: entry.localKey,
                ids: ids,
                fallback: legacyPresenceFallback
            )
        case .dictionaryEntries:
            bumpLocalStamp(defaults: defaults, localKey: entry.localKey, at: legacyPresenceFallback)
            ProgressCloudTombstoneStore.seedMissingPresence(
                defaults: defaults,
                localKey: entry.localKey,
                ids: ProgressCloudSyncCodec.dictionaryKeys(defaults: defaults, key: entry.localKey),
                fallback: legacyPresenceFallback
            )
        }
    }
}
