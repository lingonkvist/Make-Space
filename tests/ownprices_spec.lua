-- MakeSpace: the player's own scan as the addon's price source.

MakeSpace = nil
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/scan.lua")

local DAY = 86400
local NOW = 100 * DAY

local function db(scanTime, market)
  local store = {}
  MakeSpace.Scan.Store(store, market or "eu.PvE", "Horde", {
    Ceiling = { [10] = 500 }, Variant = { [20] = { ["12751"] = 900 } }, AboveCap = { [30] = true },
    Lone = { [40] = 70 }, stats = { items = 1 },
  }, { time = scanTime, date = "2026-12-08" })
  return store
end

describe("Auction: where an item's price comes from", function()
  local function setup(data)
    MakeSpace.Data = data
    MakeSpace.Verdict = MakeSpace.Verdict or { FormatMoney = tostring }
  end

  it("names the addon whose fresh price is used, else your scan, else none", function()
    setup({ AuctionPriceCeiling = { [10] = 500 } })
    local A = MakeSpace.Auction
    assert.are.equal("auctionator", A.PriceSourceOf({ id = 10, livePrice = 480, liveSource = "auctionator" }))
    assert.are.equal("tsm", A.PriceSourceOf({ id = 10, livePrice = 480, liveSource = "tsm" }))
    assert.are.equal("scan", A.PriceSourceOf({ id = 10 }))
    assert.are.equal("none", A.PriceSourceOf({ id = 11 }))
    -- a lowball live price is ignored, so the scan is what is used
    assert.are.equal("scan", A.PriceSourceOf({ id = 10, livePrice = 100, liveSource = "auctionator" }))
    MakeSpace.Data = nil
  end)

  it("reads versioned gear from the scan only, and leaves out what cannot be sold", function()
    setup({ AuctionVariantCeiling = { [20] = { ["12751"] = 900 } } })
    local A = MakeSpace.Auction
    assert.are.equal("scan", A.PriceSourceOf({ id = 20, bonusKey = "12751", versionKey = "12751", livePrice = 50, liveSource = "auctionator" }))
    assert.is_nil(A.PriceSourceOf({ id = 10, isBound = true }))
    MakeSpace.Data = nil
  end)

  it("counts each item once however many stacks there are", function()
    setup({ AuctionPriceCeiling = { [10] = 500, [13] = 500 } })
    local counts = MakeSpace.Auction.TallySources({
      { id = 10 }, { id = 10 }, { id = 13, livePrice = 480, liveSource = "tsm" }, { id = 11 },
      { id = 12, isBound = true },
    })
    assert.are.equal(1, counts.scan)
    assert.are.equal(1, counts.tsm)
    assert.are.equal(1, counts.none)
    assert.are.equal(0, counts.auctionator)
    MakeSpace.Data = nil
  end)
end)

describe("Scan: when a scan may be used", function()
  it("is used while it is at most a week old", function()
    local scan, age = MakeSpace.Scan.Usable(db(NOW - 7 * DAY), "eu.PvE", "Horde", NOW)
    assert.is_truthy(scan)
    assert.are.equal(7, age)
  end)

  it("is ignored once it is older than a week", function()
    local scan, why = MakeSpace.Scan.Usable(db(NOW - 8 * DAY), "eu.PvE", "Horde", NOW)
    assert.is_nil(scan)
    assert.is_truthy(why:find("older than 7 days", 1, true))
  end)

  it("is ignored when the market has an unknown part", function()
    assert.is_nil(MakeSpace.Scan.Usable(db(NOW, "eu.unknown"), "eu.unknown", "Horde", NOW))
    assert.is_nil(MakeSpace.Scan.Usable(db(NOW, "unknown.PvE"), "unknown.PvE", "Horde", NOW))
  end)

  it("is ignored without a time or without a scan of this faction", function()
    assert.is_nil(MakeSpace.Scan.Usable(db(nil), "eu.PvE", "Horde", NOW))
    assert.is_nil(MakeSpace.Scan.Usable(db(NOW), "eu.PvE", "Alliance", NOW))
    assert.is_nil(MakeSpace.Scan.Usable(db(NOW), "eu.PvP", "Horde", NOW))
    assert.is_nil(MakeSpace.Scan.Usable(db(NOW), "eu.PvE", "Horde", nil))
  end)

  it("is not trusted from the future", function()
    assert.is_nil(MakeSpace.Scan.Usable(db(NOW + 3 * DAY), "eu.PvE", "Horde", NOW))
  end)
end)

