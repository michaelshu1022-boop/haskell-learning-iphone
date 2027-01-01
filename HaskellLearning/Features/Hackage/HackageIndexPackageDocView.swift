import Foundation
import SwiftUI

// MARK: - Studio Reference View: Ecosystem Package

struct IndexPackageDocView: View {
    let package: HackageIndexPackage
    let isBookmarked: Bool
    let hasIndexedSignatures: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onBrowsePackageSignatures: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        package: HackageIndexPackage,
        isBookmarked: Bool,
        hasIndexedSignatures: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onBrowsePackageSignatures: @escaping (String) -> Void
    ) {
        self.package = package
        self.isBookmarked = isBookmarked
        self.hasIndexedSignatures = hasIndexedSignatures
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onBrowsePackageSignatures = onBrowsePackageSignatures
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var cabalDependency: String {
        "\(package.name) >= \(package.version)"
    }

    private var metadataLine: String {
        "\(package.category)  ·  v\(package.version)"
    }

    private var heroPackageSize: CGFloat {
        if package.name.count <= 16 {
            return isRegularWidth ? 40 : 28
        }
        return isRegularWidth ? 30 : 23
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: 14, height: 3)
                            .accessibilityHidden(true)

                        Text(metadataLine)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(isRegularWidth ? 1 : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if isRegularWidth {
                        HStack(alignment: .center, spacing: 12) {
                            Text(package.name)
                                .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 12)

                            StudioBookmarkButton(
                                isBookmarked: isBookmarked,
                                style: .circle,
                                accessibilityItemName: package.name,
                                action: onToggleBookmark
                            )

                            if hasIndexedSignatures {
                                Button {
                                    onBrowsePackageSignatures(package.name)
                                } label: {
                                    Label("浏览包内签名", systemImage: "function")
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                                .fixedSize()
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .center, spacing: 12) {
                                Text(package.name)
                                    .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)

                                Spacer(minLength: 8)

                                StudioBookmarkButton(
                                    isBookmarked: isBookmarked,
                                    style: .circle,
                                    accessibilityItemName: package.name,
                                    action: onToggleBookmark
                                )
                            }

                            if hasIndexedSignatures {
                                Button {
                                    onBrowsePackageSignatures(package.name)
                                } label: {
                                    Label("浏览包内签名", systemImage: "function")
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                            }
                        }
                    }

                    HairlineDivider(structural: true)
                        .padding(.top, 4)
                }

                if !package.synopsis.isEmpty {
                    EditorialInlineText(
                        package.synopsis,
                        font: EditorialFonts.leadProse,
                        color: palette.ink,
                        codePointSize: 16,
                        lineSpacing: 8
                    )
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }

                CodePlateView(
                    code: "build-depends:\n    base >= 4.18,\n    \(cabalDependency)",
                    languageLabel: "Cabal"
                )

                VStack(alignment: .leading, spacing: 14) {
                    EditorialSectionHeader(title: "这个包的档案")

                    VStack(spacing: 0) {
                        specRow(label: "最新版本", value: "v\(package.version)")
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "历史发布", value: "\(package.versionCount) 个版本")
                        if package.reverseDeps > 0 {
                            HairlineDivider()
                                .padding(.horizontal, 18)
                            specRow(label: "反向依赖", value: "\(package.reverseDeps) 个包")
                        }
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "生态分类", value: package.category)
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "开源协议", value: package.license.isEmpty ? "BSD / MIT" : package.license)
                    }
                    .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
                }

                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.top, isRegularWidth ? 32 : 20)
            .padding(.bottom, isRegularWidth ? 40 : 64)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func specRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: fontScale.isLargeText ? 104 : 88, alignment: .leading)

            Text(value)
                .font(EditorialFonts.scaledCode(14, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.ink)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
    }
}
