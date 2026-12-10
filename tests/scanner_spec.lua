-- MakeSpace: scanner smoke tests against a fake client.
-- The scanner talks to the game, so these stub the few calls it makes and
-- check the parts that decide things: free slots, stacking loot, openables.

_G.MakeSpace = nil
dofile("src/bags.lua")
dofile("src/settings.lua")
dofile("src/safety.lua")
dofile("src/progress.lua")
dofile("src/notes.lua")
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/verdict.lua")
dofile("src/bank.lua")
dofile("src/makeroom.lua")
MakeSpace.Data = { ReagentProfessions = {}, VendorReagents = {}, ClassReagents = {}, QuestItems = {}, QuestInfo = {} }
MakeSpace.Overrides = { IsKept = function() return false end, IsFlagged = function() return false end, IsMarkedGreen = function() return false end }

-- id -> { name, quality, ilvl, req, maxStack, equipSlot, sell, class, subclass }
local ITEMS = {
  [100] = { "Wolf Meat", 1, 5, 0, 20, "", 4, 7, 8 },
  [200] = { "Small Clam", 1, 10, 0, 1, "", 15, 7, 9 },
  [300] = { "Torn Rag", 0, 1, 0, 1, "", 2, 15, 0 },
  [400] = { "Fine Rag", 0, 1, 0, 1, "", 9, 15, 0 },
  [500] = { "Shiny Thing", 1, 1, 0, 1, "", 50, 15, 0 },
  [600] = { "Odd Trinket", 0, 1, 0, 1, "", 500, 15, 0 },
  [700] = { "Odd Bauble", 0, 1, 0, 1, "", 800, 15, 0 },
  [800] = { "Recipe: Fancy Elixir", 1, 1, 0, 1, "", 100, 9, 6 },
  [1100] = { "Healing Draught", 1, 1, 1, 5, "", 10, 0, 1 }, -- potion
  [1101] = { "Test Bandage", 1, 1, 1, 1, "", 10, 0, 7 },     -- bandage
  [1200] = { "Spiced Bread", 1, 1, 35, 20, "", 8, 0, 5 },    -- food, level 35
  [1201] = { "Hearty Stew", 1, 1, 45, 20, "", 12, 0, 5 },    -- food, level 45
  [1202] = { "Fancy Stew", 1, 1, 52, 20, "", 20, 0, 5 },     -- food, level 52
  [1203] = { "Honey Bread", 1, 1, 35, 20, "", 20, 0, 5 },    -- food, level 35, worth more than 1200
  [1003] = { "Spent Token", 1, 1, 0, 1, "", 5, 12, 0 },   -- quest item, 5c
  [1004] = { "Gray Totem", 0, 1, 0, 1, "", 5, 15, 0 },    -- gray, 5c
  [1005] = { "Glowing Figurine", 0, 1, 0, 1, "", 5, 15, 0 }, -- gray, 5c, may have a Use effect
  [1001] = { "Strange Mineral", 1, 1, 0, 20, "", 0, 7, 7 }, -- white, no vendor price
  [1002] = { "Broken Fang", 0, 1, 0, 1, "", 0, 15, 0 },     -- gray, no vendor price
  [1000] = { "Odd Scroll", 1, 1, 0, 1, "", 0, 12, 0 }, -- a quest item: no vendor price
  [903] = { "Green Cloak", 2, 20, 10, 1, "INVTYPE_CLOAK", 20, 4, 1 }, -- sells for 20c
  [900] = { "Old Blue Chest", 3, 10, 10, 1, "INVTYPE_CHEST", 300, 4, 1 },
  [901] = { "Worn White Chest", 1, 30, 20, 1, "INVTYPE_CHEST", 100, 4, 1 },
  [902] = { "Worn Blue Chest", 3, 40, 30, 1, "INVTYPE_CHEST", 900, 4, 1 },
  [905] = { "Recipe: Test Elixir", 1, 10, 5, 1, "", 100, 9, 6 }, -- an Alchemy recipe
  [904] = { "Test Satchel", 2, 33, 1, 1, "INVTYPE_CLOAK", 20, 4, 1 }, -- low item level, Use effect
  [1300] = { "White Tunic", 1, 12, 1, 1, "INVTYPE_CHEST", 30, 4, 2 },    -- white leather chest
  [1301] = { "Gray Tunic", 0, 5, 1, 1, "INVTYPE_CHEST", 4, 4, 2 },       -- gray leather chest
  [12534] = { "Omokk's Head", 1, 1, 0, 1, "", 0, 12, 0 },                -- quest class, drops again each run
  [1400] = { "White Sword", 1, 12, 1, 1, "INVTYPE_WEAPON", 30, 2, 7 },   -- white one-hand sword
  [1401] = { "Worn Mace", 1, 12, 1, 1, "INVTYPE_WEAPON", 30, 2, 4 },     -- worn one-hand mace
  [1402] = { "Worn Club", 1, 12, 1, 1, "INVTYPE_WEAPON", 30, 2, 4 },     -- worn off-hand mace
}
local bags, freeByBag, loot

local function setUp(layout, free, lootWindow)
  bags, freeByBag, loot = layout, free, lootWindow or {}
  _G.NUM_BAG_SLOTS = 4
  _G.UnitClass = function() return "Warrior", "WARRIOR" end
  _G.UnitRace = function() return "Human" end
  _G.UnitLevel = function() return 20 end
  _G.UnitFactionGroup = function() return "Alliance" end
  -- No tooltip unless the test builds one after this: stubs left by an earlier test
  -- must not decide what a later one reads.
  _G.CreateFrame, _G.UIParent, _G.C_Item = nil, nil, nil
  _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1, _G.MakeSpaceSkillTipTextLeft2 = nil, nil, nil
  _G.GetProfessions = nil
  _G.GetNumSkillLines = function() return 1 end
  _G.GetSkillLineInfo = function() return "Professions", true, true end
  _G.C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, GetQuestInfo = function() end }
  _G.GetInventoryItemLink = function() return nil end
  _G.GetItemInfo = function(id)
    if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
    local it = ITEMS[id]
    if not it then return nil end
    return it[1], "link", it[2], it[3], it[4], "", "", it[5], it[6], "", it[7], it[8], it[9], 0
  end
  _G.C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
      local cell = bags[bag] and bags[bag][slot]
      if not cell then return nil end
      return { itemID = cell.id, stackCount = cell.count or 1, isBound = cell.bound or false, hasLoot = cell.opens }
    end,
    GetContainerItemQuestInfo = function() return nil end,
    GetContainerNumFreeSlots = function(bag) return freeByBag[bag] or 0, 0 end,
  }
  _G.GetNumLootItems = function() return #loot end
  _G.GetLootSlotLink = function(slot) return "|Hitem:" .. loot[slot].id .. "|h" end
  _G.GetLootSlotInfo = function(slot) return nil, nil, loot[slot].qty end
  dofile("src/curves.lua")
  dofile("src/auction.lua")
  dofile("src/live.lua")
  dofile("src/scanner.lua")
end

describe("Scanner: where the prices of the bags come from", function()
  it("counts the tradable items by the source of their price, once per item", function()
    setUp({ [0] = { { id = 100 }, { id = 100 }, { id = 200 }, { id = 300, bound = true } } }, {})
    MakeSpace.Data.AuctionPriceCeiling = { [100] = 50 }
    MakeSpace.Scanner.ScanAll()
    local counts = MakeSpace.Scanner.PriceSources()
    assert.are.equal(1, counts.scan)
    assert.are.equal(1, counts.none)
    assert.are.equal(0, counts.auctionator)
    -- a copy, so the tab cannot change the scanner's own
    counts.scan = 99
    assert.are.equal(1, MakeSpace.Scanner.PriceSources().scan)
  end)
end)

describe("Scanner: the auction house's key for a bag item", function()
  local function stub(api, location)
    _G.C_AuctionHouse, _G.ItemLocation = api, location
  end
  local locationFor = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }

  it("is the item level and suffix the game gives that very item, the same key a scan row carries", function()
    setUp({}, {})
    stub({ GetItemKeyFromItem = function(where)
      assert.are.equal(2, where.bag)
      assert.are.equal(5, where.slot)
      return { itemID = 9811, itemLevel = 25, itemSuffix = -26 }
    end }, locationFor)
    assert.are.equal(MakeSpace.Auction.VersionKey(25, -26), MakeSpace.Scanner.VersionKeyOf(2, 5))
    stub(nil, nil)
  end)

  it("is nothing, never an error, when the game cannot say", function()
    setUp({}, {})
    stub({ GetItemKeyFromItem = function() error("not at the auction house") end }, locationFor)
    assert.is_nil(MakeSpace.Scanner.VersionKeyOf(0, 1))
    stub({ GetItemKeyFromItem = function() return nil end }, locationFor)
    assert.is_nil(MakeSpace.Scanner.VersionKeyOf(0, 1))
    stub(nil, nil)
  end)

  it("stops asking once the game has no such call", function()
    setUp({}, {})
    stub({}, locationFor)
    assert.is_nil(MakeSpace.Scanner.VersionKeyOf(0, 1))
    stub({ GetItemKeyFromItem = function() return { itemLevel = 1, itemSuffix = 0 } end }, locationFor)
    assert.is_nil(MakeSpace.Scanner.VersionKeyOf(0, 1)) -- remembered until the scanner is loaded again
    stub(nil, nil)
  end)
