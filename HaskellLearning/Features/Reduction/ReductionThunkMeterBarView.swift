import SwiftUI

// MARK: - Reduction Thunk & Heap Visual Meter Bar

/// Compact stage-footer meter translating raw `heapNote` / `ruleKind` metadata into glanceable
/// `CompactVisualStateChip` pills (`⏳ ×N` / `⏳ Thunk`, `⇌ 共享`, `✓ WHNF` / `✓ NF`),
/// while preserving the full monospaced note in `accessibilityLabel` and an optional disclosure.
struct ReductionThunkMeterBarView: View, Equatable {
    struct MeterChip: Equatable, Identifiable {
        let id: String
        let icon: String
        let compactLabel: String
        let regularLabel: String
        let tone: CompactVisualStateChip.Tone
        let dashedBorder: Bool
        let accessibilityText: String
    }

    let heapNote: String?
    let ruleKind: String
    let isFinalStep: Bool
    let isCompact: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool

    @State private var isNoteExpanded: Bool = false

    internal init(
        heapNote: String?,
        ruleKind: String,
        isFinalStep: Bool,
        isCompact: Bool = true,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        reduceMotion: Bool
    ) {
        self.heapNote = heapNote
        self.ruleKind = ruleKind
        self.isFinalStep = isFinalStep
        self.isCompact = isCompact
        self.palette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.heapNote == rhs.heapNote
            && lhs.ruleKind == rhs.ruleKind
            && lhs.isFinalStep == rhs.isFinalStep
            && lhs.isCompact == rhs.isCompact
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    private var trimmedNote: String? {
        guard let raw = heapNote?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return raw
    }

    private var chips: [MeterChip] {
        Self.parseChips(heapNote: trimmedNote, ruleKind: ruleKind, isFinalStep: isFinalStep)
    }

    private var combinedAccessibilityLabel: String {
        trimmedNote.map { "堆与求值状态：\($0)" } ?? chips.map(\.accessibilityText).joined(separator: "，")
    }

    var body: some View {
        let resolvedChips = chips
        if resolvedChips.isEmpty && trimmedNote == nil {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(resolvedChips) { chip in
                                CompactVisualStateChip(
                                    icon: chip.icon,
                                    compactLabel: chip.compactLabel,
                                    regularLabel: chip.regularLabel,
                                    tone: chip.tone,
                                    isCompact: isCompact,
                                    dashedBorder: chip.dashedBorder,
                                    accessibilityText: chip.accessibilityText
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if let note = trimmedNote {
                        Button {
                            StudioHaptics.selection()
                            withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84)) {
                                isNoteExpanded.toggle()
                            }
                        } label: {
                            Image(systemName: isNoteExpanded ? "chevron.up" : "info.circle")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(isNoteExpanded ? palette.accent : palette.mutedInk)
                                .frame(width: 28, height: 28)
                                .editorialMinTapTarget()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isNoteExpanded ? "收起堆状态说明" : "查看堆状态详情")
                        .accessibilityHint(note)
                    }
                }

                if isNoteExpanded, let note = trimmedNote {
                    EditorialInlineText(
                        note,
                        font: EditorialFonts.scaledCode(12, scale: fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12,
                        lineSpacing: 3.5,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, isCompact ? 14 : 20)
            .padding(.vertical, 8)
            .background(palette.codeHeader.opacity(palette.isDark ? 0.22 : 0.26))
            .onChange(of: heapNote) { _, _ in
                if isNoteExpanded { isNoteExpanded = false }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(combinedAccessibilityLabel)
        }
    }

    // MARK: - Deterministic Heap Note & Rule Kind Parser

    static func parseChips(heapNote: String?, ruleKind: String, isFinalStep: Bool) -> [MeterChip] {
        let kind = ruleKind.lowercased()
        let note = heapNote ?? ""
        let lower = note.lowercased()
        var out: [MeterChip] = []

        if let count = extractThunkCount(from: note) {
            out.append(count > 0
                ? MeterChip(id: "thunk-n", icon: "hourglass", compactLabel: "×\(count)", regularLabel: "Thunk ×\(count)", tone: count >= 3 ? .fault : .warning, dashedBorder: true, accessibilityText: "挂起 Thunk 深度 \(count)")
                : MeterChip(id: "thunk-0", icon: "bolt.fill", compactLabel: "0 挂起", regularLabel: "零挂起", tone: .verified, dashedBorder: false, accessibilityText: "无挂起 Thunk"))
        } else if kind == "thunk" || note.contains("待算小包") || note.contains("休眠") || note.contains("挂起") || lower.contains("thunk") {
            out.append(MeterChip(id: "thunk", icon: "hourglass", compactLabel: "Thunk", regularLabel: "Thunk 挂起", tone: .warning, dashedBorder: true, accessibilityText: "Thunk 挂起"))
        }

        if kind == "share" || note.contains("共享") || note.contains("缓存") || note.contains("覆写") || note.contains("省下") || note.contains("省了") {
            out.append(MeterChip(id: "share", icon: "arrow.left.arrow.right", compactLabel: "共享", regularLabel: "共享缓存", tone: .accent, dashedBorder: false, accessibilityText: "图归约共享缓存"))
        }

        if kind == "shortcircuit" || note.contains("短路") || note.contains("扔掉") || note.contains("从未计算") {
            out.append(MeterChip(id: "short", icon: "scissors", compactLabel: "短路", regularLabel: "惰性短路", tone: .accent, dashedBorder: false, accessibilityText: "惰性短路跳过"))
        }

        if note.contains("O(1)") {
            out.append(MeterChip(id: "o1", icon: "memorychip", compactLabel: "O(1)", regularLabel: "O(1) 空间", tone: .verified, dashedBorder: false, accessibilityText: "常数空间 O(1)"))
        } else if note.contains("O(n)") {
            out.append(MeterChip(id: "on", icon: "memorychip", compactLabel: "O(n)", regularLabel: "O(n) 栈深", tone: .fault, dashedBorder: false, accessibilityText: "线性空间 O(n)"))
        }

        if isFinalStep || kind == "normal" || kind == "nf" {
            out.append(MeterChip(id: "nf", icon: "checkmark", compactLabel: "NF", regularLabel: "范式 NF", tone: .verified, dashedBorder: false, accessibilityText: "已达范式 NF"))
        } else if kind == "whnf" || kind == "strict" || lower.contains("whnf") || note.contains("已就绪") {
            out.append(MeterChip(id: "whnf", icon: "checkmark", compactLabel: "WHNF", regularLabel: "弱头范式", tone: .verified, dashedBorder: false, accessibilityText: "已达弱头范式 WHNF"))
        }

        if out.isEmpty, let note = heapNote, !note.isEmpty {
            out.append(MeterChip(id: "heap", icon: "memorychip", compactLabel: "堆状态", regularLabel: "堆与求值", tone: .neutral, dashedBorder: false, accessibilityText: "堆与求值状态：\(note)"))
        }
        return out
    }

    private static func extractThunkCount(from note: String) -> Int? {
        for anchor in ["层数：", "栈深度：", "待算草稿：", "攒下 ", "挂起 "] {
            guard let range = note.range(of: anchor) else { continue }
            let segment = String(note[range.upperBound...]).components(separatedBy: CharacterSet(charactersIn: "·，。；\n")).first ?? ""
            if let arrow = segment.range(of: "→"), let val = firstInteger(in: String(segment[arrow.upperBound...])) { return val }
            if let val = firstInteger(in: segment) { return val }
        }
        return nil
    }

    private static func firstInteger(in text: String) -> Int? {
        var digits = ""
        for ch in text {
            if ch.isNumber { digits.append(ch) } else if !digits.isEmpty { break }
        }
        return digits.isEmpty ? nil : Int(digits)
    }
}

// MARK: - Compact 3-Icon Reduct Fading Toggle (Graph / Mixed / Code)

/// Ultra-compact 3-icon fading selector placed directly at the Compact iPhone stage top-right.
struct CompactReductFadingIconToggle: View, Equatable {
    let selection: ReductFadingLevel
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onSelect: (ReductFadingLevel) -> Void

    internal init(
        selection: ReductFadingLevel,
        palette: EditorialPalette,
        reduceMotion: Bool,
        onSelect: @escaping (ReductFadingLevel) -> Void
    ) {
        self.selection = selection
        self.palette = palette
        self.reduceMotion = reduceMotion
        self.onSelect = onSelect
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selection == rhs.selection && lhs.palette == rhs.palette && lhs.reduceMotion == rhs.reduceMotion
    }

    private func iconName(for level: ReductFadingLevel) -> String {
        switch level {
        case .visual: return "square.grid.2x2"
        case .hybrid: return "rectangle.split.2x1"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }

    private func accessibilityId(for level: ReductFadingLevel) -> String {
        switch level {
        case .visual: return "reduction_fading_visual"
        case .hybrid: return "reduction_fading_hybrid"
        case .code: return "reduction_fading_code"
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ReductFadingLevel.allCases) { level in
                let isSelected = selection == level
                Button {
                    StudioHaptics.selection()
                    onSelect(level)
                } label: {
                    Image(systemName: iconName(for: level))
                        .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                        .frame(width: 30, height: 26)
                        .background(Capsule(style: .continuous).fill(isSelected ? palette.elevatedSurface : Color.clear))
                        .frame(
                            minWidth: EditorialMetrics.minTapTarget,
                            minHeight: EditorialMetrics.minTapTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(level.title)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier(accessibilityId(for: level))
            }
        }
        .padding(2.5)
        .background(Capsule(style: .continuous).fill(palette.linen))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.6))
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.84), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("切换表达式视图")
    }
}
