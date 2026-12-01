-- MakeSpace: picking the auction market of the player's region and faction.

MakeSpace = nil
dofile("src/market.lua")

describe("Market: region", function()
  it("reads the region from a Forever realm name", function()
    assert.are.equal("eu", MakeSpace.Market.RegionOf("CAMWOWEU4Realm2PvP", nil))
    assert.are.equal("us", MakeSpace.Market.RegionOf("CAMWOWUS1Realm1", 3))
  end)

  it("falls back to the region id when the name says nothing", function()
    assert.are.equal("eu", MakeSpace.Market.RegionOf("Stormrage", 3))
    assert.are.equal("us", MakeSpace.Market.RegionOf(nil, 1))
  end)

  it("is nil for a region the data does not cover", function()
    assert.is_nil(MakeSpace.Market.RegionOf("Stormrage", 5))
    assert.is_nil(MakeSpace.Market.RegionOf("CAMWOWKR1Realm1", nil))
    assert.is_nil(MakeSpace.Market.RegionOf(nil, nil))
  end)
end)

describe("Market: key", function()
  it("joins a region and a faction", function()
    assert.are.equal("eu.Horde", MakeSpace.Market.Key("eu", "Horde"))
    assert.are.equal("us.Alliance", MakeSpace.Market.Key("us", "Alliance"))
  end)

  it("is nil without a known region or faction", function()
    assert.is_nil(MakeSpace.Market.Key(nil, "Horde"))
    assert.is_nil(MakeSpace.Market.Key("eu", nil))
    assert.is_nil(MakeSpace.Market.Key("eu", "Neutral"))
  end)
end)

describe("Market: select", function()
  local function freshData()
    MakeSpace.Data = {
      AuctionMarkets = {
        ["eu.Horde"] = { Ceiling = { [1] = 100 }, Variant = { [2] = { ["5"] = 7 } }, AboveCap = { [3] = true } },
        ["us.Alliance"] = { Ceiling = { [1] = 900 }, Variant = {}, AboveCap = {} },
      },
    }
  end

  it("makes the player's market the active tables", function()
    freshData()
    assert.are.equal("eu.Horde", MakeSpace.Market.Select("eu", "Horde"))
    assert.are.equal(100, MakeSpace.Data.AuctionPriceCeiling[1])
    assert.are.equal(7, MakeSpace.Data.AuctionVariantCeiling[2]["5"])
    assert.is_true(MakeSpace.Data.AuctionAboveCap[3])
    assert.are.equal("eu.Horde", MakeSpace.Data.AuctionMarket)
    assert.is_nil(MakeSpace.Data.AuctionMarketMissing)
  end)

  it("switches cleanly to another market", function()
    freshData()
    MakeSpace.Market.Select("eu", "Horde")
    MakeSpace.Market.Select("us", "Alliance")
    assert.are.equal(900, MakeSpace.Data.AuctionPriceCeiling[1])
    assert.is_nil(MakeSpace.Data.AuctionVariantCeiling[2])
  end)

  it("clears the tables and marks the market missing when there is none", function()
    freshData()
    MakeSpace.Market.Select("eu", "Horde")
    assert.is_nil(MakeSpace.Market.Select("us", "Horde"))
    assert.is_nil(MakeSpace.Data.AuctionPriceCeiling)
    assert.is_nil(MakeSpace.Data.AuctionMarket)
    assert.is_true(MakeSpace.Data.AuctionMarketMissing)
  end)

  it("marks it missing when the faction is unknown", function()
    freshData()
    assert.is_nil(MakeSpace.Market.Select("eu", nil))
    assert.is_true(MakeSpace.Data.AuctionMarketMissing)
  end)

  it("leaves data without markets alone", function()
    MakeSpace.Data = { AuctionPriceCeiling = { [1] = 5 } }
    assert.is_nil(MakeSpace.Market.Select("eu", "Horde"))
    assert.are.equal(5, MakeSpace.Data.AuctionPriceCeiling[1])
    assert.is_nil(MakeSpace.Data.AuctionMarketMissing)
  end)
end)

describe("Market: release", function()
  local function loaded()
    MakeSpace.Data = {
      AuctionMarkets = {
        ["eu.Horde"] = { Ceiling = { [1] = 100 }, Variant = {}, AboveCap = {} },
        ["eu.Alliance"] = { Ceiling = { [1] = 200 }, Variant = {}, AboveCap = {} },
        ["us.Horde"] = { Ceiling = { [1] = 300 }, Variant = {}, AboveCap = {} },
        ["us.Alliance"] = { Ceiling = { [1] = 400 }, Variant = {}, AboveCap = {} },
      },
    }
  end
  local function names()
    local found = {}
    for name in pairs(MakeSpace.Data.AuctionMarkets) do found[#found + 1] = name end
    table.sort(found)
    return table.concat(found, " ")
  end

  it("lets go of every market but the player's, which stays in use", function()
    loaded()
    MakeSpace.Market.Select("eu", "Horde")
    assert.are.equal(3, MakeSpace.Market.ReleaseUnused())
    assert.are.equal("eu.Horde", names())
    assert.are.equal(100, MakeSpace.Data.AuctionPriceCeiling[1])
    assert.are.equal("eu.Horde", MakeSpace.Data.AuctionMarket)
  end)

  it("keeps them all when the player has no market, so a later pick can still work", function()
    loaded()
    MakeSpace.Market.Select("eu", nil)
    assert.are.equal(0, MakeSpace.Market.ReleaseUnused())
    assert.are.equal("eu.Alliance eu.Horde us.Alliance us.Horde", names())
  end)

  it("does nothing for data without markets", function()
    MakeSpace.Data = { AuctionPriceCeiling = { [1] = 5 } }
    assert.are.equal(0, MakeSpace.Market.ReleaseUnused())
    assert.are.equal(5, MakeSpace.Data.AuctionPriceCeiling[1])
  end)
end)