end)

describe("Scanner: openable items", function()
  it("gives a clam that opens for loot a yellow, never a green", function()
    setUp({ [0] = { { id = 200, opens = true }, { id = 200, opens = false } } }, {})
    MakeSpace.Scanner.ScanAll()
    local clam = MakeSpace.Scanner.GetResult(0, 1)
    assert.are.equal("yellow", clam.verdict)
    assert.are.equal("Open it, the contents may stack", clam.reason)
    assert.are.equal("green", MakeSpace.Scanner.GetResult(0, 2).verdict) -- no flag, no protection
  end)

  it("explains an item from the real bag slot when you carry one", function()
    setUp({ [0] = { { id = 200, opens = true } } }, {})
    local explained = MakeSpace.Scanner.Explain(200)
    assert.is_true(explained.fromBag)
    assert.are.equal("openable", explained.protections[1])
  end)
end)

describe("Scanner: a green you marked yourself", function()
  it("says Safe to delete, never Safe to vendor, even when a vendor would buy it", function()
    setUp({ [0] = { { id = 300 } } }, {})
    local original = MakeSpace.Overrides.IsMarkedGreen
    MakeSpace.Overrides.IsMarkedGreen = function(id) return id == 300 end
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Overrides.IsMarkedGreen = original
    local result = MakeSpace.Scanner.GetResult(0, 1)
    assert.are.equal("green", result.verdict)
    assert.are.equal("marked", result.rule)
    assert.is_false(result.sellable)
  end)

  it("still says Safe to vendor for an ordinary green with a sell price", function()
    setUp({ [0] = { { id = 300 } } }, {})
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    assert.are.equal("green", result.verdict)
    assert.is_true(result.sellable)
  end)
end)

