-- MakeSpace: when to offer a scan at the auction house, and what the button says.

MakeSpace = nil
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/scan.lua")
dofile("src/scanui.lua")

local DAY, HOUR = 86400, 3600
local NOW = 100 * DAY

local function needing(extra)
  local ctx = { enabled = true, ownHouse = true, usable = false, running = false,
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
    local ok, why = MakeSpace.Scan.ShouldPrompt({}, needing({ usable = true }), NOW)
    assert.are.equal(false, ok)
    assert.is_truthy(type(why) == "string")
  end)
end)

describe("Scan tab words", function()
  it("labels its button with what it does, and how far a scan is", function()
    assert.are.equal("Scan prices", MakeSpace.ScanUI.ButtonLabel(false, 0))
    assert.are.equal("Scanning 40%", MakeSpace.ScanUI.ButtonLabel(true, 0.4))
    assert.are.equal("Scanning 0%", MakeSpace.ScanUI.ButtonLabel(true, nil))
  end)

  it("says in its opening words how long a scan takes", function()
    assert.is_truthy(MakeSpace.ScanUI.TabIntro():find("about 20 seconds", 1, true))
  end)
end)

describe("Scan footer line", function()
  local Footer = function(...) return MakeSpace.ScanUI.FooterText(...) end

  it("says there are no prices yet, and offers the scan", function()
    assert.are.equal("Make Space: no prices yet - Scan", Footer(false, 0, nil, false, true))
  end)

  it("says how old the prices in use are", function()
    assert.are.equal("Make Space prices: from today - Scan", Footer(false, 0, 0, true, true))
    assert.are.equal("Make Space prices: 1 day old - Scan", Footer(false, 0, 1, true, true))
    assert.are.equal("Make Space prices: 4 days old - Scan", Footer(false, 0, 4, true, true))
  end)

  it("says when an old scan is not used", function()
    assert.are.equal("Make Space prices: 9 days old, not used - Scan", Footer(false, 0, 9, false, true))
  end)

  it("offers no Scan where a scan cannot start", function()
    assert.are.equal("Make Space: no prices yet", Footer(false, 0, nil, false, false))
  end)

  it("shows the progress of a running scan", function()
    assert.are.equal("Make Space: scanning 40%", Footer(true, 0.4, nil, false, false))
    assert.are.equal("Make Space: scanning 0%", Footer(true, nil, nil, false, true))
  end)

  it("explains the offer in about 20 seconds", function()
    assert.is_truthy(MakeSpace.ScanUI.PromptText():find("about 20 seconds", 1, true))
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

  it("closing the auction house closes the offer without counting it as Later", function()
    game()
    MakeSpace.ScanUI.HouseOpened()
    MakeSpace.ScanUI.HouseClosed()
    assert.are.equal(false, popup().shown)
    assert.is_nil(MakeSpaceAccountDB.scanPrompt.laters)
  end)
end)

describe("Scan prompt: the tab", function()
  local made, footerBuilt
  local function fake(kind)
    local frame = { scripts = {}, kind = kind }
    setmetatable(frame, { __index = function(self, key) return function(me) return me end end })
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:CreateFontString() return fake("text") end
    return frame
  end

  local function game(library)
    MakeSpace.ScanUI.Reset()
    made, footerBuilt = {}, false
    _G.CreateFrame = function(kind, name)
      if name == "MakeSpaceScanButton" then footerBuilt = true end
      return fake(kind)
    end
    _G.UIParent = fake("parent")
    _G.AuctionHouseFrame = fake("ah")
    _G.LibStub = library and function() return library end or nil
    _G.UnitFactionGroup = function() return "Horde" end
    _G.GetNormalizedRealmName = function() return "" end
    _G.GetCurrentRegion = function() return 3 end
    _G.Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
    _G.C_GameRules = { IsGameRuleActive = function() return false end }
    _G.time = function() return NOW end
    _G.MakeSpaceAccountDB = { scanPrompt = { lastShown = NOW } } -- no popup in these
    dofile("src/market.lua")
    MakeSpace.Live = { StatusLine = function() return "none found" end }
    MakeSpace.Scan.HouseOpened("Horde", true)
  end

  local function library(fails)
    return { CreateTab = function(self, id, frame, text, header)
      if fails then error("no") end
      made[#made + 1] = { id = id, frame = frame, text = text, header = header }
    end }
  end

  it("is made once, with a header, when the library is there, and the footer is not", function()
    local lib = library()
    game(lib)
    MakeSpace.ScanUI.HouseOpened()
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(1, #made)
    assert.are.equal("Make Space", made[1].text)
    assert.are.equal("Make Space", made[1].header)
    assert.are.equal(false, footerBuilt)
  end)

  it("falls back to the footer line when there is no library", function()
    game(nil)
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(0, #made)
    assert.are.equal(true, footerBuilt)
  end)

  it("falls back to the footer line when the library cannot make the tab", function()
    game(library(true))
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(true, footerBuilt)
  end)
end)
