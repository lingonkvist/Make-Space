-- MakeSpace: when to offer a scan at the auction house, and what the button says.

MakeSpace = nil
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/scan.lua")
dofile("src/scanui.lua")

local DAY, HOUR = 86400, 3600
local NOW = 100 * DAY

local function needing(extra)
  local ctx = { enabled = true, ownHouse = true, covered = false, usable = false, running = false,
                knownMarket = true }
  for k, v in pairs(extra or {}) do ctx[k] = v end
  return ctx
end

describe("Scan prompt: when to ask", function()
  it("asks the first time prices are missing", function()
    assert.are.equal(true, (MakeSpace.Scan.ShouldPrompt({}, needing(), NOW)))
  end)

  it("never asks when a fresh scan is in use", function()
    assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt({}, needing({ usable = true }), NOW)))
  end)

  it("never asks when Auctionator or TradeSkillMaster covers prices", function()
    assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt({}, needing({ covered = true }), NOW)))
  end)

  it("never asks at someone else's house, while scanning, when switched off, or when the market is unknown", function()
    for _, extra in ipairs({ { ownHouse = false }, { running = true }, { enabled = false },
                             { knownMarket = false } }) do
      assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt({}, needing(extra), NOW)))
    end
  end)

  it("does not ask again within a day of asking", function()
    local db = {}
    MakeSpace.Scan.PromptShown(db, NOW)
    assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt(db, needing(), NOW + 2 * HOUR)))
    assert.are.equal(true, (MakeSpace.Scan.ShouldPrompt(db, needing(), NOW + 21 * HOUR)))
  end)
end)

describe("Scan prompt: Later", function()
  it("the first Later waits three days", function()
    local db = {}
    MakeSpace.Scan.PromptShown(db, NOW)
    MakeSpace.Scan.PromptLater(db, NOW)
    assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt(db, needing(), NOW + 2 * DAY + 23 * HOUR)))
    assert.are.equal(true, (MakeSpace.Scan.ShouldPrompt(db, needing(), NOW + 3 * DAY)))
  end)

  it("after that it asks once a day", function()
    local db = {}
    MakeSpace.Scan.PromptShown(db, NOW)
    MakeSpace.Scan.PromptLater(db, NOW)
    local later = NOW + 3 * DAY
    MakeSpace.Scan.PromptShown(db, later)
    MakeSpace.Scan.PromptLater(db, later)
    assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt(db, needing(), later + 2 * HOUR)))
    assert.are.equal(true, (MakeSpace.Scan.ShouldPrompt(db, needing(), later + 21 * HOUR)))
  end)

  it("starts over after a scan", function()
    local db = {}
    MakeSpace.Scan.PromptShown(db, NOW)
    MakeSpace.Scan.PromptLater(db, NOW)
    MakeSpace.Scan.PromptReset(db)
    assert.are.equal(true, (MakeSpace.Scan.ShouldPrompt(db, needing(), NOW + HOUR)))
    MakeSpace.Scan.PromptShown(db, NOW + HOUR)
    MakeSpace.Scan.PromptLater(db, NOW + HOUR)
    assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt(db, needing(), NOW + 2 * DAY)))
  end)

  it("gives a reason when it does not ask", function()
    local ok, why = MakeSpace.Scan.ShouldPrompt({}, needing({ covered = true }), NOW)
    assert.are.equal(false, ok)
    assert.is_truthy(type(why) == "string")
  end)
end)

describe("Scan button", function()
  it("says what it does, and how far it is while scanning", function()
    assert.are.equal("Scan prices", MakeSpace.ScanUI.ButtonLabel(false, 0))
    assert.are.equal("Scanning 40%", MakeSpace.ScanUI.ButtonLabel(true, 0.4))
    assert.are.equal("Scanning 0%", MakeSpace.ScanUI.ButtonLabel(true, nil))
  end)

  it("explains the prices in use, or that there are none", function()
    local text = MakeSpace.ScanUI.PromptText()
    assert.is_truthy(text:find("about 20 seconds", 1, true))
  end)
end)

