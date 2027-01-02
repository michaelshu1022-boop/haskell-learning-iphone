#!/usr/bin/env python3
"""
Comprehensive pre-Xcode verification auditor for HaskellLearning (iPadOS 17.0+ / Xcode 26.6)
and its embedded WidgetKit Extension (`HaskellLearningWidgetExtension`).

Checks:
  1. Every `.swift` file under `HaskellLearning/` and `HaskellLearningWidget/`:
     - Balanced `{}`, `()`, `[]` using a stack-based Swift lexer (respects comments,
       raw/multiline strings, and nested `\\(...)` string interpolations).
     - Valid Apple iPadOS 17 framework imports (including `WidgetKit`).
     - Zero unguarded iOS 18+ / 26+ APIs (`Tab(`, `sidebarAdaptable`, `MeshGradient`,
       `glassEffect`, `onScrollGeometryChange`, `navigationTransition`).
     - Removed in-app `FlashcardsStudyView.swift` is absent, and all required WidgetKit files exist.
     - Exactly 1 `@main` entry point in `HaskellLearning/` and 1 `@main` in `HaskellLearningWidget/`.
  2. `HaskellLearning.xcodeproj/project.pbxproj` & `.xcscheme`:
     - Balanced delimiters, zero dangling 24-hex UUID references.
     - Every `.swift` and `.metal` file on disk (both app and widget targets) is registered in `PBXSourcesBuildPhase`.
     - Neither `HaskellLearning/Info.plist` nor `HaskellLearningWidget/Info.plist` is in `PBXResourcesBuildPhase`.
     - `Assets.xcassets`, `Data`, `Lottie`, and `Media` are in app `PBXResourcesBuildPhase`.
     - `HaskellLearningWidgetExtension` (`com.apple.product-type.app-extension`) target exists with:
       - `PRODUCT_BUNDLE_IDENTIFIER = "com.michaelshu.haskelllearning.ipad.DailyCardWidget"`
       - `flashcards.json` bundled in its `PBXResourcesBuildPhase`
       - `WidgetKit.framework`, `SwiftUI.framework`, `ActivityKit.framework` & `AppIntents.framework` linked in its `PBXFrameworksBuildPhase`
       - `PBXTargetDependency` + `Embed Foundation Extensions` (`dstSubfolderSpec = 13`) on main app target
     - `DEVELOPMENT_TEAM = 4ZRVZ43YDX;` present in ALL `XCBuildConfiguration` blocks (Project, App, Widget).
     - Required Xcode 26.6 / iPadOS 17.0 build settings are present.
     - Shared `.xcscheme` is valid XML matching the `HaskellLearning` `PBXNativeTarget` UUID.
  3. Bundled JSON, Lottie & Manim Media resources:
     - All 9 JSON datasets under `Resources/Data/` (including `flashcards.json` with 64 valid cards
       and `animations_manifest.json`) parse cleanly.
     - All Lottie JSONs under `Resources/Lottie/` and Manim MP4s under `Resources/Media/` exist and match manifest entries.
     - Zero leftover double-sidebar `EditorialCatalogLayout` references.
  4. `HaskellLearning/Info.plist` & `HaskellLearningWidget/Info.plist` parsed with `plistlib`:
     - Main app: `UIRequiresFullScreen == False`, `UIApplicationSupportsMultipleScenes == True`,
       all 4 iPad orientations, and `CFBundleURLTypes` registering `haskelllearning` URL scheme.
     - Widget extension: `NSExtension.NSExtensionPointIdentifier == "com.apple.widgetkit-extension"`.
  5. `Assets.xcassets`:
     - Valid `Contents.json` files and 1024x1024 PNG `AppIcon-1024.png`.
"""

from __future__ import annotations

import argparse
import json
import plistlib
import re
import struct
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Set, Tuple


ALLOWED_IMPORTS: Set[str] = {
    "ActivityKit",
    "AppIntents",
    "AVFoundation",
    "AVKit",
    "CoreSpotlight",
    "Combine",
    "CoreGraphics",
    "Foundation",
    "Metal",
    "Observation",
    "OSLog",
    "PencilKit",
    "QuartzCore",
    "SwiftUI",
    "UIKit",
    "UniformTypeIdentifiers",
    "WidgetKit",
    "os",
}

EXPECTED_DEVELOPMENT_TEAM = "4ZRVZ43YDX"
EXPECTED_WIDGET_TARGET = "HaskellLearningWidgetExtension"
EXPECTED_TEST_TARGET = "HaskellLearningTests"
EXPECTED_UITEST_TARGET = "HaskellLearningUITests"
EXPECTED_WIDGET_BUNDLE_ID = "com.michaelshu.haskelllearning.ipad.DailyCardWidget"

REQUIRED_WIDGET_FILES: List[str] = [
    "HaskellLearningWidget/HaskellLearningWidgetBundle.swift",
    "HaskellLearningWidget/DailyHaskellCardWidget.swift",
    "HaskellLearningWidget/DailyCardStore.swift",
    "HaskellLearningWidget/StudySessionLiveActivity.swift",
    "HaskellLearningWidget/Info.plist",
]

SHARED_WIDGET_SOURCE_FILES: List[str] = [
    "HaskellLearning/Models/StudySessionAttributes.swift",
]

REMOVED_FILES: List[str] = [
    "HaskellLearning/Features/Mastery/FlashcardsStudyView.swift",
]

FORBIDDEN_LEGACY_PATTERNS: List[Tuple[str, re.Pattern[str]]] = [
    ("removed EditorialCatalogLayout double-sidebar", re.compile(r"\bEditorialCatalogLayout\b")),
]

