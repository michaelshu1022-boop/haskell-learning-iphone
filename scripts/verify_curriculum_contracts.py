#!/usr/bin/env python3
"""
Offline Curriculum & Asset Contract Verifier for HaskellLearning (Wave 27).

Validates structural and cross-reference invariants across all 10 bundled JSON
datasets and referenced Lottie / MP4 assets:
  1. All 10 JSON datasets under HaskellLearning/Resources/Data/ parse cleanly.
  2. Zero duplicate IDs or duplicate titles across chapters, reduction scenarios,
     typeclass nodes, typed holes, typeclass edges, FP patterns, curated Hackage
     signatures, flashcards, chapter knowledge, and animations manifest.
  3. Every chapter in chapters.json has a valid relatedLab mapping, and all 5
     interactive playgrounds are pedagogically represented across the 20 chapters.
  4. Every relatedChapterId / relatedChapterIds / relatedReductionIds in
     animations_manifest.json resolves cleanly, and every referenced .mp4 and
     .json asset exists on disk, is non-empty, and passes format sanity checks.
  5. typeclass_graph.json superclass edges (both node.superclasses and edges
     with relation == "superclass") form a valid acyclic DAG with zero dangling
     node references (all edges also resolve to existing node IDs).
  6. Every reduction scenario has >= 1 variant and every variant has >= 2 steps
     with non-empty expressions (variant.expression, step.before, step.after).
  7. Every exercise, signature, pattern and flashcard names the section that
     unlocks it, and the very first section already unlocks an exercise. The app
     skips items without one, so a missing value would silently hide content.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import defaultdict, deque
from pathlib import Path
from typing import Any, Dict, List, Set, Tuple


REQUIRED_DATASETS: List[str] = [
    "animations_manifest.json",
    "chapter_knowledge.json",
    "chapters.json",
    "flashcards.json",
    "fp_patterns.json",
    "hackage_index.json",
    "hackage_signatures.json",
    "reduction_scenarios.json",
    "section_drills.json",
    "typeclass_graph.json",
]

CANONICAL_LABS: Set[str] = {
    "cubeComposer",
    "ensoDataflow",
    "opticsLens",
    "strudelRhythm",
    "strudelStudio",
}

VALID_LAB_ALIASES: Set[str] = {
    "cube", "cubecomposer", "cube_composer", "pipeline", "fold",
    "enso", "ensodataflow", "enso_dataflow", "dataflow", "luna", "monad", "micro",
    "lens", "optics", "optics_lens", "opticslens",
    "strudel", "strudelrhythm", "strudel_rhythm", "rhythm", "tidal",
    "studio", "songstudio", "song_studio", "strudelstudio", "strudel_studio", "song", "daw",
}


class ContractReport:
    def __init__(self) -> None:
        self.errors: List[str] = []
        self.warnings: List[str] = []
        self.passed: List[str] = []

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def ok(self, msg: str) -> None:
        self.passed.append(msg)


def check_unique(
    items: List[Dict[str, Any]],
    key: str,
    dataset_label: str,
    report: ContractReport,
    *,
    case_insensitive: bool = False,
) -> Set[Any]:
    seen: Dict[Any, int] = {}
    raw_values: Set[Any] = set()
    for idx, item in enumerate(items):
        val = item.get(key)
        if val is None or (isinstance(val, str) and not val.strip()):
            report.error(f"{dataset_label}[{idx}] missing or empty '{key}'")
            continue
        raw_values.add(val)
        norm = val.strip().lower() if (case_insensitive and isinstance(val, str)) else val
        if norm in seen:
            report.error(
                f"{dataset_label}: duplicate {key}={val!r} at indices {seen[norm]} and {idx}"
            )
        else:
            seen[norm] = idx
    return raw_values


def verify_dag(
    node_ids: Set[str],
    directed_edges: List[Tuple[str, str]],
    label: str,
    report: ContractReport,
) -> bool:
    """Kahn's topological sort verifying acyclic DAG and zero dangling references."""
    indegree: Dict[str, int] = {n: 0 for n in node_ids}
    adj: Dict[str, List[str]] = defaultdict(list)
    dangling = False

    for src, dst in directed_edges:
        if src not in node_ids:
            report.error(f"{label}: dangling source node '{src}' in edge ({src} -> {dst})")
            dangling = True
            continue
        if dst not in node_ids:
            report.error(f"{label}: dangling target node '{dst}' in edge ({src} -> {dst})")
            dangling = True
            continue
        if src == dst:
            report.error(f"{label}: self-loop cycle on node '{src}'")
            return False
        adj[src].append(dst)
        indegree[dst] += 1

    if dangling:
        return False

    q = deque(sorted(n for n, deg in indegree.items() if deg == 0))
    visited = 0
    while q:
        cur = q.popleft()
        visited += 1
        for nxt in adj[cur]:
            indegree[nxt] -= 1
            if indegree[nxt] == 0:
                q.append(nxt)

    if visited != len(node_ids):
        cyclic = sorted(n for n, deg in indegree.items() if deg > 0)
        report.error(f"{label}: cycle detected involving nodes {cyclic}")
        return False
    return True


