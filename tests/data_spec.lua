-- MakeSpace: sanity checks on the shipped data files.
--
-- A bad regeneration (an API that changed shape, a half-written file) should
-- fail here, not in a player's bags. Counts are floors, far below the real
-- sizes: they catch "empty" or "tiny", not normal changes between builds.

MakeSpace = nil
local DATA_FILES = {
  "reagent_professions", "reagent_chains", "vendor_reagents", "class_reagents",
  "quest_items", "mana_consumables", "protected_items", "auction_prices_us_alliance", "auction_prices_us_horde",
  "auction_prices_eu_alliance", "auction_prices_eu_horde", "library_books", "quest_availability", "consumable_tiers",
  "weapon_skills", "locked_items", "read_only_items", "mage_scrolls", "dungeon_items",
}
for _, file in ipairs(DATA_FILES) do
  dofile("data/" .. file .. ".lua")
end
dofile("src/notes.lua") -- for the one-line limit the data texts are held to
local Data = MakeSpace.Data

-- Price data is kept per market ("eu.Horde"). A data file made before that has
-- the three tables at the top, and counts as one market.
local function markets()
  local found = {}
  if Data.AuctionMarkets then
    for name, market in pairs(Data.AuctionMarkets) do
      found[#found + 1] = { name = name, Ceiling = market.Ceiling, Variant = market.Variant, AboveCap = market.AboveCap }
    end
  else
    found[1] = { name = "(single table)", Ceiling = Data.AuctionPriceCeiling,
      Variant = Data.AuctionVariantCeiling, AboveCap = Data.AuctionAboveCap }
  end
  return found
end

local function count(tbl)
  local n = 0
  for _ in pairs(tbl or {}) do n = n + 1 end
  return n
end

describe("Data files: sizes", function()
  it("the big tables are not empty or tiny", function()
    assert.is_truthy(count(Data.ReagentProfessions) >= 400)
    assert.is_truthy(count(Data.QuestItems) >= 1000)
    assert.is_truthy(count(Data.QuestInfo) >= 1000)
    assert.is_truthy(count(Data.VendorReagents) >= 10)
    assert.is_truthy(count(Data.ClassReagents) >= 5)
    assert.is_truthy(count(Data.ManaOnlyConsumables) >= 5)
    assert.is_truthy(count(Data.MageScrolls) >= 10)
    assert.is_truthy(count(Data.DungeonItems) >= 1)
    assert.is_truthy(count(Data.LibraryBooks) >= 30)
    for _, market in ipairs(markets()) do
      assert.is_truthy(count(market.Ceiling) >= 100)
    end
  end)
end)

describe("Data files: shape", function()
  it("mage scrolls are item IDs with a name, and a dungeon item names where it drops", function()
    for id, name in pairs(Data.MageScrolls) do
      assert.are.equal("number", type(id))
      assert.is_truthy(name:find("^Scroll: "), name)
    end
    for id, entry in pairs(Data.DungeonItems) do
      assert.are.equal("number", type(id))
      assert.are.equal("string", type(entry.where))
      -- the hint says "Drops again in <where>" on one line
      assert.is_truthy(#entry.where > 0 and #entry.where <= 30, entry.where)
    end
  end)

  it("reagent_professions rows are { profession, recipes, min, max, green }", function()
    for id, rows in pairs(Data.ReagentProfessions) do
      assert.are.equal("number", type(id))
      assert.is_truthy(#rows >= 1)
      for _, row in ipairs(rows) do
        assert.are.equal("string", type(row[1]))
        assert.are.equal("number", type(row[2]))
        assert.are.equal("number", type(row[3]))
        assert.are.equal("number", type(row[4]))
        assert.is_truthy(row[3] <= row[4])
        -- the green point is optional in older data, and never before the best recipe
        if row[5] and row[5] > 0 then assert.is_truthy(row[5] >= row[4]) end
      end
    end
  end)

  it("reagent_chains, when generated, has { profession, min, max, green } rows", function()
    for _, table_ in ipairs({ Data.ReagentChains or {}, Data.ReagentChainsNear or {} }) do
    for id, rows in pairs(table_) do
      assert.are.equal("number", type(id))
      for _, row in ipairs(rows) do
        assert.are.equal("string", type(row[1]))
        assert.are.equal("number", type(row[2]))
        assert.are.equal("number", type(row[3]))
        assert.is_truthy(row[2] <= row[3])
        if row[4] and row[4] > 0 then assert.is_truthy(row[4] >= row[3]) end
      end
    end
    end
  end)

  it("every one-step chain is also in the full chains", function()
    for id in pairs(Data.ReagentChainsNear or {}) do
      assert.is_truthy((Data.ReagentChains or {})[id])
    end
  end)

  it("weapon_skills lists the nine classes' real access, and every weapon type has some class", function()
    local known = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true,
                    SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true }
    for _, table_ in ipairs({ Data.WeaponClasses, Data.AmmoClasses }) do
      local count = 0
      for subClassID, classes in pairs(table_) do
        assert.are.equal("number", type(subClassID))
        local any = false
        for name in pairs(classes) do
          assert.is_truthy(known[name])
          any = true
        end
        assert.is_truthy(any)
        count = count + 1
      end
      assert.is_truthy(count >= 2)
    end
    -- Forever's own data: rogues use axes, priests never do.
    assert.is_truthy(Data.WeaponClasses[0].ROGUE)
    assert.is_nil(Data.WeaponClasses[0].PRIEST)
    assert.is_nil(Data.AmmoClasses[2].MAGE)
  end)

  it("library books are item IDs that the quest data also knows", function()
    for id, flag in pairs(Data.LibraryBooks) do
      assert.are.equal("number", type(id))
      assert.is_true(flag)
      assert.is_truthy(Data.QuestItems[id] ~= nil)
    end
  end)

  it("required levels are whole levels for quests the quest data describes", function()
    local count = 0
    for id, level in pairs(Data.QuestRequiredLevels) do
      count = count + 1
      assert.are.equal("number", type(id))
      assert.is_truthy(level >= 11 and level <= 70)
      assert.is_truthy(Data.QuestInfo[id] ~= nil)
    end
    assert.is_truthy(count >= 500)
  end)

  it("Vibrant Plumes opens at level 30 although the quest is level 60, and is a Faire quest", function()
    assert.are.equal(60, Data.QuestInfo[7902][1])
    assert.are.equal(30, Data.QuestRequiredLevels[7902])
    assert.are.equal("Darkmoon Faire", Data.QuestEvents[7902])
  end)

  it("event quests are named and known to the quest data", function()
    local count = 0
    for id, name in pairs(Data.QuestEvents) do
      count = count + 1
      assert.are.equal("string", type(name))
      assert.is_truthy(Data.QuestInfo[id] ~= nil)
    end
    assert.is_truthy(count >= 50)
  end)

  it("auction ceilings are positive numbers", function()
    for _, market in ipairs(markets()) do
      for id, ceiling in pairs(market.Ceiling) do
        assert.are.equal("number", type(id))
        assert.is_truthy(type(ceiling) == "number" and ceiling > 0)
      end
    end
  end)

  it("every market is a region and a faction, with its three tables", function()
    for name, market in pairs(Data.AuctionMarkets or {}) do
      assert.is_truthy(name:match("^%l%l%.%u%l+$") ~= nil)
      assert.are.equal("table", type(market.Ceiling))
      assert.are.equal("table", type(market.Variant))
      assert.are.equal("table", type(market.AboveCap))
    end
  end)

  it("auction versions are keyed by sorted bonus ids with positive ceilings", function()
    for _, market in ipairs(markets()) do
      for id, versions in pairs(market.Variant or {}) do
        assert.are.equal("number", type(id))
        for key, ceiling in pairs(versions) do
          assert.is_truthy(type(key) == "string" and key:match("^%d+[%d%-]*$") ~= nil)
          assert.is_truthy(type(ceiling) == "number" and ceiling > 0)
        end
      end
    end
  end)

  it("class reagents name their classes and a verdict", function()
    for id, reagent in pairs(Data.ClassReagents) do
      assert.is_truthy(type(reagent.classes) == "table" and next(reagent.classes) ~= nil)
      assert.is_truthy(reagent.verdict == "green" or reagent.verdict == "yellow")
    end
  end)

  it("quest items point at quests the quest table knows", function()
    local missing = 0
    for _, quests in pairs(Data.QuestItems) do
      for _, questID in ipairs(quests) do
        if not Data.QuestInfo[questID] then missing = missing + 1 end
      end
    end
    assert.is_truthy(missing <= count(Data.QuestInfo) * 0.01)
  end)
end)

describe("Data files: auction prices above the cap", function()
  it("an item over the cap has no price, and every mark is true", function()
    -- The table is absent in data made before it existed, which is fine.
    for _, market in ipairs(markets()) do
      for id, flag in pairs(market.AboveCap or {}) do
        assert.are.equal("number", type(id))
        assert.is_true(flag)
        assert.is_nil(market.Ceiling[id])
      end
    end
  end)
end)

describe("Data files: auction price date", function()
  it("is a YYYY-MM-DD day when the data has one", function()
    if Data.AuctionPricesDate then
      assert.is_truthy(Data.AuctionPricesDate:match("^%d%d%d%d%-%d%d%-%d%d$"))
    end
  end)
end)


describe("ProtectedItems", function()
  it("holds only item IDs with a short note, so the tooltip stays narrow", function()
    local count = 0
    for id, note in pairs(MakeSpace.Data.ProtectedItems) do
      count = count + 1
      assert.are.equal("number", type(id))
      assert.are.equal("string", type(note))
      assert.is_truthy(#note > 0 and #note <= 62)
    end
    assert.is_truthy(count > 0)
  end)
end)


describe("ReadOnlyItems", function()
  it("holds only item IDs with a short reason, and none a quest still asks for", function()
    local count = 0
    for id, reason in pairs(MakeSpace.Data.ReadOnlyItems) do
      count = count + 1
      assert.are.equal("number", type(id))
      assert.are.equal("string", type(reason))
      assert.is_truthy(#reason > 0 and #reason <= 45)
      assert.is_nil(MakeSpace.Data.QuestItems[id])
    end
    assert.is_truthy(count > 0)
  end)
end)


describe("Crystal Pylon User's Manual", function()
  it("is tied to Making Sense of It, so the quest decides when it is spare", function()
    local quests = MakeSpace.Data.QuestItems[11482]
    assert.is_truthy(quests)
    assert.are.equal(1, #quests)
    assert.are.equal(4321, quests[1])
    assert.are.equal("Making Sense of It", MakeSpace.Data.QuestInfo[4321][3])
  end)

  it("is no longer a read-only item, which a quest may not own", function()
    assert.is_nil(MakeSpace.Data.ReadOnlyItems[11482])
  end)
end)


describe("ProtectedItems: artisan crates", function()
  it("covers every Waylaid Crate and the Sealed Artisan Crate you turn in", function()
    local ids = { 248549, 248682, 248699, 248702, 248713, 248768, 248773, 248778 }
    local missing = {}
    for _, id in ipairs(ids) do
      if not MakeSpace.Data.ProtectedItems[id] then missing[#missing + 1] = id end
    end
    assert.are.equal("", table.concat(missing, " "))
  end)

  it("keeps each crate note to one tooltip line", function()
    local long = {}
    for _, id in ipairs({ 248549, 248682, 248699, 248702, 248713, 248768, 248773, 248778 }) do
      local note = MakeSpace.Data.ProtectedItems[id]
      if note and #note > MakeSpace.Notes.LINE_MAX then long[#long + 1] = id end
    end
    assert.are.equal("", table.concat(long, " "))
  end)

  it("tells the Sealed Artisan Crate apart from the Waylaid Crate", function()
    assert.are.equal("Turn in for recipe currency", MakeSpace.Data.ProtectedItems[248768])
    assert.is_truthy(MakeSpace.Data.ProtectedItems[248549]:find("Fill with crafted goods", 1, true))
  end)
end)


describe("ConsumableTiers", function()
  local tiers = MakeSpace.Data.ConsumableTiers

  it("has a healing and a mana line of at least four tiers, weakest first", function()
    for _, key in ipairs({ "health", "mana" }) do
      local line = tiers.potions[key]
      assert.is_truthy(#line >= 4)
      local lastLevel = 0
      for _, tier in ipairs(line) do
        assert.are.equal("string", type(tier.name))
        assert.is_truthy(tier.level >= lastLevel)
        lastLevel = tier.level
        assert.is_truthy(#tier.ids >= 1)
        for _, id in ipairs(tier.ids) do assert.are.equal("number", type(id)) end
      end
    end
  end)

  it("lists the classic potions in their tiers", function()
    local function tierOf(line, id)
      for _, tier in ipairs(tiers.potions[line]) do
        for _, itemID in ipairs(tier.ids) do if itemID == id then return tier.name end end
      end
    end
    assert.are.equal("Superior Healing Potion", tierOf("health", 3928))
    assert.are.equal("Major Healing Potion", tierOf("health", 13446))
    assert.are.equal("Major Mana Potion", tierOf("mana", 13444))
  end)

  it("gives every potion ID to one tier only", function()
    local seen = {}
    for _, line in pairs(tiers.potions) do
      for _, tier in ipairs(line) do
        for _, id in ipairs(tier.ids) do
          assert.is_nil(seen[id])
          seen[id] = true
        end
      end
    end
  end)

  it("has the bandages in order, each with the recipe that makes it", function()
    assert.is_truthy(#tiers.bandages >= 6)
    assert.are.equal("Linen Bandage", tiers.bandages[1].name)
    for _, bandage in ipairs(tiers.bandages) do
      assert.are.equal("number", type(bandage.id))
      assert.are.equal("number", type(bandage.recipe))
    end
  end)
end)