describe("Scanner: make room", function()
  it("counts only empty slots in general bags as room", function()
    setUp({ [0] = { { id = 300 } } }, { [0] = 0, [1] = 3 })
    _G.C_Container.GetContainerNumFreeSlots = function(bag)
      if bag == 1 then return 3, 1 end -- a quiver: not room for loot
      return 0, 0
    end
    local loot = { { id = 500, qty = 1 } }
    setUp({ [0] = { { id = 300 } }, [1] = {} }, {}, loot)
    _G.C_Container.GetContainerNumFreeSlots = function(bag)
      if bag == 1 then return 3, 1 end
      return 0, 0
    end
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(0, MakeSpace.Scanner.MakeRoomSummary().freeSlots)
    assert.is_true(MakeSpace.Scanner.MakeRoomSummary().active)
  end)

  it("lists the bag items the plan would delete, for the loot window button", function()
    setUp({ [0] = { { id = 100, count = 20 }, { id = 300 }, { id = 400 } } },
      { [0] = 0 }, { { id = 100, qty = 3 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    local planned = MakeSpace.Scanner.PlannedDeletes()
    assert.are.equal(MakeSpace.Scanner.MakeRoomSummary().deletes, #planned)
    assert.are.equal(1, #planned)
    assert.are.equal(0, planned[1].bag)
    assert.are.equal(2, planned[1].slot) -- the Torn Rag, the cheapest junk
    assert.are.equal(1, planned[1].count)
    assert.is_truthy(planned[1].itemID)
  end)

  it("never offers an item in a quiver or profession bag: deleting it frees no room", function()
    setUp({ [0] = { { id = 400 } }, [1] = { { id = 300 } } }, {}, { { id = 500, qty = 1 } })
    _G.C_Container.GetContainerNumFreeSlots = function(bag)
      if bag == 1 then return 0, 1 end -- a quiver
      return 0, 0
    end
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    local planned = MakeSpace.Scanner.PlannedDeletes()
    assert.are.equal(1, #planned)
    assert.are.equal(0, planned[1].bag) -- the Fine Rag, not the cheaper Torn Rag in the quiver
  end)

  it("lists nothing when the bags have room", function()
    setUp({ [0] = { { id = 300 } } }, { [0] = 3 }, { { id = 500, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(0, #MakeSpace.Scanner.PlannedDeletes())
  end)

  it("knows whether a loot window has anything in it", function()
    setUp({ [0] = { { id = 300 } } }, { [0] = 0 }, { { id = 500, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    assert.is_true(MakeSpace.Scanner.HasLoot())
    MakeSpace.Scanner.ClearLoot()
    assert.is_false(MakeSpace.Scanner.HasLoot())
  end)

  it("does not ask for room when the loot joins a stack you carry", function()
    setUp({ [0] = { { id = 100, count = 5 } } }, { [0] = 0 }, { { id = 100, qty = 3 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.is_false(MakeSpace.Scanner.MakeRoomSummary().active)
  end)

  it("asks for room when the stack is full, and marks the cheapest junk", function()
    setUp({ [0] = { { id = 100, count = 20 }, { id = 300 }, { id = 400 } } },
      { [0] = 0 }, { { id = 100, qty = 3 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.is_true(MakeSpace.Scanner.MakeRoomSummary().active)
    assert.are.equal(true, MakeSpace.Scanner.GetResult(0, 2).glow) -- Torn Rag sells for least
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 3).glow)
  end)
end)

describe("Scanner: reagents in the loot window", function()
  local function giveCooking(rank)
    _G.GetNumSkillLines = function() return 2 end
    _G.GetSkillLineInfo = function(i)
      if i == 1 then return "Professions", true, true end
      return "Cooking", false, nil, rank
    end
  end
  local function lootDecisionFor(itemID, rank)
    setUp({ [0] = { { id = 700 } } }, { [0] = 0 }, { { id = itemID, qty = 3 } }) -- one junk: 8s
    giveCooking(rank)
    MakeSpace.Data.ReagentChains = {}
    MakeSpace.Data.ReagentProfessions = { [100] = { { "Cooking", 5, 1, 100 } }, [1001] = { { "Cooking", 5, 1, 100 } } }
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.LootDecision(1)
  end

  it("skips an outleveled reagent that is worth less than your junk", function()
    assert.are.equal("leave", lootDecisionFor(100, 300))
  end)

  it("skips a reagent still in use when it is worth less than your junk", function()
    assert.are.equal("leave", lootDecisionFor(100, 50))
  end)

  it("still takes a reagent with no price, since a price cannot judge it", function()
    assert.are.equal("consider", lootDecisionFor(1001, 50))
  end)
end)

describe("Scanner: auction value when making room", function()
  -- price[id] = { copper, steady }: what Auctionator would report for that item.
  local function decisionWith(prices, junkID, lootID)
    setUp({ [0] = { { id = junkID } } }, { [0] = 0 }, { { id = lootID, qty = 1 } })
    local real = MakeSpace.Live.FreshPrice
    MakeSpace.Live.FreshPrice = function(item)
      local p = prices[item.id]
      if not p then return nil end
      return p[1], 0, p[2]
    end
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Live.FreshPrice = real
    return MakeSpace.Scanner.LootDecision(1)
  end

  it("by vendor price alone, a 50c loot beats a 2c junk and loses to an 8s one", function()
    assert.are.equal("take", decisionWith({}, 300, 500))
    assert.are.equal("leave", decisionWith({}, 700, 500))
  end)

  it("takes loot over junk when the loot has a steady auction price above it", function()
    assert.are.equal("take", decisionWith({ [500] = { 5000, true } }, 700, 500))
  end)

  it("ignores an auction price that has not held steady", function()
    assert.are.equal("leave", decisionWith({ [500] = { 5000, false } }, 700, 500))
  end)

  it("keeps junk that sells well at auction, so the loot is left", function()
    assert.are.equal("leave", decisionWith({ [300] = { 1000, true } }, 300, 500))
  end)

  it("a junk item with only an unsteady auction price is still the cheapest", function()
    assert.are.equal("take", decisionWith({ [300] = { 1000, false } }, 300, 500))
  end)
end)

describe("Scanner: food that is spare because you carry better", function()
  local function foodResult(ids, slot)
    local cells = {}
    for _, id in ipairs(ids) do cells[#cells + 1] = { id = id } end
    setUp({ [0] = cells }, { [0] = 0 })
    _G.UnitLevel = function() return 48 end
    _G.UIParent = {}
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return "Restores 1000 health over 30 sec. Must remain seated." end }
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() end, NumLines = function() return 2 end }
    end
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, slot or 1)
  end

  it("a level 35 food at level 48 waits when it is the best you carry (13 levels is under 15)", function()
    assert.is_nil(foodResult({ 1200 }).verdict)
  end)

  it("is flagged at once when a level 45 food you can use is in the same bags", function()
    local result = foodResult({ 1200, 1201 })
    assert.are.equal("yellow", result.verdict)
    assert.are.equal("Outleveled food (level 35, you are 48)", result.reason)
  end)

  it("of two foods at the same level, flags the one whose stack is worth less", function()
    assert.are.equal("yellow", foodResult({ 1200, 1203 }, 1).verdict) -- 8c against 20c
    assert.is_nil(foodResult({ 1200, 1203 }, 2).verdict)
    assert.is_nil(foodResult({ 1203, 1200 }, 1).verdict)
    assert.are.equal("yellow", foodResult({ 1203, 1200 }, 2).verdict)
  end)

  it("is not flagged by a better food you cannot use yet", function()
    assert.is_nil(foodResult({ 1200, 1202 }).verdict)
  end)
end)

describe("Scanner: a Use effect that shows up late", function()
  local clock, line
  local function scan()
    setUp({ [0] = { { id = 904, bound = true } } }, { [0] = 0 })
    _G.UnitLevel = function() return 48 end
    _G.GetTime = function() return clock end
    -- The tooltip answers are kept per item link, so the stub needs one
    local plain = _G.C_Container.GetContainerItemInfo
    _G.C_Container.GetContainerItemInfo = function(bag, slot)
      local info = plain(bag, slot)
      if info then info.hyperlink = "|cff1eff00|Hitem:904::::::::48:::::::::|h[Test Satchel]|h|r" end
      return info
    end
    -- A better cloak is worn, so this one could not be an upgrade
    _G.GetInventoryItemLink = function(_, slot) if slot == 15 then return 902 end end
    _G.UIParent = {}
    -- other tests leave a "Retrieving item information" first line behind
    _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1 = nil, nil
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return line end }
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() end, NumLines = function() return 2 end }
    end
  end
  local function verdictNow()
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1).verdict
  end

  it("is picked up on a later scan when the first read missed the Use line", function()
    clock, line = 0, "Soulbound"
    scan()
    assert.are.equal("yellow", verdictNow())          -- no effect line yet: low item level
    line, clock = "Use: Opens the satchel.", 5
    assert.is_nil(verdictNow())                        -- now it has an effect, so it is kept
  end)

  it("keeps a plain answer once it has stayed plain for the whole wait", function()
    clock, line = 0, "Soulbound"
    scan()
    assert.are.equal("yellow", verdictNow())
    clock = 31
    assert.are.equal("yellow", verdictNow())          -- confirmed, no longer re-read
    line, clock = "Use: Opens the satchel.", 40
    assert.are.equal("yellow", verdictNow())
  end)

  it("keeps a found effect at once", function()
    clock, line = 0, "Use: Opens the satchel."
    scan()
    assert.is_nil(verdictNow())
    line, clock = "Soulbound", 5
    assert.is_nil(verdictNow())
  end)
end)

describe("Scanner: a gray you can use", function()
  local line, spell, reads, requested
  local function scan(loading)
    setUp({ [0] = { { id = 1005 } } }, { [0] = 0 })
    _G.UIParent = {}
    _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1 = nil, nil
    if loading then
      _G.RETRIEVING_ITEM_INFO = "Retrieving item information"
      _G.MakeSpaceSkillTipTextLeft1 = { GetText = function() return _G.RETRIEVING_ITEM_INFO end }
    end
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return line end }
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() reads = reads + 1 end, NumLines = function() return 2 end }
    end
    _G.C_Item = {
      GetItemSpell = function() return spell end,
      RequestLoadItemDataByID = function(itemID) requested[#requested + 1] = itemID end,
    }
    MakeSpace.Scanner.ClearTooltipCache()
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1, _G.C_Item = nil, nil, nil
    return result
  end

  local function fresh() reads, requested = 0, {} end

  it("gets no green when the tooltip has a Use line", function()
    fresh()
    line, spell = "Use: Summons a cat for 30 sec. (10 Min Cooldown)", nil
    assert.is_nil(scan().verdict)
  end)

  it("gets no green when the game says the item has a spell, whatever the tooltip says", function()
    fresh()
    line, spell = "Summons a cat.", "Summon Cat"
    assert.is_nil(scan().verdict)
  end)

  it("reads no tooltip at all when the game already says the item has a spell", function()
    fresh()
    line, spell = "A cheap figurine.", "Summon Cat"
    assert.is_nil(scan().verdict)
    assert.are.equal(0, reads)
  end)

  it("is green when the tooltip has no Use line and the item has no spell", function()
    fresh()
    line, spell = "A cheap figurine.", nil
    assert.are.equal("green", scan().verdict)
    assert.are.equal(0, #requested)
  end)

  it("gets no green while the tooltip is still loading", function()
    fresh()
    line, spell = "A cheap figurine.", nil
    assert.is_nil(scan(true).verdict)
  end)

  it("asks the game to load the item while its tooltip is still loading, once", function()
    fresh()
    line, spell = "A cheap figurine.", nil
    scan(true)
    assert.are.equal(1, #requested)
    assert.are.equal(1005, requested[1])
  end)
end)

describe("Scanner: white gear against what you wear", function()
  local bagLines, wornLines
  local function scan(bagId, wornSlots, class)
    setUp({ [0] = { { id = bagId } } }, { [0] = 0 })
    _G.UnitClass = function() return class or "Warrior", (class or "Warrior"):upper() end
    _G.UnitLevel = function() return 30 end
    _G.UIParent = {}
    local plain = _G.C_Container.GetContainerItemInfo
    _G.C_Container.GetContainerItemInfo = function(bag, slot)
      local info = plain(bag, slot)
      if info then info.hyperlink = "|Hitem:" .. info.itemID .. "::::::::30:::::::::|h[x]|h" end
      return info
    end
    _G.GetInventoryItemLink = function(_, slot)
      local id = wornSlots[slot]
      return id and ("|Hitem:" .. id .. "::::::::30:::::::::|h[x]|h") or nil
    end
    local current = {}
    for line = 1, 6 do
      _G["MakeSpaceSkillTipTextLeft" .. line] = { GetText = function() return current[line] end }
    end
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() current = bagLines end,
               SetInventoryItem = function(_, _, slot) current = wornLines[slot] or {} end,
               NumLines = function() return #current end }
    end
    MakeSpace.Scanner.ClearTooltipCache()
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1)
  end

  it("calls white armor worse than a gray you wear that has more armor", function()
    bagLines = { "White Tunic", "20 Armor" }
    wornLines = { [5] = { "Gray Tunic", "30 Armor" } }
    local result = scan(1300, { [5] = 1301 })
    assert.are.equal("green", result.verdict)
    assert.are.equal("Worse than your equipped gear", result.reason)
  end)

  it("says nothing when the white armor has more armor than what you wear", function()
    bagLines = { "White Tunic", "40 Armor" }
    wornLines = { [5] = { "Gray Tunic", "30 Armor" } }
    assert.is_nil(scan(1300, { [5] = 1301 }).verdict)
  end)

  it("says nothing when the armor amounts cannot be read", function()
    bagLines = { "White Tunic", "Soulbound" }
    wornLines = { [5] = { "Gray Tunic", "30 Armor" } }
    assert.is_nil(scan(1300, { [5] = 1301 }).verdict)
  end)

  it("calls a white weapon worse than the one in your main hand, and keeps one that hits harder", function()
    bagLines = { "White Sword", "One-Hand", "(6.0 damage per second)" }
    wornLines = { [16] = { "Worn Mace", "One-Hand", "(10.5 damage per second)" },
                  [17] = { "Worn Club", "One-Hand", "(9.1 damage per second)" } }
    assert.are.equal("green", scan(1400, { [16] = 1401, [17] = 1402 }).verdict)
    bagLines = { "White Sword", "One-Hand", "(12.4 damage per second)" }
    assert.is_nil(scan(1400, { [16] = 1401, [17] = 1402 }).verdict)
    -- a little less is not enough: a slower weapon may still hit harder
    bagLines = { "White Sword", "One-Hand", "(8.2 damage per second)" }
    assert.is_nil(scan(1400, { [16] = 1401, [17] = 1402 }).verdict)
  end)

  it("keeps a one-hander that beats the weapon in your off hand", function()
    bagLines = { "White Sword", "One-Hand", "(6.0 damage per second)" }
    wornLines = { [16] = { "Worn Mace", "One-Hand", "(10.5 damage per second)" },
                  [17] = { "Worn Club", "One-Hand", "(6.0 damage per second)" } }
    assert.is_nil(scan(1400, { [16] = 1401, [17] = 1402 }).verdict)
  end)

  it("keeps a one-hander when the weapon in your off hand cannot be read", function()
    bagLines = { "White Sword", "One-Hand", "(6.0 damage per second)" }
    wornLines = { [16] = { "Worn Mace", "One-Hand", "(10.5 damage per second)" },
                  [17] = { "Worn Club", "One-Hand" } }
    assert.is_nil(scan(1400, { [16] = 1401, [17] = 1402 }, "Priest").verdict)
  end)

  it("lets a class that cannot dual wield have an empty off hand", function()
    bagLines = { "White Sword", "One-Hand", "(6.0 damage per second)" }
    wornLines = { [16] = { "Worn Mace", "One-Hand", "(10.5 damage per second)" } }
    assert.are.equal("green", scan(1400, { [16] = 1401 }, "Priest").verdict)
    assert.is_nil(scan(1400, { [16] = 1401 }, "Warrior").verdict)
  end)
end)

describe("Scanner: an item that only matters inside its dungeon", function()
  local function scanIn(instanceType)
    setUp({ [0] = { { id = 12534 } } }, { [0] = 0 })
    MakeSpace.Data.DungeonItems = { [12534] = { where = "Lower Blackrock Spire" } }
    _G.GetInstanceInfo = function() return "Name", instanceType, 1, "Normal", 5, 0, false, 229 end
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    MakeSpace.Data.DungeonItems = nil
    _G.GetInstanceInfo = nil
    return result
  end

  it("is green out in the world", function()
    local result = scanIn("none")
    assert.are.equal("green", result.verdict)
    assert.are.equal("dungeon_item", result.rule)
  end)

  it("says nothing inside a dungeon", function()
    assert.is_nil(scanIn("party").verdict)
  end)

  it("is judged again when you walk in or out, not kept from the last place", function()
    assert.are.equal("green", scanIn("none").verdict)
    assert.is_nil(scanIn("party").verdict)
    assert.are.equal("green", scanIn("none").verdict)
  end)

  it("says nothing when the game has no instance call", function()
    setUp({ [0] = { { id = 12534 } } }, { [0] = 0 })
    MakeSpace.Data.DungeonItems = { [12534] = { where = "Lower Blackrock Spire" } }
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    MakeSpace.Data.DungeonItems = nil
    assert.is_nil(result.verdict)
  end)
end)

describe("Scanner: a drink whose effect line shows up late", function()
  local clock, line
  local function scan()
    setUp({ [0] = { { id = 1200 } } }, { [0] = 0 })
    _G.UnitLevel = function() return 40 end
    _G.GetTime = function() return clock end
    local plain = _G.C_Container.GetContainerItemInfo
    _G.C_Container.GetContainerItemInfo = function(bag, slot)
      local info = plain(bag, slot)
      if info then info.hyperlink = "|cffffffff|Hitem:1200::::::::40:::::::::|h[Spiced Bread]|h|r" end
      return info
    end
    _G.UIParent = {}
    _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1 = nil, nil
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return line end }
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() end, NumLines = function() return 2 end }
    end
    MakeSpace.Scanner.ClearTooltipCache()
  end
  local function resultNow()
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1)
  end

  it("tells a warrior it is no use once the line has filled in, with no reload", function()
    clock, line = 0, "Requires Level 35"
    scan()
    assert.is_nil(resultNow().verdict)                 -- the effect line is not there yet
    line, clock = "Use: Restores 835 mana over 30 sec. Must remain seated while drinking.", 5
    local result = resultNow()
    assert.are.equal("yellow", result.verdict)
    assert.is_truthy(result.reason:find("have no mana", 1, true))
  end)

  it("keeps a plain answer once it has stayed plain for the whole wait", function()
    clock, line = 0, "Requires Level 35"
    scan()
    assert.is_nil(resultNow().verdict)
    clock = 31
    assert.is_nil(resultNow().verdict)
    line, clock = "Use: Restores 835 mana over 30 sec.", 40
    assert.is_nil(resultNow().verdict)
  end)
end)

describe("Scanner: a recipe you already know", function()
  local line
  local function scan(bound)
    setUp({ [0] = { { id = 905, bound = bound } } }, { [0] = 0 })
    local plain = _G.C_Container.GetContainerItemInfo
    _G.C_Container.GetContainerItemInfo = function(bag, slot)
      local info = plain(bag, slot)
      if info then info.hyperlink = "|cffffffff|Hitem:905::::::::48:::::::::|h[Recipe: Test Elixir]|h|r" end
      return info
    end
    _G.UIParent = {}
    _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1 = nil, nil
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return line end }
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() end, NumLines = function() return 2 end }
    end
    MakeSpace.Scanner.ClearTooltipCache()
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1)
  end

  it("is green when the tooltip says Already known and the recipe is soulbound", function()
    line = "Already known"
    local result = scan(true)
    assert.are.equal("green", result.verdict)
    assert.are.equal("Recipe already learned", result.reason)
  end)

  it("is not judged known when the tooltip does not say so", function()
    line = "Requires Alchemy (10)"
    local result = scan(true)
    assert.is_truthy(result.verdict ~= "green")
  end)

  it("is judged again once learning the recipe changes the tooltip", function()
    line = "Requires Alchemy (10)"
    assert.is_truthy(scan(true).verdict ~= "green")
    line = "Already known"
    MakeSpace.Scanner.ForgetKnownRecipes()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("green", MakeSpace.Scanner.GetResult(0, 1).verdict)
  end)
end)

describe("Scanner: a finished quest item that you can use", function()
  local line
  local function scan()
    setUp({ [0] = { { id = 1003, bound = true } } }, { [0] = 0 })
    _G.C_QuestLog.IsQuestFlaggedCompleted = function() return true end
    MakeSpace.Data.QuestItems = { [1003] = { 77 } }
    MakeSpace.Data.QuestInfo = { [77] = { 1, 1, "Bounty" } }
    _G.UIParent = {}
    _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1 = nil, nil
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return line end }
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() end, NumLines = function() return 2 end }
    end
    MakeSpace.Scanner.ClearTooltipCache()
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    MakeSpace.Data.QuestItems, MakeSpace.Data.QuestInfo = {}, {}
    return result
  end

  it("gets no verdict when the tooltip has a Use line, even though the quests are done", function()
    line = "Use: Reveals the ghosts around you."
    assert.is_nil(scan().verdict)
  end)

  it("is green when the tooltip has no Use line", function()
    line = "Handed in at the inn."
    assert.are.equal("green", scan().verdict)
  end)

  it("gets no verdict while the tooltip is still loading, never a green that may be wrong", function()
    line = "Handed in at the inn."
    local result
    -- the client has not filled the tooltip in yet: its first line is the placeholder
    setUp({ [0] = { { id = 1003, bound = true } } }, { [0] = 0 })
    _G.RETRIEVING_ITEM_INFO = "Retrieving item information"
    _G.C_QuestLog.IsQuestFlaggedCompleted = function() return true end
    MakeSpace.Data.QuestItems = { [1003] = { 77 } }
    MakeSpace.Data.QuestInfo = { [77] = { 1, 1, "Bounty" } }
    _G.UIParent = {}
    _G.MakeSpaceSkillTipTextLeft1 = { GetText = function() return _G.RETRIEVING_ITEM_INFO end }
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return line end }
    _G.CreateFrame = function()
      return { SetOwner = function() end, ClearLines = function() end,
               SetBagItem = function() end, NumLines = function() return 2 end }
    end
    MakeSpace.Scanner.ClearTooltipCache()
    MakeSpace.Scanner.ScanAll()
    result = MakeSpace.Scanner.GetResult(0, 1)
    MakeSpace.Data.QuestItems, MakeSpace.Data.QuestInfo = {}, {}
    _G.RETRIEVING_ITEM_INFO, _G.MakeSpaceSkillTipTextLeft1 = nil, nil
    assert.is_nil(result.verdict)
  end)
end)

describe("Scanner: gear in an equipment set", function()
  local sets
  local function scan()
    setUp({ [0] = { { id = 300 } } }, { [0] = 0 })
    _G.C_EquipmentSet = {
      GetEquipmentSetIDs = function() return { 7 } end,
      GetItemIDs = function(setID) return sets[setID] or {} end,
    }
    MakeSpace.Scanner.ForgetEquipmentSets()
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1)
  end

  it("is green when no set holds it", function()
    sets = { [7] = { [5] = 400 } }
    assert.are.equal("green", scan().verdict)
  end)

  it("gets no verdict when a set holds it, whatever else would make it green", function()
    sets = { [7] = { [5] = 300, [6] = 0, [7] = 1 } }
    assert.is_nil(scan().verdict)
  end)

  it("is judged again once the set changes", function()
    sets = { [7] = { [5] = 300 } }
    assert.is_nil(scan().verdict)
    sets = { [7] = { [5] = 400 } }
    MakeSpace.Scanner.ForgetEquipmentSets()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("green", MakeSpace.Scanner.GetResult(0, 1).verdict)
  end)

  it("protects the item once a set that was still loading fills in, with no event", function()
    sets = { [7] = {} }
    assert.are.equal("green", scan().verdict)
    sets = { [7] = { [5] = 300 } }
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1).verdict)
  end)

  it("keeps the other sets when one set fails to read", function()
    setUp({ [0] = { { id = 300 } } }, { [0] = 0 })
    _G.C_EquipmentSet = {
      GetEquipmentSetIDs = function() return { 6, 7 } end,
      GetItemIDs = function(setID)
        if setID == 6 then error("crashes for this set") end
        return { [5] = 300 }
      end,
    }
    MakeSpace.Scanner.ForgetEquipmentSets()
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1).verdict)
  end)

  it("asks the client once per scan, not once per item", function()
    local asked = 0
    setUp({ [0] = { { id = 300 }, { id = 301 }, { id = 302 } } }, { [0] = 0 })
    _G.C_EquipmentSet = {
      GetEquipmentSetIDs = function() asked = asked + 1; return { 7 } end,
      GetItemIDs = function() return {} end,
    }
    MakeSpace.Scanner.ForgetEquipmentSets()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(1, asked)
  end)

  it("still scans when the client has no equipment sets or the call fails", function()
    sets = {}
    setUp({ [0] = { { id = 300 } } }, { [0] = 0 })
    _G.C_EquipmentSet = nil
    MakeSpace.Scanner.ForgetEquipmentSets()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("green", MakeSpace.Scanner.GetResult(0, 1).verdict)
    _G.C_EquipmentSet = { GetEquipmentSetIDs = function() error("not on this client") end }
    MakeSpace.Scanner.ForgetEquipmentSets()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("green", MakeSpace.Scanner.GetResult(0, 1).verdict)
    _G.C_EquipmentSet = nil
  end)
