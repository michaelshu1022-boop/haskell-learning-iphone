import Foundation

/// Local-only sync membership metadata (presence times + deletion tombstones).
/// Stored under `haskell.icloud.presence.*` / `haskell.icloud.tombstones.*` —
/// never changes business UserDefaults encodings.
public enum ProgressCloudTombstoneStore {
    public static func tombstoneStorageKey(for localKey: String) -> String {
        "haskell.icloud.tombstones.\(localKey)"
    }

    public static func presenceStorageKey(for localKey: String) -> String {
        "haskell.icloud.presence.\(localKey)"
    }

    // Back-compat alias used by older call sites / tests.
    public static func storageKey(for localKey: String) -> String {
        tombstoneStorageKey(for: localKey)
    }

    public static func load(defaults: UserDefaults, localKey: String) -> [String: TimeInterval] {
        loadMap(defaults: defaults, storageKey: tombstoneStorageKey(for: localKey))
    }

    public static func loadPresence(defaults: UserDefaults, localKey: String) -> [String: TimeInterval] {
        loadMap(defaults: defaults, storageKey: presenceStorageKey(for: localKey))
    }

    public static func save(
        _ map: [String: TimeInterval],
        defaults: UserDefaults,
        localKey: String
    ) {
        saveMap(map, defaults: defaults, storageKey: tombstoneStorageKey(for: localKey))
    }

    public static func savePresence(
        _ map: [String: TimeInterval],
        defaults: UserDefaults,
        localKey: String
    ) {
        saveMap(map, defaults: defaults, storageKey: presenceStorageKey(for: localKey))
    }

    /// Record removals / re-adds at local write time.
    /// Only touched ids get new timestamps; unchanged present ids keep theirs.
    public static func noteMembershipChanges(
        defaults: UserDefaults,
        localKey: String,
        removedIds: Set<String>,
        addedIds: Set<String>,
        at time: TimeInterval = ProgressCloudSyncEngine.now()
    ) {
        guard ProgressCloudSyncCatalog.syncableLocalKeys.contains(localKey),
              !ProgressCloudSyncCatalog.excludedLocalKeys.contains(localKey) else {
            return
        }
        var tombstones = load(defaults: defaults, localKey: localKey)
        var presence = loadPresence(defaults: defaults, localKey: localKey)
        for id in removedIds where !id.isEmpty {
            tombstones[id] = time
            presence.removeValue(forKey: id)
        }
        for id in addedIds where !id.isEmpty {
            tombstones.removeValue(forKey: id)
            presence[id] = time
        }
        save(tombstones, defaults: defaults, localKey: localKey)
        savePresence(presence, defaults: defaults, localKey: localKey)
    }

    /// Diff previous business payload vs new encoded payload before overwrite.
    public static func noteIdentifierSetWrite(
        defaults: UserDefaults,
        localKey: String,
        newEncoded: Data,
        at time: TimeInterval = ProgressCloudSyncEngine.now()
    ) {
        let oldIds = Set(ProgressCloudSyncCodec.decodeStringArray(defaults: defaults, key: localKey) ?? [])
        let newIds = Set(decodeIds(from: newEncoded, localKey: localKey))
        let unchanged = oldIds.intersection(newIds)
        // Freeze legacy unchanged ids to the previous key-level stamp before this write.
        seedMissingPresence(
            defaults: defaults,
            localKey: localKey,
            ids: unchanged,
            fallback: ProgressCloudSyncEngine.localStamp(defaults: defaults, localKey: localKey)
        )
        noteMembershipChanges(
            defaults: defaults,
            localKey: localKey,
            removedIds: oldIds.subtracting(newIds),
            addedIds: newIds.subtracting(oldIds),
            at: time
        )
    }

