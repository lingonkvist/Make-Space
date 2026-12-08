-- MakeSpace: guide-derived regression tests
--
-- Item and quest IDs only, taken from what RestedXP's Forever guides ask a player to hold
-- or to throw away (their text is not used). The guides are an outside source: what they
-- say to carry until a quest is done must never show a green dot, and what they say to
-- delete once the quests are done should. Item facts come from the client tables in
-- tools/source; the quests that use each item come from data/quest_items.lua, so a data
-- rebuild that breaks one of these is worth a look rather than a quiet update.

_G.MakeSpace = nil

dofile("data/vendor_reagents.lua")
dofile("data/protected_items.lua")
dofile("data/class_reagents.lua")
dofile("data/reagent_professions.lua")
dofile("data/reagent_chains.lua")
dofile("data/weapon_skills.lua")
dofile("data/locked_items.lua")
dofile("data/mana_consumables.lua")
dofile("data/dungeon_items.lua")
dofile("data/consumable_tiers.lua")
dofile("data/library_books.lua")
dofile("data/read_only_items.lua")
dofile("data/quest_availability.lua")
dofile("data/quest_items.lua")
dofile("src/safety.lua")
dofile("src/progress.lua")
dofile("src/notes.lua")
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/live.lua")
dofile("src/verdict.lua")
dofile("src/bank.lua")

local EQUIPPABLE_EXCLUDED = { INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BAG = true, INVTYPE_AMMO = true,
  INVTYPE_TABARD = true, INVTYPE_BODY = true, INVTYPE_QUIVER = true, INVTYPE_RELIC = true }

-- A few characters across both factions, levels and professions. The quest state is the
-- thing under test: "notyet" (not taken), "onquest" (in the log) or "done".
local PLAYERS = {
  { faction = "Alliance", class = "WARRIOR", race = "Human",  level = 15, professions = {} },
  { faction = "Alliance", class = "MAGE",    race = "Gnome",  level = 45, professions = { Cooking = 185, ["First Aid"] = 129 } },
  { faction = "Horde",    class = "ROGUE",   race = "Orc",    level = 30, professions = {} },
  { faction = "Horde",    class = "PRIEST",  race = "Scourge", level = 60, professions = { Cooking = 185, ["First Aid"] = 129 } },
}

local function stateFor(player)
  local names, lines, ranks = {}, {}, {}
  for name, id in pairs(player.professions) do names[name] = true; lines[id] = true; ranks[name] = 75 end
  return { class = player.class, playerClass = player.class, race = player.race, raceFile = player.race,
           faction = player.faction, level = player.level, professionNames = names,
           professionSkillLines = lines, professionRanks = ranks, professionIdle = {},
           professionSettling = {}, professionsKnown = true, cheapIsSafe = true, priceAgeDays = 11 }
end