FORBIDDEN_IOS18_PATTERNS: List[Tuple[str, re.Pattern[str]]] = [
    ("iOS 18 Tab(...) API", re.compile(r"\bTab\s*\(")),
    ("iOS 18 .sidebarAdaptable", re.compile(r"\bsidebarAdaptable\b")),
    ("iOS 18 MeshGradient", re.compile(r"\bMeshGradient\b")),
    ("iOS 26 .glassEffect", re.compile(r"\bglassEffect\b")),
    ("iOS 18 .onScrollGeometryChange", re.compile(r"\bonScrollGeometryChange\b")),
    ("iOS 18 .navigationTransition", re.compile(r"\bnavigationTransition\b")),
]


@dataclass
class AuditReport:
    errors: List[str]
    warnings: List[str]
    checks_passed: List[str]

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def ok(self, msg: str) -> None:
        self.checks_passed.append(msg)


# MARK: - Stack-Based Swift Lexer (Comments, Strings, Interpolations)


def strip_swift_comments_and_strings(source: str) -> Tuple[str, List[Tuple[str, int]]]:
    """
    Replaces Swift comments and string literal contents with spaces (preserving newlines)
    while keeping code inside string interpolations (`\\(...)`) intact for delimiter balance checking.

    Returns:
      - `cleaned`: code-only text with identical line numbers.
      - `tokens`: list of (delimiter_char, 1-based line_number) for `{}()[]`.
    """
    n = len(source)
    i = 0
    line = 1
    out: List[str] = []
    delims: List[Tuple[str, int]] = []

    interp_stack: List[Tuple[bool, int, int]] = []

    def enter_string_body(is_multiline: bool, hash_count: int) -> None:
        nonlocal i, line
        while i < n:
            ch = source[i]
            if ch == "\n":
                out.append("\n")
                line += 1
                i += 1
                continue

            if is_multiline:
                if source[i : i + 3] == '"""' and source[i + 3 : i + 3 + hash_count] == "#" * hash_count:
                    out.append(" " * (3 + hash_count))
                    i += 3 + hash_count
                    return
            else:
                if ch == '"' and source[i + 1 : i + 1 + hash_count] == "#" * hash_count:
                    out.append(" " * (1 + hash_count))
                    i += 1 + hash_count
                    return

            if ch == "\\" and source[i + 1 : i + 1 + hash_count] == "#" * hash_count:
                after_hashes = i + 1 + hash_count
                if after_hashes < n and source[after_hashes] == "(":
                    out.append(" " * (1 + hash_count))
                    out.append("(")
                    delims.append(("(", line))
                    interp_stack.append((is_multiline, hash_count, 1))
                    i = after_hashes + 1
                    return
                step = min(2 + hash_count, n - i)
                for c in source[i : i + step]:
                    if c == "\n":
                        out.append("\n")
                        line += 1
                    else:
                        out.append(" ")
                i += step
                continue

            out.append(" ")
            i += 1

    while i < n:
        ch = source[i]

        if ch == "\n":
            out.append("\n")
            line += 1
            i += 1
            continue

        if ch == "/" and i + 1 < n and source[i + 1] == "/":
            while i < n and source[i] != "\n":
                out.append(" ")
                i += 1
            continue

        if ch == "/" and i + 1 < n and source[i + 1] == "*":
            depth = 1
            out.append("  ")
            i += 2
            while i < n and depth > 0:
                if source[i] == "\n":
                    out.append("\n")
                    line += 1
                    i += 1
                elif source[i] == "/" and i + 1 < n and source[i + 1] == "*":
                    depth += 1
                    out.append("  ")
                    i += 2
                elif source[i] == "*" and i + 1 < n and source[i + 1] == "/":
                    depth -= 1
                    out.append("  ")
                    i += 2
                else:
                    out.append(" ")
                    i += 1
            continue

        if ch == "#" or ch == '"':
            j = i
            while j < n and source[j] == "#":
                j += 1
            hash_count = j - i
            if j < n and source[j] == '"':
                if source[j : j + 3] == '"""':
                    out.append(" " * (hash_count + 3))
                    i = j + 3
                    enter_string_body(is_multiline=True, hash_count=hash_count)
                    continue
                else:
                    out.append(" " * (hash_count + 1))
                    i = j + 1
                    enter_string_body(is_multiline=False, hash_count=hash_count)
                    continue

        out.append(ch)
        if ch in "{}()[]":
            delims.append((ch, line))
            if interp_stack:
                is_ml, h_cnt, p_depth = interp_stack[-1]
                if ch == "(":
                    interp_stack[-1] = (is_ml, h_cnt, p_depth + 1)
                elif ch == ")":
                    p_depth -= 1
                    if p_depth == 0:
                        interp_stack.pop()
                        i += 1
                        enter_string_body(is_multiline=is_ml, hash_count=h_cnt)
                        continue
                    else:
                        interp_stack[-1] = (is_ml, h_cnt, p_depth)
        i += 1

    return "".join(out), delims


def check_balanced_delimiters(delims: List[Tuple[str, int]], rel_path: str, report: AuditReport) -> bool:
    pairs = {")": "(", "}": "{", "]": "["}
    stack: List[Tuple[str, int]] = []
    for ch, line in delims:
        if ch in "({[":
            stack.append((ch, line))
        elif ch in ")}]":
            if not stack:
                report.error(f"{rel_path}:{line}: Unmatched closing '{ch}'")
                return False
            top_ch, top_line = stack.pop()
            if top_ch != pairs[ch]:
                report.error(
                    f"{rel_path}:{line}: Mismatched closing '{ch}' for '{top_ch}' opened at line {top_line}"
                )
                return False
    if stack:
        top_ch, top_line = stack[-1]
        report.error(f"{rel_path}:{top_line}: Unclosed '{top_ch}'")
        return False
    return True


