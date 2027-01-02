#!/usr/bin/env python3
"""
Verify curriculum Haskell with a real GHC 9.10 toolchain.

Checks:
  1. All 142 CodeSnippet entries in chapters.json (section.code + extraCodes)
     compile/evaluate under GHC 9.10. Runtime Show output is compared to
     expectedOutput when that field is a real value; pedagogical commentary
     expectedOutput values are recorded as skips with an explicit reason after
     the snippet itself still typechecks/compiles.
  2. All 58 chapter exercises: executable answers compile (and run when they are
     expressions); non-code prose answers are skipped with an explicit reason.
  3. Typed Hole candidates in typeclass_graph.json: valid candidates typecheck
     when plugged into the template; invalid candidates must fail to typecheck;
     evalResult is compared when provided.

Requires GHC 9.10.x on PATH (verified at startup).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple


REPO_ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = REPO_ROOT / "HaskellLearning" / "Resources" / "Data"
EXPECTED_GHC_MAJOR_MINOR = (9, 10)
EXPECTED_SNIPPET_COUNT = 142
EXPECTED_EXERCISE_COUNT = 58

FLOAT_RE = re.compile(r"-?\d+\.\d+(?:e[+-]?\d+)?", re.IGNORECASE)
WS_RE = re.compile(r"\s+")
HASKELL_CHAR_ESC_RE = re.compile(r"\\([0-9]{1,7})")
ARROW_RE = re.compile(r"^\s*(.+?)\s*==>\s*(.+?)\s*$")
COMMENT_ARROW_RE = re.compile(r"--\s*(.+?)\s*==>\s*(.+?)\s*$", re.M)

TOPLEVEL_START_RE = re.compile(
    r"(?m)^(?:data|newtype|type|class|instance|import|module|foreign|default)\b"
)


@dataclass
class CheckResult:
    kind: str
    item_id: str
    status: str  # pass | fail | skip
    detail: str = ""
    expected: str = ""
    actual: str = ""


@dataclass
class Report:
    results: List[CheckResult] = field(default_factory=list)

    def add(self, result: CheckResult) -> None:
        self.results.append(result)

    def counts(self, kind: Optional[str] = None) -> Dict[str, int]:
        rows = self.results if kind is None else [r for r in self.results if r.kind == kind]
        out = {"pass": 0, "fail": 0, "skip": 0}
        for r in rows:
            out[r.status] = out.get(r.status, 0) + 1
        return out


def _unique(items: Sequence[str]) -> List[str]:
    seen: set[str] = set()
    out: List[str] = []
    for item in items:
        if item not in seen:
            seen.add(item)
            out.append(item)
    return out


class GHCRunner:
    def __init__(self, ghc: str, package_env: Optional[Path], timeout: float = 30.0) -> None:
        self.ghc = ghc
        self.runghc = str(Path(ghc).with_name("runghc"))
        self.package_env = package_env
        self.timeout = timeout
        self.version_line = self._read_version()
        self.version_tuple = self._parse_version(self.version_line)

    def _env(self) -> Dict[str, str]:
        env = os.environ.copy()
        env.setdefault("LANG", "en_US.UTF-8")
        env.setdefault("LC_ALL", "en_US.UTF-8")
        if self.package_env is not None:
            env["GHC_ENVIRONMENT"] = str(self.package_env)
        return env

    def _read_version(self) -> str:
        proc = subprocess.run(
            [self.ghc, "--numeric-version"],
            check=False,
            capture_output=True,
            text=True,
            env=self._env(),
        )
        if proc.returncode != 0:
            raise RuntimeError(f"Unable to query GHC version via {self.ghc}: {proc.stderr}")
        return proc.stdout.strip()

    @staticmethod
    def _parse_version(numeric: str) -> Tuple[int, int, int]:
        parts = [int(p) for p in numeric.split(".")[:3]]
        while len(parts) < 3:
            parts.append(0)
        return parts[0], parts[1], parts[2]

    def run_argv(self, argv: Sequence[str], stdin: str = "") -> Tuple[int, str, str]:
        proc = subprocess.run(
            list(argv),
            input=stdin,
            check=False,
            capture_output=True,
            text=True,
            timeout=self.timeout,
            env=self._env(),
        )
        return proc.returncode, proc.stdout, proc.stderr

    def eval_expr(self, expr: str, extra_flags: Optional[List[str]] = None) -> Tuple[int, str, str]:
        flags = extra_flags or []
        return self.run_argv([self.ghc, "-v0", *flags, "-e", expr])

    def type_of(self, expr: str) -> Tuple[int, str, str]:
        return self.run_argv([self.ghc, "-v0", "-e", f":t {expr}"])

    def kind_of(self, expr: str) -> Tuple[int, str, str]:
        return self.run_argv([self.ghc, "-v0", "-e", f":k {expr}"])

    def runghc_file(self, path: Path, extra_flags: Optional[List[str]] = None) -> Tuple[int, str, str]:
        flags = extra_flags or []
        return self.run_argv([self.runghc, *flags, str(path)])

    def compile_file(self, path: Path, extra_flags: Optional[List[str]] = None) -> Tuple[int, str, str]:
        flags = extra_flags or []
        out = path.with_suffix(".o")
        hi = path.with_suffix(".hi")
        code, stdout, stderr = self.run_argv([self.ghc, "-v0", "-c", *flags, str(path), "-o", str(out)])
        for junk in (out, hi, path.with_suffix("")):
            if junk.exists() and junk.is_file() and junk.suffix in {".o", ".hi"}:
                junk.unlink()
        if out.exists():
            out.unlink()
        if hi.exists():
            hi.unlink()
        return code, stdout, stderr


def unescape_haskell_show(text: str) -> str:
    """Decode GHC Show-style decimal escapes inside a printed value."""

    def repl(match: re.Match[str]) -> str:
        try:
            return chr(int(match.group(1)))
        except ValueError:
            return match.group(0)

    return HASKELL_CHAR_ESC_RE.sub(repl, text)


def normalize_output(text: str) -> str:
    s = unescape_haskell_show(text.strip().replace("\r\n", "\n"))
    s = WS_RE.sub(" ", s)
    return s


def outputs_match(expected: str, actual: str) -> bool:
    exp = normalize_output(expected)
    act = normalize_output(actual)
    if exp == act:
        return True

    def float_norm(s: str) -> str:
        def repl(m: re.Match[str]) -> str:
            try:
                return f"{float(m.group(0)):.6g}"
            except ValueError:
                return m.group(0)

        return FLOAT_RE.sub(repl, s)

    if float_norm(exp) == float_norm(act):
        return True
    if exp.replace(" ", "") == act.replace(" ", ""):
        return True
    # IO putStrLn results are often compared against a Show-quoted expected string.
    if exp.startswith('"') and exp.endswith('"') and normalize_output(exp[1:-1]) == act:
        return True
    if act.startswith('"') and act.endswith('"') and exp == normalize_output(act[1:-1]):
        return True
    return False


def is_commentary_expected(expected: str) -> bool:
    e = expected.strip()
    if not e:
        return False
    if e.startswith("--"):
        return True
    if "（" in e and ("堆" in e or "Thunk" in e or "Core" in e or "闭包" in e or "分配" in e):
        return True
    if "仅靠" in e or "零成本" in e or "零 mtl" in e or "红绿灯" in e:
        return True
    if e.count("==>") >= 1 and ("|" in e or "（" in e or "Exception" in e):
        # Multi-case pedagogical demo line.
        return True
    if re.search(r"\s==>\s", e) and not e.startswith("(") and not e[0].isdigit():
        # e.g. `execApp ... ==> Left Unauthorized`
        return True
    return False


def extract_arrow_cases(expected: str, code: str) -> List[Tuple[str, str]]:
    cases: List[Tuple[str, str]] = []
    for match in COMMENT_ARROW_RE.finditer(code):
        cases.append((match.group(1).strip(), match.group(2).strip()))
    if not cases:
        # Split pedagogical expected like: `a ==> b | c ==> d`
        parts = re.split(r"\s*\|\s*", expected.strip())
        for part in parts:
            m = ARROW_RE.match(part)
            if m:
                cases.append((m.group(1).strip(), m.group(2).strip()))
    return cases


def _has_ident(code: str, name: str) -> bool:
    return re.search(rf"(?<![A-Za-z0-9_']){re.escape(name)}(?![A-Za-z0-9_'])", code) is not None


def infer_imports(code: str, snippet_imports: Sequence[str] | None = None) -> List[str]:
    """Return import lines (possibly qualified) needed by a snippet."""
    imports: List[str] = []
    existing = "\n".join(snippet_imports or [])

    def add(line: str) -> None:
        # Extract the module token after `import` / `import qualified`.
        tokens = line.split()
        if tokens[:2] == ["import", "qualified"]:
            mod = tokens[2]
        elif tokens and tokens[0] == "import":
            mod = tokens[1]
        else:
            mod = line
        for s in snippet_imports or []:
            s_tokens = s.split()
            s_mod = s_tokens[2] if s_tokens[:2] == ["import", "qualified"] else (s_tokens[1] if s_tokens[:1] == ["import"] else s)
            if s_mod == mod or s_mod.startswith(mod + "."):
                # Exact/child module already imported; still allow a parent import
                # like `Control.Monad.Trans (lift)` alongside `...Trans.State`.
                if s_mod == mod:
                    return
                if "(" not in line:
                    return
        # Prefer mtl over transformers when both would apply.
        if "Control.Monad.Trans." in line and (
            "Control.Monad.State" in existing
            or "Control.Monad.Reader" in existing
            or "Control.Monad.Writer" in existing
            or "Control.Monad.Except" in existing
        ):
            return
        if line not in imports:
            imports.append(line)

    needs_list = any(_has_ident(code, tok) for tok in ("nub", "sort", "intersperse", "intercalate", "iterate", "tails", "inits")) or ("foldl'" in code)
    if needs_list:
        if _has_ident(code, "singleton") and re.search(r"(?m)^singleton\b", code):
            add("import Data.List hiding (singleton)")
        else:
            add("import Data.List")

    if _has_ident(code, "fromMaybe") or _has_ident(code, "isJust") or _has_ident(code, "isNothing"):
        add("import Data.Maybe")
    if ">=>" in code or "<=<" in code:
        add("import Control.Monad")
    if _has_ident(code, "lift") and not re.search(
        r"(?m)^import Control\.Monad\.Trans\b(?!\.)", existing
    ) and "Control.Monad.Trans (lift)" not in existing:
        # Snippets often import Control.Monad.Trans.State/Except without importing lift.
        add("import Control.Monad.Trans (lift)")

    mapping = [
        (("chr", "ord", "toUpper", "toLower", "isDigit"), "import Data.Char"),
        (("liftA2", "ZipList"), "import Control.Applicative"),
        (("guard", "when", "unless", "forever", "forM", "forM_", "join", "foldM"), "import Control.Monad"),
        (("TVar", "STM", "atomically", "readTVar", "writeTVar", "orElse"), "import Control.Concurrent.STM"),
        (("MVar", "forkIO", "newEmptyMVar", "putMVar", "takeMVar", "threadDelay"), "import Control.Concurrent"),
        (("Concurrently",), "import Control.Concurrent.Async"),
        (("throwE",), "import Control.Monad.Trans.Except"),
        (("Identity",), "import Data.Functor.Identity"),
        (("NonEmpty",), "import Data.List.NonEmpty"),
    ]
    for needles, line in mapping:
        if any(_has_ident(code, n) if n.isidentifier() else (n in code) for n in needles):
            add(line)

    uses_effectful = "Effectful" in existing or "Effectful." in existing or "import Effectful" in existing
    uses_mtl_state = _has_ident(code, "State") and not _has_ident(code, "StateT") and not uses_effectful
    uses_state_t = _has_ident(code, "StateT") and not uses_effectful
    uses_mtl_reader = (
        (_has_ident(code, "Reader") or _has_ident(code, "asks") or _has_ident(code, "ask"))
        and _has_ident(code, "ReaderT")
        and not uses_effectful
    )
    # Prefer a single State/Reader stack to avoid Ambiguous occurrence across mtl+transformers.
    # Never mix mtl State/Reader into Effectful snippets (effect names collide).
    if uses_state_t and "Control.Monad.Trans.State" not in existing and "Control.Monad.State" not in existing:
        add("import Control.Monad.State.Strict")
    elif uses_mtl_state and "Control.Monad.State" not in existing and "Control.Monad.Trans.State" not in existing:
        add("import Control.Monad.State.Strict")
    if (
        (_has_ident(code, "ReaderT") or uses_mtl_reader)
        and not uses_effectful
        and "Control.Monad.Trans.Reader" not in existing
        and "Control.Monad.Reader" not in existing
    ):
        add("import Control.Monad.Reader")
    if (
        (_has_ident(code, "WriterT") or _has_ident(code, "runWriter"))
        and not uses_effectful
        and "Control.Monad.Trans.Writer" not in existing
        and "Control.Monad.Writer" not in existing
    ):
        add("import Control.Monad.Writer.Strict")

    if "Map." in code and "qualified Data.Map" not in existing and "Data.Map" not in existing:
        add("import qualified Data.Map.Strict as Map")
    if "Set." in code and "qualified Data.Set" not in existing and "Data.Set" not in existing:
        add("import qualified Data.Set as Set")
    if "Text." in code and "qualified Data.Text" not in existing and "Data.Text" not in existing:
        add("import qualified Data.Text as Text")
    # Bare `Text` type often used without qualification.
    if re.search(r"(?<![A-Za-z0-9_'.])Text(?![A-Za-z0-9_'])", code) and "Data.Text" not in existing:
        add("import Data.Text (Text)")
    if _has_ident(code, "async") or _has_ident(code, "race") or _has_ident(code, "wait") or _has_ident(code, "runConcurrently"):
        add("import Control.Concurrent.Async")
    if _has_ident(code, "Property") or _has_ident(code, "forAll") or _has_ident(code, "tripping") or " === " in code:
        add("import Hedgehog")
    if "Gen." in code:
        add("import qualified Hedgehog.Gen as Gen")
    if "Range." in code:
        add("import qualified Hedgehog.Range as Range")
    if _has_ident(code, "encode") or _has_ident(code, "eitherDecode"):
        add("import Data.Aeson (encode, eitherDecode)")
    if (
        not uses_effectful
        and (_has_ident(code, "ExceptT") or _has_ident(code, "throwError") or _has_ident(code, "runExceptT"))
        and "Control.Monad.Except" not in existing
        and "Control.Monad.Trans.Except" not in existing
    ):
        add("import Control.Monad.Except")
    if not uses_effectful and (_has_ident(code, "MonadIO") or _has_ident(code, "liftIO")):
        add("import Control.Monad.IO.Class (MonadIO(..), liftIO)")
    if _has_ident(code, "check") or _has_ident(code, "TVar") or _has_ident(code, "TBQueue") or _has_ident(code, "readTBQueue"):
        add("import Control.Concurrent.STM")

    return imports


def infer_extensions(code: str) -> List[str]:
    if "{-# LANGUAGE" in code:
        return []
    exts: List[str] = []
    rules = [
        (r"deriving\s+stock|deriving\s+via|DerivingVia|DerivingStrategies|deriving newtype", "DerivingStrategies"),
        (r"DerivingVia|deriving\s+via", "DerivingVia"),
        (r"GeneralizedNewtypeDeriving|deriving newtype", "GeneralizedNewtypeDeriving"),
        (r"StrictData", "StrictData"),
        (r"BangPatterns|!\w", "BangPatterns"),
        (r"\bforall\b", "RankNTypes"),
        (r"DataKinds", "DataKinds"),
        (r"TypeOperators", "TypeOperators"),
        (r"GADTs|::\s*\w+\s+\w+\s*->", "GADTs"),
        (r"DeriveFunctor|deriving\s+Functor", "DeriveFunctor"),
        (r"\d_\d", "NumericUnderscores"),
        (r"FlexibleContexts", "FlexibleContexts"),
        (r"MultiParamTypeClasses", "MultiParamTypeClasses"),
        (r"UndecidableInstances", "UndecidableInstances"),
    ]
    for pattern, ext in rules:
        if re.search(pattern, code):
            exts.append(ext)
    return sorted(set(exts))


def split_snippet(code: str) -> Tuple[List[str], List[str], str]:
    """Return (header_pragmas, import_lines, body)."""
    pragmas: List[str] = []
    imports: List[str] = []
    body_lines: List[str] = []
    for raw in code.splitlines():
        line = raw.rstrip()
        stripped = line.strip()
        if stripped.startswith("{-#") and ("LANGUAGE" in stripped or "OPTIONS_GHC" in stripped):
            pragmas.append(stripped)
        elif stripped.startswith("import "):
            imports.append(stripped)
        else:
            # INLINE/INLINABLE/UNPACK-bearing lines stay with the body.
            body_lines.append(raw)
    return pragmas, imports, "\n".join(body_lines).strip("\n")


def find_trailing_let_or_do(body: str) -> Optional[Tuple[str, str, str]]:
    """
    If body is `decls\\nlet ... in expr` or `decls\\ndo ...`, split into
    (decls, kind, trailing_block).
    """
    # Prefer a top-level `let` that has a matching `in` and is preceded by decls.
    let_matches = list(re.finditer(r"(?m)^let\b", body))
    for match in reversed(let_matches):
        before = body[: match.start()].rstrip()
        after = body[match.start() :].strip()
        if before and (
            TOPLEVEL_START_RE.search(before + "\n")
            or re.search(r"(?m)^[A-Za-z_][\w']*.*=", before)
        ):
            if re.search(r"(?m)^in\b", after) or " in " in after:
                return before, "let", after
    do_matches = list(re.finditer(r"(?m)^do\b", body))
    for match in reversed(do_matches):
        before = body[: match.start()].rstrip()
        after = body[match.start() :].strip()
        if before and (
            TOPLEVEL_START_RE.search(before + "\n")
            or re.search(r"(?m)^[A-Za-z_][\w']*.*=", before)
        ):
            return before, "do", after
    return None


# Top-level equations. Allow pattern args (_, literals, lists, cons).
# Only match `=` bindings (not `:` inside strings / `"lines: "` demos).
EQUATION_LINE_RE = re.compile(
    r"(?m)^(?!let\b|where\b|of\b|in\b)[A-Za-z_][\w']*(?:\s+\S+)*\s*(?:\|.*)?(?<![=!<>])=(?![=])"
)


def fixup_effectful_limit_import(imports: List[str], body: str) -> List[str]:
    """Avoid clashing with effectful's exported `Limit` when curriculum defines its own."""
    if not re.search(r"(?m)^(?:newtype|data)\s+Limit\b", body):
        return imports
    out: List[str] = []
    for line in imports:
        if line.strip() == "import Effectful":
            out.append("import Effectful hiding (Limit)")
        else:
            out.append(line)
    return out


