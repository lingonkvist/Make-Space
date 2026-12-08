-- MakeSpace: the player's own scan as the addon's price source.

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
    Lone = { [40] = 70 }, stats = { items = 1 },
  }, { time = scanTime, date = "2026-12-08" })
  return store
end

describe("Scan: the game's pause between full scans", function()
  it("blocks a new scan for 15 minutes from the ask, once that ask was answered", function()
    local store = db(NOW)
    store.scanAskedAt = NOW - 5 * 60
    assert.are.equal(10 * 60, MakeSpace.Scan.CooldownLeft(store, NOW))
    assert.is_nil(MakeSpace.Scan.CooldownLeft(store, NOW + 10 * 60))
    assert.is_nil(MakeSpace.Scan.CooldownLeft(store, NOW + 11 * 60))
  end)

  it("does not block a new try while the last ask has not been answered", function()
    local store = db(NOW - 60 * 60)
    store.scanAskedAt = NOW - 5 * 60 -- asked after the scan that was kept: no answer yet
    assert.is_nil(MakeSpace.Scan.CooldownLeft(store, NOW))
    assert.is_nil(MakeSpace.Scan.CooldownLeft({}, NOW))
    assert.is_nil(MakeSpace.Scan.CooldownLeft(nil, NOW))
  end)

  it("writes the time as minutes and seconds", function()
    assert.are.equal("12:05", MakeSpace.Scan.ClockText(725))
    assert.are.equal("0:09", MakeSpace.Scan.ClockText(9))
    assert.are.equal("15:00", MakeSpace.Scan.ClockText(900))
    assert.are.equal("0:00", MakeSpace.Scan.ClockText(-3))
  end)

  it("gives the time left as the reason a scan cannot start", function()
    local session = MakeSpace.Scan.Session
    session.ahOpen, session.house, session.run = true, "Horde", nil
    local store = db(NOW)
    store.scanAskedAt = NOW - 3 * 60
    local why = MakeSpace.Scan.CannotStartBecause("Horde", "eu.PvE", store, NOW)
    assert.is_truthy(why:find("one full scan every 15 minutes", 1, true))
    assert.is_truthy(why:find("12:00", 1, true))
    assert.is_nil(MakeSpace.Scan.CannotStartBecause("Horde", "eu.PvE", store, NOW + 13 * 60))
    session.ahOpen, session.house = false, "unknown"
  end)
end)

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
    assert.are.equal("scan", A.PriceSourceOf({ id = 20, bonusKey = "12751", livePrice = 50, liveSource = "auctionator" }))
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
    local price, source = MakeSpace.Auction.CeilingFor({ id = 20, bonusKey = "12751" })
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

  it("is not padded like a price of unknown origin", function()
    local own = MakeSpace.Curves.Limit(100, "scan", "other")
    local unknown = MakeSpace.Curves.Limit(100, "item", "other")
    assert.is_truthy(own > unknown)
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