describe("Scan prompt: the frames", function()
  local frames, everyFrame = {}, {}
  local function fake()
    local frame = { shown = false, scripts = {} }
    setmetatable(frame, { __index = function(self, key)
      return function(me, ...) return me end
    end })
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false if self.scripts.OnHide then self.scripts.OnHide() end end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:Enable() self.enabled = true end
    function frame:Disable() self.enabled = false end
    function frame:SetText(text) self.text = text end
    function frame:CreateFontString() return fake() end
    frames[#frames + 1] = frame
    everyFrame[#everyFrame + 1] = frame
    return frame
  end

  local function game()
    frames = {}
    _G.CreateFrame = function() return fake() end
    _G.UIParent = fake()
    _G.AuctionHouseFrame = fake()
    _G.UnitFactionGroup = function() return "Horde" end
    _G.GetNormalizedRealmName = function() return "" end
    _G.GetCurrentRegion = function() return 3 end
    _G.Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
    _G.C_GameRules = { IsGameRuleActive = function() return false end }
    _G.time = function() return NOW end
    _G.MakeSpaceAccountDB = {}
    dofile("src/market.lua")
    MakeSpace.Live = { SampleIds = function() return {} end, GivesPrices = function() return false end }
    MakeSpace.Scan.HouseOpened("Horde", true)
  end

  local function popup() for _, f in ipairs(everyFrame) do if f.scripts.OnHide then return f end end end

  it("offers once, and Later is remembered", function()
    game()
    MakeSpace.ScanUI.HouseOpened()
    assert.is_truthy(popup().shown)
    popup():Hide()
    assert.are.equal(1, MakeSpaceAccountDB.scanPrompt.laters)
    -- asked again at once: no, and no second popup
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(false, popup().shown)
  end)

  it("does not offer at the wrong house", function()
    game()
    MakeSpace.Scan.HouseOpened("Alliance", true)
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(false, popup().shown)
    assert.is_nil(MakeSpaceAccountDB.scanPrompt)
  end)

  it("leaves the offer out when a price addon is there", function()
    game()
    MakeSpace.Live = { SampleIds = function() return {} end, GivesPrices = function() return true end }
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(false, popup().shown)
    assert.is_nil(MakeSpaceAccountDB.scanPrompt)
  end)

  it("closing the auction house closes the offer without counting it as Later", function()
    game()
    MakeSpace.ScanUI.HouseOpened()
    MakeSpace.ScanUI.HouseClosed()
    assert.are.equal(false, popup().shown)
    assert.is_nil(MakeSpaceAccountDB.scanPrompt.laters)
  end)
end)

describe("Live: does a price addon give prices", function()
  dofile("src/live.lua")
  local function api(prices, ages)
    return {
      GetAuctionPriceByItemLink = function(_, link) return prices[tonumber(link:match("item:(%d+)"))] end,
      GetAuctionAgeByItemLink = function(_, link) return ages[tonumber(link:match("item:(%d+)"))] end,
    }
  end

  it("samples ids evenly out of a price table", function()
    local prices = {}
    for id = 1, 1000 do prices[id] = 5 end
    local ids = MakeSpace.Live.SampleIds(prices, 40)
    assert.are.equal(40, #ids)
    assert.is_truthy(ids[1] < 50 and ids[40] > 950)
    assert.are.equal(3, #MakeSpace.Live.SampleIds({ [1] = 1, [2] = 1, [3] = 1 }, 40))
  end)

  it("counts Auctionator as covering when it saw most of the items lately", function()
    local ids, prices, ages = {}, {}, {}
    for id = 1, 10 do ids[id] = id; prices[id] = 100; ages[id] = id <= 6 and 1 or 9 end
    assert.are.equal(0.6, MakeSpace.Live.AuctionatorCoverage(ids, api(prices, ages)))
    assert.are.equal(true, MakeSpace.Live.GivesPrices(ids, false, api(prices, ages)))
  end)

  it("does not when its data is old, or empty, or missing", function()
    local ids, prices, ages = {}, {}, {}
    for id = 1, 10 do ids[id] = id; prices[id] = 100; ages[id] = 9 end
    assert.are.equal(false, MakeSpace.Live.GivesPrices(ids, false, api(prices, ages)))
    assert.are.equal(false, MakeSpace.Live.GivesPrices(ids, false, api({}, {})))
    assert.are.equal(0, MakeSpace.Live.AuctionatorCoverage(ids, nil))
    assert.are.equal(0, MakeSpace.Live.AuctionatorCoverage({}, api(prices, ages)))
  end)

  it("counts TradeSkillMaster as covering whenever it is there", function()
    assert.are.equal(true, MakeSpace.Live.GivesPrices({}, {}, nil))
  end)
end)