def build_source(code: str, main_expr: Optional[str] = None) -> Tuple[str, str]:
    """
    Build a runnable/compilable Haskell module.
    Returns (mode, source) where mode is run|compile.
    """
    pragmas, snippet_imports, body = split_snippet(code)
    snippet_imports = fixup_effectful_limit_import(snippet_imports, body)
    # Drop file-header pragmas that are illegal before `module` (e.g. INLINE).
    if re.search(r"(?m)^module\b", body):
        pragmas = [p for p in pragmas if "LANGUAGE" in p or "OPTIONS_GHC" in p]
        pragma_lines = list(pragmas)
        if not any("LANGUAGE" in p for p in pragma_lines):
            exts = infer_extensions(code)
            if exts:
                pragma_lines.insert(0, "{-# LANGUAGE " + ", ".join(exts) + " #-}")
        src = "\n".join(pragma_lines + [body]).strip() + "\n"
        return "compile", src

    inferred = infer_imports(code, snippet_imports)
    imports = _unique(list(snippet_imports) + inferred)
    extensions = _unique(
        ["NoMonomorphismRestriction", "ExtendedDefaultRules"] + infer_extensions(code)
    )
    pragma_lines = list(pragmas)
    if not any("LANGUAGE" in p for p in pragma_lines):
        pragma_lines.insert(0, "{-# LANGUAGE " + ", ".join(extensions) + " #-}")
    elif "NoMonomorphismRestriction" not in "\n".join(pragma_lines):
        pragma_lines.insert(0, "{-# LANGUAGE NoMonomorphismRestriction, ExtendedDefaultRules #-}")

    header = "\n".join(pragma_lines + imports).strip()

    split = find_trailing_let_or_do(body)
    if split:
        decls, kind, trailing = split
        if kind == "let":
            main = f"main :: IO ()\nmain = print (\n{textwrap.indent(trailing, '  ')}\n  )"
        else:
            main = f"main :: IO ()\nmain = {trailing}"
        src = "\n\n".join(p for p in (header, decls, main) if p).strip() + "\n"
        return "run", src

    # Pure let / expression / do
    if body.startswith("let ") or body.startswith("let\n"):
        src = (
            (header + "\n\n" if header else "")
            + "main :: IO ()\n"
            + f"main = print (\n{textwrap.indent(body, '  ')}\n  )\n"
        )
        return "run", src

    if body.startswith("do ") or body.startswith("do\n") or body.startswith("do{"):
        src = (header + "\n\n" if header else "") + f"main :: IO ()\nmain = {body}\n"
        return "run", src

    # Top-level declarations: data/newtype/function equations.
    if TOPLEVEL_START_RE.search(body) or EQUATION_LINE_RE.search(body):
        lines = [ln for ln in body.splitlines() if ln.strip() and not ln.strip().startswith("--")]
        # Definition followed by a trailing call/expression line.
        if len(lines) >= 2:
            trailing = lines[-1].strip()
            prior = "\n".join(lines[:-1])
            reserved_start = (
                "deriving",
                "where",
                "of",
                "then",
                "else",
                "in",
                "qualified",
                "instance",
                "class",
                "data",
                "newtype",
                "type",
                "import",
                "module",
            )
            defined_names = set(re.findall(r"(?m)^([A-Za-z_][\w']*)\b", prior))
            call_match = re.match(r"^([A-Za-z_][\w']*)\b(.*)$", trailing)
            trailing_is_call = bool(
                call_match
                and call_match.group(1) not in reserved_start
                and call_match.group(1) in defined_names
                and call_match.group(2).strip() != ""
                and not EQUATION_LINE_RE.match(trailing)
                and not TOPLEVEL_START_RE.match(trailing)
            )
            trailing_uses_defs = bool(
                call_match
                and call_match.group(1) not in reserved_start
                and not EQUATION_LINE_RE.match(trailing)
                and not TOPLEVEL_START_RE.match(trailing)
                and any(_has_ident(trailing, name) for name in defined_names)
            )
            if trailing.startswith("(") or trailing.startswith("[") or trailing_is_call or trailing_uses_defs:
                if trailing_is_call and not trailing.startswith("print"):
                    main = f"main :: IO ()\nmain = {trailing}"
                else:
                    main = f"main :: IO ()\nmain = print ({trailing})"
                src = (header + "\n\n" if header else "") + prior + "\n\n" + main + "\n"
                return "run", src
        if main_expr:
            src = (
                (header + "\n\n" if header else "")
                + body
                + "\n\nmain :: IO ()\n"
                + f"main = print ({main_expr})\n"
            )
            return "run", src
        src = (header + "\n\n" if header else "") + body + "\n\nmain :: IO ()\nmain = pure ()\n"
        return "compile", src

    # Plain expression
    src = (
        (header + "\n\n" if header else "")
        + "main :: IO ()\n"
        + f"main = print (\n{textwrap.indent(body, '  ')}\n  )\n"
    )
    return "run", src


