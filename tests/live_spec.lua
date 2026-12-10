-- MakeSpace: the Auctionator price reader.

_G.MakeSpace = nil
dofile("src/settings.lua")
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/live.lua")

describe("Live prices: reading Auctionator", function()
  local function api(price, age, calls)
    return {
      GetAuctionPriceByItemLink = function(caller, link)
        if calls then calls[#calls + 1] = caller end
        return price
      end,
      GetAuctionAgeByItemLink = function() return age end,
    }
  end
  local item = { link = "|Hitem:1234|h", isBound = false }

  it("returns a price seen today or within the last 3 days", function()
    assert.are.equal(400, MakeSpace.Live.FreshPrice(item, api(400, 0)))
    assert.are.equal(400, MakeSpace.Live.FreshPrice(item, api(400, 3)))
  end)

  it("ignores a price older than 3 days", function()
    assert.is_nil(MakeSpace.Live.FreshPrice(item, api(400, 4)))
    assert.is_nil(MakeSpace.Live.FreshPrice(item, api(400, 20)))
  end)

  it("ignores a missing price or age, and a zero price", function()
    assert.is_nil(MakeSpace.Live.FreshPrice(item, api(nil, 0)))
    assert.is_nil(MakeSpace.Live.FreshPrice(item, api(400, nil)))
    assert.is_nil(MakeSpace.Live.FreshPrice(item, api(0, 0)))
  end)

  it("never asks for soulbound items or items without a link", function()
    assert.is_nil(MakeSpace.Live.FreshPrice({ link = "x", isBound = true }, api(400, 0)))
    assert.is_nil(MakeSpace.Live.FreshPrice({ isBound = false }, api(400, 0)))
  end)

  it("returns the age with the price", function()
    local _, age = MakeSpace.Live.FreshPrice(item, api(400, 2))
    assert.are.equal(2, age)
  end)

  it("ignores a price Auctionator holds for another version of the item", function()
    local inexact = api(400, 0)
    inexact.IsAuctionDataExactByItemLink = function() return false end
    assert.is_nil(MakeSpace.Live.FreshPrice(item, inexact))
    local exact = api(400, 0)
    exact.IsAuctionDataExactByItemLink = function() return true end
    assert.are.equal(400, MakeSpace.Live.FreshPrice(item, exact))
  end)

  local function fakeAuctionator(history, keys)
    return {
      Database = {
        GetPrice = function(_, key) return key == "7" and 300 or nil end,
        GetPriceHistory = function() return history end,
      },
      Utilities = { DBKeyFromLink = function(_, callback) callback(keys or { "g:7:20", "7" }) end },
    }
  end
  local days = {
    { rawDay = "2505", minSeen = 300, maxSeen = 500 },
    { rawDay = "2504", minSeen = 600, maxSeen = 700 },
    { rawDay = "2501", minSeen = 900, maxSeen = 900 },
  }

  it("judges on the typical reading of the last days, the same for every quality", function()
    -- readings: now 300, 2505 300 and 500, 2504 600 and 700. Median 500.
    local green, blue = { link = item.link, quality = 2 }, { link = item.link, quality = 3 }
    assert.are.equal(500, (MakeSpace.Live.FreshPrice(green, api(300, 0), fakeAuctionator(days))))
    assert.are.equal(500, (MakeSpace.Live.FreshPrice(blue, api(300, 0), fakeAuctionator(days))))
  end)

  it("a lone overpriced reading never lifts the price", function()
    local history = {
      { rawDay = "2505", minSeen = 300, maxSeen = 320 },
      { rawDay = "2504", minSeen = 290, maxSeen = 4000 },
      { rawDay = "2503", minSeen = 310, maxSeen = 330 },
    }
    -- the 4000 reading is far above the median and is dropped
    assert.are.equal(305, (MakeSpace.Live.FreshPrice(item, api(300, 0), fakeAuctionator(history))))
  end)

  it("a stackable is trimmed harder than gear", function()
    local history = {
      { rawDay = "2505", minSeen = 300, maxSeen = 320 },
      { rawDay = "2504", minSeen = 290, maxSeen = 700 },
      { rawDay = "2503", minSeen = 310, maxSeen = 330 },
    }
    local stack = { link = item.link, maxStack = 20 }
    local gear = { link = item.link, classID = 4, maxStack = 1 }
    local stackPrice = MakeSpace.Live.FreshPrice(stack, api(300, 0), fakeAuctionator(history))
    local gearPrice = MakeSpace.Live.FreshPrice(gear, api(300, 0), fakeAuctionator(history))
    assert.is_truthy(stackPrice <= gearPrice)
  end)

  describe("Typical", function()
    it("takes the median of what is left once the highs are gone", function()
      assert.are.equal(110, MakeSpace.Live.Typical({ 100, 110, 120, 5000 }, 3))
    end)
    it("drops nothing a reasonable spread explains", function()
      assert.are.equal(150, MakeSpace.Live.Typical({ 100, 150, 200 }, 3))
    end)
    it("with one or two readings, takes the lowest, never a lone high", function()
      assert.are.equal(400, MakeSpace.Live.Typical({ 400 }, 3))
      assert.are.equal(400, MakeSpace.Live.Typical({ 9000, 400 }, 3))
    end)
    it("has nothing for no readings", function()
      assert.is_nil(MakeSpace.Live.Typical({}, 3))
    end)
  end)

  it("hands back a price too old to judge by apart, and nothing past two weeks", function()
    local function api(price, age)
      return {
        GetAuctionPriceByItemLink = function() return price end,
        GetAuctionAgeByItemLink = function() return age end,
        IsAuctionDataExactByItemLink = function() return true end,
      }
    end
    local price, age, _, stale, staleAge = MakeSpace.Live.ReadPrice(item, api(30, 4), {})
    assert.is_nil(price)
    assert.is_nil(age)
    assert.are.equal(30, stale)
    assert.are.equal(4, staleAge)
    assert.is_nil((MakeSpace.Live.ReadPrice(item, api(30, 20), {})))
    assert.are.equal(30, (MakeSpace.Live.ReadPrice(item, api(30, 2), {})))
  end)

  it("uses the shown price when the history cannot be read", function()
    assert.are.equal(300, (MakeSpace.Live.FreshPrice(item, api(300, 0), {})))
    local broken = fakeAuctionator(days)
    broken.Database.GetPriceHistory = function() error("changed") end
    assert.are.equal(300, (MakeSpace.Live.FreshPrice(item, api(300, 0), broken)))
  end)

  it("finds the newest day whatever order the history comes in", function()
    local shuffled = { days[3], days[2], days[1] }
    assert.are.equal(2505, MakeSpace.Live.History(item, fakeAuctionator(shuffled))[1].day)
  end)

  it("keeps answers briefly so a bag scan does not read the history for every slot", function()
    local reads, clock = 0, 100
    _G.GetTime = function() return clock end
    _G.Auctionator = { API = { v1 = {
      GetAuctionPriceByItemLink = function() reads = reads + 1 return 400 end,
      GetAuctionAgeByItemLink = function() return 0 end,
    } } }
    MakeSpace.Live.ClearCache()
    MakeSpace.Live.FreshPrice(item)
    MakeSpace.Live.FreshPrice(item)
    assert.are.equal(1, reads)
    clock = 131
    MakeSpace.Live.FreshPrice(item)
    assert.are.equal(2, reads)
    _G.GetTime, _G.Auctionator = nil, nil
    MakeSpace.Live.ClearCache()
  end)

  it("lists the recorded days as text", function()
    MakeSpace.Verdict = MakeSpace.Verdict or {}
    MakeSpace.Verdict.FormatMoney = function(copper) return copper .. "c" end
    local text = MakeSpace.Live.HistoryText(item, fakeAuctionator(days))
    assert.is_truthy(text:find("day 2505: 300c to 500c", 1, true))
    assert.is_truthy(text:find("day 2504: 600c to 700c", 1, true))
    assert.are.equal("", MakeSpace.Live.HistoryText(item, {}))
  end)

  it("calls a price steady when at least two of the last 3 days agree within a quarter", function()
    local function steady(history) return MakeSpace.Live.IsSteady(item, fakeAuctionator(history)) end
    assert.is_true(steady({ { rawDay = "2507", minSeen = 1800, maxSeen = 1800 }, { rawDay = "2506", minSeen = 1800, maxSeen = 1800 } }))
    assert.is_true(steady({ { rawDay = "2507", minSeen = 1000, maxSeen = 1200 }, { rawDay = "2506", minSeen = 1100, maxSeen = 1250 } }))
    -- one day only, a wide range, or a second day too old to count
    assert.is_false(steady({ { rawDay = "2507", minSeen = 1800, maxSeen = 1800 } }))
    assert.is_false(steady({ { rawDay = "2507", minSeen = 1000, maxSeen = 2000 }, { rawDay = "2506", minSeen = 1000, maxSeen = 1000 } }))
    assert.is_false(steady({ { rawDay = "2507", minSeen = 1800, maxSeen = 1800 }, { rawDay = "2503", minSeen = 1800, maxSeen = 1800 } }))
    assert.is_false(MakeSpace.Live.IsSteady(item, {}))
  end)

  it("returns whether the price is steady as a third value", function()
    local one = { { rawDay = "2507", minSeen = 300, maxSeen = 300 }, { rawDay = "2506", minSeen = 300, maxSeen = 300 } }
    local _, _, steady = MakeSpace.Live.FreshPrice(item, api(300, 0), fakeAuctionator(one))
    assert.is_true(steady)
  end)

  it("describes what Auctionator reports, unfiltered", function()
    local text = MakeSpace.Live.Describe(item, api(400, 9))
    assert.is_truthy(text:find("price 400 copper", 1, true))
    assert.is_truthy(text:find("9 days ago", 1, true))
    assert.is_truthy(MakeSpace.Live.Describe(item, nil):find("not found", 1, true))
  end)

  it("identifies itself with a caller id", function()
    local calls = {}
    MakeSpace.Live.FreshPrice(item, api(400, 0, calls))
    assert.are.equal("MakeSpace", calls[1])
  end)

  it("survives an error inside Auctionator", function()
    local broken = {
      GetAuctionPriceByItemLink = function() error("boom") end,
      GetAuctionAgeByItemLink = function() return 0 end,
    }
    assert.is_nil(MakeSpace.Live.FreshPrice(item, broken))
    local brokenAge = {
      GetAuctionPriceByItemLink = function() return 400 end,
      GetAuctionAgeByItemLink = function() error("boom") end,
    }
    assert.is_nil(MakeSpace.Live.FreshPrice(item, brokenAge))
  end)

  it("gives nothing when Auctionator is not installed", function()
    _G.Auctionator = nil
    assert.is_nil(MakeSpace.Live.Api())
    assert.is_nil(MakeSpace.Live.FreshPrice(item))
  end)

  it("finds the public API when it is installed", function()
    _G.Auctionator = { API = { v1 = api(400, 0) } }
    assert.are.equal(400, MakeSpace.Live.FreshPrice(item))
    _G.Auctionator = nil
  end)
end)

describe("Live prices: TradeSkillMaster", function()
  local item = { id = 1234, link = "|Hitem:1234|h", isBound = false }

  -- GetCustomPriceValue(source, itemString) returns copper per item, or nil
  local function tsm(price, calls)
    return { GetCustomPriceValue = function(source, itemString)
      if calls then calls[#calls + 1] = source .. " " .. itemString end
      return price
    end }
  end
  local function auctionator(price, age)
    return {
      GetAuctionPriceByItemLink = function() return price end,
      GetAuctionAgeByItemLink = function() return age end,
    }
  end

  it("asks for the market value of the item by its id", function()
    local calls = {}
    MakeSpace.Live.FreshPrice(item, nil, nil, tsm(400, calls))
    assert.are.equal(1, #calls)
    assert.are.equal("DBMarket i:1234", calls[1])
  end)

  it("is a current price, the market value TSM keeps, and says where it came from", function()
    local price, age, steady, stale, _, source = MakeSpace.Live.FreshPrice(item, nil, nil, tsm(400))
    assert.are.equal(400, price)
    assert.are.equal(0, age)
    assert.is_true(steady)
    assert.is_nil(stale)
    assert.are.equal("tsm", source)
  end)

  it("ignores a missing, zero or odd price", function()
    assert.is_nil((MakeSpace.Live.FreshPrice(item, nil, nil, tsm(nil))))
    assert.is_nil((MakeSpace.Live.FreshPrice(item, nil, nil, tsm(0))))
    assert.is_nil((MakeSpace.Live.FreshPrice(item, nil, nil, tsm("400"))))
    assert.is_nil((MakeSpace.Live.FreshPrice(item, nil, nil, tsm(-5))))
  end)

  it("survives an error from the addon", function()
    local broken = { GetCustomPriceValue = function() error("TSM is still loading") end }
    assert.is_nil((MakeSpace.Live.FreshPrice(item, nil, nil, broken)))
    assert.is_nil((MakeSpace.Live.FreshPrice(item, nil, nil, {})))
  end)

  it("never asks for soulbound items, items without an id, or random-suffix versions", function()
    local calls = {}
    local source = tsm(400, calls)
    assert.is_nil((MakeSpace.Live.FreshPrice({ id = 1234, link = "x", isBound = true }, nil, nil, source)))
    assert.is_nil((MakeSpace.Live.FreshPrice({ link = "x", isBound = false }, nil, nil, source)))
    assert.is_nil((MakeSpace.Live.FreshPrice({ id = 1234, link = "x", isBound = false, bonusKey = "of the Bear" },
        nil, nil, source)))
    assert.are.equal(0, #calls)
  end)

  describe("which source goes first", function()
    it("Auctionator by default, TSM when it has nothing fresh", function()
      local price, _, _, _, _, source = MakeSpace.Live.FreshPrice(item, auctionator(300, 1), {}, tsm(900))
      assert.are.equal(300, price)
      assert.are.equal("auctionator", source)
      assert.are.equal(900, (MakeSpace.Live.FreshPrice(item, auctionator(300, 9), {}, tsm(900))))
      assert.are.equal(900, (MakeSpace.Live.FreshPrice(item, auctionator(nil, nil), {}, tsm(900))))
    end)

    it("TSM first when the setting says so, Auctionator when TSM has no price", function()
      _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm" } }
      local price, _, _, _, _, source = MakeSpace.Live.FreshPrice(item, auctionator(300, 1), {}, tsm(900))
      assert.are.equal(900, price)
      assert.are.equal("tsm", source)
      assert.are.equal(300, (MakeSpace.Live.FreshPrice(item, auctionator(300, 1), {}, tsm(nil))))
      _G.MakeSpaceAccountDB = nil
    end)

    it("an unknown setting means the default", function()
      _G.MakeSpaceAccountDB = { settings = { priceSource = "nonsense" } }
      assert.are.equal(300, (MakeSpace.Live.FreshPrice(item, auctionator(300, 1), {}, tsm(900))))
      _G.MakeSpaceAccountDB = nil
    end)

    it("an old Auctionator price is still handed back when TSM has nothing", function()
      local price, _, _, stale, staleAge = MakeSpace.Live.FreshPrice(item, auctionator(300, 9), {}, tsm(nil))
      assert.is_nil(price)
      assert.are.equal(300, stale)
      assert.are.equal(9, staleAge)
    end)

    it("names the choices the setting accepts", function()
      assert.are.equal("auctionator", MakeSpace.Live.PriceSource())
      _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm" } }
      assert.are.equal("tsm", MakeSpace.Live.PriceSource())
      _G.MakeSpaceAccountDB = nil
    end)
  end)

  it("words the status line with the order, and what each source gives", function()
    assert.are.equal("none found (Auctionator or TradeSkillMaster), using your own scan only",
        MakeSpace.Live.StatusLine())
    _G.TSM_API = tsm(1)
    local tsmOnly = MakeSpace.Live.StatusLine()
    _G.Auctionator = { API = { v1 = auctionator(1, 0) } }
    local both = MakeSpace.Live.StatusLine()
    _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm" } }
    local tsmFirst = MakeSpace.Live.StatusLine()
    _G.MakeSpaceAccountDB = nil
    _G.TSM_API = nil
    local auctionatorOnly = MakeSpace.Live.StatusLine()
    _G.Auctionator = nil
    assert.are.equal("TradeSkillMaster found (its data has no age, so it counts as current)", tsmOnly)
    assert.are.equal("Auctionator found (seen in the last " .. MakeSpace.Live.MAX_AGE_DAYS .. " days)", auctionatorOnly)
    assert.are.equal("Auctionator first (seen in the last " .. MakeSpace.Live.MAX_AGE_DAYS
        .. " days), then TradeSkillMaster (its data has no age, so it counts as current)", both)
    assert.are.equal("TradeSkillMaster first (its data has no age, so it counts as current), then Auctionator (seen in the last "
        .. MakeSpace.Live.MAX_AGE_DAYS .. " days)", tsmFirst)
  end)

  it("is not thrown by a TSM_API that raises an error for a name it does not have", function()
    _G.TSM_API = setmetatable({}, { __index = function(_, key) error("Unknown API: " .. tostring(key)) end })
    local ok, found = pcall(MakeSpace.Live.TsmApi)
    _G.TSM_API = nil
    assert.is_true(ok)
    assert.is_nil(found)
  end)

  it("is only found when TSM_API has the price call", function()
    _G.TSM_API = {}
    assert.is_nil(MakeSpace.Live.TsmApi())
    _G.TSM_API = tsm(1)
    assert.is_truthy(MakeSpace.Live.TsmApi())
    _G.TSM_API = nil
    assert.is_nil(MakeSpace.Live.TsmApi())
  end)

  it("says in /makespace why what it reports", function()
    local text = MakeSpace.Live.DescribeTsm(item, tsm(400))
    assert.is_truthy(text:find("TradeSkillMaster", 1, true))
    assert.is_truthy(text:find("DBMarket", 1, true))
    assert.is_truthy(text:find("400", 1, true))
    assert.are.equal("TradeSkillMaster: not found", MakeSpace.Live.DescribeTsm(item, nil))
    assert.is_truthy(MakeSpace.Live.DescribeTsm(item, tsm(nil)):find("no usable price", 1, true))
  end)
end)

describe("Live: annotating an item", function()
  it("puts the price, its age, steadiness, the old price and the source on the item", function()
    local real = MakeSpace.Live.FreshPrice
    MakeSpace.Live.FreshPrice = function() return 400, 1, true, nil, nil, "tsm" end
    local item = { link = "x" }
    MakeSpace.Live.Annotate(item)
    MakeSpace.Live.FreshPrice = real
    assert.are.equal(400, item.livePrice)
    assert.are.equal(1, item.liveAge)
    assert.is_true(item.liveSteady)
    assert.is_nil(item.stalePrice)
    assert.are.equal("tsm", item.liveSource)
  end)

  it("leaves TradeSkillMaster out for a suffix item whose link has no bonus ids", function()
    local tsm = { GetCustomPriceValue = function() return 900 end }
    assert.is_nil(MakeSpace.Live.ReadTsm({ id = 1234, versionKey = "25:-26" }, tsm))
    assert.are.equal(900, MakeSpace.Live.ReadTsm({ id = 1234, versionKey = "25:0" }, tsm))
  end)
end)
