-- MakeSpace: verdict unit tests

_G.MakeSpace = nil

dofile("data/vendor_reagents.lua")
dofile("data/reagent_professions.lua")
dofile("data/class_reagents.lua")
dofile("data/quest_items.lua")
dofile("data/weapon_skills.lua")
dofile("src/safety.lua")
dofile("src/notes.lua")
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/live.lua")
dofile("src/verdict.lua")
dofile("src/bank.lua")

describe("Soulbound gear far below my level (reqLevel)", function()
  it("green when soulbound and 20+ levels below", function()
    local item = { id = 33001, isBound = true, isEquippable = true, reqLevel = 20 }
    local state = { class = "Warrior", race = "Human", level = 45 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("Requires level 20, you are 45", reason)
  end)

  it("yellow when soulbound and 10-19 levels below", function()
    local item = { id = 33002, isBound = true, isEquippable = true, reqLevel = 30 }
    local state = { class = "Warrior", race = "Human", level = 42 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("yellow", verdict)
    assert.are.equal("Low level gear (requires 30, you are 42)", reason)
  end)

  it("no dot when soulbound but only 9 levels below", function()
    local item = { id = 33003, isBound = true, isEquippable = true, reqLevel = 31 }
    local state = { class = "Warrior", race = "Human", level = 40 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot for a trinket, even when no effect was read from its tooltip", function()
    -- A trinket is worn for what it does. One the scanner read as plain is a missed
    -- Use line, not a dull trinket, so it is never called outdated.
    local item = { id = 280766, isBound = true, isEquippable = true, equipSlot = "INVTYPE_TRINKET",
                   reqLevel = 20, quality = 2 }
    local state = { class = "Warrior", race = "Human", level = 55 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot when NOT soulbound even if 20+ levels below", function()
    local item = { id = 33004, isBound = false, isEquippable = true, reqLevel = 10 }
    local state = { class = "Warrior", race = "Human", level = 50 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("green at exactly 20 levels below", function()
    local item = { id = 33006, isBound = true, isEquippable = true, reqLevel = 20 }
    local state = { class = "Warrior", race = "Human", level = 40 }

    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("yellow at exactly 10 levels below", function()
    local item = { id = 33007, isBound = true, isEquippable = true, reqLevel = 30 }
    local state = { class = "Warrior", race = "Human", level = 40 }

    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("no dot for an item with no signals at all", function()
    local item = { id = 99999 }
    local state = { class = "Warrior", race = "Human", level = 40 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)
end)

describe("Gear with an effect gets no verdict", function()
  local state = { class = "Warrior", race = "Human", level = 45 }

  it("a soulbound trinket far below your level is left alone", function()
    local item = { id = 33090, isBound = true, isEquippable = true, reqLevel = 10, hasEffect = true }
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("the same gear without an effect still gets green", function()
    local item = { id = 33091, isBound = true, isEquippable = true, reqLevel = 10 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, state)))
  end)
end)

describe("Soulbound gear: itemLevel when reqLevel is 0", function()
  it("green when reqLevel=0 but itemLevel is 20+ below player", function()
    local item = {
      id = 44001,
      isBound = true,
      isEquippable = true,
      reqLevel = 0,
      itemLevel = 10,
    }
    local state = { class = "Hunter", race = "Dwarf", level = 32 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("Item level 10", reason)
  end)

  it("yellow when reqLevel=0 but itemLevel is 10-19 below player", function()
    local item = {
      id = 44002,
      isBound = true,
      isEquippable = true,
      reqLevel = 0,
      itemLevel = 22,
    }
    local state = { class = "Hunter", race = "Dwarf", level = 32 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("yellow", verdict)
    assert.are.equal("Low item level (22 for level 32)", reason)
  end)

  it("no dot when reqLevel=0 and itemLevel is close to player level", function()
    local item = {
      id = 44003,
      isBound = true,
      isEquippable = true,
      reqLevel = 0,
      itemLevel = 28,
    }
    local state = { class = "Hunter", race = "Dwarf", level = 32 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot when reqLevel=0 and no itemLevel either", function()
    local item = {
      id = 44004,
      isBound = true,
      isEquippable = true,
      reqLevel = 0,
      itemLevel = nil,
    }
    local state = { class = "Hunter", race = "Dwarf", level = 60 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot when reqLevel=0 and itemLevel is 0", function()
    local item = {
      id = 44005,
      isBound = true,
      isEquippable = true,
      reqLevel = 0,
      itemLevel = 0,
    }
    local state = { class = "Hunter", race = "Dwarf", level = 60 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("reqLevel takes priority over itemLevel when both present", function()
    local item = {
      id = 44006,
      isBound = true,
      isEquippable = true,
      reqLevel = 30,
      itemLevel = 10,
    }
    local state = { class = "Warrior", race = "Human", level = 55 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("Requires level 30, you are 55", reason)
  end)
end)

describe("Quest-starter items for completed quests", function()
  it("yellow when item starts a quest that is completed, a later quest may want it", function()
    local item = {
      id = 55001,
      startsQuestID = 1234,
      startsQuestCompleted = true,
      startsQuestName = "The Lost Idol",
    }
    local state = { class = "Warrior", race = "Human", level = 30 }

    local verdict, reason, detail, _, rule, heading = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("yellow", verdict)
    assert.are.equal("quest_starter_done", rule)
    assert.are.equal("Its quest is done, but a later quest may still want it", reason)
    assert.are.equal("The Lost Idol (completed)", heading.detail)
    assert.is_nil(detail)
  end)

  it("green when the quest only hands the item out", function()
    local item = {
      id = 55001,
      questProvided = true,
      startsQuestID = 1234,
      startsQuestCompleted = true,
      startsQuestName = "The Lost Idol",
    }
    local state = { class = "Warrior", race = "Human", level = 30 }

    local verdict, reason, detail = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("The Lost Idol (completed)", reason)
    assert.is_nil(detail)
  end)

  it("includes quest level from QuestInfo in the hint", function()
    local item = {
      id = 55010,
      startsQuestID = 204,
      startsQuestCompleted = true,
      startsQuestName = "Bad Medicine",
    }
    local state = { class = "Warrior", race = "Human", level = 60 }

    local verdict, _, detail, _, _, heading = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("yellow", verdict)
    assert.are.equal("[34] Bad Medicine (completed)", heading.detail)
    assert.is_nil(detail)
  end)

  it("no dot when item starts a quest that is NOT completed", function()
    local item = {
      id = 55002,
      startsQuestID = 1234,
      startsQuestCompleted = false,
      startsQuestName = "The Lost Idol",
    }
    local state = { class = "Warrior", race = "Human", level = 30 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot when item does not start any quest", function()
    local item = { id = 55003, startsQuestID = nil, startsQuestCompleted = false }
    local state = { class = "Warrior", race = "Human", level = 30 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("hint without a quest line when the quest name is nil", function()
    local item = {
      id = 55004,
      startsQuestID = 9999,
      startsQuestCompleted = true,
      startsQuestName = nil,
    }
    local state = { class = "Warrior", race = "Human", level = 30 }

    local verdict, reason, detail, _, _, heading = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("yellow", verdict)
    assert.are.equal("Its quest is done, but a later quest may still want it", reason)
    assert.is_nil(heading.detail)
    assert.is_nil(detail)
  end)

  it("gear verdict takes priority over quest verdict for bound equippable items", function()
    local item = {
      id = 55005,
      isBound = true,
      isEquippable = true,
      reqLevel = 10,
      startsQuestID = 1234,
      startsQuestCompleted = true,
      startsQuestName = "Some Quest",
    }
    local state = { class = "Warrior", race = "Human", level = 40 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("Requires level 10, you are 40", reason)
  end)
end)

describe("Vendor reagents not needed by player's professions", function()
  local function stateWithProfessions(...)
    local skillLines = {}
    for _, id in ipairs({ ... }) do
      skillLines[id] = true
    end
    return {
      class = "Mage",
      race = "Human",
      level = 60,
      professionSkillLines = skillLines,
    }
  end

  it("green when player has no matching profession (Empty Vial, no Alchemy)", function()
    local item = { id = 3371 }
    local state = stateWithProfessions(164, 197)

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.is_truthy(reason:find("Vendor reagent"))
  end)

  it("no dot when player HAS a matching profession (Empty Vial, has Alchemy)", function()
    local item = { id = 3371 }
    local state = stateWithProfessions(171, 164)

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("green when player has one profession but reagent needs two others", function()
    local item = { id = 2320 }
    local state = stateWithProfessions(171)

    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("no dot when player matches ONE of multiple professions", function()
    local item = { id = 2320 }
    local state = stateWithProfessions(197, 171)

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot for items NOT in the vendor reagent table", function()
    local item = { id = 12345 }
    local state = stateWithProfessions(171)

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("green when player has no professions at all (empty set)", function()
    local item = { id = 3371 }
    local state = stateWithProfessions()

    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("no dot when professionSkillLines is nil (API unavailable)", function()
    local item = { id = 3371 }
    local state = { class = "Mage", race = "Human", level = 60 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("Salt shows green only when player has none of Tailoring, LW, or Cooking", function()
    local item = { id = 4289 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, stateWithProfessions(185)))
    assert.is_nil(MakeSpace.Verdict.Evaluate(item, stateWithProfessions(165)))
    assert.are.equal("green",
      (MakeSpace.Verdict.Evaluate(item, stateWithProfessions(171, 333))))
  end)

  it("ReagentProfessions wins over VendorReagents when they disagree", function()
    MakeSpace.Data.VendorReagents[2604] = { 165, 197 }
    MakeSpace.Data.ReagentProfessions[2604] = {
      { "Tailoring", 4, 1, 300 },
    }

    local item = { id = 2604, classID = 7 }
    local state = {
      class = "Warrior",
      playerClass = "WARRIOR",
      race = "Human",
      level = 60,
      professionSkillLines = { 165 },
      professionNames = { Leatherworking = true },
    }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.is_truthy(reason:find("Vendor reagent"))
    assert.is_truthy(reason:find("Tailoring"))

    MakeSpace.Data.VendorReagents[2604] = nil
    MakeSpace.Data.ReagentProfessions[2604] = nil
  end)

  it("collapses 3+ professions to count", function()
    MakeSpace.Data.VendorReagents[99901] = { 171, 164, 185 }
    MakeSpace.Data.ReagentProfessions[99901] = {
      { "Alchemy",       2, 100, 200 },
      { "Blacksmithing", 3, 150, 250 },
      { "Cooking",       5, 50,  150 },
    }

    local item = { id = 99901 }
    local state = {
      class = "Warrior",
      playerClass = "WARRIOR",
      level = 60,
      professionSkillLines = {},
      professionNames = {},
    }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("Vendor reagent (3 professions)", reason)

    MakeSpace.Data.VendorReagents[99901] = nil
    MakeSpace.Data.ReagentProfessions[99901] = nil
  end)
end)

describe("Vendor reagent excludeClasses (Rogue vials)", function()
  local function stateWithProfessions(playerClass, ...)
    local skillLines = {}
    for _, id in ipairs({ ... }) do
      skillLines[id] = true
    end
    return {
      class = playerClass,
      playerClass = playerClass,
      race = "Human",
      level = 60,
      professionSkillLines = skillLines,
    }
  end

  it("Rogue without Alchemy gets nil on Empty Vial (not false green)", function()
    assert.is_nil(MakeSpace.Verdict.Evaluate(
      { id = 3371 }, stateWithProfessions("ROGUE", 164, 197)))
  end)

  it("Rogue without Alchemy gets nil on Leaded Vial", function()
    assert.is_nil(MakeSpace.Verdict.Evaluate(
      { id = 3372 }, stateWithProfessions("ROGUE", 164, 197)))
  end)

  it("Rogue without Alchemy gets nil on Crystal Vial", function()
    assert.is_nil(MakeSpace.Verdict.Evaluate(
      { id = 8925 }, stateWithProfessions("ROGUE", 164, 197)))
  end)

  it("Mage without Alchemy still gets green on Empty Vial", function()
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(
      { id = 3371 }, stateWithProfessions("MAGE", 164, 197))))
  end)

  it("Rogue WITH Alchemy gets nil on Empty Vial (has the profession)", function()
    assert.is_nil(MakeSpace.Verdict.Evaluate(
      { id = 3371 }, stateWithProfessions("ROGUE", 171, 165)))
  end)

  it("Imbued Vial has no excludeClasses, so Rogue without Alchemy gets green", function()
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(
      { id = 18256 }, stateWithProfessions("ROGUE", 164, 197))))
  end)
end)

describe("Class reagent verdict", function()
  it("returns yellow for Light Feather on a warrior", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 17056 }, { playerClass = "WARRIOR" })
    assert.are.equal("yellow", verdict)
    assert.are.equal("Mage, Priest only (world drop)", reason)
  end)

  it("returns nil for Light Feather on a mage", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 17056 }, { playerClass = "MAGE" })))
  end)

  it("returns nil for Light Feather on a priest", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 17056 }, { playerClass = "PRIEST" })))
  end)

  it("returns yellow for Shiny Fish Scales on a paladin", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 17057 }, { playerClass = "PALADIN" })
    assert.are.equal("yellow", verdict)
    assert.are.equal("Shaman only (world drop)", reason)
  end)

  it("returns nil for Shiny Fish Scales on a shaman", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 17057 }, { playerClass = "SHAMAN" })))
  end)

  it("returns green for Arcane Powder on a warrior", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 17020 }, { playerClass = "WARRIOR" })
    assert.are.equal("green", verdict)
    assert.are.equal("Mage only (vendor)", reason)
  end)

  it("returns nil for Arcane Powder on a mage", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 17020 }, { playerClass = "MAGE" })))
  end)

  it("returns green for Ankh on a druid", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 17030 }, { playerClass = "DRUID" })
    assert.are.equal("green", verdict)
    assert.are.equal("Shaman only (vendor)", reason)
  end)

  it("returns nil for Ankh on a shaman", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 17030 }, { playerClass = "SHAMAN" })))
  end)

  it("returns green for Maple Seed on a hunter", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 17034 }, { playerClass = "HUNTER" })
    assert.are.equal("green", verdict)
    assert.are.equal("Druid only (vendor)", reason)
  end)

  it("returns nil for Maple Seed on a druid", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 17034 }, { playerClass = "DRUID" })))
  end)

  it("returns green for Symbol of Kings on a mage", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 21177 }, { playerClass = "MAGE" })
    assert.are.equal("green", verdict)
    assert.are.equal("Paladin only (vendor)", reason)
  end)

  it("returns green for Flash Powder on a warrior", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 5140 }, { playerClass = "WARRIOR" })
    assert.are.equal("green", verdict)
    assert.are.equal("Rogue only (vendor)", reason)
  end)

  it("returns yellow for Blinding Powder on a warrior", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(
      { id = 5530 }, { playerClass = "WARRIOR" })
    assert.are.equal("yellow", verdict)
    assert.are.equal("Rogue only (world drop)", reason)
  end)

  it("returns nil for a non-reagent item regardless of class", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 99999 }, { playerClass = "WARRIOR" })))
  end)

  it("returns nil when playerClass is missing from state", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate({ id = 17056 }, {})))
  end)

  it("returns nil when playerClass is nil", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(
      { id = 17056 }, { playerClass = nil })))
  end)
end)

describe("Quest objective items", function()
  it("green when item is a quest objective and all quests completed", function()
    local item = {
      id = 66001,
      questItemQuestIDs = { 100, 200 },
      allQuestObjectivesCompleted = true,
    }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 40 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("All 2 quests completed", reason)
  end)

  it("no dot when some quests are not completed", function()
    local item = {
      id = 66002,
      questItemQuestIDs = { 100, 200 },
      allQuestObjectivesCompleted = false,
    }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 40 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot when item has no quest associations", function()
    local item = { id = 66003 }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 40 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot when questItemQuestIDs is nil", function()
    local item = {
      id = 66004,
      questItemQuestIDs = nil,
      allQuestObjectivesCompleted = nil,
    }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 40 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("level gap rule takes priority over quest objective for bound gear", function()
    local item = {
      id = 66005,
      isBound = true,
      isEquippable = true,
      reqLevel = 10,
      questItemQuestIDs = { 100 },
      allQuestObjectivesCompleted = true,
    }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 40 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("Requires level 10, you are 40", reason)
  end)

  it("quest-starter rule takes priority over quest-objective rule", function()
    local item = {
      id = 66006,
      startsQuestID = 100,
      startsQuestCompleted = true,
      questItemQuestIDs = { 100 },
      allQuestObjectivesCompleted = true,
    }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 40 }

    local verdict, _, _, _, rule = MakeSpace.Verdict.Evaluate(item, state)

    -- the starter rule answers, and the objective rule does not overrule its hint
    assert.are.equal("yellow", verdict)
    assert.are.equal("quest_starter_done", rule)
  end)

  it("green with single quest completed, shows name and level in detail", function()
    local item = {
      id = 66007,
      questItemQuestIDs = { 500 },
      allQuestObjectivesCompleted = true,
    }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 60 }

    local verdict, reason, detail = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("[36] Crushridge Bounty (completed)", reason)
    assert.is_nil(detail)
  end)
end)

describe("Trade goods not used in any recipe", function()
  -- Use an item ID that is NOT in any data table
  local ORPHAN_ITEM_ID = 88888

  -- Ensure test isolation: this ID must not be in any table
  assert(not MakeSpace.Data.ReagentProfessions[ORPHAN_ITEM_ID],
    "test setup: orphan ID must not be in ReagentProfessions")
  assert(not MakeSpace.Data.QuestItems[ORPHAN_ITEM_ID],
    "test setup: orphan ID must not be in QuestItems")
  assert(not MakeSpace.Data.VendorReagents[ORPHAN_ITEM_ID],
    "test setup: orphan ID must not be in VendorReagents")
  assert(not MakeSpace.Data.ClassReagents[ORPHAN_ITEM_ID],
    "test setup: orphan ID must not be in ClassReagents")

  it("green for Trade Goods item not used in any recipe or quest", function()
    local item = { id = ORPHAN_ITEM_ID, classID = 7, subClassID = 9, sellPrice = 20 }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 60 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("green", verdict)
    assert.are.equal("Not used for any quest or recipe", reason)
  end)

  it("no dot when item IS in ReagentProfessions (used in a recipe)", function()
    -- Silverleaf (765) is in ReagentProfessions for Alchemy
    local item = { id = 765, classID = 7 }
    local state = {
      class = "Warrior",
      playerClass = "WARRIOR",
      level = 60,
      professionSkillLines = {},
      professionNames = {},
    }

    -- Should get vendor reagent verdict or nil, never "No recipe uses this"
    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    if verdict then
      assert.is_truthy(reason ~= "Not used for any quest or recipe")
    end
  end)

  it("no dot when item IS in QuestItems (quest objective)", function()
    -- Refreshing Spring Water (159) is in QuestItems for quest 16
    local item = { id = 159, classID = 7 }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 60 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    -- Should not fire 5.1 -- quest items are excluded
    if verdict then
      assert.is_truthy(reason ~= "Not used for any quest or recipe")
    end
  end)

  it("no dot when item IS in VendorReagents", function()
    -- Empty Vial (3371) is in VendorReagents
    local item = { id = 3371, classID = 7 }
    local state = {
      class = "Mage",
      playerClass = "MAGE",
      level = 60,
      professionSkillLines = { [171] = true },
      professionNames = { Alchemy = true },
    }

    local verdict = MakeSpace.Verdict.Evaluate(item, state)

    -- Has Alchemy, so vendor reagent rule returns nil; 5.1 should also skip
    assert.is_nil(verdict)
  end)

  it("no dot for non-Trade-Goods items (consumable, gear, etc.)", function()
    -- classID 0 = Consumable, not Trade Goods
    local item = { id = ORPHAN_ITEM_ID, classID = 0 }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 60 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot when classID is nil", function()
    local item = { id = ORPHAN_ITEM_ID, classID = nil }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 60 }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("no dot for equippable gear even if classID happens to be 7", function()
    -- Hypothetical edge case: a Trade Goods item that is somehow equippable
    -- Level gap rule fires first for bound equippable items
    local item = {
      id = ORPHAN_ITEM_ID,
      classID = 7,
      isBound = true,
      isEquippable = true,
      reqLevel = 10,
    }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 60 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    -- Level gap rule should fire first, not 5.1
    assert.are.equal("green", verdict)
    assert.are.equal("Requires level 10, you are 60", reason)
  end)

  it("no dot when item is in ClassReagents", function()
    -- Temporarily add a fake classID=7 class reagent to test exclusion
    MakeSpace.Data.ClassReagents[ORPHAN_ITEM_ID] = {
      classes = { MAGE = true },
      verdict = "green",
    }

    local item = { id = ORPHAN_ITEM_ID, classID = 7 }
    local state = { class = "Warrior", playerClass = "WARRIOR", level = 60 }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    -- ClassReagent rule fires first: "Mage only (vendor)"
    assert.are.equal("green", verdict)
    assert.is_truthy(reason:find("Mage"))

    MakeSpace.Data.ClassReagents[ORPHAN_ITEM_ID] = nil
  end)
end)

describe("Player overrides", function()
  local belowLevelGear = { id = 33010, isBound = true, isEquippable = true, reqLevel = 20 }
  local state = { class = "Warrior", race = "Human", level = 45 }

  it("kept item gets no dot even when a rule would make it green", function()
    local item = { id = 33010, isBound = true, isEquippable = true, reqLevel = 20, isKept = true }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("flagged item is yellow even when no rule fires", function()
    local item = { id = 33011, isBound = false, isEquippable = false, isFlagged = true }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("yellow", verdict)
    assert.are.equal("You marked this item", reason)
  end)

  it("a green you set is green whatever the rules say, and says whose call it is", function()
    local item = { id = 33012, isBound = false, isEquippable = false, isMarkedGreen = true,
                   sellPrice = 500, quality = 3 }

    local result = MakeSpace.Verdict.Judge(item, state)

    assert.are.equal("green", result.verdict)
    assert.are.equal("Marked by you", result.reason)
    assert.are.equal("marked", result.rule)
    assert.are.equal(false, result.sellable) -- "Safe to delete", never "Safe to vendor"
  end)

  it("a kept item beats a green mark, so there is never a dot", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate({ id = 1, isKept = true, isMarkedGreen = true }, state)))
  end)

  it("flagged item stays yellow even when a rule would make it green", function()
    local item = { id = 33010, isBound = true, isEquippable = true, reqLevel = 20, isFlagged = true }

    local verdict = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("yellow", verdict)
  end)

  it("unmarked item still follows the normal rules", function()
    local verdict = MakeSpace.Verdict.Evaluate(belowLevelGear, state)

    assert.are.equal("green", verdict)
  end)
end)

describe("Consumables never get a verdict", function()
  local CONSUMABLE = 0
  local TRADE_GOODS = 7
  local REFRESHING_SPRING_WATER = 159
  local ICE_COLD_MILK = 1179
  local EMPTY_VIAL = 3371

  -- A mage with no professions: every vendor reagent rule would fire.
  local mage = {
    class = "Mage",
    playerClass = "MAGE",
    level = 60,
    professionSkillLines = {},
    professionNames = {},
  }

  it("no dot on drinks that are also vendor reagents (water)", function()
    local item = { id = REFRESHING_SPRING_WATER, classID = CONSUMABLE }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, mage))
  end)

  it("no dot on food that is also a vendor reagent (milk)", function()
    local item = { id = ICE_COLD_MILK, classID = CONSUMABLE }

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, mage))
  end)

  it("a flagged consumable is still yellow: your own mark wins", function()
    local item = { id = REFRESHING_SPRING_WATER, classID = CONSUMABLE, isFlagged = true }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, mage)

    assert.are.equal("yellow", verdict)
    assert.are.equal("You marked this item", reason)
  end)

  it("the trace shows only the rules that speak for a consumable, never a green", function()
    local item = { id = REFRESHING_SPRING_WATER, classID = CONSUMABLE }
    local trace = MakeSpace.Verdict.Trace(item, mage)
    for _, entry in ipairs(trace) do
      assert.is_truthy(entry.verdict ~= "green", entry.rule)
      assert.is_truthy(entry.rule ~= "vendor_reagent", "the vendor rule does not speak for water")
    end
  end)

  it("a quest-provided crate in the consumable class is judged by the ordinary rules", function()
    local crate = { id = 900001, classID = CONSUMABLE, questProvided = true }
    local trace = MakeSpace.Verdict.Trace(crate, mage)
    for _, entry in ipairs(trace) do
      assert.is_truthy(entry.rule ~= "mana_consumable" and entry.rule ~= "outleveled_consumable", entry.rule)
    end
  end)

  it("real vendor reagents that are not consumables keep their green dot", function()
    local item = { id = EMPTY_VIAL, classID = TRADE_GOODS }

    local verdict, reason = MakeSpace.Verdict.Evaluate(item, mage)

    assert.are.equal("green", verdict)
    assert.is_truthy(reason:find("Vendor reagent"))
  end)
end)


describe("Quest-provided notes and crates", function()
  local state = { level = 40, class = "Warrior", playerClass = "WARRIOR", faction = "Alliance",
                  professionsKnown = true, professionNames = {}, professionRanks = {} }
  local function parchment(done)
    return { id = 6929, classID = 0, subClassID = 8, quality = 1, count = 1, sellPrice = 0,
             isBound = true, questProvided = true, questItemQuestIDs = { 1712 },
             allQuestObjectivesCompleted = done, openQuestIDs = done and {} or { 1712 } }
  end

  it("is green once its quest is done, though the game calls it a consumable", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(parchment(true), state)
    assert.are.equal("green", verdict)
    assert.is_truthy(reason:find("(completed)", 1, true), reason)
  end)

  it("stays quiet while the quest is open", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(parchment(false), state)))
  end)

  it("is not trusted for an item the quest data does not mark as quest-provided", function()
    local item = parchment(true)
    item.questProvided = false
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("only counts notes and crates: gear and potions never", function()
    local saved = MakeSpace.Data.QuestProvided
    MakeSpace.Data.QuestProvided = { [1] = true }
    local note = MakeSpace.Verdict.IsQuestProvided(1, 0, 8, false)
    local misc = MakeSpace.Verdict.IsQuestProvided(1, 15, 0, false)
    local potion = MakeSpace.Verdict.IsQuestProvided(1, 0, 1, false)
    local gear = MakeSpace.Verdict.IsQuestProvided(1, 4, 1, true)
    local unlisted = MakeSpace.Verdict.IsQuestProvided(2, 0, 8, false)
    MakeSpace.Data.QuestProvided = saved
    assert.is_true(note)
    assert.is_true(misc)
    assert.is_false(potion)
    assert.is_false(gear)
    assert.is_false(unlisted)
  end)
end)

