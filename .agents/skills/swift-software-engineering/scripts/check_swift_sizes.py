#!/usr/bin/env python3
"""Read-only Swift file-size and growth guardrail checker.

Supports two modes:
  1. Inventory mode (default):
     Scans HaskellLearning/**/*.swift and HaskellLearningWidget/**/*.swift,
     summarizes OK / Watch / Oversized Freeze counts, and lists the largest files.
  2. Diff mode (--diff):
     Inspects modified and newly added .swift files (staged, unstaged, and
     untracked vs HEAD) and enforces size and oversized-file growth guardrails.

Standard-library Python 3 only. Never modifies any repository files.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
import subprocess
import sys

SCAN_DIRS = ("HaskellLearning", "HaskellLearningWidget")


@dataclass(frozen=True)
class FileSizeInfo:
    rel_path: str
    lines: int


@dataclass(frozen=True)
class DiffFileChange:
    rel_path: str
    status: str  # "A", "M", "R", "C", "U" (untracked)
    old_path: str | None
    head_lines: int | None
    current_lines: int
    added_lines: int
    deleted_lines: int


def count_lines_bytes(data: bytes) -> int:
    """Count lines consistently across LF/CRLF and files without trailing newline."""
    if not data:
        return 0
    return len(data.splitlines())


def count_lines_file(path: Path) -> int:
    return count_lines_bytes(path.read_bytes())


def is_target_swift(rel_posix: str) -> bool:
    if not rel_posix.endswith(".swift"):
        return False
    return any(rel_posix.startswith(f"{d}/") for d in SCAN_DIRS)


def detect_repo_root(explicit_root: str | None) -> Path:
    if explicit_root:
        return Path(explicit_root).expanduser().resolve()

    search_starts = [Path(__file__).resolve().parent, Path.cwd().resolve()]
    for start in search_starts:
        for candidate in (start, *start.parents):
            if any((candidate / d).is_dir() for d in SCAN_DIRS) and (
                candidate / ".git"
            ).exists():
                return candidate

    for start in search_starts:
        for candidate in (start, *start.parents):
            if any((candidate / d).is_dir() for d in SCAN_DIRS):
                return candidate

    return Path.cwd().resolve()


def run_git(repo_root: Path, args: list[str]) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(
        ["git", "-C", str(repo_root), *args],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )


def git_has_head(repo_root: Path) -> bool:
    proc = run_git(repo_root, ["rev-parse", "--verify", "--quiet", "HEAD"])
    return proc.returncode == 0


def git_head_line_count(repo_root: Path, rel_posix: str) -> int | None:
    proc = run_git(repo_root, ["show", f"HEAD:{rel_posix}"])
    if proc.returncode != 0:
        return None
    return count_lines_bytes(proc.stdout)


def scan_inventory(repo_root: Path) -> list[FileSizeInfo]:
    results: list[FileSizeInfo] = []
    for scan_dir in SCAN_DIRS:
        base = repo_root / scan_dir
        if not base.is_dir():
            continue
        for swift_path in sorted(base.rglob("*.swift")):
            if not swift_path.is_file():
                continue
            rel = swift_path.relative_to(repo_root).as_posix()
            results.append(FileSizeInfo(rel_path=rel, lines=count_lines_file(swift_path)))
    results.sort(key=lambda item: (-item.lines, item.rel_path))
    return results


def parse_name_status_z(raw: bytes) -> list[tuple[str, str, str | None]]:
    """Parse `git diff --name-status -z -M` output.

    Returns list of (status_code, path, old_path_or_none).
    """
    tokens = [tok.decode("utf-8", errors="surrogateescape") for tok in raw.split(b"\x00")]
    entries: list[tuple[str, str, str | None]] = []
    idx = 0
    n = len(tokens)
    while idx < n:
        status_tok = tokens[idx]
        if not status_tok:
            idx += 1
            continue
        code = status_tok[0]
        if code in ("R", "C"):
            if idx + 2 >= n:
                break
            old_path = tokens[idx + 1]
            new_path = tokens[idx + 2]
            entries.append((code, new_path, old_path))
            idx += 3
        else:
            if idx + 1 >= n:
                break
            path = tokens[idx + 1]
            entries.append((code, path, None))
            idx += 2
    return entries


def parse_numstat_z(raw: bytes) -> dict[str, tuple[int, int]]:
    """Parse `git diff --numstat -z -M` output into {new_path: (added, deleted)}."""
    tokens = [tok.decode("utf-8", errors="surrogateescape") for tok in raw.split(b"\x00")]
    stats: dict[str, tuple[int, int]] = {}
    idx = 0
    n = len(tokens)
    while idx < n:
        entry = tokens[idx]
        if not entry:
            idx += 1
            continue
        parts = entry.split("\t", 2)
        if len(parts) < 3:
            idx += 1
            continue
        added_str, deleted_str, path_field = parts
        added = int(added_str) if added_str.isdigit() else 0
        deleted = int(deleted_str) if deleted_str.isdigit() else 0
        if path_field == "":
            # Rename/copy format under -z: "<added>\t<deleted>\t\0<old>\0<new>\0"
            if idx + 2 >= n:
                break
            new_path = tokens[idx + 2]
            stats[new_path] = (added, deleted)
            idx += 3
        else:
            stats[path_field] = (added, deleted)
            idx += 1
    return stats


def collect_diff_changes(repo_root: Path) -> list[DiffFileChange]:
    """Collect staged, unstaged, and untracked .swift changes relative to HEAD."""
    existing_scan_dirs = [d for d in SCAN_DIRS if (repo_root / d).exists()]
    pathspec = existing_scan_dirs if existing_scan_dirs else list(SCAN_DIRS)

    changes_by_path: dict[str, DiffFileChange] = {}

    if git_has_head(repo_root):
        ns_proc = run_git(
            repo_root,
            ["diff", "--name-status", "-z", "-M", "HEAD", "--", *pathspec],
        )
        if ns_proc.returncode != 0:
            err = ns_proc.stderr.decode("utf-8", errors="replace").strip()
            raise RuntimeError(f"git diff --name-status failed: {err}")

        num_proc = run_git(
            repo_root,
            ["diff", "--numstat", "-z", "-M", "HEAD", "--", *pathspec],
        )
        if num_proc.returncode != 0:
            err = num_proc.stderr.decode("utf-8", errors="replace").strip()
            raise RuntimeError(f"git diff --numstat failed: {err}")

        numstats = parse_numstat_z(num_proc.stdout)
        for status_code, rel_path, old_path in parse_name_status_z(ns_proc.stdout):
            if status_code == "D":
                continue
            if not is_target_swift(rel_path):
                continue
            full_path = repo_root / rel_path
            if not full_path.is_file():
                continue

            current_lines = count_lines_file(full_path)
            if status_code == "A":
                head_lines = None
            elif status_code == "R" and old_path is not None:
                head_lines = git_head_line_count(repo_root, old_path)
            elif status_code == "C":
                # Copy creates a brand-new Swift file at rel_path.
                head_lines = None
            else:
                head_lines = git_head_line_count(repo_root, rel_path)

            added, deleted = numstats.get(
                rel_path, (current_lines if head_lines is None else 0, 0)
            )
            changes_by_path[rel_path] = DiffFileChange(
                rel_path=rel_path,
                status=status_code,
                old_path=old_path,
                head_lines=head_lines,
                current_lines=current_lines,
                added_lines=added,
                deleted_lines=deleted,
            )
    else:
        # No HEAD commit yet: treat all scanned Swift files as newly added.
        for item in scan_inventory(repo_root):
            changes_by_path[item.rel_path] = DiffFileChange(
                rel_path=item.rel_path,
                status="A",
                old_path=None,
                head_lines=None,
                current_lines=item.lines,
                added_lines=item.lines,
                deleted_lines=0,
            )

    # Also include untracked new .swift files (not yet staged with git add).
    untracked_proc = run_git(
        repo_root,
        ["ls-files", "--others", "--exclude-standard", "-z", "--", *pathspec],
    )
    if untracked_proc.returncode == 0:
        for raw_path in untracked_proc.stdout.split(b"\x00"):
            if not raw_path:
                continue
            rel_path = raw_path.decode("utf-8", errors="surrogateescape")
            if not is_target_swift(rel_path) or rel_path in changes_by_path:
                continue
            full_path = repo_root / rel_path
            if not full_path.is_file():
                continue
            current_lines = count_lines_file(full_path)
            changes_by_path[rel_path] = DiffFileChange(
                rel_path=rel_path,
                status="U",
                old_path=None,
                head_lines=None,
                current_lines=current_lines,
                added_lines=current_lines,
                deleted_lines=0,
            )

    return [changes_by_path[k] for k in sorted(changes_by_path)]


def run_inventory_mode(
    repo_root: Path,
    soft_limit: int,
    freeze_threshold: int,
    top_n: int,
    strict_all: bool,
) -> int:
    files = scan_inventory(repo_root)
    ok_files = [f for f in files if f.lines <= soft_limit]
    watch_files = [f for f in files if soft_limit < f.lines < freeze_threshold]
    oversized_files = [f for f in files if f.lines >= freeze_threshold]
    total_lines = sum(f.lines for f in files)

    print("Swift File Size Inventory")
    print(f"  {'Repo root':<20}: {repo_root}")
    print(f"  {'Scanned dirs':<20}: {', '.join(SCAN_DIRS)}")
    print(f"  {'Total Swift':<20}: {len(files)} files ({total_lines:,} lines)")
    print(f"  {f'OK (<={soft_limit}L)':<20}: {len(ok_files)}")
    print(f"  {f'Watch ({soft_limit + 1}-{freeze_threshold - 1}L)':<20}: {len(watch_files)}")
    print(f"  {f'Oversized (>={freeze_threshold}L)':<20}: {len(oversized_files)}")

    if oversized_files:
        shown = oversized_files if top_n <= 0 else oversized_files[:top_n]
        header = (
            f"\nTop {len(shown)} Oversized Freeze Files (>={freeze_threshold}L):"
            if top_n > 0 and len(oversized_files) > len(shown)
            else f"\nOversized Freeze Files (>={freeze_threshold}L):"
        )
        print(header)
        for item in shown:
            print(f"  {item.lines:>5}L  {item.rel_path}")
        remaining = len(oversized_files) - len(shown)
        if remaining > 0:
            print(f"  ... and {remaining} more oversized file(s) (pass --top 0 to list all)")

    if watch_files:
        print(f"\nWatch Zone Files ({soft_limit + 1}-{freeze_threshold - 1}L):")
        for item in watch_files:
            print(f"  {item.lines:>5}L  {item.rel_path}")

    if strict_all and oversized_files:
        print(
            f"\n[FAIL] --strict-all enabled: {len(oversized_files)} file(s) "
            f"meet or exceed freeze threshold ({freeze_threshold}L)."
        )
        return 1

    print(
        f"\n[PASS] Inventory complete ({len(files)} files scanned; "
        f"{len(oversized_files)} in Oversized Freeze)."
    )
    return 0


def run_diff_mode(
    repo_root: Path,
    soft_limit: int,
    hard_limit: int,
    freeze_threshold: int,
    max_oversized_growth: int,
    max_oversized_added: int,
) -> int:
    git_check = run_git(repo_root, ["rev-parse", "--is-inside-work-tree"])
    if git_check.returncode != 0:
        print(f"[FAIL] {repo_root} is not a git working tree.", file=sys.stderr)
        return 1

    try:
        changes = collect_diff_changes(repo_root)
    except RuntimeError as exc:
        print(f"[FAIL] {exc}", file=sys.stderr)
        return 1

    print("Swift File Size & Growth Guardrail (--diff)")
    print(
        f"  Limits: new soft={soft_limit}L, new hard={hard_limit}L, "
        f"freeze>={freeze_threshold}L, oversized max net=+{max_oversized_growth}L, "
        f"max added without shrink={max_oversized_added}L"
    )

    if not changes:
        print("\n[PASS] 0 modified or newly added Swift files vs HEAD.")
        return 0

    failures = 0
    warnings = 0
    passes = 0

    print("")
    for ch in changes:
        is_new = ch.head_lines is None
        if is_new:
            tag = "NEW(untracked)" if ch.status == "U" else "NEW"
            if ch.current_lines > hard_limit:
                failures += 1
                print(
                    f"[FAIL] {ch.rel_path} [{tag}] {ch.current_lines}L "
                    f"(exceeds hard limit {hard_limit}L)"
                )
                print(
                    "       -> Split this new file into focused sibling .swift files "
                    f"(target 150-400L, hard cap {hard_limit}L) and run "
                    "`python3 scripts/generate_xcodeproj.py`."
                )
            elif ch.current_lines > soft_limit:
                warnings += 1
                print(
                    f"[WARN] {ch.rel_path} [{tag}] {ch.current_lines}L "
                    f"(exceeds soft limit {soft_limit}L; hard cap {hard_limit}L)"
                )
                print(
                    "       -> Consider extracting subviews, models, or helpers into a "
                    "sibling .swift file before it grows further."
                )
            else:
                passes += 1
                print(f"[PASS] {ch.rel_path} [{tag}] {ch.current_lines}L")
            continue

        assert ch.head_lines is not None
        net = ch.current_lines - ch.head_lines
        net_str = f"{net:+d}L"
        delta_detail = (
            f"{ch.head_lines}L -> {ch.current_lines}L "
            f"(net {net_str}, +{ch.added_lines}/-{ch.deleted_lines})"
        )
        rename_note = f" (renamed from {ch.old_path})" if ch.old_path else ""

        if ch.head_lines >= freeze_threshold:
            reasons: list[str] = []
            if net > max_oversized_growth:
                reasons.append(
                    f"net growth {net_str} exceeds +{max_oversized_growth}L limit"
                )
            if ch.added_lines > max_oversized_added and net >= 0:
                reasons.append(
                    f"+{ch.added_lines} added lines exceeds {max_oversized_added}L "
                    "without shrinking overall size"
                )
            if reasons:
                failures += 1
                print(
                    f"[FAIL] {ch.rel_path}{rename_note} [OVERSIZED] {delta_detail} — "
                    + "; ".join(reasons)
                )
                print(
                    "       -> Extract new types, views, or helpers into a focused "
                    "sibling .swift file and keep only minimal wiring here "
                    "(then run `python3 scripts/generate_xcodeproj.py`)."
                )
            else:
                passes += 1
                print(f"[PASS] {ch.rel_path}{rename_note} [OVERSIZED] {delta_detail}")
        elif ch.current_lines >= freeze_threshold:
            warnings += 1
            zone = "WATCH" if ch.head_lines >= soft_limit else "OK"
            print(
                f"[WARN] {ch.rel_path}{rename_note} [{zone}->OVERSIZED] {delta_detail} — "
                f"crossed {freeze_threshold}L freeze threshold"
            )
            print(
                "       -> Extract new subviews, state, or helpers into a sibling "
                ".swift file to avoid creating a new Oversized Freeze file."
            )
        else:
            passes += 1
            zone = "WATCH" if ch.current_lines > soft_limit else "OK"
            print(f"[PASS] {ch.rel_path}{rename_note} [{zone}] {delta_detail}")

    print("")
    if failures > 0:
        print(
            f"[FAIL] Swift size guardrail failed: {failures} failure(s), "
            f"{warnings} warning(s), {passes} pass(es) across {len(changes)} file(s)."
        )
        return 1
    if warnings > 0:
        print(
            f"[WARN] Swift size guardrail passed with {warnings} warning(s), "
            f"{passes} pass(es) across {len(changes)} file(s)."
        )
        return 0
    print(
        f"[PASS] Swift size guardrail passed: {passes} file(s) checked, "
        "0 failures, 0 warnings."
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Read-only Swift file-size inventory and diff growth guardrail for "
            "HaskellLearning and HaskellLearningWidget."
        )
    )
    parser.add_argument(
        "--root",
        default=None,
        help="Repository root path (default: auto-detected from script or cwd).",
    )
    parser.add_argument(
        "--diff",
        action="store_true",
        help="Check staged, unstaged, and untracked .swift changes against HEAD.",
    )
    parser.add_argument(
        "--soft-limit",
        type=int,
        default=500,
        help="Soft line limit for new files and OK-zone upper bound (default: 500).",
    )
    parser.add_argument(
        "--hard-limit",
        type=int,
        default=650,
        help="Hard line limit for newly added .swift files in --diff mode (default: 650).",
    )
    parser.add_argument(
        "--freeze-threshold",
        type=int,
        default=800,
        help="Line count threshold for Oversized Freeze zone (default: 800).",
    )
    parser.add_argument(
        "--max-oversized-growth",
        type=int,
        default=60,
        help="Max allowed net line growth on an already-oversized file (default: 60).",
    )
    parser.add_argument(
        "--max-oversized-added",
        type=int,
        default=80,
        help=(
            "Max allowed added lines on an already-oversized file without "
            "shrinking overall line count (default: 80)."
        ),
    )
    parser.add_argument(
        "--top",
        type=int,
        default=15,
        help="Number of top oversized files to list in inventory mode; 0 = all (default: 15).",
    )
    parser.add_argument(
        "--strict-all",
        action="store_true",
        help="In inventory mode, exit 1 if any file meets or exceeds --freeze-threshold.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)

    if args.soft_limit <= 0:
        parser.error("--soft-limit must be > 0")
    if args.hard_limit < args.soft_limit:
        parser.error("--hard-limit must be >= --soft-limit")
    if args.freeze_threshold < args.soft_limit:
        parser.error("--freeze-threshold must be >= --soft-limit")
    if args.max_oversized_growth < 0:
        parser.error("--max-oversized-growth must be >= 0")
    if args.max_oversized_added < 0:
        parser.error("--max-oversized-added must be >= 0")

    repo_root = detect_repo_root(args.root)
    if not repo_root.is_dir():
        print(f"[FAIL] Repo root does not exist: {repo_root}", file=sys.stderr)
        return 2
    if not any((repo_root / d).is_dir() for d in SCAN_DIRS):
        print(
            f"[FAIL] None of {', '.join(SCAN_DIRS)} found under {repo_root}",
            file=sys.stderr,
        )
        return 2

    if args.diff:
        return run_diff_mode(
            repo_root=repo_root,
            soft_limit=args.soft_limit,
            hard_limit=args.hard_limit,
            freeze_threshold=args.freeze_threshold,
            max_oversized_growth=args.max_oversized_growth,
            max_oversized_added=args.max_oversized_added,
        )

    return run_inventory_mode(
        repo_root=repo_root,
        soft_limit=args.soft_limit,
        freeze_threshold=args.freeze_threshold,
        top_n=args.top,
        strict_all=args.strict_all,
    )


if __name__ == "__main__":
    raise SystemExit(main())