describe("Scan: putting the scan in place", function()
  local function data()
    return { AuctionPriceCeiling = { [1] = 111 }, AuctionVariantCeiling = {}, AuctionAboveCap = {},
             AuctionPricesMissing = true }
  end

  it("replaces the price tables and says where they came from", function()
    local d = data()
    assert.are.equal(true, MakeSpace.Scan.UseOwnPrices(d, db(NOW - DAY), "eu.PvE", "Horde", NOW))
    assert.are.equal(500, d.AuctionPriceCeiling[10])
    assert.are.equal(70, d.AuctionLone[40])
    assert.is_nil(d.AuctionPriceCeiling[1])
    assert.are.equal(900, d.AuctionVariantCeiling[20]["12751"])
    assert.are.equal(true, d.AuctionFromScan)
    assert.is_nil(d.AuctionPricesMissing)
    assert.are.equal(NOW - DAY, d.AuctionScanTime)
  end)

  it("does not use a scan made another way, as every scan before 0.9.2 was", function()
    local old = db(NOW - DAY)
    old.scans["eu.PvE.Horde"].method = nil
    local d = data()
    assert.are.equal(false, MakeSpace.Scan.UseOwnPrices(d, old, "eu.PvE", "Horde", NOW))
    local _, why = MakeSpace.Scan.Usable(old, "eu.PvE", "Horde", NOW)
    assert.is_truthy(why:find("older version of Make Space", 1, true))
    assert.are.equal(true, d.AuctionPricesMissing)
  end)

  it("uses no prices when the scan is too old", function()
    local d = data()
    assert.are.equal(false, MakeSpace.Scan.UseOwnPrices(d, db(NOW - 9 * DAY), "eu.PvE", "Horde", NOW))
    assert.is_nil(d.AuctionPriceCeiling)
    assert.is_nil(d.AuctionVariantCeiling)
    assert.is_nil(d.AuctionLone)
    assert.is_nil(d.AuctionFromScan)
    assert.are.equal(true, d.AuctionPricesMissing)
  end)

  it("lets go of an earlier scan's marks when it no longer applies", function()
    local d = data()
    MakeSpace.Scan.UseOwnPrices(d, db(NOW - DAY), "eu.PvE", "Horde", NOW)
    MakeSpace.Scan.UseOwnPrices(d, db(NOW - DAY), "eu.PvE", "Horde", NOW + 9 * DAY)
    assert.is_nil(d.AuctionFromScan)
    assert.is_nil(d.AuctionScanTime)
  end)
end)