describe("Verdict.QuestsThatMatter, class and race", function()
  local saved
  local function withInfo(fn)
    saved = MakeSpace.Data.QuestInfo
    MakeSpace.Data.QuestInfo = {
      [1] = { 40, nil, "Warrior only", nil, 1 },          -- class mask: warrior
      [2] = { 40, nil, "Orc only", "H", nil, 2 },         -- race mask: orc
      [3] = { 40, nil, "Anyone", nil },
      [4] = { 40, nil, "Mage or warlock", nil, 128 + 256 },
    }
    fn()
    MakeSpace.Data.QuestInfo = saved
  end

  it("leaves out quests only another class can take", function()
    withInfo(function()
      local mage = MakeSpace.Verdict.QuestsThatMatter({ 1, 3, 4 }, { faction = "Horde", class = "MAGE", race = "Orc" })
      local warrior = MakeSpace.Verdict.QuestsThatMatter({ 1, 3, 4 }, { faction = "Horde", class = "WARRIOR", race = "Orc" })
      assert.are.equal(2, #mage)
      assert.are.equal(3, mage[1])
      assert.are.equal(4, mage[2])
      assert.are.equal(2, #warrior)
      assert.are.equal(1, warrior[1])
    end)
  end)

  it("leaves out quests only other races can take", function()
    withInfo(function()
      local orc = MakeSpace.Verdict.QuestsThatMatter({ 2, 3 }, { faction = "Horde", class = "MAGE", race = "Orc" })
      local troll = MakeSpace.Verdict.QuestsThatMatter({ 2, 3 }, { faction = "Horde", class = "MAGE", race = "Troll" })
      assert.are.equal(2, #orc)
      assert.are.equal(1, #troll)
      assert.are.equal(3, troll[1])
    end)
  end)

  it("keeps every quest when the class or race is not known", function()
    withInfo(function()
      assert.are.equal(4, #MakeSpace.Verdict.QuestsThatMatter({ 1, 2, 3, 4 }, { faction = "Horde" }))
      -- a race the table does not know (a newer one) is never filtered on
      assert.are.equal(4, #MakeSpace.Verdict.QuestsThatMatter({ 1, 2, 3, 4 },
        { faction = "Horde", race = "SomeNewRace" }))
    end)
  end)
end)

describe("Verdict.QuestsThatMatter", function()
  local savedInfo

  local function withQuestInfo(info)
    savedInfo = MakeSpace.Data.QuestInfo
    MakeSpace.Data.QuestInfo = info
  end

  local function restore()
    MakeSpace.Data.QuestInfo = savedInfo
  end

  it("drops quests only the other faction can take", function()
    withQuestInfo({
      [1] = { 10, "Elwynn Forest", "Alliance version", "A" },
      [2] = { 10, "Durotar", "Horde version", "H" },
    })

    local alliance = MakeSpace.Verdict.QuestsThatMatter({ 1, 2 }, "Alliance")
    local horde = MakeSpace.Verdict.QuestsThatMatter({ 1, 2 }, "Horde")
    restore()

    assert.are.equal(1, #alliance)
    assert.are.equal(1, alliance[1])
    assert.are.equal(1, #horde)
    assert.are.equal(2, horde[1])
  end)

  it("counts a crafting writ only while it is in the quest log", function()
    withQuestInfo({ [7] = { 60, nil, "Craftsman's Writ: Small Silk Pack" } })

    local idle = MakeSpace.Verdict.QuestsThatMatter({ 7 }, { faction = "Horde" })
    local noLog = MakeSpace.Verdict.QuestsThatMatter({ 7 },
        { faction = "Horde", inLog = function() return false end })
    local active = MakeSpace.Verdict.QuestsThatMatter({ 7 },
        { faction = "Horde", inLog = function(id) return id == 7 end })
    restore()

    assert.are.equal(0, #idle)
    assert.are.equal(0, #noLog)
    assert.are.equal(1, #active)
  end)

  it("keeps quests open to both factions", function()
    withQuestInfo({ [3] = { 40, "Tanaris", "Neutral quest" } })

    local kept = MakeSpace.Verdict.QuestsThatMatter({ 3 }, "Horde")
    restore()

    assert.are.equal(1, #kept)
  end)

  it("keeps quests it has no data for, so the item stays needed", function()
    withQuestInfo({})

    local kept = MakeSpace.Verdict.QuestsThatMatter({ 99 }, "Alliance")
    restore()

    assert.are.equal(1, #kept)
  end)

  it("leaves out the cloth donation quests, whatever the faction", function()
    withQuestInfo({
      [7813] = { 60, "Undercity", "A Donation of Wool", "H" },
      [5] = { 20, "Barrens", "Wool for the Wolves", nil },
      [8607] = { 60, "Orgrimmar", "The Horde Needs Mageweave Bandages!", "H" },
      [8517] = { 60, "Ironforge", "The Alliance Needs Linen Bandages!", "A" },
      [6] = { 30, "Barrens", "The Orgrimmar Legion Needs Mojo!", nil },
    })

    assert.is_true(MakeSpace.Verdict.IsIgnoredQuest(8607))
    assert.is_true(MakeSpace.Verdict.IsIgnoredQuest(8517))
    assert.is_false(MakeSpace.Verdict.IsIgnoredQuest(6))
    local horde = MakeSpace.Verdict.QuestsThatMatter({ 7813, 5 }, "Horde")
    local unknown = MakeSpace.Verdict.QuestsThatMatter({ 7813, 5 }, nil)
    local ignored = MakeSpace.Verdict.IsIgnoredQuest(7813)
    restore()

    assert.are.equal(1, #horde)
    assert.are.equal(5, horde[1])
    assert.are.equal(1, #unknown)
    assert.is_true(ignored)
  end)

  it("keeps everything when the faction is unknown", function()
    withQuestInfo({ [2] = { 10, "Durotar", "Horde version", "H" } })

    local kept = MakeSpace.Verdict.QuestsThatMatter({ 2 }, nil)
    restore()

    assert.are.equal(1, #kept)
  end)

  it("returns an empty list when every quest belongs to the other faction", function()
    withQuestInfo({ [2] = { 10, "Durotar", "Horde version", "H" } })

    local kept = MakeSpace.Verdict.QuestsThatMatter({ 2 }, "Alliance")
    restore()

    assert.are.equal(0, #kept)
  end)
end)

describe("Outgeared white armor", function()
  local state = { level = 30, professionNames = {}, professionSkillLines = {} }

  local function whiteArmor(overrides)
    local item = {
      id = 1001, quality = 1, isEquippable = true, classID = 4,
      itemLevel = 12, isBound = false,
      equippedInSlots = { { quality = 2, itemLevel = 20 } },
    }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("is green when every slot holds a better-than-white item of equal or higher level", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(whiteArmor(), state)

    assert.are.equal("green", verdict)
    assert.are.equal("Worse than your equipped gear", reason)
  end)

  it("is silent when the equipped item is also white", function()
    local item = whiteArmor({ equippedInSlots = { { quality = 1, itemLevel = 30 } } })

    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("is silent when the slot is empty or unknown", function()
    local unknown = whiteArmor()
    unknown.equippedInSlots = nil

    assert.is_nil(MakeSpace.Verdict.Evaluate(unknown, state))
    assert.is_nil(MakeSpace.Verdict.Evaluate(whiteArmor({ equippedInSlots = {} }), state))
  end)

  it("needs both ring or trinket slots to be better", function()
    local oneWeak = whiteArmor({
      equippedInSlots = { { quality = 2, itemLevel = 20 }, { quality = 1, itemLevel = 5 } },
    })
    local bothBetter = whiteArmor({
      equippedInSlots = { { quality = 2, itemLevel = 20 }, { quality = 3, itemLevel = 25 } },
    })

    assert.is_nil(MakeSpace.Verdict.Evaluate(oneWeak, state))
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(bothBetter, state)))
  end)

  it("leaves green and better items alone", function()
    local green = whiteArmor({ quality = 2 })

    assert.is_nil(MakeSpace.Verdict.Evaluate(green, state))
  end)

  it("leaves weapons alone", function()
    local weapon = whiteArmor({ classID = 2 })

    assert.is_nil(MakeSpace.Verdict.Evaluate(weapon, state))
  end)

  it("never overrides a kept item", function()
    local kept = whiteArmor({ isKept = true })

    assert.is_nil(MakeSpace.Verdict.Evaluate(kept, state))
  end)
end)

describe("White gear against what you wear, by its numbers", function()
  local state = { level = 30, playerClass = "WARRIOR", professionNames = {}, professionSkillLines = {} }
  local function evaluate(item) return (MakeSpace.Verdict.Evaluate(item, state)) end

  local function armor(overrides)
    local item = { id = 1101, quality = 1, isEquippable = true, classID = 4, subClassID = 2,
      itemLevel = 12, isBound = false, armor = 20,
      equippedInSlots = { { quality = 0, itemLevel = 5, armor = 30 } } }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  local function sword(overrides)
    local item = { id = 1201, quality = 1, isEquippable = true, classID = 2, subClassID = 7,
      equipSlot = "INVTYPE_WEAPON", itemLevel = 12, isBound = false, dps = 6,
      equippedInSlots = { { quality = 1, itemLevel = 12, dps = 10.5, subClassID = 0, equipSlot = "INVTYPE_WEAPON" } },
      offHand = { quality = 2, itemLevel = 12 } }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("armor: green when what you wear has the same or more armor, even if it is gray", function()
    assert.are.equal("green", evaluate(armor()))
    assert.are.equal("green", evaluate(armor({ equippedInSlots = { { quality = 1, itemLevel = 5, armor = 20 } } })))
  end)

  it("armor: silent when the white one has more armor, or either amount is unknown", function()
    assert.is_nil(evaluate(armor({ armor = 40 })))
    assert.is_nil(evaluate(armor({ armor = false })))
    assert.is_nil(evaluate(armor({ equippedInSlots = { { quality = 0, itemLevel = 5 } } })))
  end)

  it("armor: silent for an empty slot, and needs every slot to be as good", function()
    assert.is_nil(evaluate(armor({ equippedInSlots = { { quality = 0, itemLevel = 0 } } })))
    assert.is_nil(evaluate(armor({ equippedInSlots = { { quality = 0, itemLevel = 5, armor = 30 },
                                                       { quality = 0, itemLevel = 5, armor = 10 } } })))
  end)

  it("armor: gear you cannot wear yet is not outgrown", function()
    assert.is_nil(evaluate(armor({ reqLevel = 35 })))
  end)

  it("armor: a ring, neck or item with an effect is not compared", function()
    assert.is_nil(evaluate(armor({ subClassID = 0 })))
    assert.is_nil(evaluate(armor({ hasEffect = true })))
  end)

  it("weapon: green when the weapon in the same hand has well more damage per second", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(sword(), state)
    assert.are.equal("green", verdict)
    assert.are.equal("Worse than your equipped gear", reason)
  end)

  -- A slow weapon with less damage per second can still hit harder, which matters for
  -- the abilities that strike once. A flat margin keeps the near calls silent.
  it("weapon: the worn one must have at least half again the damage per second", function()
    assert.are.equal("green", evaluate(sword({ dps = 7 })))   -- 10.5 is exactly 1.5 times 7
    assert.is_nil(evaluate(sword({ dps = 7.5 })))
    assert.is_nil(evaluate(sword({ dps = 8.2 })))
  end)

  it("weapon: silent when it hits harder or the numbers are unknown", function()
    assert.is_nil(evaluate(sword({ dps = 12 })))
    assert.is_nil(evaluate(sword({ dps = 10.5 })))
    assert.is_nil(evaluate(sword({ dps = false })))
    assert.is_nil(evaluate(sword({ equippedInSlots = { { quality = 1, itemLevel = 12 } } })))
  end)

  it("weapon: a two-hander is only compared with a two-hander", function()
    local twoHander = sword({ equipSlot = "INVTYPE_2HWEAPON" })
    assert.is_nil(evaluate(twoHander))
    twoHander.equippedInSlots[1].equipSlot = "INVTYPE_2HWEAPON"
    assert.are.equal("green", evaluate(twoHander))
    -- and a one-hander against a worn two-hander says nothing either
    local oneHander = sword()
    oneHander.equippedInSlots[1].equipSlot = "INVTYPE_2HWEAPON"
    assert.is_nil(evaluate(oneHander))
  end)

  it("weapon: a one-hander that beats your off-hand weapon may be the off-hand", function()
    local better = sword({ offHand = { quality = 1, itemLevel = 5, dps = 6, isWeapon = true } })
    assert.is_nil(evaluate(better))
    local worse = sword({ offHand = { quality = 1, itemLevel = 5, dps = 9, isWeapon = true } })
    assert.are.equal("green", evaluate(worse))
    -- close is not enough: the off hand must have half again as much too
    assert.is_nil(evaluate(sword({ offHand = { quality = 1, itemLevel = 5, dps = 8, isWeapon = true } })))
  end)

  it("weapon: an off-hand weapon whose damage could not be read keeps the one-hander", function()
    assert.is_nil(evaluate(sword({ offHand = { quality = 1, itemLevel = 5, isWeapon = true } })))
  end)

  it("weapon: an empty off hand keeps a one-hander when the class can dual wield", function()
    assert.is_nil(evaluate(sword({ offHand = { quality = 0, itemLevel = 0 } })))
    local priest = { level = 30, playerClass = "PRIEST", professionNames = {}, professionSkillLines = {} }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(sword({ offHand = { quality = 0, itemLevel = 0 } }), priest)))
    assert.is_nil(evaluate(sword({ offHand = false })))
  end)

  it("weapon: a rogue keeps a dagger, which the class abilities need", function()
    local rogue = { level = 30, playerClass = "ROGUE", professionNames = {}, professionSkillLines = {} }
    local dagger = sword({ subClassID = 15, offHand = { quality = 2, itemLevel = 12 } })
    assert.is_nil((MakeSpace.Verdict.Evaluate(dagger, rogue)))
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(sword({ offHand = { quality = 2, itemLevel = 12 } }), rogue)))
  end)

  it("weapon: gear you cannot use yet, and weapons with an effect, are left alone", function()
    assert.is_nil(evaluate(sword({ reqLevel = 35 })))
    assert.is_nil(evaluate(sword({ hasEffect = true })))
  end)

  it("weapon: ranged weapons are not compared, since the kinds do not replace each other", function()
    for _, slot in ipairs({ "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN" }) do
      local bow = sword({ equipSlot = slot })
      bow.equippedInSlots[1].equipSlot = slot
      assert.is_nil(evaluate(bow))
    end
  end)

  it("weapon: only white ones", function()
    assert.is_nil(evaluate(sword({ quality = 2 })))
  end)
end)

describe("Dungeon items that drop again", function()
  local HEAD = 12534
  local function head(overrides)
    local item = { id = HEAD, classID = 12, quality = 1, count = 1, sellPrice = 0,
      questItemQuestIDs = { 4867 }, allQuestObjectivesCompleted = false }
    for k, v in pairs(overrides or {}) do item[k] = v end
    return item
  end
  local function stateIn(instanceType)
    return { level = 55, playerClass = "WARRIOR", instanceType = instanceType,
      professionNames = {}, professionSkillLines = {} }
  end
  local function withData(fn)
    local saved = MakeSpace.Data.DungeonItems
    MakeSpace.Data.DungeonItems = { [HEAD] = { where = "Lower Blackrock Spire" } }
    fn()
    MakeSpace.Data.DungeonItems = saved
  end

  it("is green out in the world, whatever quest still lists it", function()
    withData(function()
      local verdict, reason, _, _, rule = MakeSpace.Verdict.Evaluate(head(), stateIn("none"))
      assert.are.equal("green", verdict)
      assert.are.equal("dungeon_item", rule)
      assert.are.equal("Drops again in Lower Blackrock Spire", reason)
    end)
  end)

  it("says nothing inside any instance, so a dungeon id that is wrong cannot make a wrong green", function()
    withData(function()
      for _, kind in ipairs({ "party", "raid", "pvp", "arena", "scenario" }) do
        assert.is_nil((MakeSpace.Verdict.Evaluate(head(), stateIn(kind))), kind)
      end
    end)
  end)

  it("says nothing when the game did not say where you are", function()
    withData(function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(head(), stateIn(nil))))
    end)
  end)

  it("leaves an item that is not on the list alone", function()
    withData(function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(head({ id = 99999 }), stateIn("none"))))
    end)
  end)

  it("still obeys a Keep mark", function()
    withData(function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(head({ isKept = true }), stateIn("none"))))
    end)
  end)
end)

describe("Mage scrolls", function()
  -- The untranslated scrolls carry a scrambled name in capitals and nothing else that
  -- marks them, so the name is what is read.
  local function scroll(overrides)
    local item = { id = 281015, name = "Scroll: DOST OREM", classID = 0, subClassID = 4, quality = 1,
      count = 1, sellPrice = 15 }
    for k, v in pairs(overrides or {}) do item[k] = v end
    return item
  end
  local function stateFor(class)
    return { level = 30, playerClass = class, professionNames = {}, professionSkillLines = {} }
  end

  it("is a yellow hint for a class that cannot read it, saying who uses it", function()
    local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(scroll(), stateFor("WARRIOR"))
    assert.are.equal("yellow", verdict)
    assert.are.equal("mage_scroll", rule)
    assert.are.equal("Mage scroll", heading.title)
    assert.is_truthy(reason:find("Mages", 1, true))
  end)

  it("is a yellow hint for a Mage too, who can decipher it", function()
    local verdict, _, _, _, rule, heading = MakeSpace.Verdict.Evaluate(scroll(), stateFor("MAGE"))
    assert.are.equal("yellow", verdict)
    assert.are.equal("mage_scroll", rule)
    assert.is_truthy(heading.detail:find("Comprehension", 1, true))
  end)

  it("is never a green, however little it is worth", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(scroll({ sellPrice = 0 }), stateFor("WARRIOR"))))
  end)

  it("does not say what the auction pays, the price line does", function()
    for _, class in ipairs({ "MAGE", "WARRIOR" }) do
      local _, reason = MakeSpace.Verdict.Evaluate(scroll(), stateFor(class))
      assert.is_nil(reason:find("auction", 1, true))
    end
  end)

  -- Every undeciphered scroll in the game's item tables when this was written (build
  -- 1.60.1.71037). A name the rule misses is a scroll that gets no hint.
  it("recognises every untranslated scroll the game had in build 1.60.1", function()
    local names = {
      "Scroll: KWYJIBO", "Scroll: WUBBA WUBBA", "Scroll: CWAL", "Scroll: CHAP BALK WELLES",
      "Scroll: LOWER PING WHOMEVER", "Scroll: VOCE WELL", "Scroll: OMIT KESA", "Scroll: STHENIC LUNATE",
      "Scroll: UPDOG", "Scroll: TOPAZ YORAK", "Scroll: PEATCHY ATTAX", "Scroll: SHOOBEEDOOP",
      "Scroll: THAW WORDS", "Scroll: DOST OREM", "Scroll: FORGOT HOOF THUD", "Scroll: KEEP CLEF FOCI",
      "Scroll: RARE SERVICHI RADAR",
    }
    assert.are.equal(17, #names)
    for _, name in ipairs(names) do
      local verdict, _, _, _, rule = MakeSpace.Verdict.Evaluate(scroll({ name = name }), stateFor("WARRIOR"))
      assert.are.equal("yellow", verdict, name)
      assert.are.equal("mage_scroll", rule, name)
    end
  end)

  it("does not take a translated scroll, another consumable or a quest item for one", function()
    local state = stateFor("WARRIOR")
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll({ name = "Scroll: Create Mana Gem" }), state)))
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll({ name = "Scroll of Agility" }), state)))
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll({ subClassID = 1, name = "Scroll: ABC DEF" }), state)))
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll({ classID = 12, name = "Scroll: ABC DEF" }), state)))
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll({ name = false }), state)))
  end)
end)

describe("Verdict.FormatMoney", function()
  it("writes gold, silver and copper, leaving out zero parts", function()
    assert.are.equal("1g 20s 5c", MakeSpace.Verdict.FormatMoney(12005))
    assert.are.equal("2g", MakeSpace.Verdict.FormatMoney(20000))
    assert.are.equal("45s", MakeSpace.Verdict.FormatMoney(4500))
    assert.are.equal("7c", MakeSpace.Verdict.FormatMoney(7))
    assert.are.equal("0c", MakeSpace.Verdict.FormatMoney(0))
  end)
end)

describe("Gray items by vendor value", function()
  local function gray(overrides)
    local item = {
      id = 7001, quality = 0, classID = 15, isBound = false,
      sellPrice = 10, count = 1,
    }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  local function stateAtLevel(level)
    return { level = level, professionNames = {}, professionSkillLines = {} }
  end

  it("cheap grays are green and say what they sell for", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(gray(), stateAtLevel(30))

    assert.are.equal("green", verdict)
    assert.are.equal("Cheapest gray, sells for 10c", reason)
  end)

  it("gray gear for an empty slot gets no green before level 10: it is better than nothing", function()
    local gear = gray({ isEquippable = true, classID = 4, subClassID = 1,
      equippedInSlots = { { quality = 0, itemLevel = 0 } } })
    assert.is_nil((MakeSpace.Verdict.Evaluate(gear, stateAtLevel(5))))
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(gear, stateAtLevel(10))))
  end)

  it("gray gear for a slot you wear something in stays green before level 10", function()
    local gear = gray({ isEquippable = true, classID = 4, subClassID = 1,
      equippedInSlots = { { quality = 1, itemLevel = 5 } } })
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(gear, stateAtLevel(5))))
  end)

  it("gray gear with an unknown slot state is judged as before", function()
    local gear = gray({ isEquippable = true, classID = 4, subClassID = 1 })
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(gear, stateAtLevel(5))))
  end)

  it("a gray with a Use effect gets no green: it may still do something", function()
    local verdict = MakeSpace.Verdict.Evaluate(gray({ canBeUsed = true }), stateAtLevel(30))
    assert.is_nil(verdict)
  end)

  it("a gray with a Use effect and no vendor value gets no green either", function()
    local verdict = MakeSpace.Verdict.Evaluate(gray({ canBeUsed = true, sellPrice = 0 }), stateAtLevel(30))
    assert.is_nil(verdict)
  end)

  -- A gray nobody will buy is not a leftover but a token: the game's own quest items that
  -- are gray (the Story of Morgan Ladimore, Memories of Valor) have no sell price and are
  -- in no quest table, so "cheapest gray" used to light them first. Of the 1,497 grays in
  -- the client data that do sell, none is in the quest data.
  it("a gray with no vendor value gets no verdict: it is a token, not junk", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(gray({ sellPrice = 0 }), stateAtLevel(30))))
  end)

  it("the gray quest items the guides ask you to hold get no green while the quest is open", function()
    local morgan = { id = 2154, name = "The Story of Morgan Ladimore", quality = 0, classID = 15,
      subClassID = 0, bindType = 1, isBound = true, sellPrice = 0, count = 1 }
    local valor = { id = 281149, name = "Memories of Valor", quality = 0, classID = 15,
      subClassID = 0, bindType = 1, isBound = true, sellPrice = 0, count = 1 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(morgan, stateAtLevel(30))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(valor, stateAtLevel(24))))
  end)

  it("a gray the game flags as a quest item gets no green, whatever it sells for", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(gray({ gameQuestItem = true }), stateAtLevel(30))))
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(gray({ gameQuestItem = false }), stateAtLevel(30))))
  end)

  it("a gray that sells for even 1c is still judged by its value", function()
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(gray({ sellPrice = 1 }), stateAtLevel(30))))
  end)

  it("a gray that sells for real money is yellow and says so", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(gray({ sellPrice = 500 }), stateAtLevel(30))

    assert.are.equal("yellow", verdict)
    assert.are.equal("Cheapest gray, sells for 5s", reason)
  end)

  it("judges the whole stack, not one item", function()
    local verdict = MakeSpace.Verdict.Evaluate(gray({ sellPrice = 20, count = 20 }), stateAtLevel(30))

    assert.are.equal("yellow", verdict)
  end)

  it("the bar rises with level: 60c is worth a glance at level 1 but not at level 60", function()
    local early = MakeSpace.Verdict.Evaluate(gray({ sellPrice = 60 }), stateAtLevel(1))
    local late = MakeSpace.Verdict.Evaluate(gray({ sellPrice = 60 }), stateAtLevel(60))

    assert.are.equal("yellow", early)
    assert.are.equal("green", late)
  end)

  it("climbs faster after level 30: a 20s gray is worth a glance at 40 but plain junk at 60", function()
    local at40 = MakeSpace.Verdict.Evaluate(gray({ sellPrice = 2000 }), stateAtLevel(40))
    local at60 = MakeSpace.Verdict.Evaluate(gray({ sellPrice = 2000 }), stateAtLevel(60))
    local rich = MakeSpace.Verdict.Evaluate(gray({ sellPrice = 2600 }), stateAtLevel(60))

    assert.are.equal("yellow", at40)
    assert.are.equal("green", at60)
    assert.are.equal("yellow", rich)
  end)

  it("leaves a gray alone while a quest still lists it", function()
    local verdict = MakeSpace.Verdict.Evaluate(gray({ questItemQuestIDs = { 55 } }), stateAtLevel(30))

    assert.is_nil(verdict)
  end)

  it("leaves a gray alone when a recipe uses it", function()
    MakeSpace.Data.ReagentProfessions = { [7001] = { { "Cooking", 1, 1, 50 } } }

    local verdict = MakeSpace.Verdict.Evaluate(gray(), stateAtLevel(30))
    MakeSpace.Data.ReagentProfessions = nil

    assert.is_nil(verdict)
  end)

  it("does not touch white or better items", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(gray({ quality = 1 }), stateAtLevel(30))))
  end)

  it("keeps a kept gray silent and a flagged gray yellow", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(gray({ isKept = true }), stateAtLevel(30))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(gray({ isFlagged = true }), stateAtLevel(30))))
  end)
end)

describe("Unused trade goods that sell well", function()
  local function unusedTradeGood(overrides)
    local item = { id = 7002, quality = 1, classID = 7, subClassID = 9, isBound = false, sellPrice = 0, count = 1 }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  local state = { level = 30, professionNames = {}, professionSkillLines = {} }

  it("a cheap unused trade good is still green", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(unusedTradeGood({ sellPrice = 20 }), state)

    assert.are.equal("green", verdict)
    assert.are.equal("Not used for any quest or recipe", reason)
  end)

  it("one that sells for real money is yellow and says how much", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(unusedTradeGood({ sellPrice = 4000 }), state)

    assert.are.equal("yellow", verdict)
    assert.are.equal("Not used for any quest or recipe, sells for 40s", reason)
  end)

  it("a stack of cheap ones can add up to yellow", function()
    local verdict = MakeSpace.Verdict.Evaluate(unusedTradeGood({ sellPrice = 50, count = 20 }), state)

    assert.are.equal("yellow", verdict)
  end)

  it("things you use directly are never called unused: parts, devices, explosives, rods, oils, generic goods", function()
    for _, subClassID in ipairs({ 0, 1, 2, 3, 11, 12, 14, 15 }) do
      assert.is_nil((MakeSpace.Verdict.Evaluate(unusedTradeGood({ sellPrice = 20, subClassID = subClassID }), state)))
    end
  end)

  it("a known-use item such as a Greenhouse seed is never called unused", function()
    MakeSpace.Data.ProtectedItems = { [268415] = "Herb seed, used in the Herbalism Greenhouse" }
    local seed = unusedTradeGood({ id = 268415, sellPrice = 10, subClassID = 9 })
    assert.is_nil((MakeSpace.Verdict.Evaluate(seed, state)))
    MakeSpace.Data.ProtectedItems = nil
  end)

  it("an item with no vendor value is a token, not a leftover, so it gets no verdict", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(unusedTradeGood({ sellPrice = 0 }), state)))
  end)
end)

describe("White armor your class can't wear", function()
  local function whiteArmor(subClassID, overrides)
    local item = {
      id = 8001, quality = 1, isEquippable = true, classID = 4,
      subClassID = subClassID, itemLevel = 12, isBound = false,
    }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  local function stateFor(class)
    return { level = 30, playerClass = class, professionNames = {}, professionSkillLines = {} }
  end

  it("mail on a rogue is green and says why", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(whiteArmor(3), stateFor("ROGUE"))

    assert.are.equal("green", verdict)
    assert.are.equal("Rogues can't wear mail", reason)
  end)

  it("plate and leather are checked per class", function()
    assert.are.equal("Hunters can't wear plate",
      select(2, MakeSpace.Verdict.Evaluate(whiteArmor(4), stateFor("HUNTER"))))
    assert.are.equal("Mages can't wear leather",
      select(2, MakeSpace.Verdict.Evaluate(whiteArmor(2), stateFor("MAGE"))))
  end)

  it("shields and class relics follow the same rule", function()
    assert.are.equal("Rogues can't use shields",
      select(2, MakeSpace.Verdict.Evaluate(whiteArmor(6), stateFor("ROGUE"))))
    assert.are.equal("Priests can't use totems",
      select(2, MakeSpace.Verdict.Evaluate(whiteArmor(9), stateFor("PRIEST"))))
  end)

  it("armor the class learns later is green until that level", function()
    local early = MakeSpace.Verdict.Evaluate(whiteArmor(4), stateFor("WARRIOR"))
    local _, reason = MakeSpace.Verdict.Evaluate(whiteArmor(4), stateFor("WARRIOR"))

    assert.are.equal("green", early)
    assert.are.equal("Warriors can't wear plate until level 40", reason)
    local _, shamanReason = MakeSpace.Verdict.Evaluate(whiteArmor(3), stateFor("SHAMAN"))
    assert.are.equal("Shamans can't wear mail until level 40", shamanReason)
  end)

  it("goes silent once the class can wear it", function()
    local atForty = { level = 40, playerClass = "WARRIOR", professionNames = {}, professionSkillLines = {} }

    assert.is_nil((MakeSpace.Verdict.Evaluate(whiteArmor(4), atForty)))
    assert.is_nil((MakeSpace.Verdict.Evaluate(whiteArmor(1), stateFor("MAGE"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(whiteArmor(3), stateFor("WARRIOR"))))
  end)

  it("stays silent for classes it doesn't know", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(whiteArmor(3), stateFor("SOMETHINGNEW"))))
  end)

  it("takes priority over the outgeared-white wording", function()
    local item = whiteArmor(3, { equippedInSlots = { { quality = 2, itemLevel = 20 } } })

    local _, reason = MakeSpace.Verdict.Evaluate(item, stateFor("ROGUE"))

    assert.are.equal("Rogues can't wear mail", reason)
  end)

  it("only applies to white armor", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(whiteArmor(3, { quality = 2 }), stateFor("ROGUE"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(whiteArmor(3, { classID = 2 }), stateFor("ROGUE"))))
  end)
end)

