import Observation
import SwiftUI
import UIKit

/// Live system light/dark style and text size.
///
/// The root views resolve their palettes outside the SwiftUI environment, so they need the system style here.
/// `preferredColorScheme` overrides the scene's own traits, and an overridden scene stops reporting system changes.
/// So the root passes no scheme when following the system.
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

    /// Call before switching back to the system style: changes made while the app had its own style go unreported.
    public func refresh() {
        guard let observedScene else { return }
        sync(from: observedScene)
    }

    private func sync(from scene: UIWindowScene) {
        // The screen's traits are never overridden, but they still hold the old style while the scene reports a change.
        let isOverridden = scene.traitOverrides.contains(UITraitUserInterfaceStyle.self)
        let traits = isOverridden ? scene.screen.traitCollection : scene.traitCollection
        let dark = traits.userInterfaceStyle == .dark
        if isDark != dark { isDark = dark }
        let category = scene.traitCollection.preferredContentSizeCategory
        if contentSizeCategory != category { contentSizeCategory = category }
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

public extension View {
    /// Text scales through `studioFontScale`, which covers every system size. Icons and labels on native text
    /// styles stop at the largest standard size so they never outgrow their fixed-size buttons.
    /// Sheets and covers start from the system size again, so each one needs this too.
    func cappingNativeTextStyles() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
