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

  it("waits longer each time: 3 days, then 7, then 14, and 14 after that", function()
    local db, at = {}, NOW
    for _, days in ipairs({ 3, 7, 14, 14, 14 }) do
      MakeSpace.Scan.PromptShown(db, at)
      MakeSpace.Scan.PromptLater(db, at)
      assert.are.equal(false, (MakeSpace.Scan.ShouldPrompt(db, needing(), at + days * DAY - HOUR)))
      assert.are.equal(true, (MakeSpace.Scan.ShouldPrompt(db, needing(), at + days * DAY)))
      at = at + days * DAY
    end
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
  local State = function(s) return MakeSpace.ScanUI.TabState(s) end

  it("labels its button with what it does, and how far a scan is", function()
    assert.are.equal("Scan prices", MakeSpace.ScanUI.ButtonLabel(false, 0))
    assert.are.equal("Scan again", MakeSpace.ScanUI.ButtonLabel(false, 0, true))
    assert.are.equal("Scanning 40%", MakeSpace.ScanUI.ButtonLabel(true, 0.4))
    assert.are.equal("Scanning 0%", MakeSpace.ScanUI.ButtonLabel(true, nil))
  end)

  it("says it is waiting for the game before any listing has been read, and reading after", function()
    local waiting = State({ marketKnown = true, running = true, progress = 0 })
    assert.are.equal("Scanning", waiting.lead)
    assert.is_truthy(waiting.detail:find("Waiting for the game", 1, true))
    local reading = State({ marketKnown = true, running = true, progress = 0.4 })
    assert.is_truthy(reading.detail:find("Reading every listing", 1, true))
  end)

  it("says how many listings have arrived while the game is still sending them", function()
    local receiving = State({ marketKnown = true, running = true, progress = 0.3, received = 123456, phase = "receiving" })
    assert.is_truthy(receiving.detail:find("Receiving the listings from the game, 123456 so far", 1, true))
    local waiting = State({ marketKnown = true, running = true, progress = 0, phase = "waiting" })
    assert.is_truthy(waiting.detail:find("several minutes", 1, true))
    local reading = State({ marketKnown = true, running = true, progress = 0.9, phase = "reading" })
    assert.is_truthy(reading.detail:find("Reading every listing", 1, true))
  end)

  it("says on the tab where to scan instead, when this auction house cannot be used", function()
    local why = "Make Space cannot use a scan from here. Try again in your faction's main city."
    local none = State({ marketKnown = true, elsewhere = why })
    assert.are.equal("No prices yet", none.lead)
    assert.is_truthy(none.detail:find(why, 1, true))
    assert.is_nil(none.detail:find("takes a few minutes", 1, true))
    local old = State({ marketKnown = true, haveScan = true, ageDays = 9, elsewhere = why })
    assert.are.equal("Prices are out of date", old.lead)
    assert.is_truthy(old.detail:find(why, 1, true))
    local good = State({ marketKnown = true, usable = true, ageDays = 1, elsewhere = why })
    assert.are.equal("Prices are up to date", good.lead)
  end)

  it("says the auction house is closed, not that it is the wrong one, when it is not open", function()
    local ctx = { enabled = true, open = false, ownHouse = false, knownMarket = true, usable = false, running = false }
    local show, reason = MakeSpace.Scan.ShouldPrompt({}, ctx, 1000000)
    assert.are.equal(false, show)
    assert.is_truthy(reason:find("not open", 1, true))
  end)

  it("makes no offer at a house a scan cannot be used from", function()
    local ctx = { enabled = true, ownHouse = false, knownMarket = true, usable = false, running = false }
    local show, reason = MakeSpace.Scan.ShouldPrompt({}, ctx, 1000000)
    assert.are.equal(false, show)
    assert.is_truthy(reason)
  end)

  it("says there are no prices yet, and how long a scan takes", function()
    local s = State({ marketKnown = true })
    assert.are.equal("bad", s.tone)
    assert.are.equal("No prices yet", s.lead)
    assert.are.equal("Scan prices", s.button)
    assert.is_truthy(s.detail:find("takes a few minutes", 1, true))
    assert.is_nil(s.detail:find("20 seconds", 1, true))
  end)

  it("says prices are in use, and for how long a scan counts", function()
    local s = State({ haveScan = true, usable = true, ageDays = 2, marketKnown = true })
    assert.are.equal("good", s.tone)
    assert.are.equal("Prices are up to date", s.lead)
    assert.are.equal("Scanned 2 days ago. A scan is used for 7 days.", s.detail)
    assert.are.equal("Scan again", s.button)
    assert.are.equal("Scanned today. A scan is used for 7 days.", State({ usable = true, ageDays = 0 }).detail)
    assert.are.equal("Scanned 1 day ago. A scan is used for 7 days.", State({ usable = true, ageDays = 1 }).detail)
  end)

  it("warns when prices in use are about to stop counting", function()
    local s = State({ haveScan = true, usable = true, ageDays = 6, marketKnown = true })
    assert.are.equal("warn", s.tone)
    assert.are.equal("Prices are 6 days old", s.lead)
    assert.is_truthy(s.detail:find("older than 7 days is not used", 1, true))
  end)

  it("says when the last scan is too old to use", function()
    local s = State({ haveScan = true, usable = false, ageDays = 9, marketKnown = true })
    assert.are.equal("bad", s.tone)
    assert.are.equal("Prices are out of date", s.lead)
    assert.is_truthy(s.detail:find("9 days old", 1, true))
  end)

  it("says so when the ruleset cannot be told, without showing the market key", function()
    local s = State({ haveScan = false, marketKnown = false })
    assert.are.equal("No prices", s.lead)
    assert.is_truthy(s.detail:find("which ruleset you play", 1, true))
  end)

  it("shows a running scan as busy, whatever else is true", function()
    local s = State({ running = true, progress = 0.4, usable = true, ageDays = 2, marketKnown = true })
    assert.are.equal("busy", s.tone)
    assert.are.equal("Scanning", s.lead)
    assert.are.equal("Scanning 40%", s.button)
  end)

  it("never puts the market key in a sentence the player reads", function()
    for _, s in ipairs({ { marketKnown = true }, { usable = true, ageDays = 3 }, { usable = true, ageDays = 6 },
        { haveScan = true, ageDays = 9 }, { marketKnown = false }, { running = true } }) do
      local state = State(s)
      assert.is_nil((state.lead .. " " .. state.detail):find("%a%a%.%a%a"))
    end
    assert.is_nil(MakeSpace.ScanUI.ScanRow(6120, 2, true):find("eu", 1, true))
  end)

  it("describes the player's scan in the list of sources", function()
    assert.are.equal("No scan yet.", MakeSpace.ScanUI.ScanRow(nil, nil, false))
    assert.are.equal("6,120 items, scanned 2 days ago", MakeSpace.ScanUI.ScanRow(6120, 2, true))
    assert.are.equal("812 items, scanned today", MakeSpace.ScanUI.ScanRow(812, 0, true))
    assert.are.equal("1,234,567 items, scanned 1 day ago. Not used.", MakeSpace.ScanUI.ScanRow(1234567, 1, false))
  end)

  it("says which price addons it found", function()
    local a, t = MakeSpace.ScanUI.AddonRows(true, false)
    assert.is_truthy(a:find("Found", 1, true))
    assert.are.equal("Not installed.", t)
    a, t = MakeSpace.ScanUI.AddonRows(false, true)
    assert.are.equal("Not installed.", a)
    assert.is_truthy(t:find("Found", 1, true))
  end)

  it("says how many items wait for a price, and nothing when none does", function()
    assert.is_nil(MakeSpace.ScanUI.WaitingText(0))
    assert.is_nil(MakeSpace.ScanUI.WaitingText(nil))
    assert.are.equal("1 item in your bags is waiting for a price.", MakeSpace.ScanUI.WaitingText(1))
    assert.are.equal("7 items in your bags are waiting for a price.", MakeSpace.ScanUI.WaitingText(7))
  end)
end)