describe("Scan: judging by the own scan", function()
  MakeSpace.Verdict = MakeSpace.Verdict or { FormatMoney = function(copper) return copper .. "c" end }
  local function scanned()
    MakeSpace.Data = { AuctionFromScan = true,
      AuctionPriceCeiling = { [10] = 500, [21] = 400 },
      AuctionVariantCeiling = { [20] = { ["12751"] = 900 } } }
  end

  it("reads an item's price as the scan's, named so", function()
    scanned()
    local price, source = MakeSpace.Auction.CeilingFor({ id = 10 })
    assert.are.equal(500, price)
    assert.are.equal("scan", source)
  end)

  it("reads a version's price as a version", function()
    scanned()
    local price, source = MakeSpace.Auction.CeilingFor({ id = 20, bonusKey = "12751", versionKey = "12751" })
    assert.are.equal(900, price)
    assert.are.equal("version", source)
  end)

  it("reads an item priced over the cap as dear, never as unpriced", function()
    MakeSpace.Data = { AuctionFromScan = true, AuctionPriceCeiling = {}, AuctionAboveCap = { [30] = true } }
    local price, source = MakeSpace.Auction.CeilingFor({ id = 30 })
    assert.is_truthy(price and price >= MakeSpace.Scan.MAX_COPPER)
    assert.are.equal("overcap", source)
  end)

  it("blocks a green on an item priced over the cap", function()
    MakeSpace.Data = { AuctionFromScan = true, AuctionPriceCeiling = {}, AuctionAboveCap = { [30] = true } }
    local reason, note = MakeSpace.Auction.Blocker({ id = 30, sellPrice = 100 })
    assert.is_truthy(reason)
    assert.is_truthy(note:find("auction over", 1, true))
  end)

  it("does not let a lone live lowball judge an item priced over the cap", function()
    MakeSpace.Data = { AuctionFromScan = true, AuctionPriceCeiling = {}, AuctionAboveCap = { [30] = true } }
    local item = { id = 30, sellPrice = 100, livePrice = 20, liveAge = 0, liveSteady = false }
    local price, source = MakeSpace.Auction.CeilingFor(item)
    assert.are.equal("overcap", source)
    assert.is_truthy(price >= MakeSpace.Scan.MAX_COPPER)
  end)

  it("still prices an item that is not over the cap normally", function()
    MakeSpace.Data = { AuctionFromScan = true, AuctionPriceCeiling = { [10] = 500 }, AuctionAboveCap = { [30] = true } }
    local _, source = MakeSpace.Auction.CeilingFor({ id = 10 })
    assert.are.equal("scan", source)
    assert.is_nil((MakeSpace.Auction.CeilingFor({ id = 99 })))
  end)

  it("reads a lowest price as higher, a version's own price as it is", function()
    local live = MakeSpace.Curves.Limit(100, "live", "other")
    assert.are.equal(live, MakeSpace.Curves.Limit(100, "version", "other"))
    assert.is_truthy(math.abs(live / MakeSpace.Curves.SCAN_PADDING - MakeSpace.Curves.Limit(100, "scan", "other")) < 1e-9)
  end)

  it("judges nothing by a lowest price far under the vendor price", function()
    scanned()
    -- 500 against a vendor price of 100 is fine, 40 against 100 is a bait listing
    local price, source = MakeSpace.Auction.CeilingFor({ id = 10, sellPrice = 100 })
    assert.are.equal(500, price)
    assert.are.equal("scan", source)
    MakeSpace.Data.AuctionPriceCeiling[10] = 40
    price, source = MakeSpace.Auction.CeilingFor({ id = 10, sellPrice = 100 })
    assert.is_nil(price)
    assert.are.equal("suspect", source)
    MakeSpace.Data.AuctionPriceCeiling[10] = 50
    assert.are.equal("scan", select(2, MakeSpace.Auction.CeilingFor({ id = 10, sellPrice = 100 })))
    -- the same for a version and a lone listing
    MakeSpace.Data.AuctionVariantCeiling[20]["12751"] = 40
    assert.are.equal("suspect", select(2, MakeSpace.Auction.CeilingFor({ id = 20, sellPrice = 100, versionKey = "12751" })))
    MakeSpace.Data.AuctionLone = { [40] = 40 }
    assert.are.equal("suspect", select(2, MakeSpace.Auction.CeilingFor({ id = 40, sellPrice = 100 })))
    -- and a green is held back for it, with the reason
    MakeSpace.Data.AuctionPriceCeiling[10] = 40
    local reason = MakeSpace.Auction.Blocker({ id = 10, sellPrice = 100 })
    assert.is_truthy(reason:find("lowball", 1, true))
  end)

  it("judges a green by its own version's price, whatever another version costs", function()
    MakeSpace.Data = { AuctionFromScan = true, AuctionPriceCeiling = { [20] = 5000 },
      AuctionVariantCeiling = { [20] = { cheap = 300, dear = 5000 } } }
    local item = { id = 20, versionKey = "cheap", sellPrice = 250, classID = 4 }
    local price, source = MakeSpace.Auction.CeilingFor(item)
    assert.are.equal(300, price)
    assert.are.equal("version", source)
    assert.is_nil(MakeSpace.Auction.Blocker(item))
    -- its own version being dear is what blocks it
    item.versionKey = "dear"
    assert.is_truthy(MakeSpace.Auction.Blocker(item))
  end)
end)