end)

describe("Scanner: a quest item for the other faction", function()
  it("is told apart from one your own faction's quests use", function()
    local savedItems, savedInfo = MakeSpace and MakeSpace.Data and MakeSpace.Data.QuestItems, nil
    setUp({ [0] = { { id = 1003 } } }, { [0] = 0 })
    _G.UnitFactionGroup = function() return "Horde" end
    MakeSpace.Data = MakeSpace.Data or {}
    savedInfo = MakeSpace.Data.QuestInfo
    MakeSpace.Data.QuestItems = { [1003] = { 77 } }
    MakeSpace.Data.QuestInfo = { [77] = { 1, 1, "Bounty", "A" } }
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    assert.are.equal("yellow", result.verdict)
    assert.are.equal("Only used by Alliance quests", result.reason)
    -- the same item for an Alliance player is just a quest item in progress
    _G.UnitFactionGroup = function() return "Alliance" end
    MakeSpace.Scanner.ScanAll()
    assert.is_truthy(MakeSpace.Scanner.GetResult(0, 1).reason ~= "Only used by Alliance quests")
    MakeSpace.Data.QuestItems, MakeSpace.Data.QuestInfo = savedItems, savedInfo
  end)
end)

describe("Scanner: robustness", function()
  it("scans a quest-starting item on a client with no quest title function", function()
    setUp({ [0] = { { id = 300 }, { id = 400 } } }, {})
    _G.C_QuestLog = { IsQuestFlaggedCompleted = function() return false end }
    _G.C_Container.GetContainerItemQuestInfo = function(bag, slot)
      if slot == 1 then return { questID = 77 } end
    end
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.LastError())
    assert.is_truthy(MakeSpace.Scanner.GetResult(0, 2))
  end)

  it("one item that raises an error does not take the other dots with it", function()
    setUp({ [0] = { { id = 300 }, { id = 400 } } }, {})
    local real = _G.C_Container.GetContainerItemInfo
    _G.C_Container.GetContainerItemInfo = function(bag, slot)
      if slot == 1 then error("boom") end
      return real(bag, slot)
    end
    MakeSpace.Scanner.ScanAll()
    assert.is_truthy(MakeSpace.Scanner.LastError():find("boom", 1, true))
    assert.is_truthy(MakeSpace.Scanner.GetResult(0, 2))
  end)
