#!/usr/bin/env python3
"""Build a searchable Gutenberg metadata snapshot from its official CSV export."""
import argparse
import csv
import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import sqlite3
import urllib.request

CATALOG_URL = "https://www.gutenberg.org/cache/epub/feeds/pg_catalog.csv"


def build_index(csv_bytes, destination):
    rows = csv.DictReader(io.StringIO(csv_bytes.decode("utf-8-sig")))
    required = {"Text#", "Type", "Title", "Authors", "Language", "Subjects", "Bookshelves"}
    if not required.issubset(rows.fieldnames or []):
        raise ValueError("The Gutenberg CSV schema changed. Inspect the export before rebuilding.")
    destination = Path(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_suffix(".building")
    temporary.unlink(missing_ok=True)
    db = sqlite3.connect(temporary)
    try:
        db.execute("PRAGMA user_version = 1")
        db.execute("CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
        db.execute("CREATE TABLE books (id INTEGER PRIMARY KEY, title TEXT NOT NULL, authors TEXT NOT NULL, languages TEXT NOT NULL, subjects TEXT NOT NULL)")
        db.execute("CREATE VIRTUAL TABLE search USING fts5(title, authors, subjects, content='books', content_rowid='id', tokenize='unicode61 remove_diacritics 2')")
        count = 0
        for row in rows:
            if row["Type"] != "Text" or not row["Text#"].isdigit() or not row["Title"].strip():
                continue
            identifier = int(row["Text#"])
            if identifier <= 0:
                continue
            title = " ".join(row["Title"].split())
            subjects = "; ".join(v for v in [row["Subjects"], row["Bookshelves"]] if v)
            db.execute("INSERT INTO books VALUES (?,?,?,?,?)", (identifier, title, row["Authors"], row["Language"], subjects))
            count += 1
        if not count:
            raise ValueError("The Gutenberg export contained no text editions.")
        db.execute("INSERT INTO search(search) VALUES ('rebuild')")
        db.execute("INSERT INTO search(search) VALUES ('optimize')")
        metadata = {"source": CATALOG_URL, "generated": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                    "count": str(count), "sha256": hashlib.sha256(csv_bytes).hexdigest()}
        db.executemany("INSERT INTO metadata VALUES (?,?)", metadata.items())
        db.commit()
        db.execute("VACUUM")
        if db.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
            raise ValueError("The generated SQLite index failed its integrity check.")
    except BaseException:
        db.close()
        temporary.unlink(missing_ok=True)
        raise
    db.close()
    os.replace(temporary, destination)
    destination.chmod(0o644)
    return metadata


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--csv", type=Path, help="Use a previously downloaded official export")
    parser.add_argument("--output", type=Path, default=Path("Folio/CatalogData/Gutenberg.sqlite"))
    args = parser.parse_args()
    if args.csv:
        data = args.csv.read_bytes()
    else:
        request = urllib.request.Request(CATALOG_URL, headers={"User-Agent": "Folio/1.6 (https://github.com/darsh-0099/folio)"})
        with urllib.request.urlopen(request, timeout=90) as response:
            data = response.read(80_000_001)
        if len(data) > 80_000_000:
            raise ValueError("The catalog exceeded its expected maximum size.")
    print(json.dumps(build_index(data, args.output), indent=2))


if __name__ == "__main__":
    main()