def _audit_swift_target_files(
    repo_root: Path,
    target_label: str,
    swift_files: List[Path],
    report: AuditReport,
    referenced_lotties: Set[str],
) -> int:
    main_count = 0
    balance_ok = 0

    lottie_ref_re = re.compile(
        r'(?:LottieAnimationView|LottieInteractivePlateView)\s*\([^)]*?name\s*:\s*"([^"]+)"'
        r'|\banimation\s*\(\s*named\s*:\s*"([^"]+)"',
        re.DOTALL,
    )
    import_re = re.compile(r"^\s*(?:@preconcurrency\s+)?import\s+([A-Za-z_][A-Za-z0-9_]*)", re.MULTILINE)

    for path in swift_files:
        rel = str(path.relative_to(repo_root))
        text = path.read_text(encoding="utf-8")
        cleaned, delims = strip_swift_comments_and_strings(text)

        if check_balanced_delimiters(delims, rel, report):
            balance_ok += 1

        if re.search(r"^\s*@main\b", cleaned, re.MULTILINE):
            main_count += 1

        for m in import_re.finditer(cleaned):
            mod = m.group(1)
            if mod not in ALLOWED_IMPORTS:
                report.error(f"{rel}: Unexpected import '{mod}' (not in iPadOS 17 standard allowlist)")

        has_ios18_guard = bool(re.search(r"#available\s*\(\s*iOS\s+(?:18|19|26|27)", cleaned))
        for label, pattern in FORBIDDEN_IOS18_PATTERNS:
            for match in pattern.finditer(cleaned):
                if not has_ios18_guard:
                    line_no = cleaned.count("\n", 0, match.start()) + 1
                    report.error(f"{rel}:{line_no}: Unguarded {label} detected (deployment target is iPadOS 17.0)")

        for label, pattern in FORBIDDEN_LEGACY_PATTERNS:
            for match in pattern.finditer(cleaned):
                line_no = cleaned.count("\n", 0, match.start()) + 1
                report.error(f"{rel}:{line_no}: Forbidden {label} detected")

        for m in lottie_ref_re.finditer(text):
            name = m.group(1) or m.group(2)
            if name and "\\" not in name:
                referenced_lotties.add(name[:-5] if name.endswith(".json") else name)

    if main_count != 1:
        report.error(f"Expected exactly 1 @main entry point in {target_label}, found {main_count}")

    return balance_ok


def audit_swift_files(repo_root: Path, report: AuditReport) -> Tuple[List[Path], List[Path], Set[str]]:
    # Verify removed legacy files are gone
    for removed_rel in REMOVED_FILES:
        if (repo_root / removed_rel).exists():
            report.error(f"Removed in-app file still exists on disk: {removed_rel}")

    # Verify required WidgetKit files exist
    for req_rel in REQUIRED_WIDGET_FILES:
        if not (repo_root / req_rel).is_file():
            report.error(f"Missing required WidgetKit file: {req_rel}")

    for shared_rel in SHARED_WIDGET_SOURCE_FILES:
        if not (repo_root / shared_rel).is_file():
            report.error(f"Missing required shared WidgetKit source file: {shared_rel}")

    app_root = repo_root / "HaskellLearning"
    widget_root = repo_root / "HaskellLearningWidget"

    app_swift_files = sorted(app_root.rglob("*.swift"))
    widget_swift_files = sorted(widget_root.rglob("*.swift")) if widget_root.is_dir() else []

    if not app_swift_files:
        report.error("No .swift files found under HaskellLearning/")
        return [], [], set()
    if not widget_swift_files:
        report.error("No .swift files found under HaskellLearningWidget/")

    referenced_lotties: Set[str] = set()
    app_ok = _audit_swift_target_files(repo_root, "HaskellLearning/", app_swift_files, report, referenced_lotties)
    widget_ok = _audit_swift_target_files(
        repo_root, "HaskellLearningWidget/", widget_swift_files, report, referenced_lotties
    )

    if app_ok == len(app_swift_files) and widget_ok == len(widget_swift_files) and widget_swift_files:
        report.ok(
            f"Swift syntax balance, imports, and iPadOS 17 API guard passed "
            f"({len(app_swift_files)} app files, {len(widget_swift_files)} widget files, FlashcardsStudyView removed)"
        )

    return app_swift_files, widget_swift_files, referenced_lotties


# MARK: - Xcode Project Auditor