describe("Verdict.SilenceAllButCheapest", function()
  local function entry(key, bag, slot, value)
    return { key = key, bag = bag, slot = slot, value = value }
  end

  it("keeps only the cheapest entry green", function()
    local silenced = MakeSpace.Verdict.SilenceAllButCheapest({
      entry("0:1", 0, 1, 50), entry("0:2", 0, 2, 5), entry("1:1", 1, 1, 20),
    }, 1)

    assert.is_nil(silenced["0:2"])
    assert.is_truthy(silenced["0:1"])
    assert.is_truthy(silenced["1:1"])
  end)

  it("breaks ties by bag and slot so the choice is stable", function()
    local silenced = MakeSpace.Verdict.SilenceAllButCheapest({
      entry("2:3", 2, 3, 10), entry("1:9", 1, 9, 10), entry("1:2", 1, 2, 10),
    }, 1)

    assert.is_nil(silenced["1:2"])
    assert.is_truthy(silenced["1:9"])
    assert.is_truthy(silenced["2:3"])
  end)

  it("silences nothing when there are no more entries than allowed", function()
    local silenced = MakeSpace.Verdict.SilenceAllButCheapest({ entry("0:1", 0, 1, 5) }, 1)

    assert.is_nil(next(silenced))
  end)

  it("lets more through when the limit is raised", function()
    local silenced = MakeSpace.Verdict.SilenceAllButCheapest({
      entry("0:1", 0, 1, 1), entry("0:2", 0, 2, 2), entry("0:3", 0, 3, 3),
    }, 2)

    assert.is_nil(silenced["0:1"])
    assert.is_nil(silenced["0:2"])
    assert.is_truthy(silenced["0:3"])
  end)

  it("gray verdicts carry the tag the scanner uses to find them", function()
    local item = { id = 1, quality = 0, classID = 15, sellPrice = 5, count = 1 }
    local _, _, _, tag = MakeSpace.Verdict.Evaluate(item, { level = 30 })

    assert.are.equal(MakeSpace.Verdict.POOR_QUALITY_TAG, tag)
  end)
end)

describe("Reason wording", function()
  local state = { level = 30, playerClass = "ROGUE", professionNames = {}, professionSkillLines = {} }

  it("unwearable white armor keeps its reason short, with no price", function()
    local item = {
      id = 9001, quality = 1, isEquippable = true, classID = 4, subClassID = 3,
      itemLevel = 10, sellPrice = 120, count = 1,
    }

    local _, reason = MakeSpace.Verdict.Evaluate(item, state)

    assert.are.equal("Rogues can't wear mail", reason)
  end)

  it("a green is sellable when a vendor buys it, and only then", function()
    local item = {
      id = 9001, quality = 1, isEquippable = true, classID = 4, subClassID = 3,
      itemLevel = 10, sellPrice = 120, count = 1,
    }
    local verdict = MakeSpace.Verdict.Evaluate(item, state)
    assert.are.equal("green", verdict)
    assert.is_truthy(MakeSpace.Verdict.Sellable(item, verdict))

    item.sellPrice = 0
    verdict = MakeSpace.Verdict.Evaluate(item, state)
    assert.are.equal("green", verdict)
    assert.is_truthy(not MakeSpace.Verdict.Sellable(item, verdict))
    assert.is_truthy(not MakeSpace.Verdict.Sellable({ sellPrice = 50 }, "yellow"))
  end)

  it("the gray that keeps its dot says it is the cheapest", function()
    assert.are.equal("Cheapest gray, sells for 5c", MakeSpace.Verdict.PoorQualityReason(5))
  end)
end)

describe("Level gap and item level", function()
  local state = { level = 18, professions = {}, class = "WARRIOR" }
  local function gear(reqLevel, itemLevel)
    return { id = 990100, isBound = true, isEquippable = true, quality = 2, classID = 4,
             reqLevel = reqLevel, itemLevel = itemLevel, count = 1 }
  end

  it("does not call gear low level when its item level is above the player's level", function()
    local verdict = MakeSpace.Verdict.Evaluate(gear(8, 24), state)
    assert.is_nil(verdict)
  end)

  it("still flags gear whose requirement and item level are both well below", function()
    local verdict = MakeSpace.Verdict.Evaluate(gear(5, 6), state)
    assert.are.equal("yellow", verdict)
  end)
end)

describe("Reagents are never made safe by a finished quest", function()
  local state = { level = 30, professions = {}, class = "DRUID" }

  it("leaves an Alchemy herb that finished quests also use without a verdict", function()
    MakeSpace.Data.ReagentProfessions = { [2449] = { { "Alchemy", 9, 20, 175 } } }
    local verdict = MakeSpace.Verdict.Evaluate({
      id = 2449, classID = 7, quality = 1, count = 1,
      questItemQuestIDs = { 6123, 6128 }, allQuestObjectivesCompleted = true,
    }, state)
    assert.is_nil(verdict)
    MakeSpace.Data.ReagentProfessions = {}
  end)

  it("still marks a plain quest item green once its quests are done", function()
    MakeSpace.Data.ReagentProfessions = {}
    local verdict = MakeSpace.Verdict.Evaluate({
      id = 990200, classID = 12, quality = 1, count = 1,
      questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = true,
    }, state)
    assert.are.equal("green", verdict)
  end)
end)

describe("Level gap: rare gear and vendor wording", function()
  local state = { level = 40, professions = {}, class = "WARRIOR" }
  local function gear(quality)
    return { id = 990400, isBound = true, isEquippable = true, quality = quality, classID = 4,
             reqLevel = 10, itemLevel = 12, sellPrice = 300, count = 1 }
  end

  it("is green and tagged for vendoring when ordinary gear is far below", function()
    local item = gear(2)
    local verdict = MakeSpace.Verdict.Evaluate(item, state)
    assert.are.equal("green", verdict)
    assert.is_truthy(MakeSpace.Verdict.Sellable(item, verdict))
  end)

  it("is only yellow for rare and better gear, however far below", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(gear(3), state)))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(gear(4), state)))
  end)
end)


describe("A yellow hint does not hide a later green", function()
  it("white boots below your level are green when blue boots outclass them", function()
    local item = { id = 33900, isBound = true, isEquippable = true, classID = 4,
      quality = 1, reqLevel = 8, itemLevel = 10,
      equippedInSlots = { { quality = 3, itemLevel = 20 } } }
    local verdict, reason = MakeSpace.Verdict.Evaluate(item, { class = "Warrior", race = "Tauren", level = 20 })
    assert.are.equal("green", verdict)
    assert.are.equal("Worse than your equipped gear", reason)
  end)

  it("stays yellow when nothing else is certain", function()
    local item = { id = 33901, isBound = true, isEquippable = true, classID = 4,
      quality = 1, reqLevel = 8, itemLevel = 10 }
    local verdict = MakeSpace.Verdict.Evaluate(item, { class = "Warrior", race = "Tauren", level = 20 })
    assert.are.equal("yellow", verdict)
  end)
end)

describe("White armor against any green or better you wear", function()
  local state = { class = "Warrior", race = "Tauren", level = 20 }
  local function white(overrides)
    local item = { id = 33950, isBound = false, isEquippable = true, classID = 4,
      quality = 1, reqLevel = 10, itemLevel = 25,
      equippedInSlots = { { quality = 2, itemLevel = 8 } } }
    for k, v in pairs(overrides or {}) do item[k] = v end
    return item
  end

  it("is green even when the white has the higher item level", function()
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(white(), state)))
  end)

  it("is not green against a white or grey you wear", function()
    local item = white({ equippedInSlots = { { quality = 1, itemLevel = 30 } } })
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("is not green when you cannot wear it yet", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(white({ reqLevel = 25 }), state)))
  end)
end)

describe("Vendor reagents when the professions could not be read", function()
  local VENDOR_ID
  for id in pairs(MakeSpace.Data.VendorReagents) do VENDOR_ID = id; break end

  it("stays silent instead of calling a profession you may have unneeded", function()
    local item = { id = VENDOR_ID, classID = 7, quality = 1, count = 1, sellPrice = 5 }
    local base = { class = "Warrior", playerClass = "WARRIOR", level = 20,
      professionNames = {}, professionSkillLines = {} }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, base)))

    base.professionsKnown = false
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, base)))
  end)
end)

describe("Ordinary items that a finished quest also asked for", function()
  local state = { class = "Rogue", playerClass = "ROGUE", level = 30 }

  it("get no verdict, so a tool or mat the quest used is left alone", function()
    local tools = { id = 990401, classID = 15, quality = 1, sellPrice = 5, count = 1,
      questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = true }
    assert.is_nil((MakeSpace.Verdict.Evaluate(tools, state)))
  end)

  it("still go green when the game's own quest item is finished with", function()
    local scroll = { id = 990402, classID = 12, quality = 1, sellPrice = 0, count = 1,
      questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = true }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(scroll, state)))
  end)
end)

describe("Recipes and reagents you cannot use yet", function()
  local function state(professions, extra)
    local names, ranks = {}, {}
    for name, rank in pairs(professions) do names[name] = true; ranks[name] = rank end
    local s = { level = 30, professionNames = names, professionRanks = ranks,
                professionSkillLines = {}, professionsKnown = true }
    for key, value in pairs(extra or {}) do s[key] = value end
    return s
  end
  local function recipe(overrides)
    local item = { id = 9001, classID = 9, subClassID = 6, quality = 1, isBound = false }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local MITHRIL_BAR = { id = 3860, classID = 7, quality = 1, sellPrice = 400, count = 1 }
  -- Earlier specs swap the real table out, so give these tests their own.
  MakeSpace.Data.ReagentProfessions = {
    [3860] = { { "Alchemy", 1, 240, 240 }, { "Blacksmithing", 54, 200, 260 },
               { "Engineering", 37, 1, 320 } },
  }

  it("recipe for a profession you do not have is yellow and says whose it is", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(recipe(), state({ Mining = 50 }))

    assert.are.equal("yellow", verdict)
    assert.is_truthy(reason:find("You don't have this profession", 1, true))
  end)

  it("recipe whose level requirement is far above yours is needed later", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(recipe({ reqLevel = 45 }), state({ Alchemy = 100 }))

    assert.are.equal("yellow", verdict)
    assert.are.equal("Needed later, at level 45", reason)
  end)

  it("a recipe at or below your level is left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(recipe({ reqLevel = 30 }), state({ Alchemy = 100 }))))
  end)

  it("a recipe up to three levels above yours is left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(recipe({ reqLevel = 33 }), state({ Alchemy = 100 }))))
  end)

  it("a recipe four levels above yours is needed later", function()
    local _, reason = MakeSpace.Verdict.Evaluate(recipe({ reqLevel = 34 }), state({ Alchemy = 100 }))
    assert.are.equal("Needed later, at level 34", reason)
  end)

  it("recipe far above your skill is needed later", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(recipe({ requiredSkill = 200 }), state({ Alchemy = 100 }))

    assert.are.equal("yellow", verdict)
    assert.are.equal("Needed later, at Alchemy 200", reason)
  end)

  it("recipe within 25 skill points stays silent while you level the profession", function()
    local verdict = MakeSpace.Verdict.Evaluate(recipe({ requiredSkill = 125 }), state({ Alchemy = 100 }))

    assert.is_nil(verdict)
  end)

  it("recipe 26 skill points out of reach is needed later", function()
    local _, reason = MakeSpace.Verdict.Evaluate(recipe({ requiredSkill = 126 }), state({ Alchemy = 100 }))

    assert.are.equal("Needed later, at Alchemy 126", reason)
  end)

  it("a profession you have stopped leveling banks any recipe out of reach", function()
    local idleState = state({ Alchemy = 100 })
    idleState.professionIdle = { Alchemy = true }

    local _, reason = MakeSpace.Verdict.Evaluate(recipe({ requiredSkill = 101 }), idleState)
    assert.are.equal("Needed later, at Alchemy 101", reason)
    assert.is_nil((MakeSpace.Verdict.Evaluate(recipe({ requiredSkill = 100 }), idleState)))
  end)

  it("idle only counts for its own profession", function()
    local mixed = state({ Alchemy = 100, Tailoring = 100 })
    mixed.professionIdle = { Tailoring = true }

    assert.is_nil((MakeSpace.Verdict.Evaluate(recipe({ requiredSkill = 101 }), mixed)))
  end)

  it("recipe with an unknown skill requirement stays silent", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(recipe(), state({ Alchemy = 100 }))))
  end)

  it("says nothing about recipes while the profession list is incomplete", function()
    local verdict = MakeSpace.Verdict.Evaluate(recipe(), state({}, { professionsKnown = false }))

    assert.is_nil(verdict)
  end)

  it("recipes are never green, whatever else is true", function()
    local verdict = MakeSpace.Verdict.Evaluate(recipe({ requiredSkill = 300 }), state({ Alchemy = 1 }))

    assert.is_truthy(verdict ~= "green")
  end)

  it("reagent your profession will not use for a long while is needed later", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(MITHRIL_BAR, state({ Blacksmithing = 100 }))

    assert.are.equal("yellow", verdict)
    assert.are.equal("Needed later, from Blacksmithing 200", reason)
  end)

  it("reagent within reach stays silent", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(MITHRIL_BAR, state({ Blacksmithing = 160 }))))
  end)

  it("an active profession banks a reagent from 50 points out", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(MITHRIL_BAR, state({ Blacksmithing = 150 }))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(MITHRIL_BAR, state({ Blacksmithing = 149 }))))
  end)

  it("a profession that has gone quiet for a while banks it from 25 points out", function()
    local settling = state({ Blacksmithing = 175 })
    settling.professionSettling = { Blacksmithing = true }
    assert.is_nil((MakeSpace.Verdict.Evaluate(MITHRIL_BAR, settling)))
    settling.professionRanks.Blacksmithing = 174
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(MITHRIL_BAR, settling)))
  end)

  it("an idle profession banks a reagent from 25 points out, not on any shortfall", function()
    local idleState = state({ Blacksmithing = 199 })
    idleState.professionIdle = { Blacksmithing = true }
    assert.is_nil((MakeSpace.Verdict.Evaluate(MITHRIL_BAR, idleState)))
    idleState.professionRanks.Blacksmithing = 174
    local _, reason = MakeSpace.Verdict.Evaluate(MITHRIL_BAR, idleState)
    assert.are.equal("Needed later, from Blacksmithing 200", reason)
  end)

  it("reagent another of your professions already uses stays silent", function()
    local verdict = MakeSpace.Verdict.Evaluate(MITHRIL_BAR, state({ Blacksmithing = 100, Engineering = 100 }))

    assert.is_nil(verdict)
  end)

  it("reagent for professions you do not have is not a bank-it case", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(MITHRIL_BAR, state({ Mining = 50 }))))
  end)
end)

describe("Outleveled consumables", function()
  local function consumable(overrides)
    local item = { id = 9100, classID = 0, subClassID = 5, quality = 1, reqLevel = 5, count = 10, sellPrice = 4,
                  restoresHealthOrMana = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local function at(level)
    return { level = level, professionNames = {}, professionsKnown = true }
  end
  -- better: the scanner found a better (or equal and worth more) one of its kind in your bags
  local function judged(item, level, better)
    item.betterInBags = better
    return (MakeSpace.Verdict.Evaluate(item, at(level)))
  end

  it("food made for a level 5 character is yellow at level 30", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(consumable(), at(30))

    assert.are.equal("yellow", verdict)
    assert.are.equal("Outleveled food (level 5, you are 30)", reason)
  end)

  it("food that gives a buff, or that we could not read as healing, is never flagged", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable({ givesBuff = true }), at(60))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable({ restoresHealthOrMana = false }), at(60))))
    local unread = consumable()
    unread.restoresHealthOrMana = nil
    assert.is_nil((MakeSpace.Verdict.Evaluate(unread, at(60))))
  end)

  it("with better food in your bags, 10 levels below is enough", function()
    assert.is_nil(judged(consumable(), 14, true))
    assert.are.equal("yellow", judged(consumable(), 15, true))
  end)

  it("with nothing better in your bags, food waits until 15 levels below", function()
    assert.is_nil(judged(consumable(), 19, false))
    assert.are.equal("yellow", judged(consumable(), 20, false))
    assert.are.equal("yellow", judged(consumable(), 20, nil))
  end)

  it("names the kind of food and scroll", function()
    assert.are.equal("food", MakeSpace.Verdict.ConsumableKind(consumable()))
    assert.are.equal("drink", MakeSpace.Verdict.ConsumableKind(consumable({ restoresManaOnly = true })))
    assert.are.equal("strength", MakeSpace.Verdict.ConsumableKind({ id = 2289, classID = 0, subClassID = 4 }))
    assert.are.equal("protection", MakeSpace.Verdict.ConsumableKind({ id = 3013, classID = 0, subClassID = 4 }))
    assert.is_nil(MakeSpace.Verdict.ConsumableKind({ id = 99999, classID = 0, subClassID = 4 }))
    assert.is_nil(MakeSpace.Verdict.ConsumableKind({ id = 1, classID = 0, subClassID = 1 }))
  end)

  describe("marking what is spare because of what else you carry", function()
    local function food(id, level, count, price, overrides)
      return consumable(overrides and (function()
        local o = { id = id, reqLevel = level, count = count, sellPrice = price }
        for k, v in pairs(overrides) do o[k] = v end
        return o
      end)() or { id = id, reqLevel = level, count = count, sellPrice = price })
    end

    it("a higher level one of the same kind that you can use makes the lower one spare", function()
      local old, new = food(1, 35, 5, 8), food(2, 45, 5, 12)
      MakeSpace.Verdict.MarkBetterInBags({ old, new }, 48)
      assert.is_true(old.betterInBags)
      assert.is_false(new.betterInBags)
    end)

    it("one you cannot use yet does not count", function()
      local old, soon = food(1, 35, 5, 8), food(2, 52, 5, 12)
      MakeSpace.Verdict.MarkBetterInBags({ old, soon }, 48)
      assert.is_false(old.betterInBags)
    end)

    it("of two at the same level, the one whose stack is worth less is the spare one", function()
      local small, big = food(1, 35, 5, 8), food(2, 35, 20, 8)
      MakeSpace.Verdict.MarkBetterInBags({ small, big }, 48)
      assert.is_true(small.betterInBags)
      assert.is_false(big.betterInBags)
    end)

    it("stacks of the same food are added up, and one food is never spare because of itself", function()
      local a, b, other = food(1, 35, 5, 8), food(1, 35, 5, 8), food(2, 35, 8, 8)
      MakeSpace.Verdict.MarkBetterInBags({ a, b, other }, 48)
      assert.are.equal(false, a.betterInBags) -- 10 together beat the other food's 8
      assert.is_false(b.betterInBags)
      assert.is_true(other.betterInBags)
      local alone, twin = food(3, 35, 5, 8), food(3, 35, 5, 8)
      MakeSpace.Verdict.MarkBetterInBags({ alone, twin }, 48)
      assert.is_false(alone.betterInBags)
    end)

    it("equal stacks leave exactly one of them spare", function()
      local x, y = food(1, 35, 5, 8), food(2, 35, 5, 8)
      MakeSpace.Verdict.MarkBetterInBags({ x, y }, 48)
      assert.are.equal(1, (x.betterInBags and 1 or 0) + (y.betterInBags and 1 or 0))
    end)

    it("drink does not make food spare, and a scroll is compared only with its own stat", function()
      local bread = food(1, 35, 5, 8)
      local water = food(2, 45, 5, 8, { restoresManaOnly = true })
      MakeSpace.Verdict.MarkBetterInBags({ bread, water }, 48)
      assert.is_false(bread.betterInBags)
      local strength = { id = 2289, classID = 0, subClassID = 4, reqLevel = 25, count = 1, sellPrice = 5 }
      local agility = { id = 4425, classID = 0, subClassID = 4, reqLevel = 40, count = 1, sellPrice = 5 }
      MakeSpace.Verdict.MarkBetterInBags({ strength, agility }, 48)
      assert.is_false(strength.betterInBags)
    end)
  end)

  it("from level 55 the gap is 16, so the level 45 stuff holds until 61", function()
    local function late(level, better) return judged(consumable({ reqLevel = 45 }), level, better) end
    assert.is_nil(late(54, true))
    assert.is_nil(late(55, true))
    assert.is_nil(late(59, true))
    assert.is_nil(late(60, true))
    assert.are.equal("yellow", late(61, true))
    assert.is_nil(judged(consumable({ reqLevel = 46 }), 61, true))
    -- nothing better in the bags: the same line
    assert.is_nil(late(60, false))
    assert.are.equal("yellow", late(61, false))
  end)

  it("never un-flags on the way to 55: what was flagged at 54 stays flagged", function()
    local function older(level, better) return judged(consumable({ reqLevel = 44 }), level, better) end
    assert.are.equal("yellow", older(54, true))
    for level = 55, 59 do assert.are.equal("yellow", older(level, true)) end
    -- and with nothing better it is flagged from the same level onward once flagged
    local flagged = false
    for level = 40, 70 do
      local verdict = older(level, false)
      if flagged then assert.are.equal("yellow", verdict) end
      if verdict == "yellow" then flagged = true end
    end
  end)

  it("covers potions, bandages, elixirs and flasks", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(
      consumable({ subClassID = 1, restoresHealthOrMana = true }), at(40))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(consumable({ subClassID = 7 }), at(40))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(consumable({ subClassID = 2, givesStats = true }), at(40))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(consumable({ subClassID = 3, givesStats = true }), at(40))))
  end)

  it("a utility potion (swim speed, water walking) is never outleveled", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable({ subClassID = 1, restoresHealthOrMana = false }), at(60))))
    local unread = consumable({ subClassID = 1 })
    unread.restoresHealthOrMana = nil
    assert.is_nil((MakeSpace.Verdict.Evaluate(unread, at(60))))
  end)

  it("says nothing when the item has no level requirement or serves a quest you are on", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable({ reqLevel = 0 }), at(50))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable({ questItemQuestIDs = { 1 }, openQuestIDs = { 1 },
      onOpenQuest = true }), at(50))))
  end)
end)

describe("Outleveled reagents", function()
  local function state(ranks)
    local names = {}
    for name in pairs(ranks) do names[name] = true end
    return { level = 60, professionNames = names, professionRanks = ranks,
             professionSkillLines = {}, professionsKnown = true }
  end
  local LINEN = { id = 2589, classID = 7, subClassID = 5, quality = 1, sellPrice = 13, count = 5 }
  MakeSpace.Data.ReagentChains = {}
  MakeSpace.Data.ReagentProfessions = {
    [2589] = { { "Tailoring", 10, 1, 125 } },
    [2592] = { { "Tailoring", 10, 1, 125 }, { "First Aid", 3, 1, 260 } },
  }

  it("is yellow once every profession of yours that uses it is far past it", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 250 }))

    assert.are.equal("yellow", verdict)
    assert.are.equal("Outleveled, Tailoring recipes use it up to 125", reason)
  end)

  it("shows the vendor and auction prices, so you can see which pays more", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [2589] = 3100 }
    local verdict, _, _, _, rule, _, note = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 250 }))
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("yellow", verdict)
    assert.are.equal("outleveled_reagent", rule)
    assert.are.equal("Vendor 13c, auction about 31s", note)
  end)

  it("is green when the stack is also worth next to nothing, and says both reasons", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [2589] = 3 }
    local cheap = { id = 2589, classID = 7, subClassID = 5, quality = 1, sellPrice = 1, count = 2 }
    local verdict, reason, _, _, rule, _, note = MakeSpace.Verdict.Evaluate(cheap, state({ Tailoring = 250 }))
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("green", verdict)
    assert.are.equal("Outleveled reagent, worth very little", reason)
    assert.are.equal("outleveled_reagent", rule)
    assert.is_truthy(note)
  end)

  it("judges worth next to nothing on everything you carry of it, not on this stack", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    -- A price at which two copies are under the line, and a pile of them far over it.
    local line = MakeSpace.Verdict.WorthLittleLine(state({ Tailoring = 250 }))
    MakeSpace.Data.AuctionPriceCeiling = { [2589] = 3 }
    local function judge(held)
      local stack = { id = 2589, classID = 7, subClassID = 5, quality = 1, sellPrice = 1, count = 2, maxStack = 20,
                      heldCount = held }
      return (MakeSpace.Verdict.Evaluate(stack, state({ Tailoring = 250 })))
    end
    local alone, withOthers, sameAsStack = judge(nil), judge(line), judge(2)
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("green", alone)
    assert.are.equal("green", sameAsStack)
    assert.are.equal("yellow", withOthers)
  end)

  it("marks that green as worth little, so the tooltip says delete, not vendor", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [2589] = 3 }
    local cheap = { id = 2589, classID = 7, subClassID = 5, quality = 1, sellPrice = 1, count = 2 }
    local judged = MakeSpace.Verdict.Judge(cheap, state({ Tailoring = 250 }))
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("green", judged.verdict)
    assert.is_true(judged.worthLittle)
    -- a plain vendor green is not marked
    local plain = MakeSpace.Verdict.Judge({ id = 1, name = "Rag", quality = 0, sellPrice = 5, classID = 15, subClassID = 0 },
        { level = 20, class = "WARRIOR", professions = {} })
    assert.is_nil(plain.worthLittle)
  end)

  it("an open quest does not silence the hint: the tooltip names the quest instead", function()
    local function wanted(onQuest)
      return { id = 2589, classID = 7, subClassID = 5, quality = 1, sellPrice = 13, count = 5,
               questItemQuestIDs = { 4001 }, openQuestIDs = { 4001 }, onOpenQuest = onQuest }
    end
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(wanted(false), state({ Tailoring = 250 }))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(wanted(true), state({ Tailoring = 250 }))))
  end)

  it("waits for the green point when the data has one, and says where the recipes turn green", function()
    local saved = MakeSpace.Data.ReagentProfessions
    MakeSpace.Data.ReagentProfessions = { [2589] = { { "Tailoring", 10, 1, 125, 170 } } }
    local still = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 169 }))
    local verdict, reason = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 170 }))
    MakeSpace.Data.ReagentProfessions = saved
    assert.is_nil(still)
    assert.are.equal("yellow", verdict)
    assert.are.equal("Outleveled, recipes turn green at Tailoring 170", reason)
  end)

  it("uses the latest green point of what it is turned into", function()
    local saved = MakeSpace.Data.ReagentProfessions
    MakeSpace.Data.ReagentProfessions = { [2589] = { { "Tailoring", 10, 1, 125, 170 } } }
    MakeSpace.Data.ReagentChains[2589] = { { "Tailoring", 40, 225, 275 } }
    local silent = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 274 }))
    local _, reason = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 275 }))
    MakeSpace.Data.ReagentChains[2589] = {}
    MakeSpace.Data.ReagentProfessions = saved
    assert.is_nil(silent)
    assert.are.equal("Outleveled, recipes turn green at Tailoring 275", reason)
  end)

  it("stays silent while something made from it is still in demand", function()
    MakeSpace.Data.ReagentChains[2589] = { { "Tailoring", 40, 225 } }
    local silent = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 225 }))
    local past = MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 226 }))
    MakeSpace.Data.ReagentChains[2589] = nil
    assert.is_nil(silent)
    assert.are.equal("yellow", past)
  end)

  it("stays silent when the downstream data is not loaded", function()
    local saved = MakeSpace.Data.ReagentChains
    MakeSpace.Data.ReagentChains = nil
    assert.is_nil((MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 250 }))))
    MakeSpace.Data.ReagentChains = saved
  end)

  it("stays silent while a recipe of yours still uses it", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 100 }))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 125 }))))
  end)

  it("is yellow the moment you are past the best recipe, not 50 points later", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(LINEN, state({ Tailoring = 126 }))))
  end)

  it("counts what it is turned into: Rough Stone at Blacksmithing 126 with products up to 115", function()
    MakeSpace.Data.ReagentProfessions[2835] = { { "Blacksmithing", 4, 15, 45 }, { "Engineering", 1, 20, 20 }, { "Mining", 1, 20, 20 } }
    MakeSpace.Data.ReagentChains[2835] = { { "Blacksmithing", 65, 115 }, { "Enchanting", 130, 130 }, { "Engineering", 25, 90 } }
    local stone = { id = 2835, classID = 7, subClassID = 7, quality = 1, sellPrice = 10, count = 5 }
    local mining = state({ Mining = 115, Blacksmithing = 126 })
    local verdict, reason = MakeSpace.Verdict.Evaluate(stone, mining)
    assert.are.equal("yellow", verdict)
    assert.are.equal("Outleveled, Blacksmithing recipes use it up to 115", reason)
    assert.is_nil((MakeSpace.Verdict.Evaluate(stone, state({ Mining = 115, Blacksmithing = 100 }))))
    MakeSpace.Data.ReagentProfessions[2835], MakeSpace.Data.ReagentChains[2835] = nil, nil
  end)

  it("stays silent when one of your professions still uses it", function()
    local wool = { id = 2592, classID = 7, subClassID = 5, quality = 1, sellPrice = 20, count = 5 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(wool, state({ Tailoring = 250, ["First Aid"] = 200 }))))
  end)

  it("says nothing without a profession that uses it", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(LINEN, state({ Mining = 250 }))))
  end)
