-- MakeSpace: the limit curves for live, scanned and old auction prices.

MakeSpace = nil
dofile("src/curves.lua")
dofile("src/auction.lua")

local Curves = MakeSpace.Curves

describe("Curves: the live curve", function()
  it("asks for a bigger margin over a cheap vendor price, in share terms", function()
    local cheap = Curves.Limit(100, "live", "gear") / 100
    local dear = Curves.Limit(10000, "live", "gear") / 10000
    assert.is_truthy(cheap > 2)
    assert.is_truthy(dear < 1.15)
  end)

  it("never asks for less than the vendor price after the cut", function()
    for _, vendor in ipairs({ 1, 50, 500, 5000, 50000 }) do
      assert.is_truthy(Curves.Limit(vendor, "live", "gear") * 0.95 > vendor)
    end
  end)

  it("lets a stack be judged per unit: the trip is shared by the stack", function()
    assert.is_truthy(Curves.Limit(10, "live", "stackable") < Curves.Limit(10, "live", "gear"))
  end)
end)

describe("Curves: the old-reading curve", function()
  it("is stricter than the live curve, since the price may be higher on this realm", function()
    for _, vendor in ipairs({ 5, 100, 1000, 10000 }) do
      assert.is_truthy(Curves.Limit(vendor, "item", "gear") < Curves.Limit(vendor, "live", "gear"))
    end
  end)

  it("does not pad a version price twice: it is already the pricey end", function()
    assert.are.equal(Curves.Limit(500, "live", "gear"), Curves.Limit(500, "version", "gear"))
    assert.are.equal(Curves.Limit(500, "live", "gear"), Curves.Limit(500, "versions", "gear"))
  end)

  it("reads an old reading as pricier, a day at a time after the first week", function()
    local fresh = Curves.Limit(1000, "item", false, 7)
    assert.are.equal(fresh, Curves.Limit(1000, "item", false, 0))
    assert.is_truthy(Curves.Limit(1000, "item", false, 10) < fresh)
    assert.is_truthy(Curves.Limit(1000, "item", false, 14) < Curves.Limit(1000, "item", false, 10))
  end)

  it("stops tightening at a cap, so a very old reading is not silenced entirely", function()
    assert.are.equal(Curves.Limit(1000, "item", false, 60), Curves.Limit(1000, "item", false, 600))
  end)

  it("an age never changes a live price", function()
    assert.are.equal(Curves.Limit(1000, "live", "gear"), Curves.Limit(1000, "live", false, 90))
  end)
end)

describe("Curves: no cliffs", function()
  it("the limit never falls as the vendor price rises", function()
    for _, source in ipairs({ "live", "item", "version" }) do
      for _, kind in ipairs({ "gear", "stackable", "other" }) do
        local last = 0
        for vendor = 1, 60000, 7 do
          local limit = Curves.Limit(vendor, source, kind, 20)
          assert.is_truthy(limit >= last)
          last = limit
        end
      end
    end
  end)
end)

describe("Curves: what an item fetches", function()
  it("takes the cut off a live price", function()
    assert.are.equal(950, Curves.SaleValue(1000, "live", "gear"))
  end)

  it("scales an old reading's cheap end down once, not twice", function()
    assert.is_truthy(math.abs(Curves.SaleValue(1000, "item", "gear") - 760) < 0.001)
  end)

  it("scales a version's pricey end to its cheap end", function()
    assert.is_truthy(math.abs(Curves.SaleValue(1000, "version", "gear") - 600) < 0.001)
  end)
end)

describe("Curves: one configuration per kind of auction", function()
  it("tells stackables, gear and the rest apart in one place", function()
    assert.are.equal("stackable", Curves.TypeOf({ maxStack = 20, classID = 7 }))
    assert.are.equal("stackable", Curves.TypeOf({ maxStack = 200, classID = 4 })) -- thrown weapons
    assert.are.equal("gear", Curves.TypeOf({ maxStack = 1, classID = 4 }))
    assert.are.equal("gear", Curves.TypeOf({ classID = 2 }))
    assert.are.equal("other", Curves.TypeOf({ maxStack = 1, classID = 9 }))
    assert.are.equal("other", Curves.TypeOf({}))
  end)

  it("every kind sets every figure, so none falls back by accident", function()
    for _, kind in ipairs({ "stackable", "gear", "other" }) do
      for _, key in ipairs({ "shareCheap", "shareDear", "shareKnee", "flatMargin",
          "unitsPerListing", "uncertainty", "outlierFactor", "saleFraction" }) do
        assert.is_truthy(type(Curves.Config[kind][key]) == "number")
      end
    end
  end)

  it("a stack shares the trip, so its limit is nearer the vendor price than a single item's", function()
    assert.is_truthy(Curves.Limit(10, "live", "stackable") < Curves.Limit(10, "live", "gear"))
  end)

  it("thin markets ('other') are read as less certain than gear", function()
    assert.is_truthy(Curves.Limit(1000, "item", "other") < Curves.Limit(1000, "item", "gear"))
  end)

  it("stackables are trimmed harder than the rest", function()
    assert.is_truthy(Curves.OutlierFactor("stackable") < Curves.OutlierFactor("gear"))
  end)
end)

describe("Auction.SteadyValue", function()
  local function item(fields)
    local base = { id = 1, sellPrice = 100, classID = 15, quality = 1, livePrice = 1000, liveSteady = true }
    for k, v in pairs(fields or {}) do base[k] = v end
    return base
  end

  it("is the vendor price with no live price", function()
    assert.are.equal(100, MakeSpace.Auction.SteadyValue(item({ livePrice = false, liveSteady = false })))
  end)

  it("is the live price after the auction cut when it has held steady", function()
    assert.are.equal(950, MakeSpace.Auction.SteadyValue(item()))
  end)

  it("is the vendor price when the live price has not held steady", function()
    assert.are.equal(100, MakeSpace.Auction.SteadyValue(item({ liveSteady = false })))
  end)

  it("is the vendor price when the auction price is lower", function()
    assert.are.equal(100, MakeSpace.Auction.SteadyValue(item({ livePrice = 50 })))
  end)

  it("is the vendor price for something you cannot sell at auction, or a versioned item", function()
    assert.are.equal(100, MakeSpace.Auction.SteadyValue(item({ isBound = true })))
    assert.are.equal(100, MakeSpace.Auction.SteadyValue(item({ bindType = 1 })))
    assert.are.equal(100, MakeSpace.Auction.SteadyValue(item({ bonusKey = "x" })))
  end)
end)