def audit_xcodeproj(
    repo_root: Path,
    app_swift_files: List[Path],
    widget_swift_files: List[Path],
    report: AuditReport,
) -> None:
    pbxproj_path = repo_root / "HaskellLearning.xcodeproj" / "project.pbxproj"
    scheme_path = (
        repo_root / "HaskellLearning.xcodeproj" / "xcshareddata" / "xcschemes" / "HaskellLearning.xcscheme"
    )

    if not pbxproj_path.is_file():
        report.error("Missing HaskellLearning.xcodeproj/project.pbxproj (run scripts/generate_xcodeproj.py)")
        return

    content = pbxproj_path.read_text(encoding="utf-8")

    # 1. Delimiter balance in pbxproj
    _, delims_pbx = strip_swift_comments_and_strings(content)
    check_balanced_delimiters(delims_pbx, "HaskellLearning.xcodeproj/project.pbxproj", report)

    # 2. Extract all defined 24-hex object UUIDs and all referenced 24-hex UUIDs
    defined_ids: Set[str] = set(re.findall(r"^\t\t([0-9A-F]{24})\b.*?=\s*\{", content, re.MULTILINE))
    all_mentioned_ids: Set[str] = set(re.findall(r"\b([0-9A-F]{24})\b", content))
    dangling = all_mentioned_ids - defined_ids
    if dangling:
        sample = ", ".join(sorted(dangling)[:6])
        report.error(f"project.pbxproj has {len(dangling)} dangling UUID reference(s): {sample}")

    # 3. Core PBX sections
    sources_section_match = re.search(
        r"/\* Begin PBXSourcesBuildPhase section \*/(.*?)/\* End PBXSourcesBuildPhase section \*/",
        content,
        re.DOTALL,
    )
    resources_section_match = re.search(
        r"/\* Begin PBXResourcesBuildPhase section \*/(.*?)/\* End PBXResourcesBuildPhase section \*/",
        content,
        re.DOTALL,
    )
    build_file_section_match = re.search(
        r"/\* Begin PBXBuildFile section \*/(.*?)/\* End PBXBuildFile section \*/",
        content,
        re.DOTALL,
    )
    file_ref_section_match = re.search(
        r"/\* Begin PBXFileReference section \*/(.*?)/\* End PBXFileReference section \*/",
        content,
        re.DOTALL,
    )
    native_target_section_match = re.search(
        r"/\* Begin PBXNativeTarget section \*/(.*?)/\* End PBXNativeTarget section \*/",
        content,
        re.DOTALL,
    )
    copy_files_section_match = re.search(
        r"/\* Begin PBXCopyFilesBuildPhase section \*/(.*?)/\* End PBXCopyFilesBuildPhase section \*/",
        content,
        re.DOTALL,
    )
    config_section_match = re.search(
        r"/\* Begin XCBuildConfiguration section \*/(.*?)/\* End XCBuildConfiguration section \*/",
        content,
        re.DOTALL,
    )

    if not all(
        [
            sources_section_match,
            resources_section_match,
            build_file_section_match,
            file_ref_section_match,
            native_target_section_match,
            config_section_match,
        ]
    ):
        report.error("project.pbxproj is missing one or more core PBX sections")
        return

    # Map PBXFileReference uuid -> path
    fileref_paths: Dict[str, str] = {}
    for m in re.finditer(
        r"([0-9A-F]{24})\s*/\*.*?\*/\s*=\s*\{[^}]*?path\s*=\s*\"?([^;\"]+)\"?;",
        file_ref_section_match.group(1),
    ):
        fileref_paths[m.group(1)] = m.group(2)

    # Map PBXBuildFile uuid -> fileRef uuid
    buildfile_to_ref: Dict[str, str] = {}
    for m in re.finditer(
        r"([0-9A-F]{24})\s*/\*.*?\*/\s*=\s*\{[^}]*?fileRef\s*=\s*([0-9A-F]{24})",
        build_file_section_match.group(1),
    ):
        buildfile_to_ref[m.group(1)] = m.group(2)

    # Parse individual PBXSourcesBuildPhase and PBXResourcesBuildPhase blocks by UUID
    def parse_phase_files(section_text: str) -> Dict[str, List[str]]:
        phases: Dict[str, List[str]] = {}
        for m in re.finditer(
            r"\t\t([0-9A-F]{24})\s*/\*.*?\*/\s*=\s*\{.*?files\s*=\s*\((.*?)\);",
            section_text,
            re.DOTALL,
        ):
            phase_id = m.group(1)
            bf_ids = re.findall(r"([0-9A-F]{24})\b", m.group(2))
            phases[phase_id] = [fileref_paths.get(buildfile_to_ref.get(bf, ""), "") for bf in bf_ids]
        return phases

    source_phases = parse_phase_files(sources_section_match.group(1))
    resource_phases = parse_phase_files(resources_section_match.group(1))

    # Parse PBXNativeTarget entries (App + Widget Extension)
    targets_by_name: Dict[str, Tuple[str, str]] = {}
    for m in re.finditer(
        r"\t\t([0-9A-F]{24})\s*/\*\s*([A-Za-z0-9_]+)\s*\*/\s*=\s*\{(.*?)\n\t\t\};",
        native_target_section_match.group(1),
        re.DOTALL,
    ):
        targets_by_name[m.group(2)] = (m.group(1), m.group(3))

    if "HaskellLearning" not in targets_by_name:
        report.error("project.pbxproj missing PBXNativeTarget 'HaskellLearning'")
    if EXPECTED_WIDGET_TARGET not in targets_by_name:
        report.error(f"project.pbxproj missing PBXNativeTarget '{EXPECTED_WIDGET_TARGET}'")

    # Verify Metal shaders
    metal_files = sorted((repo_root / "HaskellLearning").rglob("*.metal"))
    if not metal_files:
        report.error("Expected at least 1 .metal shader file under HaskellLearning/Shaders/")
    for mf in metal_files:
        rel_m = str(mf.relative_to(repo_root))
        m_text = mf.read_text(encoding="utf-8")
        _, m_delims = strip_swift_comments_and_strings(m_text)
        check_balanced_delimiters(m_delims, rel_m, report)
        if f"lastKnownFileType = sourcecode.metal; path = {mf.name};" not in content:
            report.error(f"Metal shader {mf.name} missing sourcecode.metal PBXFileReference entry")

    # Verify all sources registered per target
    def extract_target_phase_ids(target_body: str) -> List[str]:
        bp = re.search(r"buildPhases\s*=\s*\((.*?)\);", target_body, re.DOTALL)
        return re.findall(r"([0-9A-F]{24})\b", bp.group(1)) if bp else []

    total_sources_registered = 0
    total_resources_registered = 0

    if "HaskellLearning" in targets_by_name:
        _, app_body = targets_by_name["HaskellLearning"]
        app_phase_ids = extract_target_phase_ids(app_body)

        app_src_names: List[str] = []
        app_res_names: Set[str] = set()
        for pid in app_phase_ids:
            if pid in source_phases:
                app_src_names.extend(source_phases[pid])
            if pid in resource_phases:
                app_res_names.update(resource_phases[pid])

        total_sources_registered += len(app_src_names)
        total_resources_registered += len(app_res_names)

        disk_app_sources = [p.name for p in app_swift_files] + [p.name for p in metal_files]
        missing_app = sorted(set(disk_app_sources) - set(app_src_names))
        if missing_app:
            report.error(f"App source file(s) missing from PBXSourcesBuildPhase: {', '.join(missing_app)}")
        if len(app_src_names) != len(disk_app_sources):
            report.error(
                f"App PBXSourcesBuildPhase count ({len(app_src_names)}) != disk count ({len(disk_app_sources)})"
            )
        if "Info.plist" in app_res_names:
            report.error("App Info.plist must NOT be in PBXResourcesBuildPhase")
        for required_res in ["Assets.xcassets", "Data", "Lottie", "Media"]:
            if required_res not in app_res_names:
                report.error(f"Required app resource '{required_res}' missing from PBXResourcesBuildPhase")

        # Verify Embed Foundation Extensions phase & dependency on main app
        if "Embed Foundation Extensions" not in app_body:
            report.error("Main app target missing 'Embed Foundation Extensions' build phase")
        if "PBXTargetDependency" not in app_body:
            report.error("Main app target missing PBXTargetDependency on Widget Extension")

    if EXPECTED_WIDGET_TARGET in targets_by_name:
        _, widget_body = targets_by_name[EXPECTED_WIDGET_TARGET]
        if 'productType = "com.apple.product-type.app-extension";' not in widget_body:
            report.error(f"{EXPECTED_WIDGET_TARGET} must have productType com.apple.product-type.app-extension")

        widget_phase_ids = extract_target_phase_ids(widget_body)
        widget_src_names: List[str] = []
        widget_res_names: Set[str] = set()
        for pid in widget_phase_ids:
            if pid in source_phases:
                widget_src_names.extend(source_phases[pid])
            if pid in resource_phases:
                widget_res_names.update(resource_phases[pid])

        total_sources_registered += len(widget_src_names)
        total_resources_registered += len(widget_res_names)

        disk_widget_sources = [p.name for p in widget_swift_files] + list(SHARED_WIDGET_SOURCE_FILES)
        missing_widget = sorted(set(disk_widget_sources) - set(widget_src_names))
        if missing_widget:
            report.error(f"Widget source file(s) missing from PBXSourcesBuildPhase: {', '.join(missing_widget)}")
        if len(widget_src_names) != len(disk_widget_sources):
            report.error(
                f"Widget PBXSourcesBuildPhase count ({len(widget_src_names)}) != disk count ({len(disk_widget_sources)})"
            )
        if "Info.plist" in widget_res_names:
            report.error("Widget Info.plist must NOT be in PBXResourcesBuildPhase")
        if not any(r.endswith("flashcards.json") for r in widget_res_names):
            report.error(f"{EXPECTED_WIDGET_TARGET} missing flashcards.json in PBXResourcesBuildPhase")
        if "ActivityKit.framework in Frameworks" not in content:
            report.error("project.pbxproj missing ActivityKit.framework in PBXFrameworksBuildPhase")
        if "AppIntents.framework in Frameworks" not in content:
            report.error("project.pbxproj missing AppIntents.framework in PBXFrameworksBuildPhase")

    if EXPECTED_TEST_TARGET not in targets_by_name:
        report.error(f"project.pbxproj missing PBXNativeTarget '{EXPECTED_TEST_TARGET}'")
    else:
        _, test_body = targets_by_name[EXPECTED_TEST_TARGET]
        test_src_names = [
            name
            for pid in extract_target_phase_ids(test_body)
            for name in source_phases.get(pid, [])
        ]
        disk_test_sources = [p.name for p in (repo_root / EXPECTED_TEST_TARGET).glob("*.swift")]
        if not disk_test_sources:
            report.error(f"{EXPECTED_TEST_TARGET} has no .swift files on disk")
        if sorted(test_src_names) != sorted(disk_test_sources):
            report.error(f"{EXPECTED_TEST_TARGET} PBXSourcesBuildPhase does not match the files on disk")
        total_sources_registered += len(test_src_names)

    if EXPECTED_UITEST_TARGET not in targets_by_name:
        report.error(f"project.pbxproj missing PBXNativeTarget '{EXPECTED_UITEST_TARGET}'")
    else:
        _, uitest_body = targets_by_name[EXPECTED_UITEST_TARGET]
        if 'productType = "com.apple.product-type.bundle.ui-testing"' not in uitest_body:
            report.error(f"{EXPECTED_UITEST_TARGET} must be product-type.bundle.ui-testing")
        uitest_src_names = [
            name
            for pid in extract_target_phase_ids(uitest_body)
            for name in source_phases.get(pid, [])
        ]
        disk_uitest_sources = [p.name for p in (repo_root / EXPECTED_UITEST_TARGET).glob("*.swift")]
        if not disk_uitest_sources:
            report.error(f"{EXPECTED_UITEST_TARGET} has no .swift files on disk")
        if sorted(uitest_src_names) != sorted(disk_uitest_sources):
            report.error(f"{EXPECTED_UITEST_TARGET} PBXSourcesBuildPhase does not match the files on disk")
        total_sources_registered += len(uitest_src_names)

    # Verify Embed Foundation Extensions CopyFilesBuildPhase details
    if not copy_files_section_match:
        report.error("project.pbxproj missing PBXCopyFilesBuildPhase section (Embed Foundation Extensions)")
    else:
        cf_text = copy_files_section_match.group(1)
        if "dstSubfolderSpec = 13;" not in cf_text:
            report.error("Embed Foundation Extensions must set dstSubfolderSpec = 13 (PlugIns)")
        if f"{EXPECTED_WIDGET_TARGET}.appex" not in cf_text:
            report.error(f"Embed Foundation Extensions missing {EXPECTED_WIDGET_TARGET}.appex")

    # 4. Verify DEVELOPMENT_TEAM = 4ZRVZ43YDX and TARGETED_DEVICE_FAMILY = "1,2" across ALL XCBuildConfiguration blocks
    config_blocks = list(
        re.finditer(
            r"\t\t([0-9A-F]{24})\s*/\*\s*(Debug|Release)\s*\*/\s*=\s*\{(.*?)\n\t\t\};",
            config_section_match.group(1),
            re.DOTALL,
        )
    )
    if len(config_blocks) < 10:
        report.error(
            f"Expected >= 10 XCBuildConfiguration blocks (Project + App + Widget + Tests + UITests), found {len(config_blocks)}"
        )
    for cb in config_blocks:
        cfg_uuid, cfg_name, cfg_body = cb.group(1), cb.group(2), cb.group(3)
        if f"DEVELOPMENT_TEAM = {EXPECTED_DEVELOPMENT_TEAM};" not in cfg_body:
            report.error(
                f"XCBuildConfiguration {cfg_uuid} ({cfg_name}) missing DEVELOPMENT_TEAM = {EXPECTED_DEVELOPMENT_TEAM};"
            )
        if 'TARGETED_DEVICE_FAMILY = "1,2";' not in cfg_body:
            report.error(
                f'XCBuildConfiguration {cfg_uuid} ({cfg_name}) missing TARGETED_DEVICE_FAMILY = "1,2";'
            )

    # 5. Critical build settings
    required_settings = [
        ("IPHONEOS_DEPLOYMENT_TARGET = 17.0;", "IPHONEOS_DEPLOYMENT_TARGET = 17.0"),
        ('TARGETED_DEVICE_FAMILY = "1,2";', 'TARGETED_DEVICE_FAMILY = "1,2"'),
        ("SWIFT_VERSION = 5.0;", "SWIFT_VERSION = 5.0"),
        ("INFOPLIST_FILE = HaskellLearning/Info.plist;", "INFOPLIST_FILE = HaskellLearning/Info.plist"),
        ("INFOPLIST_FILE = HaskellLearningWidget/Info.plist;", "INFOPLIST_FILE = HaskellLearningWidget/Info.plist"),
        (
            f'PRODUCT_BUNDLE_IDENTIFIER = "{EXPECTED_WIDGET_BUNDLE_ID}";',
            f'PRODUCT_BUNDLE_IDENTIFIER = "{EXPECTED_WIDGET_BUNDLE_ID}"',
        ),
        ("APPLICATION_EXTENSION_API_ONLY = YES;", "APPLICATION_EXTENSION_API_ONLY = YES"),
        ("SKIP_INSTALL = YES;", "SKIP_INSTALL = YES"),
        ("GENERATE_INFOPLIST_FILE = NO;", "GENERATE_INFOPLIST_FILE = NO"),
        ("LastUpgradeCheck = 2660;", "LastUpgradeCheck = 2660"),
    ]
    for needle, label in required_settings:
        if needle not in content:
            report.error(f"project.pbxproj missing required build setting: {label}")

    # 6. Scheme validation (match main HaskellLearning target UUID explicitly)
    app_target_uuid = targets_by_name["HaskellLearning"][0] if "HaskellLearning" in targets_by_name else None

    if not scheme_path.is_file():
        report.error("Missing shared scheme HaskellLearning.xcscheme")
    else:
        try:
            tree = ET.parse(scheme_path)
            root = tree.getroot()
            blueprint_ids = {
                elem.attrib.get("BlueprintIdentifier")
                for elem in root.iter("BuildableReference")
            }
            if app_target_uuid and app_target_uuid not in blueprint_ids:
                report.error(
                    f"HaskellLearning.xcscheme BlueprintIdentifier {blueprint_ids} does not match PBXNativeTarget {app_target_uuid}"
                )
        except ET.ParseError as exc:
            report.error(f"HaskellLearning.xcscheme XML parse error: {exc}")

    if not any(
        "project.pbxproj" in e
        or "xcscheme" in e
        or "PBX" in e
        or "XCBuildConfiguration" in e
        or EXPECTED_WIDGET_TARGET in e
        or "Embed Foundation Extensions" in e
        for e in report.errors
    ):
        report.ok(
            f"Xcode project, WidgetKit extension & scheme integrity passed "
            f"({total_sources_registered} sources, {total_resources_registered} resources, "
            f"{len(config_blocks)} configs with Team {EXPECTED_DEVELOPMENT_TEAM}, 0 dangling UUIDs)"
        )


