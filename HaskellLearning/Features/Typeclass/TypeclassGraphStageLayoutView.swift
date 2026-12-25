import SwiftUI

// MARK: - Full-Bleed Architectural Graph Stage & Floating Dock Layout

extension TypeclassGraphStageHost {
    @ViewBuilder
    func graphStudioStage(
        isGraphActive: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        progressSignature: String
    ) -> some View {
        if dataset.nodes.isEmpty {
            ContentUnavailableView(
                "正在铺开 Typeclassopedia 地图",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("核心类型类节点与亲戚关系马上就绪～")
            )
        } else if useCompactGraphLayout && !showFullscreenGraphCanvas {
            // Layer 1 Compact Default (Plan §2.2): 「今日地图」
            TypeclassCompactCuratedNodesView(
                dataset: dataset,
                nodeProgressStates: nodeProgressStates,
                onSelectNodeAndOpenSheet: { nodeId in
                    selectNode(nodeId, focusOnCanvas: false, forceCenter: false)
                    openDetailSheet()
                },
                onOpenClusterCanvas: { clusterId, focusNodeId in
                    openCompactClusterCanvas(clusterId: clusterId, focusNodeId: focusNodeId)
                },
                onOpenSpineCanvas: {
                    openCompactSpineCanvas()
                },
                onSwitchToTypedHoles: {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                    }
                }
            )
        } else if let layout = resolvedLayout {
            let isSheetOpen = presentedSheet != nil
            let isCompactLandscape = verticalSizeClass == .compact

            if useCompactGraphLayout && isCompactLandscape {
                // Layer 2 Compact Landscape Cluster / Spine Canvas:
                // Clean VStack keeps top switcher+camera bar above canvas and slim specimen card below
                // so the canvas itself has 0 overlapping chrome and fits horizontally with zero clipping.
                VStack(spacing: 0) {
                    if !isSheetOpen {
                        VStack(spacing: 0) {
                            HStack(spacing: 6) {
                                TypeclassCompactClusterSwitcherBar(
                                    dataset: dataset,
                                    activeTarget: compactCanvasTarget,
                                    slimLandscape: true,
                                    onBackToTodayMap: {
                                        exitFullscreenGraphCanvas()
                                    },
                                    onSelectTarget: { nextTarget in
                                        selectCompactCanvasTarget(nextTarget)
                                    }
                                )

                                TypeclassCompactCanvasTopPill(
                                    title: "Holes",
                                    systemImage: "questionmark.square.dashed",
                                    isAccent: true,
                                    slim: true,
                                    accessibilityIdentifier: "typeclass_landscape_switch_holes"
                                ) {
                                    var tx = Transaction()
                                    tx.disablesAnimations = true
                                    withTransaction(tx) {
                                        store.typeclassSubmode = .typedHoles
                                    }
                                }

                                TypeclassCompactMobileCameraBar(
                                    layout: layout,
                                    camera: camera,
                                    showConceptualEdges: $showConceptualEdges,
                                    slimLandscape: true
                                )
                            }
                            .padding(.trailing, 10)
                            .background(palette.canvas)

                            HairlineDivider()
                        }
                    }

                    TypeclassGraphStageView(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: showConceptualEdges,
                        isGraphActive: isGraphActive,
                        nodeProgressStates: nodeProgressStates,
                        progressSignature: progressSignature,
                        onTapNode: { nodeId in
                            handleNodeTap(nodeId)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if !isSheetOpen {
                        TypeclassCompactMobileSpecimenCard(
                            isSheetOpen: isSheetOpen,
                            slimLandscape: true,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .padding(.horizontal, 12)
                        .padding(.top, 5)
                        .padding(.bottom, 6)
                        .background(palette.canvas)
                        .overlay(alignment: .top) {
                            HairlineDivider()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if useCompactGraphLayout {
                // Layer 2 Compact Portrait / Narrow iPad Split View (< 600pt) Cluster / Spine Canvas:
                // Clean VStack puts switcher bar above canvas and tactile camera + specimen dock below
                // so the canvas centers truly in its exact frame with zero duplicate inset and zero clipping.
                VStack(spacing: 0) {
                    if !isSheetOpen {
                        VStack(spacing: 0) {
                            TypeclassCompactClusterSwitcherBar(
                                dataset: dataset,
                                activeTarget: compactCanvasTarget,
                                slimLandscape: false,
                                onBackToTodayMap: {
                                    exitFullscreenGraphCanvas()
                                },
                                onSelectTarget: { nextTarget in
                                    selectCompactCanvasTarget(nextTarget)
                                }
                            )

                            HairlineDivider()
                        }
                    }

                    TypeclassGraphStageView(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: showConceptualEdges,
                        isGraphActive: isGraphActive,
                        nodeProgressStates: nodeProgressStates,
                        progressSignature: progressSignature,
                        onTapNode: { nodeId in
                            handleNodeTap(nodeId)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if !isSheetOpen {
                        VStack(spacing: 8) {
                            TypeclassCompactMobileCameraBar(
                                layout: layout,
                                camera: camera,
                                showConceptualEdges: $showConceptualEdges,
                                slimLandscape: false
                            )

                            TypeclassCompactMobileSpecimenCard(
                                isSheetOpen: isSheetOpen,
                                slimLandscape: false,
                                onOpenDetailSheet: { openDetailSheet() }
                            )
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .background(palette.canvas)
                        .overlay(alignment: .top) {
                            HairlineDivider()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Regular iPad Full-Bleed 28-Node 5-Cluster Spatial DAG (100% preserved)
                // + Step 4 top floating 5-cluster quick chips synced with sidebar filter
                ZStack {
                    TypeclassGraphStageView(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: showConceptualEdges,
                        isGraphActive: isGraphActive,
                        nodeProgressStates: nodeProgressStates,
                        progressSignature: progressSignature,
                        onTapNode: { nodeId in
                            handleNodeTap(nodeId)
                        }
                    )
                    .ignoresSafeArea(edges: .bottom)

                    // Top floating 5-Cluster Quick Chip Bar (`全部 28` + 5 clusters)
                    VStack {
                        TypeclassRegularClusterChipBar(
                            dataset: dataset,
                            selectedClusterFilter: studio.selectedClusterFilter,
                            onSelectCluster: { newFilter in
                                selectRegularClusterFilter(newFilter)
                            }
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .frame(maxWidth: .infinity, alignment: .center)

                        Spacer(minLength: 0)
                    }
                    .opacity(isSheetOpen ? 0 : 1)
                    .allowsHitTesting(!isSheetOpen)
                    .accessibilityHidden(isSheetOpen)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                        value: isSheetOpen
                    )

                    // Floating Spatial Specimen Card + Camera Control Pill (smooth weighted spring hide/reveal with sheet)
                    VStack {
                        Spacer(minLength: 0)
                        floatingBottomDock(layout: layout, isSheetOpen: isSheetOpen)
                    }
                    .opacity(isSheetOpen ? 0 : 1)
                    .offset(y: reduceMotion ? 0 : (isSheetOpen ? 22 : 0))
                    .scaleEffect(reduceMotion ? 1.0 : (isSheetOpen ? 0.96 : 1.0), anchor: .bottom)
                    .allowsHitTesting(!isSheetOpen)
                    .accessibilityHidden(isSheetOpen)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                        value: isSheetOpen
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            // Cold layout computing off-main-thread (< 8ms); zero main-thread block on early cold tap
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Floating Spatial Specimen Dock + Camera Pill (Single-Tier Width Routing — Zero Multi-Glass Cloning)

    @ViewBuilder
    private func floatingBottomDock(layout: PrecomputedTypeclassLayout, isSheetOpen: Bool) -> some View {
        let isCompactLandscape = verticalSizeClass == .compact
        let isCompactPortrait = !isCompactLandscape && (stageWidth == 0 || horizontalSizeClass == .compact || stageWidth < 600)

        if isCompactLandscape {
            // Compact Landscape (iPhone landscape): slim 1-row dock preserving generous vertical graph canvas room
            HStack(alignment: .center, spacing: 8) {
                TypeclassCompactMobileSpecimenCard(
                    isSheetOpen: isSheetOpen,
                    slimLandscape: true,
                    onOpenDetailSheet: { openDetailSheet() }
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                TypeclassCompactMobileCameraBar(
                    layout: layout,
                    camera: camera,
                    showConceptualEdges: $showConceptualEdges,
                    slimLandscape: true
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        } else if isCompactPortrait {
            // Compact Portrait (iPhone SE / iPhone 18 Pro / narrow split): Craft × Duolingo 2-row tactile dock
            // strictly clamped to viewport width with ZERO `.fixedSize` overflow or left/right clipping.
            VStack(spacing: 10) {
                TypeclassCompactMobileCameraBar(
                    layout: layout,
                    camera: camera,
                    showConceptualEdges: $showConceptualEdges,
                    slimLandscape: false
                )

                TypeclassCompactMobileSpecimenCard(
                    isSheetOpen: isSheetOpen,
                    slimLandscape: false,
                    onOpenDetailSheet: { openDetailSheet() }
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        } else {
            // iPad Regular Workspace (100% preserved)
            let availableWidth = max(stageWidth - 32, 240)
            let isLargeScale = (fontScale == .large || fontScale == .extraLarge)
            let cameraPillBudget: CGFloat = isLargeScale ? 366 : 344
            let wideCardCeiling: CGFloat = isLargeScale ? 548 : 504
            let wideCardMax: CGFloat = min(wideCardCeiling, max(isLargeScale ? 464 : 420, availableWidth - cameraPillBudget - 16))
            let medCardMax: CGFloat = isLargeScale ? 412 : 380

            let dockContent = Group {
                if availableWidth >= 780 {
                    // 1. Wide (Full-bleed portrait >= 812pt & Landscape): Specimen Card leading + full-label Camera Pill trailing
                    HStack(alignment: .bottom, spacing: 10) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: false,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(minWidth: 356, idealWidth: wideCardMax, maxWidth: wideCardMax, alignment: .leading)

                        Spacer(minLength: 6)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: false,
                            iconOnlyConceptual: false
                        )
                    }
                } else if availableWidth >= 650 {
                    // 2. Medium (~682pt...811pt): Compact Specimen Card leading + icon-led Camera Pill trailing
                    HStack(alignment: .bottom, spacing: 8) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: true,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(minWidth: 304, idealWidth: medCardMax - 18, maxWidth: medCardMax, alignment: .leading)

                        Spacer(minLength: 6)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: true,
                            iconOnlyConceptual: false
                        )
                    }
                } else if availableWidth >= 390 {
                    // 3. Narrow Split / Sidebar Open (~422pt...681pt): Clean vertical stack with 12pt glass-halo clearance
                    VStack(alignment: .trailing, spacing: 12) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: false,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: false,
                            iconOnlyConceptual: false
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    // 4. Compact Slide Over (< 422pt): Compact Specimen Card + compact icon-only Camera Pill with 12pt clearance
                    VStack(alignment: .trailing, spacing: 12) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: true,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: true,
                            iconOnlyConceptual: true
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)

            if #available(iOS 26.0, *), !reduceTransparency {
                GlassEffectContainer(spacing: 16) {
                    dockContent
                }
            } else {
                dockContent
            }
        }
    }
}
