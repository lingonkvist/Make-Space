-- MakeSpace: the words on the auction house tab, and when the tab is built.

MakeSpace = nil
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/scan.lua")
dofile("src/scanui.lua")

local DAY = 86400
local NOW = 100 * DAY

describe("Scan tab words", function()
  local State = function(s) return MakeSpace.ScanUI.TabState(s) end

  it("labels its button with what it does, and how far a scan is", function()
    assert.are.equal("Scan prices", MakeSpace.ScanUI.ButtonLabel(false, 0))
    assert.are.equal("Scan again", MakeSpace.ScanUI.ButtonLabel(false, 0, true))
    assert.are.equal("Scanning 40%", MakeSpace.ScanUI.ButtonLabel(true, 0.4))
    assert.are.equal("Scanning 0%", MakeSpace.ScanUI.ButtonLabel(true, nil))
  end)

  it("says it is waiting for the game before any price has been read, and reading after", function()
    local waiting = State({ marketKnown = true, running = true, progress = 0 })
    assert.are.equal("Scanning", waiting.lead)
    assert.is_truthy(waiting.detail:find("Waiting for the game", 1, true))
    local reading = State({ marketKnown = true, running = true, progress = 0.4 })
    assert.is_truthy(reading.detail:find("Reading the prices", 1, true))
  end)

  it("says how many prices have arrived while the game is still sending them", function()
    local receiving = State({ marketKnown = true, running = true, progress = 0.3, received = 123456, phase = "receiving" })
    assert.is_truthy(receiving.detail:find("Receiving prices from the game, 123,456 so far", 1, true))
    local waiting = State({ marketKnown = true, running = true, progress = 0, phase = "waiting" })
    assert.is_truthy(waiting.detail:find("Waiting for the game to send the prices", 1, true))
    local reading = State({ marketKnown = true, running = true, progress = 0.9, phase = "reading" })
    assert.is_truthy(reading.detail:find("Reading the prices", 1, true))
  end)

  it("says on the tab where to scan instead, when this auction house cannot be used", function()
    local why = "This is not your faction's auction house, and prices differ between them. Scan in your faction's main city."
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

  it("says there are no prices yet, and how long a scan takes", function()
    local s = State({ marketKnown = true })
    assert.are.equal("bad", s.tone)
    assert.are.equal("No prices yet", s.lead)
    assert.are.equal("Scan prices", s.button)
    assert.is_truthy(s.detail:find("about half a minute", 1, true))
    assert.is_nil(s.detail:find("20 seconds", 1, true))
  end)

  it("says prices are in use, and for how long a scan counts", function()
    local s = State({ haveScan = true, usable = true, ageDays = 2, marketKnown = true })
    assert.are.equal("good", s.tone)
    assert.are.equal("Prices are up to date", s.lead)
    assert.is_truthy(s.detail:find("You scanned 2 days ago. A scan stays good for 7 days", 1, true))
    assert.are.equal("Scan again", s.button)
    assert.is_truthy(State({ usable = true, ageDays = 0 }).detail:find("You scanned today.", 1, true))
    assert.is_truthy(State({ usable = true, ageDays = 1 }).detail:find("You scanned 1 day ago.", 1, true))
  end)

  it("warns when prices in use are about to stop counting", function()
    local s = State({ haveScan = true, usable = true, ageDays = 6, marketKnown = true })
    assert.are.equal("warn", s.tone)
    assert.are.equal("Prices are 6 days old", s.lead)
    assert.is_truthy(s.detail:find("after 7 days Make Space stops using a scan", 1, true))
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
    assert.is_truthy(s.detail:find("which kind of realm you play on (normal, PvP, RP or Hardcore)", 1, true))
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

  it("says how many items wait for a price, and nothing when none does", function()
    assert.is_nil(MakeSpace.ScanUI.WaitingText(0))
    assert.is_nil(MakeSpace.ScanUI.WaitingText(nil))
    assert.are.equal("1 item in your bags is waiting for a price before Make Space can judge it.", MakeSpace.ScanUI.WaitingText(1))
    assert.are.equal("7 items in your bags are waiting for a price before Make Space can judge them.", MakeSpace.ScanUI.WaitingText(7))
  end)
end)


describe("Scan tab sources", function()
  it("says where prices come from, with the price addons first and the scan filling in", function()
    local rule = MakeSpace.ScanUI.RULE_TEXT
    assert.is_truthy(rule:find("If you use TradeSkillMaster, Make Space uses its prices first", 1, true))
    assert.is_truthy(rule:find("Your own scan fills in everything it does not cover", 1, true))
    -- The tab is not built with Auctionator installed, so it would only be dead text.
    assert.is_nil(rule:find("Auctionator", 1, true))
  end)

  it("keeps the time left out of the button, which only says scan again", function()
    assert.are.equal("Scan again", MakeSpace.ScanUI.ButtonLabel(false, 0, true))
    assert.are.equal("Scanning 40%", MakeSpace.ScanUI.ButtonLabel(true, 0.4, true))
    local s = MakeSpace.ScanUI.TabState({ marketKnown = true, usable = true, ageDays = 0 })
    assert.are.equal("Scan again", s.button)
    assert.are.equal("good", s.tone)
  end)

  it("has no offer, no popup and no cooldown in its words", function()
    assert.is_nil(MakeSpace.ScanUI.PromptText)
    assert.is_nil(MakeSpace.ScanUI.PROMPT_TITLE)
    assert.is_nil(MakeSpace.ScanUI.NeverText)
    assert.is_nil(MakeSpace.ScanUI.PreviewOffer)
    assert.is_nil(MakeSpace.Scan.ShouldPrompt)
    local s = MakeSpace.ScanUI.TabState({ marketKnown = true })
    assert.is_nil((s.lead .. " " .. s.detail):find("wait", 1, true))
  end)
end)

describe("Scan tab: the frames", function()
  local shown = {}
  local made
  local function fake(kind)
    local frame = { scripts = {}, kind = kind }
    setmetatable(frame, { __index = function(self, key) return function(me) return me end end })
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:CreateFontString() return fake("text") end
    function frame:SetText(text) self.text = text end
    function frame:SetPoint(point, relative, relPoint, x, y)
      local points = rawget(self, "points") or {}
      rawset(self, "points", points)
      points[#points + 1] = { point = point, x = x, y = y }
    end
    shown[#shown + 1] = frame
    return frame
  end

  local function game(library, auctionator)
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
    _G.MakeSpaceAccountDB = {}
    MakeSpace.Live = { StatusLine = function() return "none found" end, Api = function() return auctionator and {} or nil end,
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

  it("covers the auction house from just under the title bar to just above the gold bar", function()
    game(library())
    MakeSpace.ScanUI.HouseOpened()
    local points = rawget(made[1].frame, "points")
    assert.are.equal("TOPLEFT", points[1].point)
    assert.are.equal(3, points[1].x)
    assert.are.equal(-26, points[1].y)
    assert.are.equal("BOTTOMRIGHT", points[2].point)
    assert.are.equal(-3, points[2].x)
    assert.are.equal(30, points[2].y)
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
    assert.is_truthy(seen[MakeSpace.ScanUI.RULE_TEXT])
    assert.is_nil(seen["TradeSkillMaster"])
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

describe("Scan tab: Auctionator", function()
  it("is not built when Auctionator is installed: its scan is read instead", function()
    MakeSpace.ScanUI.Reset()
    local made = 0
    _G.CreateFrame = function() return setmetatable({}, { __index = function() return function(me) return me end end }) end
    _G.AuctionHouseFrame = {}
    _G.LibStub = function() return { CreateTab = function() made = made + 1 end } end
    MakeSpace.Live = { Api = function() return {} end, TsmApi = function() return nil end,
                       StatusLine = function() return "" end }
    assert.are.equal(false, MakeSpace.ScanUI.WantsTab())
    MakeSpace.ScanUI.HouseOpened()
    assert.are.equal(0, made)
  end)

  it("is wanted when Auctionator is not installed, or the live prices are not loaded", function()
    MakeSpace.Live = { Api = function() return nil end }
    assert.are.equal(true, MakeSpace.ScanUI.WantsTab())
    MakeSpace.Live = nil
    assert.are.equal(true, MakeSpace.ScanUI.WantsTab())
  end)
end)