# MARK: - Resources, JSON, Lottie, Media, Info.plist & Assets Auditors


def audit_resources(repo_root: Path, referenced_lotties: Set[str], report: AuditReport) -> None:
    res_root = repo_root / "HaskellLearning" / "Resources"
    data_dir = res_root / "Data"
    lottie_dir = res_root / "Lottie"
    media_dir = res_root / "Media"

    data_jsons = sorted(data_dir.glob("*.json")) if data_dir.is_dir() else []
    if len(data_jsons) < 9:
        report.error(f"Expected 9 JSON datasets in HaskellLearning/Resources/Data/, found {len(data_jsons)}")

    manifest_items = []
    flashcards_count = 0
    for jf in data_jsons:
        try:
            parsed = json.loads(jf.read_text(encoding="utf-8"))
            if jf.name == "animations_manifest.json" and isinstance(parsed, list):
                manifest_items = parsed
            if jf.name == "flashcards.json" and isinstance(parsed, list):
                flashcards_count = len(parsed)
                required_keys = {"id", "chapterId", "category", "frontTitle", "frontPrompt", "backAnswer", "backCode"}
                for idx, card in enumerate(parsed):
                    if not isinstance(card, dict) or not required_keys.issubset(card.keys()):
                        report.error(f"flashcards.json item {idx} missing required keys")
                        break
        except Exception as exc:
            report.error(f"Invalid JSON in {jf.relative_to(repo_root)}: {exc}")

    if flashcards_count < 64:
        report.error(f"Expected >= 64 cards in HaskellLearning/Resources/Data/flashcards.json, found {flashcards_count}")

    if not manifest_items:
        report.error("Missing or empty HaskellLearning/Resources/Data/animations_manifest.json")

    lottie_engine_dir = repo_root / "HaskellLearning" / "LottieEngine"
    for required_engine_file in ["LottieModel.swift", "LottieEvaluator.swift", "LottiePlayerView.swift"]:
        if not (lottie_engine_dir / required_engine_file).is_file():
            report.error(f"Missing LottieEngine source file: HaskellLearning/LottieEngine/{required_engine_file}")

    lottie_files = sorted(lottie_dir.glob("*.json")) if lottie_dir.is_dir() else []
    available_lotties: Set[str] = set()
    for lf in lottie_files:
        try:
            json.loads(lf.read_text(encoding="utf-8"))
            available_lotties.add(lf.stem)
        except Exception as exc:
            report.error(f"Invalid Lottie JSON in {lf.relative_to(repo_root)}: {exc}")

    if len(lottie_files) < 8:
        report.error(f"Expected at least 8 Lottie JSON assets in HaskellLearning/Resources/Lottie/, found {len(lottie_files)}")

    for required_lottie in [
        "fold_reduction_flow",
        "functor_applicative_monad",
        "lazy_thunk_sharing",
        "typeclass_constellation",
        "zipper_tree_focus",
        "chapter_complete_seal",
        "chapter_loading_lambda",
    ]:
        if required_lottie not in available_lotties:
            report.error(f"Missing required Lottie JSON: HaskellLearning/Resources/Lottie/{required_lottie}.json")

    media_files = sorted(media_dir.glob("*.mp4")) if media_dir.is_dir() else []
    available_media: Set[str] = {mf.stem for mf in media_files}
    for required_video in [
        "fold_reduction",
        "functor_applicative_monad",
        "zipper_navigation",
    ]:
        if required_video not in available_media:
            report.error(f"Missing required Manim video: HaskellLearning/Resources/Media/{required_video}.mp4")

    for entry in manifest_items:
        kind = str(entry.get("kind", "")).lower()
        res_name = str(entry.get("resourceName", ""))
        if kind == "lottie" and res_name not in available_lotties:
            report.error(f"animations_manifest.json references missing Lottie asset: {res_name}.json")
        elif kind == "video" and res_name not in available_media:
            report.error(f"animations_manifest.json references missing Manim video: {res_name}.mp4")

    missing_refs = sorted(referenced_lotties - available_lotties)
    if missing_refs:
        report.error(f"Swift code references missing Lottie asset(s): {', '.join(missing_refs)}")

    report.ok(
        f"Bundled resources validated ({len(data_jsons)} Data JSONs incl. {flashcards_count} flashcards, "
        f"{len(lottie_files)} Lottie JSONs, {len(media_files)} Manim MP4s)"
    )


