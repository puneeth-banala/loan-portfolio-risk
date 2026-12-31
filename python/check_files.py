"""Day 1 check for the loan risk project.

Put this file in the loan-risk-project folder, next to the two .txt files, then run:
    py check_files.py

It only reads the files. It changes nothing.
"""
from collections import Counter
from pathlib import Path

FOLDER = Path(__file__).resolve().parent
FILES = ["sample_orig_2019.txt", "sample_perf_2019.txt"]


def check(path):
    rows = 0
    widths = Counter()
    first = None
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            parts = line.rstrip("\r\n").split("|")
            if first is None:
                first = parts
            rows += 1
            widths[len(parts)] += 1

    print("=" * 60)
    print(path.name)
    print(f"Rows: {rows:,}")
    print("Columns per row (columns: how many rows):", dict(widths))
    if first is None:
        print("This file is empty.")
        return
    print("First row, column by column:")
    for number, value in enumerate(first, start=1):
        print(f"  {number:>2}: {value if value.strip() else '(blank)'}")


for name in FILES:
    file = FOLDER / name
    if file.exists():
        check(file)
    else:
        print(f"Not found: {name}. Keep this script in the same folder as the .txt files.")