describe("Scan: choosing prices in the game", function()
  local saved = {}
  local function stub(name, value) saved[name] = { _G[name] }; _G[name] = value end
  local function restore() for name, v in pairs(saved) do _G[name] = v[1] end saved = {} end

  local function game(scanAge)
    stub("GetNormalizedRealmName", function() return "" end)
    stub("GetCurrentRegion", function() return 3 end)
    stub("UnitFactionGroup", function() return "Horde" end)
    stub("time", function() return NOW end)
    stub("Enum", { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } })
    stub("C_GameRules", { IsGameRuleActive = function() return false end })
    MakeSpaceAccountDB = db(NOW - scanAge * DAY, "eu.PvE")
    MakeSpace.Data = {}
  end

  it("uses a fresh scan", function()
    game(2)
    assert.are.equal(true, MakeSpace.Scan.SelectPrices())
    assert.are.equal(500, MakeSpace.Data.AuctionPriceCeiling[10])
    restore()
  end)

  it("uses no prices when the scan is a week and a day old", function()
    game(8)
    assert.are.equal(false, MakeSpace.Scan.SelectPrices())
    assert.is_nil(MakeSpace.Data.AuctionPriceCeiling)
    assert.is_nil(MakeSpace.Data.AuctionFromScan)
    restore()
  end)

  it("chooses again once the game can say which market it is", function()
    game(1)
    stub("C_GameRules", nil)
    assert.are.equal(false, MakeSpace.Scan.SelectPrices())
    assert.are.equal(true, MakeSpace.Data.AuctionPricesMissing)
    assert.are.equal(false, MakeSpace.Scan.ReselectPrices())
    stub("C_GameRules", { IsGameRuleActive = function() return false end })
    assert.are.equal(true, MakeSpace.Scan.ReselectPrices())
    assert.is_nil(MakeSpace.Data.AuctionPricesMissing)
    assert.are.equal(500, MakeSpace.Data.AuctionPriceCeiling[10])
    restore()
  end)

  it("does not use a scan when the game will not say which ruleset it is", function()
    game(1)
    _G.C_GameRules = nil
    assert.are.equal(false, MakeSpace.Scan.SelectPrices())
    restore()
  end)
end)

describe("Scan: how a price from the scan reads in a tooltip", function()
  it("says about, not up to: it is the player's own market", function()
    MakeSpace.Verdict = MakeSpace.Verdict or { FormatMoney = function(copper) return copper .. "c" end }
    local note = MakeSpace.Auction.PriceNote({ sellPrice = 10 }, 500, "scan")
    assert.is_truthy(note:find("auction about", 1, true))
    assert.is_truthy(MakeSpace.Auction.PriceNote({ sellPrice = 10 }, 500, "item"):find("auction up to", 1, true))
  end)
end)