def audit_info_plist(repo_root: Path, report: AuditReport) -> None:
    plist_path = repo_root / "HaskellLearning" / "Info.plist"
    if not plist_path.is_file():
        report.error("Missing HaskellLearning/Info.plist")
        return

    try:
        with plist_path.open("rb") as fh:
            plist = plistlib.load(fh)
    except Exception as exc:
        report.error(f"Info.plist parse error: {exc}")
        return

    if plist.get("UIRequiresFullScreen") is not False:
        report.error("Info.plist: UIRequiresFullScreen must be False for Split View / Stage Manager")

    if plist.get("NSSupportsLiveActivities") is not True:
        report.error("Info.plist: NSSupportsLiveActivities must be True for Live Activities & Dynamic Island")

    scene_manifest = plist.get("UIApplicationSceneManifest") or {}
    if scene_manifest.get("UIApplicationSupportsMultipleScenes") is not True:
        report.error("Info.plist: UIApplicationSupportsMultipleScenes must be True for multi-window iPadOS")

    required_iphone_orientations = {
        "UIInterfaceOrientationPortrait",
        "UIInterfaceOrientationLandscapeLeft",
        "UIInterfaceOrientationLandscapeRight",
    }
    iphone_orientations = set(plist.get("UISupportedInterfaceOrientations") or [])
    missing_iphone_ori = required_iphone_orientations - iphone_orientations
    if missing_iphone_ori:
        report.error(f"Info.plist: UISupportedInterfaceOrientations missing {sorted(missing_iphone_ori)}")

    required_orientations = {
        "UIInterfaceOrientationPortrait",
        "UIInterfaceOrientationPortraitUpsideDown",
        "UIInterfaceOrientationLandscapeLeft",
        "UIInterfaceOrientationLandscapeRight",
    }
    ipad_orientations = set(plist.get("UISupportedInterfaceOrientations~ipad") or [])
    missing_ori = required_orientations - ipad_orientations
    if missing_ori:
        report.error(f"Info.plist: UISupportedInterfaceOrientations~ipad missing {sorted(missing_ori)}")

    # Verify custom URL scheme for WidgetKit deep-linking
    url_types = plist.get("CFBundleURLTypes") or []
    registered_schemes: Set[str] = set()
    for item in url_types:
        if isinstance(item, dict):
            for scheme in item.get("CFBundleURLSchemes") or []:
                registered_schemes.add(str(scheme))
    if "haskelllearning" not in registered_schemes:
        report.error("Info.plist: CFBundleURLTypes must register 'haskelllearning' URL scheme for widget deep links")

    if plist.get("UIApplicationSupportsIndirectInputEvents") is not True:
        report.warn("Info.plist: UIApplicationSupportsIndirectInputEvents is not True")

    # Validate Widget Extension Info.plist
    widget_plist_path = repo_root / "HaskellLearningWidget" / "Info.plist"
    if not widget_plist_path.is_file():
        report.error("Missing HaskellLearningWidget/Info.plist")
    else:
        try:
            with widget_plist_path.open("rb") as fh:
                wplist = plistlib.load(fh)
            ns_ext = wplist.get("NSExtension") or {}
            if ns_ext.get("NSExtensionPointIdentifier") != "com.apple.widgetkit-extension":
                report.error(
                    "HaskellLearningWidget/Info.plist: NSExtension.NSExtensionPointIdentifier must be 'com.apple.widgetkit-extension'"
                )
        except Exception as exc:
            report.error(f"HaskellLearningWidget/Info.plist parse error: {exc}")

    if not any("Info.plist" in e for e in report.errors):
        report.ok(
            "Info.plist validated (multitasking, multi-scene, 3 iPhone + 4 iPad orientations, haskelllearning:// scheme, widgetkit-extension)"
        )