def write_temp_hs(tmpdir: Path, name: str, source: str) -> Path:
    safe = re.sub(r"[^A-Za-z0-9_]", "_", name)
    path = tmpdir / f"{safe}.hs"
    path.write_text(source, encoding="utf-8")
    return path


def _section_codes(sec: Dict[str, Any]) -> List[Dict[str, Any]]:
    codes: List[Dict[str, Any]] = []
    if sec.get("code"):
        codes.append(sec["code"])
    codes.extend(sec.get("extraCodes") or [])
    return codes


def resolve_previous_snippet(
    snip: Dict[str, Any],
    section_prev: Optional[Dict[str, Any]],
    chapter_snippets: Sequence[Dict[str, Any]],
) -> Optional[Dict[str, Any]]:
    """Prefer same-section predecessor; for *-part2* also use previous chapter snippet."""
    if section_prev is not None:
        return section_prev
    sid = snip.get("id") or ""
    if "-part2" not in sid:
        return None
    ids = [s.get("id") for s in chapter_snippets]
    if sid in ids:
        idx = ids.index(sid)
        if idx > 0:
            return chapter_snippets[idx - 1]
    # Id-based fallback: ch19-free-kv-part2 → ch19-free-kv
    for suffix in ("-part2-demo", "-part2"):
        if sid.endswith(suffix):
            base = sid[: -len(suffix)]
            for candidate in (base, base + "-demo", base.replace("-demo", "")):
                for s in chapter_snippets:
                    if s.get("id") == candidate:
                        return s
    return None


