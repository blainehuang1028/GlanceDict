"""Trim ECDICT (https://github.com/skywind3000/ECDICT, MIT) into the bundled SQLite.

Usage: python3 -I tools/build_ecdict.py <ecdict.csv> <out.sqlite> [max_rank]

Keeps entries that have a Chinese translation and appear in the BNC or
contemporary-corpus frequency lists within max_rank (default 60000), plus
every inflected form listed in a kept entry's exchange field so lookups of
"went" still work offline. Only word, phonetic, translation, definition and
exchange are stored.
"""
import csv
import sqlite3
import sys

csv_path, out_path = sys.argv[1], sys.argv[2]
max_rank = int(sys.argv[3]) if len(sys.argv) > 3 else 60000

rows = {}
with open(csv_path, encoding="utf-8", newline="") as f:
    for row in csv.DictReader(f):
        word = row["word"].strip()
        if word and row["translation"].strip():
            rows[word.lower()] = row


def rank(row):
    ranks = [int(r) for r in (row["bnc"], row["frq"]) if r and r != "0"]
    return min(ranks) if ranks else None


kept = {k for k, r in rows.items() if (rank(r) or max_rank + 1) <= max_rank and " " not in k}
for key in list(kept):
    for item in rows[key]["exchange"].split("/"):
        if ":" in item:
            form = item.split(":", 1)[1].lower()
            if form in rows:
                kept.add(form)

db = sqlite3.connect(out_path)
db.execute("DROP TABLE IF EXISTS entries")
db.execute(
    "CREATE TABLE entries (word TEXT PRIMARY KEY COLLATE NOCASE, phonetic TEXT, "
    "translation TEXT, definition TEXT, exchange TEXT) WITHOUT ROWID"
)
db.executemany(
    "INSERT OR REPLACE INTO entries VALUES (?,?,?,?,?)",
    (
        (rows[k]["word"], rows[k]["phonetic"], rows[k]["translation"], rows[k]["definition"], rows[k]["exchange"])
        for k in sorted(kept)
    ),
)
db.commit()
db.execute("VACUUM")
db.close()
print(f"kept {len(kept)} entries -> {out_path}")