describe("Scan offer words", function()
  it("says what is missing, what a scan does, how long it takes and to keep the house open", function()
    local text = MakeSpace.ScanUI.PromptText()
    assert.is_truthy(text:find("Without recent auction prices", 1, true))
    assert.is_truthy(text:find("no green dot", 1, true))
    assert.is_truthy(text:find("takes a few minutes", 1, true))
    assert.is_truthy(text:find("Keep the auction house open", 1, true))
    assert.is_nil(text:find("20 seconds", 1, true))
    assert.are.equal("Scan the auction house?", MakeSpace.ScanUI.PROMPT_TITLE)
  end)

  it("tells which source the items in the bags are priced from", function()
    local text = MakeSpace.ScanUI.InUseText({ auctionator = 9, tsm = 0, scan = 4, none = 1 })
    assert.are.equal("Items in your bags that can be sold at auction: 9 priced by Auctionator,"
        .. " 4 priced by your scan, 1 with no price.", text)
    assert.is_nil(text:find("TradeSkillMaster", 1, true))
    assert.is_truthy(MakeSpace.ScanUI.InUseText({ tsm = 2 }):find("2 priced by TradeSkillMaster", 1, true))
    assert.is_truthy(MakeSpace.ScanUI.InUseText({ auctionator = 0, tsm = 0, scan = 0, none = 0 })
        :find("No items in your bags can be sold at auction", 1, true))
    assert.is_truthy(MakeSpace.ScanUI.InUseText(nil):find("No items", 1, true))
  end)

  it("grays the scan button with the time left while the game does not allow another scan", function()
    assert.are.equal("Scan again in 12:05", MakeSpace.ScanUI.ButtonLabel(false, 0, true, 725))
    assert.are.equal("Scan again in 0:09", MakeSpace.ScanUI.ButtonLabel(false, 0, true, 9))
    assert.are.equal("Scanning 40%", MakeSpace.ScanUI.ButtonLabel(true, 0.4, true, 725))
    local s = MakeSpace.ScanUI.TabState({ marketKnown = true, usable = true, ageDays = 0, cooldown = 725 })
    assert.are.equal("Scan again in 12:05", s.button)
    assert.are.equal("good", s.tone)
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
    function frame:SetChecked(value) self.checked = value end
    function frame:GetChecked() return self.checked end
    function frame:CreateFontString() return fake() end
    frames[#frames + 1] = frame
    everyFrame[#everyFrame + 1] = frame
    return frame
  end

  local function game()
    frames, everyFrame = {}, {}
    MakeSpace.ScanUI.Reset()
    _G.CreateFrame = function(kind) local frame = fake() frame.kind = kind return frame end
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

  local function checkbox() for _, f in ipairs(everyFrame) do if f.kind == "CheckButton" then return f end end end

  local function withSettings(fn)
    local saved, said, print_ = MakeSpace.Settings, {}, _G.print
    local set = {}
    MakeSpace.Settings = { Set = function(key, value) set[key] = value end, Get = function() return true end }
    _G.print = function(text) said[#said + 1] = text end
    local ok, err = pcall(fn, set, said)
    MakeSpace.Settings, _G.print = saved, print_
    assert.is_truthy(ok, err)
  end

  it("switches the offer off for good when Don't ask again is ticked and it is closed", function()
    withSettings(function(set, said)
      game()
      MakeSpace.ScanUI.HouseOpened()
      checkbox():SetChecked(true)
      popup():Hide()
      assert.are.equal(false, set.scanPrompt)
      assert.is_nil(MakeSpaceAccountDB.scanPrompt.laters)
      assert.are.equal(1, #said)
      assert.is_truthy(said[1]:find("won't offer to scan again", 1, true))
    end)
  end)

  it("honours a ticked Don't ask again also when the player scans", function()
    withSettings(function(set)
      game()
      local start, started = MakeSpace.Scan.StartFromGame, 0
      MakeSpace.Scan.StartFromGame = function() started = started + 1 end
      MakeSpace.ScanUI.HouseOpened()
      checkbox():SetChecked(true)
      for _, f in ipairs(everyFrame) do
        if f.kind == "Button" and f.text == "Scan now" then f.scripts.OnClick() end
      end
      MakeSpace.Scan.StartFromGame = start
      assert.are.equal(1, started)
      assert.are.equal(false, set.scanPrompt)
    end)
  end)

  it("leaves the offer on, and counts Later, when Don't ask again is not ticked", function()
    withSettings(function(set, said)
      game()
      MakeSpace.ScanUI.HouseOpened()
      popup():Hide()
      assert.is_nil(set.scanPrompt)
      assert.are.equal(0, #said)
      assert.are.equal(1, MakeSpaceAccountDB.scanPrompt.laters)
    end)
  end)

  it("starts every offer with the box unticked", function()
    game()
    MakeSpace.ScanUI.HouseOpened()
    checkbox():SetChecked(true)
    MakeSpace.ScanUI.HouseClosed()
    MakeSpaceAccountDB.scanPrompt = nil
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(false, checkbox().checked)
  end)

  it("does not offer at the wrong house", function()
    game()
    MakeSpace.Scan.HouseOpened("Alliance", true)
    MakeSpace.ScanUI.HouseOpened()
    assert.is_nil(popup())
    assert.is_nil(MakeSpaceAccountDB.scanPrompt)
  end)

  it("shows the offer on request, whatever was said before, without counting it", function()
    game()
    MakeSpaceAccountDB.scanPrompt = { laters = 2, snoozeUntil = NOW + 99 * 86400, lastShown = NOW }
    assert.are.equal(true, MakeSpace.ScanUI.PreviewOffer())
    assert.is_truthy(popup().shown)
    popup():Hide()
    assert.are.equal(2, MakeSpaceAccountDB.scanPrompt.laters)
    assert.are.equal(NOW, MakeSpaceAccountDB.scanPrompt.lastShown)
  end)

  it("says to open the auction house when the offer is asked for with it closed", function()
    game()
    _G.AuctionHouseFrame = nil
    local said = {}
    local realPrint = _G.print
    _G.print = function(text) said[#said + 1] = text end
    local shown = MakeSpace.ScanUI.PreviewOffer()
    _G.print = realPrint
    assert.are.equal(false, shown)
    assert.is_nil(popup())
    assert.is_truthy(said[1]:find("Open the auction house first", 1, true))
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
  local shown = {}
  local made
  local function fake(kind)
    local frame = { scripts = {}, kind = kind }
    setmetatable(frame, { __index = function(self, key) return function(me) return me end end })
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:CreateFontString() return fake("text") end
    function frame:SetText(text) self.text = text end
    shown[#shown + 1] = frame
    return frame
  end

  local function game(library)
    MakeSpace.ScanUI.Reset()
    made = {}
    _G.CreateFrame = function(kind) return fake(kind) end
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
    MakeSpace.Live = { StatusLine = function() return "none found" end, Api = function() return nil end,
                       TsmApi = function() return nil end }
    shown = {}
    MakeSpace.Scan.HouseOpened("Horde", true)
  end

  local function library(fails)
    return { CreateTab = function(self, id, frame, text, header)
      if fails then error("no") end
      made[#made + 1] = { id = id, frame = frame, text = text, header = header }
    end }
  end

  it("is made once, with a header, when the library is there", function()
    local lib = library()
    game(lib)
    MakeSpace.ScanUI.HouseOpened()
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(1, #made)
    assert.are.equal("Make Space", made[1].text)
    assert.are.equal("Make Space", made[1].header)
  end)

  local function texts()
    local all = {}
    for _, frame in ipairs(shown) do
      local text = rawget(frame, "text")
      if type(text) == "string" then all[text] = true end
    end
    return all
  end

  it("shows the state, the sources and a settings button, and no market key", function()
    game(library())
    MakeSpace.ScanUI.HouseOpened()
    local seen = texts()
    assert.is_truthy(seen["No prices yet"])
    assert.is_truthy(seen["Open settings"])
    assert.is_truthy(seen["Scan prices"])
    assert.is_truthy(seen["No scan yet."])
    assert.is_truthy(seen["Not installed."])
    for text in pairs(seen) do assert.is_nil(text:find("eu.Pv", 1, true)) end
  end)

  it("makes no tab, and nothing breaks, when there is no library", function()
    game(nil)
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(0, #made)
  end)

  it("makes no tab, and nothing breaks, when the library cannot make it", function()
    game(library(true))
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(0, #made)
  end)

  it("does not build the tab's frames again on every visit when the library cannot make it", function()
    game(library(true))
    local built = 0
    local make = _G.CreateFrame
    _G.CreateFrame = function(kind, name, ...) if name == "MakeSpaceScanTab" then built = built + 1 end return make(kind, name, ...) end
    MakeSpace.ScanUI.HouseOpened()
    MakeSpace.ScanUI.HouseOpened()
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(1, built)
  end)
end)