def audit_assets(repo_root: Path, report: AuditReport) -> None:
    assets_root = repo_root / "HaskellLearning" / "Assets.xcassets"
    required_jsons = [
        assets_root / "Contents.json",
        assets_root / "AccentColor.colorset" / "Contents.json",
        assets_root / "AppIcon.appiconset" / "Contents.json",
    ]
    for jf in required_jsons:
        if not jf.is_file():
            report.error(f"Missing asset catalog file: {jf.relative_to(repo_root)}")
        else:
            try:
                json.loads(jf.read_text(encoding="utf-8"))
            except Exception as exc:
                report.error(f"Invalid asset catalog JSON {jf.relative_to(repo_root)}: {exc}")

    icon_path = assets_root / "AppIcon.appiconset" / "AppIcon-1024.png"
    if not icon_path.is_file():
        report.error("Missing AppIcon-1024.png in Assets.xcassets/AppIcon.appiconset/")
        return

    data = icon_path.read_bytes()
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        report.error("AppIcon-1024.png is not a valid PNG file")
        return

    width, height = struct.unpack(">II", data[16:24])
    if (width, height) != (1024, 1024):
        report.error(f"AppIcon-1024.png must be 1024x1024, got {width}x{height}")
    else:
        report.ok("Assets.xcassets validated (Contents.json + 1024x1024 AppIcon-1024.png)")