end)

describe("Quest items only the other faction can use", function()
  local savedInfo, savedCeiling
  local function setUp(ceiling)
    savedInfo, savedCeiling = MakeSpace.Data.QuestInfo, MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = ceiling or {}
  end
  local function tearDown()
    MakeSpace.Data.QuestInfo, MakeSpace.Data.AuctionPriceCeiling = savedInfo, savedCeiling
  end
  local function horde(level)
    return { level = level or 48, faction = "Horde", playerClass = "WARRIOR", professionNames = {}, professionsKnown = true }
  end
  -- the Troll Tribal Necklace: a plain white drop, 90c, used by two Alliance quests
  local function necklace(overrides)
    local item = { id = 9259, classID = 15, subClassID = 0, quality = 1, sellPrice = 90, count = 1, maxStack = 1,
      otherFactionQuestsOnly = true, stalePrice = 90, staleAge = 12 }
    for k, v in pairs(overrides or {}) do item[k] = v end
    return item
  end

  it("is green when it is cheap, and says whose quest it is", function()
    setUp({ [9259] = 90 })
    local verdict, reason, _, _, rule = MakeSpace.Verdict.Evaluate(necklace(), horde())
    assert.are.equal("green", verdict)
    assert.are.equal("Alliance-only quest item, worth very little", reason)
    assert.are.equal("other_faction_quest", rule)
    tearDown()
  end)

  it("is yellow when it may be worth something, with the price line", function()
    setUp({ [9259] = 90 })
    local dear = necklace({ sellPrice = 900, stalePrice = 4000, staleAge = 4 })
    local verdict, reason, _, _, _, heading, note = MakeSpace.Verdict.Evaluate(dear, horde())
    assert.are.equal("yellow", verdict)
    assert.are.equal("Only used by Alliance quests", reason)
    assert.are.equal("Alliance-only quest item", heading.title)
    assert.is_truthy(note)
    tearDown()
  end)

  it("is yellow, never green, when the price is not known", function()
    setUp({})
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(necklace({ stalePrice = false }), horde())))
    tearDown()
  end)

  it("a quest-class item is green too when cheap, and a Horde one for an Alliance player says Horde", function()
    setUp({ [9259] = 90 })
    local quest = necklace({ classID = 12, subClassID = 0 })
    local alliance = horde(); alliance.faction = "Alliance"
    local verdict, reason = MakeSpace.Verdict.Evaluate(quest, alliance)
    assert.are.equal("green", verdict)
    assert.are.equal("Horde-only quest item, worth very little", reason)
    tearDown()
  end)

  it("leaves alone an item some quest of yours uses, gear, and ordinary goods a quest also asks for", function()
    setUp({ [9259] = 90 })
    assert.is_nil((MakeSpace.Verdict.Evaluate(necklace({ otherFactionQuestsOnly = false }), horde())))
    assert.is_nil((MakeSpace.Verdict.Evaluate(necklace({ questItemQuestIDs = { 1 } }), horde())))
    assert.is_nil((MakeSpace.Verdict.Evaluate(necklace({ startsQuestID = 5 }), horde())))
    assert.is_nil((MakeSpace.Verdict.Evaluate(necklace({ isEquippable = true }), horde())))
    -- cloth that an Alliance quest asks for is still cloth
    assert.is_nil((MakeSpace.Verdict.Evaluate(necklace({ classID = 7, subClassID = 5 }), horde())))
    tearDown()
  end)

  it("knows when every quest is the other faction's", function()
    setUp()
    MakeSpace.Data.QuestInfo = { [1] = { 1, 1, "A", "A" }, [2] = { 1, 1, "B", "A" }, [3] = { 1, 1, "C", "H" }, [4] = { 1, 1, "D" } }
    assert.is_true(MakeSpace.Verdict.OnlyOtherFactionQuests({ 1, 2 }, "Horde"))
    assert.are.equal(false, MakeSpace.Verdict.OnlyOtherFactionQuests({ 1, 3 }, "Horde"))  -- one is yours
    assert.are.equal(false, MakeSpace.Verdict.OnlyOtherFactionQuests({ 1, 4 }, "Horde"))  -- one is open to both
    assert.are.equal(false, MakeSpace.Verdict.OnlyOtherFactionQuests({ 1, 99 }, "Horde")) -- one is unknown
    assert.is_false(MakeSpace.Verdict.OnlyOtherFactionQuests({ 1, 2 }, "Alliance"))
    assert.is_false(MakeSpace.Verdict.OnlyOtherFactionQuests(nil, "Horde"))
    assert.is_false(MakeSpace.Verdict.OnlyOtherFactionQuests({}, "Horde"))
    tearDown()
  end)
end)

describe("Intellect scrolls for classes that get nothing from Intellect", function()
  local function scroll(id, overrides)
    local item = { id = id, classID = 0, subClassID = 4, quality = 1, reqLevel = 35, count = 1, sellPrice = 100 }
    for k, v in pairs(overrides or {}) do item[k] = v end
    return item
  end
  local function as(class, level, names)
    return { level = level or 48, playerClass = class, professionNames = names or {}, professionsKnown = true }
  end

  it("a warrior or rogue gets a yellow, at any level", function()
    local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(scroll(4419), as("WARRIOR"))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Warriors get nothing from Intellect", reason)
    assert.are.equal("Useless to Warriors", heading.title)
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(scroll(2290, { reqLevel = 20 }), as("ROGUE", 21))))
    assert.are.equal("Rogues get nothing from Intellect",
      select(2, MakeSpace.Verdict.Evaluate(scroll(10308, { reqLevel = 55 }), as("ROGUE", 55))))
  end)

  it("a class that uses Intellect, or another stat for a warrior, is left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(4419), as("MAGE"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(4419), as("HUNTER"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(4426), as("WARRIOR")))) -- Strength
  end)

  it("an Enchanter keeps it when it is an Enchanting reagent", function()
    local saved = MakeSpace.Data.ReagentProfessions
    MakeSpace.Data.ReagentProfessions = { [4419] = { { "Enchanting", 1, 200, 200, 220 } } }
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(4419), as("WARRIOR", 48, { Enchanting = true }))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(scroll(4419), as("WARRIOR", 48))))
    MakeSpace.Data.ReagentProfessions = saved
  end)

  it("a quest you are on, or one it starts, holds it", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(4419, { startsQuestID = 77 }), as("WARRIOR"))))
  end)
end)

describe("Mana potions for classes without mana", function()
  local function potion(id) return { id = id, classID = 0, subClassID = 1, quality = 1, reqLevel = 0, count = 5, sellPrice = 50 } end
  local function as(class, level) return { level = level or 30, playerClass = class, professionNames = {}, professionsKnown = true } end

  it("a warrior or rogue gets a yellow", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(potion(3827), as("WARRIOR"))

    assert.are.equal("yellow", verdict)
    assert.are.equal("Warriors have no mana", reason)
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(potion(13443), as("ROGUE"))))
  end)

  it("flags a price from Auctionator, not one from the scan, so the tooltip can skip a repeat", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [3827] = 5000 }
    local _, _, _, _, _, _, scanNote, _, scanLive = MakeSpace.Verdict.Evaluate(potion(3827), as("WARRIOR"))
    local live = potion(3827)
    live.livePrice, live.liveAge, live.liveSteady = 5000, 0, true
    local _, _, _, _, _, _, liveNote, _, liveFlag = MakeSpace.Verdict.Evaluate(live, as("WARRIOR"))
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.is_truthy(scanNote)
    assert.is_truthy(not scanLive)
    assert.is_truthy(liveNote:find("auction about", 1, true))
    assert.is_true(liveFlag)
    -- by name, for the tooltip
    local judged = MakeSpace.Verdict.Judge(live, as("WARRIOR"))
    assert.is_true(judged.auctionNoteLive)
  end)

  it("trusts a live Auctionator price only when it is steady, else shows the scan's", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    local function noteFor(id, fields, ceiling)
      MakeSpace.Data.AuctionPriceCeiling = ceiling and { [id] = ceiling } or {}
      local item = id == 4419 and { id = 4419, classID = 0, subClassID = 4, quality = 1, reqLevel = 35, count = 1, sellPrice = 112 }
          or potion(id)
      for k, v in pairs(fields) do item[k] = v end
      local _, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(item, as("WARRIOR", 48))
      return note
    end
    for _, id in ipairs({ 3827, 4419 }) do
      assert.is_truthy(noteFor(id, { livePrice = 900, liveAge = 0, liveSteady = true }, 900):find("auction about", 1, true))
      assert.is_truthy(noteFor(id, { livePrice = 900, liveAge = 0, liveSteady = false }, 900):find("auction about", 1, true))
      assert.is_nil(noteFor(id, { livePrice = 900, liveAge = 0, liveSteady = false }, 60))
      assert.is_nil(noteFor(id, { livePrice = 900, liveAge = 0, liveSteady = false }, nil))
      -- a lone lowball far under the scan is ignored: the scan's price is shown
      assert.is_truthy(noteFor(id, { livePrice = 30, liveAge = 0, liveSteady = false }, 900):find("about 9s", 1, true))
    end
    MakeSpace.Data.AuctionPriceCeiling = saved
  end)

  it("rounds the auction side to the nearest silver under 10s, up from there, and leaves copper under a silver", function()
    local note = MakeSpace.Auction.PriceNote
    local vendorOnly = { sellPrice = 120 }
    assert.are.equal("Vendor 1s 20c, auction up to 5s", note(vendorOnly, 487, "version"))
    assert.are.equal("Vendor 1s 20c, auction about 5s", note(vendorOnly, 487, "live"))
    assert.are.equal("Vendor 1s 20c, auction about 5s", note(vendorOnly, 500, "live"))
    assert.are.equal("Vendor 1s 20c, auction about 26c", note(vendorOnly, 26, "live"))
    -- nearest below 10s: 1s 1c is a guess of one silver, 1s 50c is two
    assert.are.equal("Vendor 1s 20c, auction about 1s", note(vendorOnly, 101, "live"))
    assert.are.equal("Vendor 1s 20c, auction about 2s", note(vendorOnly, 150, "live"))
    assert.are.equal("Vendor 1s 20c, auction about 9s", note(vendorOnly, 949, "live"))
    assert.are.equal("Vendor 1s 20c, auction about 10s", note(vendorOnly, 950, "live"))
    -- from 10s up it rounds up, so a dear item is never undersold
    assert.are.equal("Vendor 1s 20c, auction about 11s", note(vendorOnly, 1001, "live"))
    assert.are.equal("Vendor 1s 20c, auction about 1g 21s", note(vendorOnly, 12005, "live"))
  end)

  it("shows the price line when the auction pays more than a vendor", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [3827] = 5000 }
    local _, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(potion(3827), as("WARRIOR"))
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("Vendor 50c, auction about 50s", note)
  end)

  it("a class with mana, including a druid, does not", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(potion(3827), as("MAGE"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(potion(3827), as("DRUID"))))
  end)

  it("other potions are not touched", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(potion(929), as("WARRIOR"))))
  end)

  it("uses the generated mana-only list, so new potions are covered", function()
    local saved = MakeSpace.Data.ManaOnlyConsumables
    MakeSpace.Data.ManaOnlyConsumables = { [99001] = true }
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(potion(99001), as("WARRIOR"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(potion(99002), as("WARRIOR"))))
    MakeSpace.Data.ManaOnlyConsumables = saved
  end)
end)

describe("Mana potions a quest still wants", function()
  local warrior = { level = 40, maxHealth = 2800, playerClass = "WARRIOR", professionNames = {}, professionsKnown = true }
  local function manaPotion(overrides)
    local item = { id = 3827, classID = 0, subClassID = 1, quality = 1, reqLevel = 22,
                   restoresHealthOrMana = true, restoresManaOnly = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("is no longer called useless while a quest in your log wants it", function()
    local item = manaPotion({ questItemQuestIDs = { 1 }, openQuestIDs = { 1 }, onOpenQuest = true })
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, warrior)))
  end)

  it("is left alone when it starts a quest", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(manaPotion({ startsQuestID = 99 }), warrior)))
  end)

  it("a quest you have not taken does not hold it back", function()
    local item = manaPotion({ questItemQuestIDs = { 1 }, openQuestIDs = { 1 }, onOpenQuest = false })
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(item, warrior)))
  end)
end)

describe("Items for a quest far below you", function()
  local function questItem(overrides)
    local item = { id = 9300, classID = 12, quality = 1, questItemQuestIDs = { 5001 },
                   allQuestObjectivesCompleted = false, openQuestIDs = { 5001 }, onOpenQuest = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local function at(level) return { level = level, professionNames = {}, professionsKnown = true } end
  MakeSpace.Data.QuestInfo = MakeSpace.Data.QuestInfo or {}
  MakeSpace.Data.QuestInfo[5001] = { 5, "Elwynn Forest", "Wolf Problem" }
  MakeSpace.Data.QuestInfo[5002] = { 28, "Duskwood", "Deep Trouble" }

  it("says nothing about an item for a quest that is in your log", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), at(30))))
    local judged = MakeSpace.Verdict.Judge(questItem(), at(30))
    assert.is_nil(judged.verdict)
  end)

  it("never calls a class quest low, in your log or not", function()
    MakeSpace.Data.QuestInfo[5003] = { 5, "Orgrimmar", "Warrior Thing", nil, 1 }
    local item = questItem({ questItemQuestIDs = { 5003 }, openQuestIDs = { 5003 }, onOpenQuest = false })
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, at(30))))
    assert.is_false(MakeSpace.Verdict.IsTrivialQuest(5003, 30))
    -- the same quest without a class is low, as before
    MakeSpace.Data.QuestInfo[5004] = { 5, "Orgrimmar", "Any Thing" }
    local plain = questItem({ questItemQuestIDs = { 5004 }, openQuestIDs = { 5004 }, onOpenQuest = false })
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(plain, at(30))))
    assert.is_true(MakeSpace.Verdict.IsTrivialQuest(5004, 30))
  end)

  it("says it is probably not worth taking when the quest is not in your log", function()
    local _, reason = MakeSpace.Verdict.Evaluate(questItem({ onOpenQuest = false }), at(30))

    assert.are.equal("Quest is far below you", reason)
  end)

  it("names the quest on the tooltip without giving advice", function()
    local away = MakeSpace.Verdict.Judge(questItem({ onOpenQuest = false }), at(30))
    assert.are.equal("Outleveled quest", away.heading.title)
    assert.are.equal("[5] Wolf Problem", away.heading.detail)
  end)

  it("stays silent while the quest is within 10 levels", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), at(14))))
  end)

  it("stays silent when any open quest for the item is not far below you", function()
    local item = questItem({ questItemQuestIDs = { 5001, 5002 }, openQuestIDs = { 5001, 5002 } })

    assert.is_nil((MakeSpace.Verdict.Evaluate(item, at(30))))
  end)

  it("never applies to an ordinary item that a quest also asks for", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(questItem({ classID = 15 }), at(30))))
  end)
end)

