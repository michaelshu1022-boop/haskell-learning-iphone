import Foundation

/// Encoding / decoding helpers for progress cloud payloads.
enum ProgressCloudSyncCodec {
    static func decodeStringArray(defaults: UserDefaults, key: String) -> [String]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        if let values = try? JSONDecoder().decode([String].self, from: data) {
            return values
        }
        if let values = try? JSONDecoder().decode([Int].self, from: data) {
            return values.map(String.init)
        }
        return nil
    }

    static func decodeIntArray(defaults: UserDefaults, key: String) -> [Int]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([Int].self, from: data)
    }

    /// Present ids from the business key (per-id presence times) + local tombstones.
    /// Legacy ids without per-id presence use a conservative old time — never a
    /// freshly assigned sync-now key stamp, so remote deletion tombstones can win.
    static func localIdentifierMemberships(
        defaults: UserDefaults,
        key: String,
        stamp: TimeInterval
    ) -> [String: ProgressCloudMembership] {
        _ = stamp
        let presenceTimes = ProgressCloudTombstoneStore.loadPresence(defaults: defaults, localKey: key)
        var map: [String: ProgressCloudMembership] = [:]
        for id in decodeStringArray(defaults: defaults, key: key) ?? [] {
            let presentAt = presenceTimes[id] ?? ProgressCloudSyncEngine.legacyPresenceFallback
            map[id] = .present(at: presentAt)
        }
        for (id, deletedAt) in ProgressCloudTombstoneStore.load(defaults: defaults, localKey: key) {
            if let existing = map[id] {
                // Tombstone newer than that id's presence → treat as absent.
                if deletedAt > existing.updatedAt {
                    map[id] = .absent(at: deletedAt)
                }
            } else {
                map[id] = .absent(at: deletedAt)
            }
        }
        return map
    }

    /// Newer presence/absence wins. Equal timestamps prefer local.
    static func mergeIdentifierSets(
        local: [String: ProgressCloudMembership],
        cloud: [String: ProgressCloudMembership]
    ) -> [String: ProgressCloudMembership] {
        var merged: [String: ProgressCloudMembership] = [:]
        for id in Set(local.keys).union(cloud.keys) {
            let localMembership = local[id]
            let cloudMembership = cloud[id]
            switch (localMembership, cloudMembership) {
            case (let local?, let cloud?):
                if cloud.updatedAt > local.updatedAt {
                    merged[id] = cloud
                } else {
                    merged[id] = local
                }
            case (let local?, nil):
                merged[id] = local
            case (nil, let cloud?):
                merged[id] = cloud
            case (nil, nil):
                break
            }
        }
        return merged
    }

    /// Writes only present ids into the business key; tombstones go to meta only.
    static func writeIdentifierSet(
        _ map: [String: ProgressCloudMembership],
        to defaults: UserDefaults,
        key: String
    ) -> Bool {
        let presentIds = map.filter(\.value.present).map(\.key).sorted()
        let encodesInts = key == "haskell.completedChapterIds" || key == "haskell.bookmarkedChapterIds"
        let newData: Data?
        if encodesInts {
            newData = try? JSONEncoder().encode(presentIds.compactMap(Int.init))
        } else {
            newData = try? JSONEncoder().encode(presentIds)
        }
        guard let newData else { return false }
        let oldData = defaults.data(forKey: key)
        let changed = oldData != newData
        if changed {
            defaults.set(newData, forKey: key)
        }
        ProgressCloudTombstoneStore.replaceFromMemberships(map, defaults: defaults, localKey: key)
        return changed
    }

    /// Keys currently stored in a dictionary-style business payload.
    static func dictionaryKeys(defaults: UserDefaults, key: String) -> Set<String> {
        guard let raw = defaults.data(forKey: key),
              let object = try? JSONSerialization.jsonObject(with: raw),
              let dict = object as? [String: Any] else {
            return []
        }
        return Set(dict.keys)
    }

    static func localDictionaryEntries(
        defaults: UserDefaults,
        key: String,
        stamp: TimeInterval
    ) -> [String: ProgressCloudEntry] {
        _ = stamp
        let presenceTimes = ProgressCloudTombstoneStore.loadPresence(defaults: defaults, localKey: key)
        var entries: [String: ProgressCloudEntry] = [:]

        func presentEntry(id: String, json: Data) -> ProgressCloudEntry {
            ProgressCloudEntry(
                updatedAt: presenceTimes[id] ?? ProgressCloudSyncEngine.legacyPresenceFallback,
                json: json,
                present: true
            )
        }

        if let raw = defaults.data(forKey: key) {
            if let ints = try? JSONDecoder().decode([String: Int].self, from: raw) {
                for (entryKey, value) in ints {
                    guard let json = try? JSONEncoder().encode(value) else { continue }
                    entries[entryKey] = presentEntry(id: entryKey, json: json)
                }
            } else if let strings = try? JSONDecoder().decode([String: String].self, from: raw) {
                for (entryKey, value) in strings {
                    guard let json = try? JSONEncoder().encode(value) else { continue }
                    entries[entryKey] = presentEntry(id: entryKey, json: json)
                }
            } else if let records = try? JSONDecoder().decode([String: FlashcardReviewRecord].self, from: raw) {
                for (entryKey, value) in records {
                    guard let json = try? JSONEncoder().encode(value) else { continue }
                    entries[entryKey] = presentEntry(id: entryKey, json: json)
                }
            } else if let object = try? JSONSerialization.jsonObject(with: raw),
                      let dict = object as? [String: Any] {
                for (entryKey, value) in dict {
                    guard let valueJSON = encodeJSONValue(value) else { continue }
                    entries[entryKey] = presentEntry(id: entryKey, json: valueJSON)
                }
            }
        }

        for (id, deletedAt) in ProgressCloudTombstoneStore.load(defaults: defaults, localKey: key) {
            if let existing = entries[id] {
                if deletedAt > existing.updatedAt {
                    entries[id] = .tombstone(updatedAt: deletedAt)
                }
            } else {
                entries[id] = .tombstone(updatedAt: deletedAt)
            }
        }
        return entries
    }

    static func mergeDictionaryEntries(
        local: [String: ProgressCloudEntry],
        cloud: [String: ProgressCloudEntry]
    ) -> [String: ProgressCloudEntry] {
        var merged: [String: ProgressCloudEntry] = [:]
        for key in Set(local.keys).union(cloud.keys) {
            let localEntry = local[key]
            let cloudEntry = cloud[key]
            switch (localEntry, cloudEntry) {
            case (let local?, let cloud?):
                if cloud.updatedAt > local.updatedAt {
                    merged[key] = cloud
                } else {
                    merged[key] = local
                }
            case (let local?, nil):
                merged[key] = local
            case (nil, let cloud?):
                merged[key] = cloud
            case (nil, nil):
                break
            }
        }
        return merged
    }

    static func writeDictionaryEntries(
        _ entries: [String: ProgressCloudEntry],
        to defaults: UserDefaults,
        key: String
    ) -> Bool {
        let present = entries.filter(\.value.present)
        var ints: [String: Int] = [:]
        var strings: [String: String] = [:]
        var flashcards: [String: FlashcardReviewRecord] = [:]
        var mixed: [String: Any] = [:]
        var allInts = !present.isEmpty
        var allStrings = !present.isEmpty
        var allFlashcards = key == "haskell.flashcardReviewRecords" && !present.isEmpty

        for (entryKey, entry) in present {
            if let record = try? JSONDecoder().decode(FlashcardReviewRecord.self, from: entry.json) {
                flashcards[entryKey] = record
                allInts = false
                allStrings = false
                continue
            }
            allFlashcards = false
            if let value = try? JSONDecoder().decode(Int.self, from: entry.json) {
                ints[entryKey] = value
                allStrings = false
                continue
            }
            allInts = false
            if let value = try? JSONDecoder().decode(String.self, from: entry.json) {
                strings[entryKey] = value
                continue
            }
            allStrings = false
            if let value = decodeJSONValue(entry.json) {
                mixed[entryKey] = value
            }
        }

        let newData: Data?
        if present.isEmpty {
            newData = try? JSONEncoder().encode([String: Int]())
            // Prefer empty object matching prior typed encode when possible.
            if key == "haskell.flashcardReviewRecords" {
                // empty flashcard map
            }
        } else if allFlashcards {
            newData = try? JSONEncoder().encode(flashcards)
        } else if allInts {
            newData = try? JSONEncoder().encode(ints)
        } else if allStrings {
            newData = try? JSONEncoder().encode(strings)
        } else {
            var object = mixed
            for (k, v) in ints { object[k] = v }
            for (k, v) in strings { object[k] = v }
            for (k, v) in flashcards {
                if let data = try? JSONEncoder().encode(v),
                   let json = try? JSONSerialization.jsonObject(with: data) {
                    object[k] = json
                }
            }
            guard JSONSerialization.isValidJSONObject(object) else {
                ProgressCloudTombstoneStore.replaceFromDictionaryEntries(
                    entries,
                    defaults: defaults,
                    localKey: key
                )
                return false
            }
            newData = try? JSONSerialization.data(withJSONObject: object)
        }

        guard let newData else {
            ProgressCloudTombstoneStore.replaceFromDictionaryEntries(
                entries,
                defaults: defaults,
                localKey: key
            )
            return false
        }
        let changed = defaults.data(forKey: key) != newData
        if changed {
            defaults.set(newData, forKey: key)
        }
        ProgressCloudTombstoneStore.replaceFromDictionaryEntries(
            entries,
            defaults: defaults,
            localKey: key
        )
        return changed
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

    private static func decodeJSONValue(_ data: Data) -> Any? {
        if let value = try? JSONDecoder().decode(Int.self, from: data) { return value }
        if let value = try? JSONDecoder().decode(Bool.self, from: data) { return value }
        if let value = try? JSONDecoder().decode(Double.self, from: data) { return value }
        if let value = try? JSONDecoder().decode(String.self, from: data) { return value }
        return try? JSONSerialization.jsonObject(with: data)
    }
}
