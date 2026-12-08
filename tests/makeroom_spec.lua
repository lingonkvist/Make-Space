-- MakeSpace: make room for loot unit tests

dofile("src/bags.lua")
dofile("src/safety.lua")
dofile("src/notes.lua")
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/verdict.lua")
dofile("src/bank.lua")
dofile("src/makeroom.lua")

local function junk(key, bag, slot, value)
  return { key = key, bag = bag, slot = slot, value = value }
end

describe("MakeRoom.Plan", function()
  it("does nothing when everything fits", function()
    local plan = MakeSpace.MakeRoom.Plan({ { slot = 1, value = 10 } }, {}, 2)
    assert.is_false(plan.active)
    assert.are.equal(0, #plan.deletes)
  end)

  it("takes loot that beats the cheapest junk and deletes that junk", function()
    local plan = MakeSpace.MakeRoom.Plan(
      { { slot = 1, value = 500 } },
      { junk("0:3", 0, 3, 40), junk("0:1", 0, 1, 10) },
      0)
    assert.is_true(plan.active)
    assert.is_truthy(plan.take[1])
    assert.are.equal("0:1", plan.deletes[1].key)
  end)

  it("leaves loot that is not worth more than the junk", function()
    local plan = MakeSpace.MakeRoom.Plan(
      { { slot = 1, value = 5 } },
      { junk("0:1", 0, 1, 10) }, 0)
    assert.is_nil(plan.take[1])
    assert.are.equal(0, #plan.deletes)
  end)

  it("ranks best loot against cheapest junk and stops at the first loss", function()
    local plan = MakeSpace.MakeRoom.Plan(
      { { slot = 1, value = 100 }, { slot = 2, value = 60 }, { slot = 3, value = 20 } },
      { junk("a", 0, 1, 10), junk("b", 0, 2, 50), junk("c", 0, 3, 55) }, 0)
    assert.is_truthy(plan.take[1])
    assert.is_truthy(plan.take[2])
    assert.is_nil(plan.take[3])
    assert.are.equal("a", plan.deletes[1].key)
    assert.are.equal("b", plan.deletes[2].key)
  end)

  it("uses free slots before deleting anything", function()
    local plan = MakeSpace.MakeRoom.Plan(
      { { slot = 1, value = 100 }, { slot = 2, value = 90 } },
      { junk("a", 0, 1, 10) }, 1)
    assert.is_truthy(plan.take[1])
    assert.is_truthy(plan.take[2])
    assert.are.equal(1, #plan.deletes)
  end)

  it("always takes priority loot, even when it has no value", function()
    local plan = MakeSpace.MakeRoom.Plan(
      { { slot = 1, value = 0, priority = true } },
      { junk("a", 0, 1, 10) }, 0)
    assert.is_truthy(plan.take[1])
    assert.are.equal("a", plan.deletes[1].key)
  end)

  it("lets loot that joins an existing stack skip the queue for a slot", function()
    local plan = MakeSpace.MakeRoom.Plan(
      { { slot = 1, value = 5, stacks = true }, { slot = 2, value = 900 } },
      { junk("0:1", 0, 1, 10) }, 1)
    assert.are.equal(false, plan.active) -- one free slot is enough for the other piece
    local full = MakeSpace.MakeRoom.Plan(
      { { slot = 1, value = 5, stacks = true }, { slot = 2, value = 900 } },
      { junk("0:1", 0, 1, 10) }, 0)
    assert.is_true(full.active)
    assert.is_truthy(full.take[1])  -- the stacking piece is always fine to take
    assert.is_truthy(full.take[2])
    assert.are.equal(1, #full.deletes)
  end)

  it("takes nothing when there is no junk to delete", function()
    local plan = MakeSpace.MakeRoom.Plan({ { slot = 1, value = 999 } }, {}, 0)
    assert.is_nil(plan.take[1])
  end)
end)

describe("MakeRoom.IsJunkCandidate", function()
  MakeSpace.Data = { ReagentProfessions = {}, VendorReagents = {}, QuestItems = {} }
  local function item(overrides)
    local base = { id = 990001, quality = 0, classID = 15, subClassID = 0, count = 1, sellPrice = 10 }
    for k, v in pairs(overrides or {}) do base[k] = v end
    return base
  end

  it("offers a green you set yourself, whatever the item is, if it sells", function()
    assert.is_true(MakeSpace.MakeRoom.IsJunkCandidate(item({ quality = 3, classID = 0, isMarkedGreen = true })))
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ quality = 3, isMarkedGreen = true, sellPrice = 0 })))
  end)

  it("never offers an item that has a Use effect, gray or not", function()
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ canBeUsed = true })))
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ quality = 1, canBeUsed = true })))
  end)

  it("never offers an item you kept or flagged, even with a green mark in the data", function()
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ isKept = true, isMarkedGreen = true })))
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ isFlagged = true })))
  end)

  it("accepts grays and plain whites that sell", function()
    assert.is_true(MakeSpace.MakeRoom.IsJunkCandidate(item()))
    assert.is_true(MakeSpace.MakeRoom.IsJunkCandidate(item({ quality = 1 })))
  end)

  it("offers a white only when the game files it as Junk", function()
    assert.are.equal(false, MakeSpace.MakeRoom.IsJunkCandidate(item({ quality = 1, subClassID = 2 }))) -- a companion
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ quality = 1, classID = 11 })))
  end)

  it("rejects items that cannot be sold", function()
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ sellPrice = 0 })))
  end)

  it("rejects consumables, trade goods, recipes, reagents and quest items", function()
    for _, class in ipairs({ 0, 5, 7, 9, 12 }) do
      assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ classID = class })))
    end
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ questItemQuestIDs = { 1 } })))
  end)

  it("rejects the hearthstone and profession tools", function()
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ id = 6948 })))
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ id = 2901 })))
  end)

  it("rejects items the player marked", function()
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ isKept = true })))
  end)

  it("offers white gear only when it is already called safe", function()
    local gear = item({ quality = 1, classID = 4, isEquippable = true })
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(gear))
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(gear, { verdict = "yellow" }))
    assert.is_true(MakeSpace.MakeRoom.IsJunkCandidate(gear, { verdict = "green" }))
  end)

  it("rejects greens and better", function()
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(item({ quality = 2 })))
  end)

  -- Same rule as the gray's dot: below level 10 gray gear in a slot you wear nothing in
  -- may still be worn, so it is not offered for deletion either.
  it("keeps gray gear for a bare slot below level 10, and offers it from level 10", function()
    local bare = { { quality = 0, itemLevel = 0 } }
    local gear = item({ classID = 4, isEquippable = true, equippedInSlots = bare })
    assert.is_false(MakeSpace.MakeRoom.IsJunkCandidate(gear, nil, 5))
    assert.is_true(MakeSpace.MakeRoom.IsJunkCandidate(gear, nil, 10))
    local worn = item({ classID = 4, isEquippable = true, equippedInSlots = { { quality = 1, itemLevel = 5 } } })
    assert.is_true(MakeSpace.MakeRoom.IsJunkCandidate(worn, nil, 5))
  end)

  it("still offers a gray you marked green, bare slot or not", function()
    local gear = item({ classID = 4, isEquippable = true, isMarkedGreen = true,
      equippedInSlots = { { quality = 0, itemLevel = 0 } } })
    assert.is_true(MakeSpace.MakeRoom.IsJunkCandidate(gear, nil, 5))
  end)