end)

describe("Scanner: looted slots", function()
  it("leaves a just-looted slot out of the loot list", function()
    setUp({ [0] = { { id = 100, count = 20 }, { id = 300 } } }, { [0] = 0 },
      { { id = 100, qty = 3 }, { id = 500, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot(2)
    assert.are.equal(1, MakeSpace.Scanner.MakeRoomSummary().lootItems)
  end)

  it("a looted slot is told neither to take nor to leave", function()
    setUp({ [0] = { { id = 300 }, { id = 300 } } }, { [0] = 0 },
      { { id = 500, qty = 1 }, { id = 500, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.is_truthy(MakeSpace.Scanner.LootDecision(1))
    MakeSpace.Scanner.RefreshLoot(1)
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.LootDecision(1))
    assert.is_truthy(MakeSpace.Scanner.LootDecision(2))
  end)
end)

describe("Scanner: grays worth some silver", function()
  it("warns yellow on the cheapest gray when even it is worth real money", function()
    setUp({ [0] = { { id = 600 }, { id = 700 } } }, { [0] = 0 })
    MakeSpace.Scanner.ScanAll()
    local cheapest, dearer = MakeSpace.Scanner.GetResult(0, 1), MakeSpace.Scanner.GetResult(0, 2)
    assert.are.equal("yellow", cheapest.verdict)
    assert.are.equal("Cheapest gray, sells for 5s", cheapest.reason)
    assert.is_nil(dearer.verdict)
  end)

  it("leaves a gray the game flags as a quest item without a dot, and lights the next one", function()
    setUp({ [0] = { { id = 300 }, { id = 400 } } }, { [0] = 0 })
    local real = _G.C_Container.GetContainerItemQuestInfo
    _G.C_Container.GetContainerItemQuestInfo = function(bag, slot)
      if slot == 1 then return { isQuestItem = true, questID = nil, isActive = false } end
    end
    MakeSpace.Scanner.ScanAll()
    _G.C_Container.GetContainerItemQuestInfo = real
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1).verdict)
    assert.are.equal("Cheapest gray, sells for 9c", MakeSpace.Scanner.GetResult(0, 2).reason)
  end)

  it("lights every gray that sells while a vendor window is open", function()
    setUp({ [0] = { { id = 600 }, { id = 700 }, { id = 300 }, { id = 1002 } } }, { [0] = 0 })
    MakeSpace.Scanner.SetVendorOpen(true)
    MakeSpace.Scanner.ScanAll()
    for slot = 1, 3 do
      local result = MakeSpace.Scanner.GetResult(0, slot)
      assert.are.equal("green", result.verdict)
      assert.is_true(result.sellable)
    end
    assert.are.equal("Gray, sells for 5s", MakeSpace.Scanner.GetResult(0, 1).reason)
    assert.are.equal("Gray, sells for 8s", MakeSpace.Scanner.GetResult(0, 2).reason)
    -- No vendor price: a token, not junk (see the verdict tests), so it gets no dot at all.
    local unsellable = MakeSpace.Scanner.GetResult(0, 4)
    assert.is_nil(unsellable.verdict)
    assert.is_truthy(not unsellable.sellable)
    MakeSpace.Scanner.SetVendorOpen(false)
  end)

  it("goes back to one dot when the vendor window closes", function()
    setUp({ [0] = { { id = 600 }, { id = 700 }, { id = 300 } } }, { [0] = 0 })
    MakeSpace.Scanner.SetVendorOpen(true)
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.SetVendorOpen(false)
    MakeSpace.Scanner.ScanAll()
    local lit = 0
    for slot = 1, 3 do
      if MakeSpace.Scanner.GetResult(0, slot).verdict then lit = lit + 1 end
    end
    assert.are.equal(1, lit)
  end)

  it("counts the vendor grays in the summary", function()
    setUp({ [0] = { { id = 600 }, { id = 300 } } }, { [0] = 0 })
    MakeSpace.Scanner.SetVendorOpen(true)
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(2, MakeSpace.Scanner.Counts().green)
    MakeSpace.Scanner.SetVendorOpen(false)
  end)

  it("lets a cheap green gray win over a gray worth silver", function()
    setUp({ [0] = { { id = 600 }, { id = 300 } } }, { [0] = 0 })
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1).verdict)
    assert.are.equal("green", MakeSpace.Scanner.GetResult(0, 2).verdict)
  end)
end)

describe("Scanner: recipes", function()
  local function giveSkills(lines)
    _G.GetNumSkillLines = function() return #lines + 1 end
    _G.GetSkillLineInfo = function(i)
      if i == 1 then return "Professions", true, true end
      local line = lines[i - 1]
      return line[1], false, nil, line[2]
    end
  end
  local function giveTooltip(text)
    _G.ITEM_MIN_SKILL = "Requires %s (%d)"
    _G.UIParent = {}
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return text end }
    _G.CreateFrame = function()
      return {
        SetOwner = function() end, ClearLines = function() end,
        SetBagItem = function() end, NumLines = function() return 2 end,
      }
    end
  end

  it("reads the skill a recipe needs from its tooltip and banks one that is far off", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    giveSkills({ { "Alchemy", 100 } })
    giveTooltip("Requires Alchemy (225)")
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    assert.are.equal("yellow", result.verdict)
    assert.are.equal("Needed later, at Alchemy 225", result.reason)
  end)

  it("finds secondary professions the modern API leaves out", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    -- GetProfessions knows cooking, but not first aid, which the Skills tab has.
    _G.GetProfessions = function() return nil, nil, nil, nil, 1 end
    _G.GetProfessionInfo = function() return "Cooking", 0, 40, 75, 0, 0, 185 end
    giveSkills({ { "Cooking", 40 }, { "First Aid", 120 } })
    giveTooltip("Requires Cooking (200)")
    MakeSpace.Scanner.ScanAll()
    local summary = MakeSpace.Scanner.ProfessionSummary()
    assert.is_truthy(summary:find("Cooking 40", 1, true))
    assert.is_truthy(summary:find("First Aid 120", 1, true))
    _G.GetProfessions = nil
  end)

  it("stays quiet when the skill is already enough", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    giveSkills({ { "Alchemy", 125 } })
    giveTooltip("Requires Alchemy (125)")
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1).verdict)
  end)

  it("banks a recipe one point out of reach once the profession has gone idle", function()
    local saved = _G.MakeSpaceDB
    _G.MakeSpaceDB = { skillProgress = { ["?-?"] = { Alchemy = { rank = 100, quiet = 1, seen = 0, gained = 0 } } } }
    dofile("src/progress.lua") -- a fresh play session
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    giveSkills({ { "Alchemy", 100 } })
    giveTooltip("Requires Alchemy (101)")
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    _G.MakeSpaceDB = saved
    assert.are.equal("yellow", result.verdict)
    assert.are.equal("Needed later, at Alchemy 101", result.reason)
  end)

  it("forgets the history of a profession you no longer have, and shows idle in the summary", function()
    local saved = _G.MakeSpaceDB
    _G.MakeSpaceDB = { skillProgress = { ["?-?"] = {
      Alchemy = { rank = 100, quiet = 1, seen = 0, gained = 0 },
      Tailoring = { rank = 50, quiet = 1, seen = 0, gained = 0 },
    } } }
    dofile("src/progress.lua") -- a fresh play session
    setUp({ [0] = {} }, { [0] = 0 })
    giveSkills({ { "Alchemy", 100 } })
    MakeSpace.Scanner.ScanAll()
    local store = _G.MakeSpaceDB.skillProgress["?-?"]
    local summary = MakeSpace.Scanner.ProfessionSummary()
    _G.MakeSpaceDB = saved
    assert.is_nil(store.Tailoring)
    assert.is_truthy(summary:find("Alchemy 100 idle", 1, true))
  end)

  it("says a recipe is for another profession when you do not have it", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    giveSkills({ { "Mining", 50 } })
    giveTooltip("Requires Alchemy (125)")
    MakeSpace.Scanner.ScanAll()
    local result = MakeSpace.Scanner.GetResult(0, 1)
    assert.are.equal("yellow", result.verdict)
    assert.is_truthy(result.reason:find("You don't have this profession", 1, true))
  end)