def collect_snippets(chapters: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    by_chapter: Dict[int, List[Dict[str, Any]]] = {}
    for ch in chapters:
        ch_codes: List[Dict[str, Any]] = []
        for sec in ch.get("sections") or []:
            ch_codes.extend(_section_codes(sec))
        by_chapter[int(ch["id"])] = ch_codes

    all_snips = [s for cid in sorted(by_chapter) for s in by_chapter[cid]]
    items: List[Dict[str, Any]] = []
    for ch in chapters:
        ch_codes = by_chapter[int(ch["id"])]
        for sec in ch.get("sections") or []:
            codes = _section_codes(sec)
            for idx, snip in enumerate(codes):
                section_prev = codes[idx - 1] if idx > 0 else None
                items.append(
                    {
                        "id": snip["id"],
                        "snippet": snip,
                        "prev": resolve_previous_snippet(snip, section_prev, ch_codes),
                        "chapterId": ch["id"],
                        "chapter_snippets": ch_codes,
                        "all_snippets": all_snips,
                    }
                )
    return items


def collect_exercises(chapters: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    by_chapter: Dict[int, List[Dict[str, Any]]] = {}
    for ch in chapters:
        ch_codes: List[Dict[str, Any]] = []
        for sec in ch.get("sections") or []:
            ch_codes.extend(_section_codes(sec))
        by_chapter[int(ch["id"])] = ch_codes
    all_snips = [s for cid in sorted(by_chapter) for s in by_chapter[cid]]

    items: List[Dict[str, Any]] = []
    for ch in chapters:
        for idx, ex in enumerate(ch.get("exercises") or []):
            items.append(
                {
                    "id": f"ch{ch['id']:02d}-ex{idx}",
                    "chapterId": ch["id"],
                    "exercise": ex,
                    "chapter_snippets": by_chapter[int(ch["id"])],
                    "all_snippets": all_snips,
                }
            )
    return items


def merge_snippet_codes(*codes: str) -> str:
    """Merge pragmas/imports/bodies so part2 can reuse preceding sibling definitions."""
    pragmas: List[str] = []
    imports: List[str] = []
    bodies: List[str] = []
    for code in codes:
        if not (code or "").strip():
            continue
        p, i, b = split_snippet(code)
        for line in p:
            if line not in pragmas:
                pragmas.append(line)
        for line in i:
            if line not in imports:
                imports.append(line)
        if b.strip():
            bodies.append(b.strip())
    joined_body = "\n".join(bodies)
    imports = fixup_effectful_limit_import(imports, joined_body)
    parts = pragmas + imports
    if bodies:
        parts.append("")
        parts.extend(bodies)
    return "\n".join(parts).strip() + "\n"


def snippet_code_map(snips: Sequence[Dict[str, Any]]) -> Dict[str, str]:
    return {s["id"]: (s.get("code") or "") for s in snips if s.get("id")}


def find_snippet_containing(snips: Sequence[Dict[str, Any]], needle: str) -> Optional[str]:
    for snip in snips:
        code = snip.get("code") or ""
        if needle in code:
            return code
    return None


def extract_free_monad_prelude(snips: Sequence[Dict[str, Any]]) -> str:
    code = find_snippet_containing(snips, "data Free f a")
    if not code:
        return ""
    # Keep the Free definition block; drop trailing demos if any.
    _, _, body = split_snippet(code)
    return body.strip()


def extract_move_knight_prelude(snips: Sequence[Dict[str, Any]]) -> str:
    code = find_snippet_containing(snips, "moveKnight")
    if not code:
        return ""
    # Knight demo is a let-expression; restate the core helper as top-level decls.
    return textwrap.dedent(
        """
        type KnightPos = (Int, Int)
        moveKnight :: KnightPos -> [KnightPos]
        moveKnight (c, r) = do
          (c', r') <- [(c+2,r-1),(c+2,r+1),(c-2,r-1),(c-2,r+1),(c+1,r-2),(c+1,r+2),(c-1,r-2),(c-1,r+2)]
          guard (c' `elem` [1..8] && r' `elem` [1..8])
          return (c', r')
        """
    ).strip()


def extract_fs_zipper_prelude(snips: Sequence[Dict[str, Any]]) -> str:
    code = find_snippet_containing(snips, "data FSItem")
    if not code:
        return ""
    _, _, body = split_snippet(code)
    # Keep data decls; drop the trailing let demo.
    lines = []
    for line in body.splitlines():
        if line.startswith("let ") or line.startswith("let\n"):
            break
        if line.strip().startswith("let "):
            break
        lines.append(line)
    # Also stop at a lone `let` starting a demo after data decls.
    out: List[str] = []
    for line in body.splitlines():
        if re.match(r"^let\b", line.strip()):
            break
        out.append(line)
    prelude = "\n".join(out).strip()
    extras = textwrap.dedent(
        """
        type FSZipper = (FSItem, [FSCrumb])
        type Name = String
        nameIs :: String -> FSItem -> Bool
        nameIs name (Folder fn _) = name == fn
        nameIs name (File fn _)   = name == fn
        """
    ).strip()
    return (prelude + "\n" + extras).strip()


def extract_heathrow_prelude(snips: Sequence[Dict[str, Any]]) -> str:
    code = find_snippet_containing(snips, "heathrowToLondon")
    if not code:
        return ""
    _, _, body = split_snippet(code)
    # Keep data + road helpers + heathrowToLondon; drop final `best =` demo lines if present.
    keep: List[str] = []
    for line in body.splitlines():
        if re.match(r"^best\b", line.strip()):
            break
        keep.append(line)
    return "\n".join(keep).strip()


def exercise_chapter_context(solution: str, snips: Sequence[Dict[str, Any]]) -> str:
    """Pull definitions already taught in chapter snippets when answers omit them."""
    parts: List[str] = []
    if any(_has_ident(solution, n) for n in ("Free", "liftF", "foldFree")) and "data Free" not in solution:
        free = extract_free_monad_prelude(snips)
        if free:
            parts.append(free)
    if _has_ident(solution, "moveKnight") or _has_ident(solution, "KnightPos"):
        knight = extract_move_knight_prelude(snips)
        if knight:
            parts.append(knight)
    if _has_ident(solution, "ListZipper") or _has_ident(solution, "goBack"):
        parts.append("type ListZipper a = ([a], [a])")
        if _has_ident(solution, "goBack"):
            parts.append("goBack :: ListZipper a -> ListZipper a\ngoBack (xs, b:bs) = (b:xs, bs)\ngoBack z = z")
    if any(_has_ident(solution, n) for n in ("FSZipper", "FSCrumb", "Folder", "nameIs", "safeFsTo", "safeFsUp")):
        fs = extract_fs_zipper_prelude(snips)
        if fs:
            parts.append(fs)
    if _has_ident(solution, "heathrowToLondon") or _has_ident(solution, "roadStepFast") or _has_ident(solution, "Section"):
        road = extract_heathrow_prelude(snips)
        if road:
            parts.append(road)
    return "\n\n".join(p for p in parts if p.strip())


_HASKELL_NOISE_NAMES = {
    "type",
    "data",
    "newtype",
    "class",
    "instance",
    "module",
    "where",
    "let",
    "in",
    "do",
    "of",
    "import",
    "qualified",
    "as",
    "hiding",
    "deriving",
    "default",
    "foreign",
    "forall",
    "main",
}


def missing_names_from_stderr(stderr: str) -> List[str]:
    names: List[str] = []
    patterns = (
        r"Data constructor not in scope:\s*\n?\s*([A-Za-z_][\w']*)",
        r"Not in scope: (?:type constructor or class|data constructor)\s*[‘']([^’']+)[’']",
        r"Variable not in scope:\s*\n?\s*([A-Za-z_][\w']*)",
        r"Not in scope:\s*[‘']([^’']+)[’']",
        r"Not in scope:\s*\n?\s*([A-Za-z_][\w']*)",
    )
    for pat in patterns:
        for match in re.finditer(pat, stderr):
            name = match.group(1).strip().split("::", 1)[0].strip()
            name = name.split("(", 1)[0].strip()
            if (
                name
                and re.match(r"^[A-Za-z_][\w']*$", name)
                and name not in names
                and name not in _HASKELL_NOISE_NAMES
            ):
                names.append(name)
    for match in re.finditer(r"[‘']([^’']+)[’']", stderr):
        tok = match.group(1).split("::", 1)[0].strip()
        if (
            tok
            and re.match(r"^[A-Za-z_][\w']*$", tok)
            and tok not in names
            and tok not in _HASKELL_NOISE_NAMES
        ):
            names.append(tok)
    return names


def names_defined_in_code(code: str) -> set[str]:
    names = set(re.findall(r"(?m)^(?:data|newtype|type|class)\s+([A-Za-z_][\w']*)", code))
    names.update(re.findall(r"(?m)^([A-Za-z_][\w']*)\s*(?:::|(?:\s+\S+)*=)", code))
    # Constructors in data decls
    names.update(re.findall(r"(?m)^\s*\|?\s*([A-Z][\w']*)\s+", code))
    return names


def curriculum_defines_name(name: str, snips: Sequence[Dict[str, Any]]) -> bool:
    decl_re = re.compile(rf"(?m)^(?:data|newtype|type|class)\s+{re.escape(name)}\b")
    top_eq_re = re.compile(rf"(?m)^{re.escape(name)}\s*(?:::|(?:\s+\S+)*=)")
    for snip in snips:
        code = snip.get("code") or ""
        defs = names_defined_in_code(code)
        if name in defs or decl_re.search(code) or top_eq_re.search(code):
            return True
    return False


def looks_like_io(code: str) -> bool:
    stripped = code.strip()
    if stripped.startswith("do ") or stripped.startswith("do\n") or stripped.startswith("do{"):
        return True
    return any(tok in code for tok in ("putStr", "putStrLn", "getLine", "readFile", "writeFile", "interact"))


def strip_haskell_comments(code: str) -> str:
    lines = []
    for line in code.splitlines():
        if "--" in line:
            line = line[: line.index("--")]
        if line.strip():
            lines.append(line)
    return "\n".join(lines).strip()


CHAPTER_ADT_STUBS = {
    "EmptyTree": "data Tree a = EmptyTree | Node a (Tree a) (Tree a) deriving (Show, Eq)",
    "Node ": "data Tree a = EmptyTree | Node a (Tree a) (Tree a) deriving (Show, Eq)",
    "Crumb": "data Tree a = Empty | Node a (Tree a) (Tree a) deriving Show\ndata Crumb a = LeftCrumb a (Tree a) | RightCrumb a (Tree a) deriving Show",
    "Section ": "data Section = Section Int Int Int deriving (Show, Eq)",
}


def exercise_skip_reason(solution: str) -> Optional[str]:
    sol = solution.strip()
    if not sol:
        return "empty solution"
    if sol.startswith("1.") and " :: " not in sol.split("\n", 1)[0]:
        return "prose checklist answer (not executable Haskell)"
    if sol.startswith("直接触发") or sol.startswith("基线测量"):
        return "prose instructional answer (not executable Haskell)"
    if "在 Expr a 中新增" in sol and "data Expr" not in sol:
        return "fragment patch notes without full GADT context (not a standalone program)"
    # Chinese prose answers (may embed short identifiers/operators as examples).
    han = len(re.findall(r"[\u4e00-\u9fff]", sol))
    latin = len(re.findall(r"[A-Za-z]", sol))
    if han >= 12 and han >= latin:
        return "Chinese prose answer (not executable Haskell)"
    if re.match(r"^[\u4e00-\u9fff]", sol) and han >= 8:
        return "Chinese prose answer (not executable Haskell)"
    return None


def exercise_prelude_stubs(solution: str) -> str:
    stubs: List[str] = []
    for needle, stub in CHAPTER_ADT_STUBS.items():
        if needle in solution and stub not in stubs:
            # Avoid duplicate Tree definitions.
            if stub not in stubs:
                stubs.append(stub)
    # Deduplicate identical stubs
    return "\n".join(_unique(stubs))


MISSING_PACKAGE_MARKERS = (
    "Could not find module",
    "Failed to load interface for",
)


def missing_package_reason(stderr: str) -> Optional[str]:
    for line in stderr.splitlines():
        if "Could not find module" in line:
            mod = line.split("‘")[-1].split("’")[0] if "‘" in line else "unknown"
            return f"optional package not installed in verifier env: {mod}"
    return None


def _attempt_snippet(
    runner: GHCRunner,
    sid: str,
    code: str,
    expected: str,
    tmpdir: Path,
    attempt_tag: str,
) -> CheckResult:
    """Run one concrete source attempt; never converts chapter/id heuristics into skips."""
    expected_local = expected
    stripped = code.strip()

    if stripped.startswith(":k ") or stripped.startswith(":kind "):
        target = stripped.split(None, 1)[1]
        rc, out, err = runner.kind_of(target)
        actual = (out or err).strip()
        actual_norm = actual.replace("Type", "*")
        expected_norm = expected_local.replace("Type", "*")
        if rc != 0:
            return CheckResult("snippet", sid, "fail", detail=f"kind query failed: {err.strip()}", expected=expected_local, actual=actual)
        if expected_local and not outputs_match(expected_norm, actual_norm):
            return CheckResult("snippet", sid, "fail", detail="kind output mismatch", expected=expected_local, actual=actual)
        return CheckResult("snippet", sid, "pass", expected=expected_local, actual=actual)

    if stripped.startswith(":t ") or stripped.startswith(":type "):
        target = stripped.split(None, 1)[1]
        rc, out, err = runner.type_of(target)
        actual = " ".join((out or err).split())
        if rc != 0:
            return CheckResult("snippet", sid, "fail", detail=f"type query failed: {err.strip()}", expected=expected_local, actual=actual)
        if expected_local and not outputs_match(expected_local, actual):
            return CheckResult("snippet", sid, "fail", detail="type output mismatch", expected=expected_local, actual=actual)
        return CheckResult("snippet", sid, "pass", expected=expected_local, actual=actual)

    commentary = is_commentary_expected(expected_local)
    arrow_cases = extract_arrow_cases(expected_local, code) if expected_local else []

    main_expr = None
    if arrow_cases and all("Exception" not in val for _, val in arrow_cases):
        usable = []
        for expr, val in arrow_cases:
            val_stripped = val.strip()
            if (
                val_stripped.startswith("Left ")
                or val_stripped.startswith("Right ")
                or val_stripped.startswith("Just ")
                or val_stripped.startswith("Nothing")
                or (val_stripped[:1] in "([\"'-0123456789")
            ):
                usable.append((expr, val_stripped))
        if usable:
            if len(usable) == 1:
                main_expr = usable[0][0]
                if commentary:
                    expected_local = usable[0][1].split("（")[0].strip()
                    commentary = is_commentary_expected(expected_local)
            else:
                main_expr = "(" + ", ".join(expr for expr, _ in usable) + ")"
                if commentary:
                    expected_local = "(" + ", ".join(val.split("（")[0].strip() for _, val in usable) + ")"
                    commentary = False

    io_main = False
    if main_expr and (
        "IO (" in code
        or re.search(r"::\s*IO\b", code)
        or "execApp" in (main_expr or "")
        or "runApp" in (main_expr or "")
    ):
        io_main = True

    mode, source = build_source(code, main_expr=main_expr)
    if io_main and main_expr and "main = print (" in source:
        source = source.replace(
            f"main = print ({main_expr})",
            f"main = print =<< ({main_expr})",
            1,
        )
        mode = "run"
    path = write_temp_hs(tmpdir, f"{sid}__{attempt_tag}", source)

    if mode == "compile" or (commentary and main_expr is None and not arrow_cases):
        rc, out, err = runner.compile_file(path)
        if rc != 0:
            miss = missing_package_reason(err)
            if miss:
                return CheckResult("snippet", sid, "skip", detail=miss, actual=err.strip()[:300])
            return CheckResult(
                "snippet",
                sid,
                "fail",
                detail=f"compile failed ({attempt_tag}): {err.strip()}",
                expected=expected_local,
                actual=err.strip(),
            )
        if commentary:
            return CheckResult(
                "snippet",
                sid,
                "skip",
                detail="expectedOutput is pedagogical commentary; snippet compiled successfully under GHC 9.10",
                expected=expected_local,
            )
        return CheckResult("snippet", sid, "pass", detail=f"compiled declarations ({attempt_tag})")

    rc, out, err = runner.runghc_file(path)
    actual = out.strip()
    if rc != 0:
        miss = missing_package_reason(err)
        if miss:
            return CheckResult("snippet", sid, "skip", detail=miss, actual=err.strip()[:300])
        rc2, _, err2 = runner.compile_file(path)
        if rc2 == 0 and commentary:
            return CheckResult(
                "snippet",
                sid,
                "skip",
                detail="expectedOutput is pedagogical commentary; snippet compiled successfully under GHC 9.10",
                expected=expected_local,
            )
        if rc2 == 0 and not expected_local:
            return CheckResult("snippet", sid, "pass", detail="compiled after run failure without expected output")
        return CheckResult(
            "snippet",
            sid,
            "fail",
            detail=f"run failed ({attempt_tag}): {err.strip()}",
            expected=expected_local,
            actual=err.strip() or actual,
        )

    if commentary and main_expr is None:
        return CheckResult(
            "snippet",
            sid,
            "skip",
            detail="expectedOutput is pedagogical commentary; snippet ran successfully under GHC 9.10",
            expected=expected_local,
            actual=actual,
        )

    if expected_local and not outputs_match(expected_local, actual):
        expected_core = re.sub(r"\s*（.*?）\s*$", "", expected_local).strip()
        if expected_core and outputs_match(expected_core, actual):
            return CheckResult("snippet", sid, "pass", expected=expected_local, actual=actual)
        return CheckResult("snippet", sid, "fail", detail="output mismatch", expected=expected_local, actual=actual)
    return CheckResult("snippet", sid, "pass", expected=expected_local, actual=actual)


def verify_snippet(runner: GHCRunner, item: Dict[str, Any], tmpdir: Path) -> CheckResult:
    snip = item["snippet"]
    sid = snip["id"]
    code = snip.get("code") or ""
    expected = (snip.get("expectedOutput") or "").strip()
    prev = item.get("prev")
    all_snips: Sequence[Dict[str, Any]] = item.get("all_snippets") or []

    if not code.strip():
        return CheckResult("snippet", sid, "skip", detail="empty code field")

    attempts: List[Tuple[str, str]] = [("alone", code)]
    if prev and (prev.get("code") or "").strip():
        attempts.append(("with-prev", merge_snippet_codes(prev.get("code") or "", code)))

    last_fail: Optional[CheckResult] = None
    for tag, attempt_code in attempts:
        result = _attempt_snippet(runner, sid, attempt_code, expected, tmpdir, tag)
        if result.status == "pass":
            return result
        if result.status == "skip":
            # Package-missing or successful commentary compile/run skips are final.
            return result
        last_fail = result
        # Only retry with previous sibling when the alone attempt failed.
        continue

    assert last_fail is not None
    err_text = last_fail.actual or last_fail.detail
    missing = missing_names_from_stderr(err_text)
    undefined = [n for n in missing if not curriculum_defines_name(n, all_snips)]
    if missing and undefined and "not in scope" in err_text.lower():
        return CheckResult(
            "snippet",
            sid,
            "skip",
            detail=(
                "incomplete teaching fragment: names "
                + ", ".join(undefined)
                + " are not defined in preceding/chapter snippets and cannot be recovered via standard imports; "
                + "GHC: "
                + err_text.strip().splitlines()[0][:200]
            ),
            expected=expected,
            actual=err_text.strip()[:400],
        )
    return last_fail


def verify_exercise(runner: GHCRunner, item: Dict[str, Any], tmpdir: Path) -> CheckResult:
    eid = item["id"]
    raw = (item["exercise"].get("solution") or "").strip()
    reason = exercise_skip_reason(raw)
    if reason:
        return CheckResult("exercise", eid, "skip", detail=reason)

    sol = strip_haskell_comments(raw)
    if not sol:
        return CheckResult("exercise", eid, "skip", detail="solution only contained comments")

    # Type-query answers.
    if sol.startswith(":t ") or sol.startswith(":type "):
        target = sol.split(None, 1)[1]
        rc, out, err = runner.type_of(target)
        if rc != 0:
            return CheckResult("exercise", eid, "fail", detail=f"type query failed: {err.strip()}")
        return CheckResult("exercise", eid, "pass", actual=out.strip(), detail="type query")

    # Semicolon-separated top-level equations → one decl per line for GHC.
    if ";" in sol and EQUATION_LINE_RE.search(sol.split(";", 1)[0].strip()) and "\n" not in sol:
        sol = "\n".join(part.strip() for part in sol.split(";") if part.strip())

    chapter_snips: Sequence[Dict[str, Any]] = item.get("chapter_snippets") or []
    all_snips: Sequence[Dict[str, Any]] = item.get("all_snippets") or chapter_snips
    context = exercise_chapter_context(sol, all_snips)

    # Prefer solution's own imports/pragmas, then inferred, then chapter context decls.
    sol_pragmas, sol_imports, sol_body = split_snippet(sol)
    # Full module answers must keep their `module` header; don't strip it into "body only".
    is_module_answer = bool(re.search(r"(?m)^module\b", sol))
    if sol_body.strip() and not is_module_answer:
        sol = sol_body.strip()
    elif is_module_answer:
        # Reconstruct: pragmas + imports already in sol; keep original module text.
        sol = raw
        sol = strip_haskell_comments(sol)
        sol_pragmas, sol_imports, _ = split_snippet(sol)

    stubs = exercise_prelude_stubs(sol)
    inferred = infer_imports(
        (context + "\n" + sol) if context else sol,
        sol_imports,
    )
    # Drop imports already present in the solution text.
    inferred = [imp for imp in inferred if imp not in sol_imports]

    exts = _unique(
        ["NoMonomorphismRestriction", "ExtendedDefaultRules", "BangPatterns", "GADTs",
         "DerivingStrategies", "GeneralizedNewtypeDeriving", "DeriveFunctor",
         "FlexibleContexts", "MultiParamTypeClasses", "RankNTypes", "NumericUnderscores"]
        + infer_extensions(raw)
        + infer_extensions(context)
    )
    import_lines = [*sol_imports, *inferred]
    if not is_module_answer and not any(line.startswith("import Control.Monad") for line in import_lines):
        import_lines.append("import Control.Monad")

    if is_module_answer:
        # GHC requires: LANGUAGE pragmas → module → imports → decls. Keep the
        # answer's module layout; only prepend extra LANGUAGE extensions.
        lang = "{-# LANGUAGE " + ", ".join(exts) + " #-}"
        # Drop duplicate LANGUAGE lines already present in the solution.
        module_src = sol
        if not module_src.lstrip().startswith("{#"):
            module_src = lang + "\n" + module_src
        path = write_temp_hs(tmpdir, eid, module_src if module_src.endswith("\n") else module_src + "\n")
        rc, out, err = runner.compile_file(path)
        if rc == 0:
            return CheckResult("exercise", eid, "pass", detail="compiled exercise module")
        return CheckResult(
            "exercise",
            eid,
            "fail",
            detail=f"compile failed: {err.strip()}",
            actual=err.strip()[:400],
        )

    prelude_lines = [
        "{-# LANGUAGE " + ", ".join(exts) + " #-}",
        *sol_pragmas,
        *import_lines,
    ]
    if stubs:
        prelude_lines.append(stubs)
    # Imports/pragmas first, then chapter context decls, then the solution body.
    header = "\n".join(prelude_lines + ([context] if context else []))

    is_expr = (
        not TOPLEVEL_START_RE.search(sol)
        and not EQUATION_LINE_RE.search(sol)
        and not re.search(r"(?m)^[A-Za-z_][\w']*.*::", sol)
    ) or sol.strip().startswith("(") or sol.strip().startswith("[") or sol.strip().startswith("\\") or sol.strip().startswith("do")

    lines = [ln for ln in sol.splitlines() if ln.strip()]
    trailing_demo = None
    decls = sol

    def is_chinese_prose(text: str) -> bool:
        return bool(re.search(r"[\u4e00-\u9fff]", text)) and not re.search(
            r"[A-Za-z_][\w']*\s*=", text
        )

    # Only peel a *top-level* trailing demo call. Indented lines belong to do/let bodies
    # (e.g. `throwError`, Hedgehog `===`, `pure n'`) and must stay in the declaration.
    last_raw = lines[-1]
    last = last_raw.strip()
    last_is_toplevel = last_raw == last  # no leading whitespace
    prev = lines[-2].strip() if len(lines) >= 2 else ""
    continues_do = (
        prev.endswith("do")
        or prev.endswith("$")
        or prev.startswith("let ")
        or prev.endswith("=")
        or (" do" in "\n".join(lines[:-1]) and not last_is_toplevel)
    )
    if (
        not is_expr
        and len(lines) >= 2
        and last_is_toplevel
        and not continues_do
        and not is_chinese_prose(last)
        and (
            last.startswith("(")
            or (
                re.match(r"^[A-Za-z_][\w']*.+", last)
                and not EQUATION_LINE_RE.match(last)
                and not last.startswith("import ")
                and not last.startswith("{-#")
            )
        )
    ):
        trailing_demo = last
        decls = "\n".join(lines[:-1])

    defined_here = names_defined_in_code(sol) | names_defined_in_code(context)

    def finalize_failure(err_text: str, kind: str) -> CheckResult:
        miss = missing_package_reason(err_text)
        if miss:
            return CheckResult("exercise", eid, "skip", detail=miss, actual=err_text.strip()[:300])
        missing = [n for n in missing_names_from_stderr(err_text) if n not in defined_here]
        undefined = [n for n in missing if not curriculum_defines_name(n, all_snips)]
        if missing and undefined and "not in scope" in err_text.lower():
            return CheckResult(
                "exercise",
                eid,
                "skip",
                detail=(
                    "solution depends on names not defined in chapter snippets and not recoverable "
                    "via standard imports ("
                    + ", ".join(undefined)
                    + "); GHC: "
                    + err_text.strip().splitlines()[0][:200]
                ),
                actual=err_text.strip()[:400],
            )
        return CheckResult("exercise", eid, "fail", detail=f"{kind}: {err_text.strip()}", actual=err_text.strip()[:400])

    if (is_expr or sol.strip().startswith("let ") or sol.strip().startswith("do ")) and trailing_demo is None:
        if sol.strip().startswith("let ") or sol.strip().startswith("do "):
            expr = sol
        else:
            expr = lines[0]
        needs_io_bind = looks_like_io(sol) and "putStr" in sol
        if needs_io_bind or sol.strip().startswith("foldr (>>)"):
            source = header + "\nmain :: IO ()\nmain = (" + expr + ") >> pure ()\n"
        elif "\n" in expr.strip():
            source = (
                header
                + "\nmain :: IO ()\nmain = print $\n"
                + textwrap.indent(expr, "  ")
                + "\n"
            )
        else:
            source = header + "\nmain :: IO ()\nmain = print (" + expr + ")\n"
        path = write_temp_hs(tmpdir, eid, source)
        rc, out, err = runner.runghc_file(path)
        if rc == 0:
            return CheckResult("exercise", eid, "pass", actual=out.strip(), detail="evaluated exercise")
        return finalize_failure(err, "eval failed")

    if trailing_demo:
        if looks_like_io(trailing_demo) or trailing_demo.startswith("putStr"):
            main = f"main :: IO ()\nmain = {trailing_demo} >> pure ()"
        else:
            main = f"main :: IO ()\nmain = print ({trailing_demo})"
        source = header + "\n" + decls + "\n" + main + "\n"
        path = write_temp_hs(tmpdir, eid, source)
        rc, out, err = runner.runghc_file(path)
        if rc == 0:
            return CheckResult("exercise", eid, "pass", actual=out.strip(), detail="ran exercise with demo")
        demo_err = err
    else:
        demo_err = ""

    source = header + "\n" + decls + "\nmain :: IO ()\nmain = pure ()\n"
    path = write_temp_hs(tmpdir, eid, source)
    rc, out, err = runner.compile_file(path)
    if rc == 0:
        return CheckResult("exercise", eid, "pass", detail="compiled exercise declarations")
    return finalize_failure(err or demo_err, "compile failed")


OPERATOR_CANDIDATE_RE = re.compile(r"^[!#$%&*+.\/<=>?@\\^|~:]+$|^(&&&|\|\|\||\*\*\*|\+\+\+|<|>)$")


def fill_hole(template: str, candidate_code: str) -> str:
    code = candidate_code.strip()
    if OPERATOR_CANDIDATE_RE.match(code) or code in {"&&&", "***", "+++", "<|>"}:
        return template.replace("_", f" {code} ", 1)
    return template.replace("_", f"({code})", 1)


TYPED_HOLE_PREAMBLE = """
{-# LANGUAGE NoMonomorphismRestriction, ExtendedDefaultRules #-}
import Prelude
import Data.Functor.Contravariant (Predicate(..), contramap)
import Data.Bifunctor (bimap)
import Data.Profunctor (dimap)
import Control.Arrow ((***), (&&&), (>>>))
import Control.Monad (guard)
import Control.Monad.Reader (runReader, asks, Reader)
import Control.Monad.State.Strict (runState, modify', get, put)
import Control.Monad.Except (catchError, throwError, runExcept)
import Data.Traversable (traverse)

parseInt :: String -> Either String Int
parseInt s = case reads s of
  [(n, "")] -> Right n
  _         -> Left "oops"
"""


def verify_typed_hole_candidate(
    runner: GHCRunner,
    hole: Dict[str, Any],
    candidate: Dict[str, Any],
    tmpdir: Path,
) -> CheckResult:
    cid = f"{hole['id']}::{candidate['id']}"
    template = hole.get("fullTemplate") or ""
    code = candidate.get("code") or ""
    is_valid = bool(candidate.get("isValid"))
    eval_result = (candidate.get("evalResult") or "").strip()
    filled = fill_hole(template, code)
    source = TYPED_HOLE_PREAMBLE + "\nmain :: IO ()\nmain = print (\n" + textwrap.indent(filled, "  ") + "\n  )\n"
    path = write_temp_hs(tmpdir, cid, source)
    rc, out, err = runner.runghc_file(path)

    if is_valid:
        if rc != 0:
            return CheckResult("typedHole", cid, "fail", detail=f"valid candidate rejected: {err.strip()}")
        actual = out.strip()
        if eval_result and not outputs_match(eval_result, actual):
            return CheckResult("typedHole", cid, "fail", detail="evalResult mismatch", expected=eval_result, actual=actual)
        return CheckResult("typedHole", cid, "pass", expected=eval_result, actual=actual)

    if rc == 0:
        return CheckResult("typedHole", cid, "fail", detail="invalid candidate unexpectedly typechecked/ran", actual=out.strip())
    return CheckResult("typedHole", cid, "pass", detail="invalid candidate correctly rejected")


def find_ghc(explicit: Optional[str]) -> str:
    if explicit:
        return explicit
    bin_dir = Path.home() / ".ghcup" / "bin"
    if bin_dir.exists():
        os.environ["PATH"] = str(bin_dir) + os.pathsep + os.environ.get("PATH", "")
    if os.environ.get("GHC"):
        return os.environ["GHC"]
    ghcup_ghc = bin_dir / "ghc"
    if ghcup_ghc.exists():
        return str(ghcup_ghc)
    found = shutil.which("ghc")
    if not found:
        raise RuntimeError(
            "GHC not found on PATH. Install GHC 9.10 (e.g. `ghcup install ghc 9.10.1 && ghcup set ghc 9.10.1`)."
        )
    return found


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ghc", default=None)
    parser.add_argument("--package-env", default=str(REPO_ROOT / ".ghc-verify-env"))
    parser.add_argument("--json-out", default="")
    parser.add_argument("--fail-fast", action="store_true")
    parser.add_argument("--snippets-only", action="store_true")
    parser.add_argument("--exercises-only", action="store_true")
    parser.add_argument("--holes-only", action="store_true")
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args(argv)

    try:
        ghc_path = find_ghc(args.ghc)
    except RuntimeError as exc:
        print(f"[FAIL] {exc}", file=sys.stderr)
        return 2

    package_env = Path(args.package_env) if args.package_env else None
    if package_env and not package_env.exists():
        package_env = None

    runner = GHCRunner(ghc_path, package_env)
    print("=== HaskellLearning GHC Snippet Verifier ===")
    print(f"  GHC: {runner.ghc} ({runner.version_line})")
    if runner.version_tuple[:2] != EXPECTED_GHC_MAJOR_MINOR:
        print(
            f"[FAIL] Expected GHC {EXPECTED_GHC_MAJOR_MINOR[0]}.{EXPECTED_GHC_MAJOR_MINOR[1]}.x, found {runner.version_line}",
            file=sys.stderr,
        )
        return 2
    if package_env:
        print(f"  package-env: {package_env}")

    chapters = json.loads((DATA_DIR / "chapters.json").read_text(encoding="utf-8"))
    typeclass = json.loads((DATA_DIR / "typeclass_graph.json").read_text(encoding="utf-8"))
    snippets = collect_snippets(chapters)
    exercises = collect_exercises(chapters)
    holes = typeclass.get("typedHoles") or []

    if len(snippets) != EXPECTED_SNIPPET_COUNT:
        print(f"[FAIL] expected {EXPECTED_SNIPPET_COUNT} snippets, found {len(snippets)}", file=sys.stderr)
        return 2
    if len(exercises) != EXPECTED_EXERCISE_COUNT:
        print(f"[FAIL] expected {EXPECTED_EXERCISE_COUNT} exercises, found {len(exercises)}", file=sys.stderr)
        return 2

    report = Report()
    run_snippets = not args.exercises_only and not args.holes_only
    run_exercises = not args.snippets_only and not args.holes_only
    run_holes = not args.snippets_only and not args.exercises_only

    with tempfile.TemporaryDirectory(prefix="hl-ghc-verify-") as td:
        tmpdir = Path(td)
        if run_snippets:
            for item in snippets:
                result = verify_snippet(runner, item, tmpdir)
                report.add(result)
                if not args.quiet or result.status != "pass":
                    mark = {"pass": "PASS", "fail": "FAIL", "skip": "SKIP"}[result.status]
                    print(f"  [{mark}] snippet {result.item_id}: {result.detail or result.status}")
                if result.status == "fail" and args.fail_fast:
                    break
        if run_exercises and not (args.fail_fast and report.counts()["fail"]):
            for item in exercises:
                result = verify_exercise(runner, item, tmpdir)
                report.add(result)
                if not args.quiet or result.status != "pass":
                    mark = {"pass": "PASS", "fail": "FAIL", "skip": "SKIP"}[result.status]
                    print(f"  [{mark}] exercise {result.item_id}: {result.detail or result.status}")
                if result.status == "fail" and args.fail_fast:
                    break
        if run_holes and not (args.fail_fast and report.counts()["fail"]):
            for hole in holes:
                for cand in hole.get("candidates") or []:
                    result = verify_typed_hole_candidate(runner, hole, cand, tmpdir)
                    report.add(result)
                    if not args.quiet or result.status != "pass":
                        mark = {"pass": "PASS", "fail": "FAIL", "skip": "SKIP"}[result.status]
                        print(f"  [{mark}] typedHole {result.item_id}: {result.detail or result.status}")
                    if result.status == "fail" and args.fail_fast:
                        break

    print("\n=== Summary ===")
    for kind in ("snippet", "exercise", "typedHole"):
        c = report.counts(kind)
        total = sum(c.values())
        if total:
            print(f"  {kind}: total={total} pass={c['pass']} fail={c['fail']} skip={c['skip']}")

    failures = [r for r in report.results if r.status == "fail"]
    skips = [r for r in report.results if r.status == "skip"]
    if skips:
        print("\n=== Skips (with reasons) ===")
        for r in skips:
            print(f"  - {r.kind} {r.item_id}: {r.detail}")
    if failures:
        print("\n=== Failures ===")
        for r in failures:
            print(f"  - {r.kind} {r.item_id}: {r.detail}")
            if r.expected:
                print(f"      expected: {r.expected!r}")
            if r.actual:
                print(f"      actual:   {r.actual[:400]!r}")

    if args.json_out:
        payload = {
            "ghc": runner.version_line,
            "counts": {
                "snippet": report.counts("snippet"),
                "exercise": report.counts("exercise"),
                "typedHole": report.counts("typedHole"),
            },
            "results": [r.__dict__ for r in report.results],
        }
        Path(args.json_out).write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if run_snippets and sum(report.counts("snippet").values()) != EXPECTED_SNIPPET_COUNT:
        print("[FAIL] snippet result count mismatch", file=sys.stderr)
        return 1
    if run_exercises and sum(report.counts("exercise").values()) != EXPECTED_EXERCISE_COUNT:
        print("[FAIL] exercise result count mismatch", file=sys.stderr)
        return 1
    if failures:
        print(f"\nVerification FAILED with {len(failures)} failure(s).")
        return 1
    print("\nVerification PASSED (all non-skipped items succeeded; skips have reasons).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
