-- MakeSpace: the player's own scan standing in for the shipped snapshot.

MakeSpace = nil
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/scan.lua")
dofile("src/market.lua")

local DAY = 86400
local NOW = 100 * DAY

local function db(scanTime, market)
  local store = {}
  MakeSpace.Scan.Store(store, market or "eu.PvE", "Horde", {
    Ceiling = { [10] = 500 }, Variant = { [20] = { ["12751"] = 900 } }, AboveCap = { [30] = true },
    stats = { items = 1 },
  }, { time = scanTime, date = "2026-12-08" })
  return store
end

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

describe("Scan: putting the scan in place of the snapshot", function()
  local function data()
    return { AuctionPriceCeiling = { [1] = 111 }, AuctionVariantCeiling = {}, AuctionAboveCap = {},
             AuctionMarketMissing = true }
  end

  it("replaces the price tables and says where they came from", function()
    local d = data()
    assert.are.equal(true, MakeSpace.Scan.UseOwnPrices(d, db(NOW - DAY), "eu.PvE", "Horde", NOW))
    assert.are.equal(500, d.AuctionPriceCeiling[10])
    assert.is_nil(d.AuctionPriceCeiling[1])
    assert.are.equal(900, d.AuctionVariantCeiling[20]["12751"])
    assert.are.equal(true, d.AuctionFromScan)
    assert.is_nil(d.AuctionMarketMissing)
    assert.are.equal(NOW - DAY, d.AuctionScanTime)
  end)

  it("leaves the snapshot alone when the scan is too old", function()
    local d = data()
    assert.are.equal(false, MakeSpace.Scan.UseOwnPrices(d, db(NOW - 9 * DAY), "eu.PvE", "Horde", NOW))
    assert.are.equal(111, d.AuctionPriceCeiling[1])
    assert.is_nil(d.AuctionFromScan)
    assert.are.equal(true, d.AuctionMarketMissing)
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
    local price, source = MakeSpace.Auction.CeilingFor({ id = 20, bonusKey = "12751" })
    assert.are.equal(900, price)
    assert.are.equal("version", source)
  end)

  it("is not padded like another realm's snapshot", function()
    local own = MakeSpace.Curves.Limit(100, "scan", "other")
    local snapshot = MakeSpace.Curves.Limit(100, "item", "other")
    assert.is_truthy(own > snapshot)
    assert.are.equal(MakeSpace.Curves.Limit(100, "live", "other"), own)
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
    MakeSpace.Data = {
      AuctionMarkets = { ["eu.Horde"] = { Ceiling = { [1] = 111 }, Variant = {}, AboveCap = {} } },
    }
  end

  it("puts a fresh scan over the snapshot's market", function()
    game(2)
    assert.are.equal(true, MakeSpace.Scan.SelectPrices())
    assert.are.equal(500, MakeSpace.Data.AuctionPriceCeiling[10])
    restore()
  end)

  it("keeps the snapshot's market when the scan is a week and a day old", function()
    game(8)
    assert.are.equal(false, MakeSpace.Scan.SelectPrices())
    assert.are.equal(111, MakeSpace.Data.AuctionPriceCeiling[1])
    assert.is_nil(MakeSpace.Data.AuctionFromScan)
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
