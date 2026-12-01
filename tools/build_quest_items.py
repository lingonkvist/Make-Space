#!/usr/bin/env python3
"""Generate data/quest_items.lua from Questie's merged Forever quest database.

Maps every item ID that any quest asks for (as an objective, a starter, or a
required-but-untracked source item) to the list of quest IDs that use it.
The addon can then ask the game for quest names at runtime.

No external dependencies -- uses only Python stdlib.

Refreshing the data (new Forever content lives in QuestieDB's corrections, not
in the raw per-expansion files, so use the merged export):
    git clone https://github.com/Questie/QuestieDB
    cd QuestieDB
    ./tools/lua-binary/linux-x64/lua tools/export-forever.lua --include-authored
        (Windows: .\\tools\\lua-binary\\lua.exe tools/export-forever.lua --include-authored)
    cd ../MakeSpace
    python3 tools/build_quest_items.py \\
        --source ../QuestieDB/src/corrections/Forever/combined/foreverQuestDB.lua

The raw data/Forever/foreverQuestDB.lua is also accepted, but it lacks the
quests added since the Era data was converted.

Questie data is GPL-3.0.  The generated file carries that license forward.
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import textwrap
from collections import defaultdict
from pathlib import Path


# ---------------------------------------------------------------------------
# Questie quest-data field indices (1-based, matching Lua)
# ---------------------------------------------------------------------------
QUEST_NAME = 1
STARTED_BY = 2        # table: {creatureStart, objectStart, itemStart}
ITEM_START = 3        # sub-index within startedBy
QUEST_LEVEL = 5       # int: quest level (not reqLevel)
REQUIRED_RACES = 6    # int: race bitmask, 0 or nil = any race
REQUIRED_CLASSES = 7  # int: class bitmask, 0 or nil = any class

OBJECTIVES = 10       # table: {creature, object, item, reputation, ...}
ITEM_OBJECTIVE = 3    # sub-index within objectives

SOURCE_ITEM_ID = 11   # int: item provided by quest giver
ZONE_OR_SORT = 17     # int: positive = AreaID, negative = QuestSortID
REQUIRED_SKILL = 18   # table: {skillLine, value}, a profession the quest needs
REQUIRED_SOURCE_ITEMS = 21  # table: {itemID, ...}
QUEST_FLAGS = 23      # bitmask: 4096 daily, 32768 weekly, 65536 monthly
SPECIAL_FLAGS = 24    # bitmask: 1 = repeatable

# A quest with any of these can be done again, so finishing it once says
# nothing about whether its items are still wanted.
FLAG_DAILY = 4096
FLAG_WEEKLY = 32768
FLAG_MONTHLY = 65536
SPECIAL_REPEATABLE = 1


def is_repeatable(quest_flags: int | None, special_flags: int | None) -> bool:
    if quest_flags and quest_flags & (FLAG_DAILY | FLAG_WEEKLY | FLAG_MONTHLY):
        return True
    return bool(special_flags and special_flags & SPECIAL_REPEATABLE)


# ---------------------------------------------------------------------------
# Classic Era AreaID -> zone name mapping (from AreaTable)
# Only positive zoneOrSort values are real zones; negative = QuestSort categories.
# ---------------------------------------------------------------------------
AREA_ID_TO_ZONE: dict[int, str] = {
    1: "Dun Morogh",
    3: "Badlands",
    4: "Blasted Lands",
    8: "Swamp of Sorrows",
    9: "Northshire Valley",
    10: "Duskwood",
    11: "Wetlands",
    12: "Elwynn Forest",
    14: "Durotar",
    15: "Dustwallow Marsh",
    16: "Azshara",
    17: "The Barrens",
    19: "Zul'Gurub",
    25: "Blackrock Mountain",
    28: "Western Plaguelands",
    33: "Stranglethorn Vale",
    35: "Booty Bay",
    36: "Alterac Mountains",
    38: "Loch Modan",
    40: "Westfall",
    44: "Redridge Mountains",
    45: "Arathi Highlands",
    46: "Burning Steppes",
    47: "The Hinterlands",
    51: "Searing Gorge",
    85: "Tirisfal Glades",
    130: "Silverpine Forest",
    132: "Coldridge Valley",
    133: "Gnomeregan",
    139: "Eastern Plaguelands",
    141: "Teldrassil",
    148: "Darkshore",
    154: "Deathknell",
    188: "Shadowglen",
    209: "Shadowfang Keep",
    215: "Mulgore",
    220: "Red Cloud Mesa",
    221: "Camp Narache",
    267: "Hillsbrad Foothills",
    331: "Ashenvale",
    357: "Feralas",
    361: "Felwood",
    363: "Valley of Trials",
    400: "Thousand Needles",
    405: "Desolace",
    406: "Stonetalon Mountains",
    440: "Tanaris",
    490: "Un'Goro Crater",
    493: "Moonglade",
    618: "Winterspring",
    702: "Rut'theran Village",
    717: "The Stockade",
    718: "Wailing Caverns",
    719: "Blackfathom Deeps",
    722: "Razorfen Downs",
    796: "Scarlet Monastery",
    978: "Zul'Farrak",
    1116: "Feathermoon Stronghold",
    1377: "Silithus",
    1417: "Sunken Temple",
    1497: "Undercity",
    1517: "Uldaman",
    1519: "Stormwind City",
    1537: "Ironforge",
    1581: "The Deadmines",
    1583: "Blackrock Spire",
    1584: "Blackrock Depths",
    1637: "Orgrimmar",
    1638: "Thunder Bluff",
    1657: "Darnassus",
    1717: "Razorfen Kraul",
    1769: "Timbermaw Hold",
    1977: "Zul'Gurub",
    2017: "Stratholme",
    2057: "Scholomance",
    2079: "Alcaz Island",
    2100: "Maraudon",
    2159: "Onyxia's Lair",
    2257: "Deeprun Tram",
    2437: "Ragefire Chasm",
    2557: "Dire Maul",
    2597: "Alterac Valley",
    2677: "Blackwing Lair",
    2717: "Molten Core",
    2839: "Alterac Valley",
    3277: "Warsong Gulch",
    3358: "Arathi Basin",
    3428: "Ahn'Qiraj",
    3429: "Ruins of Ahn'Qiraj",
    3456: "Naxxramas",
    # Forever areas (names from the AreaTable symbols in Questie's zones enum).
    146: "Stonewrought Dam",
    131: "Kharanos",
    616: "Mount Hyjal",
    721: "Gnomeregan",
    1176: "Zul'Farrak",
    16544: "City of Dalaran",
    16560: "City of Dalaran",
    16591: "Riverglades",
    16593: "Zephras Isle",
    16606: "Darkspear Islands",
    16611: "Ruins of Lordaeron",
    16919: "The Hall of Thanes",
}


# ---------------------------------------------------------------------------
# Lua text parser (stdlib only)
# ---------------------------------------------------------------------------

def split_top_level(s: str) -> list[str]:
    """Split a string on commas at brace-depth 0, respecting strings."""
    fields: list[str] = []
    depth = 0
    quote = None          # the quote character that opened the current string
    escape = False
    start = 0

    for i, ch in enumerate(s):
        if escape:
            escape = False
            continue
        if ch == '\\' and quote:
            escape = True
            continue
        if quote:
            if ch == quote:
                quote = None
            continue
        if ch in ('"', "'"):
            quote = ch
            continue
        if ch == '{':
            depth += 1
        elif ch == '}':
            depth -= 1
        elif ch == ',' and depth == 0:
            fields.append(s[start:i].strip())
            start = i + 1

    tail = s[start:].strip()
    if tail:
        fields.append(tail)

    return fields


def parse_int(s: str) -> int | None:
    """Parse a bare integer from a field string, or None if nil/table/string."""
    s = s.strip()
    if s == 'nil' or s == '' or s.startswith('{') or s[0] in '"\'':
        return None
    try:
        return int(s)
    except ValueError:
        try:
            return int(float(s))
        except ValueError:
            return None


def extract_ints_flat(s: str) -> list[int]:
    """Extract all bare integers from a Lua table string."""
    return [int(m) for m in re.findall(r'\b(\d+)\b', s)]


def parse_quest_name(s: str) -> str | None:
    """Extract the string value from a quoted Lua string field."""
    m = re.match(r'^(["\'])((?:(?!\1)[^\\]|\\.)*)\1$', s.strip())
    if m:
        return re.sub(r'\\(.)', r'\1', m.group(2))
    return None


KEYED_ENTRY_RE = re.compile(r'^\[(\d+)\]\s*=\s*(.*)$', re.S)


def get_sub_field(field_str: str, sub_index: int) -> str | None:
    """Given a field that is itself a table, return its Nth sub-field (1-based).

    The merged Forever export skips nils with explicit keys ({[3]={...}}),
    so an entry may carry its own index; plain entries count up from there.
    """
    field_str = field_str.strip()
    if not field_str.startswith('{') or not field_str.endswith('}'):
        return None
    inner = field_str[1:-1].strip()
    if not inner:
        return None
    position = 0
    for entry in split_top_level(inner):
        keyed = KEYED_ENTRY_RE.match(entry.strip())
        if keyed:
            position = int(keyed.group(1))
            value = keyed.group(2).strip()
        else:
            position += 1
            value = entry
        if position == sub_index:
            return value
    return None


def extract_item_objectives(obj_field: str) -> list[int]:
    """Extract item IDs from the objectives.itemObjective field."""
    if not obj_field or obj_field.strip() == 'nil':
        return []
    obj_field = obj_field.strip()
    if not obj_field.startswith('{') or not obj_field.endswith('}'):
        return []
    inner = obj_field[1:-1].strip()
    if not inner:
        return []

    entries = split_top_level(inner)
    item_ids = []
    for entry in entries:
        entry = entry.strip()
        keyed = KEYED_ENTRY_RE.match(entry)
        if keyed:
            entry = keyed.group(2).strip()
        if entry == 'nil' or not entry.startswith('{'):
            continue
        entry_inner = entry[1:-1].strip() if entry.endswith('}') else ''
        if entry_inner:
            first = split_top_level(entry_inner)[0] if entry_inner else None
            if first:
                val = parse_int(first)
                if val and val > 0:
                    item_ids.append(val)
    return item_ids


# ---------------------------------------------------------------------------
# Extraction
# ---------------------------------------------------------------------------

# Race bits. Forever adds one new Alliance race (bit 32) and one new Horde
# race (bit 33) on top of the Classic eight, so a faction-wide quest carries
# 4294967373 (Alliance) or 8589934770 (Horde) instead of Classic's 77 / 178.
ALLIANCE_RACES = 0x1 | 0x4 | 0x8 | 0x40 | (1 << 32)
HORDE_RACES = 0x2 | 0x10 | 0x20 | 0x80 | (1 << 33)


# Race masks that name a whole faction (Classic's two, the Burning Crusade's two,
# and Forever's), which the faction code already says.
WHOLE_FACTION_MASKS = {77, 178, 1101, 690, ALLIANCE_RACES, HORDE_RACES}


def races_of(required_races: int | None) -> int | None:
    """The race mask when only some races of a faction can take the quest."""
    if not required_races or required_races in WHOLE_FACTION_MASKS:
        return None
    return required_races


def skill_of(required_skill: str | None) -> int | None:
    """The profession (skillLine ID) a quest needs, or None.

    Questie writes {skillLine, value}; the value is not kept, since a quest
    you can reach with the profession is still yours. An empty {} is no need.
    """
    if not required_skill:
        return None
    match = re.match(r"\{\s*(\d+)", required_skill.strip())
    return int(match.group(1)) if match else None


def classes_of(required_classes: int | None) -> int | None:
    """The class mask when only some classes can take the quest."""
    return required_classes if required_classes else None


def faction_of(required_races: int | None) -> str | None:
    """'A' or 'H' when only that faction's races can take the quest, else None.

    A quest limited to a few races of one faction (say Undead only) still
    counts for that faction. Anything open to both factions, or to a mix,
    is None.
    """
    if not required_races:
        return None
    if required_races & ~ALLIANCE_RACES == 0:
        return 'A'
    if required_races & ~HORDE_RACES == 0:
        return 'H'
    return None


# Raw QuestieDB file:    [123] = {...},
# Merged Forever export: quest[123]={...}
QUEST_LINE_RE = re.compile(r'^(?:quest)?\[(\d+)\]\s*=\s*\{(.+)\},?\s*$')


class QuestMeta:
    __slots__ = ('name', 'level', 'zone', 'faction', 'repeatable', 'classes', 'races', 'skill')

    def __init__(self, name: str | None, level: int | None, zone: str | None,
                 faction: str | None = None, repeatable: bool = False,
                 classes: int | None = None, races: int | None = None,
                 skill: int | None = None):
        self.skill = skill
        self.repeatable = repeatable
        self.classes = classes
        self.races = races
        self.name = name
        self.level = level
        self.zone = zone
        self.faction = faction


def parse_quests(source_path: Path) -> tuple[dict[int, list[str]], dict[int, QuestMeta]]:
    text = source_path.read_text(encoding='utf-8')

    match = re.search(r'\.questData\s*=\s*\[\[return\s*\{(.*)\}\s*\]\]', text, re.S)
    if match:
        data_block = match.group(1)
    elif re.search(r'^quest\[\d+\]\s*=', text, re.M):
        data_block = text      # merged export: one quest[id]={...} per line
    else:
        print(f"Error: no quest data found in {source_path}", file=sys.stderr)
        sys.exit(1)

    quests: dict[int, list[str]] = {}
    quest_meta: dict[int, QuestMeta] = {}

    for line in data_block.splitlines():
        line = line.strip()
        m = QUEST_LINE_RE.match(line)
        if not m:
            continue

        quest_id = int(m.group(1))
        fields_str = m.group(2)
        fields = split_top_level(fields_str)
        quests[quest_id] = fields

        name = None
        if fields:
            name = parse_quest_name(fields[0])

        level = None
        if len(fields) >= QUEST_LEVEL:
            level = parse_int(fields[QUEST_LEVEL - 1])

        zone = None
        if len(fields) >= ZONE_OR_SORT:
            zone_id = parse_int(fields[ZONE_OR_SORT - 1])
            if zone_id is not None and zone_id > 0:
                zone = AREA_ID_TO_ZONE.get(zone_id)

        faction = None
        races = None
        if len(fields) >= REQUIRED_RACES:
            race_mask = parse_int(fields[REQUIRED_RACES - 1])
            faction = faction_of(race_mask)
            races = races_of(race_mask)
        classes = None
        if len(fields) >= REQUIRED_CLASSES:
            classes = classes_of(parse_int(fields[REQUIRED_CLASSES - 1]))

        skill = None
        if len(fields) >= REQUIRED_SKILL:
            skill = skill_of(fields[REQUIRED_SKILL - 1])

        quest_flags = parse_int(fields[QUEST_FLAGS - 1]) if len(fields) >= QUEST_FLAGS else None
        special_flags = parse_int(fields[SPECIAL_FLAGS - 1]) if len(fields) >= SPECIAL_FLAGS else None

        quest_meta[quest_id] = QuestMeta(name, level, zone, faction,
                                         is_repeatable(quest_flags, special_flags),
                                         classes, races, skill)

    return quests, quest_meta


# Items a quest uses that the Questie data does not link to it. Hand-kept; the
# item is spent once the quest is done.
EXTRA_ITEM_QUESTS: dict[int, set[int]] = {
    268520: {95124},  # Lamora's Key: Admiral Lamora
    # Crystal Pylon User's Manual: handed out by Making Sense of It, and the pylons
    # work without it. Tying it to the quest lets the finished quest decide.
    11482: {4321},
}


def extract_item_quests(quests: dict[int, list[str]]) -> dict[int, set[int]]:
    item_quests: dict[int, set[int]] = defaultdict(set)

    for quest_id, fields in quests.items():
        def field(idx: int) -> str | None:
            if idx <= len(fields):
                f = fields[idx - 1].strip()
                return None if f == 'nil' else f
            return None

        started_by = field(STARTED_BY)
        if started_by:
            item_start = get_sub_field(started_by, ITEM_START)
            if item_start and item_start != 'nil':
                for item_id in extract_ints_flat(item_start):
                    if item_id > 0:
                        item_quests[item_id].add(quest_id)

        objectives = field(OBJECTIVES)
        if objectives:
            item_obj_field = get_sub_field(objectives, ITEM_OBJECTIVE)
            if item_obj_field and item_obj_field != 'nil':
                for item_id in extract_item_objectives(item_obj_field):
                    item_quests[item_id].add(quest_id)

        source_item_str = field(SOURCE_ITEM_ID)
        if source_item_str:
            source_item = parse_int(source_item_str)
            if source_item and source_item > 0:
                item_quests[source_item].add(quest_id)

        req_sources = field(REQUIRED_SOURCE_ITEMS)
        if req_sources and req_sources.startswith('{'):
            for item_id in extract_ints_flat(req_sources):
                if item_id > 0:
                    item_quests[item_id].add(quest_id)

    return item_quests


def extract_provided_only(quests: dict[int, list[str]]) -> set[int]:
    """Items a quest hands you that no quest ever asks for.

    A quest-giver's note, crate or parchment is useless once its quest is done.
    An item that is also an objective, a required item or a starter of any
    quest has other uses, so it is left out.
    """
    provided: set[int] = set()
    wanted: set[int] = set()
    for fields in quests.values():
        def field(idx: int) -> str | None:
            if idx <= len(fields):
                f = fields[idx - 1].strip()
                return None if f == 'nil' else f
            return None

        started_by = field(STARTED_BY)
        if started_by:
            item_start = get_sub_field(started_by, ITEM_START)
            if item_start and item_start != 'nil':
                wanted.update(i for i in extract_ints_flat(item_start) if i > 0)
        objectives = field(OBJECTIVES)
        if objectives:
            item_obj_field = get_sub_field(objectives, ITEM_OBJECTIVE)
            if item_obj_field and item_obj_field != 'nil':
                wanted.update(extract_item_objectives(item_obj_field))
        source_item_str = field(SOURCE_ITEM_ID)
        if source_item_str:
            source_item = parse_int(source_item_str)
            if source_item and source_item > 0:
                provided.add(source_item)
        req_sources = field(REQUIRED_SOURCE_ITEMS)
        if req_sources and req_sources.startswith('{'):
            wanted.update(i for i in extract_ints_flat(req_sources) if i > 0)
    return provided - wanted


# ---------------------------------------------------------------------------
# Lua output
# ---------------------------------------------------------------------------

FOOTER = "}\n"


def format_lua(item_quests: dict[int, set[int]],
               quest_meta: dict[int, QuestMeta],
               source_filename: str = "classicQuestDB.lua",
               comments: bool = False,
               provided_only: set[int] | None = None) -> str:
    """Format the item->questIDs map and quest info as Lua tables.

    comments adds a quest-name note after every line. They help when reading the
    file but the game ignores them and they are about 40% of its size, so they
    are off unless asked for (--comments).
    """
    quest_count = len({qid for qids in item_quests.values() for qid in qids})

    # Notice the 'f' prefix on the string, and the double braces {{ }} for Lua tables!
    lines = [textwrap.dedent(f"""\
        -- Generated by tools/build_quest_items.py from Questie's {source_filename}.
        -- Questie data is licensed under GPL-3.0.  See COPYING and source/ATTRIBUTION.md.
        --
        -- QuestItems: item ID -> {{questID, ...}}
        -- QuestInfo:  quest ID -> {{level, "zoneName", "name", faction, classes, races, skill}}
        --             for tooltips and filtering. faction is "A", "H" or nil for
        --             both; classes and races are bitmasks, set only when some
        --             classes or some races of a faction can take the quest.
        --             skill is the profession (skillLine ID) the quest needs, so
        --             a quest for a profession you do not have is left out.
        --
        -- RepeatableQuests: quest ID -> true for daily, weekly, monthly and
        --             repeatable quests. Finishing one says nothing about
        --             whether its items are still wanted.
        --
        -- QuestProvided: item ID -> true for items a quest hands you that no
        --             quest ever asks for (a giver's note, crate or parchment).
        --
        -- {len(item_quests)} items across {quest_count} quests.

        MakeSpace = MakeSpace or {{}}
        MakeSpace.Data = MakeSpace.Data or {{}}

        MakeSpace.Data.QuestItems = {{
    """)]

    for item_id in sorted(item_quests):
        quest_ids = sorted(item_quests[item_id])
        quest_list = ", ".join(str(qid) for qid in quest_ids)

        names = []
        for qid in quest_ids[:3]:
            meta = quest_meta.get(qid)
            if meta and meta.name:
                names.append(meta.name)
        if len(quest_ids) > 3:
            names.append(f"+{len(quest_ids) - 3} more")
        comment = " -- " + "; ".join(names) if names and comments else ""

        lines.append(f"    [{item_id}] = {{ {quest_list} }},{comment}")

    lines.append(FOOTER)

    referenced_quests = sorted({qid for qids in item_quests.values() for qid in qids})
    info_count = 0

    lines.append("MakeSpace.Data.QuestInfo = {")
    for qid in referenced_quests:
        meta = quest_meta.get(qid)
        if not meta:
            continue
        if meta.level is None and meta.zone is None and meta.name is None:
            continue
        level_str = str(meta.level) if meta.level is not None else "nil"
        zone_str = f'"{meta.zone}"' if meta.zone else "nil"
        escaped_name = meta.name.replace('\\', '\\\\').replace('"', '\\"') if meta.name else None
        name_str = f'"{escaped_name}"' if escaped_name else "nil"
        name_comment = f" -- {meta.name}" if meta.name and comments else ""
        # faction, class mask and race mask follow the name; trailing blanks are left off.
        extra = [f'"{meta.faction}"' if meta.faction else "nil",
                 str(meta.classes) if meta.classes else "nil",
                 str(meta.races) if meta.races else "nil",
                 str(meta.skill) if meta.skill else "nil"]
        while extra and extra[-1] == "nil":
            extra.pop()
        extra_str = "".join(f", {part}" for part in extra)
        lines.append(f"    [{qid}] = {{ {level_str}, {zone_str}, {name_str}{extra_str} }},{name_comment}")
        info_count += 1

    lines.append(FOOTER)

    lines.append("MakeSpace.Data.RepeatableQuests = {")
    repeatable = [qid for qid in referenced_quests
                  if quest_meta.get(qid) and quest_meta[qid].repeatable]
    for qid in repeatable:
        name = quest_meta[qid].name
        lines.append(f"    [{qid}] = true,{' -- ' + name if name and comments else ''}")
    lines.append(FOOTER)

    lines.append("MakeSpace.Data.QuestProvided = {")
    for item_id in sorted(provided_only or ()):
        lines.append(f"    [{item_id}] = true,")
    lines.append(FOOTER)

    print(f"  {len(provided_only or ())} items only handed out by quests (QuestProvided)")
    print(f"  {info_count} quests with level/zone info for QuestInfo")
    print(f"  {len(repeatable)} repeatable quests that use items")
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(
        description="Generate quest_items.lua from Questie's classicQuestDB.lua"
    )
    parser.add_argument(
        "--source",
        default=None,
        help="Path to classicQuestDB.lua (default: source/classicQuestDB.lua "
             "relative to this script's parent directory)",
    )
    parser.add_argument(
        "--output", "-o",
        default=None,
        help="Output path (default: data/quest_items.lua relative to the "
             "project root)",
    )
    parser.add_argument(
        "--comments",
        action="store_true",
        help="Add the quest name as a comment on every line (about 40%% bigger, "
             "no effect in game)",
    )
    args = parser.parse_args()

    script_dir = Path(__file__).resolve().parent
    project_root = script_dir.parent

    if args.source:
        source_path = Path(args.source)
    else:
        source_path = script_dir / "source" / "classicQuestDB.lua"

    if args.output:
        output_path = Path(args.output)
    else:
        output_path = project_root / "data" / "quest_items.lua"

    if not source_path.exists():
        print(f"Error: source file not found: {source_path}", file=sys.stderr)
        print(f"\nPlace Questie's classicQuestDB.lua at:\n  {source_path}")
        print("\nOr specify a path with --source")
        sys.exit(1)

    print(f"Reading {source_path.name}...")
    quests, quest_meta = parse_quests(source_path)
    print(f"  Parsed {len(quests)} quests")

    print("Extracting item-quest relationships...")
    item_quests = extract_item_quests(quests)
    for item_id, quest_ids in EXTRA_ITEM_QUESTS.items():
        item_quests[item_id].update(quest_ids)

    print(f"  {len(item_quests)} items referenced by quests")
    unique_quests = len({qid for qids in item_quests.values() for qid in qids})
    print(f"  {unique_quests} quests reference items")

    # Passing the actual filename to the formatter here!
    provided_only = extract_provided_only(quests)
    lua_output = format_lua(item_quests, quest_meta, source_path.name, args.comments,
                            provided_only)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(lua_output, encoding="utf-8")
    print(f"\nWrote {output_path}")
    print(f"  {os.path.getsize(output_path):,} bytes")


if __name__ == "__main__":
    main()