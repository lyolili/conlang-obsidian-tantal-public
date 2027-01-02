#!/usr/bin/env python3
"""Read-only lint checker for Conlang passage translations (Proto & Classic).

Usage:
    python .agents/guides/lint_passage.py <file-or-dir> [--stage auto|proto|classic] [--check-vocab] [--json]

Strictly read-only: never modifies any passage or dictionary file.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Dict, List, Set, Tuple

ROOT = Path(__file__).resolve().parents[2]
PROTO_DICT_DIR = ROOT / "Proto词典" / "@词典"
CLASSIC_DICT_DIR = ROOT / "Classic词典" / "@词典"

# Special characters that strongly indicate conlang lines (not English/Latin/Greek/Chinese).
# Note: use '\u0304' (combining macron) instead of literal 'w̄' so plain ASCII 'w' is NOT included.
CONLANG_CHARS = set("ηψζþðźćśñńņāēīōū\u0304")
# Exclude conlang's three Greek-origin letters (η, ψ, ζ) when detecting real Greek source lines.
NON_CONLANG_GREEK_RE = re.compile(r"[\u0370-\u03b5\u03b8-\u03c7\u03c9-\u03ff\u1f00-\u1fff]")
CJK_RE = re.compile(r"[\u4e00-\u9fff\u3040-\u30ff\uac00-\ud7af]")
CYRILLIC_RE = re.compile(r"[\u0400-\u04ff]")

# Mechanical error patterns on conlang lines.
SPACE_BEFORE_HM_RE = re.compile(r"(?<=\S)[ \t]+(hη̄|yη̄)\b")
APOS_BEFORE_HM_RE = re.compile(r"'(hη̄|yη̄)\b")
DOUBLE_HM_RE = re.compile(r"hη̄hη̄")
ANALYSIS_SYMBOL_RE = re.compile(r"(?:\b[+-0][A-FO][✓✗%]?|!!|\^[\^]|~[~])")

# Suspected stranded single-letter case particles in mid-clause.
# Excludes start-of-line, after punctuation/colon/semicolon, and legal 'e ce'/'w ce' openings.
STRANDED_PARTICLE_RE = re.compile(
    r"(?<![^\s])([aiuwoeη])(?=[ \t]+(?!ce\b|te\b)[^\s,.;:!?\")\]])"
)

# Tokenization for simple dictionary lookup checks.
WORD_TOKEN_RE = re.compile(r"[A-Za-zηψζþðźćśñńņāēīōū\u0304']+")

# Short & long vowel maps from Classic语法/格征/征位变化规则.md
LONG_MAP = {"a": "ā", "e": "ē", "i": "ī", "o": "ō", "u": "ū", "w": "w̄", "η": "η̄"}
ALL_VOWELS_SINGLE = set("aeiouwηāēīōū")
ALL_CONSONANTS = set("bcdfghjklmnpqrstvxyzþðźćśñńņψζ")

# Contraction table outcomes (for checking WRONG contraction on single-beat CV/CCV/CVV words).
# Maps base final vowel -> set of contracted endings that differ from legal direct-attach forms.
CONTRACTION_TABLE: Dict[str, Dict[str, str]] = {
    "a": {"a": "a", "i": "e", "w": "w", "u": "o", "e": "ā", "o": "w̄"},
    "w": {"a": "a", "i": "e", "w": "w", "u": "o", "e": "ā", "o": "w̄"},
    "i": {"a": "e", "i": "i", "w": "o", "u": "u", "e": "ē", "o": "ō"},
    "u": {"a": "e", "i": "i", "w": "o", "u": "u", "e": "ē", "o": "ō"},
    "e": {"a": "ā", "i": "ē", "w": "w̄", "u": "ō", "e": "e", "o": "o"},
    "o": {"a": "ā", "i": "ē", "w": "w̄", "u": "ō", "e": "e", "o": "o"},
    "η": {"a": "a", "i": "i", "w": "w", "u": "u", "e": "e", "o": "o"},
    "ā": {"a": "a", "i": "ē", "w": "w̄", "u": "ō", "e": "ā", "o": "o"},
    "w̄": {"a": "ā", "i": "ē", "w": "w", "u": "ō", "e": "e", "o": "w̄"},
    "ī": {"a": "e", "i": "i", "w": "ō", "u": "ū", "e": "ē", "o": "u"},
    "ū": {"a": "ē", "i": "ī", "w": "o", "u": "u", "e": "i", "o": "ō"},
    "ē": {"a": "ā", "i": "i", "w": "w̄", "u": "ō", "e": "e", "o": "o"},
    "ō": {"a": "ā", "i": "ē", "w": "w̄", "u": "u", "e": "e", "o": "o"},
    "η̄": {"a": "ā", "i": "ī", "w": "w̄", "u": "ū", "e": "ē", "o": "ō"},
}


def tokenize_phonemes(word: str) -> List[str]:
    """Split a word into grapheme units keeping combining macron attached (w̄, η̄)."""
    units: List[str] = []
    i = 0
    while i < len(word):
        ch = word[i]
        if i + 1 < len(word) and word[i + 1] == "\u0304":
            units.append(ch + "\u0304")
            i += 2
        else:
            units.append(ch)
            i += 1
    return units


def is_vowel_unit(u: str) -> bool:
    return u in ("w̄", "η̄") or u in ALL_VOWELS_SINGLE


def load_dict_words(dict_dir: Path) -> Set[str]:
    words: Set[str] = set()
    if not dict_dir.exists():
        return words
    for p in dict_dir.rglob("*.md"):
        stem = p.stem.strip()
        if not stem or stem.startswith("%"):
            continue
        # Strip leading/trailing affix hyphens for rough matching
        words.add(stem.strip("-"))
    return words


def parse_single_beat_open(word: str) -> Tuple[str, str] | None:
    """Return (stem, final_vowel_unit) if word is a CV / CCV / CVV single-beat open-final word."""
    units = tokenize_phonemes(word)
    if len(units) < 2 or len(units) > 3:
        return None
    if not is_vowel_unit(units[-1]):
        return None
    # CV: [C, V]
    if len(units) == 2 and units[0] in ALL_CONSONANTS:
        return units[0], units[1]
    # CCV: [C, C, V]
    if len(units) == 3 and units[0] in ALL_CONSONANTS and units[1] in ALL_CONSONANTS:
        return units[0] + units[1], units[2]
    # CVV: [C, V, V]
    if len(units) == 3 and units[0] in ALL_CONSONANTS and is_vowel_unit(units[1]):
        return units[0] + units[1], units[2]
    return None


def build_wrong_single_beat_map(words: Set[str]) -> Dict[str, Tuple[str, str]]:
    """Map mistakenly lengthened or contracted single-beat open-final forms to (base, reason)."""
    bad: Dict[str, Tuple[str, str]] = {}
    for w in words:
        parsed = parse_single_beat_open(w)
        if not parsed:
            continue
        stem, v = parsed
        # Legal direct-attach outputs for single-beat open-final words:
        legal_forms = {w}
        for p in ("a", "i", "w", "u", "e", "o"):
            if v == p:
                legal_forms.add(w)
            else:
                legal_forms.add(w + p)

        # 1. Wrong same-vowel lengthening for short-vowel open-final words (e.g. zda -> zdā)
        if v in LONG_MAP:
            lengthened = stem + LONG_MAP[v]
            if lengthened not in words and lengthened not in legal_forms:
                bad[lengthened] = (w, "同元音误拉长，单拍开尾词按原型处理")

        # 2. Wrong multi-beat vowel contraction (e.g. qo -> qw̄, nw̄ -> nā, ðū -> ðē)
        if v in CONTRACTION_TABLE:
            for particle, contracted_v in CONTRACTION_TABLE[v].items():
                wrong_form = stem + contracted_v
                if wrong_form in words or wrong_form in legal_forms:
                    continue
                expected = w if v == particle else (w + particle)
                bad[wrong_form] = (
                    w,
                    f"单拍开尾词不参与缩合，接格助词 '{particle}' 应为 '{expected}'",
                )

        # 3. Wrong long-vowel ending directly attached to a single-beat open-final word (e.g. nw̄ā, ðūē)
        for lv in ("ā", "ē", "ī", "ō", "ū", "w̄", "η̄"):
            wrong_form = w + lv
            if wrong_form in words or wrong_form in legal_forms:
                continue
            bad[wrong_form] = (
                w,
                "单拍开尾词不参与缩合，不应在词尾后再接长元音格尾",
            )
    return bad


def classify_conlang_lines(path: Path, stage_opt: str) -> List[Tuple[int, str, str]]:
    """Extract candidate (line_no, stage, text) from a markdown passage file.

    Supports both:
    - Proto世界语篇: pairs of '#### ' lines where the first conlang line is Proto and second is Classic
    - Classic世界语篇 / 歌曲: '#### ' lines that look like conlang (not CJK/Greek/Cyrillic/plain English)
    """
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    is_proto_folder = "Proto世界语篇" in path.parts

    # Skip YAML frontmatter
    idx = 0
    if lines and lines[0].strip() == "---":
        idx = 1
        while idx < len(lines) and lines[idx].strip() != "---":
            idx += 1
        idx += 1

    results: List[Tuple[int, str, str]] = []
    block_conlang: List[Tuple[int, str]] = []

    def flush_block() -> None:
        nonlocal block_conlang
        if not block_conlang:
            return
        if len(block_conlang) >= 2:
            # Project convention: when two conlang lines appear in a sentence block,
            # the first is Proto and the second is Classic.
            proto_lno, proto_txt = block_conlang[-2]
            classic_lno, classic_txt = block_conlang[-1]
            if stage_opt in ("auto", "proto"):
                results.append((proto_lno, "proto", proto_txt))
            if stage_opt in ("auto", "classic"):
                results.append((classic_lno, "classic", classic_txt))
        else:
            inferred = "proto" if (is_proto_folder and stage_opt == "auto") else (
                stage_opt if stage_opt != "auto" else "classic"
            )
            for lno, txt in block_conlang:
                results.append((lno, inferred, txt))
        block_conlang = []

    for i in range(idx, len(lines)):
        raw = lines[i]
        stripped = raw.strip()
        if stripped.startswith("### "):
            flush_block()
            continue
        if not stripped.startswith("#### "):
            continue
        body = stripped[5:].strip()
        if not body:
            continue
        if CJK_RE.search(body) or CYRILLIC_RE.search(body) or len(NON_CONLANG_GREEK_RE.findall(body)) >= 2:
            continue
        # Heuristic: skip likely English/Latin lines (many common English stopwords or Latin diacritics? No, rely on conlang chars or position)
        lower_words = re.findall(r"[a-z]+", body.lower())
        eng_hits = sum(
            1
            for w in lower_words
            if w in {
                "the", "and", "of", "to", "in", "that", "is", "was", "for", "with",
                "his", "her", "their", "they", "you", "your", "from", "this", "not",
                "are", "were", "will", "would", "have", "has", "had", "into", "when",
            }
        )
        if eng_hits >= 1 and not any(ch in CONLANG_CHARS for ch in body):
            continue
        # Skip plain Latin source lines (contain macrons on Latin words without any conlang-specific letters like ηψζþðźćśñńņw̄)
        classic_only_chars = set("ηψζþðźćśñńņ")
        latin_hits = sum(
            1
            for w in lower_words
            if w in {"est", "et", "non", "cum", "sed", "ad", "ex", "ut", "quam", "quae", "quod", "aut", "nec", "si"}
        )
        if latin_hits >= 2 and not any(ch in classic_only_chars for ch in body):
            continue
        block_conlang.append((i + 1, body))

    flush_block()
    return results


def lint_file(
    path: Path,
    stage_opt: str,
    check_vocab: bool,
    proto_words: Set[str],
    classic_words: Set[str],
    wrong_lengthened: Dict[str, str],
) -> List[Dict[str, object]]:
    findings: List[Dict[str, object]] = []
    entries = classify_conlang_lines(path, stage_opt)

    for lno, stage, text in entries:
        def add(severity: str, rule: str, match: str, hint: str) -> None:
            findings.append({
                "file": str(path.relative_to(ROOT)).replace("\\", "/"),
                "line": lno,
                "stage": stage,
                "severity": severity,
                "rule": rule,
                "match": match,
                "hint": hint,
            })

        # 1. Space before hη̄ / yη̄
        for m in SPACE_BEFORE_HM_RE.finditer(text):
            add("ERROR", "hη̄-spacing", m.group(0), "定语化标记 hη̄/yη̄ 须紧贴前词书写，不留空格")

        # 2. Apostrophe before hη̄ / yη̄
        for m in APOS_BEFORE_HM_RE.finditer(text):
            add("ERROR", "apos-before-hη̄", m.group(0), "hη̄/yη̄ 不是格助词，专名后直连不加 '（Classic语法/格征/征位.md）")

        # 3. Double hη̄hη̄
        for m in DOUBLE_HM_RE.finditer(text):
            add("ERROR", "double-hη̄", m.group(0), "相邻双定标需查定语化标记规则（Classic语法/演化历史/语法演化/定语化标记.md）")

        # 4. Analysis symbols leaked into translation
        for m in ANALYSIS_SYMBOL_RE.finditer(text):
            add("ERROR", "analysis-symbol", m.group(0), "语篇译文不得混入语法笔记分析符号（Conlang语篇/%说明/篇章格式.md）")

        # 5. Stranded single-letter case particle
        # Proto allows separated single-letter case particles; only check Classic.
        if stage == "classic":
            for m in STRANDED_PARTICLE_RE.finditer(text):
                start = m.start()
                prefix = text[:start].rstrip()
                # Skip legitimate start of sentence/clause/after punctuation
                if not prefix or prefix[-1] in ",.;:!?\"'(":
                    continue
                # Skip 'a' or 'e' etc. right after closing quote or standalone exclamation
                token = m.group(1)
                ctx = text[max(0, start - 10): min(len(text), m.end() + 12)]
                add("WARN", "stranded-particle", ctx.strip(), f"疑有游离单字母格助词 '{token}'，请核对前词征尾缩合")

            # 6. Mistakenly lengthened or contracted single-beat open-final words (e.g. zdā, nw̄ā, ðūē, qw̄)
            for m in WORD_TOKEN_RE.finditer(text):
                raw_tok = m.group(0)
                tok = raw_tok.strip("'")
                if tok in wrong_lengthened:
                    base, reason = wrong_lengthened[tok]
                    add("ERROR", "single-beat-contraction", raw_tok, f"'{base}'：{reason}（征位变化规则.md）")

        # 7. Cross-stage exclusive vocab hint (only when --check-vocab is enabled)
        if check_vocab and proto_words and classic_words:
            proto_only = proto_words - classic_words
            classic_only = classic_words - proto_words
            for m in WORD_TOKEN_RE.finditer(text):
                tok = m.group(0).strip("'").lower()
                if len(tok) < 3:
                    continue
                if stage == "classic" and tok in proto_only:
                    add("WARN", "proto-only-word", tok, "该词形仅见于 Proto词典/@词典/，请核实 Classic 是否另有词形")
                elif stage == "proto" and tok in classic_only:
                    add("WARN", "classic-only-word", tok, "该词形仅见于 Classic词典/@词典/，请核实 Proto 是否另有词形")

    return findings


def main() -> int:
    parser = argparse.ArgumentParser(description="Read-only lint checker for Conlang passage translations.")
    parser.add_argument("target", help="Passage file or directory to inspect")
    parser.add_argument("--stage", choices=["auto", "proto", "classic"], default="auto")
    parser.add_argument("--check-vocab", action="store_true", help="Warn on tokens appearing only in the other stage's dictionary")
    parser.add_argument("--json", action="store_true", help="Output findings as JSON")
    args = parser.parse_args()

    target = Path(args.target)
    if not target.is_absolute():
        target = (Path.cwd() / target).resolve()
    if not target.exists():
        print(f"Path not found: {target}", file=sys.stderr)
        return 2

    files = [target] if target.is_file() else sorted(target.rglob("*.md"))
    proto_words = load_dict_words(PROTO_DICT_DIR)
    classic_words = load_dict_words(CLASSIC_DICT_DIR)
    wrong_lengthened = build_wrong_single_beat_map(classic_words)

    all_findings: List[Dict[str, object]] = []
    for f in files:
        if any(part.startswith("%") for part in f.parts):
            continue
        if f.name.endswith("索引.md"):
            continue
        all_findings.extend(
            lint_file(f, args.stage, args.check_vocab, proto_words, classic_words, wrong_lengthened)
        )

    errors = [x for x in all_findings if x["severity"] == "ERROR"]
    warns = [x for x in all_findings if x["severity"] == "WARN"]

    if args.json:
        print(json.dumps({"errors": len(errors), "warnings": len(warns), "findings": all_findings}, ensure_ascii=False, indent=2))
    else:
        for item in all_findings:
            print(
                f"[{item['severity']}] {item['file']}:{item['line']} ({item['stage']}) "
                f"[{item['rule']}] {item['match']} -> {item['hint']}"
            )
        print(f"\nChecked {len(files)} file(s): {len(errors)} error(s), {len(warns)} warning(s).")

    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
