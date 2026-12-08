-- MakeSpace: items that only matter inside the dungeon they drop in
-- Hand kept. Each drops again on the next run, so once you are out in the world the
-- stack is only taking a slot. `where` is how the hint names the dungeon.

MakeSpace      = MakeSpace or {}
MakeSpace.Data = MakeSpace.Data or {}

MakeSpace.Data.DungeonItems = {
  -- Omokk's Head: loot from Highlord Omokk, used at Urok's Tribute Pile in the same run.
  [12534] = { where = "Lower Blackrock Spire" },
}
