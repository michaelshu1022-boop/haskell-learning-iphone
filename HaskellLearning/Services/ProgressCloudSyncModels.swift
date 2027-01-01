import Foundation

/// Versioned cloud payload for one progress key. No names, emails, or free-text notes.
public struct ProgressCloudEnvelope: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var kind: ProgressCloudSyncCatalog.Kind
    public var updatedAt: TimeInterval
    public var payload: ProgressCloudPayload

    public init(
        schemaVersion: Int = 1,
        kind: ProgressCloudSyncCatalog.Kind,
        updatedAt: TimeInterval,
        payload: ProgressCloudPayload
    ) {
        self.schemaVersion = schemaVersion
        self.kind = kind
        self.updatedAt = updatedAt
        self.payload = payload
    }
}

public enum ProgressCloudPayload: Codable, Equatable, Sendable {
    case data(Data)
    case bool(Bool)
    case string(String)
    case int(Int)
    case identifierSet([String: TimeInterval])
    case dictionaryEntries([String: ProgressCloudEntry])

    private enum CodingKeys: String, CodingKey {
        case type
        case data
        case bool
        case string
        case int
        case identifierSet
        case dictionaryEntries
    }

    private enum PayloadType: String, Codable {
        case data
        case bool
        case string
        case int
        case identifierSet
        case dictionaryEntries
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(PayloadType.self, forKey: .type)
        switch type {
        case .data:
            self = .data(try container.decode(Data.self, forKey: .data))
        case .bool:
            self = .bool(try container.decode(Bool.self, forKey: .bool))
        case .string:
            self = .string(try container.decode(String.self, forKey: .string))
        case .int:
            self = .int(try container.decode(Int.self, forKey: .int))
        case .identifierSet:
            self = .identifierSet(try container.decode([String: TimeInterval].self, forKey: .identifierSet))
        case .dictionaryEntries:
            self = .dictionaryEntries(try container.decode([String: ProgressCloudEntry].self, forKey: .dictionaryEntries))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .data(let value):
            try container.encode(PayloadType.data, forKey: .type)
            try container.encode(value, forKey: .data)
        case .bool(let value):
            try container.encode(PayloadType.bool, forKey: .type)
            try container.encode(value, forKey: .bool)
        case .string(let value):
            try container.encode(PayloadType.string, forKey: .type)
            try container.encode(value, forKey: .string)
        case .int(let value):
            try container.encode(PayloadType.int, forKey: .type)
            try container.encode(value, forKey: .int)
        case .identifierSet(let value):
            try container.encode(PayloadType.identifierSet, forKey: .type)
            try container.encode(value, forKey: .identifierSet)
        case .dictionaryEntries(let value):
            try container.encode(PayloadType.dictionaryEntries, forKey: .type)
            try container.encode(value, forKey: .dictionaryEntries)
        }
    }
}

public struct ProgressCloudEntry: Codable, Equatable, Sendable {
    public var updatedAt: TimeInterval
    public var json: Data

    public init(updatedAt: TimeInterval, json: Data) {
        self.updatedAt = updatedAt
        self.json = json
    }
}

public struct ProgressCloudKeyMergeResult: Equatable, Sendable {
    public let localKey: String
    public let didChangeLocal: Bool
    public let shouldPush: Bool
    public let envelope: ProgressCloudEnvelope?

    public init(
        localKey: String,
        didChangeLocal: Bool,
        shouldPush: Bool,
        envelope: ProgressCloudEnvelope?
    ) {
        self.localKey = localKey
        self.didChangeLocal = didChangeLocal
        self.shouldPush = shouldPush
        self.envelope = envelope
    }
}

public struct ProgressCloudSyncReport: Equatable, Sendable {
    public var cloudAvailable: Bool
    public var keysConsidered: Int
    public var localKeysChanged: [String]
    public var keysPushed: [String]
    public var skippedBecauseUnavailable: Bool
    public var failureMessage: String?

    public init(
        cloudAvailable: Bool,
        keysConsidered: Int = 0,
        localKeysChanged: [String] = [],
        keysPushed: [String] = [],
        skippedBecauseUnavailable: Bool = false,
        failureMessage: String? = nil
    ) {
        self.cloudAvailable = cloudAvailable
        self.keysConsidered = keysConsidered
        self.localKeysChanged = localKeysChanged
        self.keysPushed = keysPushed
        self.skippedBecauseUnavailable = skippedBecauseUnavailable
        self.failureMessage = failureMessage
    }
}

/// Testable cloud store. Production wraps `NSUbiquitousKeyValueStore`.
public protocol ProgressCloudStore: AnyObject {
    var isAccountAvailable: Bool { get }
    func data(forKey key: String) -> Data?
    func setData(_ data: Data?, forKey key: String)
    @discardableResult
    func synchronize() -> Bool
}

public final class InMemoryProgressCloudStore: ProgressCloudStore {
    public var isAccountAvailable: Bool
    public var synchronizeSucceeds: Bool
    private var values: [String: Data] = [:]

    public init(isAccountAvailable: Bool = true, synchronizeSucceeds: Bool = true) {
        self.isAccountAvailable = isAccountAvailable
        self.synchronizeSucceeds = synchronizeSucceeds
    }

    public func data(forKey key: String) -> Data? {
        values[key]
    }

    public func setData(_ data: Data?, forKey key: String) {
        if let data {
            values[key] = data
        } else {
            values.removeValue(forKey: key)
        }
    }

    public func synchronize() -> Bool {
        synchronizeSucceeds
    }
}

public final class UbiquitousProgressCloudStore: ProgressCloudStore {
    private let store: NSUbiquitousKeyValueStore

    public init(store: NSUbiquitousKeyValueStore = .default) {
        self.store = store
    }

    public var isAccountAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    public func data(forKey key: String) -> Data? {
        store.data(forKey: key)
    }

    public func setData(_ data: Data?, forKey key: String) {
        if let data {
            store.set(data, forKey: key)
        } else {
            store.removeObject(forKey: key)
        }
    }

    public func synchronize() -> Bool {
        store.synchronize()
    }
}
