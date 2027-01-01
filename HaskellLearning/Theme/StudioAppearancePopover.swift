import SwiftUI

/// Minimal, cohesive Apple Books × Craft/Duolingo Settings sheet & popover (`阅读外观`):
///   1. Top header bar with `"阅读外观"` title & explicit `44×44` close button (`完成` / `xmark`).
///   2. Three sculpted studio surface swatches (`跟随系统` | `柔白` | `墨夜`) paired with a non-blocking 220ms
///      GPU IOSurface snapshot cross-dissolve around a single atomic root commit.
///   3. 5-step global font-scale selector (`小 / 标准 / 偏大 / 大 / 特大`) + tactile `A-` / `A+`
///      steppers with live `pt` readout and pure-GPU `Animatable` sliding thumb.
///   4. Native `专注阅读` toggle shown exclusively in Reader mode on Regular width.
public struct StudioAppearancePopover: View {
    public static let fixedWidth: CGFloat = 312

    public static func fixedHeight(showsFocusToggle: Bool) -> CGFloat {
        showsFocusToggle ? 444 : 382
    }

    /// Height that fits the whole panel on a phone at `fontScale`; the panel scrolls when the screen is shorter.
    public static func sheetHeight(for fontScale: ReaderFontScale) -> CGFloat {
        (410 * max(1, 1 + (fontScale.scaleMultiplier - 1) * 0.15)).rounded()
    }

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dismiss) private var dismiss

    public var usesCardChrome: Bool
    public var onDismiss: (() -> Void)?

    public init(usesCardChrome: Bool = false, onDismiss: (() -> Void)? = nil) {
        self.usesCardChrome = usesCardChrome
        self.onDismiss = onDismiss
    }

    private var isCompactSheetPresentation: Bool {
        horizontalSizeClass == .compact && !usesCardChrome
    }

    private var focusReadingBinding: Binding<Bool> {
        Binding(
            get: { store.isFocusReadingMode },
            set: { newValue in
                guard store.isFocusReadingMode != newValue else { return }
                StudioHaptics.selection()
                store.isFocusReadingMode = newValue
            }
        )
    }

    private var liveActivitiesBinding: Binding<Bool> {
        Binding(
            get: { store.liveActivitiesEnabled },
            set: { newValue in
                guard store.liveActivitiesEnabled != newValue else { return }
                StudioHaptics.selection()
                store.liveActivitiesEnabled = newValue
            }
        )
    }

    private static func scaleIndex(for scale: ReaderFontScale) -> CGFloat {
        CGFloat(scale.stepIndex)
    }

    private func closeAppearancePanel() {
        StudioHaptics.selection()
        if let onDismiss {
            onDismiss()
        } else if usesCardChrome {
            store.isAppearancePopoverPresented = false
        } else {
            dismiss()
        }
    }

    private func commitFontScale(_ targetScale: ReaderFontScale) {
        guard store.readerFontScale != targetScale else { return }
        StudioHaptics.selection()
        StudioWindowTransition.crossDissolve(duration: 0.18, reduceMotion: reduceMotion) {
            store.readerFontScale = targetScale
        }
    }

    public var body: some View {
        if usesCardChrome {
            panel
        } else {
            ScrollView { panel }
                .scrollBounceBehavior(.basedOnSize)
                .background { popoverBackgroundSurface }
        }
    }

    private var panel: some View {
        let currentAppearance = store.readerAppearance
        let currentFontScale = store.readerFontScale
        let thumbFill = palette.segmentedThumb
        let thumbBorder = palette.segmentedThumbBorder

        return VStack(alignment: .leading, spacing: 14) {
            // 0. Top header bar with title & explicit 44×44 close button
            appearanceHeaderBar

            // 1. Three calm sculpted studio swatches (跟随系统 | 柔白 | 墨夜)
            HStack(spacing: 12) {
                ForEach(ReaderAppearance.allCases) { swatch in
                    surfaceSwatchButton(swatch, isSelected: currentAppearance == swatch)
                }
            }

            HairlineDivider()

            // 2. 5-step global font-scale selector (小 / 标准 / 偏大 / 大 / 特大) + tactile A- / A+ steppers & live pt readout
            fontScaleSection(
                currentFontScale: currentFontScale,
                thumbFill: thumbFill,
                thumbBorder: thumbBorder
            )

            // 3. 专注阅读 (visible exclusively in 精读 Reader mode on Regular width where a persistent sidebar exists)
            if store.activeMode == .reader && horizontalSizeClass == .regular {
                focusReadingToggleSection
            }

            // 4. 灵动岛 / 锁屏显示进度 (Live Activities toggle, default ON)
            liveActivitiesToggleSection
        }
        .padding(.horizontal, isCompactSheetPresentation ? 20 : 16)
        .padding(.vertical, isCompactSheetPresentation ? 14 : 14)
        .frame(
            maxWidth: isCompactSheetPresentation ? .infinity : Self.fixedWidth,
            alignment: .topLeading
        )
        .background {
            popoverBackgroundSurface
        }
        .overlay {
            if usesCardChrome {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.6
                    )
                    .allowsHitTesting(false)
            }
        }
        .studioTopHighlight(
            cornerRadius: StudioRadius.md,
            palette: usesCardChrome ? palette : .light
        )
    }

    private var appearanceHeaderBar: some View {
        HStack(spacing: 10) {
            DuolingoTactileIconView(
                kind: .settings,
                isActive: true,
                isDark: palette.isDark,
                size: 20
            )

            Text("阅读外观")
                .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                closeAppearancePanel()
            } label: {
                Group {
                    if isCompactSheetPresentation {
                        Text("完成")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                            .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                            )
                    } else {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(palette.linen))
                    }
                }
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioPopoverControlButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel("完成并关闭阅读外观")
        }
    }

    private func fontScaleSection(
        currentFontScale: ReaderFontScale,
        thumbFill: Color,
        thumbBorder: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            fontScaleHeaderRow(for: currentFontScale)
            fontScaleTrack(
                currentFontScale: currentFontScale,
                thumbFill: thumbFill,
                thumbBorder: thumbBorder
            )
            if store.effectiveFontScale.systemPercent != 100 {
                Text("已叠加系统的文字大小设置")
                    .font(EditorialFonts.scaled(12, weight: .regular, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func fontScaleHeaderRow(for currentFontScale: ReaderFontScale) -> some View {
        HStack(spacing: 8) {
            Text("字号")
                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)

            Text("\(Int(store.effectiveFontScale.bodyPointSize))pt · \(currentFontScale.displayName)")
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                )

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                fontStepperButton(
                    title: "A-",
                    fontSize: 13.5,
                    enabled: currentFontScale.canStepDown,
                    accessibilityLabelText: "缩小字号"
                ) {
                    commitFontScale(currentFontScale.steppedDown())
                }

                fontStepperButton(
                    title: "A+",
                    fontSize: 15.5,
                    enabled: currentFontScale.canStepUp,
                    accessibilityLabelText: "放大字号"
                ) {
                    commitFontScale(currentFontScale.steppedUp())
                }
            }
        }
    }

    private func fontScaleTrack(
        currentFontScale: ReaderFontScale,
        thumbFill: Color,
        thumbBorder: Color
    ) -> some View {
        ZStack {
            StudioFontScaleSlidingThumb(
                normalizedIndex: Self.scaleIndex(for: currentFontScale),
                slotCount: ReaderFontScale.allCases.count,
                fillColor: thumbFill,
                borderColor: thumbBorder,
                isDark: palette.isDark,
                isHighContrast: palette.isHighContrast
            )
            .animation(
                reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84),
                value: currentFontScale
            )

            HStack(spacing: 3) {
                ForEach(ReaderFontScale.allCases) { scaleOption in
                    fontScaleSegmentButton(
                        title: scaleOption.displayName,
                        targetScale: scaleOption,
                        isSelected: currentFontScale == scaleOption,
                        fontSize: 12.5,
                        accessibilityHintText: "切换为\(scaleOption.displayName)字号"
                    )
                }
            }
        }
        .frame(height: EditorialMetrics.minTapTarget)
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                .allowsHitTesting(false)
        )
    }

    private var toggleTitleFont: Font {
        EditorialFonts.scaled(
            15,
            weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
            scale: fontScale
        )
    }

    @ViewBuilder
    private var focusReadingToggleSection: some View {
        HairlineDivider()

        Toggle(isOn: focusReadingBinding) {
            Text("专注阅读")
                .font(toggleTitleFont)
                .foregroundStyle(palette.ink)
                .lineLimit(1)
        }
        .tint(palette.accent)
        .accessibilityLabel("专注阅读，隐藏侧栏")
    }

    @ViewBuilder
    private var liveActivitiesToggleSection: some View {
        HairlineDivider()

        Toggle(isOn: liveActivitiesBinding) {
            VStack(alignment: .leading, spacing: 2) {
                Text("灵动岛 / 锁屏显示进度")
                    .font(toggleTitleFont)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("学习日课或复习时实时显示进度")
                    .font(EditorialFonts.scaled(12, weight: .regular, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(palette.accent)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .accessibilityLabel("灵动岛或锁屏显示进度")
        .accessibilityHint("学习日课或复习时实时显示进度")
    }

    @ViewBuilder
    private var popoverBackgroundSurface: some View {
        if usesCardChrome {
            // Opaque rounded-rect fill + shape-attached shadow: zero `.clipShape` offscreen mask
            // and zero composite-tree shadow rasterization on A10X PowerVR GPU.
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.elevatedSurface)
                .shadow(
                    color: Color.black.opacity(palette.isDark ? 0.34 : 0.11),
                    radius: 8,
                    x: 0,
                    y: 4
                )
        } else if isCompactSheetPresentation {
            palette.folio
        } else {
            palette.elevatedSurface
        }
    }

    private func fontStepperButton(
        title: String,
        fontSize: CGFloat,
        enabled: Bool,
        accessibilityLabelText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold, design: .serif))
                .foregroundStyle(enabled ? palette.ink : palette.mutedInk.opacity(0.5))
                .frame(width: 44, height: 34)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.10))
                            .offset(y: 2)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(enabled ? palette.elevatedSurface : palette.linen)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                    }
                }
                .padding(.bottom, 2)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .disabled(!enabled)
        .hoverEffect(.highlight)
        .accessibilityLabel(accessibilityLabelText)
    }

    private func fontScaleSegmentButton(
        title: String,
        targetScale: ReaderFontScale,
        isSelected: Bool,
        fontSize: CGFloat,
        accessibilityHintText: String
    ) -> some View {
        Button {
            commitFontScale(targetScale)
        } label: {
            Text(title)
                .font(EditorialFonts.scaled(fontSize, weight: isSelected ? .semibold : .medium, scale: fontScale))
                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.84)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func surfaceSwatchButton(_ appearance: ReaderAppearance, isSelected: Bool) -> some View {
        let spec = swatchVisuals(for: appearance)

        return Button {
            guard store.readerAppearance != appearance else { return }
            StudioHaptics.selection()
            SystemAppearanceMonitor.shared.refresh()
            // Single-pass commit: let SwiftUI's `.preferredColorScheme` flip UIKit traits in the same
            // CA::Transaction::commit() (avoiding synchronous `keyWindow.overrideUserInterfaceStyle`
            // double-layout passes that stall A10X by 500ms+).
            StudioWindowTransition.crossDissolve(duration: 0.22, reduceMotion: reduceMotion) {
                store.readerAppearance = appearance
            }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(isSelected ? DuolingoTactileIconKind.reader.lipColor.opacity(0.65) : spec.border.opacity(0.55))
                            .frame(height: 54)
                            .offset(y: 2)

                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(spec.fill)
                            .frame(height: 54)
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent : spec.border,
                                        lineWidth: isSelected ? 2 : 0.75
                                    )
                            )

                        VStack(spacing: 4) {
                            Text("λ")
                                .font(.system(size: 18, weight: .semibold, design: .serif))
                                .foregroundStyle(spec.fg)
                            HStack(spacing: 3) {
                                Capsule()
                                    .fill(spec.accent)
                                    .frame(width: 14, height: 2.5)
                                Capsule()
                                    .fill(spec.fg.opacity(0.28))
                                    .frame(width: 10, height: 2.5)
                            }
                        }
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .background(Circle().fill(palette.elevatedSurface).padding(1))
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 4) {
                    if !fontScale.isLargeText {
                        Image(systemName: appearance.iconName)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                            .accessibilityHidden(true)
                    }

                    Text(appearance.displayName)
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(appearance.displayName)
        .accessibilityHint("切换\(appearance.displayName)外观主题")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatchVisuals(
        for appearance: ReaderAppearance
    ) -> (fill: LinearGradient, fg: Color, accent: Color, border: Color) {
        let light = EditorialPalette.forTheme(.light)
        let dark = EditorialPalette.forTheme(.dark)
        func split(_ leading: Color, _ trailing: Color) -> LinearGradient {
            LinearGradient(
                stops: [.init(color: leading, location: 0.5), .init(color: trailing, location: 0.5)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        switch appearance {
        case .system:
            // Mid-tone glyph: it straddles both halves, so neither theme's ink would stay readable.
            return (split(light.canvas, dark.canvas), light.accent, light.accent, light.structuralRule)
        case .light:
            return (split(light.canvas, light.canvas), light.ink, light.accent, light.structuralRule)
        case .dark:
            return (split(dark.canvas, dark.canvas), dark.ink, dark.accent, dark.structuralRule)
        }
    }
}
