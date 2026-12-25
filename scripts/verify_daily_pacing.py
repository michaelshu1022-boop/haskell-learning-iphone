#!/usr/bin/env python3
"""
Daily Micro-Lesson Pacing Verifier for HaskellLearning (iPhone).

Validates that every daily micro-lesson slice across all 20 chapters honors the
honest 5-8 minute pacing budget (strict envelope 4.5 <= daily_min <= 8.0) and
matches Swift's `ChapterSection.dailyRawReadingMinutes` formula in
`HaskellLearning/Features/Daily/DailyLessonView.swift`:

  1. Parses `HaskellLearning/Resources/Data/chapters.json` and
     `HaskellLearning/Resources/Data/reduction_scenarios.json`.
  2. Verifies every chapter has >= 4 sections with unique non-empty IDs,
     non-empty headings, non-empty leads, and non-empty content paragraphs.
  3. Computes per-slice duration using the shared formula:
       read_min  = prose_chars / 340.0 + code_lines * 0.08
       daily_min = read_min + 2.8
     (0.8m checkpoint quiz + 1.5m short practice + 0.5m quick reference card)
     and checks 4.5 <= daily_min <= 8.0 for every single daily slice, printing
     per-chapter slice counts plus global min / median / max durations.
  4. Verifies every reduction scenario has >= 1 valid variant (>= 2 states) and
     reports the shortest variant step count cleanly (flagging any scenario
     without a <= 6-state variant).
"""

from __future__ import annotations

import argparse
import json
import statistics
import sys
from pathlib import Path
from typing import Any, Dict, List, Tuple


MIN_SECTIONS_PER_CHAPTER: int = 4
MIN_DAILY_MINUTES: float = 4.5
MAX_DAILY_MINUTES: float = 8.0
SHORT_REDUCTION_MAX_STATES: int = 6


class PacingReport:
    def __init__(self) -> None:
        self.errors: List[str] = []
        self.warnings: List[str] = []
        self.passed: List[str] = []
        self.chapter_summaries: List[str] = []

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def ok(self, msg: str) -> None:
        self.passed.append(msg)


def section_pacing(sec: Dict[str, Any]) -> Dict[str, Any]:
    """Compute honest reading + daily micro-lesson minutes for one ChapterSection."""
    prose = (
        len(sec.get("lead") or "")
        + sum(len(p) for p in (sec.get("content") or []))
        + sum(len(k) for k in (sec.get("keyPoints") or []))
    )

    pitfall = sec.get("pitfall")
    if isinstance(pitfall, dict):
        prose += len(pitfall.get("title") or "") + len(pitfall.get("body") or "")

    contrast = sec.get("imperativeContrast")
    if isinstance(contrast, dict):
        prose += len(contrast.get("insight") or "")

    derivation = sec.get("derivation")
    if isinstance(derivation, dict):
        prose += sum(
            len(st.get("note") or "")
            for st in (derivation.get("steps") or [])
            if isinstance(st, dict)
        )

    code_lines = 0
    code = sec.get("code")
    if isinstance(code, dict):
        code_lines += len((code.get("code") or "").splitlines())
        prose += len(code.get("description") or "")

    for ec in (sec.get("extraCodes") or []):
        if isinstance(ec, dict):
            code_lines += len((ec.get("code") or "").splitlines())
            prose += len(ec.get("description") or "")

    # Step 1 reading (~340 Chinese chars/min + 0.08 min/code line)
    # + 0.8 min checkpoint quiz + 1.5 min Step 2 short practice + 0.5 min Step 3 quick ref = read + 2.8 min
    read_min = prose / 340.0 + code_lines * 0.08
    daily_min = read_min + 2.8
    return {
        "prose_chars": prose,
        "code_lines": code_lines,
        "read_min": round(read_min, 2),
        "daily_min": round(daily_min, 2),
    }


def select_shortest_variant(scenario: Dict[str, Any]) -> Tuple[Dict[str, Any] | None, int]:
    """Mirror DailyLessonPlan.selectShortReductionVariant(from:) in Swift."""
    variants = scenario.get("variants")
    if not isinstance(variants, list) or not variants:
        return None, 0

    valid = [
        v for v in variants
        if isinstance(v, dict) and isinstance(v.get("steps"), list) and len(v["steps"]) >= 2
    ]
    if not valid:
        first = variants[0] if isinstance(variants[0], dict) else None
        steps = first.get("steps") if first else []
        return first, len(steps) if isinstance(steps, list) else 0

    compact = [v for v in valid if 2 <= len(v["steps"]) <= 5]
    pool = compact if compact else valid
    chosen = min(pool, key=lambda v: len(v["steps"]))
    return chosen, len(chosen["steps"])


