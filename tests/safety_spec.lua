-- MakeSpace: safety unit tests

dofile("src/bags.lua")
dofile("src/safety.lua")

describe("Safety.Protections", function()
  MakeSpace.Data = {
    ReagentProfessions = { [2449] = { { "Alchemy", 9, 20, 175 } } },
    VendorReagents = { [3371] = {} },
    ClassReagents = { [17020] = { classes = { MAGE = true } } },
  }

  it("protects items on the hand-kept known-use list", function()
    MakeSpace.Data.ProtectedItems = { [268415] = "Herb seed" }
    assert.are.equal("known_use", MakeSpace.Safety.Protections({ id = 268415, classID = 7 })[1])
    MakeSpace.Data.ProtectedItems = nil
  end)

  it("protects gear that is part of an equipment set", function()
    assert.are.equal("equipment_set",
      MakeSpace.Safety.Protections({ id = 990320, classID = 4, inEquipmentSet = true })[1])
    assert.are.equal(0, #MakeSpace.Safety.Protections({ id = 990320, classID = 4, inEquipmentSet = false }))
  end)

  it("lists nothing for an ordinary item", function()
    assert.are.equal(0, #MakeSpace.Safety.Protections({ id = 990300, classID = 15 }))
  end)

  it("protects an item that is not gear but has a Use effect", function()
    assert.are.equal("use_effect",
      MakeSpace.Safety.Protections({ id = 990311, classID = 15, canBeUsed = true })[1])
    assert.are.equal(0, #MakeSpace.Safety.Protections({ id = 990311, classID = 15, canBeUsed = false }))
  end)

  it("leaves a quest item with an effect to the quest rules", function()
    local names = MakeSpace.Safety.Protections({ id = 990313, classID = 12, hasEffect = true })
    assert.are.equal(1, #names)
    assert.are.equal("quest_item", names[1])
  end)

  it("leaves gear with an effect to the rules that judge gear", function()
    assert.are.equal(0, #MakeSpace.Safety.Protections(
      { id = 990312, classID = 4, isEquippable = true, hasEffect = true }))
  end)

  it("protects recipe reagents, vendor reagents and spell reagents", function()
    assert.are.equal("recipe_reagent", MakeSpace.Safety.Protections({ id = 2449, classID = 7 })[1])
    assert.are.equal("vendor_reagent", MakeSpace.Safety.Protections({ id = 3371, classID = 7 })[1])
    assert.are.equal("spell_reagent", MakeSpace.Safety.Protections({ id = 17020, classID = 7 })[1])
  end)

  it("protects anything you right-click to open", function()
    assert.are.equal("openable", MakeSpace.Safety.Protections({ id = 990310, classID = 7, hasLoot = true })[1])
    assert.are.equal(0, #MakeSpace.Safety.Protections({ id = 990310, classID = 7, hasLoot = false }))
  end)

  it("protects the hearthstone, tools, containers and recipes", function()
    assert.are.equal("essential_item", MakeSpace.Safety.Protections({ id = 6948, classID = 15 })[1])
    assert.are.equal("essential_item", MakeSpace.Safety.Protections({ id = 2901, classID = 2 })[1])
    assert.are.equal("essential_item", MakeSpace.Safety.Protections({ id = 990301, classID = 1 })[1])
    assert.are.equal("essential_item", MakeSpace.Safety.Protections({ id = 990302, classID = 9 })[1])
  end)

  it("protects quest items until their quests are done", function()
    local open = { id = 990303, classID = 12, questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = false }
    local names = MakeSpace.Safety.Protections(open)
    assert.are.equal("quest_item", names[1])
    assert.are.equal("open_quest_item", names[2])

    local done = { id = 990303, classID = 12, questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = true }
    assert.are.equal(1, #MakeSpace.Safety.Protections(done)) -- only quest_item, which quest rules override
  end)

  it("protects an ordinary item that a quest also uses, even once the quest is done", function()
    local tools = { id = 990305, classID = 15, questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = true }
    assert.are.equal("dual_use", MakeSpace.Safety.Blocker(tools, { quest_item = true }))
    local real = { id = 990306, classID = 12, questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = true }
    assert.is_nil(MakeSpace.Safety.Blocker(real, { quest_item = true }))
  end)

  it("always protects Thieves' Tools", function()
    assert.are.equal("essential_item", MakeSpace.Safety.Protections({ id = 5060, classID = 15 })[1])
  end)

  it("protects an item that starts a quest still open", function()
    local starter = { id = 990304, classID = 12, startsQuestID = 5, startsQuestCompleted = false }
    local names = {}
    for _, name in ipairs(MakeSpace.Safety.Protections(starter)) do names[name] = true end
    assert.is_truthy(names.open_quest_starter)
  end)

  -- Some quest items are in no table at all: the gray ones the guides tell you to hold
  -- (Memories of Valor) are class 15 with no quest data. The game knows they are quest
  -- items, so its flag is the hold, for exactly the items nothing else covers.
  local function names(item)
    local found = {}
    for _, name in ipairs(MakeSpace.Safety.Protections(item)) do found[name] = true end
    return found
  end

  it("protects an item the game flags as a quest item when no quest data knows it", function()
    assert.is_truthy(names({ id = 281149, classID = 15, gameQuestItem = true }).game_quest_item)
    assert.is_nil(names({ id = 281149, classID = 15, gameQuestItem = false }).game_quest_item)
    assert.is_nil(names({ id = 281149, classID = 15 }).game_quest_item)
  end)

  it("leaves a flagged item to the quest rules when the quest data does know it", function()
    local done = { id = 990307, classID = 12, gameQuestItem = true,
      questItemQuestIDs = { 1 }, allQuestObjectivesCompleted = true }
    assert.is_nil(names(done).game_quest_item)
  end)

  it("leaves a flagged quest starter to the starter rules", function()
    local starter = { id = 990308, classID = 12, gameQuestItem = true,
      startsQuestID = 5, startsQuestCompleted = true }
    assert.is_nil(names(starter).game_quest_item)
  end)

  it("leaves a flagged item that only the other faction's quests use to its own rule", function()
    local other = { id = 990309, classID = 15, gameQuestItem = true, otherFactionQuestsOnly = true }
    assert.is_nil(names(other).game_quest_item)
  end)
end)

describe("Safety.Blocker", function()
  it("returns the first protection the rule may not override", function()
    local item = { id = 2449, classID = 7 }
    assert.are.equal("recipe_reagent", MakeSpace.Safety.Blocker(item, nil))
    assert.are.equal("recipe_reagent", MakeSpace.Safety.Blocker(item, { quest_item = true }))
  end)

  it("lets a rule override exactly the protections it names", function()
    local item = { id = 2449, classID = 7 }
    assert.is_nil(MakeSpace.Safety.Blocker(item, { recipe_reagent = true }))
  end)
end)
