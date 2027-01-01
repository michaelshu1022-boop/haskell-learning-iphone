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

    static func localIdentifierMap(
        defaults: UserDefaults,
        key: String,
        stamp: TimeInterval
    ) -> [String: TimeInterval] {
        var map: [String: TimeInterval] = [:]
        for id in decodeStringArray(defaults: defaults, key: key) ?? [] {
            map[id] = stamp
        }
        return map
    }

    static func mergeIdentifierSets(
        local: [String: TimeInterval],
        cloud: [String: TimeInterval]
    ) -> [String: TimeInterval] {
        var merged = local
        for (id, cloudTime) in cloud {
            if let localTime = merged[id] {
                if cloudTime > localTime {
                    merged[id] = cloudTime
                }
            } else {
                merged[id] = cloudTime
            }
        }
        return merged
    }

    static func writeIdentifierSet(
        _ map: [String: TimeInterval],
        to defaults: UserDefaults,
        key: String
    ) -> Bool {
        let ids = map.keys.sorted()
        let encodesInts = key == "haskell.completedChapterIds" || key == "haskell.bookmarkedChapterIds"
        let newData: Data?
        if encodesInts {
            newData = try? JSONEncoder().encode(ids.compactMap(Int.init))
        } else {
            newData = try? JSONEncoder().encode(ids)
        }
        guard let newData else { return false }
        if defaults.data(forKey: key) == newData { return false }
        defaults.set(newData, forKey: key)
        return true
    }

    static func localDictionaryEntries(
        defaults: UserDefaults,
        key: String,
        stamp: TimeInterval
    ) -> [String: ProgressCloudEntry] {
        guard let raw = defaults.data(forKey: key) else { return [:] }

        if let ints = try? JSONDecoder().decode([String: Int].self, from: raw) {
            var entries: [String: ProgressCloudEntry] = [:]
            for (entryKey, value) in ints {
                guard let json = try? JSONEncoder().encode(value) else { continue }
                entries[entryKey] = ProgressCloudEntry(updatedAt: stamp, json: json)
            }
            return entries
        }
        if let strings = try? JSONDecoder().decode([String: String].self, from: raw) {
            var entries: [String: ProgressCloudEntry] = [:]
            for (entryKey, value) in strings {
                guard let json = try? JSONEncoder().encode(value) else { continue }
                entries[entryKey] = ProgressCloudEntry(updatedAt: stamp, json: json)
            }
            return entries
        }
        if let records = try? JSONDecoder().decode([String: FlashcardReviewRecord].self, from: raw) {
            var entries: [String: ProgressCloudEntry] = [:]
            for (entryKey, value) in records {
                guard let json = try? JSONEncoder().encode(value) else { continue }
                entries[entryKey] = ProgressCloudEntry(updatedAt: stamp, json: json)
            }
            return entries
        }

        guard let object = try? JSONSerialization.jsonObject(with: raw),
              let dict = object as? [String: Any] else {
            return [:]
        }
        var entries: [String: ProgressCloudEntry] = [:]
        for (entryKey, value) in dict {
            guard let valueJSON = encodeJSONValue(value) else { continue }
            entries[entryKey] = ProgressCloudEntry(updatedAt: stamp, json: valueJSON)
        }
        return entries
    }

    static func mergeDictionaryEntries(
        local: [String: ProgressCloudEntry],
        cloud: [String: ProgressCloudEntry]
    ) -> [String: ProgressCloudEntry] {
        var merged = local
        for (key, cloudEntry) in cloud {
            if let localEntry = merged[key] {
                if cloudEntry.updatedAt > localEntry.updatedAt {
                    merged[key] = cloudEntry
                }
            } else {
                merged[key] = cloudEntry
            }
        }
        return merged
    }

    static func writeDictionaryEntries(
        _ entries: [String: ProgressCloudEntry],
        to defaults: UserDefaults,
        key: String
    ) -> Bool {
        var ints: [String: Int] = [:]
        var strings: [String: String] = [:]
        var flashcards: [String: FlashcardReviewRecord] = [:]
        var mixed: [String: Any] = [:]
        var allInts = !entries.isEmpty
        var allStrings = !entries.isEmpty
        var allFlashcards = key == "haskell.flashcardReviewRecords" && !entries.isEmpty

        for (entryKey, entry) in entries {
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
        if allFlashcards {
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
            guard JSONSerialization.isValidJSONObject(object) else { return false }
            newData = try? JSONSerialization.data(withJSONObject: object)
        }

        guard let newData else { return false }
        if defaults.data(forKey: key) == newData { return false }
        defaults.set(newData, forKey: key)
        return true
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
