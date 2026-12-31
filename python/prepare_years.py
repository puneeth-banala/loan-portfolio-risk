"""Check and compress the 2018, 2021 and 2022 sample files for Snowflake.

Put this file in the loan-risk-project folder, then run:
    py prepare_years.py

It finds the .txt files inside the sample_2018, sample_2021 and sample_2022
folders, checks them, and writes smaller .gz copies into a new folder called
upload_to_snowflake. Your original files are not changed.
"""
import gzip
from collections import Counter
from pathlib import Path

FOLDER = Path(__file__).resolve().parent
OUTPUT = FOLDER / "upload_to_snowflake"
YEARS = [2018, 2021, 2022]
EXPECTED_COLUMNS = {"orig": 31, "perf": 35}
LIMIT_MB = 250


def find_file(name):
    matches = [p for p in FOLDER.rglob(name) if p.is_file()]
    return matches[0] if matches else None


def prepare(source, kind):
    target = OUTPUT / (source.name + ".gz")
    rows = 0
    widths = Counter()
    with open(source, "rb") as reader, gzip.open(target, "wb", compresslevel=6) as writer:
        for line in reader:
            rows += 1
            widths[line.count(b"|") + 1] += 1
            writer.write(line)

    size_mb = target.stat().st_size / (1024 * 1024)
    good = set(widths) == {EXPECTED_COLUMNS[kind]} and size_mb < LIMIT_MB
    print(f"{source.name:<24} rows: {rows:>10,}   columns: {dict(widths)}   "
          f"compressed: {size_mb:6.1f} MB   {'OK' if good else 'CHECK THIS'}")
    return good


def main():
    OUTPUT.mkdir(exist_ok=True)
    good_files = 0
    for year in YEARS:
        for kind in ("orig", "perf"):
            name = f"sample_{kind}_{year}.txt"
            source = find_file(name)
            if source is None:
                print(f"{name:<24} NOT FOUND")
                continue
            print(f"Working on {name} ...", end="\r", flush=True)
            good_files += prepare(source, kind)

    print()
    if good_files == 6:
        print("All 6 files are ready in the upload_to_snowflake folder.")
    else:
        print(f"Only {good_files} of 6 files are OK. Do not upload yet. Send this output to Claude.")


main()
