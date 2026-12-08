-- MakeSpace: items that only matter inside the dungeon they drop in
-- Hand kept. Each drops again on the next run, so once you are outside the dungeon
-- the stack is only taking a slot. `instance` is the dungeon's instance ID, the 8th
-- value GetInstanceInfo() returns; `where` is how the hint names it.

MakeSpace      = MakeSpace or {}
MakeSpace.Data = MakeSpace.Data or {}

MakeSpace.Data.DungeonItems = {
  -- Omokk's Head: loot from Highlord Omokk, used at Urok's Tribute Pile in the same run.
  -- Both halves of Blackrock Spire are instance 229 in Classic.
  [12534] = { instance = 229, where = "Lower Blackrock Spire" },
}