describe("Low level gear that could be an upgrade", function()
  local state = { class = "Warrior", race = "Human", level = 40 }

  local function gear(overrides)
    local item = { id = 34001, isBound = true, isEquippable = true, quality = 3,
                   reqLevel = 20, itemLevel = 25, equipSlot = "INVTYPE_CHEST",
                   equippedInSlots = { { quality = 1, itemLevel = 30 } } }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("stays silent for a blue in the bags while a white is worn", function()
    local item = gear({ quality = 3, itemLevel = 25 })
    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("stays silent when the bag piece has the higher item level, even at lower rarity", function()
    local item = gear({ quality = 1, itemLevel = 33,
                        equippedInSlots = { { quality = 2, itemLevel = 30 } } })
    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("stays silent when the slot is empty", function()
    local item = gear({ equippedInSlots = { { quality = 0, itemLevel = 0 } } })
    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("keeps its verdict when the worn piece is better in rarity and item level", function()
    local item = gear({ quality = 2, itemLevel = 18,
                        equippedInSlots = { { quality = 3, itemLevel = 35 } } })
    local verdict = MakeSpace.Verdict.Evaluate(item, state)
    assert.are.equal("green", verdict)
  end)

  it("keeps its verdict when worn gear ties it on rarity and item level", function()
    local item = gear({ quality = 2, itemLevel = 18,
                        equippedInSlots = { { quality = 2, itemLevel = 18 } } })
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("stays silent for a ring that beats the weaker of two worn rings", function()
    local item = gear({ equipSlot = "INVTYPE_FINGER", quality = 2, itemLevel = 24,
                        equippedInSlots = { { quality = 3, itemLevel = 35 },
                                            { quality = 1, itemLevel = 10 } } })
    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("keeps its verdict when nothing is known about the worn gear", function()
    local item = gear()
    item.equippedInSlots = nil
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("stays silent for an upgrade at the 10-19 level yellow band too", function()
    local item = gear({ reqLevel = 28, quality = 3, itemLevel = 28 })
    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)
end)

describe("Verdicts in the bank", function()
  local function forBank(rule, verdict, reason, heading)
    return MakeSpace.Verdict.ForBank({ verdict = verdict or "green", reason = reason or "Because",
                                     rule = rule, heading = heading })
  end

  it("keeps your own marks as they are, green or yellow", function()
    local green = forBank("marked", "green", "Marked by you")
    assert.are.equal("green", green.verdict)
    local yellow = forBank("marked", "yellow", "Marked by you", { title = "Marked by you" })
    assert.are.equal("yellow", yellow.verdict)
    assert.are.equal("Marked by you", yellow.heading.title)
  end)

  it("keeps the price line, so the bank tooltip shows it too", function()
    local note = "Vendor 5c, auction about 8s"
    local kept = MakeSpace.Verdict.ForBank({ verdict = "yellow", reason = "Whatever", rule = "poor_quality",
                                           auctionNote = note })
    assert.are.equal(note, kept.auctionNote)
    local converted = MakeSpace.Verdict.ForBank({ verdict = "yellow", reason = "Whatever", rule = "recipe",
                                                heading = { title = "Not your profession" }, auctionNote = note })
    assert.are.equal(note, converted.auctionNote)
  end)

  it("keeps verdicts that hold for any character", function()
    for _, rule in ipairs({ "level_gap", "poor_quality", "no_recipe_use", "openable" }) do
      assert.are.equal("green", forBank(rule).verdict)
    end
  end)

  it("caps verdicts that depend on this character at yellow, keeping the reason", function()
    for _, rule in ipairs({ "vendor_reagent", "class_reagent", "quest_objective_done",
        "quest_starter_done", "unwearable_white", "outgeared_white", "mana_consumable",
        "outleveled_consumable" }) do
      local result = forBank(rule, "green", "Why")
      assert.are.equal("yellow", result.verdict)
      assert.are.equal("Why", result.reason)
    end
  end)

  it("treats a rule it does not know as character specific", function()
    assert.are.equal("yellow", forBank("brand_new_rule").verdict)
    assert.are.equal("yellow", forBank(nil).verdict)
  end)

  it("drops hints that tell you to bank something already in the bank", function()
    local _, bankLevel = MakeSpace.Verdict.Note("later_level", 40)
    local _, usedFrom = MakeSpace.Verdict.Note("later_used_from", "Alchemy", 200)
    assert.is_nil(forBank("recipe", "yellow", "Needed later, at level 40", bankLevel).verdict)
    assert.is_nil(forBank("distant_reagent", "yellow", "Needed later, from Alchemy 200", usedFrom).verdict)
  end)

  it("drops the abandon-the-quest hint", function()
    assert.is_nil(forBank("trivial_quest_item", "yellow", "Quest is far below you").verdict)
  end)

  it("keeps the recipe hint about a missing profession", function()
    local result = forBank("recipe", "yellow", "You don't have this profession")
    assert.are.equal("yellow", result.verdict)
  end)

  it("a green capped to yellow keeps the bag's words as its heading", function()
    local result = forBank("quest_objective_done", "green", "Quest completed")
    assert.are.equal("yellow", result.verdict)
    assert.are.equal("Quest completed", result.heading.title)
    assert.is_nil(result.heading.detail)
  end)

  it("a yellow that already has a heading keeps it", function()
    local heading = { title = "Not your profession", detail = "Used by Alchemy" }
    local result = MakeSpace.Verdict.ForBank({ verdict = "yellow", reason = "Whatever", rule = "recipe",
      heading = heading })
    assert.are.equal(heading, result.heading)
  end)

  it("leaves silence alone and never edits the shared result", function()
    assert.is_nil(MakeSpace.Verdict.ForBank(nil))
    local shared = { verdict = "green", reason = "Why", rule = "vendor_reagent" }
    MakeSpace.Verdict.ForBank(shared)
    assert.are.equal("green", shared.verdict)
  end)

  it("reports the rule that decided, so the bank can tell them apart", function()
    local item = { id = 1, quality = 0, sellPrice = 5, classID = 15, subClassID = 0 }
    local _, _, _, _, rule = MakeSpace.Verdict.Evaluate(item, { class = "Mage", level = 20 })
    assert.are.equal("poor_quality", rule)
  end)
end)

describe("Verdicts in the warband bank", function()
  it("does not keep a low level gear green there, since an alt may use it", function()
    local result = MakeSpace.Verdict.ForBank({ verdict = "green", reason = "Very low level gear",
                                              rule = "level_gap" }, true)
    assert.are.equal("yellow", result.verdict)
  end)

  it("still keeps verdicts that hold for any character", function()
    local result = MakeSpace.Verdict.ForBank({ verdict = "green", reason = "Sells for 2c",
                                              rule = "poor_quality" }, true)
    assert.are.equal("green", result.verdict)
  end)
end)

describe("Safe to vendor: the auction price is close to the vendor price", function()
  local function greenBoe(overrides)
    local item = { id = 41001, classID = 4, subClassID = 2, quality = 2, itemLevel = 20,
      reqLevel = 18, sellPrice = 300, count = 1, isBound = false, liveAge = 0,
      equippedInSlots = { { quality = 2, itemLevel = 25 } } }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local state = { level = 20, professionNames = {}, professionsKnown = true }

  local saved
  local function setPrices(prices)
    saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = prices
  end
  local function restore() MakeSpace.Data.AuctionPriceCeiling = saved end

  it("green when the ceiling is close to the vendor price", function()
    setPrices({ [41001] = 400 })
    local verdict, reason, _, tag, rule = MakeSpace.Verdict.Evaluate(greenBoe(), state)
    restore()
    assert.are.equal("green", verdict)
    assert.are.equal("Vendor 3s, auction about 4s", reason)
    assert.is_nil(tag)
    assert.are.equal("sell_at_vendor", rule)
  end)

  it("is not shown in the bank", function()
    local bank = MakeSpace.Verdict.ForBank({ verdict = "green", reason = "Vendor 3s, auction about 4s",
      sellable = true, rule = "sell_at_vendor" })
    assert.is_nil(bank.verdict)
  end)

  it("is still shown in the bank when it says to consider auctioning", function()
    local bank = MakeSpace.Verdict.ForBank({ verdict = "yellow", reason = "Consider auctioning (vendor 3s, auction about 50s)",
      rule = "sell_at_vendor", heading = { title = "Consider auctioning", detail = "Vendor 3s, auction about 50s" } })
    assert.are.equal("yellow", bank.verdict)
    assert.are.equal("Consider auctioning", bank.heading.title)
  end)

  it("still green up to the limit, yellow above it", function()
    -- 3s vendor, scanned price: the limit is about 4s 72c (see src/curves.lua)
    local limit = math.floor(MakeSpace.Curves.Limit(300, "scan", "gear"))
    setPrices({ [41001] = limit })
    local atLimit = MakeSpace.Verdict.Evaluate(greenBoe(), state)
    MakeSpace.Data.AuctionPriceCeiling[41001] = limit + 1
    local above = MakeSpace.Verdict.Evaluate(greenBoe(), state)
    restore()
    assert.are.equal("green", atLimit)
    assert.are.equal("yellow", above)
  end)

  it("the allowed margin shrinks as the vendor price grows", function()
    local function passes(vendor, ceiling)
      setPrices({ [41001] = ceiling })
      local verdict = MakeSpace.Verdict.Evaluate(greenBoe({ sellPrice = vendor }), state)
      restore()
      return verdict == "green"
    end
    local lastRatio = math.huge
    for _, vendor in ipairs({ 100, 500, 1000, 3000, 10000, 50000 }) do
      local limit = math.floor(MakeSpace.Curves.Limit(vendor, "scan", "gear"))
      assert.is_truthy(passes(vendor, limit))
      assert.is_truthy(not passes(vendor, limit + 1))
      local ratio = limit / vendor
      assert.is_truthy(ratio < lastRatio)
      lastRatio = ratio
    end
  end)

  it("low prices get a flat margin for the trip", function()
    -- 90c vendor: the limit is about 1s 83c (a scanned price is read 30% higher),
    -- however low the share of the vendor price
    setPrices({ [41001] = 170 })
    local verdict = MakeSpace.Verdict.Evaluate(greenBoe({ sellPrice = 90 }), state)
    MakeSpace.Data.AuctionPriceCeiling[41001] = 300
    local above = MakeSpace.Verdict.Evaluate(greenBoe({ sellPrice = 90 }), state)
    restore()
    assert.are.equal("green", verdict)
    assert.are.equal("yellow", above)
  end)

  it("an old scan tightens the limit, a live price does not", function()
    local limit = math.floor(MakeSpace.Curves.Limit(300, "scan", "gear"))
    setPrices({ [41001] = limit })
    local fresh = MakeSpace.Verdict.Evaluate(greenBoe(), state)
    local oldState = { level = 20, professionNames = {}, professionsKnown = true, priceAgeDays = 12 }
    local old = MakeSpace.Verdict.Evaluate(greenBoe(), oldState)
    local live = MakeSpace.Verdict.Evaluate(greenBoe({ livePrice = limit }), oldState)
    restore()
    assert.are.equal("green", fresh)
    assert.are.equal("yellow", old)
    assert.are.equal("green", live)
  end)

  it("silent without price data, or without a vendor price to compare", function()
    setPrices({})
    local noData = MakeSpace.Verdict.Evaluate(greenBoe(), state)
    MakeSpace.Data.AuctionPriceCeiling[41001] = 10
    local noVendor = MakeSpace.Verdict.Evaluate(greenBoe({ sellPrice = 0 }), state)
    restore()
    assert.is_nil(noData)
    assert.is_nil(noVendor)
  end)

  it("silent when it could be an upgrade, or when the worn gear is unknown", function()
    setPrices({ [41001] = 300 })
    local upgrade = MakeSpace.Verdict.Evaluate(greenBoe({ itemLevel = 30 }), state)
    local unknown = greenBoe()
    unknown.equippedInSlots = nil
    local a = MakeSpace.Verdict.Evaluate(unknown, state)
    restore()
    assert.is_nil(upgrade)
    assert.is_nil(a)
  end)

  it("only green gear that is still tradeable", function()
    setPrices({ [41001] = 300 })
    local blue = MakeSpace.Verdict.Evaluate(greenBoe({ quality = 3 }), state)
    local bound = MakeSpace.Verdict.Evaluate(greenBoe({ isBound = true }), state)
    restore()
    assert.is_nil(blue)
    assert.is_nil(bound)
  end)

  it("a protected item is never green", function()
    setPrices({ [41001] = 300 })
    local verdict = MakeSpace.Verdict.Evaluate(greenBoe({ isKept = true }), state)
    restore()
    assert.is_nil(verdict)
  end)

  it("a recipe stays yellow however cheap it is: Safety never allows a green on one", function()
    setPrices({ [41002] = 2000 })
    local recipe = { id = 41002, classID = 9, subClassID = 1, quality = 1, count = 1, sellPrice = 2000 }
    local verdict = MakeSpace.Verdict.Evaluate(recipe, state)
    restore()
    assert.are.equal("yellow", verdict)
  end)
end)

describe("Yellow headings", function()
  local note = MakeSpace.Verdict.Note

  it("defines each yellow once: reason, short heading, detail underneath", function()
    local cases = {
      { { "outleveled_gear", false, 0, 30, 50 },          "Low item level (30 for level 50)",           "Outleveled gear",     "Item level 30" },
      { { "outleveled_gear", false, 25, 30, 50 },         "Low level gear (requires 25, item level 30, you are 50)", "Outleveled gear", "Requires level 25, item level 30" },
      { { "outleveled_gear", false, 30, 30, 45 },          "Low level gear (requires 30, you are 45)",     "Outleveled gear",     "Requires level 30, you are 45" },
      { { "outleveled_gear", true, 10, 5, 40 },  "Very low level gear (requires 10, you are 40)", "Outleveled gear",    "Requires level 10, you are 40" },
      { { "outleveled_gear", true, 0, 30, 60 },  "Very low item level (30 for level 60)",      "Outleveled gear",     "Item level 30" },
      { { "quest_not_worth", "[10] Wolf Problem" }, "Quest is far below you", "Outleveled quest", "[10] Wolf Problem" },
      { { "quest_not_worth" },              "Quest is far below you", "Outleveled quest", nil },
      { { "gray_worth", "4s 65c" },         "Cheapest gray, sells for 4s 65c",           "Gray worth selling",     "Cheapest gray, sells for 4s 65c" },
      { { "no_known_use", "3s" },           "Not used for any quest or recipe, sells for 3s", "No known use",   nil },
      { { "not_your_profession" },          "You don't have this profession",            "Not your profession", nil },
      { { "later_skill", "Alchemy", 126 },   "Needed later, at Alchemy 126",                "Needed later",             "Requires Alchemy 126" },
      { { "later_level", 30 },               "Needed later, at level 30",                   "Needed later",             "Requires level 30" },
      { { "later_used_from", "Mining", 175 }, "Needed later, from Mining 175",            "Needed later",             "Used from Mining 175" },
      { { "later_quest", 55, "Far Quest" },  "Needed later, quest requires level 55",       "Needed later",             "Far Quest, from level 55" },
      { { "later_quest", 55 },               "Needed later, quest requires level 55",       "Needed later",             "Requires level 55" },
      { { "later_event", "Darkmoon Faire", "Vibrant Plumes" }, "Needed later, for a Darkmoon Faire quest", "Needed later", "Darkmoon Faire quest: Vibrant Plumes" },
      { { "later_event", "seasonal event" }, "Needed later, for a seasonal event quest",    "Needed later",             "Seasonal event quest" },
      { { "outleveled_reagent", "Mining", 125 }, "Outleveled, Mining recipes use it up to 125", "Outleveled reagent", "Mining recipes use it up to 125" },
      { { "low_level_consumable", "food", 5, 30 }, "Outleveled food (level 5, you are 30)", "Outleveled food",    nil },
      { { "weak_bandage", 9 },               "Weak bandage, heals 9% of your health", "Weak bandage", "Heals 9% of your health" },
      { { "weak_bandage", 9, "Silk Bandage" }, "Weak bandage, heals 9% of your health", "Weak bandage", "Heals 9%, best for you: Silk Bandage" },
      { { "open_it" },                      "Open it, the contents may stack",           "Open it",             "Contents may stack" },
      { { "no_mana", "Warriors" },          "Warriors have no mana", "Useless to Warriors", nil },
      { { "other_faction_quest", "Alliance" }, "Only used by Alliance quests", "Alliance-only quest item", nil },
      { { "no_use_stat", "Warriors", "Intellect" }, "Warriors get nothing from Intellect", "Useless to Warriors", nil },
      { { "wrong_class_reagent", "Mage, Priest only (world drop)" }, "Mage, Priest only (world drop)", "Wrong class reagent", "Mage, Priest only (world drop)" },
      { { "other_profession_reagent", { "Alchemy", "Tailoring" } }, "Only used by professions you don't have", "Not your profession", "Used by Alchemy, Tailoring" },
      { { "other_profession_reagent", { "A", "B", "C" } }, "Only used by professions you don't have", "Not your profession", "Used by A, B +1" },
      { { "other_profession_reagent", { "A", "B", "C", "D" } }, "Only used by professions you don't have", "Not your profession", "Used by A, B +2" },
      { { "library_book", "Alliance" },     "Library book, hand it in to Garion Wendell in Stormwind", "Library book", "Hand in to Garion Wendell, Stormwind" },
      { { "library_book", "Horde" },        "Library book, hand it in to Owen Thadd in Undercity", "Library book", "Hand in to Owen Thadd, Undercity" },
      { { "library_book", nil },            "Library book, hand it in to the librarian in Stormwind or Undercity", "Library book", "Hand in to Stormwind or Undercity" },
      { { "shard_buff" },                   "Trade 4 of these to Mangletooth for a buff in the Barrens", "Trade for a buff", "Mangletooth, Camp Taurajo" },
      { { "flagged" },                      "You marked this item",                      "Marked by you",       nil },
    }
    for _, case in ipairs(cases) do
      local reason, heading = note(unpack(case[1]))
      assert.are.equal(case[2], reason)
      assert.are.equal(case[3], heading.title)
      assert.are.equal(case[4], heading.detail)
      local words = 0
      for _ in heading.title:gmatch("%S+") do words = words + 1 end
      assert.is_truthy(words >= 2 and words <= 4, heading.title)
      -- the standard in notes.lua: numbers belong to the detail, the reason is a
      -- sentence of its own, and the price line (not the reason) talks about the auction
      assert.is_nil(heading.title:find("%d"), heading.title)
      assert.is_truthy(reason ~= heading.title, reason)
      assert.is_nil(reason:find("auction house", 1, true), reason)
    end
  end)

  it("puts the greens' words in one place too", function()
    local green = MakeSpace.Notes.Green
    local cases = {
      { { "quest_completed", "Quest: Foo" },   "Quest: Foo (completed)", nil },
      { { "quest_completed" },                 "Quest completed", nil },
      { { "quests_completed", 3 },             "All 3 quests completed", nil },
      { { "vendor_reagent" },                  "Vendor reagent", nil },
      { { "vendor_reagent", { "Alchemy", "Cooking" } }, "Vendor reagent (Alchemy, Cooking)", nil },
      { { "vendor_reagent", { "A", "B", "C" } }, "Vendor reagent (3 professions)", nil },
      { { "no_known_use" },                    "Not used for any quest or recipe", nil },
      { { "worse_than_equipped" },             "Worse than your equipped gear", nil },
      { { "class_cannot", "Mages", "wear plate" }, "Mages can't wear plate", nil },
      { { "class_cannot", "Warriors", "wear plate", 40 }, "Warriors can't wear plate until level 40", nil },
      { { "vendor_beats_auction", "3s", "4s", true },  "Vendor 3s, auction about 4s", nil },
      { { "vendor_beats_auction", "3s", "4s", false }, "Vendor 3s, auction up to 4s", nil },
      { { "cheapest_gray", "5c" },             "Cheapest gray, sells for 5c", nil },
      { { "worth_little", "Outleveled reagent" }, "Outleveled reagent, worth very little", nil },
      { { "worth_little" },                    "Worth very little", nil },
      { { "marked" },                          "Marked by you", nil },
      { { "outleveled_gear", 0, 30, 50 },      "Item level 30", nil },
      { { "outleveled_gear", 25, 30, 50 },     "Requires level 25, item level 30", nil },
      { { "outleveled_gear", 30, 30, 45 },     "Requires level 30, you are 45", nil },
    }
    for _, case in ipairs(cases) do
      local reason, detail = green(unpack(case[1]))
      assert.are.equal(case[2], reason)
      assert.are.equal(case[3], detail)
    end
  end)

  it("a rule hands its heading out with its verdict", function()
    local state = { level = 42, class = "Warrior", race = "Human" }
    local item = { id = 33002, isBound = true, isEquippable = true, reqLevel = 30 }
    local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(item, state)
    assert.are.equal("yellow", verdict)
    assert.are.equal("level_gap", rule)
    assert.are.equal("Outleveled gear", heading.title)
    assert.are.equal("Requires level 30, you are 42", heading.detail)
    local _, _, _, _, _, flagged = MakeSpace.Verdict.Evaluate({ id = 1, isFlagged = true }, state)
    assert.are.equal("Marked by you", flagged.title)
    assert.is_nil(flagged.detail)
  end)

  it("every yellow a rule can give carries a heading", function()
    -- A new kind of yellow added without a heading would show its full reason as
    -- the heading; this keeps that from happening quietly.
    local state = { level = 60, class = "Warrior", race = "Human", professionsKnown = true,
                    professionNames = {}, professionRanks = {}, playerClass = "WARRIOR" }
    local samples = {
      { id = 1, isBound = true, isEquippable = true, reqLevel = 45 },
      { id = 2, classID = 0, subClassID = 5, quality = 1, reqLevel = 5, count = 1, sellPrice = 4, restoresHealthOrMana = true },
      { id = 3, classID = 9, subClassID = 1, quality = 1, count = 1, sellPrice = 100 },
      { id = 4, hasLoot = true, classID = 0 },
    }
    for _, item in ipairs(samples) do
      local verdict, reason, _, _, _, heading = MakeSpace.Verdict.Evaluate(item, state)
      if verdict == "yellow" then
        assert.is_truthy(heading and heading.title)
      end
    end
  end)
end)

describe("Sell-at-vendor facts for /makespace why", function()
  local function joined(item)
    return table.concat(MakeSpace.Verdict.SellAtVendorFacts(item), "\n")
  end
  local base = { id = 777001, classID = 4, quality = 2, sellPrice = 200, itemLevel = 10,
                 equippedInSlots = { { quality = 2, itemLevel = 12 } } }

  it("says the numbers and whether the AH is within the limit", function()
    MakeSpace.Data.AuctionPriceCeiling = { [777001] = 250 }
    local text = joined(base)
    assert.is_truthy(text:find("vendor 2s", 1, true))
    assert.is_truthy(text:find("auction ceiling 2s 50c", 1, true))
    assert.is_truthy(text:find("(within)", 1, true))
    MakeSpace.Data.AuctionPriceCeiling = { [777001] = 900 }
    assert.is_truthy(joined(base):find("auction pays too much", 1, true))
    MakeSpace.Data.AuctionPriceCeiling = nil
  end)

  it("one listing of a gear item is a yellow hint when dear, and no verdict when cheap", function()
    local gear = { id = 777003, classID = 4, quality = 2, sellPrice = 200, itemLevel = 10,
                   equippedInSlots = { { quality = 2, itemLevel = 12 } } }
    local state = { level = 30, class = "Warrior" }
    MakeSpace.Data.AuctionPriceCeiling = {}
    MakeSpace.Data.AuctionLone = { [777003] = 9000 }
    local verdict, reason = MakeSpace.Verdict.Evaluate(gear, state)
    assert.are.equal("yellow", verdict)
    assert.is_truthy(reason:find("listed at 90s", 1, true))
    MakeSpace.Data.AuctionLone = { [777003] = 210 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(gear, state)))
    assert.is_truthy(joined(gear):find("one listing", 1, true))
    MakeSpace.Data.AuctionLone = nil
    MakeSpace.Data.AuctionPriceCeiling = nil
  end)

  it("names what blocks it: quality, binding, missing price, upgrade", function()
    MakeSpace.Data.AuctionPriceCeiling = { [777001] = 250 }
    assert.is_truthy(joined({ id = 777001, classID = 4, quality = 1 }):find("only green gear", 1, true))
    assert.is_truthy(joined({ id = 777001, classID = 4, quality = 2, isBound = true }):find("soulbound", 1, true))
    assert.is_truthy(joined({ id = 777002, classID = 4, quality = 2, sellPrice = 5 }):find("no auction price", 1, true))
    local upgrade = { id = 777001, classID = 4, quality = 2, sellPrice = 200, itemLevel = 30,
                      equippedInSlots = { { quality = 2, itemLevel = 12 } } }
    assert.is_truthy(joined(upgrade):find("could be an upgrade", 1, true))
    assert.are.equal(0, #MakeSpace.Verdict.SellAtVendorFacts({ classID = 7, quality = 2 }))
    MakeSpace.Data.AuctionPriceCeiling = nil
  end)
end)

describe("Auction price per version of an item", function()
  it("reads the bonus ids from an item link", function()
    local link = "|cff1eff00|Hitem:9811::::::::25:0::1:1:12744|h[Fortified Bracers]|h|r"
    assert.are.equal("12744", MakeSpace.Auction.BonusKey(link))
    local two = "item:9811::::::::25:0::0:2:12800:12727"
    assert.are.equal("12727-12800", MakeSpace.Auction.BonusKey(two))
  end)

  it("gives nothing for a plain link or one in an unexpected shape", function()
    assert.is_nil(MakeSpace.Auction.BonusKey("item:9811::::::::25:0::0:0"))
    assert.is_nil(MakeSpace.Auction.BonusKey("item:9811"))
    assert.is_nil(MakeSpace.Auction.BonusKey("item:9811:0:0:0:0:0:0:0:25:0:0:0:2:5"))
    assert.is_nil(MakeSpace.Auction.BonusKey(nil))
  end)

  local gear = { id = 777010, classID = 4, quality = 2, sellPrice = 725, itemLevel = 10, bonusKey = "12744", versionKey = "12744",
                 equippedInSlots = { { quality = 2, itemLevel = 12 } } }
  local state = { level = 30, class = "Warrior" }

  it("a green goes by its own version, so a dear version elsewhere does not block it", function()
    MakeSpace.Data.AuctionPriceCeiling = { [777010] = 8700 }
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12744"] = 700, ["12722"] = 8700 } }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(gear, state)))
    local text = table.concat(MakeSpace.Verdict.SellAtVendorFacts(gear), "\n")
    assert.is_truthy(text:find("this version, 12744", 1, true))
    MakeSpace.Data.AuctionPriceCeiling = nil
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  it("a pricey version of a cheap item gets no green", function()
    MakeSpace.Data.AuctionPriceCeiling = { [777010] = 800 }
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12722"] = 27000 } }
    local pricey = {}
    for k, v in pairs(gear) do pricey[k] = v end
    pricey.bonusKey, pricey.versionKey = "12722", "12722"
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(pricey, state)))
    MakeSpace.Data.AuctionPriceCeiling = nil
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  it("stays silent for a version it has no price for, even when the item itself is cheap", function()
    MakeSpace.Data.AuctionPriceCeiling = { [777010] = 800 }
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12744"] = 800 } }
    local rare = {}
    for k, v in pairs(gear) do rare[k] = v end
    rare.bonusKey, rare.versionKey = "12723", "12723"
    assert.is_nil((MakeSpace.Verdict.Evaluate(rare, state)))
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(gear, state)))
    local text = table.concat(MakeSpace.Verdict.SellAtVendorFacts(rare), "\n")
    assert.is_truthy(text:find("this version has no auction price in your scan", 1, true))
    MakeSpace.Data.AuctionPriceCeiling = nil
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  it("a version with no price follows the dearest listed version when several are listed", function()
    local unlisted = {}
    for k, v in pairs(gear) do unlisted[k] = v end
    unlisted.bonusKey, unlisted.versionKey = "12723", "12723"
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12744"] = 800, ["12745"] = 700, ["12746"] = 900 } }
    local verdict, reason = MakeSpace.Verdict.Evaluate(unlisted, state)
    assert.are.equal("green", verdict)
    assert.are.equal("Vendor 7s 25c, auction up to 9s", reason)
    -- one dear version among the listed ones keeps the green away, and says nothing: the
    -- price is another version's, so "auction up to 27s" would be about the wrong item
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12744"] = 800, ["12745"] = 700, ["12746"] = 27000 } }
    assert.is_nil((MakeSpace.Verdict.Evaluate(unlisted, state)))
    -- two listed versions are too few to stand in for the rest
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12744"] = 800, ["12745"] = 700 } }
    assert.is_nil((MakeSpace.Verdict.Evaluate(unlisted, state)))
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  -- Auctionator's price may be another version's, so it is a floor for every version. A
  -- fresh one far over the vendor price makes "consider auctioning" true for a version the
  -- scan has no price for, though another version's price is not. It need not be steady
  -- over several days: this is a hint. (A Grizzly Jerkin of Intellect, 50s today and 15s
  -- five days ago, got no dot.)
  it("a version with no price is a yellow hint when Auctionator's fresh price is far over the vendor's", function()
    local unlisted = {}
    for k, v in pairs(gear) do unlisted[k] = v end
    unlisted.bonusKey, unlisted.versionKey = "12723", "12723"
    unlisted.livePrice, unlisted.liveAge, unlisted.liveSteady = 5000, 0, true
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12744"] = 8000, ["12745"] = 9000, ["12746"] = 9000 } }
    local verdict, reason, _, _, rule = MakeSpace.Verdict.Evaluate(unlisted, state)
    assert.are.equal("yellow", verdict)
    assert.are.equal("sell_at_vendor", rule)
    -- the price quoted is the floor, "from", never the dearest version's
    assert.are.equal("Consider auctioning (vendor 7s 25c, auction from 50s)", reason)
    -- a price that did not hold steady over the days says it too
    unlisted.liveSteady = false
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(unlisted, state)))
    -- nor is a floor that is not clearly over the vendor price
    unlisted.livePrice = 700
    assert.is_nil((MakeSpace.Verdict.Evaluate(unlisted, state)))
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  it("the same hint when the scan lists fewer than three versions, or none, of the item", function()
    local unlisted = {}
    for k, v in pairs(gear) do unlisted[k] = v end
    unlisted.bonusKey, unlisted.versionKey = "12723", "12723"
    unlisted.livePrice, unlisted.liveAge, unlisted.liveSteady = 5000, 0, false
    for _, listed in ipairs({ { ["12744"] = 800 }, {} }) do
      MakeSpace.Data.AuctionVariantCeiling = { [777010] = listed }
      local verdict, reason = MakeSpace.Verdict.Evaluate(unlisted, state)
      assert.are.equal("yellow", verdict)
      assert.are.equal("Consider auctioning (vendor 7s 25c, auction from 50s)", reason)
    end
    -- never a green, however low Auctionator's floor is, and nothing without a price at all
    unlisted.livePrice = 100
    assert.is_nil((MakeSpace.Verdict.Evaluate(unlisted, state)))
    unlisted.livePrice = nil
    assert.is_nil((MakeSpace.Verdict.Evaluate(unlisted, state)))
    local text = table.concat(MakeSpace.Verdict.SellAtVendorFacts(unlisted), "\n")
    assert.is_truthy(text:find("no verdict", 1, true))
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  it("a floor is rounded down, never up", function()
    local unlisted = {}
    for k, v in pairs(gear) do unlisted[k] = v end
    unlisted.bonusKey, unlisted.versionKey = "12723", "12723"
    unlisted.livePrice, unlisted.liveAge, unlisted.liveSteady = 5290, 0, true
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = { ["12744"] = 8000, ["12745"] = 9000, ["12746"] = 9000 } }
    local _, reason = MakeSpace.Verdict.Evaluate(unlisted, state)
    assert.are.equal("Consider auctioning (vendor 7s 25c, auction from 52s)", reason)
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  -- A version the scan has no price for, with nothing from Auctionator either, stays silent.
  it("an item marked as having versions but none priced stays silent", function()
    MakeSpace.Data.AuctionPriceCeiling = { [777010] = 800 }
    MakeSpace.Data.AuctionVariantCeiling = { [777010] = {} }
    assert.is_nil((MakeSpace.Verdict.Evaluate(gear, state)))
    MakeSpace.Data.AuctionPriceCeiling = nil
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)

  it("an item with no versions in the data uses its own ceiling", function()
    MakeSpace.Data.AuctionPriceCeiling = { [777010] = 800 }
    MakeSpace.Data.AuctionVariantCeiling = {}
    local plain = {}
    for k, v in pairs(gear) do plain[k] = v end
    plain.bonusKey, plain.versionKey = nil, nil
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(plain, state)))
    MakeSpace.Data.AuctionPriceCeiling = nil
    MakeSpace.Data.AuctionVariantCeiling = nil
  end)
end)

describe("Enchanters and bound recipes", function()
  local function state(professions)
    local names = {}
    for name in pairs(professions) do names[name] = true end
    return { level = 40, professionNames = names, professionRanks = professions,
             professionSkillLines = {}, professionsKnown = true }
  end
  local greenBoe = { id = 41002, classID = 4, subClassID = 2, quality = 2, itemLevel = 20,
    reqLevel = 18, sellPrice = 300, count = 1, isBound = false,
    equippedInSlots = { { quality = 2, itemLevel = 25 } } }

  it("green gear to vendor is left alone for an Enchanter", function()
    MakeSpace.Data.AuctionPriceCeiling = { [41002] = 400 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(greenBoe, state({}))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(greenBoe, state({ Enchanting = 100 }))))
    MakeSpace.Data.AuctionPriceCeiling = nil
  end)

  it("a bound green far below you is only yellow for an Enchanter", function()
    local item = { id = 41003, isBound = true, isEquippable = true, quality = 2, reqLevel = 10,
      itemLevel = 12, sellPrice = 100, count = 1 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, state({}))))
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(item, state({ Enchanting = 100 }))))
  end)

  it("a bound recipe for another profession gets no auction hint", function()
    local recipe = { id = 9002, classID = 9, subClassID = 6, quality = 1, isBound = true }
    assert.is_nil((MakeSpace.Verdict.Evaluate(recipe, state({ Mining = 50 }))))
    recipe.isBound = false
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(recipe, state({ Mining = 50 }))))
  end)
end)

describe("Gear with a low required level but a real item level", function()
  local state = { level = 27, professionNames = {}, professionsKnown = true }

  it("requires 1 but item level 24 is only 3 below you, so no verdict", function()
    local stitcher = { id = 7, isBound = true, isEquippable = true, quality = 2,
      reqLevel = 1, itemLevel = 24, sellPrice = 100, count = 1 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(stitcher, state)))
  end)

  it("judges by item level when it is the higher number", function()
    local item = { id = 8, isBound = true, isEquippable = true, quality = 2,
      reqLevel = 1, itemLevel = 5, sellPrice = 100, count = 1 }
    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)
    assert.are.equal("green", verdict)
    assert.are.equal("Item level 5", reason)
  end)
end)

describe("Tradable items the auction house may value more than a vendor", function()
  local state = { level = 30, professionNames = {}, professionsKnown = true }
  local function manual(overrides)
    local item = { id = 16645, classID = 12, quality = 1, count = 1, sellPrice = 5, isBound = false,
      bindType = 0, questItemQuestIDs = { 7 }, allQuestObjectivesCompleted = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("a finished quest item stays green when the auction pays about the vendor price", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 20 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(manual(), state)))
  end)

  it("a finished quest item that auctions for much more gets no verdict", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 800 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(manual(), state)))
    local trace = MakeSpace.Verdict.Trace(manual(), state)
    assert.are.equal("quest_objective_done", trace[1].rule)
    assert.is_truthy(trace[1].blockedBy:find("auction about 8s", 1, true))
  end)

  it("a stackable is judged by the stack: 4c vendor and 1s 75c auction is no green", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 175 }
    local blackmouth = manual({ sellPrice = 4, maxStack = 20, count = 7 })
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(blackmouth, state)
    assert.is_nil(verdict)
    assert.are.equal("Vendor 4c, auction about 2s", note)
    -- a single item is judged by itself: 1s 75c for a 4c item is still a trip worth making
    assert.is_nil((MakeSpace.Verdict.Evaluate(manual({ sellPrice = 4 }), state)))
  end)

  it("a stackable that auctions for about the vendor price is still green", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 35 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(manual({ sellPrice = 30, maxStack = 20 }), state)))
    -- 70c is 40c more apiece, 8s over a stack: worth listing
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 70 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(manual({ sellPrice = 30, maxStack = 20 }), state)))
  end)

  it("a green is dropped for an item the scan prices over the cap, and says so", function()
    MakeSpace.Data.AuctionPriceCeiling = {}
    MakeSpace.Data.AuctionAboveCap = { [16645] = true }
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(manual(), state)
    MakeSpace.Data.AuctionAboveCap = nil
    assert.is_nil(verdict)
    assert.is_truthy(note and note:find("auction over", 1, true))
  end)

  it("one listing of an item can hold a green back when it is dear, and never gives one", function()
    MakeSpace.Data.AuctionPriceCeiling = {}
    MakeSpace.Data.AuctionLone = { [16645] = 5000 }
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(manual(), state)
    assert.is_nil(verdict)
    assert.is_truthy(note and note:find("listed at", 1, true))
    -- a cheap lone listing is not a price: the other rules decide, as with no price at all
    MakeSpace.Data.AuctionLone = { [16645] = 3 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(manual(), state)))
    MakeSpace.Data.AuctionLone = nil
  end)

  it("a dropped green hands back a note with both prices for the tooltip", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 800 }
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(manual(), state)
    assert.is_nil(verdict)
    assert.are.equal("Vendor 5c, auction about 8s", note)
  end)

  it("a manual that auctions for about the vendor price has no note", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 20 }
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(manual(), state)
    assert.are.equal("green", verdict)
    assert.is_nil(note)
  end)

  it("an item with no vendor price says so in the note", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 800 }
    local _, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(manual({ sellPrice = 0 }), state)
    assert.are.equal("No vendor price, auction about 8s", note)
  end)

  it("an unknown market gives no price note, since there is no price to show", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 800 }
    MakeSpace.Data.AuctionPricesMissing = true
    local _, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(manual(), state)
    MakeSpace.Data.AuctionPricesMissing = nil
    assert.is_nil(note)
  end)

  it("a finished quest item gets no green when the player's market is unknown", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 20 }
    MakeSpace.Data.AuctionPricesMissing = true
    local verdict = MakeSpace.Verdict.Evaluate(manual(), state)
    local trace = MakeSpace.Verdict.Trace(manual(), state)
    MakeSpace.Data.AuctionPricesMissing = nil
    assert.is_nil(verdict)
    assert.is_truthy(trace[1].blockedBy:find("no recent auction prices", 1, true))
  end)

  it("marks an item that waits only for an auction price, and not one that has none to wait for", function()
    MakeSpace.Data.AuctionPricesMissing = true
    assert.are.equal(true, MakeSpace.Verdict.Judge(manual(), state).waitingForPrices)
    MakeSpace.Data.AuctionPricesMissing = nil
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 20 }
    assert.is_nil(MakeSpace.Verdict.Judge(manual(), state).waitingForPrices)
    MakeSpace.Data.AuctionPriceCeiling = nil
  end)

  it("an item that cannot be listed stays green even when the market is unknown", function()
    MakeSpace.Data.AuctionPricesMissing = true
    local verdict = MakeSpace.Verdict.Evaluate(manual({ isBound = true }), state)
    MakeSpace.Data.AuctionPricesMissing = nil
    assert.are.equal("green", verdict)
  end)

  it("a soulbound or quest-bound item cannot be listed, so the price is ignored", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 300 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(manual({ isBound = true }), state)))
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(manual({ bindType = 4 }), state)))
  end)

  it("an item the auction has no price for stays green", function()
    MakeSpace.Data.AuctionPriceCeiling = { [99999] = 300 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(manual(), state)))
  end)

  it("an item with no vendor price is held back once the auction pays real money", function()
    MakeSpace.Data.AuctionPriceCeiling = { [16645] = 500 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(manual({ sellPrice = 0 }), state)))
  end)

  it("a version the data does not know is silenced", function()
    MakeSpace.Data.AuctionPriceCeiling = {}
    MakeSpace.Data.AuctionVariantCeiling = { [16645] = { ["1111"] = 10 } }
    assert.is_nil((MakeSpace.Verdict.Evaluate(manual({ versionKey = "2222" }), state)))
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(manual({ versionKey = "1111" }), state)))
  end)

  it("an unused trade good worth more at auction than at a vendor is not green", function()
    MakeSpace.Data.ReagentProfessions = {}
    local good = { id = 777, classID = 7, subClassID = 9, quality = 1, count = 1, sellPrice = 10, isBound = false }
    MakeSpace.Data.AuctionPriceCeiling = {}
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(good, state)))
    MakeSpace.Data.AuctionPriceCeiling = { [777] = 800 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(good, state)))
  end)

  it("a vendor reagent for a profession you lack is not green when the auction pays more", function()
    MakeSpace.Data.VendorReagents = { [3371] = {} }
    MakeSpace.Data.ReagentProfessions = { [3371] = { { "Alchemy", 1, 1, 100 } } }
    local vial = { id = 3371, classID = 7, quality = 1, count = 1, sellPrice = 2, isBound = false }
    MakeSpace.Data.AuctionPriceCeiling = {}
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(vial, state)))
    MakeSpace.Data.AuctionPriceCeiling = { [3371] = 800 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(vial, state)))
  end)

  it("a blue is never green, whatever the data says", function()
    MakeSpace.Data.AuctionPriceCeiling = { [41100] = 100 }
    local blue = { id = 41100, classID = 4, subClassID = 2, quality = 3, itemLevel = 12, reqLevel = 10,
      sellPrice = 500, count = 1, isBound = false, isEquippable = true,
      equippedInSlots = { { quality = 3, itemLevel = 30 } } }
    for _, bound in ipairs({ false, true }) do
      blue.isBound = bound
      assert.is_truthy((MakeSpace.Verdict.Evaluate(blue, state)) ~= "green")
    end
  end)