end)

describe("MakeRoom.MarkedResult", function()
  it("keeps the slot's own verdict and adds the delete detail", function()
    local existing = { verdict = "green", reason = "Cheapest gray, sells for 5c" }
    local result = MakeSpace.MakeRoom.MarkedResult(existing, 205)
    assert.are.equal("green", result.verdict)
    assert.are.equal("Cheapest gray, sells for 5c", result.reason)
    assert.are.equal("Delete to make room for loot", result.detail)
    assert.is_nil(existing.detail)
  end)

  it("gives a slot with no verdict a yellow dot and the price", function()
    local result = MakeSpace.MakeRoom.MarkedResult(nil, 205)
    assert.are.equal("yellow", result.verdict)
    assert.are.equal("Cheapest junk, sells for 2s 5c", result.reason)
  end)
end)

describe("MakeRoom quieting", function()
  it("holds back the dot but keeps the verdict for the tooltip", function()
    local original = { verdict = "green", reason = "x" }
    local quiet = MakeSpace.MakeRoom.QuietResult(original)
    assert.is_true(quiet.quiet)
    assert.are.equal("green", quiet.verdict)
    assert.is_nil(original.quiet)
  end)

  it("leaves slots with no verdict alone", function()
    assert.is_nil(MakeSpace.MakeRoom.QuietResult(nil))
  end)

  it("restores a quieted slot before it is marked", function()
    local quiet = MakeSpace.MakeRoom.QuietResult({ verdict = "green", reason = "x" })
    assert.is_nil(MakeSpace.MakeRoom.RestoreResult(quiet).quiet)
  end)
end)

describe("Make room banner text", function()
  local function banner(summary) return MakeSpace.MakeRoom.BannerText(summary) end

  it("says nothing while the bags have room", function()
    assert.is_nil(banner({ active = false, deletes = 0 }))
    assert.is_nil(banner(nil))
  end)

  it("tells you to delete the glowing item", function()
    assert.are.equal("Bags full: delete the glowing item",
      banner({ active = true, deletes = 1, leaving = 0 }))
    assert.are.equal("Bags full: delete the glowing items",
      banner({ active = true, deletes = 2, leaving = 0 }))
  end)

  it("names the item to delete, and counts the rest", function()
    assert.are.equal("Bags full: consider deleting Torn Rag",
      banner({ active = true, deletes = 1, leaving = 0, deleteNames = { "Torn Rag" } }))
    assert.are.equal("Bags full: consider deleting Torn Rag and 2 more",
      banner({ active = true, deletes = 3, leaving = 0, deleteNames = { "Torn Rag", "A", "B" } }))
  end)

  it("cuts a long name so the banner stays one line", function()
    local text = banner({ active = true, deletes = 2, leaving = 0,
      deleteNames = { "Greater Scarlet Crusader Gauntlets of the Whale", "A" } })
    assert.are.equal("Bags full: consider deleting Greater Scarlet Cru... and 1 more", text)
  end)

  it("explains why loot is left (the tooltip names the junk)", function()
    local text = banner({ active = true, deletes = 0, leaving = 1,
      cheapestJunkValue = 800, cheapestJunkName = "Odd Bauble" })
    assert.are.equal("Bags full: nothing here is worth a slot", text)
  end)

  it("asks you to make room by hand for must-take loot", function()
    assert.are.equal("Bags full: make room by hand",
      banner({ active = true, deletes = 0, leaving = 0, noRoom = 1 }))
  end)

  it("says so when there is no junk to delete at all", function()
    local text = banner({ active = true, deletes = 0, leaving = 1 })
    assert.are.equal("Bags full: nothing safe to delete", text)
  end)

  it("says nothing when every piece of loot is taken without a deletion", function()
    assert.is_nil(banner({ active = true, deletes = 0, leaving = 0 }))
  end)
end)
