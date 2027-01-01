import Observation
import SwiftUI
import UIKit

/// Live system light/dark style and text size.
///
/// The app always passes an explicit `preferredColorScheme`, because the root views resolve their palettes outside
/// the SwiftUI environment. That override hides the system style from `\.colorScheme`, so it is read from the
/// window scene, which sits above the override.
@MainActor
@Observable
public final class SystemAppearanceMonitor {
    public static let shared = SystemAppearanceMonitor()

    public private(set) var isDark: Bool
    public private(set) var contentSizeCategory: UIContentSizeCategory

    @ObservationIgnored private weak var observedScene: UIWindowScene?

    private init() {
        isDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark
        contentSizeCategory = UIApplication.shared.preferredContentSizeCategory
        for name in [UIScene.willConnectNotification, UIScene.willEnterForegroundNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let scene = note.object as? UIWindowScene
                MainActor.assumeIsolated { self?.follow(scene) }
            }
        }
        follow(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    }

    private func follow(_ scene: UIWindowScene?) {
        guard let scene else { return }
        sync(from: scene)
        guard observedScene !== scene else { return }
        observedScene = scene
        scene.registerForTraitChanges(
            [UITraitUserInterfaceStyle.self, UITraitPreferredContentSizeCategory.self]
        ) { [weak self] (scene: UIWindowScene, _: UITraitCollection) in
            // iOS flips the style in the background to take app switcher snapshots; following it would
            // rebuild every screen twice for nothing.
            guard scene.activationState != .background else { return }
            self?.sync(from: scene)
        }
    }

    private func sync(from scene: UIWindowScene) {
        let traits = scene.traitCollection
        let dark = traits.userInterfaceStyle == .dark
        if isDark != dark { isDark = dark }
        if contentSizeCategory != traits.preferredContentSizeCategory {
            contentSizeCategory = traits.preferredContentSizeCategory
        }
    }
}

@MainActor
public extension AppStateStore {
    /// The reader's preference with the system text size applied; this is what views should render with.
    var effectiveFontScale: ReaderFontScale {
        readerFontScale.applying(SystemAppearanceMonitor.shared.contentSizeCategory)
    }

    var resolvedTheme: ReaderTheme {
        switch readerAppearance {
        case .system: return SystemAppearanceMonitor.shared.isDark ? .dark : .light
        case .light: return .light
        case .dark: return .dark
        }
    }

    var resolvedColorScheme: ColorScheme {
        resolvedTheme == .dark ? .dark : .light
    }
}