end)


describe("The limit has no cliffs", function()
  local state = { level = 20, professionNames = {}, professionsKnown = true }
  local function gear(vendor)
    return { id = 41200, classID = 4, subClassID = 2, quality = 2, itemLevel = 20, reqLevel = 18,
      sellPrice = vendor, count = 1, isBound = false,
      equippedInSlots = { { quality = 2, itemLevel = 25 } } }
  end

  it("the limit never falls as the vendor price rises, for either curve", function()
    for _, source in ipairs({ "live", "item", "version" }) do
      for _, stackable in ipairs({ false, true }) do
        local last = 0
        for vendor = 1, 30000 do
          local limit = MakeSpace.Curves.Limit(vendor, source, stackable)
          assert.is_truthy(limit >= last)
          last = limit
        end
      end
    end
  end)

  it("tells /makespace why the real prices and the limit", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [41200] = 778 }
    local facts = table.concat(MakeSpace.Verdict.SellAtVendorFacts(gear(577)), "\n")
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.is_truthy(facts:find("vendor 5s 77c", 1, true))
    assert.is_truthy(facts:find("auction ceiling 7s 78c", 1, true))
    assert.is_truthy(facts:find("limit ", 1, true))
  end)

  it("the tooltip note for a dropped green still shows the real prices", function()
    local savedReagents, savedPrices = MakeSpace.Data.ReagentProfessions, MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.ReagentProfessions = {}
    MakeSpace.Data.AuctionPriceCeiling = { [777] = 899 }
    local good = { id = 777, classID = 7, subClassID = 9, quality = 1, count = 1, sellPrice = 100, isBound = false }
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(good, state)
    MakeSpace.Data.ReagentProfessions, MakeSpace.Data.AuctionPriceCeiling = savedReagents, savedPrices
    assert.is_nil(verdict)
    assert.are.equal("Vendor 1s, auction about 9s", note)
  end)
end)

describe("Repeatable quests and hint items", function()
  local function questItem(overrides)
    local item = { id = 9301, classID = 12, quality = 1, questItemQuestIDs = { 5101 },
                   allQuestObjectivesCompleted = false, openQuestIDs = { 5101 }, onOpenQuest = false }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local function as(faction, level)
    return { level = level or 60, faction = faction, professionNames = {}, professionsKnown = true }
  end
  MakeSpace.Data.QuestInfo = MakeSpace.Data.QuestInfo or {}
  MakeSpace.Data.QuestInfo[5101] = { 5, "Elwynn Forest", "Wolf Problem" }

  local function withRepeatable(fn)
    local saved = MakeSpace.Data.RepeatableQuests
    MakeSpace.Data.RepeatableQuests = { [5101] = true }
    local ok, err = pcall(fn)
    MakeSpace.Data.RepeatableQuests = saved
    assert.is_truthy(ok, err)
  end
  local function withBooks(fn)
    local saved = MakeSpace.Data.LibraryBooks
    MakeSpace.Data.LibraryBooks = { [99500] = true }
    local ok, err = pcall(fn)
    MakeSpace.Data.LibraryBooks = saved
    assert.is_truthy(ok, err)
  end

  it("an item for a repeatable quest is not called low-level, however low the quest", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(questItem(), as("Horde"))))
    withRepeatable(function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), as("Horde"))))
    end)
  end)

  it("a Blood Shard tells a Horde character what to trade it for", function()
    local shard = questItem({ id = 5075, questItemQuestIDs = { 5101 } })
    withRepeatable(function()
      local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(shard, as("Horde"))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Trade 4 of these to Mangletooth for a buff in the Barrens", reason)
      assert.are.equal("item_hint", rule)
      assert.are.equal("Trade for a buff", heading.title)
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(shard, as(nil))))
    end)
  end)

  it("an Alliance character gets no Blood Shard hint", function()
    local shard = questItem({ id = 5075 })
    withRepeatable(function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(shard, as("Alliance"))))
    end)
  end)

  it("a library book says where to hand it in, by faction", function()
    withBooks(function()
      local book = { id = 99500, classID = 12, quality = 1, sellPrice = 0, count = 1 }
      local verdict, reason, _, _, rule = MakeSpace.Verdict.Evaluate(book, as("Alliance"))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Library book, hand it in to Garion Wendell in Stormwind", reason)
      assert.are.equal("item_hint", rule)
      local _, horde = MakeSpace.Verdict.Evaluate(book, as("Horde"))
      assert.are.equal("Library book, hand it in to Owen Thadd in Undercity", horde)
      local _, either = MakeSpace.Verdict.Evaluate(book, as(nil))
      assert.are.equal("Library book, hand it in to the librarian in Stormwind or Undercity", either)
    end)
  end)

  it("a library book is never called a low-level quest item", function()
    withBooks(function()
      local book = questItem({ id = 99500 })
      local _, reason = MakeSpace.Verdict.Evaluate(book, as("Horde", 60))
      assert.are.equal("Library book, hand it in to Owen Thadd in Undercity", reason)
    end)
  end)

  it("a book that is a consumable still gets its hint", function()
    withBooks(function()
      local book = { id = 99500, classID = 0, subClassID = 0, quality = 1, sellPrice = 0, count = 1 }
      local verdict, _, _, _, rule = MakeSpace.Verdict.Evaluate(book, as("Horde"))
      assert.are.equal("yellow", verdict)
      assert.are.equal("item_hint", rule)
    end)
  end)

  it("a book that can no longer be handed in gets no hint", function()
    withBooks(function()
      local misc = { id = 99500, classID = 15, quality = 1, sellPrice = 0, count = 1, startsQuestCompleted = true }
      assert.is_nil((MakeSpace.Verdict.Evaluate(misc, as("Horde"))))
      local done = { id = 99500, classID = 15, quality = 1, sellPrice = 0, count = 1,
        questItemQuestIDs = { 5101 }, allQuestObjectivesCompleted = true }
      assert.is_nil((MakeSpace.Verdict.Evaluate(done, as("Horde"))))
    end)
  end)

  it("a book whose quest is already finished is still green", function()
    withBooks(function()
      local book = { id = 99500, classID = 12, quality = 1, sellPrice = 0, count = 1,
        startsQuestID = 5101, startsQuestCompleted = true }
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(book, as("Horde"))))
    end)
  end)
end)

describe("Drinks for classes without mana", function()
  local function drink(overrides)
    local item = { id = 9451, classID = 0, subClassID = 5, quality = 1, reqLevel = 25, count = 5,
      sellPrice = 40, restoresHealthOrMana = true, restoresManaOnly = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local function as(class)
    return { level = 30, playerClass = class, professionNames = {}, professionsKnown = true }
  end

  it("a warrior or rogue gets the no-mana yellow on a drink", function()
    local verdict, reason, _, _, rule = MakeSpace.Verdict.Evaluate(drink(), as("WARRIOR"))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Warriors have no mana", reason)
    assert.are.equal("mana_consumable", rule)
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(drink(), as("ROGUE"))))
  end)

  it("a class with mana keeps its drinks", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(drink(), as("MAGE"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(drink(), as("DRUID"))))
  end)

  it("food that also heals is not a drink", function()
    local feast = drink({ restoresManaOnly = false })
    assert.is_nil((MakeSpace.Verdict.Evaluate(feast, as("WARRIOR"))))
  end)
end)

describe("Reagents only used by professions you lack", function()
  local function item(overrides)
    local good = { id = 8001, classID = 7, subClassID = 7, quality = 1, count = 4, sellPrice = 100, isBound = false }
    for key, value in pairs(overrides or {}) do good[key] = value end
    return good
  end
  local function player(professions)
    local names, ranks = {}, {}
    for name, rank in pairs(professions) do names[name] = true; ranks[name] = rank end
    return { level = 40, playerClass = "WARRIOR", professionNames = names, professionRanks = ranks,
             professionsKnown = true }
  end
  local TWO = { Mining = 100, Blacksmithing = 100 }

  local function withData(overrides, fn)
    local keys = { "ReagentProfessions", "ReagentChains", "VendorReagents", "ClassReagents", "AuctionPriceCeiling" }
    local saved = {}
    for _, key in ipairs(keys) do saved[key] = MakeSpace.Data[key] end
    MakeSpace.Data.ReagentProfessions = { [8001] = { { "Alchemy", 1, 1, 100 } } }
    MakeSpace.Data.ReagentChains, MakeSpace.Data.VendorReagents = nil, nil
    MakeSpace.Data.ClassReagents, MakeSpace.Data.AuctionPriceCeiling = nil, nil
    for key, value in pairs(overrides or {}) do MakeSpace.Data[key] = value end
    local ok, err = pcall(fn)
    for _, key in ipairs(keys) do MakeSpace.Data[key] = saved[key] end
    assert.is_truthy(ok, err)
  end

  it("is yellow with the professions that use it", function()
    withData(nil, function()
      local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(item(), player(TWO))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Only used by professions you don't have", reason)
      assert.is_truthy(heading.hintsAuction)
      assert.are.equal("other_profession_reagent", rule)
      assert.are.equal("Used by Alchemy", heading.detail)
    end)
  end)

  it("shows the vendor and auction prices when the auction is worth it", function()
    withData({ AuctionPriceCeiling = { [8001] = 800 } }, function()
      local _, reason, _, _, _, _, note = MakeSpace.Verdict.Evaluate(item(), player(TWO))
      assert.are.equal("Vendor 1s, auction about 8s", note)
      assert.are.equal("Only used by professions you don't have", reason)
    end)
    withData(nil, function()
      local verdict, reason, _, _, _, _, note = MakeSpace.Verdict.Evaluate(item(), player(TWO))
      assert.are.equal("yellow", verdict)
      assert.is_nil(note)
      -- no price data: the hint cannot say either way, so it stays
      assert.are.equal("Only used by professions you don't have", reason)
    end)
  end)

  it("leaves the price line out, and stops suggesting the auction house, when it pays next to nothing", function()
    -- a couple of copper at the auction, and a vendor price it does not clearly beat
    withData({ AuctionPriceCeiling = { [8001] = 3 } }, function()
      local verdict, reason, _, _, _, _, note = MakeSpace.Verdict.Evaluate(item({ count = 8 }), player(TWO))
      assert.are.equal("yellow", verdict)
      assert.is_nil(note)
      assert.are.equal("Only used by professions you don't have", reason)
    end)
    -- worth more than a vendor, under the listing floor, but a stack worth real money
    withData({ AuctionPriceCeiling = { [8001] = 40 } }, function()
      local verdict, reason = MakeSpace.Verdict.Evaluate(
        { id = 8001, classID = 7, subClassID = 5, quality = 1, sellPrice = 2, maxStack = 20, count = 20 }, player(TWO))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Only used by professions you don't have", reason)
    end)
  end)

  it("an old price that is clearly low shows its own number and can make a small stack green", function()
    withData({ AuctionPriceCeiling = { [8001] = 800 } }, function()
      local small = item()
      small.sellPrice, small.stalePrice, small.staleAge, small.count = 20, 26, 4, 3
      local verdict, reason, _, _, _, _, note = MakeSpace.Verdict.Evaluate(small, player(TWO))
      assert.are.equal("green", verdict)
      assert.are.equal("Not your profession, worth very little", reason)
      -- the old reading is shown instead of the scan's 8s
      assert.are.equal("Vendor 20c, auction about 26c", note)
    end)
  end)

  it("with an old low price, a stack worth real money stays a yellow without the auction nudge", function()
    withData({ AuctionPriceCeiling = { [8001] = 800 } }, function()
      local big = item()
      big.sellPrice, big.stalePrice, big.staleAge, big.count = 20, 26, 4, 20
      local verdict, reason, _, _, _, _, note = MakeSpace.Verdict.Evaluate(big, player(TWO))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Only used by professions you don't have", reason)
      assert.are.equal("Vendor 20c, auction about 26c", note)
    end)
  end)

  it("an old high price keeps the hint", function()
    withData(nil, function()
      local dear = item()
      dear.sellPrice, dear.stalePrice, dear.staleAge = 20, 500, 4
      local verdict, reason = MakeSpace.Verdict.Evaluate(dear, player(TWO))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Only used by professions you don't have", reason)
    end)
  end)

  describe("worth very little", function()
    local cheap = { id = 8001, classID = 7, subClassID = 5, quality = 1, sellPrice = 2, maxStack = 20, count = 3 }

    it("is green when the price is known, low, and the whole stack is worth next to nothing", function()
      withData({ AuctionPriceCeiling = { [8001] = 8 } }, function()
        local verdict, reason, _, _, rule, _, note = MakeSpace.Verdict.Evaluate(cheap, player(TWO))
        assert.are.equal("green", verdict)
        assert.are.equal("Not your profession, worth very little", reason)
        assert.are.equal("other_profession_reagent", rule)
        assert.are.equal("Vendor 2c, auction about 8c", note)
      end)
    end)

    it("never from a missing price: an item nobody lists may be rare", function()
      withData(nil, function()
        assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(cheap, player(TWO))))
      end)
    end)

    it("not when the stack adds up: 20 of them is real money", function()
      withData({ AuctionPriceCeiling = { [8001] = 8 } }, function()
        local big = { id = 8001, classID = 7, subClassID = 5, quality = 1, sellPrice = 40, maxStack = 20, count = 20 }
        assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(big, player(TWO))))
      end)
    end)

    it("the bar rises with the level, since money does", function()
      withData({ AuctionPriceCeiling = { [8001] = 8 } }, function()
        local stack = { id = 8001, classID = 7, subClassID = 5, quality = 1, sellPrice = 8, maxStack = 20, count = 12 }
        local low, high = player(TWO), player(TWO)
        low.level, high.level = 5, 60
        assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(stack, low)))   -- about 1s 10c on a 50c bar
        assert.are.equal("green", (MakeSpace.Verdict.Evaluate(stack, high)))   -- the same stack on a 3s bar
      end)
    end)

    it("an item a vendor sells for the profession's own use stays protected", function()
      withData({ AuctionPriceCeiling = { [8001] = 40 }, VendorReagents = { [8001] = { 171 } } }, function()
        assert.is_truthy((MakeSpace.Verdict.Evaluate(cheap, player(TWO))) ~= "green")
      end)
    end)
  end)

  it("stays silent until both primary professions are taken", function()
    withData(nil, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player({ Mining = 100 }))))
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player({}))))
      -- secondary professions do not fill a primary slot
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player({ Mining = 100, Cooking = 50, ["First Aid"] = 50 }))))
    end)
  end)

  it("stays silent when one of your professions uses it, directly or through a chain", function()
    withData({ ReagentProfessions = { [8001] = { { "Alchemy", 1, 1, 100 }, { "Blacksmithing", 1, 1, 100 } } } }, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player(TWO))))
    end)
    withData({ ReagentChains = { [8001] = { { "Mining", 1, 300 } } } }, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player(TWO))))
    end)
  end)

  it("stays silent for a bag of only gathering professions", function()
    withData(nil, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player({ Mining = 100, Herbalism = 100 }))))
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player({ Skinning = 100, Mining = 100 }))))
      -- one crafting profession is enough to speak
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(item(), player({ Skinning = 100, Tailoring = 100 }))))
    end)
  end)

  it("stays silent when Cooking, First Aid or Fishing uses it, since anyone can learn those", function()
    withData({ ReagentProfessions = { [8001] = { { "Alchemy", 1, 1, 100 }, { "First Aid", 1, 1, 100 } } } }, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player(TWO))))
    end)
    withData({ ReagentChains = { [8001] = { { "Cooking", 1, 100 } } } }, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), player(TWO))))
    end)
  end)

  it("is not shown in the bank, where mats for another character wait", function()
    local bank = MakeSpace.Verdict.ForBank({ verdict = "yellow", reason = "Only used by professions you don't have",
      rule = "other_profession_reagent" })
    assert.is_nil(bank.verdict)
  end)

  it("leaves vendor-sold reagents to the vendor reagent rule", function()
    withData({ VendorReagents = { [8001] = {} } }, function()
      local verdict, reason = MakeSpace.Verdict.Evaluate(item(), player(TWO))
      assert.are.equal("green", verdict)
      assert.are.equal("Vendor reagent (Alchemy)", reason)
    end)
  end)

  it("stays silent for soulbound items and class reagents", function()
    withData(nil, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(item({ isBound = true }), player(TWO))))
    end)
    withData({ ClassReagents = { [8001] = { classes = { MAGE = true }, name = "X", verdict = "yellow" } } }, function()
      local _, _, _, _, rule = MakeSpace.Verdict.Evaluate(item(), player(TWO))
      assert.is_truthy(rule ~= "other_profession_reagent")
    end)
  end)

  it("says nothing when the player's professions could not be read", function()
    withData(nil, function()
      local unknown = player(TWO)
      unknown.professionsKnown = false
      assert.is_nil((MakeSpace.Verdict.Evaluate(item(), unknown)))
    end)
  end)
end)

describe("Items for a quest far above you", function()
  local function questItem(overrides)
    local item = { id = 9400, classID = 12, quality = 1, questItemQuestIDs = { 5201 },
                   allQuestObjectivesCompleted = false, openQuestIDs = { 5201 }, onOpenQuest = false }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local function at(level) return { level = level, professionNames = {}, professionsKnown = true } end
  MakeSpace.Data.QuestInfo = MakeSpace.Data.QuestInfo or {}
  -- The quest level says 60 for all of these. What matters is the level to accept them.
  MakeSpace.Data.QuestInfo[5201] = { 60, nil, "Far Quest" }
  MakeSpace.Data.QuestInfo[5202] = { 60, nil, "Open Quest" }
  MakeSpace.Data.QuestInfo[5203] = { 60, nil, "Early Quest" }

  local function withRequired(levels, fn, events)
    local savedLevels, savedEvents = MakeSpace.Data.QuestRequiredLevels, MakeSpace.Data.QuestEvents
    MakeSpace.Data.QuestRequiredLevels, MakeSpace.Data.QuestEvents = levels, events
    local ok, err = pcall(fn)
    MakeSpace.Data.QuestRequiredLevels, MakeSpace.Data.QuestEvents = savedLevels, savedEvents
    assert.is_truthy(ok, err)
  end
  local FAR = { [5201] = 55, [5202] = 30, [5203] = 25 }

  it("says to bank an item for a quest you cannot take for a long while", function()
    withRequired(FAR, function()
      local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(questItem(), at(30))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Needed later, quest requires level 55", reason)
      assert.are.equal("distant_quest_item", rule)
      assert.are.equal("Needed later", heading.title)
      assert.are.equal("Far Quest, from level 55", heading.detail)
    end)
  end)

  it("leaves a Soul Shard alone even though a far quest asks for it", function()
    withRequired({ [5201] = 55 }, function()
      -- The warlock bag dump: Soul Shards were marked "Needed later, quest requires level 31".
      local shard = questItem({ id = 6265, classID = 15, subclassID = 1 })
      local verdict = MakeSpace.Verdict.Evaluate(shard, at(11))
      assert.is_nil(verdict)
    end)
  end)

  it("still says to bank a gem or a key that a far quest asks for", function()
    withRequired({ [5201] = 55 }, function()
      local gem = questItem({ id = 9400, classID = 3 })
      local verdict, reason = MakeSpace.Verdict.Evaluate(gem, at(30))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Needed later, quest requires level 55", reason)
    end)
  end)

  it("names the event for an event quest, whatever your level", function()
    -- Vibrant Plumes: a level 60 quest that opens at level 30, offered by the Faire.
    withRequired({ [5201] = 30 }, function()
      local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(questItem(), at(30))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Needed later, for a Darkmoon Faire quest", reason)
      assert.are.equal("distant_quest_item", rule)
      assert.are.equal("Needed later", heading.title)
      assert.are.equal("Darkmoon Faire quest: Far Quest", heading.detail)
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(questItem(), at(60))))
    end, { [5201] = "Darkmoon Faire" })
  end)

  it("works from the event list alone, and says what it is for a seasonal quest", function()
    withRequired(nil, function()
      local _, reason, _, _, _, heading = MakeSpace.Verdict.Evaluate(questItem(), at(60))
      assert.are.equal("Needed later, for a seasonal event quest", reason)
      assert.are.equal("Seasonal event quest: Far Quest", heading.detail)
    end, { [5201] = "seasonal event" })
  end)

  it("an event quest does not hide a quest that is within reach", function()
    withRequired({ [5202] = 30 }, function()
      local item = questItem({ questItemQuestIDs = { 5201, 5202 }, openQuestIDs = { 5201, 5202 } })
      assert.is_nil((MakeSpace.Verdict.Evaluate(item, at(30))))
    end, { [5201] = "Darkmoon Faire" })
  end)

  it("when a far quest and an event quest both want it, the far quest is named", function()
    withRequired({ [5203] = 50 }, function()
      local item = questItem({ questItemQuestIDs = { 5201, 5203 }, openQuestIDs = { 5201, 5203 } })
      local _, reason = MakeSpace.Verdict.Evaluate(item, at(30))
      assert.are.equal("Needed later, quest requires level 50", reason)
    end, { [5201] = "Darkmoon Faire" })
  end)

  it("goes by the level to accept the quest, not the quest's own level", function()
    -- Like Vibrant Plumes: a level 60 quest that opens at level 30.
    withRequired({ [5201] = 30 }, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), at(30))))
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(questItem(), at(19))))
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), at(20))))
    end)
  end)

  it("stops once the quest is within 10 levels of opening", function()
    withRequired(FAR, function()
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(questItem(), at(44))))
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), at(45))))
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), at(58))))
    end)
  end)

  it("stays silent for a quest with no known required level, or without the data at all", function()
    withRequired(FAR, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(
        questItem({ questItemQuestIDs = { 9999 }, openQuestIDs = { 9999 } }), at(30))))
    end)
    withRequired(nil, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), at(30))))
    end)
  end)

  it("stays silent when any open quest for the item can be taken soon", function()
    withRequired(FAR, function()
      local item = questItem({ questItemQuestIDs = { 5201, 5202 }, openQuestIDs = { 5201, 5202 } })
      assert.is_nil((MakeSpace.Verdict.Evaluate(item, at(30))))
    end)
  end)

  it("names the nearest quest when several are far off", function()
    withRequired({ [5201] = 55, [5203] = 48 }, function()
      local item = questItem({ questItemQuestIDs = { 5201, 5203 }, openQuestIDs = { 5201, 5203 } })
      local _, reason, _, _, _, heading = MakeSpace.Verdict.Evaluate(item, at(30))
      assert.are.equal("Needed later, quest requires level 48", reason)
      assert.are.equal("Early Quest, from level 48", heading.detail)
    end)
  end)

  it("stays silent for a quest in your log", function()
    withRequired(FAR, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem({ onOpenQuest = true }), at(30))))
    end)
  end)

  it("also covers an item that starts a far quest, until that quest is done", function()
    withRequired(FAR, function()
      local starter = { id = 9401, classID = 12, quality = 1, startsQuestID = 5201, startsQuestCompleted = false }
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(starter, at(30))))
      starter.startsQuestCompleted = true
      assert.is_truthy(select(5, MakeSpace.Verdict.Evaluate(starter, at(30))) ~= "distant_quest_item")
    end)
  end)

  it("a plain material counts too, unless a recipe uses it or it is gear", function()
    withRequired(FAR, function()
      local plume = questItem({ id = 5117, classID = 15 })
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(plume, at(30))))
      local saved = MakeSpace.Data.ReagentProfessions
      MakeSpace.Data.ReagentProfessions = { [5117] = { { "Tailoring", 1, 1, 100 } } }
      local used = MakeSpace.Verdict.Evaluate(plume, at(30))
      MakeSpace.Data.ReagentProfessions = saved
      assert.is_nil(used)
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem({ id = 5118, classID = 4, isEquippable = true }), at(30))))
    end)
  end)

  it("is not shown in the bank", function()
    local _, heading = MakeSpace.Verdict.Note("later_quest", 55, "Far Quest")
    local bank = MakeSpace.Verdict.ForBank({ verdict = "yellow", reason = "Needed later, quest requires level 55",
      rule = "distant_quest_item", heading = heading })
    assert.is_nil(bank.verdict)
  end)

  it("never mixes with the far-below hint", function()
    MakeSpace.Data.QuestInfo[5204] = { 5, "Elwynn Forest", "Wolf Problem" }
    withRequired(FAR, function()
      local low = questItem({ questItemQuestIDs = { 5204 }, openQuestIDs = { 5204 } })
      local _, _, _, _, rule = MakeSpace.Verdict.Evaluate(low, at(30))
      assert.are.equal("trivial_quest_item", rule)
    end)
  end)
end)