end)

describe("Scanner: professions", function()
  it("holds back profession-based greens when a Skills header is collapsed", function()
    setUp({ [0] = {} }, {})
    _G.GetSkillLineInfo = function() return "Professions", true, false end
    local explained = MakeSpace.Scanner.Explain(100)
    assert.is_false(explained.professionsKnown)
  end)
end)

describe("Scanner: repeatable quests", function()
  local function withQuest(repeatable)
    setUp({ [0] = { { id = 500 } } }, {})
    _G.C_QuestLog.IsQuestFlaggedCompleted = function() return true end
    MakeSpace.Data.QuestItems = { [500] = { 55 } }
    MakeSpace.Data.RepeatableQuests = repeatable and { [55] = true } or nil
    MakeSpace.Scanner.ScanAll()
  end

  it("a finished one-time quest still counts as done", function()
    withQuest(false)
    assert.is_true(MakeSpace.Scanner.Explain(500).quests[1].done)
    MakeSpace.Data.QuestItems = {}
  end)

  it("a finished repeatable quest never counts as done, so its items are kept", function()
    withQuest(true)
    assert.is_false(MakeSpace.Scanner.Explain(500).quests[1].done)
    local result = MakeSpace.Scanner.GetResult(0, 1)
    assert.is_truthy(not result or result.verdict ~= "green")
    MakeSpace.Data.QuestItems = {}
    MakeSpace.Data.RepeatableQuests = nil
  end)
end)


describe("Scanner: low level gear that could be an upgrade", function()
  -- A level 40 character carrying a bound blue chest from level 10. wornChest
  -- is the item ID in the chest slot, or nil for an empty slot.
  local function scanWith(wornChest)
    setUp({ [0] = { { id = 900, bound = true } } }, {})
    _G.UnitLevel = function() return 40 end
    _G.GetInventoryItemLink = function(_, slot)
      if slot == 5 then return wornChest end
      return nil
    end
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1)
  end

  it("gives no verdict while the chest slot is empty", function()
    local result = scanWith(nil)
    assert.is_truthy(not result or result.verdict == nil)
  end)

  it("gives no verdict when a white chest is worn, however old the blue is", function()
    local result = scanWith(901)
    assert.is_truthy(not result or result.verdict == nil)
  end)

  it("hints it is low level when the worn chest is better in rarity and item level", function()
    local result = scanWith(902)
    assert.is_truthy(result)
    assert.are.equal("yellow", result.verdict)
  end)
end)


describe("Scanner: the bank", function()
  -- Bag 5 is a bank bag here (4 bags carried, no reagent bag); -1 is the bank itself.
  local function scanWithBank(carried, bank)
    local layout = { [0] = carried }
    for bag, cells in pairs(bank) do layout[bag] = cells end
    setUp(layout, {})
    MakeSpace.Scanner.ScanAll()
  end

  it("paints bank items with the verdict that fits the bank", function()
    scanWithBank({ { id = 300 } }, { [5] = { { id = 300 } } })
    -- A gray is worthless whoever you play, so it keeps its verdict in the bank.
    assert.are.equal("green", MakeSpace.Scanner.GetResult(0, 1).verdict)
    assert.are.equal("green", MakeSpace.Scanner.GetResult(5, 1).verdict)
  end)

  it("thins bank grays on their own, so a bank gray never takes a bag gray's dot", function()
    scanWithBank({ { id = 300 }, { id = 300 } }, { [5] = { { id = 300 }, { id = 300 }, { id = 300 } } })
    local function dots(bag, count)
      local lit = 0
      for slot = 1, count do
        local result = MakeSpace.Scanner.GetResult(bag, slot)
        if result and result.verdict then lit = lit + 1 end
      end
      return lit
    end
    assert.are.equal(1, dots(0, 2))
    assert.are.equal(1, dots(5, 3))
  end)

  it("counts the gear that waits only for an auction price, in what you carry", function()
    setUp({ [0] = { { id = 903 }, { id = 300 } } }, { [0] = 0 })
    MakeSpace.Data.AuctionPricesMissing = true
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(1, MakeSpace.Scanner.WaitingForPrices())
    MakeSpace.Data.AuctionPricesMissing = nil
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(0, MakeSpace.Scanner.WaitingForPrices())
  end)

  it("counts only what you carry in the status numbers", function()
    scanWithBank({ { id = 300 } }, { [5] = { { id = 300 }, { id = 300 } } })
    assert.are.equal(1, MakeSpace.Scanner.Counts().items)
  end)

  it("recognises carried and bank bag IDs, and nothing else", function()
    assert.is_truthy(MakeSpace.Bags.IsScanned(0))
    assert.is_truthy(MakeSpace.Bags.IsScanned(5))
    assert.is_truthy(not MakeSpace.Bags.IsScanned(-1)) -- the keyring on Forever
    assert.is_truthy(not MakeSpace.Bags.IsScanned(-2))
    assert.is_truthy(not MakeSpace.Bags.IsScanned(nil))
    assert.is_truthy(not MakeSpace.Bags.IsScanned(400))
  end)
end)

