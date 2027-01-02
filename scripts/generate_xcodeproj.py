#!/usr/bin/env python3
"""
Deterministic Xcode 26.6 project generator for HaskellLearning (iPadOS 17.0+)
and its embedded WidgetKit extension (`HaskellLearningWidgetExtension`).

Scans:
  - `HaskellLearning/` for `.swift` and `.metal` sources, `Assets.xcassets`,
    `Info.plist`, and `Resources/{Data,Lottie,Media}` folder references.
  - `HaskellLearningWidget/` for WidgetKit `.swift` sources, `Info.plist`, and
    bundles `HaskellLearning/Resources/Data/flashcards.json` directly into the
    widget extension `.appex` resources.
  - `HaskellLearningTests/` for XCTest `.swift` sources hosted by the app target.
  - `HaskellLearningUITests/` for XCUITest `.swift` sources targeting the app.

Generates:
  - `HaskellLearning.xcodeproj/project.pbxproj` (objectVersion = 56, LastUpgradeCheck = 2660)
  - `HaskellLearning.xcodeproj/xcshareddata/xcschemes/HaskellLearning.xcscheme`
  - `HaskellLearning.xcodeproj/project.xcworkspace/contents.xcworkspacedata`

Zero external dependencies (Python 3 standard library only).
"""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Tuple


PROJECT_NAME = "HaskellLearning"
APP_SOURCE_DIR = "HaskellLearning"
BUNDLE_IDENTIFIER = "com.michaelshu.haskelllearning.ipad"

WIDGET_TARGET_NAME = "HaskellLearningWidgetExtension"
WIDGET_SOURCE_DIR = "HaskellLearningWidget"
WIDGET_BUNDLE_IDENTIFIER = "com.michaelshu.haskelllearning.ipad.DailyCardWidget"
WIDGET_FLASHCARDS_REL = "HaskellLearning/Resources/Data/flashcards.json"
WIDGET_STUDY_SESSION_ATTRS_REL = "HaskellLearning/Models/StudySessionAttributes.swift"

TEST_TARGET_NAME = "HaskellLearningTests"
TEST_SOURCE_DIR = "HaskellLearningTests"
TEST_BUNDLE_IDENTIFIER = "com.michaelshu.haskelllearning.ipad.Tests"

UITEST_TARGET_NAME = "HaskellLearningUITests"
UITEST_SOURCE_DIR = "HaskellLearningUITests"
UITEST_BUNDLE_IDENTIFIER = "com.michaelshu.haskelllearning.ipad.UITests"

DEFAULT_DEVELOPMENT_TEAM = "4ZRVZ43YDX"
MARKETING_VERSION = "2.0.0"
CURRENT_PROJECT_VERSION = "1"
DEPLOYMENT_TARGET = "17.0"
SWIFT_VERSION = "5.0"
WIDGET_SWIFT_VERSION = "6.0"
XCODE_UPGRADE_CHECK = "2660"
XCODE_TOOLS_VERSION = "26.6"


class DeterministicUUIDs:
    """Produces collision-free, deterministic 24-hex Xcode object identifiers."""

    def __init__(self) -> None:
        self._by_seed: Dict[str, str] = {}
        self._used_ids: Dict[str, str] = {}

    def get(self, seed: str) -> str:
        if seed in self._by_seed:
            return self._by_seed[seed]
        attempt = 0
        while True:
            material = f"{PROJECT_NAME}::{seed}" if attempt == 0 else f"{PROJECT_NAME}::{seed}::{attempt}"
            candidate = hashlib.sha256(material.encode("utf-8")).hexdigest()[:24].upper()
            if candidate not in self._used_ids:
                self._by_seed[seed] = candidate
                self._used_ids[candidate] = seed
                return candidate
            attempt += 1


SAFE_PBX_TOKEN_RE = re.compile(r"^[A-Za-z0-9_./$]+$")