describe("Quests that need a profession", function()
  local saved
  local function withInfo()
    saved = MakeSpace.Data.QuestInfo
    -- skill 164 is Blacksmithing, 185 Cooking
    MakeSpace.Data.QuestInfo = {
      [1] = { 40, "Tanaris", "Smith's Order", nil, nil, nil, 164 },
      [2] = { 40, "Tanaris", "Ordinary Errand" },
      [3] = { 40, "Tanaris", "Cook's Order", nil, nil, nil, 185 },
    }
  end
  local function restore() MakeSpace.Data.QuestInfo = saved end

  it("is left out when you do not have the profession", function()
    withInfo()
    local kept = MakeSpace.Verdict.QuestsThatMatter({ 1, 2 }, { faction = "Horde", skillLines = { [185] = true } })
    restore()
    assert.are.equal(1, #kept)
    assert.are.equal(2, kept[1])
  end)

  it("stays for Cooking, First Aid and Fishing, which anyone can learn", function()
    withInfo()
    local kept = MakeSpace.Verdict.QuestsThatMatter({ 3 }, { faction = "Horde", skillLines = { [164] = true } })
    restore()
    assert.are.equal(1, #kept)
  end)

  it("stays when you have the profession, at any skill", function()
    withInfo()
    local kept = MakeSpace.Verdict.QuestsThatMatter({ 1, 2 }, { faction = "Horde", skillLines = { [164] = true } })
    restore()
    assert.are.equal(2, #kept)
  end)

  it("stays when your professions are not known", function()
    withInfo()
    local kept = MakeSpace.Verdict.QuestsThatMatter({ 1, 2 }, { faction = "Horde" })
    restore()
    assert.are.equal(2, #kept)
  end)

  it("stays when the quest is already in your log", function()
    withInfo()
    local kept = MakeSpace.Verdict.QuestsThatMatter({ 1 },
        { faction = "Horde", skillLines = {}, inLog = function(id) return id == 1 end })
    restore()
    assert.are.equal(1, #kept)
  end)
end)

describe("Old Auctionator readings only ever block", function()
  local state = { level = 20, professionNames = {}, professionsKnown = true }
  local function thread(overrides)
    local item = { id = 2320, classID = 7, subClassID = 5, quality = 1, sellPrice = 10,
      count = 1, isBound = false, maxStack = 20 }
    for key, value in pairs(overrides) do item[key] = value end
    return item
  end
  local function evaluate(item)
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = {}
    local verdict, reason, _, _, _, _, note = MakeSpace.Verdict.Evaluate(item, state)
    MakeSpace.Data.AuctionPriceCeiling = saved
    return verdict, reason, note
  end

  it("a week-old high reading keeps a vendor reagent from going green", function()
    local verdict, _, note = evaluate(thread({ stalePrice = 5000, staleAge = 8 }))
    assert.is_nil(verdict)
    assert.are.equal("Vendor 10c, auction about 50s", note)
  end)

  it("a two-day-old high reading with no scanned price blocks too", function()
    local verdict = evaluate(thread({ livePrice = 5000, liveAge = 2 }))
    assert.is_nil(verdict)
  end)

  it("a low old reading does not block", function()
    local verdict = evaluate(thread({ stalePrice = 10, staleAge = 8 }))
    assert.are.equal("green", verdict)
  end)

  it("an old reading at the oldest age still used blocks when high and never makes a green", function()
    local age = MakeSpace.Live and MakeSpace.Live.MAX_STALE_DAYS or 14
    assert.is_nil((evaluate(thread({ stalePrice = 5000, staleAge = age }))))
    -- low, it is only as good as the no-price default for a vendor reagent: the same green as with no price
    assert.are.equal((evaluate(thread({}))), (evaluate(thread({ stalePrice = 10, staleAge = age }))))
  end)
end)

describe("Green gear the auction pays well for", function()
  it("is a yellow that says to consider auctioning, with no price line when Auctionator has it", function()
    local item = { id = 42001, classID = 4, subClassID = 2, quality = 2, itemLevel = 20,
      reqLevel = 18, sellPrice = 300, count = 1, isBound = false, liveAge = 0, livePrice = 5000,
      equippedInSlots = { { quality = 2, itemLevel = 25 } } }
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = {}
    local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(item,
        { level = 20, professionNames = {}, professionsKnown = true })
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("yellow", verdict)
    assert.are.equal("sell_at_vendor", rule)
    assert.are.equal("Consider auctioning (vendor 3s, auction about 50s)", reason)
    assert.are.equal("Consider auctioning", heading.title)
    assert.is_nil(heading.detail)
  end)

  it("shows the price line under it when the price is the scan's", function()
    local item = { id = 42001, classID = 4, subClassID = 2, quality = 2, itemLevel = 20,
      reqLevel = 18, sellPrice = 300, count = 1, isBound = false,
      equippedInSlots = { { quality = 2, itemLevel = 25 } } }
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [42001] = 5000 }
    local verdict, _, _, _, _, heading = MakeSpace.Verdict.Evaluate(item,
        { level = 20, professionNames = {}, professionsKnown = true })
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("yellow", verdict)
    assert.are.equal("Consider auctioning", heading.title)
    assert.are.equal("Vendor 3s, auction about 50s", heading.detail)
  end)
end)

describe("Price text when a price addon already shows the price", function()
  local function item(overrides)
    local base = { id = 42001, classID = 4, subClassID = 2, quality = 2, itemLevel = 20,
      reqLevel = 18, sellPrice = 300, count = 1, isBound = false,
      equippedInSlots = { { quality = 2, itemLevel = 25 } } }
    for k, v in pairs(overrides or {}) do base[k] = v end
    return base
  end
  local function hintFor(overrides)
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [42001] = 5000 }
    local verdict, _, _, _, _, heading = MakeSpace.Verdict.Evaluate(item(overrides),
        { level = 20, professionNames = {}, professionsKnown = true })
    MakeSpace.Data.AuctionPriceCeiling = saved
    return verdict, heading
  end

  -- The addon's tooltip shows its own reading whatever number Make Space judged by, so
  -- a reading that was not used (a lowball, a lone one, an old one) still shows there.
  it("a hint on the scan's price drops the price when the addon has a reading it did not use", function()
    local verdict, heading = hintFor({ livePrice = 100, liveAge = 0 })
    assert.are.equal("yellow", verdict)
    assert.are.equal("Consider auctioning", heading.title)
    assert.is_nil(heading.detail)
  end)

  it("an old reading counts too", function()
    local _, heading = hintFor({ stalePrice = 100, staleAge = 5 })
    assert.is_nil(heading.detail)
  end)

  it("with no reading at all the price stays, since nothing else shows it", function()
    local _, heading = hintFor({})
    assert.are.equal("Vendor 3s, auction about 50s", heading.detail)
  end)

  it("flags the price line as shown by the addon for a reading that was not the number used", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [3827] = 5000 }
    local function judge(fields)
      local potion = { id = 3827, classID = 0, subClassID = 1, quality = 1, reqLevel = 35, count = 1, sellPrice = 300 }
      for k, v in pairs(fields) do potion[k] = v end
      return MakeSpace.Verdict.Judge(potion, { level = 48, playerClass = "WARRIOR", professionNames = {}, professionSkillLines = {} })
    end
    -- a lone lowball reading is not quoted, the scan is, but the addon still shows its own
    local lone = judge({ livePrice = 900, liveAge = 0, liveSteady = false })
    assert.is_truthy(lone.auctionNote and lone.auctionNote:find("auction about", 1, true))
    assert.is_true(lone.auctionNoteLive)
    assert.is_truthy(not judge({}).auctionNoteLive)
    MakeSpace.Data.AuctionPriceCeiling = saved
  end)
end)

describe("Live prices from Auctionator", function()
  local function boe(overrides)
    local item = { id = 42001, classID = 4, subClassID = 2, quality = 2, itemLevel = 20,
      reqLevel = 18, sellPrice = 300, count = 1, isBound = false, liveAge = 0,
      equippedInSlots = { { quality = 2, itemLevel = 25 } } }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local state = { level = 20, professionNames = {}, professionsKnown = true }

  local function withPrices(prices, fn)
    local saved, missing = MakeSpace.Data.AuctionPriceCeiling, MakeSpace.Data.AuctionPricesMissing
    MakeSpace.Data.AuctionPriceCeiling = prices
    fn()
    MakeSpace.Data.AuctionPriceCeiling, MakeSpace.Data.AuctionPricesMissing = saved, missing
  end

  it("makes green gear green when the live price is close to the vendor price, and says about", function()
    withPrices({}, function()
      local verdict, reason, _, _, rule = MakeSpace.Verdict.Evaluate(boe({ livePrice = 400 }), state)
      assert.are.equal("green", verdict)
      assert.are.equal("Vendor 3s, auction about 4s", reason)
      assert.are.equal("sell_at_vendor", rule)
    end)
  end)

  it("covers gear the scan has no price for", function()
    withPrices({}, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe(), state)))
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 350 }), state)))
    end)
  end)

  it("works without any scan for the player's market", function()
    withPrices(nil, function()
      MakeSpace.Data.AuctionPricesMissing = true
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe(), state)))
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 350 }), state)))
    end)
  end)

  it("gives no green when the live price is well above the vendor price", function()
    withPrices({}, function()
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 900 }), state)))
    end)
  end)

  it("judges blue gear on a live price, but never white or epic", function()
    withPrices({}, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe({ quality = 1, livePrice = 350 }), state)))
      local worn = { { quality = 4, itemLevel = 25 } }
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(boe({ quality = 3, livePrice = 350, equippedInSlots = worn }), state)))
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe({ quality = 4, livePrice = 350, equippedInSlots = worn }), state)))
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe({ quality = 3, equippedInSlots = worn }), state)))
    end)
  end)

  it("keeps the upgrade check and the Enchanting check for live prices", function()
    withPrices({}, function()
      local upgrade = boe({ quality = 3, livePrice = 350, equippedInSlots = { { quality = 2, itemLevel = 10 } } })
      assert.is_nil((MakeSpace.Verdict.Evaluate(upgrade, state)))
      local enchanter = { level = 20, professionNames = { Enchanting = true }, professionsKnown = true }
      local worn = { { quality = 4, itemLevel = 25 } }
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe({ quality = 3, livePrice = 350, equippedInSlots = worn }), enchanter)))
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 350, quality = 2 }), { level = 20, professionNames = {}, professionsKnown = true })))
    end)
  end)

  it("never greens a soulbound or protected item from a live price", function()
    withPrices({}, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe({ isBound = true, livePrice = 350 }), state)))
    end)
  end)

  it("with no scanned price a live price decides nothing for a versioned item", function()
    withPrices({}, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(boe({ bonusKey = "12744", livePrice = 350 }), state)))
    end)
  end)

  it("ignores a live price far below the scan, since it may be a lowball", function()
    withPrices({ [42001] = 2000 }, function()
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 350 }), state)))
      local facts = table.concat(MakeSpace.Verdict.SellAtVendorFacts(boe({ livePrice = 350 }), state), "\n")
      assert.is_truthy(facts:find("lowball", 1, true))
    end)
  end)

  it("accepts a price up to 3 days old when the scan is in the same range", function()
    withPrices({ [42001] = 400 }, function()
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 350, liveAge = 3 }), state)))
    end)
  end)

  it("trusts a live price far below the scan when the recent days agree on it", function()
    withPrices({ [42001] = 2000 }, function()
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 350 }), state)))
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 350, liveSteady = true }), state)))
      local facts = table.concat(MakeSpace.Verdict.SellAtVendorFacts(boe({ livePrice = 350, liveSteady = true }), state), "\n")
      assert.is_truthy(facts:find("steady over the last days", 1, true))
    end)
  end)

  it("falls back to the scan rules when the live price is ignored", function()
    withPrices({ [42001] = 900 }, function()
      -- 250 is below half of 900, so the scan (900, too much) decides: no green
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 250 }), state)))
    end)
    withPrices({ [42001] = 400 }, function()
      -- 250 is not below half of 400, so it is trusted
      local _, reason = MakeSpace.Verdict.Evaluate(boe({ livePrice = 250 }), state)
      assert.are.equal("Vendor 3s, auction about 2s 50c", reason)
    end)
  end)

  it("a live price above the scan can drop a green the scan allowed", function()
    withPrices({ [42001] = 400 }, function()
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(boe(), state)))
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(boe({ livePrice = 1500 }), state)))
    end)
  end)

  it("tells the live price from the scan in the tooltip note", function()
    local manual = { id = 16645, classID = 12, quality = 1, count = 1, sellPrice = 5, isBound = false,
      bindType = 0, questItemQuestIDs = { 7 }, allQuestObjectivesCompleted = true }
    withPrices({ [16645] = 800 }, function()
      local _, _, _, _, _, _, scanNote = MakeSpace.Verdict.Evaluate(manual, state)
      assert.are.equal("Vendor 5c, auction about 8s", scanNote)
      manual.livePrice = 800
      local _, _, _, _, _, _, liveNote = MakeSpace.Verdict.Evaluate(manual, state)
      assert.are.equal("Vendor 5c, auction about 8s", liveNote)
    end)
  end)
end)


describe("Weak bandages and outleveled scrolls", function()
  local function bandage(heal, overrides)
    local item = { id = 6450, classID = 0, subClassID = 7, quality = 1, healAmount = heal }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local function at(level, health, names)
    return { level = level, maxHealth = health, professionNames = names or {}, professionsKnown = true }
  end

  it("a bandage under 20% of your health is yellow", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(bandage(400), at(60, 4500))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Weak bandage, heals 9% of your health", reason)
  end)

  it("a bandage that heals enough is left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(bandage(2000), at(60, 4500))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(bandage(900), at(60, 4500))))
  end)

  it("flags just under the line", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(bandage(899), at(60, 4500))))
  end)

  it("without health or heal data a bandage with no level gets nothing", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(bandage(nil), at(60, 4500))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(bandage(400), at(60, nil))))
  end)

  it("a bandage with no heal data still follows its required level", function()
    local item = bandage(nil, { reqLevel = 5 })
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(item, at(40, 3000))))
  end)

  local function scroll(id, overrides)
    local item = { id = id, classID = 0, subClassID = 4, quality = 1 }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("a stat scroll made for a much lower level is yellow", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(scroll(2289, { reqLevel = 25 }), at(45, 3000))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Outleveled scroll (level 25, you are 45)", reason)
  end)

  it("not yet when the gap is under 10 levels with a better one in the bags, 15 without", function()
    local function judgedScroll(level, better)
      local item = scroll(2289, { reqLevel = 25, betterInBags = better })
      return (MakeSpace.Verdict.Evaluate(item, at(level, 3000)))
    end
    assert.is_nil(judgedScroll(34, true))
    assert.are.equal("yellow", judgedScroll(35, true))
    assert.is_nil(judgedScroll(39, false))
    assert.are.equal("yellow", judgedScroll(40, false))
  end)

  it("a scroll without a required level uses its item level", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(scroll(3013, { itemLevel = 10 }), at(40, 3000))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(3013, { itemLevel = 10 }), at(19, 3000))))
  end)

  it("an Enchanter keeps scrolls that are Enchanting reagents", function()
    local state = at(60, 4500, { Enchanting = true })
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(2289, { reqLevel = 25 }), state)))
  end)

  it("scrolls that are not stat scrolls are left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(scroll(211780, { reqLevel = 1 }), at(60, 4500))))
  end)
end)


describe("Outleveled consumables say when the auction pays well", function()
  local state = { level = 40, professionNames = {}, professionsKnown = true }
  local function food()
    return { id = 42001, classID = 0, subClassID = 5, quality = 1, reqLevel = 5, sellPrice = 10,
             count = 20, restoresHealthOrMana = true }
  end

  it("carries a price note when the auction is worth it", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [42001] = 900 }
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(food(), state)
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("yellow", verdict)
    assert.is_truthy(note and note:find("auction", 1, true))
  end)

  it("has no note when the auction pays next to nothing", function()
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = { [42001] = 12 }
    local verdict, _, _, _, _, _, note = MakeSpace.Verdict.Evaluate(food(), state)
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.are.equal("yellow", verdict)
    assert.is_nil(note)
  end)
end)


describe("Elixirs and flasks made for a much lower level", function()
  local state = { level = 50, professionNames = {}, professionsKnown = true }
  local function consumable(subClassID, reqLevel)
    return { id = 43001, classID = 0, subClassID = subClassID, quality = 1, reqLevel = reqLevel,
             givesStats = true }
  end

  it("an elixir 20 levels below you is yellow", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(consumable(2, 10), state)
    assert.are.equal("yellow", verdict)
    assert.are.equal("Outleveled elixir (level 10, you are 50)", reason)
  end)

  it("a flask is judged the same way", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(consumable(3, 20), state)))
  end)

  it("one closer to your level is left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable(2, 45), state)))
  end)

  it("an elixir with no required level is left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable(2, 0), state)))
  end)

  it("water breathing, speed and other utility effects work at any level", function()
    local utility = consumable(2, 8)
    utility.givesStats = false
    assert.is_nil((MakeSpace.Verdict.Evaluate(utility, state)))
  end)

  it("an elixir whose tooltip was not read is left alone", function()
    local unread = consumable(3, 10)
    unread.givesStats = nil
    assert.is_nil((MakeSpace.Verdict.Evaluate(unread, state)))
  end)

  it("an effect with its own level limit gets no level verdict", function()
    for _, subClassID in ipairs({ 1, 2, 3, 5 }) do
      local limited = consumable(subClassID, 5)
      limited.levelLimited = true
      limited.restoresHealthOrMana = true
      assert.is_nil((MakeSpace.Verdict.Evaluate(limited, state)))
    end
  end)
end)


describe("Weapons and ammo your class can never use", function()
  local function weapon(subClassID, overrides)
    local item = { id = 44001, classID = 2, subClassID = subClassID, quality = 1, isEquippable = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local function as(playerClass, level)
    return { playerClass = playerClass, level = level or 30, professionNames = {}, professionsKnown = true }
  end

  it("a white axe is green for a priest", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(weapon(0), as("PRIEST"))
    assert.are.equal("green", verdict)
    assert.are.equal("Priests can't use axes", reason)
  end)

  it("a rogue uses axes in Forever, so the same axe is left alone", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(weapon(0), as("ROGUE"))))
  end)

  it("a mage can use daggers and swords but not maces", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(weapon(15), as("MAGE"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(weapon(7), as("MAGE"))))
    assert.are.equal("Mages can't use maces", select(2, MakeSpace.Verdict.Evaluate(weapon(4), as("MAGE"))))
  end)

  it("two-handed types are judged on their own skill", function()
    assert.are.equal("Rogues can't use two-handed swords",
      select(2, MakeSpace.Verdict.Evaluate(weapon(8), as("ROGUE"))))
  end)

  it("greens and better are never called unusable", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(weapon(0, { quality = 2 }), as("PRIEST"))))
  end)

  it("an unknown weapon type or class gets no verdict", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(weapon(14), as("PRIEST"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(weapon(0), as("MONK"))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(weapon(0), { level = 30, professionNames = {}, professionsKnown = true })))
  end)

  local function ammo(subClassID)
    return { id = 44002, classID = 6, subClassID = subClassID, quality = 1 }
  end

  it("arrows are green for a class with no bow or crossbow", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(ammo(2), as("MAGE"))
    assert.are.equal("green", verdict)
    assert.are.equal("Mages can't use arrows", reason)
    assert.are.equal("Paladins can't use bullets", select(2, MakeSpace.Verdict.Evaluate(ammo(3), as("PALADIN"))))
  end)

  it("hunters, warriors and rogues keep their ammo", function()
    for _, class in ipairs({ "HUNTER", "WARRIOR", "ROGUE" }) do
      assert.is_nil((MakeSpace.Verdict.Evaluate(ammo(2), as(class))))
      assert.is_nil((MakeSpace.Verdict.Evaluate(ammo(3), as(class))))
    end
  end)
end)


describe("Quests do not hide a weak bandage", function()
  local function woolBandage(overrides)
    local item = { id = 3530, classID = 0, subClassID = 7, quality = 1, healAmount = 161,
                   questItemQuestIDs = { 8604, 8605 }, openQuestIDs = { 8604, 8605 }, onOpenQuest = false }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local state = { level = 33, maxHealth = 1500, faction = "Horde", professionNames = {}, professionsKnown = true }

  it("a quest you have not taken (war effort turn-ins) does not stop the hint", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(woolBandage(), state)
    assert.are.equal("yellow", verdict)
    assert.are.equal("Weak bandage, heals 11% of your health", reason)
  end)

  it("a quest you are on still holds it back", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(woolBandage({ onOpenQuest = true }), state)))
  end)

  it("an item that starts a quest is never hinted", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(woolBandage({ startsQuestID = 123 }), state)))
  end)
end)


describe("Banking a reagent when the next use is far ahead", function()
  -- The chain data is loaded for these tests only, so the others keep judging
  -- on direct uses alone.
  local function withChains(fn)
    local saved = MakeSpace.Data.ReagentChains
    dofile("data/reagent_chains.lua")
    local ok, err = pcall(fn)
    MakeSpace.Data.ReagentChains = saved
    if not ok then error(err, 0) end
  end

  local function linenCloth()
    return { id = 2589, classID = 7, subClassID = 5, quality = 1 }
  end
  -- Smithing reaches linen through Tailoring's bolts and Engineering's parts, so a
  -- smith needs both of those professions for that use to count.
  local function crafter(firstAid, blacksmithing)
    return {
      level = 40, professionsKnown = true,
      professionNames = { ["First Aid"] = true, Blacksmithing = true, Tailoring = true, Engineering = true },
      professionRanks = { ["First Aid"] = firstAid, Blacksmithing = blacksmithing, Tailoring = 150, Engineering = 250 },
      professionIdle = { ["First Aid"] = true, Blacksmithing = true, Tailoring = true, Engineering = true },
    }
  end

  it("is yellow to bank when every use is behind you except one far ahead", function()
    withChains(function()
      local verdict, reason = MakeSpace.Verdict.Evaluate(linenCloth(), crafter(150, 160))
      assert.are.equal("yellow", verdict)
      assert.are.equal("Needed later, from Blacksmithing 200", reason)
    end)
  end)

  it("stays silent once that use is close", function()
    withChains(function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(linenCloth(), crafter(150, 190))))
    end)
  end)

  it("stays silent while a use is still in reach", function()
    withChains(function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(linenCloth(), crafter(40, 160))))
    end)
  end)
end)

describe("Locked items", function()
  dofile("data/locked_items.lua")
  local lockbox = { id = 4632, classID = 0, hasLoot = true, isLocked = true, quality = 1, count = 1 }
  local function stateOf(canPick)
    return { level = 30, professionsKnown = true, professionNames = {}, professionRanks = {}, canPickLocks = canPick }
  end

  it("a lockbox says open it to someone who can pick it", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(lockbox, stateOf(true))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Open it, the contents may stack", reason)
  end)

  it("says nothing to a class that cannot pick it", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(lockbox, stateOf(false))))
    assert.is_nil((MakeSpace.Verdict.Evaluate(lockbox, { level = 30, professionsKnown = true, professionNames = {} })))
  end)

  it("a clam, which nobody needs a key for, still says open it", function()
    local clam = { id = 5523, classID = 0, hasLoot = true, quality = 1, count = 1 }
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(clam, stateOf(false))))
  end)

  it("the data lists the known lockboxes", function()
    assert.is_truthy(MakeSpace.Data.LockedItems[4632])
    assert.is_truthy(MakeSpace.Data.LockedItems[16883])
  end)
end)

describe("Recipes for a profession you do not have", function()
  local state = { level = 40, playerClass = "WARRIOR", professionNames = { Mining = true, Blacksmithing = true },
                  professionRanks = { Mining = 100, Blacksmithing = 100 }, professionsKnown = true }
  local function formula(overrides)
    local good = { id = 9501, classID = 9, subClassID = 8, quality = 2, count = 1, sellPrice = 30, isBound = false }
    for key, value in pairs(overrides or {}) do good[key] = value end
    return good
  end
  local function withPrices(prices, fn)
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = prices
    local ok, err = pcall(fn)
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.is_truthy(ok, err)
  end

  it("suggests the auction house with the price when it pays", function()
    withPrices({ [9501] = 5000 }, function()
      local verdict, reason, _, _, _, heading, note = MakeSpace.Verdict.Evaluate(formula(), state)
      assert.are.equal("yellow", verdict)
      assert.are.equal("You don't have this profession", reason)
      assert.is_nil(heading.detail)
      assert.are.equal("Vendor 30c, auction about 50s", note)
    end)
  end)

  it("stops suggesting it when the price says it is not worth the trip", function()
    withPrices({ [9501] = 600 }, function()
      -- 6s at auction for a 30c recipe is worth a trip, so the hint stays
      local _, reason = MakeSpace.Verdict.Evaluate(formula({ sellPrice = 900 }), state)
      assert.are.equal("You don't have this profession", reason)
    end)
  end)

  it("keeps the hint as it is without price data", function()
    withPrices(nil, function()
      local verdict, reason, _, _, _, heading = MakeSpace.Verdict.Evaluate(formula(), state)
      assert.are.equal("yellow", verdict)
      assert.are.equal("You don't have this profession", reason)
      assert.is_nil(heading.detail)
    end)
  end)

  it("is green when it is listed, cheap, and worth next to nothing", function()
    withPrices({ [9501] = 20 }, function()
      local verdict, reason = MakeSpace.Verdict.Evaluate(formula({ sellPrice = 10 }), state)
      assert.are.equal("green", verdict)
      assert.are.equal("Not your profession, worth very little", reason)
    end)
  end)

  it("a bank-it recipe is never turned green by a low price", function()
    withPrices({ [9501] = 20 }, function()
      local mining = { level = 40, playerClass = "WARRIOR", professionNames = { Enchanting = true, Mining = true },
                       professionRanks = { Enchanting = 10, Mining = 100 }, professionsKnown = true }
      local verdict = MakeSpace.Verdict.Evaluate(formula({ requiredSkill = 200, sellPrice = 10 }), mining)
      assert.are.equal("yellow", verdict)
    end)
  end)
end)

describe("A reagent for a skill far ahead that costs next to nothing to buy again", function()
  local function withChains(fn)
    local saved = { MakeSpace.Data.ReagentProfessions, MakeSpace.Data.ReagentChains, MakeSpace.Data.AuctionPriceCeiling }
    MakeSpace.Data.ReagentProfessions = { [8101] = { { "Blacksmithing", 1, 200, 250, 280 } } }
    MakeSpace.Data.ReagentChains = nil
    local ok, err = pcall(function() fn() end)
    MakeSpace.Data.ReagentProfessions, MakeSpace.Data.ReagentChains, MakeSpace.Data.AuctionPriceCeiling = saved[1], saved[2], saved[3]
    assert.is_truthy(ok, err)
  end
  local state = { level = 40, playerClass = "WARRIOR", professionNames = { Blacksmithing = true },
                  professionRanks = { Blacksmithing = 60 }, professionsKnown = true,
                  professionIdle = { Blacksmithing = true } }
  local function stack(overrides)
    local good = { id = 8101, classID = 7, subClassID = 7, quality = 1, sellPrice = 4, maxStack = 20, count = 10 }
    for key, value in pairs(overrides or {}) do good[key] = value end
    return good
  end

  it("is green and says why, for a listed stack worth a few copper", function()
    withChains(function()
      MakeSpace.Data.AuctionPriceCeiling = { [8101] = 6 }
      local judged = MakeSpace.Verdict.Judge(stack(), state)
      assert.are.equal("green", judged.verdict)
      assert.are.equal("Cheap to rebuy, used from Blacksmithing 200", judged.reason)
      assert.are.equal("distant_reagent", judged.rule)
      assert.is_true(judged.worthLittle)
    end)
  end)

  it("says it is needed later for a stack worth the slot", function()
    withChains(function()
      MakeSpace.Data.AuctionPriceCeiling = { [8101] = 90 }
      local verdict, reason = MakeSpace.Verdict.Evaluate(stack({ count = 20 }), state)
      assert.are.equal("yellow", verdict)
      assert.are.equal("Needed later, from Blacksmithing 200", reason)
    end)
  end)

  it("stays yellow with no price data: an unlisted item may be rare", function()
    withChains(function()
      MakeSpace.Data.AuctionPriceCeiling = nil
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(stack(), state)))
    end)
  end)

  it("stays yellow when the item is listed but missing from this price table", function()
    withChains(function()
      MakeSpace.Data.AuctionPriceCeiling = { [9999] = 6 }
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(stack(), state)))
    end)
  end)

  it("is never green with no vendor price, or once bound, but says nothing", function()
    withChains(function()
      MakeSpace.Data.AuctionPriceCeiling = { [8101] = 6 }
      assert.is_nil((MakeSpace.Verdict.Evaluate(stack({ sellPrice = 0 }), state)))
      assert.is_nil((MakeSpace.Verdict.Evaluate(stack({ isBound = true }), state)))
    end)
  end)

  it("stays yellow just above the line and turns green just under it", function()
    withChains(function()
      -- Level 40: the line is half the gray bar, 502c, and the ceiling is padded up.
      -- (A price under half of the vendor's would be a bait listing and judge nothing.)
      MakeSpace.Data.AuctionPriceCeiling = { [8101] = 38 }
      local line = MakeSpace.Verdict.WorthLittleLine(state)
      assert.are.equal(502, line)
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(stack({ sellPrice = 50, count = 10 }), state)))
      assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(stack({ sellPrice = 51, count = 10 }), state)))
    end)
  end)

  it("is never green while a quest wants it or it can be opened, but says nothing", function()
    withChains(function()
      MakeSpace.Data.AuctionPriceCeiling = { [8101] = 6 }
      local wanted = stack({ questItemQuestIDs = { 501 }, allQuestObjectivesCompleted = false })
      assert.is_nil((MakeSpace.Verdict.Evaluate(wanted, state)))
      -- Openable: the open-it hint speaks, never the cheap-to-rebuy green.
      local verdict, _, _, _, rule = MakeSpace.Verdict.Evaluate(stack({ hasLoot = true }), state)
      assert.are.equal("yellow", verdict)
      assert.are.equal("openable", rule)
    end)
  end)

  it("is not shown at all once the item is in the bank", function()
    local shown = MakeSpace.Verdict.ForBank({ verdict = "green", reason = "Cheap to rebuy, used from Mining 175",
                                            rule = "distant_reagent" })
    assert.is_nil(shown.verdict)
  end)