-- Build the item the way the scanner does, for one quest state.
local function itemFor(facts, scenario, state)
  local ids = MakeSpace.Data.QuestItems[facts.id]
  local otherOnly = MakeSpace.Verdict.OnlyOtherFactionQuests(ids, state.faction)
  local open, allDone, onOpen
  if ids then
    ids = MakeSpace.Verdict.QuestsThatMatter(ids, { faction = state.faction, class = state.playerClass,
      race = state.raceFile, inLog = function() return scenario == "onquest" end,
      skillLines = state.professionSkillLines })
    if #ids == 0 then ids = nil end
  end
  if ids then
    allDone = scenario == "done"
    open = {}
    if not allDone then for _, id in ipairs(ids) do open[#open + 1] = id end end
    onOpen = scenario == "onquest"
  end
  local equippable = not EQUIPPABLE_EXCLUDED[facts.equipSlot]
  local item = {
    id = facts.id, name = facts.name, quality = facts.quality, itemLevel = facts.itemLevel,
    reqLevel = facts.reqLevel, isBound = facts.bindType == 1 or facts.bindType == 4,
    isEquippable = equippable, equipSlot = facts.equipSlot, classID = facts.classID,
    bindType = facts.bindType, sellPrice = facts.sellPrice, subClassID = facts.subClassID,
    count = facts.maxStack > 1 and math.min(facts.maxStack, 5) or 1, maxStack = facts.maxStack,
    hasLoot = false, isLocked = MakeSpace.Data.LockedItems and MakeSpace.Data.LockedItems[facts.id] or false,
    questItemQuestIDs = ids, otherFactionQuestsOnly = otherOnly, allQuestObjectivesCompleted = allDone,
    openQuestIDs = open, onOpenQuest = onOpen, isKept = false, isFlagged = false, isMarkedGreen = false,
    inEquipmentSet = false, gameQuestItem = false,
    questProvided = MakeSpace.Verdict.IsQuestProvided(facts.id, facts.classID, facts.subClassID, equippable),
  }
  if equippable or facts.classID == 12 then item.hasEffect = facts.hasUse end
  if not equippable and facts.classID ~= 12 then item.canBeUsed = facts.hasUse end
  return item
end

local function verdictFor(facts, scenario, player)
  local state = stateFor(player)
  return (MakeSpace.Verdict.Evaluate(itemFor(facts, scenario, state), state))
end

-- The guides tell you to carry these until their quests (or the recipe, rune or attunement they
-- are for) are done: cooking mats, feathers, seals, orbs, molts, the Bag of Marbles.
local HOLD = {
  { id = 6889, name = "Small Egg", quality = 1, classID = 7, subClassID = 8, bindType = 0, sellPrice = 4, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 5, reqLevel = 0, hasUse = false },
  { id = 5469, name = "Strider Meat", quality = 1, classID = 7, subClassID = 8, bindType = 0, sellPrice = 9, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 10, reqLevel = 0, hasUse = false },
  { id = 2589, name = "Linen Cloth", quality = 1, classID = 7, subClassID = 5, bindType = 0, sellPrice = 13, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 5, reqLevel = 0, hasUse = false },
  { id = 1015, name = "Lean Wolf Flank", quality = 1, classID = 7, subClassID = 8, bindType = 0, sellPrice = 24, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 19, reqLevel = 0, hasUse = false },
  { id = 1468, name = "Murloc Fin", quality = 1, classID = 7, subClassID = 8, bindType = 0, sellPrice = 28, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 10, itemLevel = 16, reqLevel = 0, hasUse = false },
  { id = 2799, name = "Gorilla Fang", quality = 1, classID = 12, subClassID = 0, bindType = 0, sellPrice = 67, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false },
  { id = 4589, name = "Long Elegant Feather", quality = 1, classID = 7, subClassID = 11, bindType = 0, sellPrice = 530, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 10, itemLevel = 1, reqLevel = 0, hasUse = false },
  { id = 10575, name = "Black Dragonflight Molt", quality = 1, classID = 15, subClassID = 0, bindType = 1, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 10, itemLevel = 1, reqLevel = 0, hasUse = false },
  { id = 4306, name = "Silk Cloth", quality = 1, classID = 7, subClassID = 5, bindType = 0, sellPrice = 150, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 30, reqLevel = 0, hasUse = false },
  { id = 4598, name = "Goblin Fishing Pole", quality = 1, classID = 0, subClassID = 8, bindType = 1, sellPrice = 212, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 10, itemLevel = 35, reqLevel = 0, hasUse = true },
  { id = 4852, name = "Flash Bomb", quality = 1, classID = 0, subClassID = 0, bindType = 0, sellPrice = 300, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 5, itemLevel = 37, reqLevel = 27, hasUse = true },
  { id = 1191, name = "Bag of Marbles", quality = 1, classID = 0, subClassID = 8, bindType = 1, sellPrice = 82, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 8, reqLevel = 0, hasUse = true },
  { id = 7972, name = "Ichor of Undeath", quality = 1, classID = 7, subClassID = 10, bindType = 0, sellPrice = 400, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 45, reqLevel = 0, hasUse = false },
  { id = 5465, name = "Small Spider Leg", quality = 1, classID = 7, subClassID = 8, bindType = 0, sellPrice = 3, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 5, reqLevel = 0, hasUse = false },
  { id = 17056, name = "Light Feather", quality = 1, classID = 15, subClassID = 1, bindType = 0, sellPrice = 7, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false },
  { id = 12323, name = "Unforged Seal of Ascension", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = true },
  { id = 12300, name = "Orb of Draconic Energy", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = true },
  { id = 12339, name = "Vaelan's Gift", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false },
  { id = 12807, name = "Scourge Banner", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = true },
  { id = 12814, name = "Flame in a Bottle", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = true },
  { id = 14644, name = "Skeleton Key Mold", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = true },
  { id = 12219, name = "Unadorned Seal of Ascension", quality = 1, classID = 12, subClassID = 0, bindType = 0, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false },
  { id = 16787, name = "Amulet of Draconic Subversion", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NECK", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = true },
  { id = 13289, name = "Egan's Blaster", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_RANGEDRIGHT", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = true },
  { id = 6196, name = "Noboru's Cudgel", quality = 0, classID = 2, subClassID = 4, bindType = 1, sellPrice = 0, equipSlot = "INVTYPE_WEAPONMAINHAND", maxStack = 1, itemLevel = 34, reqLevel = 29, hasUse = false },
  { id = 4471, name = "Flint and Tinder", quality = 1, classID = 7, subClassID = 11, bindType = 0, sellPrice = 33, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 5, reqLevel = 0, hasUse = false },
}

-- The guides tell you to delete these once their quests are done. (Two gray tokens they also
-- name, the Story of Morgan Ladimore and Memories of Valor, are silent on purpose: nothing
-- buys them, so nothing says they are junk.)
local DELETE = {
  { facts = { id = 1532, name = "Shrunken Head", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 3898, name = "Library Scrip", quality = 1, classID = 12, subClassID = 0, bindType = 1, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 5058, name = "Silithid Egg", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 5085, name = "Bristleback Quilboar Tusk", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 5088, name = "Control Console Operating Manual", quality = 1, classID = 12, subClassID = 0, bindType = 1, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 5505, name = "Teronis' Journal", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 5570, name = "Deepmoss Egg", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 5838, name = "Kodo Skin Scroll", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 5866, name = "Sample of Indurium Ore", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance", "Horde" } },
  { facts = { id = 5884, name = "Unpopped Darkmist Eye", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance", "Horde" } },
  { facts = { id = 7442, name = "Gyromast's Key", quality = 1, classID = 12, subClassID = 0, bindType = 1, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 7846, name = "Crag Coyote Fang", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance", "Horde" } },
  { facts = { id = 9460, name = "Grimtotem Horn", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 11467, name = "Blackrock Medallion", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 50, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 11482, name = "Crystal Pylon User's Manual", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance", "Horde" } },
  { facts = { id = 12341, name = "Blackwood Fruit Sample", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 12342, name = "Blackwood Grain Sample", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 12343, name = "Blackwood Nut Sample", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 14544, name = "Lieutenant's Insignia", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Horde" } },
  { facts = { id = 15043, name = "Plagueland Termites", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 100, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance", "Horde" } },
  { facts = { id = 17345, name = "Silithid Goo", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 20, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 274981, name = "Rog'mar Report", quality = 1, classID = 12, subClassID = 0, bindType = 4, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 1, hasUse = false }, factions = { "Alliance" } },
  { facts = { id = 276101, name = "Zizplink's Grocery List", quality = 0, classID = 15, subClassID = 0, bindType = 0, sellPrice = 0, equipSlot = "INVTYPE_NON_EQUIP_IGNORE", maxStack = 1, itemLevel = 1, reqLevel = 0, hasUse = false }, factions = { "Alliance" } },
}

describe("Items the Forever guides say to carry", function()
  for _, facts in ipairs(HOLD) do
    it(facts.name .. " (" .. facts.id .. ") is never green while its quest is not done", function()
      for _, player in ipairs(PLAYERS) do
        for _, scenario in ipairs({ "notyet", "onquest" }) do
          local verdict = verdictFor(facts, scenario, player)
          assert.is_truthy(verdict ~= "green")
        end
      end
    end)
  end
end)

describe("Items the Forever guides say to delete", function()
  for _, entry in ipairs(DELETE) do
    it(entry.facts.name .. " (" .. entry.facts.id .. ") is green once its quests are done", function()
      for _, player in ipairs(PLAYERS) do
        for _, faction in ipairs(entry.factions) do
          if player.faction == faction then
            assert.are.equal("green", verdictFor(entry.facts, "done", player))
          end
        end
      end
    end)
  end
end)