    public static func noteDictionaryWrite(
        defaults: UserDefaults,
        localKey: String,
        newEncoded: Data,
        at time: TimeInterval = ProgressCloudSyncEngine.now()
    ) {
        let oldDict = dictionaryPayload(from: defaults.data(forKey: localKey))
        let newDict = dictionaryPayload(from: newEncoded)
        let oldKeys = Set(oldDict.keys)
        let newKeys = Set(newDict.keys)

        var removed = oldKeys.subtracting(newKeys)
        var added = newKeys.subtracting(oldKeys)
        var unchanged: Set<String> = []
        // Same key with rewritten value counts as a fresh presence for that entry only.
        for key in oldKeys.intersection(newKeys) {
            if oldDict[key] != newDict[key] {
                added.insert(key)
            } else {
                unchanged.insert(key)
            }
        }
        seedMissingPresence(
            defaults: defaults,
            localKey: localKey,
            ids: unchanged,
            fallback: ProgressCloudSyncEngine.localStamp(defaults: defaults, localKey: localKey)
        )

        noteMembershipChanges(
            defaults: defaults,
            localKey: localKey,
            removedIds: removed,
            addedIds: added,
            at: time
        )
    }

    /// Assign a conservative presence time to ids that lack per-id metadata (legacy).
    public static func seedMissingPresence(
        defaults: UserDefaults,
        localKey: String,
        ids: Set<String>,
        fallback: TimeInterval
    ) {
        guard !ids.isEmpty else { return }
        var presence = loadPresence(defaults: defaults, localKey: localKey)
        let stamp = fallback > 0 ? fallback : 1
        var changed = false
        for id in ids where !id.isEmpty {
            if presence[id] == nil {
                presence[id] = stamp
                changed = true
            }
        }
        if changed {
            savePresence(presence, defaults: defaults, localKey: localKey)
        }
    }

    /// After merge: persist per-id presence + tombstones from the merged membership map.
    public static func replaceFromMemberships(
        _ memberships: [String: ProgressCloudMembership],
        defaults: UserDefaults,
        localKey: String
    ) {
        var tombstones: [String: TimeInterval] = [:]
        var presence: [String: TimeInterval] = [:]
        for (id, membership) in memberships {
            if membership.present {
                presence[id] = membership.updatedAt
            } else {
                tombstones[id] = membership.updatedAt
            }
        }
        save(tombstones, defaults: defaults, localKey: localKey)
        savePresence(presence, defaults: defaults, localKey: localKey)
    }

    public static func replaceFromDictionaryEntries(
        _ entries: [String: ProgressCloudEntry],
        defaults: UserDefaults,
        localKey: String
    ) {
        var tombstones: [String: TimeInterval] = [:]
        var presence: [String: TimeInterval] = [:]
        for (id, entry) in entries {
            if entry.present {
                presence[id] = entry.updatedAt
            } else {
                tombstones[id] = entry.updatedAt
            }
        }
        save(tombstones, defaults: defaults, localKey: localKey)
        savePresence(presence, defaults: defaults, localKey: localKey)
    }

    private static func loadMap(defaults: UserDefaults, storageKey: String) -> [String: TimeInterval] {
        guard let data = defaults.data(forKey: storageKey),
              let map = try? JSONDecoder().decode([String: TimeInterval].self, from: data) else {
            return [:]
        }
        return map
    }

    private static func saveMap(
        _ map: [String: TimeInterval],
        defaults: UserDefaults,
        storageKey: String
    ) {
        if map.isEmpty {
            defaults.removeObject(forKey: storageKey)
            return
        }
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private static func decodeIds(from data: Data, localKey: String) -> [String] {
        if let values = try? JSONDecoder().decode([String].self, from: data) {
            return values
        }
        if let values = try? JSONDecoder().decode([Int].self, from: data) {
            return values.map(String.init)
        }
        _ = localKey
        return []
    }

    private static func dictionaryPayload(from data: Data?) -> [String: Data] {
        guard let data,
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return [:]
        }
        var payload: [String: Data] = [:]
        for (key, value) in dict {
            if let encoded = encodeJSONValue(value) {
                payload[key] = encoded
            }
        }
        return payload
    }

    private static func encodeJSONValue(_ value: Any) -> Data? {
        if let string = value as? String {
            return try? JSONEncoder().encode(string)
        }
        if let bool = value as? Bool {
            return try? JSONEncoder().encode(bool)
        }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return try? JSONEncoder().encode(number.boolValue)
            }
            let asDouble = number.doubleValue
            if asDouble.rounded() == asDouble,
               asDouble >= Double(Int.min),
               asDouble <= Double(Int.max) {
                return try? JSONEncoder().encode(number.intValue)
            }
            return try? JSONEncoder().encode(asDouble)
        }
        if JSONSerialization.isValidJSONObject(value) {
            return try? JSONSerialization.data(withJSONObject: value)
        }
        return nil
    }
}