def run_pacing_checks(
    chapters_path: Path,
    reductions_path: Path,
    *,
    strict_reductions: bool = False,
) -> PacingReport:
    report = PacingReport()

    # 1. Load datasets
    try:
        chapters = json.loads(chapters_path.read_text(encoding="utf-8"))
    except Exception as exc:
        report.error(f"Failed to parse {chapters_path}: {exc}")
        return report

    try:
        reductions = json.loads(reductions_path.read_text(encoding="utf-8"))
    except Exception as exc:
        report.error(f"Failed to parse {reductions_path}: {exc}")
        return report

    if not isinstance(chapters, list) or not chapters:
        report.error("chapters.json must be a non-empty JSON array")
        return report
    if not isinstance(reductions, list) or not reductions:
        report.error("reduction_scenarios.json must be a non-empty JSON array")
        return report

    report.ok(
        f"Loaded {len(chapters)} chapters and {len(reductions)} reduction scenarios"
    )

    # 2. Structural & pacing checks across every chapter and daily slice
    struct_err_before = len(report.errors)
    all_daily_mins: List[float] = []
    oversized_entries: List[str] = []
    undersized_entries: List[str] = []

    for ch in chapters:
        cid = ch.get("id", "?")
        title = str(ch.get("title") or "").strip()
        sections = ch.get("sections")

        if not isinstance(sections, list):
            report.error(f"Ch {cid:02d}: missing 'sections' list")
            continue

        if len(sections) < MIN_SECTIONS_PER_CHAPTER:
            report.error(
                f"Ch {cid:02d} ({title}): only {len(sections)} sections (requires >= {MIN_SECTIONS_PER_CHAPTER})"
            )

        seen_ids: Dict[str, int] = {}
        ch_mins: List[float] = []
        ch_over = 0
        ch_under = 0

        for idx, sec in enumerate(sections):
            if not isinstance(sec, dict):
                report.error(f"Ch {cid:02d} section[{idx}]: expected object")
                continue

            raw_sid = sec.get("id")
            sid = raw_sid.strip() if isinstance(raw_sid, str) else ""
            if not sid:
                report.error(f"Ch {cid:02d} section[{idx}]: missing or empty section id")
            elif sid in seen_ids:
                report.error(
                    f"Ch {cid:02d}: duplicate section id {sid!r} at indices {seen_ids[sid]} and {idx}"
                )
            else:
                seen_ids[sid] = idx

            if not isinstance(sec.get("heading"), str) or not sec["heading"].strip():
                report.error(f"Ch {cid:02d} sec {sid or idx}: empty heading")
            if not isinstance(sec.get("lead"), str) or not sec["lead"].strip():
                report.error(f"Ch {cid:02d} sec {sid or idx}: empty lead")

            content = sec.get("content")
            if (
                not isinstance(content, list)
                or not content
                or any(not isinstance(p, str) or not p.strip() for p in content)
            ):
                report.error(f"Ch {cid:02d} sec {sid or idx}: missing or empty content paragraph")

            metrics = section_pacing(sec)
            dmin = metrics["daily_min"]
            ch_mins.append(dmin)
            all_daily_mins.append(dmin)

            if dmin > MAX_DAILY_MINUTES:
                ch_over += 1
                oversized_entries.append(
                    f"Ch {cid:02d} sec {sid!r}: OVERSIZED daily_min={dmin:.2f}m "
                    f"(>{MAX_DAILY_MINUTES:.1f}m; prose={metrics['prose_chars']}ch, code={metrics['code_lines']}L)"
                )
            elif dmin < MIN_DAILY_MINUTES:
                ch_under += 1
                undersized_entries.append(
                    f"Ch {cid:02d} sec {sid!r}: TOO SHORT daily_min={dmin:.2f}m "
                    f"(<{MIN_DAILY_MINUTES:.1f}m; prose={metrics['prose_chars']}ch, code={metrics['code_lines']}L)"
                )

        if ch_mins:
            ch_med = round(statistics.median(ch_mins), 2)
            flags: List[str] = []
            if ch_over:
                flags.append(f"{ch_over} oversized")
            if ch_under:
                flags.append(f"{ch_under} undersized")
            status = "OK" if not flags else ", ".join(flags)
            report.chapter_summaries.append(
                f"Ch {cid:02d} ({len(sections):2d} slices) | "
                f"min={min(ch_mins):5.2f}m  median={ch_med:5.2f}m  max={max(ch_mins):5.2f}m | "
                f"{status} | {title}"
            )

    if len(report.errors) == struct_err_before:
        report.ok(
            f"All {len(chapters)} chapters have >= {MIN_SECTIONS_PER_CHAPTER} sections with unique non-empty IDs, headings, leads, and content"
        )

    for entry in oversized_entries:
        report.error(entry)
    for entry in undersized_entries:
        report.error(entry)

    if all_daily_mins:
        global_min = min(all_daily_mins)
        global_median = round(statistics.median(all_daily_mins), 2)
        global_max = max(all_daily_mins)
        if not oversized_entries and not undersized_entries:
            report.ok(
                f"All {len(all_daily_mins)} daily slices across {len(chapters)} chapters fit "
                f"{MIN_DAILY_MINUTES:.1f}-{MAX_DAILY_MINUTES:.1f}m "
                f"(min={global_min:.2f}m, median={global_median:.2f}m, max={global_max:.2f}m)"
            )
        else:
            report.warn(
                f"Global pacing stats across {len(all_daily_mins)} slices: "
                f"min={global_min:.2f}m, median={global_median:.2f}m, max={global_max:.2f}m "
                f"({len(oversized_entries)} oversized >{MAX_DAILY_MINUTES:.1f}m, "
                f"{len(undersized_entries)} undersized <{MIN_DAILY_MINUTES:.1f}m)"
            )

    # 3. Reduction scenario short-variant pacing check
    red_err_before = len(report.errors)
    shortest_counts: List[int] = []
    short_ok_count = 0
    long_only_scenarios: List[str] = []

    for sc in reductions:
        sid = str(sc.get("id") or "<unknown>")
        chosen, state_count = select_shortest_variant(sc)
        if chosen is None or state_count < 2:
            report.error(
                f"reduction_scenarios.json [{sid}]: missing valid variant with >= 2 states (got {state_count})"
            )
            continue

        shortest_counts.append(state_count)
        vid = str(chosen.get("id") or "<variant>")
        transitions = max(state_count - 1, 1)
        if state_count <= SHORT_REDUCTION_MAX_STATES:
            short_ok_count += 1
        else:
            msg = (
                f"reduction_scenarios.json [{sid}]: shortest variant '{vid}' has "
                f"{state_count} states ({transitions} transitions > {SHORT_REDUCTION_MAX_STATES} states)"
            )
            long_only_scenarios.append(msg)
            if strict_reductions:
                report.error(msg)
            else:
                report.warn(msg)

    if len(report.errors) == red_err_before and shortest_counts:
        med_states = round(statistics.median(shortest_counts), 1)
        report.ok(
            f"Reduction scenarios checked ({len(reductions)} total): "
            f"{short_ok_count}/{len(reductions)} have a <= {SHORT_REDUCTION_MAX_STATES}-state variant; "
            f"shortest variant range = {min(shortest_counts)}..{max(shortest_counts)} states (median {med_states})"
        )

    return report


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Verify iPhone Daily Micro-Lesson 5-8 minute pacing across chapters.json and reduction_scenarios.json."
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root path",
    )
    parser.add_argument(
        "--chapters",
        type=Path,
        default=None,
        help="Optional override path to chapters.json",
    )
    parser.add_argument(
        "--reductions",
        type=Path,
        default=None,
        help="Optional override path to reduction_scenarios.json",
    )
    parser.add_argument(
        "--strict-reductions",
        action="store_true",
        help="Treat reduction scenarios whose shortest variant exceeds 6 states as errors instead of warnings.",
    )
    args = parser.parse_args()

    repo_root = args.root.resolve()
    data_dir = repo_root / "HaskellLearning" / "Resources" / "Data"
    chapters_path = (args.chapters or (data_dir / "chapters.json")).resolve()
    reductions_path = (args.reductions or (data_dir / "reduction_scenarios.json")).resolve()

    report = run_pacing_checks(
        chapters_path,
        reductions_path,
        strict_reductions=args.strict_reductions,
    )

    print("=== HaskellLearning Daily Micro-Lesson Pacing Report ===")
    if report.chapter_summaries:
        print("\nPer-Chapter Daily Slice Pacing:")
        for line in report.chapter_summaries:
            print(f"  {line}")
        print("")

    for item in report.passed:
        print(f"  [PASS] {item}")
    for w in report.warnings:
        print(f"  [WARN] {w}")
    for e in report.errors:
        print(f"  [FAIL] {e}")

    if report.errors:
        print(f"\nDaily pacing verification FAILED with {len(report.errors)} error(s).")
        return 1

    print("\nDaily pacing verification PASSED with 0 errors.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