end)

describe("A completed quest item that no vendor buys", function()
  local function questItem(overrides)
    local item = { id = 17781, classID = 12, quality = 1, count = 1, sellPrice = 0, isBound = false,
                   questItemQuestIDs = { 7067 }, allQuestObjectivesCompleted = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end
  local state = { class = "Warrior", playerClass = "WARRIOR", level = 50, priceAgeDays = 4 }

  local function withPrices(prices, fn)
    local saved = MakeSpace.Data.AuctionPriceCeiling
    MakeSpace.Data.AuctionPriceCeiling = prices
    local ok, err = pcall(fn)
    MakeSpace.Data.AuctionPriceCeiling = saved
    assert.is_truthy(ok, err)
  end

  it("is green when the auction pays about a silver", function()
    withPrices({ [17781] = 100 }, function()
      local verdict, reason = MakeSpace.Verdict.Evaluate(questItem(), state)
      assert.are.equal("green", verdict)
      assert.is_truthy(reason:find("(completed)", 1, true), reason)
    end)
  end)

  it("is still held back when the auction pays real money", function()
    withPrices({ [17781] = 20000 }, function()
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem(), state)))
    end)
  end)

  it("is still held back with no price data at all", function()
    withPrices(nil, function()
      MakeSpace.Data.AuctionPricesMissing = true
      local verdict = MakeSpace.Verdict.Evaluate(questItem(), state)
      MakeSpace.Data.AuctionPricesMissing = nil
      assert.is_nil(verdict)
    end)
  end)

  it("keeps the auction check when a vendor buys it", function()
    withPrices({ [17781] = 300 }, function()
      assert.are.equal("green", (MakeSpace.Verdict.Evaluate(questItem(), state)))
      assert.is_nil((MakeSpace.Verdict.Evaluate(questItem({ sellPrice = 10 }), state)))
    end)
  end)
end)

describe("A hint that an item is needed later", function()
  it("is dropped while a quest in your log wants the item", function()
    MakeSpace.Data.ReagentProfessions = { [8101] = { { "Blacksmithing", 1, 200, 250, 280 } } }
    MakeSpace.Data.ReagentChains = nil
    local state = { level = 40, playerClass = "WARRIOR", professionNames = { Blacksmithing = true },
                    professionRanks = { Blacksmithing = 60 }, professionsKnown = true }
    local function reagent(onQuest)
      return { id = 8101, classID = 7, subClassID = 7, quality = 1, sellPrice = 400, maxStack = 20, count = 10,
               onOpenQuest = onQuest }
    end
    local verdict, reason = MakeSpace.Verdict.Evaluate(reagent(false), state)
    assert.are.equal("yellow", verdict)
    assert.is_truthy(reason:find("Needed later", 1, true))
    assert.is_nil((MakeSpace.Verdict.Evaluate(reagent(true), state)))
  end)
end)

describe("The worth-little line", function()
  it("is half the gray bar, and never under the old flat floor or 5c a level", function()
    local line = MakeSpace.Verdict.WorthLittleLine
    assert.are.equal(50, line({ level = 1 }))
    assert.are.equal(100, line({ level = 20 }))
    assert.are.equal(150, line({ level = 30 }))
    assert.are.equal(616, line({ level = 43 }))
    assert.are.equal(1262, line({ level = 60 }))
  end)
end)

describe("The bank and a green that says worth very little", function()
  it("drops it for a recipe or an outleveled reagent, like the other vendor hints", function()
    for _, rule in ipairs({ "recipe", "outleveled_reagent", "other_profession_reagent" }) do
      local shown = MakeSpace.Verdict.ForBank({ verdict = "green", reason = "Worth very little", rule = rule })
      assert.is_nil(shown.verdict)
    end
  end)

  it("keeps the yellow outleveled hint in the bank", function()
    local shown = MakeSpace.Verdict.ForBank({ verdict = "yellow", reason = "Outleveled", rule = "outleveled_reagent",
                                            heading = { title = "Outleveled reagent" } })
    assert.are.equal("yellow", shown.verdict)
  end)
end)

describe("Verdict.Judge", function()
  it("gives the same answer as Evaluate, by name", function()
    local item = { id = 1, name = "Rag", quality = 0, sellPrice = 5, classID = 15, subclassID = 0 }
    local state = { level = 20, class = "WARRIOR", professions = {} }
    local verdict, reason = MakeSpace.Verdict.Evaluate(item, state)
    local judged = MakeSpace.Verdict.Judge(item, state)
    assert.are.equal(verdict, judged.verdict)
    assert.are.equal(reason, judged.reason)
    assert.are.equal(MakeSpace.Verdict.Sellable(item, verdict), judged.sellable)
  end)
end)


describe("A use through a conversion only counts for the profession that makes it", function()
  local function withChains(fn)
    local saved = MakeSpace.Data.ReagentChains
    dofile("data/reagent_chains.lua")
    local ok, err = pcall(fn)
    MakeSpace.Data.ReagentChains = saved
    if not ok then error(err, 0) end
  end
  local function lightLeather()
    return { id = 2318, classID = 7, subClassID = 6, quality = 1 }
  end
  local function smith(professions)
    local names, ranks = {}, {}
    for _, name in ipairs(professions) do names[name], ranks[name] = true, 200 end
    return { level = 41, professionsKnown = true, professionNames = names, professionRanks = ranks }
  end

  it("is outleveled for a smith without Leatherworking, who cannot make Medium Leather", function()
    withChains(function()
      local verdict, reason = MakeSpace.Verdict.Evaluate(lightLeather(), smith({ "Blacksmithing", "Mining" }))
      assert.are.equal("yellow", verdict)
      assert.is_truthy(reason:find("Outleveled", 1, true))
      assert.is_truthy(reason:find("Blacksmithing", 1, true))
    end)
  end)

  it("stays quiet once the smith also has Leatherworking, which makes the leather smithing uses", function()
    withChains(function()
      local verdict = MakeSpace.Verdict.Evaluate(lightLeather(),
          smith({ "Blacksmithing", "Leatherworking" }))
      assert.is_nil(verdict)
    end)
  end)

  it("keeps counting every use when the professions are not known", function()
    withChains(function()
      local state = { level = 41, professionsKnown = false }
      assert.is_nil((MakeSpace.Verdict.Evaluate(lightLeather(), state)))
    end)
  end)
end)

describe("ReagentUseFacts, for /makespace why", function()
  local function withChains(fn)
    local saved = MakeSpace.Data.ReagentChains
    dofile("data/reagent_chains.lua")
    local ok, err = pcall(fn)
    MakeSpace.Data.ReagentChains = saved
    if not ok then error(err, 0) end
  end

  it("says which uses count, which are behind you and which need a profession you lack", function()
    withChains(function()
      local state = { professionNames = { Blacksmithing = true, Mining = true },
                      professionRanks = { Blacksmithing = 200, Mining = 200 } }
      local lines = MakeSpace.Verdict.ReagentUseFacts(2318, state)
      local text = table.concat(lines, "\n")
      assert.is_truthy(text:find("Blacksmithing 200: recipes 40 to 85, green at 105, behind you", 1, true))
      assert.is_truthy(text:find("not counted, you have no Leatherworking", 1, true))
    end)
  end)

  it("is empty for an item that is no reagent, or when the professions are not known", function()
    assert.are.equal(0, #MakeSpace.Verdict.ReagentUseFacts(1, { professionNames = {}, professionRanks = {} }))
    assert.are.equal(0, #MakeSpace.Verdict.ReagentUseFacts(2318, {}))
  end)
end)

describe("Special items that carry a placeholder level", function()
  local state = { class = "Warrior", race = "Orc", level = 41 }

  it("gives bound gear with item level 1 and no required level no verdict (Argent Dawn Commission)", function()
    local item = { id = 12846, classID = 4, subClassID = 0, quality = 1, isBound = true,
                   isEquippable = true, reqLevel = 0, itemLevel = 1 }
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("still judges real low-level gear", function()
    local item = { id = 44002, classID = 4, subClassID = 2, quality = 1, isBound = true,
                   isEquippable = true, reqLevel = 5, itemLevel = 5 }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("does not compare a white ring, neck or trinket to what you wear", function()
    local item = { id = 44003, classID = 4, subClassID = 0, quality = 1, isEquippable = true,
                   itemLevel = 12, reqLevel = 0, isBound = false,
                   equippedInSlots = { { quality = 2, itemLevel = 20 } } }
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("does not compare white armor with an effect to what you wear", function()
    local item = { id = 44004, classID = 4, subClassID = 2, quality = 1, isEquippable = true,
                   itemLevel = 12, reqLevel = 5, isBound = false, hasEffect = true,
                   equippedInSlots = { { quality = 2, itemLevel = 20 } } }
    assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
  end)

  it("protects the Forever fruit pulps no recipe in the data uses", function()
    for _, id in ipairs({ 247815, 249802, 249803 }) do
      local item = { id = id, classID = 7, subClassID = 8, quality = 1, count = 5, sellPrice = 0 }
      assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
    end
  end)
end)


describe("Naming the best potion or bandage", function()
  local saved
  local function evaluate(item, state)
    local verdict, _, _, _, _, heading = MakeSpace.Verdict.Evaluate(item, state)
    return verdict, heading
  end
  local function potion(id, reqLevel)
    return { id = id, classID = 0, subClassID = 1, quality = 1, reqLevel = reqLevel, restoresHealthOrMana = true }
  end
  local function at(level, extra)
    local state = { level = level, maxHealth = 3000, playerClass = "WARRIOR", professionNames = {}, professionsKnown = true }
    for key, value in pairs(extra or {}) do state[key] = value end
    return state
  end

  it("loads its tiers", function()
    saved = MakeSpace.Data.ConsumableTiers
    dofile("data/consumable_tiers.lua")
    assert.is_truthy(MakeSpace.Data.ConsumableTiers)
  end)

  it("names the best healing potion you can use, with its level", function()
    -- Greater (21) at 48: the Superior (35) and the Major (45) are usable, so it is third best
    local verdict, heading = evaluate(potion(1710, 21), at(48))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Outleveled potion", heading.title)
    assert.are.equal("Best for you: Major Healing Potion (level 45)", heading.detail)
  end)

  it("names a lower tier while the top one is out of reach", function()
    -- Minor Healing Potion (1) at 20: the Healing Potion (12) is the best you can use
    local _, heading = evaluate(potion(118, 1), at(20))
    assert.are.equal("Best for you: Healing Potion (level 12)", heading.detail)
  end)

  it("is silent when the potion is the best you can use", function()
    assert.is_nil((evaluate(potion(13446, 45), at(70))))
    -- Greater Healing Potion (21) at 34: the Superior needs 35, so this is the best you have
    assert.is_nil((evaluate(potion(1710, 21), at(34))))
    -- and the one below the best is silent too, until a third tier opens
    assert.is_nil((evaluate(potion(1710, 21), at(35))))
    assert.is_nil((evaluate(potion(1710, 21), at(44))))
    local verdict, heading = evaluate(potion(1710, 21), at(45))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Best for you: Major Healing Potion (level 45)", heading.detail)
  end)

  it("says which potion is best on the one below it, with no dot", function()
    local result = MakeSpace.Verdict.Judge(potion(1710, 21), at(36))
    assert.is_nil(result.verdict)
    assert.are.equal("Best: Superior Healing Potion (level 35)", result.infoNote)
    -- the best one has nothing to say, and a third-best has a dot instead
    assert.is_nil(MakeSpace.Verdict.Judge(potion(3928, 35), at(36)).infoNote)
    local third = MakeSpace.Verdict.Judge(potion(929, 12), at(36))
    assert.are.equal("yellow", third.verdict)
    assert.is_nil(third.infoNote)
  end)

  it("keeps the line off a potion that is not outleveled yet", function()
    -- Healing Potion (12) at 21 is second best, but the cut-off is level 11
    local result = MakeSpace.Verdict.Judge(potion(929, 12), at(21))
    assert.is_nil(result.infoNote)
  end)

  it("is silent for the best mana potion you can use", function()
    local mana = potion(6149, 31)
    mana.restoresManaOnly = true
    assert.is_nil((evaluate(mana, at(40, { playerClass = "MAGE" }))))
  end)

  it("says nothing for a potion the tier data does not list", function()
    local _, heading = evaluate(potion(99999, 5), at(40))
    assert.are.equal("Outleveled potion", heading.title)
    assert.is_nil(heading.detail)
  end)

  it("never suggests a mana potion to a class with no mana", function()
    local mana = potion(3385, 14)
    mana.restoresManaOnly = true
    local verdict, heading = evaluate(mana, at(50))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Useless to Warriors", heading.title)
    -- and a caster gets the mana line
    local _, casterHeading = evaluate(mana, at(50, { playerClass = "MAGE" }))
    assert.are.equal("Best for you: Major Mana Potion (level 49)", casterHeading.detail)
  end)

  local function bandage(id, heal)
    return { id = id, classID = 0, subClassID = 7, quality = 1, healAmount = heal }
  end
  local HEAVY_LINEN, HEAVY_WOOL, SILK, HEAVY_SILK = 2581, 3531, 6450, 6451

  it("names the best bandage you have learned to make", function()
    local verdict, heading = evaluate(bandage(HEAVY_LINEN, 114), at(40, { maxHealth = 2000, bestBandageID = SILK }))
    assert.are.equal("yellow", verdict)
    assert.are.equal("Weak bandage", heading.title)
    assert.are.equal("Heals 6%, best for you: Silk Bandage", heading.detail)
  end)

  it("gives no suggestion without First Aid, or when this is already the best you make", function()
    local _, none = evaluate(bandage(HEAVY_LINEN, 114), at(40, { maxHealth = 2000 }))
    assert.are.equal("Weak bandage", none.title)
    assert.are.equal("Heals 6% of your health", none.detail)
    local _, best = evaluate(bandage(HEAVY_WOOL, 301), at(40, { maxHealth = 2000, bestBandageID = HEAVY_WOOL }))
    assert.are.equal("Weak bandage", best.title)
    assert.are.equal("Heals 15% of your health", best.detail)
    -- a weaker one than what you make is not "best" for you either
    local _, weaker = evaluate(bandage(HEAVY_SILK, 640), at(50, { maxHealth = 4000, bestBandageID = HEAVY_WOOL }))
    assert.are.equal("Weak bandage", weaker.title)
    assert.are.equal("Heals 16% of your health", weaker.detail)
  end)

  it("puts the tiers back", function()
    MakeSpace.Data.ConsumableTiers = saved
    assert.are.equal(saved, MakeSpace.Data.ConsumableTiers)
  end)
end)


describe("A recipe you already know", function()
  local state = { class = "Warrior", race = "Human", level = 55,
                  professionsKnown = true, professionNames = { Alchemy = true }, professionRanks = { Alchemy = 200 } }
  local function recipe(extra)
    local item = { id = 33900, classID = 9, subClassID = 6, quality = 1, recipeKnown = true }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
  end

  it("is green when it is soulbound: nobody can use or sell it", function()
    local verdict, reason = MakeSpace.Verdict.Evaluate(recipe({ isBound = true }), state)
    assert.are.equal("green", verdict)
    assert.are.equal("Recipe already learned", reason)
  end)

  it("is a hint to auction when it can still be traded", function()
    local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(recipe({ isBound = false }), state)
    assert.are.equal("yellow", verdict)
    assert.are.equal("recipe", rule)
    assert.are.equal("Consider auctioning", heading.title)
    assert.is_truthy(heading.hintsAuction)
    assert.is_truthy(reason:find("learned"))
  end)

  it("is judged as before when you do not know it", function()
    local item = recipe({ isBound = true, recipeKnown = false })
    assert.is_nil(MakeSpace.Verdict.Evaluate(item, state))
  end)

  it("is green even for a profession you no longer have a use for", function()
    local noProfession = { class = "Warrior", race = "Human", level = 55,
                           professionsKnown = true, professionNames = {}, professionRanks = {} }
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(recipe({ isBound = true }), noProfession)))
  end)
end)


describe("Items that are only read", function()
  local state = { class = "Warrior", race = "Human", level = 55 }
  local function withReadOnly(entries, run)
    local saved = MakeSpace.Data.ReadOnlyItems
    MakeSpace.Data.ReadOnlyItems = entries
    local ok, err = pcall(run)
    MakeSpace.Data.ReadOnlyItems = saved
    assert.is_true(ok)
    return err
  end

  it("is green with the reason from the data, even for a quest-class item", function()
    withReadOnly({ [11482] = "Reference only, pylons work without it" }, function()
      local item = { id = 11482, classID = 12, subClassID = 0, quality = 1, isBound = true }
      local verdict, reason, _, _, rule = MakeSpace.Verdict.Evaluate(item, state)
      assert.are.equal("green", verdict)
      assert.are.equal("Reference only, pylons work without it", reason)
      assert.are.equal("read_only", rule)
    end)
  end)

  it("stays silent while a quest still asks for the item", function()
    withReadOnly({ [11482] = "Reference only" }, function()
      MakeSpace.Data.QuestInfo = MakeSpace.Data.QuestInfo or {}
      local item = { id = 11482, classID = 12, subClassID = 0, quality = 1,
                     questItemQuestIDs = { 4284 }, allQuestObjectivesCompleted = false }
      assert.is_truthy(MakeSpace.Verdict.Evaluate(item, state) ~= "green")
    end)
  end)

  it("leaves every other item alone", function()
    withReadOnly({ [11482] = "Reference only" }, function()
      local item = { id = 11483, classID = 12, subClassID = 0, quality = 1 }
      assert.is_nil((MakeSpace.Verdict.Evaluate(item, state)))
    end)
  end)
end)

describe("Quest items that have a Use effect", function()
  local state = { class = "Warrior", race = "Orc", level = 60, faction = "Horde",
                  professionNames = {}, professionsKnown = true }
  local function questItem(overrides)
    local item = { id = 9810, classID = 12, quality = 1, isBound = true, bindType = 4,
                   questItemQuestIDs = { 6570 }, openQuestIDs = {}, onOpenQuest = false,
                   allQuestObjectivesCompleted = true }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("a finished quest item without a Use effect is still green", function()
    local verdict, _, _, _, rule = MakeSpace.Verdict.Evaluate(questItem(), state)
    assert.are.equal("green", verdict)
    assert.are.equal("quest_objective_done", rule)
  end)

  it("a finished quest item with a Use effect gets no verdict", function()
    -- Extra-Dimensional Ghost Revealer, Lord Valthalak's Amulet: the quests are
    -- done but the item still does something, so silence is the only safe answer.
    assert.is_nil((MakeSpace.Verdict.Evaluate(questItem({ hasEffect = true }), state)))
  end)

  it("a Use effect also silences an item that several quests asked for", function()
    local many = questItem({ hasEffect = true, questItemQuestIDs = { 8951, 8952, 9015 } })
    assert.is_nil((MakeSpace.Verdict.Evaluate(many, state)))
    local plain = questItem({ questItemQuestIDs = { 8951, 8952, 9015 } })
    assert.are.equal("green", (MakeSpace.Verdict.Evaluate(plain, state)))
  end)

  it("a wearable quest item with a Use effect gets no level-gap green either", function()
    -- Amulet of Draconic Subversion: soulbound, an amulet, item level 1.
    local amulet = questItem({ hasEffect = true, isEquippable = true, equipSlot = "INVTYPE_NECK",
                               reqLevel = 0, itemLevel = 1 })
    assert.is_nil((MakeSpace.Verdict.Evaluate(amulet, state)))
  end)
end)

describe("A quest starter whose quest is done", function()
  local state = { class = "Warrior", race = "Human", level = 35, faction = "Alliance",
                  professionNames = {}, professionsKnown = true }
  -- Titan Relic: it starts Lost Relic Carry and that quest also lists it, but a
  -- later quest wants it too. Finishing the one we know of proves nothing.
  local function relic(overrides)
    local item = { id = 270865, classID = 12, quality = 1, isBound = true, bindType = 4,
                   startsQuestID = 95810, startsQuestCompleted = true, startsQuestName = "Lost Relic Carry",
                   questItemQuestIDs = { 95810 }, allQuestObjectivesCompleted = true,
                   openQuestIDs = {}, onOpenQuest = false }
    for key, value in pairs(overrides or {}) do item[key] = value end
    return item
  end

  it("is a yellow hint, not a green, because a later quest may still want it", function()
    local verdict, reason, _, _, rule, heading = MakeSpace.Verdict.Evaluate(relic(), state)
    assert.are.equal("yellow", verdict)
    assert.are.equal("quest_starter_done", rule)
    assert.are.equal("Its quest is done, but a later quest may still want it", reason)
    assert.are.equal("Later quests may want it", heading.title)
    assert.is_truthy(heading.detail:find("(completed)", 1, true))
  end)

  it("stays green when the quest only hands the item out and nothing ever asks for it", function()
    local note = relic({ questProvided = true, questItemQuestIDs = nil, allQuestObjectivesCompleted = nil })
    local verdict, _, _, _, rule = MakeSpace.Verdict.Evaluate(note, state)
    assert.are.equal("green", verdict)
    assert.are.equal("quest_starter_done", rule)
  end)

  it("stays silent while the quest is not done", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(relic({ startsQuestCompleted = false,
      allQuestObjectivesCompleted = false, openQuestIDs = { 95810 } }), state)))
  end)
end)

describe("Food and potions at the top of the game", function()
  local function consumable(subClassID, reqLevel)
    return { id = 13724, classID = 0, subClassID = subClassID, quality = 1, reqLevel = reqLevel,
             itemLevel = 55, count = 20, restoresHealthOrMana = true, givesBuff = false }
  end
  local function at(level)
    return { level = level, faction = "Horde", professionNames = {}, professionsKnown = true }
  end

  it("a level 45 food is not outleveled at 60: the best food still needs 45", function()
    -- Enriched Manna Biscuit
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable(5, 45), at(60))))
  end)

  it("a level 45 potion is not outleveled at 60 either", function()
    assert.is_nil((MakeSpace.Verdict.Evaluate(consumable(1, 45), at(60))))
  end)

  it("a level 44 food is the first one flagged at 60", function()
    local verdict, _, _, _, rule = MakeSpace.Verdict.Evaluate(consumable(5, 44), at(60))
    assert.are.equal("yellow", verdict)
    assert.are.equal("outleveled_consumable", rule)
  end)

  it("the line moves up only after 60: level 45 is flagged at 61", function()
    assert.are.equal("yellow", (MakeSpace.Verdict.Evaluate(consumable(5, 45), at(61))))
  end)
end)

describe("With green for stacks worth very little turned off", function()
  local function withData(fn)
    local saved = { MakeSpace.Data.ReagentProfessions, MakeSpace.Data.ReagentChains, MakeSpace.Data.AuctionPriceCeiling }
    local ok, err = pcall(function() fn() end)
    MakeSpace.Data.ReagentProfessions, MakeSpace.Data.ReagentChains, MakeSpace.Data.AuctionPriceCeiling = saved[1], saved[2], saved[3]
    assert.is_truthy(ok, err)
  end

  -- A reagent for a skill far ahead (the cheap-to-rebuy path): green, or silent.
  local function distant(cheapIsSafe)
    return { level = 40, playerClass = "WARRIOR", professionNames = { Blacksmithing = true },
             professionRanks = { Blacksmithing = 60 }, professionsKnown = true,
             professionIdle = { Blacksmithing = true }, cheapIsSafe = cheapIsSafe }
  end
  local ORE = { id = 8101, classID = 7, subClassID = 7, quality = 1, sellPrice = 4, maxStack = 20, count = 10 }

  it("the default stays green, and an unset state counts as on", function()
    withData(function()
      MakeSpace.Data.ReagentProfessions = { [8101] = { { "Blacksmithing", 1, 200, 250, 280 } } }
      MakeSpace.Data.ReagentChains = nil
      MakeSpace.Data.AuctionPriceCeiling = { [8101] = 6 }
      assert.are.equal("green", MakeSpace.Verdict.Judge(ORE, distant(nil)).verdict)
      assert.are.equal("green", MakeSpace.Verdict.Judge(ORE, distant(true)).verdict)
    end)
  end)

  it("a cheap reagent for a skill far ahead gets no dot at all", function()
    withData(function()
      MakeSpace.Data.ReagentProfessions = { [8101] = { { "Blacksmithing", 1, 200, 250, 280 } } }
      MakeSpace.Data.ReagentChains = nil
      MakeSpace.Data.AuctionPriceCeiling = { [8101] = 6 }
      local judged = MakeSpace.Verdict.Judge(ORE, distant(false))
      assert.is_nil(judged.verdict)
      assert.is_nil(judged.worthLittle)
    end)
  end)

  -- An outleveled reagent (the worth-little hint path): yellow with its price, not green.
  local function outleveled(cheapIsSafe)
    return { level = 60, professionNames = { Tailoring = true }, professionRanks = { Tailoring = 250 },
             professionSkillLines = {}, professionsKnown = true, cheapIsSafe = cheapIsSafe }
  end
  local CHEAP_LINEN = { id = 2589, classID = 7, subClassID = 5, quality = 1, sellPrice = 1, count = 2 }

  it("an outleveled reagent worth next to nothing goes back to its yellow hint", function()
    withData(function()
      MakeSpace.Data.ReagentProfessions = { [2589] = { { "Tailoring", 10, 1, 125 } } }
      MakeSpace.Data.ReagentChains = {}
      MakeSpace.Data.AuctionPriceCeiling = { [2589] = 3 }
      assert.are.equal("green", MakeSpace.Verdict.Judge(CHEAP_LINEN, outleveled(true)).verdict)
      local judged = MakeSpace.Verdict.Judge(CHEAP_LINEN, outleveled(false))
      assert.are.equal("yellow", judged.verdict)
      assert.is_nil(judged.worthLittle)
    end)
  end)

  it("never turns a yellow or silent item green, whatever the setting", function()
    withData(function()
      MakeSpace.Data.ReagentProfessions = { [8101] = { { "Blacksmithing", 1, 200, 250, 280 } } }
      MakeSpace.Data.ReagentChains = nil
      MakeSpace.Data.AuctionPriceCeiling = nil
      -- no price known: silent with the setting on, and still silent with it off
      assert.is_true(MakeSpace.Verdict.Judge(ORE, distant(true)).verdict ~= "green")
      assert.is_true(MakeSpace.Verdict.Judge(ORE, distant(false)).verdict ~= "green")
    end)
  end)
end)