def run_contracts(repo_root: Path) -> ContractReport:
    report = ContractReport()
    res_root = repo_root / "HaskellLearning" / "Resources"
    data_dir = res_root / "Data"
    lottie_dir = res_root / "Lottie"
    media_dir = res_root / "Media"

    # 1. Parse all 9 JSON datasets
    parsed: Dict[str, Any] = {}
    for fname in REQUIRED_DATASETS:
        fpath = data_dir / fname
        if not fpath.is_file():
            report.error(f"Missing required dataset: {fpath.relative_to(repo_root)}")
            continue
        try:
            parsed[fname] = json.loads(fpath.read_text(encoding="utf-8"))
        except Exception as exc:
            report.error(f"JSON parse failure in {fname}: {exc}")

    if len(parsed) == len(REQUIRED_DATASETS):
        report.ok(f"All {len(REQUIRED_DATASETS)} bundled JSON datasets parsed with 0 errors")
    else:
        return report

    chapters: List[Dict[str, Any]] = parsed["chapters.json"]
    knowledge: List[Dict[str, Any]] = parsed["chapter_knowledge.json"]
    reductions: List[Dict[str, Any]] = parsed["reduction_scenarios.json"]
    section_drills_doc: Dict[str, Any] = parsed["section_drills.json"]
    section_drills: List[Dict[str, Any]] = (
        section_drills_doc.get("drills", []) if isinstance(section_drills_doc, dict) else []
    )
    tc_graph: Dict[str, Any] = parsed["typeclass_graph.json"]
    patterns: List[Dict[str, Any]] = parsed["fp_patterns.json"]
    hackage_curated: List[Dict[str, Any]] = parsed["hackage_signatures.json"]
    flashcards: List[Dict[str, Any]] = parsed["flashcards.json"]
    animations: List[Dict[str, Any]] = parsed["animations_manifest.json"]
    hackage_index: Dict[str, Any] = parsed["hackage_index.json"]

    # 2. Uniqueness of IDs & Titles across all datasets
    err_before = len(report.errors)
    chapter_ids = check_unique(chapters, "id", "chapters.json", report)
    check_unique(chapters, "title", "chapters.json", report, case_insensitive=True)
    check_unique(chapters, "slug", "chapters.json", report, case_insensitive=True)

    knowledge_cids = check_unique(knowledge, "chapterId", "chapter_knowledge.json", report)
    for cid in sorted(knowledge_cids):
        if cid not in chapter_ids:
            report.error(f"chapter_knowledge.json references non-existent chapterId={cid}")

    reduction_ids = check_unique(reductions, "id", "reduction_scenarios.json", report)
    check_unique(reductions, "title", "reduction_scenarios.json", report, case_insensitive=True)

    tc_nodes = tc_graph.get("nodes", [])
    tc_edges = tc_graph.get("edges", [])
    tc_holes = tc_graph.get("typedHoles", [])
    tc_node_ids = check_unique(tc_nodes, "id", "typeclass_graph.json[nodes]", report)
    check_unique(tc_edges, "id", "typeclass_graph.json[edges]", report)
    check_unique(tc_holes, "id", "typeclass_graph.json[typedHoles]", report)
    check_unique(tc_holes, "title", "typeclass_graph.json[typedHoles]", report, case_insensitive=True)

    check_unique(patterns, "id", "fp_patterns.json", report)
    check_unique(patterns, "title", "fp_patterns.json", report, case_insensitive=True)

    check_unique(hackage_curated, "id", "hackage_signatures.json", report)
    check_unique(flashcards, "id", "flashcards.json", report)
    check_unique(animations, "id", "animations_manifest.json", report)
    check_unique(animations, "title", "animations_manifest.json", report, case_insensitive=True)

    if len(report.errors) == err_before:
        report.ok(
            f"Zero duplicate IDs/titles across {len(chapters)} chapters, {len(reductions)} reductions, "
            f"{len(tc_nodes)} typeclasses, {len(tc_holes)} typed holes, {len(patterns)} patterns, "
            f"{len(hackage_curated)} curated Hackage, {len(flashcards)} flashcards, {len(animations)} animations"
        )

    # Quiz options: nothing about an option's length may give the answer away.
    # Phase 0.7 covered Ch.1-5; Phase 2.1 extends the same bar to Ch.6-20 (all 140).
    def shown_length(option: str) -> int:
        return len(option.replace("`", "").replace("**", ""))

    all_quizzes = [q for ch in chapters for q in ch.get("quizzes", [])]
    longest_score = 0.0
    for quiz in all_quizzes:
        notes = quiz.get("optionNotes")
        qid = quiz.get("id", "?")
        if notes is None:
            report.error(f"chapters.json {qid}: every quiz needs optionNotes for wrong options")
            continue
        answer = quiz["correctIndex"]
        if len(notes) != len(quiz["options"]):
            report.error(f"chapters.json {qid}: optionNotes must match options one to one")
        elif any(bool(note.strip()) == (i == answer) for i, note in enumerate(notes)):
            report.error(
                f"chapters.json {qid}: every wrong option needs a note and the correct one needs none"
            )
        lengths = [shown_length(o) for o in quiz["options"]]
        if lengths[quiz["correctIndex"]] == max(lengths):
            longest_score += 1 / lengths.count(max(lengths))
    longest_rate = longest_score / max(len(all_quizzes), 1)
    if longest_rate > 0.35:
        report.error(
            f"chapters.json: always picking the longest option scores {longest_rate:.0%} across "
            f"{len(all_quizzes)} quizzes (max 35%)"
        )
    else:
        report.ok(
            f"All {len(all_quizzes)} quizzes explain every wrong option; "
            f"picking the longest scores {longest_rate:.0%}"
        )

    # 3. chapters.json relatedLab validation
    err_before = len(report.errors)
    used_labs: Set[str] = set()
    for ch in chapters:
        cid = ch.get("id")
        lab = ch.get("relatedLab")
        if not isinstance(lab, str) or not lab.strip():
            report.error(f"chapters.json Ch.{cid}: missing or null relatedLab")
            continue
        if lab.strip().lower() not in VALID_LAB_ALIASES:
            report.error(f"chapters.json Ch.{cid}: invalid relatedLab={lab!r}")
        else:
            used_labs.add(lab.strip())
    missing_canonical = sorted(CANONICAL_LABS - used_labs)
    if missing_canonical:
        report.error(
            f"chapters.json: not all 5 canonical labs are represented across chapters (missing: {missing_canonical})"
        )
    if len(report.errors) == err_before:
        report.ok(
            f"chapters.json relatedLab valid for all {len(chapters)} chapters covering all 5 labs: {sorted(used_labs)}"
        )

    # 4. animations_manifest.json cross-references & on-disk asset integrity
    err_before = len(report.errors)
    mp4_count = 0
    lottie_count = 0
    for item in animations:
        aid = item.get("id", "<unknown>")
        kind = str(item.get("kind", "")).lower()
        res_name = str(item.get("resourceName", "")).strip()
        if not res_name:
            report.error(f"animations_manifest.json [{aid}]: empty resourceName")
            continue

        # Check chapter references
        single_cid = item.get("relatedChapterId")
        if single_cid is not None and single_cid not in chapter_ids:
            report.error(f"animations_manifest.json [{aid}]: unresolved relatedChapterId={single_cid}")

        multi_cids = item.get("relatedChapterIds")
        if not isinstance(multi_cids, list) or not multi_cids:
            report.error(f"animations_manifest.json [{aid}]: missing or empty relatedChapterIds")
        else:
            for cid in multi_cids:
                if cid not in chapter_ids:
                    report.error(f"animations_manifest.json [{aid}]: unresolved relatedChapterIds entry {cid}")

        # Check reduction references
        rel_reds = item.get("relatedReductionIds")
        if not isinstance(rel_reds, list):
            report.error(f"animations_manifest.json [{aid}]: missing relatedReductionIds list")
        else:
            for rid in rel_reds:
                if rid not in reduction_ids:
                    report.error(f"animations_manifest.json [{aid}]: unresolved relatedReductionIds entry {rid!r}")

        # Check asset files on disk
        if kind == "video":
            mp4_path = media_dir / f"{res_name}.mp4"
            if not mp4_path.is_file():
                report.error(f"animations_manifest.json [{aid}]: missing MP4 file {mp4_path.relative_to(repo_root)}")
            else:
                size = mp4_path.stat().st_size
                if size < 10_000:
                    report.error(f"animations_manifest.json [{aid}]: MP4 file too small ({size} bytes): {mp4_path.name}")
                else:
                    header = mp4_path.read_bytes()[:16]
                    if b"ftyp" not in header:
                        report.error(f"animations_manifest.json [{aid}]: {mp4_path.name} missing ISO MP4 'ftyp' header")
                    mp4_count += 1
        elif kind == "lottie":
            json_path = lottie_dir / f"{res_name}.json"
            if not json_path.is_file():
                report.error(f"animations_manifest.json [{aid}]: missing Lottie JSON {json_path.relative_to(repo_root)}")
            else:
                if json_path.stat().st_size == 0:
                    report.error(f"animations_manifest.json [{aid}]: empty Lottie JSON {json_path.name}")
                else:
                    try:
                        json.loads(json_path.read_text(encoding="utf-8"))
                        lottie_count += 1
                    except Exception as exc:
                        report.error(f"animations_manifest.json [{aid}]: invalid Lottie JSON {json_path.name}: {exc}")
        else:
            report.error(f"animations_manifest.json [{aid}]: unknown kind={kind!r}")

    if len(report.errors) == err_before:
        report.ok(
            f"animations_manifest.json verified ({len(animations)} items: {mp4_count} HD MP4s + {lottie_count} Lotties, "
            f"all relatedChapterIds/relatedReductionIds & on-disk assets valid)"
        )

    # 5. typeclass_graph.json superclass DAG & zero dangling edge references
    err_before = len(report.errors)
    superclass_edges_from_nodes: List[Tuple[str, str]] = []
    for node in tc_nodes:
        nid = node["id"]
        for sup in node.get("superclasses") or []:
            superclass_edges_from_nodes.append((sup, nid))
        for sub in node.get("subclasses") or []:
            if sub not in tc_node_ids:
                report.error(f"typeclass_graph.json node '{nid}': dangling subclass '{sub}'")

    superclass_edges_from_list: List[Tuple[str, str]] = []
    for edge in tc_edges:
        src = edge.get("from", "")
        dst = edge.get("to", "")
        if src not in tc_node_ids or dst not in tc_node_ids:
            report.error(
                f"typeclass_graph.json edge '{edge.get('id')}': dangling reference ({src!r} -> {dst!r})"
            )
            continue
        if edge.get("relation") == "superclass":
            superclass_edges_from_list.append((src, dst))

    verify_dag(tc_node_ids, superclass_edges_from_nodes, "typeclass_graph.json[node.superclasses]", report)
    verify_dag(tc_node_ids, superclass_edges_from_list, "typeclass_graph.json[edges.superclass]", report)

    for hole in tc_holes:
        rel_tc = hole.get("relatedTypeclass")
        if rel_tc and rel_tc not in tc_node_ids:
            report.error(f"typeclass_graph.json typedHole '{hole.get('id')}': unknown relatedTypeclass={rel_tc!r}")

    if len(report.errors) == err_before:
        report.ok(
            f"typeclass_graph.json DAG verified ({len(tc_node_ids)} nodes, "
            f"{len(superclass_edges_from_list)} superclass edges, 0 cycles, 0 dangling references)"
        )

    # 6. reduction_scenarios.json structural & step expression contract
    err_before = len(report.errors)
    total_variants = 0
    total_steps = 0
    for sc in reductions:
        sid = sc.get("id", "<unknown>")
        variants = sc.get("variants")
        if not isinstance(variants, list) or len(variants) < 1:
            report.error(f"reduction_scenarios.json [{sid}]: must have >= 1 variant")
            continue
        for v_idx, var in enumerate(variants):
            total_variants += 1
            vid = var.get("id", f"v{v_idx}")
            expr = str(var.get("expression", "")).strip()
            if not expr:
                report.error(f"reduction_scenarios.json [{sid}/{vid}]: empty variant expression")
            steps = var.get("steps")
            if not isinstance(steps, list) or len(steps) < 2:
                report.error(
                    f"reduction_scenarios.json [{sid}/{vid}]: expected >= 2 steps, got {len(steps) if isinstance(steps, list) else 0}"
                )
                continue
            for s_idx, step in enumerate(steps):
                total_steps += 1
                before = str(step.get("before", ""))
                redex = str(step.get("redex", ""))
                after = str(step.get("after", ""))
                full_expr = f"{before}{redex}{after}".strip()
                if not full_expr:
                    report.error(
                        f"reduction_scenarios.json [{sid}/{vid}] step {s_idx}: empty step expression (before+redex+after)"
                    )

    if len(report.errors) == err_before:
        report.ok(
            f"reduction_scenarios.json verified ({len(reductions)} scenarios, {total_variants} variants, {total_steps} steps)"
        )

    # 7. unlockSectionId contract
    err_before = len(report.errors)
    section_ids_in_order: List[str] = [
        sec["id"] for ch in chapters for sec in ch.get("sections", []) if sec.get("id")
    ]
    section_chapter = {
        sec["id"]: ch["id"] for ch in chapters for sec in ch.get("sections", []) if sec.get("id")
    }
    section_position = {sid: idx for idx, sid in enumerate(section_ids_in_order)}
    exercises = [v for sc in reductions for v in sc.get("variants", [])] + tc_graph.get("typedHoles", [])
    unlockable = {
        "practice": exercises,
        "section_drills.json": section_drills,
        "hackage_signatures.json": hackage_curated,
        "fp_patterns.json": patterns,
        "flashcards.json": flashcards,
    }
    for source, items in unlockable.items():
        for item in items:
            if item.get("unlockSectionId") not in section_chapter:
                report.error(f"{source} [{item.get('id')}]: unlockSectionId {item.get('unlockSectionId')!r} is not a section")
    for card in flashcards:
        unlock_chapter = section_chapter.get(card.get("unlockSectionId"))
        if unlock_chapter is not None and unlock_chapter != card.get("chapterId"):
            report.error(f"flashcards.json [{card['id']}]: unlocked in chapter {unlock_chapter} but filed under {card['chapterId']}")
    first_section = next(iter(section_chapter), None)
    if not any(e.get("unlockSectionId") == first_section for e in exercises):
        report.error(f"no exercise is unlocked by the first section {first_section!r}")
    if len(report.errors) == err_before:
        report.ok(f"every one of {sum(map(len, unlockable.values()))} practice and reference items has a valid unlock section")

    # 8. section_drills.json shape + every section has a dedicated Step-2 practice
    err_before = len(report.errors)
    if not isinstance(section_drills_doc, dict) or not isinstance(section_drills, list):
        report.error("section_drills.json: expected object with drills array")
    else:
        check_unique(section_drills, "id", "section_drills.json", report)
        drill_unlocks: Set[str] = set()
        for drill in section_drills:
            did = drill.get("id", "?")
            kind = drill.get("kind")
            unlock = drill.get("unlockSectionId")
            if kind not in {"predictOutput", "orderSteps"}:
                report.error(f"section_drills.json [{did}]: kind must be predictOutput or orderSteps")
            if unlock in drill_unlocks:
                report.error(f"section_drills.json: duplicate unlockSectionId {unlock!r}")
            drill_unlocks.add(unlock)
            if kind == "predictOutput":
                options = drill.get("options")
                notes = drill.get("optionNotes")
                correct = drill.get("correctIndex")
                if not isinstance(options, list) or len(options) < 2:
                    report.error(f"section_drills.json [{did}]: predictOutput needs >= 2 options")
                elif not isinstance(correct, int) or not (0 <= correct < len(options)):
                    report.error(f"section_drills.json [{did}]: invalid correctIndex")
                elif not isinstance(notes, list) or len(notes) != len(options):
                    report.error(f"section_drills.json [{did}]: optionNotes must match options")
                elif any(bool(str(note).strip()) == (i == correct) for i, note in enumerate(notes)):
                    report.error(
                        f"section_drills.json [{did}]: every wrong option needs a note and the correct one needs none"
                    )
                else:
                    def ws_norm(text: str) -> str:
                        return re.sub(r"\s+", "", str(text))

                    normalized = [ws_norm(option) for option in options]
                    if len(set(normalized)) != len(normalized):
                        report.error(
                            f"section_drills.json [{did}]: options must stay distinct after removing whitespace"
                        )
                    wrong_notes = [
                        str(notes[i]).strip()
                        for i in range(len(options))
                        if i != correct
                    ]
                    if len(set(wrong_notes)) < len(wrong_notes):
                        report.error(
                            f"section_drills.json [{did}]: each wrong option needs a distinct misconception note"
                        )
                    banned_note_frags = (
                        "另一段例子的结果",
                        "常见的顺序/符号弄反",
                        "输出形状对上了，但里面的值不对",
                    )
                    for note in wrong_notes:
                        if any(frag in note for frag in banned_note_frags):
                            report.error(
                                f"section_drills.json [{did}]: optionNotes still uses a generic template"
                            )
                            break
                        same_claim = re.search(
                            r"应是\s*`([^`]+)`，不是\s*`([^`]+)`", note
                        )
                        if same_claim and ws_norm(same_claim.group(1)) == ws_norm(
                            same_claim.group(2)
                        ):
                            report.error(
                                f"section_drills.json [{did}]: optionNotes claims identical values differ"
                            )
                            break
                    banned_distractors = {
                        "(80,80,100)",
                        "([1,2,3,4,5,6,7,8,9,10],[4,16,36,64,100],220)",
                        "[49,196,441,784,1225,1764,2401,3136,3969,4900]",
                    }
                    for i, option in enumerate(options):
                        if i != correct and str(option) in banned_distractors:
                            report.error(
                                f"section_drills.json [{did}]: foreign leftover distractor {option!r}"
                            )
            elif kind == "orderSteps":
                steps = drill.get("steps")
                explanation = str(drill.get("explanation", "")).strip()
                if not isinstance(steps, list) or len(steps) < 3:
                    report.error(f"section_drills.json [{did}]: orderSteps needs >= 3 steps")
                else:
                    for s_idx, step in enumerate(steps):
                        if not str(step.get("expression", "")).strip():
                            report.error(f"section_drills.json [{did}] step {s_idx}: empty expression")
                    if explanation in {
                        "按求值/化简发生的先后对齐，就能看见每一步在改什么。",
                        "",
                    }:
                        report.error(
                            f"section_drills.json [{did}]: orderSteps needs a derivation-specific explanation"
                        )
                    elif "正确顺序" not in explanation and "从 `" not in explanation:
                        report.error(
                            f"section_drills.json [{did}]: orderSteps explanation should name this derivation"
                        )

        classic_unlocks: Set[str] = set()
        for scenario in reductions:
            for variant in scenario.get("variants", []):
                unlock = variant.get("unlockSectionId")
                steps = variant.get("steps")
                if unlock and isinstance(steps, list) and len(steps) >= 2:
                    classic_unlocks.add(unlock)
        for hole in tc_graph.get("typedHoles", []):
            unlock = hole.get("unlockSectionId")
            if unlock:
                classic_unlocks.add(unlock)

        overlap = classic_unlocks & drill_unlocks
        if overlap:
            report.error(
                f"section_drills.json overlaps classic practice unlocks ({len(overlap)}): "
                f"{sorted(overlap)[:5]}"
            )

        covered = classic_unlocks | drill_unlocks
        missing = [sid for sid in section_ids_in_order if sid not in covered]
        if missing:
            report.error(
                f"section practice coverage incomplete: {len(covered)}/{len(section_ids_in_order)}; "
                f"missing e.g. {missing[:5]}"
            )

        # Overreach: a drill must not name a later section id than its unlock.
        overreach = 0
        for drill in section_drills:
            unlock = drill.get("unlockSectionId")
            unlock_pos = section_position.get(unlock)
            if unlock_pos is None:
                continue
            blob = " ".join(
                [
                    str(drill.get("prompt", "")),
                    str(drill.get("title", "")),
                    str(drill.get("code", "")),
                    str(drill.get("explanation", "")),
                    " ".join(str(o) for o in drill.get("options") or []),
                    " ".join(
                        f"{step.get('expression', '')} {step.get('note', '')}"
                        for step in (drill.get("steps") or [])
                    ),
                ]
            )
            for sid, pos in section_position.items():
                if pos <= unlock_pos:
                    continue
                if sid in blob:
                    overreach += 1
                    report.error(
                        f"section_drills.json [{drill.get('id')}]: mentions later section {sid!r} (overreach)"
                    )
                    break

        # Longest-option leak for predictOutput drills (same bar as chapter quizzes).
        predict_drills = [d for d in section_drills if d.get("kind") == "predictOutput"]
        longest_score = 0.0
        for drill in predict_drills:
            options = drill.get("options") or []
            correct = drill.get("correctIndex")
            if not isinstance(options, list) or not isinstance(correct, int):
                continue
            if not (0 <= correct < len(options)):
                continue
            lengths = [shown_length(str(o)) for o in options]
            if lengths[correct] == max(lengths):
                longest_score += 1 / lengths.count(max(lengths))
        longest_rate = longest_score / max(len(predict_drills), 1)
        if longest_rate > 0.35:
            report.error(
                f"section_drills.json: always picking the longest option scores {longest_rate:.0%} across "
                f"{len(predict_drills)} predictOutput drills (max 35%)"
            )

        if len(report.errors) == err_before:
            report.ok(
                f"section practice covers {len(covered)}/{len(section_ids_in_order)} sections "
                f"({len(classic_unlocks)} classic + {len(drill_unlocks)} drills); overreach={overreach}; "
                f"predictOutput longest-option rate {longest_rate:.0%}"
            )

    # Bonus sanity check on hackage_index.json
    if not isinstance(hackage_index.get("signatures"), list) or len(hackage_index["signatures"]) < 1000:
        report.error("hackage_index.json: missing or truncated signatures catalog")
    else:
        report.ok(f"hackage_index.json sanity verified ({len(hackage_index['signatures'])} signatures)")

    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify offline curriculum & asset contracts for HaskellLearning.")
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root path",
    )
    args = parser.parse_args()
    report = run_contracts(args.root.resolve())

    print("=== HaskellLearning Offline Curriculum & Asset Contract Report ===")
    for item in report.passed:
        print(f"  [PASS] {item}")
    for w in report.warnings:
        print(f"  [WARN] {w}")
    for e in report.errors:
        print(f"  [FAIL] {e}")

    if report.errors:
        print(f"\nContract verification FAILED with {len(report.errors)} error(s).")
        return 1

    print("\nContract verification PASSED with 0 errors.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