describe("Auction: versions, lowballs and old readings", function()
  local A
  local function setup(data)
    MakeSpace.Data = data
    MakeSpace.Verdict = MakeSpace.Verdict or { FormatMoney = tostring }
    A = MakeSpace.Auction
  end

  it("knows an item with a random suffix, bonus ids or its own scan prices is versioned", function()
    setup({ AuctionVariantCeiling = { [20] = { ["25:0"] = 900, ["25:-26"] = 400 } } })
    assert.is_true(A.IsVersioned({ id = 1, bonusKey = "12744" }))
    assert.is_true(A.IsVersioned({ id = 1, versionKey = "25:-26" }))
    assert.is_true(A.IsVersioned({ id = 20 }))
    assert.is_false(A.IsVersioned({ id = 1, versionKey = "25:0" }))
    assert.is_false(A.IsVersioned({ id = 1 }))
    MakeSpace.Data = nil
  end)

  it("never lets a live price judge a suffix item, even when its link has no bonus ids", function()
    setup({ AuctionPriceCeiling = {}, AuctionVariantCeiling = { [20] = { ["25:-26"] = 900 } } })
    local ceiling, source = A.CeilingFor({ id = 20, versionKey = "25:-26", livePrice = 50, sellPrice = 10 })
    assert.are.equal(900, ceiling)
    assert.are.equal("version", source)
    assert.are.equal(10, A.SteadyValue({ id = 21, versionKey = "25:-26", sellPrice = 10, livePrice = 500, liveSteady = true }))
    MakeSpace.Data = nil
  end)

  it("calls an item the scan does not list 'none', not 'scan'", function()
    setup({ AuctionPriceCeiling = {} })
    local ceiling, source = A.ScanCeilingFor({ id = 5, sellPrice = 10 })
    assert.is_nil(ceiling)
    assert.are.equal("none", source)
    MakeSpace.Data = nil
  end)

  it("says why a far-lower live price is ignored, and why it is trusted when it is steady", function()
    setup({ AuctionPriceCeiling = { [10] = 500 } })
    local price, note = A.LiveCeiling({ id = 10, livePrice = 100 })
    assert.is_nil(price)
    assert.is_truthy(note:find("ignored", 1, true))
    price, note = A.LiveCeiling({ id = 10, livePrice = 100, liveSteady = true })
    assert.are.equal(100, price)
    assert.is_truthy(note:find("trusted", 1, true))
    price, note = A.LiveCeiling({ id = 10, livePrice = 400 })
    assert.are.equal(400, price)
    assert.is_nil(note)
    MakeSpace.Data = nil
  end)

  it("checks a live price against a lone listing as it does against a scan price", function()
    setup({ AuctionPriceCeiling = {}, AuctionLone = { [10] = 500 } })
    local price = A.LiveCeiling({ id = 10, livePrice = 100 })
    assert.is_nil(price)
    MakeSpace.Data = nil
  end)

  it("takes the free live floor of a fresh price, whatever the scan says", function()
    setup({ AuctionPriceCeiling = { [10] = 500 } })
    assert.are.equal(100, A.LiveFloor({ id = 10, livePrice = 100 }))
    assert.is_nil(A.LiveFloor({ id = 10 }))
    MakeSpace.Data = nil
  end)

  describe("an old Auctionator reading against the scan", function()
    local function item() return { id = 10, sellPrice = 100, classID = 15, maxStack = 20, count = 1,
                                   stalePrice = 100, staleAge = 5 } end

    it("stands in for the scan when it is newer", function()
      setup({ AuctionPriceCeiling = { [10] = 5000 } })
      local value = A.SlotValueIfKnown(item(), { priceAgeDays = 6 })
      assert.is_truthy(value and value < 5000)
      MakeSpace.Data = nil
    end)

    it("does not when the scan is as new or newer", function()
      setup({ AuctionPriceCeiling = { [10] = 5000 } })
      local value = A.SlotValueIfKnown(item(), { priceAgeDays = 5 })
      assert.is_truthy(value and value >= 5000)
      assert.is_truthy(A.SlotValueIfKnown(item(), { priceAgeDays = 1 }) >= 5000)
      MakeSpace.Data = nil
    end)

    it("still speaks for an item the scan does not list, whatever the scan's age", function()
      setup({ AuctionPriceCeiling = { [99] = 5000 } })
      local value = A.SlotValueIfKnown(item(), { priceAgeDays = 1 })
      assert.is_truthy(value and value < 5000)
      MakeSpace.Data = nil
    end)
  end)
end)

describe("Curves: where the padding comes from", function()
  it("pads every price taken from the scan alike", function()
    local C = MakeSpace.Curves
    for _, source in ipairs({ "lone", "overcap" }) do
      assert.are.equal(C.Uncertainty("scan", "gear"), C.Uncertainty(source, "gear"))
      assert.are.equal(C.Uncertainty("scan", "stackable"), C.Uncertainty(source, "stackable"))
    end
    assert.are.equal(C.SCAN_PADDING, C.Uncertainty("lone", "stackable"))
  end)
end)
