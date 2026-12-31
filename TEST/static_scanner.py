"""Layer 1 static scanner for QUANTIUM_VETO.

Checks:
  1. Zero Persian/Arabic characters across source, scripts, and docs.
  2. Zero non-ASCII characters in source code (.mq5, .mqh, .py).
  3. Zero DLL imports (#import), WebRequest calls, or dashed-line UI helpers.
  4. Zero AI-tell comment phrases or hardcoded local paths/usernames.
  5. Exact locked brand palette tokens present in QVT_Types.mqh.
  6. Python AST parse validation across tools/ and TEST/.
"""

from __future__ import annotations

import ast
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TEXT_EXTS = {".mq5", ".mqh", ".py", ".md", ".ini"}
CODE_EXTS = {".mq5", ".mqh", ".py"}

PERSIAN_RE = re.compile(r"[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]")
NON_ASCII_RE = re.compile(r"[^\x00-\x7F]")
DLL_RE = re.compile(r"(#import\b|\bWebRequest\s*\()")
DASH_UI_RE = re.compile(r"\b(DrawDashedHLine|DrawDashedRect)\b")
AI_RE = re.compile(
    r"\b(Step \d+:|CRITICAL:|IMPORTANT:|NOTE:|Ensure everything|Handle edge case|"
    r"Fixed bug from|ZERO silent|gracefully|rock-solid|institutional-grade|"
    r"unforgettable|bulletproof|seamless|game-changer|effortlessly|crystal-clear|battle-tested)\b",
    re.IGNORECASE,
)
LOCAL_PATH_RE = re.compile(r"([A-Za-z]:\\(?:Quantium|Users|Program Files)\\)", re.IGNORECASE)
SECRET_RE = re.compile(r"(api[_-]?key|secret[_-]?key|password|private[_-]?key)\s*[:=]\s*['\"][^'\"]{8,}['\"]", re.IGNORECASE)

REQUIRED_PALETTE_TOKENS = [
    "C'44,51,64'",     # #2c3340
    "C'31,37,46'",     # #1f252e
    "C'233,239,243'",  # #e9eff3
    "C'252,102,20'",   # #fc6614
    "C'213,81,37'",    # #d55125
    "C'250,241,232'",  # #faf1e8
    "C'74,184,102'",   # #4ab866
    "C'217,79,79'",    # #d94f4f
    "C'241,228,214'",  # #f1e4d6
    "C'255,250,244'",  # #fffaf4
    "C'85,96,110'",    # #55606e
    "C'154,168,184'",  # #9aa8b8
]


def scan_repo(root: Path = ROOT) -> dict:
    res: dict = {
        "persian_hits": [],
        "non_ascii_code_hits": [],
        "dll_or_webreq_hits": [],
        "dashed_ui_hits": [],
        "ai_tell_hits": [],
        "local_path_hits": [],
        "secret_hits": [],
        "missing_palette_tokens": [],
        "python_ast_errors": [],
        "fpt_under_10": [],
    }

    self_path = Path(__file__).resolve()

    for p in sorted(root.rglob("*")):
        if not p.is_file() or p.suffix.lower() not in TEXT_EXTS:
            continue
        if p.resolve() == self_path:
            continue
        if "__pycache__" in p.parts or ".pytest_cache" in p.parts:
            continue

        rel = str(p.relative_to(root))
        text = p.read_text(encoding="utf-8", errors="ignore")
        lines = text.splitlines()

        for idx, line in enumerate(lines, 1):
            if PERSIAN_RE.search(line):
                res["persian_hits"].append(f"{rel}:{idx}")
            if p.suffix.lower() in CODE_EXTS and NON_ASCII_RE.search(line):
                res["non_ascii_code_hits"].append(f"{rel}:{idx}: {line.strip()[:80]}")
            if p.suffix.lower() in {".mq5", ".mqh"}:
                if DLL_RE.search(line):
                    res["dll_or_webreq_hits"].append(f"{rel}:{idx}")
                if DASH_UI_RE.search(line):
                    res["dashed_ui_hits"].append(f"{rel}:{idx}")
            if AI_RE.search(line):
                # Allow documented test assertions inside TEST/
                if p.parts and "TEST" not in p.parts:
                    res["ai_tell_hits"].append(f"{rel}:{idx}: {line.strip()[:80]}")
            if LOCAL_PATH_RE.search(line) and "TEST" not in p.parts:
                res["local_path_hits"].append(f"{rel}:{idx}: {line.strip()[:80]}")
            if SECRET_RE.search(line):
                res["secret_hits"].append(f"{rel}:{idx}")

        if p.suffix.lower() == ".py":
            try:
                ast.parse(text, filename=rel)
            except SyntaxError as exc:
                res["python_ast_errors"].append(f"{rel}:{exc.lineno}: {exc.msg}")

    types_path = root / "MQL5" / "Include" / "QuantiumVeto" / "QVT_Types.mqh"
    if types_path.exists():
        types_txt = types_path.read_text(encoding="utf-8")
        res["missing_palette_tokens"] = [t for t in REQUIRED_PALETTE_TOKENS if t not in types_txt]
    else:
        res["missing_palette_tokens"] = list(REQUIRED_PALETTE_TOKENS)

    ui_path = root / "MQL5" / "Include" / "QuantiumVeto" / "QVT_ConsoleUI.mqh"
    if ui_path.exists():
        ui_txt = ui_path.read_text(encoding="utf-8")
        for m in re.finditer(r"FPt\(\s*([0-9]+(?:\.[0-9]+)?)", ui_txt):
            if float(m.group(1)) < 10.0:
                res["fpt_under_10"].append(m.group(0))

    res["passed"] = all(len(v) == 0 for k, v in res.items() if isinstance(v, list))
    return res


def main() -> int:
    result = scan_repo(ROOT)
    print(json.dumps(result, indent=2))
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