def pbx_quote(value: str) -> str:
    """Quotes a string for NeXTSTEP/pbxproj plist syntax when required."""
    if value and SAFE_PBX_TOKEN_RE.match(value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return f'"{escaped}"'


def guess_file_type(path: Path) -> str:
    ext = path.suffix.lower()
    mapping = {
        ".swift": "sourcecode.swift",
        ".metal": "sourcecode.metal",
        ".h": "sourcecode.c.h",
        ".m": "sourcecode.c.objc",
        ".json": "text.json",
        ".js": "sourcecode.javascript",
        ".mp4": "video.mp4",
        ".plist": "text.plist.xml",
        ".xcassets": "folder.assetcatalog",
        ".strings": "text.plist.strings",
        ".xcstrings": "text.json.xcstrings",
        ".md": "net.daringfireball.markdown",
    }
    return mapping.get(ext, "file")


@dataclass
class FileRefEntry:
    uuid: str
    name: str
    path: str
    file_type: str
    source_tree: str = "<group>"
    explicit_type: Optional[str] = None
    include_in_index: Optional[int] = None
    emit_name: bool = False


@dataclass
class BuildFileEntry:
    uuid: str
    file_ref_uuid: str
    file_name: str
    phase: str  # "Sources", "Resources", "Frameworks", "Embed Foundation Extensions"
    settings: Optional[str] = None


@dataclass
class GroupEntry:
    uuid: str
    name: Optional[str]
    path: Optional[str]
    children: List[Tuple[str, str]] = field(default_factory=list)  # (uuid, comment)
    source_tree: str = "<group>"


class XcodeProjectBuilder:
    def __init__(self, repo_root: Path) -> None:
        self.repo_root = repo_root.resolve()
        self.app_root = self.repo_root / APP_SOURCE_DIR
        self.widget_root = self.repo_root / WIDGET_SOURCE_DIR
        self.test_root = self.repo_root / TEST_SOURCE_DIR
        self.uitest_root = self.repo_root / UITEST_SOURCE_DIR
        self.uuids = DeterministicUUIDs()

        self.file_refs: List[FileRefEntry] = []
        self.build_files: List[BuildFileEntry] = []
        self.groups: List[GroupEntry] = []

        # Main app build files
        self.source_build_files: List[Tuple[str, str]] = []
        self.app_framework_build_files: List[Tuple[str, str]] = []
        self.resource_build_files: List[Tuple[str, str]] = []
        self.discovered_swift_files: List[Path] = []
        self.discovered_metal_files: List[Path] = []
        self.discovered_resource_entries: List[str] = []

        # Widget extension build files
        self.widget_source_build_files: List[Tuple[str, str]] = []
        self.widget_framework_build_files: List[Tuple[str, str]] = []
        self.widget_resource_build_files: List[Tuple[str, str]] = []
        self.discovered_widget_swift_files: List[Path] = []

        # Unit test bundle build files
        self.test_source_build_files: List[Tuple[str, str]] = []
        self.discovered_test_swift_files: List[Path] = []

        # UI test bundle build files
        self.uitest_source_build_files: List[Tuple[str, str]] = []
        self.discovered_uitest_swift_files: List[Path] = []

        self.development_team: str = self._detect_existing_development_team() or DEFAULT_DEVELOPMENT_TEAM

        # Fixed structural UUIDs — Project & Main App
        self.project_uuid = self.uuids.get("PBXProject::root")
        self.main_group_uuid = self.uuids.get("PBXGroup::main")
        self.frameworks_group_uuid = self.uuids.get("PBXGroup::Frameworks")
        self.products_group_uuid = self.uuids.get("PBXGroup::Products")

        self.product_ref_uuid = self.uuids.get("PBXFileReference::Product.app")
        self.target_uuid = self.uuids.get("PBXNativeTarget::HaskellLearning")
        self.sources_phase_uuid = self.uuids.get("PBXSourcesBuildPhase::HaskellLearning")
        self.frameworks_phase_uuid = self.uuids.get("PBXFrameworksBuildPhase::HaskellLearning")
        self.resources_phase_uuid = self.uuids.get("PBXResourcesBuildPhase::HaskellLearning")
        self.embed_extensions_phase_uuid = self.uuids.get("PBXCopyFilesBuildPhase::EmbedFoundationExtensions")
        self.embed_widget_bf_uuid = self.uuids.get("PBXBuildFile::Embed::HaskellLearningWidgetExtension.appex")

        self.project_config_list_uuid = self.uuids.get("XCConfigurationList::Project")
        self.target_config_list_uuid = self.uuids.get("XCConfigurationList::Target")
        self.project_debug_uuid = self.uuids.get("XCBuildConfiguration::Project::Debug")
        self.project_release_uuid = self.uuids.get("XCBuildConfiguration::Project::Release")
        self.target_debug_uuid = self.uuids.get("XCBuildConfiguration::Target::Debug")
        self.target_release_uuid = self.uuids.get("XCBuildConfiguration::Target::Release")

        # Fixed structural UUIDs — WidgetKit Extension
        self.widget_product_ref_uuid = self.uuids.get("PBXFileReference::Product.WidgetExtension.appex")
        self.widget_target_uuid = self.uuids.get(f"PBXNativeTarget::{WIDGET_TARGET_NAME}")
        self.widget_sources_phase_uuid = self.uuids.get(f"PBXSourcesBuildPhase::{WIDGET_TARGET_NAME}")
        self.widget_frameworks_phase_uuid = self.uuids.get(f"PBXFrameworksBuildPhase::{WIDGET_TARGET_NAME}")
        self.widget_resources_phase_uuid = self.uuids.get(f"PBXResourcesBuildPhase::{WIDGET_TARGET_NAME}")
        self.widget_config_list_uuid = self.uuids.get(f"XCConfigurationList::{WIDGET_TARGET_NAME}")
        self.widget_debug_uuid = self.uuids.get(f"XCBuildConfiguration::{WIDGET_TARGET_NAME}::Debug")
        self.widget_release_uuid = self.uuids.get(f"XCBuildConfiguration::{WIDGET_TARGET_NAME}::Release")

        # Target dependency (App -> Widget Extension)
        self.widget_proxy_uuid = self.uuids.get(f"PBXContainerItemProxy::{WIDGET_TARGET_NAME}")
        self.widget_dependency_uuid = self.uuids.get(f"PBXTargetDependency::{WIDGET_TARGET_NAME}")

        # Fixed structural UUIDs — Unit Test Bundle (hosted by the app)
        self.test_product_ref_uuid = self.uuids.get("PBXFileReference::Product.Tests.xctest")
        self.test_target_uuid = self.uuids.get(f"PBXNativeTarget::{TEST_TARGET_NAME}")
        self.test_sources_phase_uuid = self.uuids.get(f"PBXSourcesBuildPhase::{TEST_TARGET_NAME}")
        self.test_frameworks_phase_uuid = self.uuids.get(f"PBXFrameworksBuildPhase::{TEST_TARGET_NAME}")
        self.test_resources_phase_uuid = self.uuids.get(f"PBXResourcesBuildPhase::{TEST_TARGET_NAME}")
        self.test_config_list_uuid = self.uuids.get(f"XCConfigurationList::{TEST_TARGET_NAME}")
        self.test_debug_uuid = self.uuids.get(f"XCBuildConfiguration::{TEST_TARGET_NAME}::Debug")
        self.test_release_uuid = self.uuids.get(f"XCBuildConfiguration::{TEST_TARGET_NAME}::Release")
        self.test_proxy_uuid = self.uuids.get(f"PBXContainerItemProxy::{TEST_TARGET_NAME}::{PROJECT_NAME}")
        self.test_dependency_uuid = self.uuids.get(f"PBXTargetDependency::{TEST_TARGET_NAME}::{PROJECT_NAME}")

        # Fixed structural UUIDs — UI Test Bundle (targets the app)
        self.uitest_product_ref_uuid = self.uuids.get("PBXFileReference::Product.UITests.xctest")
        self.uitest_target_uuid = self.uuids.get(f"PBXNativeTarget::{UITEST_TARGET_NAME}")
        self.uitest_sources_phase_uuid = self.uuids.get(f"PBXSourcesBuildPhase::{UITEST_TARGET_NAME}")
        self.uitest_frameworks_phase_uuid = self.uuids.get(f"PBXFrameworksBuildPhase::{UITEST_TARGET_NAME}")
        self.uitest_resources_phase_uuid = self.uuids.get(f"PBXResourcesBuildPhase::{UITEST_TARGET_NAME}")
        self.uitest_config_list_uuid = self.uuids.get(f"XCConfigurationList::{UITEST_TARGET_NAME}")
        self.uitest_debug_uuid = self.uuids.get(f"XCBuildConfiguration::{UITEST_TARGET_NAME}::Debug")
        self.uitest_release_uuid = self.uuids.get(f"XCBuildConfiguration::{UITEST_TARGET_NAME}::Release")
        self.uitest_proxy_uuid = self.uuids.get(f"PBXContainerItemProxy::{UITEST_TARGET_NAME}::{PROJECT_NAME}")
        self.uitest_dependency_uuid = self.uuids.get(f"PBXTargetDependency::{UITEST_TARGET_NAME}::{PROJECT_NAME}")

        # System Frameworks linked by App & Widget Extension
        self.widgetkit_fw_ref_uuid = self.uuids.get("PBXFileReference::Framework::WidgetKit.framework")
        self.swiftui_fw_ref_uuid = self.uuids.get("PBXFileReference::Framework::SwiftUI.framework")
        self.activitykit_fw_ref_uuid = self.uuids.get("PBXFileReference::Framework::ActivityKit.framework")
        self.appintents_fw_ref_uuid = self.uuids.get("PBXFileReference::Framework::AppIntents.framework")
        self.app_activitykit_fw_bf_uuid = self.uuids.get(f"PBXBuildFile::Frameworks::{PROJECT_NAME}::ActivityKit.framework")
        self.app_appintents_fw_bf_uuid = self.uuids.get(f"PBXBuildFile::Frameworks::{PROJECT_NAME}::AppIntents.framework")
        self.widgetkit_fw_bf_uuid = self.uuids.get(f"PBXBuildFile::Frameworks::{WIDGET_TARGET_NAME}::WidgetKit.framework")
        self.swiftui_fw_bf_uuid = self.uuids.get(f"PBXBuildFile::Frameworks::{WIDGET_TARGET_NAME}::SwiftUI.framework")
        self.widget_activitykit_fw_bf_uuid = self.uuids.get(f"PBXBuildFile::Frameworks::{WIDGET_TARGET_NAME}::ActivityKit.framework")
        self.widget_appintents_fw_bf_uuid = self.uuids.get(f"PBXBuildFile::Frameworks::{WIDGET_TARGET_NAME}::AppIntents.framework")

        # Shared StudySessionAttributes.swift compiled into Widget Extension
        self.widget_study_attrs_ref_uuid = self.uuids.get(
            f"PBXFileReference::{WIDGET_TARGET_NAME}::StudySessionAttributes.swift"
        )
        self.widget_study_attrs_bf_uuid = self.uuids.get(
            f"PBXBuildFile::Sources::{WIDGET_TARGET_NAME}::StudySessionAttributes.swift"
        )

        # Shared flashcards.json resource bundled into Widget Extension
        self.widget_flashcards_ref_uuid = self.uuids.get(f"PBXFileReference::{WIDGET_TARGET_NAME}::flashcards.json")
        self.widget_flashcards_bf_uuid = self.uuids.get(f"PBXBuildFile::Resources::{WIDGET_TARGET_NAME}::flashcards.json")

    def _detect_existing_development_team(self) -> Optional[str]:
        pbxproj = self.repo_root / f"{PROJECT_NAME}.xcodeproj" / "project.pbxproj"
        if not pbxproj.is_file():
            return None
        try:
            text = pbxproj.read_text(encoding="utf-8")
            m = re.search(r"DEVELOPMENT_TEAM\s*=\s*\"?([A-Za-z0-9]+)\"?;", text)
            return m.group(1) if m else None
        except Exception:
            return None

    def scan(self) -> None:
        if not self.app_root.is_dir():
            raise FileNotFoundError(f"Expected app source directory at {self.app_root}")
        if not self.widget_root.is_dir():
            raise FileNotFoundError(f"Expected widget source directory at {self.widget_root}")
        if not self.test_root.is_dir():
            raise FileNotFoundError(f"Expected unit test source directory at {self.test_root}")
        if not self.uitest_root.is_dir():
            raise FileNotFoundError(f"Expected UI test source directory at {self.uitest_root}")
        flashcards_path = self.repo_root / WIDGET_FLASHCARDS_REL
        if not flashcards_path.is_file():
            raise FileNotFoundError(f"Expected widget flashcards dataset at {flashcards_path}")
        study_attrs_path = self.repo_root / WIDGET_STUDY_SESSION_ATTRS_REL
        if not study_attrs_path.is_file():
            raise FileNotFoundError(f"Expected shared Live Activity attributes source at {study_attrs_path}")

        # Product references (.app + .appex)
        self.file_refs.append(
            FileRefEntry(
                uuid=self.product_ref_uuid,
                name=f"{PROJECT_NAME}.app",
                path=f"{PROJECT_NAME}.app",
                file_type="",
                source_tree="BUILT_PRODUCTS_DIR",
                explicit_type="wrapper.application",
                include_in_index=0,
            )
        )
        self.file_refs.append(
            FileRefEntry(
                uuid=self.widget_product_ref_uuid,
                name=f"{WIDGET_TARGET_NAME}.appex",
                path=f"{WIDGET_TARGET_NAME}.appex",
                file_type="",
                source_tree="BUILT_PRODUCTS_DIR",
                explicit_type="wrapper.app-extension",
                include_in_index=0,
            )
        )
        self.file_refs.append(
            FileRefEntry(
                uuid=self.test_product_ref_uuid,
                name=f"{TEST_TARGET_NAME}.xctest",
                path=f"{TEST_TARGET_NAME}.xctest",
                file_type="",
                source_tree="BUILT_PRODUCTS_DIR",
                explicit_type="wrapper.cfbundle",
                include_in_index=0,
            )
        )
        self.file_refs.append(
            FileRefEntry(
                uuid=self.uitest_product_ref_uuid,
                name=f"{UITEST_TARGET_NAME}.xctest",
                path=f"{UITEST_TARGET_NAME}.xctest",
                file_type="",
                source_tree="BUILT_PRODUCTS_DIR",
                explicit_type="wrapper.cfbundle",
                include_in_index=0,
            )
        )

        # Embed Foundation Extensions build file on main app
        self.build_files.append(
            BuildFileEntry(
                uuid=self.embed_widget_bf_uuid,
                file_ref_uuid=self.widget_product_ref_uuid,
                file_name=f"{WIDGET_TARGET_NAME}.appex",
                phase="Embed Foundation Extensions",
                settings="{ATTRIBUTES = (RemoveHeadersOnCopy, ); }",
            )
        )

        # System frameworks linked by Widget Extension (and ActivityKit for Main App)
        for fw_name, ref_uuid, bf_uuid in [
            ("WidgetKit.framework", self.widgetkit_fw_ref_uuid, self.widgetkit_fw_bf_uuid),
            ("SwiftUI.framework", self.swiftui_fw_ref_uuid, self.swiftui_fw_bf_uuid),
            ("ActivityKit.framework", self.activitykit_fw_ref_uuid, self.widget_activitykit_fw_bf_uuid),
            ("AppIntents.framework", self.appintents_fw_ref_uuid, self.widget_appintents_fw_bf_uuid),
        ]:
            self.file_refs.append(
                FileRefEntry(
                    uuid=ref_uuid,
                    name=fw_name,
                    path=f"System/Library/Frameworks/{fw_name}",
                    file_type="wrapper.framework",
                    source_tree="SDKROOT",
                    emit_name=True,
                )
            )
            self.build_files.append(
                BuildFileEntry(
                    uuid=bf_uuid,
                    file_ref_uuid=ref_uuid,
                    file_name=fw_name,
                    phase="Frameworks",
                )
            )
            self.widget_framework_build_files.append((bf_uuid, f"{fw_name} in Frameworks"))

        # Link ActivityKit + AppIntents into main App target (Live Activities + system entry intents)
        self.build_files.append(
            BuildFileEntry(
                uuid=self.app_activitykit_fw_bf_uuid,
                file_ref_uuid=self.activitykit_fw_ref_uuid,
                file_name="ActivityKit.framework",
                phase="Frameworks",
            )
        )
        self.app_framework_build_files.append(
            (self.app_activitykit_fw_bf_uuid, "ActivityKit.framework in Frameworks")
        )
        self.build_files.append(
            BuildFileEntry(
                uuid=self.app_appintents_fw_bf_uuid,
                file_ref_uuid=self.appintents_fw_ref_uuid,
                file_name="AppIntents.framework",
                phase="Frameworks",
            )
        )
        self.app_framework_build_files.append(
            (self.app_appintents_fw_bf_uuid, "AppIntents.framework in Frameworks")
        )

        # Build recursive group tree for HaskellLearning/
        app_group = self._scan_code_directory(self.app_root, rel_prefix=APP_SOURCE_DIR, is_app_root=True)

        # Build group tree for HaskellLearningWidget/
        widget_group = self._scan_widget_directory(self.widget_root, rel_prefix=WIDGET_SOURCE_DIR)

        # Build group tree for HaskellLearningTests/
        test_group = self._scan_test_directory(self.test_root, rel_prefix=TEST_SOURCE_DIR)

        # Build group tree for HaskellLearningUITests/
        uitest_group = self._scan_uitest_directory(self.uitest_root, rel_prefix=UITEST_SOURCE_DIR)

        # Frameworks group
        frameworks_group = GroupEntry(
            uuid=self.frameworks_group_uuid,
            name="Frameworks",
            path=None,
            children=[
                (self.widgetkit_fw_ref_uuid, "WidgetKit.framework"),
                (self.swiftui_fw_ref_uuid, "SwiftUI.framework"),
                (self.activitykit_fw_ref_uuid, "ActivityKit.framework"),
                (self.appintents_fw_ref_uuid, "AppIntents.framework"),
            ],
        )
        self.groups.append(frameworks_group)

        # Products group
        products_group = GroupEntry(
            uuid=self.products_group_uuid,
            name="Products",
            path=None,
            children=[
                (self.product_ref_uuid, f"{PROJECT_NAME}.app"),
                (self.widget_product_ref_uuid, f"{WIDGET_TARGET_NAME}.appex"),
                (self.test_product_ref_uuid, f"{TEST_TARGET_NAME}.xctest"),
                (self.uitest_product_ref_uuid, f"{UITEST_TARGET_NAME}.xctest"),
            ],
        )
        self.groups.append(products_group)

        # Main root group
        main_group = GroupEntry(
            uuid=self.main_group_uuid,
            name=None,
            path=None,
            children=[
                (app_group.uuid, APP_SOURCE_DIR),
                (widget_group.uuid, WIDGET_SOURCE_DIR),
                (test_group.uuid, TEST_SOURCE_DIR),
                (uitest_group.uuid, UITEST_SOURCE_DIR),
                (frameworks_group.uuid, "Frameworks"),
                (products_group.uuid, "Products"),
            ],
        )
        self.groups.insert(0, main_group)

    def _scan_test_directory(self, directory: Path, rel_prefix: str) -> GroupEntry:
        children: List[Tuple[str, str]] = []
        for entry in sorted(directory.glob("*.swift"), key=lambda p: p.name.lower()):
            entry_rel = f"{rel_prefix}/{entry.name}"
            ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
            bf_uuid = self.uuids.get(f"PBXBuildFile::Sources::{TEST_TARGET_NAME}::{entry_rel}")
            self.file_refs.append(
                FileRefEntry(uuid=ref_uuid, name=entry.name, path=entry.name, file_type="sourcecode.swift")
            )
            self.build_files.append(
                BuildFileEntry(uuid=bf_uuid, file_ref_uuid=ref_uuid, file_name=entry.name, phase="Sources")
            )
            self.test_source_build_files.append((bf_uuid, f"{entry.name} in Sources"))
            self.discovered_test_swift_files.append(entry)
            children.append((ref_uuid, entry.name))

        group = GroupEntry(
            uuid=self.uuids.get(f"PBXGroup::{rel_prefix}"),
            name=None,
            path=directory.name,
            children=children,
        )
        self.groups.append(group)
        return group

    def _scan_uitest_directory(self, directory: Path, rel_prefix: str) -> GroupEntry:
        children: List[Tuple[str, str]] = []
        for entry in sorted(directory.glob("*.swift"), key=lambda p: p.name.lower()):
            entry_rel = f"{rel_prefix}/{entry.name}"
            ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
            bf_uuid = self.uuids.get(f"PBXBuildFile::Sources::{UITEST_TARGET_NAME}::{entry_rel}")
            self.file_refs.append(
                FileRefEntry(uuid=ref_uuid, name=entry.name, path=entry.name, file_type="sourcecode.swift")
            )
            self.build_files.append(
                BuildFileEntry(uuid=bf_uuid, file_ref_uuid=ref_uuid, file_name=entry.name, phase="Sources")
            )
            self.uitest_source_build_files.append((bf_uuid, f"{entry.name} in Sources"))
            self.discovered_uitest_swift_files.append(entry)
            children.append((ref_uuid, entry.name))

        group = GroupEntry(
            uuid=self.uuids.get(f"PBXGroup::{rel_prefix}"),
            name=None,
            path=directory.name,
            children=children,
        )
        self.groups.append(group)
        return group

    def _scan_widget_directory(self, directory: Path, rel_prefix: str) -> GroupEntry:
        group_uuid = self.uuids.get(f"PBXGroup::{rel_prefix}")
        children: List[Tuple[str, str]] = []

        entries = sorted(
            [p for p in directory.iterdir() if not p.name.startswith(".")],
            key=lambda p: (0 if p.is_dir() else 1, p.name.lower()),
        )

        for entry in entries:
            entry_rel = f"{rel_prefix}/{entry.name}"

            if entry.name == "Info.plist" and entry.is_file():
                # Widget Info.plist is referenced via INFOPLIST_FILE and MUST NOT be in PBXResourcesBuildPhase.
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type="text.plist.xml",
                    )
                )
                children.append((ref_uuid, entry.name))
                continue

            if entry.is_file() and entry.suffix == ".swift":
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                bf_uuid = self.uuids.get(f"PBXBuildFile::Sources::{WIDGET_TARGET_NAME}::{entry_rel}")
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type="sourcecode.swift",
                    )
                )
                self.build_files.append(
                    BuildFileEntry(
                        uuid=bf_uuid,
                        file_ref_uuid=ref_uuid,
                        file_name=entry.name,
                        phase="Sources",
                    )
                )
                self.widget_source_build_files.append((bf_uuid, f"{entry.name} in Sources"))
                self.discovered_widget_swift_files.append(entry)
                children.append((ref_uuid, entry.name))

        # Reference shared HaskellLearning/Models/StudySessionAttributes.swift via SOURCE_ROOT
        # and compile directly into HaskellLearningWidgetExtension Sources.
        self.file_refs.append(
            FileRefEntry(
                uuid=self.widget_study_attrs_ref_uuid,
                name="StudySessionAttributes.swift",
                path=WIDGET_STUDY_SESSION_ATTRS_REL,
                file_type="sourcecode.swift",
                source_tree="SOURCE_ROOT",
                emit_name=True,
            )
        )
        self.build_files.append(
            BuildFileEntry(
                uuid=self.widget_study_attrs_bf_uuid,
                file_ref_uuid=self.widget_study_attrs_ref_uuid,
                file_name="StudySessionAttributes.swift",
                phase="Sources",
            )
        )
        self.widget_source_build_files.append(
            (self.widget_study_attrs_bf_uuid, "StudySessionAttributes.swift in Sources")
        )
        children.append((self.widget_study_attrs_ref_uuid, "StudySessionAttributes.swift"))

        # Reference shared HaskellLearning/Resources/Data/flashcards.json via SOURCE_ROOT
        # and bundle directly into HaskellLearningWidgetExtension.appex Resources.
        self.file_refs.append(
            FileRefEntry(
                uuid=self.widget_flashcards_ref_uuid,
                name="flashcards.json",
                path=WIDGET_FLASHCARDS_REL,
                file_type="text.json",
                source_tree="SOURCE_ROOT",
                emit_name=True,
            )
        )
        self.build_files.append(
            BuildFileEntry(
                uuid=self.widget_flashcards_bf_uuid,
                file_ref_uuid=self.widget_flashcards_ref_uuid,
                file_name="flashcards.json",
                phase="Resources",
            )
        )
        self.widget_resource_build_files.append((self.widget_flashcards_bf_uuid, "flashcards.json in Resources"))
        children.append((self.widget_flashcards_ref_uuid, "flashcards.json"))

        group = GroupEntry(
            uuid=group_uuid,
            name=None,
            path=directory.name,
            children=children,
        )
        self.groups.append(group)
        return group

    def _scan_code_directory(self, directory: Path, rel_prefix: str, is_app_root: bool = False) -> GroupEntry:
        group_uuid = self.uuids.get(f"PBXGroup::{rel_prefix}")
        children: List[Tuple[str, str]] = []

        entries = sorted(
            [p for p in directory.iterdir() if not p.name.startswith(".")],
            key=lambda p: (0 if p.is_dir() else 1, p.name.lower()),
        )

        for entry in entries:
            entry_rel = f"{rel_prefix}/{entry.name}"

            if is_app_root and entry.name == "Assets.xcassets" and entry.is_dir():
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                bf_uuid = self.uuids.get(f"PBXBuildFile::Resources::{entry_rel}")
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type="folder.assetcatalog",
                    )
                )
                self.build_files.append(
                    BuildFileEntry(
                        uuid=bf_uuid,
                        file_ref_uuid=ref_uuid,
                        file_name=entry.name,
                        phase="Resources",
                    )
                )
                self.resource_build_files.append((bf_uuid, f"{entry.name} in Resources"))
                self.discovered_resource_entries.append(entry_rel)
                children.append((ref_uuid, entry.name))
                continue

            if is_app_root and entry.name == "Resources" and entry.is_dir():
                resources_group = self._scan_resources_directory(entry, entry_rel)
                children.append((resources_group.uuid, entry.name))
                continue

            if is_app_root and entry.name == "Info.plist" and entry.is_file():
                # Info.plist is referenced in project navigator & INFOPLIST_FILE build setting,
                # and MUST NOT be added to PBXResourcesBuildPhase.
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type="text.plist.xml",
                    )
                )
                children.append((ref_uuid, entry.name))
                continue

            if entry.is_dir():
                subgroup = self._scan_code_directory(entry, entry_rel, is_app_root=False)
                if subgroup.children:
                    children.append((subgroup.uuid, entry.name))
            elif entry.is_file() and entry.suffix in (".swift", ".metal"):
                ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
                bf_uuid = self.uuids.get(f"PBXBuildFile::Sources::{entry_rel}")
                file_type = "sourcecode.metal" if entry.suffix == ".metal" else "sourcecode.swift"
                self.file_refs.append(
                    FileRefEntry(
                        uuid=ref_uuid,
                        name=entry.name,
                        path=entry.name,
                        file_type=file_type,
                    )
                )
                self.build_files.append(
                    BuildFileEntry(
                        uuid=bf_uuid,
                        file_ref_uuid=ref_uuid,
                        file_name=entry.name,
                        phase="Sources",
                    )
                )
                self.source_build_files.append((bf_uuid, f"{entry.name} in Sources"))
                if entry.suffix == ".metal":
                    self.discovered_metal_files.append(entry)
                else:
                    self.discovered_swift_files.append(entry)
                children.append((ref_uuid, entry.name))

        group = GroupEntry(
            uuid=group_uuid,
            name=None,
            path=directory.name,
            children=children,
        )
        self.groups.append(group)
        return group

    def _scan_resources_directory(self, res_dir: Path, rel_prefix: str) -> GroupEntry:
        """
        Registers each top-level folder under `HaskellLearning/Resources/` (Data, Lottie, Media)
        as a blue folder reference (`lastKnownFileType = folder`) in PBXResourcesBuildPhase so Xcode
        preserves subdirectories in the app bundle (`App.app/Data`, `App.app/Lottie`, `App.app/Media`)
        and avoids filename collisions.
        """
        group_uuid = self.uuids.get(f"PBXGroup::{rel_prefix}")
        children: List[Tuple[str, str]] = []

        entries = sorted(
            [p for p in res_dir.iterdir() if not p.name.startswith(".")],
            key=lambda p: (0 if p.is_dir() else 1, p.name.lower()),
        )

        for entry in entries:
            entry_rel = f"{rel_prefix}/{entry.name}"
            ref_uuid = self.uuids.get(f"PBXFileReference::{entry_rel}")
            bf_uuid = self.uuids.get(f"PBXBuildFile::Resources::{entry_rel}")

            if entry.is_dir():
                file_type = "folder"
            else:
                file_type = guess_file_type(entry)

            self.file_refs.append(
                FileRefEntry(
                    uuid=ref_uuid,
                    name=entry.name,
                    path=entry.name,
                    file_type=file_type,
                )
            )
            self.build_files.append(
                BuildFileEntry(
                    uuid=bf_uuid,
                    file_ref_uuid=ref_uuid,
                    file_name=entry.name,
                    phase="Resources",
                )
            )
            self.resource_build_files.append((bf_uuid, f"{entry.name} in Resources"))
            self.discovered_resource_entries.append(entry_rel)
            children.append((ref_uuid, entry.name))

        group = GroupEntry(
            uuid=group_uuid,
            name=None,
            path=res_dir.name,
            children=children,
        )
        self.groups.append(group)
        return group

    def render_pbxproj(self) -> str:
        lines: List[str] = []
        lines.append("// !$*UTF8*$!")
        lines.append("{")
        lines.append("\tarchiveVersion = 1;")
        lines.append("\tclasses = {")
        lines.append("\t};")
        lines.append("\tobjectVersion = 56;")
        lines.append("\tobjects = {")
        lines.append("")

        # 1. PBXBuildFile
        lines.append("/* Begin PBXBuildFile section */")
        for bf in sorted(self.build_files, key=lambda b: b.uuid):
            comment = f"{bf.file_name} in {bf.phase}"
            settings_part = f" settings = {bf.settings};" if bf.settings else ""
            lines.append(
                f"\t\t{bf.uuid} /* {comment} */ = "
                f"{{isa = PBXBuildFile; fileRef = {bf.file_ref_uuid} /* {bf.file_name} */;{settings_part} }};"
            )
        lines.append("/* End PBXBuildFile section */")
        lines.append("")

        # 2. PBXContainerItemProxy
        lines.append("/* Begin PBXContainerItemProxy section */")
        lines.append(f"\t\t{self.widget_proxy_uuid} /* PBXContainerItemProxy */ = {{")
        lines.append("\t\t\tisa = PBXContainerItemProxy;")
        lines.append(f"\t\t\tcontainerPortal = {self.project_uuid} /* Project object */;")
        lines.append("\t\t\tproxyType = 1;")
        lines.append(f"\t\t\tremoteGlobalIDString = {self.widget_target_uuid};")
        lines.append(f"\t\t\tremoteInfo = {WIDGET_TARGET_NAME};")
        lines.append("\t\t};")
        lines.append(f"\t\t{self.test_proxy_uuid} /* PBXContainerItemProxy */ = {{")
        lines.append("\t\t\tisa = PBXContainerItemProxy;")
        lines.append(f"\t\t\tcontainerPortal = {self.project_uuid} /* Project object */;")
        lines.append("\t\t\tproxyType = 1;")
        lines.append(f"\t\t\tremoteGlobalIDString = {self.target_uuid};")
        lines.append(f"\t\t\tremoteInfo = {PROJECT_NAME};")
        lines.append("\t\t};")
        lines.append(f"\t\t{self.uitest_proxy_uuid} /* PBXContainerItemProxy */ = {{")
        lines.append("\t\t\tisa = PBXContainerItemProxy;")
        lines.append(f"\t\t\tcontainerPortal = {self.project_uuid} /* Project object */;")
        lines.append("\t\t\tproxyType = 1;")
        lines.append(f"\t\t\tremoteGlobalIDString = {self.target_uuid};")
        lines.append(f"\t\t\tremoteInfo = {PROJECT_NAME};")
        lines.append("\t\t};")
        lines.append("/* End PBXContainerItemProxy section */")
        lines.append("")

        # 3. PBXCopyFilesBuildPhase (Embed Foundation Extensions)
        lines.append("/* Begin PBXCopyFilesBuildPhase section */")
        lines.append(f"\t\t{self.embed_extensions_phase_uuid} /* Embed Foundation Extensions */ = {{")
        lines.append("\t\t\tisa = PBXCopyFilesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append('\t\t\tdstPath = "";')
        lines.append("\t\t\tdstSubfolderSpec = 13;")
        lines.append("\t\t\tfiles = (")
        lines.append(
            f"\t\t\t\t{self.embed_widget_bf_uuid} "
            f"/* {WIDGET_TARGET_NAME}.appex in Embed Foundation Extensions */,"
        )
        lines.append("\t\t\t);")
        lines.append('\t\t\tname = "Embed Foundation Extensions";')
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")
        lines.append("/* End PBXCopyFilesBuildPhase section */")
        lines.append("")

        # 4. PBXFileReference
        lines.append("/* Begin PBXFileReference section */")
        for ref in sorted(self.file_refs, key=lambda r: r.uuid):
            parts = ["isa = PBXFileReference"]
            if ref.explicit_type:
                parts.append(f"explicitFileType = {pbx_quote(ref.explicit_type)}")
            if ref.include_in_index is not None:
                parts.append(f"includeInIndex = {ref.include_in_index}")
            if ref.file_type:
                parts.append(f"lastKnownFileType = {pbx_quote(ref.file_type)}")
            if ref.emit_name:
                parts.append(f"name = {pbx_quote(ref.name)}")
            parts.append(f"path = {pbx_quote(ref.path)}")
            parts.append(f"sourceTree = {pbx_quote(ref.source_tree)}")
            body = "; ".join(parts) + ";"
            lines.append(f"\t\t{ref.uuid} /* {ref.name} */ = {{{body} }};")
        lines.append("/* End PBXFileReference section */")
        lines.append("")

        # 5. PBXFrameworksBuildPhase
        lines.append("/* Begin PBXFrameworksBuildPhase section */")
        lines.append(f"\t\t{self.frameworks_phase_uuid} /* Frameworks */ = {{")
        lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.app_framework_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.widget_frameworks_phase_uuid} /* Frameworks */ = {{")
        lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.widget_framework_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.test_frameworks_phase_uuid} /* Frameworks */ = {{")
        lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.uitest_frameworks_phase_uuid} /* Frameworks */ = {{")
        lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")
        lines.append("/* End PBXFrameworksBuildPhase section */")
        lines.append("")

        # 6. PBXGroup
        lines.append("/* Begin PBXGroup section */")
        for grp in sorted(self.groups, key=lambda g: g.uuid):
            label = grp.path or grp.name or ""
            comment_str = f" /* {label} */" if label else ""
            lines.append(f"\t\t{grp.uuid}{comment_str} = {{")
            lines.append("\t\t\tisa = PBXGroup;")
            lines.append("\t\t\tchildren = (")
            for child_uuid, child_comment in grp.children:
                lines.append(f"\t\t\t\t{child_uuid} /* {child_comment} */,")
            lines.append("\t\t\t);")
            if grp.name is not None:
                lines.append(f"\t\t\tname = {pbx_quote(grp.name)};")
            if grp.path is not None:
                lines.append(f"\t\t\tpath = {pbx_quote(grp.path)};")
            lines.append(f"\t\t\tsourceTree = {pbx_quote(grp.source_tree)};")
            lines.append("\t\t};")
        lines.append("/* End PBXGroup section */")
        lines.append("")

        # 7. PBXNativeTarget
        lines.append("/* Begin PBXNativeTarget section */")
        lines.append(f"\t\t{self.target_uuid} /* {PROJECT_NAME} */ = {{")
        lines.append("\t\t\tisa = PBXNativeTarget;")
        lines.append(
            f'\t\t\tbuildConfigurationList = {self.target_config_list_uuid} '
            f'/* Build configuration list for PBXNativeTarget "{PROJECT_NAME}" */;'
        )
        lines.append("\t\t\tbuildPhases = (")
        lines.append(f"\t\t\t\t{self.sources_phase_uuid} /* Sources */,")
        lines.append(f"\t\t\t\t{self.frameworks_phase_uuid} /* Frameworks */,")
        lines.append(f"\t\t\t\t{self.resources_phase_uuid} /* Resources */,")
        lines.append(f"\t\t\t\t{self.embed_extensions_phase_uuid} /* Embed Foundation Extensions */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tbuildRules = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdependencies = (")
        lines.append(f"\t\t\t\t{self.widget_dependency_uuid} /* PBXTargetDependency */,")
        lines.append("\t\t\t);")
        lines.append(f"\t\t\tname = {PROJECT_NAME};")
        lines.append(f"\t\t\tproductName = {PROJECT_NAME};")
        lines.append(f"\t\t\tproductReference = {self.product_ref_uuid} /* {PROJECT_NAME}.app */;")
        lines.append('\t\t\tproductType = "com.apple.product-type.application";')
        lines.append("\t\t};")

        lines.append(f"\t\t{self.widget_target_uuid} /* {WIDGET_TARGET_NAME} */ = {{")
        lines.append("\t\t\tisa = PBXNativeTarget;")
        lines.append(
            f'\t\t\tbuildConfigurationList = {self.widget_config_list_uuid} '
            f'/* Build configuration list for PBXNativeTarget "{WIDGET_TARGET_NAME}" */;'
        )
        lines.append("\t\t\tbuildPhases = (")
        lines.append(f"\t\t\t\t{self.widget_sources_phase_uuid} /* Sources */,")
        lines.append(f"\t\t\t\t{self.widget_frameworks_phase_uuid} /* Frameworks */,")
        lines.append(f"\t\t\t\t{self.widget_resources_phase_uuid} /* Resources */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tbuildRules = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdependencies = (")
        lines.append("\t\t\t);")
        lines.append(f"\t\t\tname = {WIDGET_TARGET_NAME};")
        lines.append(f"\t\t\tproductName = {WIDGET_TARGET_NAME};")
        lines.append(
            f"\t\t\tproductReference = {self.widget_product_ref_uuid} /* {WIDGET_TARGET_NAME}.appex */;"
        )
        lines.append('\t\t\tproductType = "com.apple.product-type.app-extension";')
        lines.append("\t\t};")

        lines.append(f"\t\t{self.test_target_uuid} /* {TEST_TARGET_NAME} */ = {{")
        lines.append("\t\t\tisa = PBXNativeTarget;")
        lines.append(
            f'\t\t\tbuildConfigurationList = {self.test_config_list_uuid} '
            f'/* Build configuration list for PBXNativeTarget "{TEST_TARGET_NAME}" */;'
        )
        lines.append("\t\t\tbuildPhases = (")
        lines.append(f"\t\t\t\t{self.test_sources_phase_uuid} /* Sources */,")
        lines.append(f"\t\t\t\t{self.test_frameworks_phase_uuid} /* Frameworks */,")
        lines.append(f"\t\t\t\t{self.test_resources_phase_uuid} /* Resources */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tbuildRules = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdependencies = (")
        lines.append(f"\t\t\t\t{self.test_dependency_uuid} /* PBXTargetDependency */,")
        lines.append("\t\t\t);")
        lines.append(f"\t\t\tname = {TEST_TARGET_NAME};")
        lines.append(f"\t\t\tproductName = {TEST_TARGET_NAME};")
        lines.append(f"\t\t\tproductReference = {self.test_product_ref_uuid} /* {TEST_TARGET_NAME}.xctest */;")
        lines.append('\t\t\tproductType = "com.apple.product-type.bundle.unit-test";')
        lines.append("\t\t};")

        lines.append(f"\t\t{self.uitest_target_uuid} /* {UITEST_TARGET_NAME} */ = {{")
        lines.append("\t\t\tisa = PBXNativeTarget;")
        lines.append(
            f'\t\t\tbuildConfigurationList = {self.uitest_config_list_uuid} '
            f'/* Build configuration list for PBXNativeTarget "{UITEST_TARGET_NAME}" */;'
        )
        lines.append("\t\t\tbuildPhases = (")
        lines.append(f"\t\t\t\t{self.uitest_sources_phase_uuid} /* Sources */,")
        lines.append(f"\t\t\t\t{self.uitest_frameworks_phase_uuid} /* Frameworks */,")
        lines.append(f"\t\t\t\t{self.uitest_resources_phase_uuid} /* Resources */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tbuildRules = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdependencies = (")
        lines.append(f"\t\t\t\t{self.uitest_dependency_uuid} /* PBXTargetDependency */,")
        lines.append("\t\t\t);")
        lines.append(f"\t\t\tname = {UITEST_TARGET_NAME};")
        lines.append(f"\t\t\tproductName = {UITEST_TARGET_NAME};")
        lines.append(
            f"\t\t\tproductReference = {self.uitest_product_ref_uuid} /* {UITEST_TARGET_NAME}.xctest */;"
        )
        lines.append('\t\t\tproductType = "com.apple.product-type.bundle.ui-testing";')
        lines.append("\t\t};")
        lines.append("/* End PBXNativeTarget section */")
        lines.append("")

        # 8. PBXProject
        lines.append("/* Begin PBXProject section */")
        lines.append(f"\t\t{self.project_uuid} /* Project object */ = {{")
        lines.append("\t\t\tisa = PBXProject;")
        lines.append("\t\t\tattributes = {")
        lines.append("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
        lines.append(f"\t\t\t\tLastSwiftUpdateCheck = {XCODE_UPGRADE_CHECK};")
        lines.append(f"\t\t\t\tLastUpgradeCheck = {XCODE_UPGRADE_CHECK};")
        lines.append("\t\t\t\tTargetAttributes = {")
        lines.append(f"\t\t\t\t\t{self.target_uuid} = {{")
        lines.append(f"\t\t\t\t\t\tCreatedOnToolsVersion = {XCODE_TOOLS_VERSION};")
        lines.append(f"\t\t\t\t\t\tDevelopmentTeam = {self.development_team};")
        lines.append("\t\t\t\t\t};")
        lines.append(f"\t\t\t\t\t{self.widget_target_uuid} = {{")
        lines.append(f"\t\t\t\t\t\tCreatedOnToolsVersion = {XCODE_TOOLS_VERSION};")
        lines.append(f"\t\t\t\t\t\tDevelopmentTeam = {self.development_team};")
        lines.append("\t\t\t\t\t};")
        lines.append(f"\t\t\t\t\t{self.test_target_uuid} = {{")
        lines.append(f"\t\t\t\t\t\tCreatedOnToolsVersion = {XCODE_TOOLS_VERSION};")
        lines.append(f"\t\t\t\t\t\tDevelopmentTeam = {self.development_team};")
        lines.append(f"\t\t\t\t\t\tTestTargetID = {self.target_uuid};")
        lines.append("\t\t\t\t\t};")
        lines.append(f"\t\t\t\t\t{self.uitest_target_uuid} = {{")
        lines.append(f"\t\t\t\t\t\tCreatedOnToolsVersion = {XCODE_TOOLS_VERSION};")
        lines.append(f"\t\t\t\t\t\tDevelopmentTeam = {self.development_team};")
        lines.append(f"\t\t\t\t\t\tTestTargetID = {self.target_uuid};")
        lines.append("\t\t\t\t\t};")
        lines.append("\t\t\t\t};")
        lines.append("\t\t\t};")
        lines.append(
            f'\t\t\tbuildConfigurationList = {self.project_config_list_uuid} '
            f'/* Build configuration list for PBXProject "{PROJECT_NAME}" */;'
        )
        lines.append('\t\t\tcompatibilityVersion = "Xcode 15.0";')
        lines.append('\t\t\tdevelopmentRegion = "zh-Hans";')
        lines.append("\t\t\thasScannedForEncodings = 0;")
        lines.append("\t\t\tknownRegions = (")
        lines.append('\t\t\t\t"zh-Hans",')
        lines.append("\t\t\t\ten,")
        lines.append("\t\t\t\tBase,")
        lines.append("\t\t\t);")
        lines.append(f"\t\t\tmainGroup = {self.main_group_uuid};")
        lines.append(f"\t\t\tproductRefGroup = {self.products_group_uuid} /* Products */;")
        lines.append('\t\t\tprojectDirPath = "";')
        lines.append('\t\t\tprojectRoot = "";')
        lines.append("\t\t\ttargets = (")
        lines.append(f"\t\t\t\t{self.target_uuid} /* {PROJECT_NAME} */,")
        lines.append(f"\t\t\t\t{self.widget_target_uuid} /* {WIDGET_TARGET_NAME} */,")
        lines.append(f"\t\t\t\t{self.test_target_uuid} /* {TEST_TARGET_NAME} */,")
        lines.append(f"\t\t\t\t{self.uitest_target_uuid} /* {UITEST_TARGET_NAME} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t};")
        lines.append("/* End PBXProject section */")
        lines.append("")

        # 9. PBXResourcesBuildPhase
        lines.append("/* Begin PBXResourcesBuildPhase section */")
        lines.append(f"\t\t{self.resources_phase_uuid} /* Resources */ = {{")
        lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.resource_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.widget_resources_phase_uuid} /* Resources */ = {{")
        lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.widget_resource_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.test_resources_phase_uuid} /* Resources */ = {{")
        lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.uitest_resources_phase_uuid} /* Resources */ = {{")
        lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")
        lines.append("/* End PBXResourcesBuildPhase section */")
        lines.append("")

        # 10. PBXSourcesBuildPhase
        lines.append("/* Begin PBXSourcesBuildPhase section */")
        lines.append(f"\t\t{self.sources_phase_uuid} /* Sources */ = {{")
        lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.source_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.widget_sources_phase_uuid} /* Sources */ = {{")
        lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.widget_source_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.test_sources_phase_uuid} /* Sources */ = {{")
        lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.test_source_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")

        lines.append(f"\t\t{self.uitest_sources_phase_uuid} /* Sources */ = {{")
        lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
        lines.append("\t\t\tbuildActionMask = 2147483647;")
        lines.append("\t\t\tfiles = (")
        for bf_uuid, comment in self.uitest_source_build_files:
            lines.append(f"\t\t\t\t{bf_uuid} /* {comment} */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        lines.append("\t\t};")
        lines.append("/* End PBXSourcesBuildPhase section */")
        lines.append("")

        # 11. PBXTargetDependency
        lines.append("/* Begin PBXTargetDependency section */")
        lines.append(f"\t\t{self.widget_dependency_uuid} /* PBXTargetDependency */ = {{")
        lines.append("\t\t\tisa = PBXTargetDependency;")
        lines.append(f"\t\t\ttarget = {self.widget_target_uuid} /* {WIDGET_TARGET_NAME} */;")
        lines.append(f"\t\t\ttargetProxy = {self.widget_proxy_uuid} /* PBXContainerItemProxy */;")
        lines.append("\t\t};")
        lines.append(f"\t\t{self.test_dependency_uuid} /* PBXTargetDependency */ = {{")
        lines.append("\t\t\tisa = PBXTargetDependency;")
        lines.append(f"\t\t\ttarget = {self.target_uuid} /* {PROJECT_NAME} */;")
        lines.append(f"\t\t\ttargetProxy = {self.test_proxy_uuid} /* PBXContainerItemProxy */;")
        lines.append("\t\t};")
        lines.append(f"\t\t{self.uitest_dependency_uuid} /* PBXTargetDependency */ = {{")
        lines.append("\t\t\tisa = PBXTargetDependency;")
        lines.append(f"\t\t\ttarget = {self.target_uuid} /* {PROJECT_NAME} */;")
        lines.append(f"\t\t\ttargetProxy = {self.uitest_proxy_uuid} /* PBXContainerItemProxy */;")
        lines.append("\t\t};")
        lines.append("/* End PBXTargetDependency section */")
        lines.append("")

        # 12. XCBuildConfiguration
        lines.append("/* Begin XCBuildConfiguration section */")
        lines.extend(self._render_project_config(self.project_debug_uuid, "Debug", is_release=False))
        lines.extend(self._render_project_config(self.project_release_uuid, "Release", is_release=True))
        lines.extend(self._render_target_config(self.target_debug_uuid, "Debug", is_release=False))
        lines.extend(self._render_target_config(self.target_release_uuid, "Release", is_release=True))
        lines.extend(self._render_widget_target_config(self.widget_debug_uuid, "Debug", is_release=False))
        lines.extend(self._render_widget_target_config(self.widget_release_uuid, "Release", is_release=True))
        lines.extend(self._render_test_target_config(self.test_debug_uuid, "Debug"))
        lines.extend(self._render_test_target_config(self.test_release_uuid, "Release"))
        lines.extend(self._render_uitest_target_config(self.uitest_debug_uuid, "Debug"))
        lines.extend(self._render_uitest_target_config(self.uitest_release_uuid, "Release"))
        lines.append("/* End XCBuildConfiguration section */")
        lines.append("")

        # 13. XCConfigurationList
        lines.append("/* Begin XCConfigurationList section */")
        lines.append(
            f'\t\t{self.project_config_list_uuid} /* Build configuration list for PBXProject "{PROJECT_NAME}" */ = {{'
        )
        lines.append("\t\t\tisa = XCConfigurationList;")
        lines.append("\t\t\tbuildConfigurations = (")
        lines.append(f"\t\t\t\t{self.project_debug_uuid} /* Debug */,")
        lines.append(f"\t\t\t\t{self.project_release_uuid} /* Release */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
        lines.append("\t\t\tdefaultConfigurationName = Release;")
        lines.append("\t\t};")

        lines.append(
            f'\t\t{self.target_config_list_uuid} /* Build configuration list for PBXNativeTarget "{PROJECT_NAME}" */ = {{'
        )
        lines.append("\t\t\tisa = XCConfigurationList;")
        lines.append("\t\t\tbuildConfigurations = (")
        lines.append(f"\t\t\t\t{self.target_debug_uuid} /* Debug */,")
        lines.append(f"\t\t\t\t{self.target_release_uuid} /* Release */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
        lines.append("\t\t\tdefaultConfigurationName = Release;")
        lines.append("\t\t};")

        lines.append(
            f'\t\t{self.widget_config_list_uuid} /* Build configuration list for PBXNativeTarget "{WIDGET_TARGET_NAME}" */ = {{'
        )
        lines.append("\t\t\tisa = XCConfigurationList;")
        lines.append("\t\t\tbuildConfigurations = (")
        lines.append(f"\t\t\t\t{self.widget_debug_uuid} /* Debug */,")
        lines.append(f"\t\t\t\t{self.widget_release_uuid} /* Release */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
        lines.append("\t\t\tdefaultConfigurationName = Release;")
        lines.append("\t\t};")

        lines.append(
            f'\t\t{self.test_config_list_uuid} /* Build configuration list for PBXNativeTarget "{TEST_TARGET_NAME}" */ = {{'
        )
        lines.append("\t\t\tisa = XCConfigurationList;")
        lines.append("\t\t\tbuildConfigurations = (")
        lines.append(f"\t\t\t\t{self.test_debug_uuid} /* Debug */,")
        lines.append(f"\t\t\t\t{self.test_release_uuid} /* Release */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
        lines.append("\t\t\tdefaultConfigurationName = Release;")
        lines.append("\t\t};")

        lines.append(
            f'\t\t{self.uitest_config_list_uuid} /* Build configuration list for PBXNativeTarget "{UITEST_TARGET_NAME}" */ = {{'
        )
        lines.append("\t\t\tisa = XCConfigurationList;")
        lines.append("\t\t\tbuildConfigurations = (")
        lines.append(f"\t\t\t\t{self.uitest_debug_uuid} /* Debug */,")
        lines.append(f"\t\t\t\t{self.uitest_release_uuid} /* Release */,")
        lines.append("\t\t\t);")
        lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
        lines.append("\t\t\tdefaultConfigurationName = Release;")
        lines.append("\t\t};")
        lines.append("/* End XCConfigurationList section */")
        lines.append("")

        lines.append("\t};")
        lines.append(f"\trootObject = {self.project_uuid} /* Project object */;")
        lines.append("}")
        lines.append("")
        return "\n".join(lines)

    def _render_project_config(self, uuid: str, name: str, is_release: bool) -> List[str]:
        settings: List[Tuple[str, str]] = [
            ("ALWAYS_SEARCH_USER_PATHS", "NO"),
            ("ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS", "YES"),
            ("CLANG_ANALYZER_NONNULL", "YES"),
            ("CLANG_CXX_LANGUAGE_STANDARD", '"gnu++20"'),
            ("CLANG_ENABLE_MODULES", "YES"),
            ("CLANG_ENABLE_OBJC_ARC", "YES"),
            ("CLANG_ENABLE_OBJC_WEAK", "YES"),
            ("COPY_PHASE_STRIP", "NO"),
            ("DEBUG_INFORMATION_FORMAT", '"dwarf-with-dsym"' if is_release else "dwarf"),
            ("DEVELOPMENT_TEAM", self.development_team),
            ("ENABLE_NS_ASSERTIONS", "NO" if is_release else "YES"),
            ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
            ("ENABLE_USER_SCRIPT_SANDBOXING", "YES"),
            ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
            ("GCC_NO_COMMON_BLOCKS", "YES"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("MTL_ENABLE_DEBUG_INFO", "NO" if is_release else "INCLUDE_SOURCE"),
            ("MTL_FAST_MATH", "YES"),
            ("SDKROOT", "iphoneos"),
            ("SWIFT_VERSION", SWIFT_VERSION),
            ("TARGETED_DEVICE_FAMILY", '"1,2"'),
        ]
        if is_release:
            settings.extend(
                [
                    ("SWIFT_COMPILATION_MODE", "wholemodule"),
                    ("SWIFT_OPTIMIZATION_LEVEL", '"-O"'),
                    ("VALIDATE_PRODUCT", "YES"),
                ]
            )
        else:
            settings.extend(
                [
                    ("ENABLE_TESTABILITY", "YES"),
                    ("GCC_DYNAMIC_NO_PIC", "NO"),
                    ("GCC_OPTIMIZATION_LEVEL", "0"),
                    ("ONLY_ACTIVE_ARCH", "YES"),
                    ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", '"DEBUG $(inherited)"'),
                    ("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'),
                ]
            )

        out = [
            f"\t\t{uuid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
        ]
        for k, v in sorted(settings, key=lambda pair: pair[0]):
            out.append(f"\t\t\t\t{k} = {v};")
        out.append("\t\t\t};")
        out.append(f"\t\t\tname = {name};")
        out.append("\t\t};")
        return out

    def _render_target_config(self, uuid: str, name: str, is_release: bool) -> List[str]:
        settings: List[Tuple[str, str]] = [
            ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
            ("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME", "AccentColor"),
            ("CODE_SIGN_ENTITLEMENTS", f'"{APP_SOURCE_DIR}/HaskellLearning.entitlements"'),
            ("CODE_SIGN_STYLE", "Automatic"),
            ("CURRENT_PROJECT_VERSION", CURRENT_PROJECT_VERSION),
            ("DEVELOPMENT_TEAM", self.development_team),
            ("ENABLE_PREVIEWS", "YES"),
            ("GENERATE_INFOPLIST_FILE", "NO"),
            ("INFOPLIST_FILE", f"{APP_SOURCE_DIR}/Info.plist"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("MARKETING_VERSION", MARKETING_VERSION),
            ("PRODUCT_BUNDLE_IDENTIFIER", f'"{BUNDLE_IDENTIFIER}"'),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SDKROOT", "iphoneos"),
            ("STRING_CATALOG_GENERATE_SYMBOLS", "YES"),
            ("SUPPORTS_MACCATALYST", "NO"),
            ("SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD", "NO"),
            ("SWIFT_EMIT_LOC_STRINGS", "YES"),
            ("SWIFT_VERSION", SWIFT_VERSION),
            ("TARGETED_DEVICE_FAMILY", '"1,2"'),
        ]
        if is_release:
            settings.append(("SWIFT_COMPILATION_MODE", "wholemodule"))
            settings.append(("SWIFT_OPTIMIZATION_LEVEL", '"-O"'))
        else:
            settings.append(("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'))

        out = [
            f"\t\t{uuid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
        ]
        for k, v in sorted(settings, key=lambda pair: pair[0]):
            out.append(f"\t\t\t\t{k} = {v};")
        out.append("\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (")
        out.append('\t\t\t\t\t"$(inherited)",')
        out.append('\t\t\t\t\t"@executable_path/Frameworks",')
        out.append("\t\t\t\t);")
        out.append("\t\t\t};")
        out.append(f"\t\t\tname = {name};")
        out.append("\t\t};")
        return out

    def _render_widget_target_config(self, uuid: str, name: str, is_release: bool) -> List[str]:
        settings: List[Tuple[str, str]] = [
            ("APPLICATION_EXTENSION_API_ONLY", "YES"),
            ("CODE_SIGN_STYLE", "Automatic"),
            ("CURRENT_PROJECT_VERSION", CURRENT_PROJECT_VERSION),
            ("DEVELOPMENT_TEAM", self.development_team),
            ("ENABLE_PREVIEWS", "YES"),
            ("GENERATE_INFOPLIST_FILE", "NO"),
            ("INFOPLIST_FILE", f"{WIDGET_SOURCE_DIR}/Info.plist"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("MARKETING_VERSION", MARKETING_VERSION),
            ("PRODUCT_BUNDLE_IDENTIFIER", f'"{WIDGET_BUNDLE_IDENTIFIER}"'),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SDKROOT", "iphoneos"),
            ("SKIP_INSTALL", "YES"),
            ("SUPPORTS_MACCATALYST", "NO"),
            ("SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD", "NO"),
            ("SWIFT_EMIT_LOC_STRINGS", "YES"),
            ("SWIFT_VERSION", WIDGET_SWIFT_VERSION),
            ("TARGETED_DEVICE_FAMILY", '"1,2"'),
        ]
        if is_release:
            settings.append(("SWIFT_COMPILATION_MODE", "wholemodule"))
            settings.append(("SWIFT_OPTIMIZATION_LEVEL", '"-O"'))
        else:
            settings.append(("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'))

        out = [
            f"\t\t{uuid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
        ]
        for k, v in sorted(settings, key=lambda pair: pair[0]):
            out.append(f"\t\t\t\t{k} = {v};")
        out.append("\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (")
        out.append('\t\t\t\t\t"$(inherited)",')
        out.append('\t\t\t\t\t"@executable_path/Frameworks",')
        out.append('\t\t\t\t\t"@executable_path/../../Frameworks",')
        out.append("\t\t\t\t);")
        out.append("\t\t\t};")
        out.append(f"\t\t\tname = {name};")
        out.append("\t\t};")
        return out

    def _render_test_target_config(self, uuid: str, name: str) -> List[str]:
        settings: List[Tuple[str, str]] = [
            ("BUNDLE_LOADER", '"$(TEST_HOST)"'),
            ("CODE_SIGN_STYLE", "Automatic"),
            ("DEVELOPMENT_TEAM", self.development_team),
            ("GENERATE_INFOPLIST_FILE", "YES"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("PRODUCT_BUNDLE_IDENTIFIER", f'"{TEST_BUNDLE_IDENTIFIER}"'),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SDKROOT", "iphoneos"),
            ("SWIFT_VERSION", SWIFT_VERSION),
            ("TARGETED_DEVICE_FAMILY", '"1,2"'),
            (
                "TEST_HOST",
                f'"$(BUILT_PRODUCTS_DIR)/{PROJECT_NAME}.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/{PROJECT_NAME}"',
            ),
        ]
        out = [
            f"\t\t{uuid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
        ]
        for k, v in settings:
            out.append(f"\t\t\t\t{k} = {v};")
        out.append("\t\t\t};")
        out.append(f"\t\t\tname = {name};")
        out.append("\t\t};")
        return out

    def _render_uitest_target_config(self, uuid: str, name: str) -> List[str]:
        settings: List[Tuple[str, str]] = [
            ("CODE_SIGN_STYLE", "Automatic"),
            ("DEVELOPMENT_TEAM", self.development_team),
            ("GENERATE_INFOPLIST_FILE", "YES"),
            ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
            ("PRODUCT_BUNDLE_IDENTIFIER", f'"{UITEST_BUNDLE_IDENTIFIER}"'),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SDKROOT", "iphoneos"),
            ("SWIFT_VERSION", SWIFT_VERSION),
            ("TARGETED_DEVICE_FAMILY", '"1,2"'),
            ("TEST_TARGET_NAME", PROJECT_NAME),
        ]
        out = [
            f"\t\t{uuid} /* {name} */ = {{",
            "\t\t\tisa = XCBuildConfiguration;",
            "\t\t\tbuildSettings = {",
        ]
        for k, v in settings:
            out.append(f"\t\t\t\t{k} = {v};")
        out.append("\t\t\t};")
        out.append(f"\t\t\tname = {name};")
        out.append("\t\t};")
        return out

    def render_xcscheme(self) -> str:
        return f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "{XCODE_UPGRADE_CHECK}"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES"
      buildArchitectures = "Automatic">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{self.target_uuid}"
               BuildableName = "{PROJECT_NAME}.app"
               BlueprintName = "{PROJECT_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{self.test_target_uuid}"
               BuildableName = "{TEST_TARGET_NAME}.xctest"
               BlueprintName = "{TEST_TARGET_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </TestableReference>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{self.uitest_target_uuid}"
               BuildableName = "{UITEST_TARGET_NAME}.xctest"
               BlueprintName = "{UITEST_TARGET_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{self.target_uuid}"
            BuildableName = "{PROJECT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{self.target_uuid}"
            BuildableName = "{PROJECT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''

    def render_xcworkspacedata(self) -> str:
        return '''<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
'''

    def write(self, dry_run: bool = False) -> None:
        pbxproj_content = self.render_pbxproj()
        xcscheme_content = self.render_xcscheme()
        workspace_content = self.render_xcworkspacedata()

        xcodeproj_dir = self.repo_root / f"{PROJECT_NAME}.xcodeproj"
        pbxproj_path = xcodeproj_dir / "project.pbxproj"
        scheme_path = xcodeproj_dir / "xcshareddata" / "xcschemes" / f"{PROJECT_NAME}.xcscheme"
        workspace_path = xcodeproj_dir / "project.xcworkspace" / "contents.xcworkspacedata"

        if not dry_run:
            scheme_path.parent.mkdir(parents=True, exist_ok=True)
            workspace_path.parent.mkdir(parents=True, exist_ok=True)
            pbxproj_path.write_text(pbxproj_content, encoding="utf-8")
            scheme_path.write_text(xcscheme_content, encoding="utf-8")
            workspace_path.write_text(workspace_content, encoding="utf-8")

        mode_label = "[DRY RUN] " if dry_run else ""
        print(
            f"{mode_label}Generated {PROJECT_NAME}.xcodeproj "
            f"(Xcode {XCODE_TOOLS_VERSION}, iPadOS {DEPLOYMENT_TARGET}+, "
            f"App Swift {SWIFT_VERSION}, Widget Swift {WIDGET_SWIFT_VERSION}, Team {self.development_team})"
        )
        print(f"  - App Swift sources        : {len(self.discovered_swift_files)}")
        print(f"  - App Metal shaders        : {len(self.discovered_metal_files)}")
        print(
            f"  - App Resource entries     : {len(self.discovered_resource_entries)} "
            f"({', '.join(self.discovered_resource_entries)})"
        )
        print(
            f"  - Widget Swift sources     : {len(self.discovered_widget_swift_files)} "
            f"(+ 1 shared: {WIDGET_STUDY_SESSION_ATTRS_REL})"
        )
        print(f"  - Unit test Swift sources  : {len(self.discovered_test_swift_files)}")
        print(f"  - UI test Swift sources    : {len(self.discovered_uitest_swift_files)}")
        print(f"  - Widget Resource entries  : 1 ({WIDGET_FLASHCARDS_REL})")
        print(f"  - App Target UUID          : {self.target_uuid}")
        print(f"  - Widget Target UUID       : {self.widget_target_uuid}")
        if not dry_run:
            print(f"  - Wrote                    : {pbxproj_path.relative_to(self.repo_root)}")
            print(f"  - Wrote                    : {scheme_path.relative_to(self.repo_root)}")
            print(f"  - Wrote                    : {workspace_path.relative_to(self.repo_root)}")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Generate Xcode 26.6 project for HaskellLearning + WidgetKit Extension (iPadOS 17.0+)."
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root containing HaskellLearning/ and HaskellLearningWidget/",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate discovery and rendering without writing files to disk.",
    )
    args = parser.parse_args()

    builder = XcodeProjectBuilder(args.root)
    builder.scan()
    builder.write(dry_run=args.dry_run)
    return 0


if __name__ == "__main__":
    sys.exit(main())
