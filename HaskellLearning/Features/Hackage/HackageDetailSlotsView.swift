import Foundation
import SwiftUI

// MARK: - Hackage Detail View (Keep-Alive Scope ZStack + Pure-GPU 0.16s Cross-Fade)

public struct HackageDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var jumpCoordinator = HackageJumpCoordinator.shared
    @State private var mountedScopes: Set<HackageBrowseScope> = [.curated]

    public init() {}

    public var body: some View {
        ZStack {
            if mountedScopes.contains(.curated) || store.hackageScope == .curated {
                HackageCuratedDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .curated, isDetail: true))
                    .transition(.opacity)
            }

            if mountedScopes.contains(.indexSignatures) || store.hackageScope == .indexSignatures {
                HackageIndexSignatureDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .indexSignatures, isDetail: true))
                    .transition(.opacity)
            }

            if mountedScopes.contains(.packages) || store.hackageScope == .packages {
                HackagePackageDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .packages, isDetail: true))
                    .transition(.opacity)
            }
        }
        .transaction(value: store.hackageScope) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = .easeOut(duration: 0.16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            HackageWebToolbarContent()
        }
        .onAppear {
            if !mountedScopes.contains(store.hackageScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedScopes.insert(store.hackageScope)
                }
            }
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
        }
        .onChange(of: store.hackageScope) { _, newScope in
            if !mountedScopes.contains(newScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedScopes.insert(newScope)
                }
            }
        }
        .onChange(of: store.pendingDirectIndexSignature?.id) { _, newId in
            if newId != nil {
                jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            }
        }
        .onChange(of: store.hackageJumpNonce) { _, _ in
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
        }
        .onChange(of: store.hackageSearchQuery) { _, newValue in
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            }
        }
        .task(id: repository.hackageSignatures.count) {
            guard !repository.hackageSignatures.isEmpty else { return }
            HackageSyntaxWarmTracker.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
        }
        .task(id: store.hackageScope) {
            if store.hackageScope != .curated,
               !repository.isHackageIndexLoaded,
               !repository.isLoadingHackageIndex {
                await repository.loadHackageIndexIfNeeded()
            }
        }
    }
}

// MARK: - Isolated Keep-Alive Detail Slots (Zero Cross-Scope Invalidation & Persistent Scroll Chrome)

private struct HackageCuratedDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var warmedKey: String? = nil

    private var selectedCurated: HackageSignature? {
        if let id = store.selectedCuratedSignatureId,
           let direct = repository.hackageSignature(id: id) {
            return direct
        }
        return repository.hackageSignatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已把 \(displayName) 收进口袋！",
            removedMessage: "已从口袋拿出 \(displayName)"
        )
    }

    var body: some View {
        Group {
            if let sig = selectedCurated {
                let key = "curated-\(sig.id)"
                let isReady = warmedKey != nil || HackageSyntaxWarmTracker.isWarm(key)
                if isReady {
                    let bookmarkKey = HackageBookmarkKey.curated(sig.id)
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                Color.clear
                                    .frame(height: 0)
                                    .id("hackage_curated_top")

                                ZStack(alignment: .topLeading) {
                                    CuratedSignatureDocView(
                                        signature: sig,
                                        isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                        relatedChapters: repository.relatedChapters(forHackageId: sig.id, name: sig.name),
                                        relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: sig.name),
                                        onToggleBookmark: {
                                            toggleBookmark(key: bookmarkKey, displayName: sig.name)
                                        },
                                        onOpenChapter: { chapterId in
                                            store.jumpToChapter(chapterId)
                                        },
                                        onOpenTypeclass: { nodeId in
                                            store.jumpToTypeclass(nodeId)
                                        },
                                        onExploreFullIndex: {
                                            StudioHaptics.tap()
                                            store.hackageScope = .indexSignatures
                                            store.hackageSearchQuery = sig.name
                                            store.hackageJumpNonce &+= 1
                                            store.showHud(
                                                icon: "magnifyingglass",
                                                message: "正在全量索引里翻找 \(sig.name)…",
                                                tone: .accent
                                            )
                                        }
                                    )
                                    .id(sig.id)
                                    .transition(.opacity)
                                }
                                .transaction(value: sig.id) { tx in
                                    if reduceMotion {
                                        tx.animation = nil
                                    } else {
                                        tx.disablesAnimations = false
                                        tx.animation = .easeOut(duration: 0.15)
                                    }
                                }
                            }
                        }
                        .onChange(of: sig.id) { _, _ in
                            proxy.scrollTo("hackage_curated_top", anchor: .top)
                        }
                    }
                } else {
                    // Cold background pre-mount in flight (~1ms); keeps launch at 0ms main thread
                    Color.clear
                }
            } else {
                HackageEmptyDetailView(
                    title: "从目录里挑一个签名看看吧～",
                    systemImage: "books.vertical",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: selectedCurated?.id) {
            await prewarmCuratedIfNeeded()
        }
    }

    private func prewarmCuratedIfNeeded() async {
        guard let sig = selectedCurated else { return }
        let key = "curated-\(sig.id)"
        if HackageSyntaxWarmTracker.isWarm(key) {
            if warmedKey != key {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    warmedKey = key
                }
            }
            return
        }

        var snippets: [String] = [sig.signature]
        if let example = sig.example, !example.isEmpty {
            snippets.append(example)
        }
        if let laws = sig.laws {
            for law in laws where !law.equation.isEmpty {
                snippets.append(law.equation)
            }
        }

        let isVisible = store.activeMode == .hackage && store.hackageScope == .curated
        await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            for snippet in snippets {
                _ = HaskellSyntaxHighlighter.highlight(snippet)
            }
        }.value

        HackageSyntaxWarmTracker.markWarm(key)
        guard !Task.isCancelled, selectedCurated?.id == sig.id else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            warmedKey = key
        }
    }
}

