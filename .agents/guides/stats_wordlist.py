#!/usr/bin/env python3
"""Count concepts in user-selected wordlist directories.

This utility deliberately has no built-in stage, wordlist, or reference source.
Pass the live targets explicitly so repository reorganizations do not change its
meaning.
"""

import argparse
import csv
import re
from pathlib import Path


def count_concepts(directory: Path):
    all_concepts = set()
    by_file = {}

    for path in sorted(directory.glob("*.md")):
        concepts = set()
        text = path.read_text(encoding="utf-8")

        for raw_line in text.splitlines():
            line = raw_line.strip()
            if not line or line.startswith(("※", "`")):
                continue
            if "，" not in line and "[[" not in line:
                continue

            for part in line.lstrip("- \t").split("，"):
                item = part.strip()
                if not item or "※" in item:
                    continue
                item = re.sub(r"\[\[[^\]]+\]\]", "", item).strip()
                item = re.sub(r"[（(][^)）]*[)）]", "", item).strip()
                if item:
                    concepts.add(item)

        by_file[path.name] = len(concepts)
        all_concepts.update(concepts)

    return len(all_concepts), by_file


def count_rows(path: Path):
    delimiter = "\t" if path.suffix.lower() == ".tsv" else ","
    with path.open(encoding="utf-8", newline="") as handle:
        return sum(1 for _ in csv.DictReader(handle, delimiter=delimiter))


def parse_reference(value: str):
    if "=" not in value:
        raise argparse.ArgumentTypeError("reference must be LABEL=PATH")
    label, raw_path = value.split("=", 1)
    if not label.strip() or not raw_path.strip():
        raise argparse.ArgumentTypeError("reference must be LABEL=PATH")
    return label.strip(), Path(raw_path.strip())


def main():
    parser = argparse.ArgumentParser(
        description="Count concepts in explicitly selected live wordlists."
    )
    parser.add_argument(
        "wordlist_dirs",
        nargs="+",
        type=Path,
        help="One or more directories containing Markdown wordlists.",
    )
    parser.add_argument(
        "--reference",
        action="append",
        default=[],
        type=parse_reference,
        metavar="LABEL=PATH",
        help="Optional CSV/TSV reference inventory; repeat as needed.",
    )
    args = parser.parse_args()

    grand_total = 0
    for directory in args.wordlist_dirs:
        total, files = count_concepts(directory)
        print(f"=== {directory} ===")
        for name, count in files.items():
            print(f"  {count:4d}  {name}")
        print(f"  total: {total}")
        grand_total += total

    if args.reference:
        print("\n=== references ===")
        for label, path in args.reference:
            rows = count_rows(path)
            print(f"  {label}: {rows}")
            if rows:
                print(f"  selected wordlists / {label}: {grand_total * 100 // rows}%")


if __name__ == "__main__":
    main()
