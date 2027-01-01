import Foundation

/// Owns iCloud KVS progress sync lifecycle. Safe when iCloud is signed out or entitlement is missing.
@MainActor
public final class ProgressCloudSyncCoordinator {
    public static let shared = ProgressCloudSyncCoordinator()

    public private(set) var lastReport: ProgressCloudSyncReport?
    public private(set) var lastSyncedAt: Date?

    private let cloud: ProgressCloudStore
    private var observer: NSObjectProtocol?

    public init(cloud: ProgressCloudStore = UbiquitousProgressCloudStore()) {
        self.cloud = cloud
    }

    public var isCloudAccountAvailable: Bool {
        cloud.isAccountAvailable
    }

    public func startObservingExternalChanges(defaults: UserDefaults, onApplied: @escaping () -> Void) {
        stopObservingExternalChanges()
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let report = self.syncNow(defaults: defaults)
                if !report.localKeysChanged.isEmpty {
                    onApplied()
                }
            }
        }
    }

    public func stopObservingExternalChanges() {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }

    @discardableResult
    public func syncNow(defaults: UserDefaults) -> ProgressCloudSyncReport {
        if ProgressCloudSyncEngine.suppressCloudApply {
            let report = ProgressCloudSyncReport(
                cloudAvailable: cloud.isAccountAvailable,
                skippedBecauseSuppressed: true
            )
            lastReport = report
            lastSyncedAt = Date()
            return report
        }
        let report = ProgressCloudSyncEngine.sync(defaults: defaults, cloud: cloud)
        lastReport = report
        lastSyncedAt = Date()
        return report
    }

    /// Bump local stamps for keys that were just written, then attempt a push/merge.
    @discardableResult
    public func noteLocalProgressMutation(
        defaults: UserDefaults,
        keys: Set<String>,
        at time: TimeInterval = ProgressCloudSyncEngine.now()
    ) -> ProgressCloudSyncReport {
        for key in keys where ProgressCloudSyncCatalog.syncableLocalKeys.contains(key) {
            guard !ProgressCloudSyncCatalog.excludedLocalKeys.contains(key) else { continue }
            ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: time)
        }
        return syncNow(defaults: defaults)
    }
}
