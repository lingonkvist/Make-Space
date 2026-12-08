-- MakeSpace: safety
-- The one place that knows which items must never be called safe to delete. Rules
-- in verdict.lua only propose a green; before it is accepted, Safety checks the item.
-- If it is protected in a way the rule may not override, the green is dropped and
-- the next rule gets a turn (a protection beats a green, like "deny-overrides" in
-- access control). A rule never has to remember "but not reagents".
-- Pure: reads item fields and data tables, never the game.

MakeSpace = MakeSpace or {}
MakeSpace.Safety = {}

-- Items that matter whatever else is true about them: the hearthstone and
-- the tools a profession needs to work at all.
local ESSENTIAL_ITEMS = {
  [6948] = true,  -- Hearthstone
  [6265] = true,  -- Soul Shard
  [2901] = true,  -- Mining Pick
  [5956] = true,  -- Blacksmith Hammer
  [7005] = true,  -- Skinning Knife
  [6219] = true,  -- Arclight Spanner
  [6256] = true,  -- Fishing Pole
  [4471] = true,  -- Flint and Tinder
  [5060] = true,  -- Thieves' Tools (Rogue lockpicking, also a quest objective)
  [6218] = true,  -- Runed Copper Rod (Enchanting)
  [6339] = true,  -- Runed Silver Rod
  [11130] = true, -- Runed Golden Rod
  [11145] = true, -- Runed Truesilver Rod
  [16207] = true, -- Runed Arcanite Rod
}

-- Item classes that are never called safe: they hold things, are worth
-- reading, or open doors.
local ESSENTIAL_CLASSES = {
  [1] = true,  -- containers
  [3] = true,  -- gems
  [6] = true,  -- projectiles
  [9] = true,  -- recipes
  [13] = true, -- keys
}

local REAGENT_CLASS_ID = 5
local QUEST_CLASS_ID = 12

local function data()
  return MakeSpace.Data or {}
end

-- Each protection: a name (used by rules to say which they may override, and
-- shown by /makespace why) and a test. Order is the order they are reported.
local PROTECTIONS = {
  { name = "essential_item", test = function(item)
      return ESSENTIAL_ITEMS[item.id] or ESSENTIAL_CLASSES[item.classID] or false
    end },
  -- Gear that an equipment set holds: a fishing or fire resistance set is built
  -- from items that look outgrown, and the set is the reason to keep them.
  { name = "equipment_set", test = function(item)
      return item.inEquipmentSet or false
    end },
  -- Something you right-click to open (clams, lockboxes, loot bags): what is
  -- inside is the value, and no recipe or quest data says so.
  { name = "openable", test = function(item)
      return item.hasLoot or false
    end },
  -- Something you can use that is not gear: a figurine that summons a companion, a
  -- trinket-like toy. What it does is the value, and no price or data table says so.
  -- Gear with an effect is left to the gear rules, and a quest item to the quest rules:
  -- both already keep what they cannot call safe.
  { name = "use_effect", test = function(item)
      return item.canBeUsed or false
    end },
  { name = "recipe_reagent", test = function(item)
      return data().ReagentProfessions and data().ReagentProfessions[item.id] or false
    end },
  { name = "vendor_reagent", test = function(item)
      return data().VendorReagents and data().VendorReagents[item.id] or false
    end },
  -- Hand-kept list of things the data tables do not know are in use.
  { name = "known_use", test = function(item)
      return data().ProtectedItems and data().ProtectedItems[item.id] ~= nil or false
    end },
  { name = "spell_reagent", test = function(item)
      return (data().ClassReagents and data().ClassReagents[item.id])
          or item.classID == REAGENT_CLASS_ID or false
    end },
  -- A quest item is protected until the quests that need it are done. The
  -- quest rules override this one: finishing the quests is what lifts it.
  { name = "quest_item", test = function(item)
      return item.classID == QUEST_CLASS_ID or false
    end },
  -- An ordinary item (not in the game's quest class) that a quest also asks
  -- for: a tool, a mat, a piece of gear. Finishing the quest says nothing about
  -- its other uses, so no rule may call it safe.
  { name = "dual_use", test = function(item)
      local isQuestData = item.questItemQuestIDs ~= nil or item.startsQuestID ~= nil
      return isQuestData and item.classID ~= nil and item.classID ~= QUEST_CLASS_ID
          and not item.questProvided
    end },
  { name = "open_quest_item", test = function(item)
      return item.questItemQuestIDs ~= nil and not item.allQuestObjectivesCompleted
    end },
  { name = "open_quest_starter", test = function(item)
      return item.startsQuestID ~= nil and not item.startsQuestCompleted
    end },
  -- The game's own quest-item flag, for the items no table knows: a gray token the
  -- guides tell you to hold (Memories of Valor) is in no quest data and is not in the
  -- quest class. An item the quest data does know, or one that starts a quest, is left
  -- to its own rules, which already say when it is done.
  { name = "game_quest_item", test = function(item)
      return item.gameQuestItem == true and item.questItemQuestIDs == nil
          and item.startsQuestID == nil and not item.otherFactionQuestsOnly
    end },
}

--- Every protection that applies to this item, in a fixed order.
-- @return table list of protection names (empty when none)
function MakeSpace.Safety.Protections(item)
  local found = {}
  for i = 1, #PROTECTIONS do
    if PROTECTIONS[i].test(item) then found[#found + 1] = PROTECTIONS[i].name end
  end
  return found
end

--- Is this item protected at all?
function MakeSpace.Safety.IsProtected(item)
  for i = 1, #PROTECTIONS do
    if PROTECTIONS[i].test(item) then return true end
  end
  return false
end

--- Is this in constant use, never "for later": the hearthstone, a profession's tools,
-- Soul Shards, class reagents? Narrower than essential_item, which also covers whole
-- classes (gems, keys, containers) that a far quest can rightly make worth banking.
function MakeSpace.Safety.InConstantUse(item)
  return (ESSENTIAL_ITEMS[item.id] or MakeSpace.Safety.Has(item, "spell_reagent")) and true or false
end

--- Does this one named protection apply to the item?
function MakeSpace.Safety.Has(item, name)
  for i = 1, #PROTECTIONS do
    if PROTECTIONS[i].name == name then return PROTECTIONS[i].test(item) and true or false end
  end
  return false
end

--- The first protection a rule is not allowed to override, or nil.
-- @param item table
-- @param overrides table|nil set of protection names the rule may override
function MakeSpace.Safety.Blocker(item, overrides)
  for i = 1, #PROTECTIONS do
    local protection = PROTECTIONS[i]
    if protection.test(item) and not (overrides and overrides[protection.name]) then
      return protection.name
    end
  end
  return nil
end

--- All protection names, for tests and documentation.
function MakeSpace.Safety.Names()
  local names = {}
  for i = 1, #PROTECTIONS do names[i] = PROTECTIONS[i].name end
  return names
end
