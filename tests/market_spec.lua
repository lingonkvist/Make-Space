-- MakeSpace: the region a scan is filed under.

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