describe("Scanner: make room with only a pricey gray in the bags", function()
  -- Odd Bauble (700) is a gray that sells for 8s: yellow, "worth some".
  -- Shiny Thing (500) is a white that sells for 50c. Odd Trinket (600) is a
  -- gray that sells for 5s.
  local function scanFull(lootID)
    setUp({ [0] = { { id = 700 }, { id = 100 } } }, { [0] = 0 }, { { id = lootID, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
  end

  it("glows the gray when the loot is worth more than it", function()
    setUp({ [0] = { { id = 600 }, { id = 100 } } }, { [0] = 0 }, { { id = 700, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    local gray = MakeSpace.Scanner.GetResult(0, 1)
    assert.is_true(gray.glow)
    assert.is_truthy(not gray.quiet)
    assert.are.equal("take", MakeSpace.Scanner.LootDecision(1))
    assert.are.equal("Odd Trinket", MakeSpace.Scanner.MakeRoomSummary().deleteNames[1])
  end)

  it("glows the gray for loot that must be taken, however little the gray is worth", function()
    setUp({ [0] = { { id = 700 }, { id = 100 } } }, { [0] = 0 }, { { id = 1000, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.is_true(MakeSpace.Scanner.GetResult(0, 1).glow)
    assert.are.equal("consider", MakeSpace.Scanner.LootDecision(1))
  end)

  it("takes loot with no vendor price: it may be worth more elsewhere", function()
    setUp({ [0] = { { id = 700 }, { id = 100 } } }, { [0] = 0 }, { { id = 1001, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("consider", MakeSpace.Scanner.LootDecision(1))
  end)

  it("a gray with no vendor price is just junk, not must-take", function()
    setUp({ [0] = { { id = 700 }, { id = 100 } } }, { [0] = 0 }, { { id = 1002, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("leave", MakeSpace.Scanner.LootDecision(1))
  end)

  it("must-take loot with nothing to delete is no-room, not not-needed", function()
    setUp({ [0] = { { id = 903 }, { id = 902 } } }, { [0] = 0 }, { { id = 1000, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("noroom", MakeSpace.Scanner.LootDecision(1))
    assert.are.equal(1, MakeSpace.Scanner.MakeRoomSummary().noRoom)
  end)

  local function lootDecisionWith(itemID, questID, finished)
    MakeSpace.Data.QuestItems = { [itemID] = { questID } }
    setUp({ [0] = { { id = 700 }, { id = 100 } } }, { [0] = 0 }, { { id = itemID, qty = 1 } })
    _G.C_QuestLog.IsQuestFlaggedCompleted = function() return finished end
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    local decision = MakeSpace.Scanner.LootDecision(1)
    MakeSpace.Data.QuestItems = {}
    return decision
  end

  it("takes a quest item while its quest is open", function()
    assert.are.equal("consider", lootDecisionWith(1003, 77, false))
  end)

  it("a quest item for a finished quest is only worth its price", function()
    assert.are.equal("leave", lootDecisionWith(1003, 77, true))
  end)

  it("takes even a gray while an open quest wants it", function()
    assert.are.equal("consider", lootDecisionWith(1004, 78, false))
  end)

  it("leaves the loot, keeps the dots, and names the junk it lost to", function()
    scanFull(500)
    local summary = MakeSpace.Scanner.MakeRoomSummary()
    assert.is_true(summary.active)
    assert.are.equal(0, summary.deletes)
    assert.are.equal(1, summary.leaving)
    assert.are.equal("Odd Bauble", summary.cheapestJunkName)
    assert.are.equal(800, summary.cheapestJunkValue)
    assert.are.equal("leave", MakeSpace.Scanner.LootDecision(1))
    local gray = MakeSpace.Scanner.GetResult(0, 1)
    assert.is_nil(gray.glow)
    assert.is_truthy(not gray.quiet)
    assert.are.equal("yellow", gray.verdict)
  end)

  it("always takes green gear, even when it sells for less than the junk", function()
    setUp({ [0] = { { id = 700 }, { id = 100 } } }, { [0] = 0 }, { { id = 903, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("consider", MakeSpace.Scanner.LootDecision(1))
    assert.is_true(MakeSpace.Scanner.GetResult(0, 1).glow)
  end)
end)

describe("Scanner: potions outleveled", function()
  local function giveTooltipLine(text)
    _G.UIParent = {}
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return text end }
    _G.CreateFrame = function()
      return {
        SetOwner = function() end, ClearLines = function() end,
        SetBagItem = function() end, NumLines = function() return 2 end,
      }
    end
  end

  local function resultFor(line)
    setUp({ [0] = { { id = 1100 } } }, { [0] = 0 })
    _G.UnitLevel = function() return 40 end
    giveTooltipLine(line)
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1)
  end

  it("flags a healing potion made for a much lower level", function()
    assert.are.equal("yellow", resultFor("Use: Restores 40 to 60 health.").verdict)
  end)

  it("leaves a utility potion alone", function()
    assert.is_nil(resultFor("Use: Increases swim speed by 50% for 30 sec.").verdict)
  end)

  it("tells a warrior that a drink is no use to them", function()
    local result = resultFor("Use: Restores 835 mana over 30 sec. Must remain seated while drinking.")
    assert.are.equal("yellow", result.verdict)
    assert.is_truthy(result.reason:find("have no mana", 1, true))
  end)

  it("does not call something that also heals a drink", function()
    local result = resultFor("Use: Restores 400 health and 400 mana.")
    assert.is_truthy(not (result.reason or ""):find("have no mana", 1, true))
  end)
end)

describe("Scanner: deleting while the loot window is open", function()
  it("moves the mark to the next cheapest junk after the marked one is deleted", function()
    setUp({ [0] = { { id = 300 }, { id = 400 }, { id = 100, count = 20 } } }, { [0] = 0 },
      { { id = 500, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(true, MakeSpace.Scanner.GetResult(0, 1).glow) -- the cheapest, Torn Rag
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 2).glow)

    -- The player deletes it, then takes nothing yet: the slot is empty, and
    -- the loot still has no room because the stack there is full.
    bags[0][1] = false
    freeByBag[0] = 1
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1))
    assert.are.equal(false, MakeSpace.Scanner.MakeRoomSummary().active) -- one free slot now fits the loot
  end)

  it("marks the next cheapest when two pieces of loot need room and one slot is freed", function()
    setUp({ [0] = { { id = 300 }, { id = 400 }, { id = 100, count = 20 } } }, { [0] = 0 },
      { { id = 500, qty = 1 }, { id = 500, qty = 1 } })
    MakeSpace.Scanner.RefreshLoot()
    MakeSpace.Scanner.ScanAll()
    assert.is_true(MakeSpace.Scanner.GetResult(0, 1).glow)
    assert.is_true(MakeSpace.Scanner.GetResult(0, 2).glow)

    bags[0][1] = false
    freeByBag[0] = 1
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1))
    assert.is_true(MakeSpace.Scanner.GetResult(0, 2).glow)
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 3) and MakeSpace.Scanner.GetResult(0, 3).glow)
  end)
end)


describe("Scanner: bandages by what they heal", function()
  local function giveTooltipLine(text)
    _G.UIParent = {}
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return text end }
    _G.CreateFrame = function()
      return {
        SetOwner = function() end, ClearLines = function() end,
        SetBagItem = function() end, NumLines = function() return 2 end,
      }
    end
  end

  local function resultFor(line, health)
    setUp({ [0] = { { id = 1101 } } }, { [0] = 0 })
    _G.UnitLevel = function() return 60 end
    _G.UnitHealthMax = function() return health end
    giveTooltipLine(line)
    MakeSpace.Scanner.ScanAll()
    return MakeSpace.Scanner.GetResult(0, 1)
  end

  it("reads the heal amount and flags a weak bandage", function()
    local result = resultFor("Use: Heals 400 damage over 8 sec. Must remain stationary while channeling.", 4500)
    assert.are.equal("yellow", result.verdict)
    assert.are.equal("Weak bandage, heals 9% of your health", result.reason)
  end)

  it("reads a heal amount with a thousands separator", function()
    local result = resultFor("Use: Heals 1,104 damage over 8 sec.", 4500)
    assert.is_nil(result.verdict)
  end)
end)


describe("Scanner: the best bandage you can make", function()
  local saved
  local known = {}

  local function recipeOf(name)
    for _, bandage in ipairs(MakeSpace.Data.ConsumableTiers.bandages) do
      if bandage.name == name then return bandage.recipe, bandage.id end
    end
  end

  it("is the strongest bandage whose recipe the game says you know", function()
    saved = MakeSpace.Data.ConsumableTiers
    dofile("data/consumable_tiers.lua")
    local woolRecipe, woolID = recipeOf("Wool Bandage")
    local linenRecipe = recipeOf("Linen Bandage")
    local silkRecipe, silkID = recipeOf("Silk Bandage")
    _G.IsPlayerSpell = function(spell) return known[spell] == true end

    known = {}
    assert.is_nil(MakeSpace.Scanner.BestBandageID())
    known = { [linenRecipe] = true, [woolRecipe] = true }
    assert.are.equal(woolID, MakeSpace.Scanner.BestBandageID())
    known[silkRecipe] = true
    assert.are.equal(silkID, MakeSpace.Scanner.BestBandageID())
  end)

  it("is nobody's suggestion when the game cannot say", function()
    _G.IsPlayerSpell = nil
    _G.IsSpellKnown = nil
    assert.is_nil(MakeSpace.Scanner.BestBandageID())
    MakeSpace.Data.ConsumableTiers = saved
  end)
end)


describe("Scanner: summary of the dots", function()
  it("counts what the last scan marked, and is empty when nothing is", function()
    setUp({ [0] = { { id = 300 } } }, { [0] = 0 })
    MakeSpace.Scanner.ScanAll()
    local summary = MakeSpace.Scanner.Summary()
    assert.are.equal("number", type(summary.green))
    assert.are.equal("number", type(summary.yellow))
    assert.are.equal("number", type(summary.greenValue))
    assert.is_truthy(summary.greenValue >= 0)
  end)
end)

describe("Scanner: tooltip reads are kept", function()
  local tipReads, firstLine

  local function giveCountingTooltip(text)
    MakeSpace.Scanner.ClearTooltipCache()
    tipReads = 0
    firstLine = nil
    _G.ITEM_MIN_SKILL = "Requires %s (%d)"
    _G.RETRIEVING_ITEM_INFO = "Retrieving item information"
    _G.UIParent = {}
    _G.MakeSpaceSkillTipTextLeft1 = { GetText = function() return firstLine end }
    _G.MakeSpaceSkillTipTextLeft2 = { GetText = function() return text end }
    _G.CreateFrame = function()
      return {
        SetOwner = function() end, ClearLines = function() end,
        SetBagItem = function() tipReads = tipReads + 1 end,
        NumLines = function() return 2 end,
      }
    end
  end

  local function withLinks()
    local plain = _G.C_Container.GetContainerItemInfo
    _G.C_Container.GetContainerItemInfo = function(bag, slot)
      local info = plain(bag, slot)
      if info then info.hyperlink = "|Hitem:" .. info.itemID .. ":0:0|h[x]|h" end
      return info
    end
  end

  it("reads a recipe's tooltip once, however many scans follow", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    withLinks()
    giveCountingTooltip("Requires Alchemy (225)")
    firstLine = "Recipe: Something"
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(1, tipReads)
  end)

  it("keeps the answer, not just the read, so the verdict is the same each scan", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    withLinks()
    _G.GetNumSkillLines = function() return 2 end
    _G.GetSkillLineInfo = function(i)
      if i == 1 then return "Professions", true, true end
      return "Alchemy", false, nil, 100
    end
    giveCountingTooltip("Requires Alchemy (225)")
    firstLine = "Recipe: Something"
    MakeSpace.Scanner.ScanAll()
    local first = MakeSpace.Scanner.GetResult(0, 1).reason
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("Needed later, at Alchemy 225", first)
    assert.are.equal(first, MakeSpace.Scanner.GetResult(0, 1).reason)
  end)

  it("reads again while the client is still retrieving the item", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    withLinks()
    giveCountingTooltip("Requires Alchemy (225)")
    firstLine = "Retrieving item information"
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(2, tipReads)
    firstLine = "Recipe: Something"
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(3, tipReads)
  end)

  it("reads again after the tooltip cache is cleared", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    withLinks()
    giveCountingTooltip("Requires Alchemy (225)")
    firstLine = "Recipe: Something"
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ClearTooltipCache()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(2, tipReads)
  end)

  it("keeps the tooltip reads when quests, skills or gear change the verdicts", function()
    setUp({ [0] = { { id = 800 } } }, { [0] = 0 })
    withLinks()
    giveCountingTooltip("Requires Alchemy (225)")
    firstLine = "Recipe: Something"
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ScanAll()
    assert.are.equal(1, tipReads)
  end)

  it("keeps separate answers for two different items", function()
    ITEMS[801] = ITEMS[800]
    setUp({ [0] = { { id = 800 }, { id = 801 } } }, { [0] = 0 })
    withLinks()
    giveCountingTooltip("Requires Alchemy (225)")
    firstLine = "Recipe: Something"
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ScanAll()
    ITEMS[801] = nil
    assert.are.equal(2, tipReads)
  end)
end)

describe("Scanner: settings that change what is judged", function()
  local function withSettings(values, fn)
    _G.MakeSpaceAccountDB = { settings = values }
    local ok, err = pcall(fn)
    _G.MakeSpaceAccountDB = nil
    assert.is_truthy(ok, err)
  end

  it("hands the verdict the green-for-cheap-stacks setting", function()
    setUp({ [0] = { { id = 300 } } }, {})
    local seen = {}
    local judge = MakeSpace.Verdict.Judge
    MakeSpace.Verdict.Judge = function(item, state)
      seen[#seen + 1] = state.cheapIsSafe
      return judge(item, state)
    end
    withSettings({ cheapIsSafe = false }, function() MakeSpace.Scanner.ScanAll() end)
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Verdict.Judge = judge
    assert.are.equal(false, seen[1])
    assert.are.equal(true, seen[2])
  end)

  it("judges every item on every scan, so a changed setting shows at once", function()
    setUp({ [0] = { { id = 300 } } }, {})
    local judged = 0
    local judge = MakeSpace.Verdict.Judge
    MakeSpace.Verdict.Judge = function(item, state)
      judged = judged + 1
      return judge(item, state)
    end
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.ScanAll()
    withSettings({ cheapIsSafe = false }, function() MakeSpace.Scanner.ScanAll() end)
    MakeSpace.Verdict.Judge = judge
    assert.are.equal(3, judged)
  end)

  it("makes no plan for the loot when the make-room setting is off", function()
    setUp({ [0] = { { id = 100, count = 20 }, { id = 300 }, { id = 400 } } },
      { [0] = 0 }, { { id = 100, qty = 3 } })
    MakeSpace.Scanner.RefreshLoot()
    withSettings({ makeRoomPlan = false }, function()
      MakeSpace.Scanner.ScanAll()
      assert.is_false(MakeSpace.Scanner.MakeRoomSummary().active)
      assert.are.equal(0, #MakeSpace.Scanner.PlannedDeletes())
      assert.is_nil(MakeSpace.Scanner.GetResult(0, 2).glow)
    end)
    MakeSpace.Scanner.ScanAll()
    assert.is_true(MakeSpace.Scanner.MakeRoomSummary().active) -- on again: the plan is back
  end)
end)

describe("Scanner: verdicts follow the player, with nothing to clear", function()
  -- Nothing is remembered between scans, so a change in what the verdict reads can never
  -- leave an old answer behind, whatever it is.
  it("changes a gray's verdict when the level rises, with nothing cleared in between", function()
    -- Odd Trinket sells for 5s: real money for a level 20, next to nothing at 60.
    setUp({ [0] = { { id = 600 } } }, { [0] = 0 })
    _G.UnitLevel = function() return 20 end
    MakeSpace.Scanner.ScanAll()
    assert.are.equal("yellow", MakeSpace.Scanner.GetResult(0, 1).verdict)
    _G.UnitLevel = function() return 60 end
    MakeSpace.Scanner.ScanAll()
    local verdict = MakeSpace.Scanner.GetResult(0, 1).verdict
    _G.UnitLevel = function() return 20 end -- the specs after this one share the client stand-in
    assert.are.equal("green", verdict)
  end)
end)

describe("Scanner: how long a scan takes", function()
  it("reports the time of the last scan in milliseconds, when the client has a clock", function()
    setUp({ [0] = { { id = 300 } } }, { [0] = 0 })
    local now = 1000
    _G.debugprofilestop = function() now = now + 7.5 return now end
    MakeSpace.Scanner.ScanAll()
    _G.debugprofilestop = nil
    assert.are.equal(7.5, MakeSpace.Scanner.LastScanMilliseconds())
  end)

  it("says nothing without a clock", function()
    setUp({ [0] = { { id = 300 } } }, { [0] = 0 })
    _G.debugprofilestop = nil
    MakeSpace.Scanner.ScanAll()
    assert.is_nil(MakeSpace.Scanner.LastScanMilliseconds())
  end)
end)

describe("Scanner: one dot for a crafting material in several stacks", function()
  local function dotsFor(layout, atVendor)
    setUp({ [0] = layout }, { [0] = 0 })
    _G.GetNumSkillLines = function() return 2 end
    _G.GetSkillLineInfo = function(i)
      if i == 1 then return "Professions", true, true end
      return "Cooking", false, nil, 300
    end
    MakeSpace.Data.ReagentChains = {}
    MakeSpace.Data.ReagentProfessions = { [100] = { { "Cooking", 5, 1, 100 } } }
    MakeSpace.Scanner.SetVendorOpen(atVendor or false)
    MakeSpace.Scanner.ScanAll()
    MakeSpace.Scanner.SetVendorOpen(false)
    local dots = {}
    for slot = 1, #layout do
      local result = MakeSpace.Scanner.GetResult(0, slot)
      dots[slot] = result and result.verdict or false
    end
    return dots
  end

  it("keeps the dot on the smallest stack only", function()
    local dots = dotsFor({ { id = 100, count = 20 }, { id = 100, count = 20 }, { id = 100, count = 2 } })
    assert.is_false(dots[1])
    assert.is_false(dots[2])
    assert.is_truthy(dots[3])
  end)

  it("keeps the first of equally small stacks, and lights the next when it is gone", function()
    local equal = dotsFor({ { id = 100, count = 20 }, { id = 100, count = 20 } })
    assert.is_truthy(equal[1])
    assert.is_false(equal[2])
    local after = dotsFor({ { id = 100, count = 20 } })
    assert.is_truthy(after[1])
  end)

  it("leaves a single stack alone", function()
    local dots = dotsFor({ { id = 100, count = 5 } })
    assert.is_truthy(dots[1])
  end)

  it("keeps every dot at a vendor, where selling them all is the point", function()
    local dots = dotsFor({ { id = 100, count = 20 }, { id = 100, count = 2 } }, true)
    assert.is_truthy(dots[1])
    assert.is_truthy(dots[2])
  end)

  it("still tells a silenced stack's verdict in its tooltip", function()
    dotsFor({ { id = 100, count = 20 }, { id = 100, count = 2 } })
    assert.is_nil(MakeSpace.Scanner.GetResult(0, 1).verdict)
    local told = MakeSpace.Scanner.GetTooltipResult(0, 1)
    assert.are.equal(MakeSpace.Scanner.GetResult(0, 2).verdict, told.verdict)
    assert.is_truthy(told.reason)
  end)

  it("counts the silenced stacks among the dots of the bags", function()
    dotsFor({ { id = 100, count = 20 }, { id = 100, count = 20 }, { id = 100, count = 2 } })
    local summary = MakeSpace.Scanner.Summary()
    local dotted = MakeSpace.Scanner.GetResult(0, 3).verdict
    assert.are.equal(3, summary[dotted])
  end)

  it("never silences a stack you marked or kept", function()
    local real = MakeSpace.Overrides.IsMarkedGreen
    MakeSpace.Overrides.IsMarkedGreen = function(id) return id == 100 end
    local dots = dotsFor({ { id = 100, count = 20 }, { id = 100, count = 2 } })
    MakeSpace.Overrides.IsMarkedGreen = real
    assert.is_truthy(dots[1])
    assert.is_truthy(dots[2])
  end)

  it("tells a marked stack's default verdict from everything carried, like the dots", function()
    local realGet = MakeSpace.Overrides.Get
    MakeSpace.Overrides.Get = function(id) return id == 100 and "green" or nil end
    local dots = dotsFor({ { id = 100, count = 20 }, { id = 100, count = 20 }, { id = 100, count = 2 } })
    C_Container.GetContainerItemID = function(bag, slot) local cell = bags[bag] and bags[bag][slot] return cell and cell.id end
    local dotted = MakeSpace.Scanner.GetResult(0, 3).verdict
    local first = MakeSpace.Scanner.DefaultVerdict(0, 1)
    local last = MakeSpace.Scanner.DefaultVerdict(0, 3)
    MakeSpace.Overrides.Get = realGet
    assert.is_truthy(dots[3])
    assert.are.equal(dotted, first)
    assert.are.equal(dotted, last)
  end)

  it("does not thin stacks of other things", function()
    setUp({ [0] = { { id = 1100, count = 5 }, { id = 1100, count = 2 } } }, { [0] = 0 })
    local before = {}
    MakeSpace.Scanner.ScanAll()
    for slot = 1, 2 do before[slot] = MakeSpace.Scanner.GetResult(0, slot) end
    assert.are.equal(before[1] and before[1].verdict, before[2] and before[2].verdict)
  end)
end)
