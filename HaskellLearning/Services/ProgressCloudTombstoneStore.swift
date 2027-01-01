import Foundation

/// Local-only deletion tombstones for syncable identifier sets / dictionaries.
/// Stored under `haskell.icloud.tombstones.*` — never changes business UserDefaults encodings.
public enum ProgressCloudTombstoneStore {
    public static func storageKey(for localKey: String) -> String {
        "haskell.icloud.tombstones.\(localKey)"
    }

    public static func load(defaults: UserDefaults, localKey: String) -> [String: TimeInterval] {
        guard let data = defaults.data(forKey: storageKey(for: localKey)),
              let map = try? JSONDecoder().decode([String: TimeInterval].self, from: data) else {
            return [:]
        }
        return map
    }

    public static func save(
        _ map: [String: TimeInterval],
        defaults: UserDefaults,
        localKey: String
    ) {
        let key = storageKey(for: localKey)
        if map.isEmpty {
            defaults.removeObject(forKey: key)
            return
        }
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: key)
        }
    }

    /// Record removals / re-adds at local write time.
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
        var map = load(defaults: defaults, localKey: localKey)
        for id in removedIds where !id.isEmpty {
            map[id] = time
        }
        for id in addedIds {
            map.removeValue(forKey: id)
        }
        save(map, defaults: defaults, localKey: localKey)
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
        let oldKeys = Set(dictionaryKeys(from: defaults.data(forKey: localKey)))
        let newKeys = Set(dictionaryKeys(from: newEncoded))
        noteMembershipChanges(
            defaults: defaults,
            localKey: localKey,
            removedIds: oldKeys.subtracting(newKeys),
            addedIds: newKeys.subtracting(oldKeys),
            at: time
        )
    }

    /// Replace tombstone map after a merge (present cleared, absent stamped).
    public static func replaceFromMemberships(
        _ memberships: [String: ProgressCloudMembership],
        defaults: UserDefaults,
        localKey: String
    ) {
        var tombstones: [String: TimeInterval] = [:]
        for (id, membership) in memberships where !membership.present {
            tombstones[id] = membership.updatedAt
        }
        save(tombstones, defaults: defaults, localKey: localKey)
    }

    public static func replaceFromDictionaryEntries(
        _ entries: [String: ProgressCloudEntry],
        defaults: UserDefaults,
        localKey: String
    ) {
        var tombstones: [String: TimeInterval] = [:]
        for (id, entry) in entries where !entry.present {
            tombstones[id] = entry.updatedAt
        }
        save(tombstones, defaults: defaults, localKey: localKey)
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

    private static func dictionaryKeys(from data: Data?) -> [String] {
        guard let data,
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return []
        }
        return Array(dict.keys)
    }
}