private struct HackageIndexSignatureDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndexSignature: HackageIndexSignature? {
        store.selectedIndexSignature ?? repository.hackageIndex.signatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已把 \(displayName) 收进口袋！",
            removedMessage: "已从口袋拿出 \(displayName)"
        )
    }

    var body: some View {
        Group {
            if let item = selectedIndexSignature {
                let bookmarkKey = HackageBookmarkKey.indexSignature(item.id)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("hackage_index_top")

                            ZStack(alignment: .topLeading) {
                                IndexSignatureDocView(
                                    item: item,
                                    isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                    relatedChapters: repository.relatedChapters(forHackageId: item.symbolName, name: item.symbolName),
                                    relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: item.symbolName),
                                    onToggleBookmark: {
                                        toggleBookmark(key: bookmarkKey, displayName: item.symbolName)
                                    },
                                    onOpenChapter: { chapterId in
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
                                        store.jumpToTypeclass(nodeId)
                                    },
                                    onFilterPackage: { pkgName in
                                        StudioHaptics.tap()
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                        store.showHud(
                                            icon: "line.3.horizontal.decrease.circle",
                                            message: "只看 \(pkgName) 包里的签名啦",
                                            tone: .accent
                                        )
                                    }
                                )
                                .id(item.id)
                                .transition(.opacity)
                            }
                            .transaction(value: item.id) { tx in
                                if reduceMotion {
                                    tx.animation = nil
                                } else {
                                    tx.disablesAnimations = false
                                    tx.animation = .easeOut(duration: 0.15)
                                }
                            }
                        }
                    }
                    .onChange(of: item.id) { _, _ in
                        proxy.scrollTo("hackage_index_top", anchor: .top)
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "正在搬运全量索引…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    title: CompanionVoice.emptySearchTitle(domain: "索引"),
                    systemImage: "books.vertical",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackagePackageDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndexPackage: HackageIndexPackage? {
        store.selectedIndexPackage ?? repository.hackageIndex.packages.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已把 \(displayName) 收进口袋！",
            removedMessage: "已从口袋拿出 \(displayName)"
        )
    }

    var body: some View {
        Group {
            if let pkg = selectedIndexPackage {
                let bookmarkKey = HackageBookmarkKey.package(pkg.id)
                let hasIndexedPackageSigs = repository.hackageIndex.corePackages.contains(where: { $0.name == pkg.name })
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("hackage_package_top")

                            ZStack(alignment: .topLeading) {
                                IndexPackageDocView(
                                    package: pkg,
                                    isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                    hasIndexedSignatures: hasIndexedPackageSigs,
                                    relatedChapters: repository.relatedChapters(forHackageId: pkg.name, name: pkg.name),
                                    relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: pkg.name),
                                    onToggleBookmark: {
                                        toggleBookmark(key: bookmarkKey, displayName: pkg.name)
                                    },
                                    onOpenChapter: { chapterId in
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
                                        store.jumpToTypeclass(nodeId)
                                    },
                                    onBrowsePackageSignatures: { pkgName in
                                        StudioHaptics.tap()
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                        store.showHud(
                                            icon: "function",
                                            message: "切到 \(pkgName) 的签名清单啦",
                                            tone: .accent
                                        )
                                    }
                                )
                                .id(pkg.id)
                                .transition(.opacity)
                            }
                            .transaction(value: pkg.id) { tx in
                                if reduceMotion {
                                    tx.animation = nil
                                } else {
                                    tx.disablesAnimations = false
                                    tx.animation = .easeOut(duration: 0.15)
                                }
                            }
                        }
                    }
                    .onChange(of: pkg.id) { _, _ in
                        proxy.scrollTo("hackage_package_top", anchor: .top)
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "正在搬运生态包…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    title: CompanionVoice.emptySearchTitle(domain: "生态包"),
                    systemImage: "shippingbox",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackageLoadingDetailView: View {
    let message: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackageEmptyDetailView: View {
    let title: String
    let systemImage: String
    let palette: EditorialPalette

    var body: some View {
        VStack(spacing: 12) {
            StudioEmptyStateLottieView(size: 68)

            Text(title)
                .font(EditorialFonts.cardTitle)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
