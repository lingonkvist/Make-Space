#!/usr/bin/env python3
"""
Build data/mage_scrolls.lua from the game's item tables.

The untranslated scrolls a Mage deciphers with Comprehension ("Scroll: DOST OREM")
all carry the same description in the item data. MakeSpace uses the list to say what
they are, since nothing in an item's fields does. Re-run it when a new Forever
build ships.

Usage:
    python3 tools/build_mage_scrolls.py
    python3 tools/build_mage_scrolls.py --build 1.60.1.71037
    python3 tools/build_mage_scrolls.py --selftest

Reads tools/source/<build>/ItemSparse.csv (wago.tools DB2 export). Stops without
writing when the columns it needs are missing or no scroll is found.

Requirements: Python 3.8+, stdlib only.
"""

import argparse
import csv
import os
import sys

DESCRIPTION = "A Mage can decipher this with their Comprehension skill."
HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_BUILD = "1.60.1.71037"


def find_scrolls(rows):
    """rows: list of dicts with ID, Description_lang, Display_lang. -> [(id, name)]"""
    found = []
    for row in rows:
        if row.get("Description_lang", "").strip() == DESCRIPTION:
            found.append((int(row["ID"]), row["Display_lang"]))
    return sorted(found)


def lua_text(scrolls, build):
    lines = [
        "-- MakeSpace: the untranslated scrolls a Mage deciphers with Comprehension",
        "-- Generated from wago.tools DB2 build %s. Do not edit by hand." % build,
        "-- %d items." % len(scrolls),
        "",
        "MakeSpace      = MakeSpace or {}",
        "MakeSpace.Data = MakeSpace.Data or {}",
        "",
        "MakeSpace.Data.MageScrolls = {",
    ]
    for item_id, name in scrolls:
        lines.append('  [%d] = "%s",' % (item_id, name.replace('"', '\\"')))
    lines.append("}")
    return "\n".join(lines) + "\n"


def selftest():
    rows = [
        {"ID": "2", "Description_lang": DESCRIPTION, "Display_lang": "Scroll: B"},
        {"ID": "1", "Description_lang": DESCRIPTION, "Display_lang": "Scroll: A"},
        {"ID": "3", "Description_lang": "Something else", "Display_lang": "Other"},
    ]
    assert find_scrolls(rows) == [(1, "Scroll: A"), (2, "Scroll: B")]
    text = lua_text(find_scrolls(rows), "x")
    assert '[1] = "Scroll: A",' in text and "Other" not in text
    print("selftest ok")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--build", default=DEFAULT_BUILD)
    parser.add_argument("--selftest", action="store_true")
    args = parser.parse_args()
    if args.selftest:
        selftest()
        return
    path = os.path.join(HERE, "source", args.build, "ItemSparse.csv")
    with open(path, encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        missing = [c for c in ("ID", "Description_lang", "Display_lang") if c not in (reader.fieldnames or [])]
        if missing:
            sys.exit("ItemSparse.csv has no column %s; it has: %s" % (", ".join(missing), reader.fieldnames))
        scrolls = find_scrolls(list(reader))
    if not scrolls:
        sys.exit("No scroll with the Comprehension description was found; nothing written.")
    out = os.path.join(HERE, "..", "data", "mage_scrolls.lua")
    with open(out, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(lua_text(scrolls, args.build))
    print("wrote %d scrolls to data/mage_scrolls.lua" % len(scrolls))


if __name__ == "__main__":
    main()