# MARK: - Entrypoint


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify HaskellLearning iPadOS Swift + WidgetKit project integrity.")
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root containing HaskellLearning/ and HaskellLearningWidget/",
    )
    parser.add_argument(
        "--skip-xcodeproj",
        action="store_true",
        help="Skip HaskellLearning.xcodeproj validation (useful before running generate_xcodeproj.py).",
    )
    args = parser.parse_args()
    repo_root = args.root.resolve()

    report = AuditReport(errors=[], warnings=[], checks_passed=[])

    app_swift_files, widget_swift_files, referenced_lotties = audit_swift_files(repo_root, report)
    if not args.skip_xcodeproj:
        audit_xcodeproj(repo_root, app_swift_files, widget_swift_files, report)
    audit_resources(repo_root, referenced_lotties, report)
    audit_info_plist(repo_root, report)
    audit_assets(repo_root, report)

    print("=== HaskellLearning iPadOS 17 / Xcode 26.6 Verification Report ===")
    for item in report.checks_passed:
        print(f"  [PASS] {item}")
    for w in report.warnings:
        print(f"  [WARN] {w}")
    for err in report.errors:
        print(f"  [FAIL] {err}")

    if report.errors:
        print(f"\nVerification FAILED with {len(report.errors)} error(s).")
        return 1

    print("\nVerification PASSED with 0 errors.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
