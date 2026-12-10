-- MakeSpace: starting a scan from the game, and reading a list another addon asked for
-- (the listener, the query hook and the first answer).

MakeSpace = nil
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/scan.lua")

local function fakeFrame(list)
  local frame = { scripts = {}, events = {} }
  function frame:SetScript(name, fn) self.scripts[name] = fn end
  function frame:RegisterEvent(name) self.events[name] = true end
  function frame:UnregisterEvent(name) self.events[name] = nil end
  list[#list + 1] = frame
  return frame
end

describe("Scan: starting from the game", function()
  local saved = {}
  local frames
  local answered
  local said

  local function install(options)
    options = options or {}
    for _, name in ipairs({ "CreateFrame", "date", "time", "GetTime", "debugprofilestop", "C_AuctionHouse",
                            "UnitFactionGroup", "GetNormalizedRealmName", "GetCurrentRegion", "Enum",
                            "C_GameRules", "MakeSpaceAccountDB", "print", "hooksecurefunc" }) do
      saved[name] = _G[name]
    end
    frames, answered, said = {}, 0, {}
    _G.CreateFrame = function() return fakeFrame(frames) end
    _G.date = function() return "2026-12-08" end
    _G.time = function() return 1000000 end
    _G.GetTime = function() return 50 end
    _G.debugprofilestop = function() return 0 end
    _G.print = function(text) said[#said + 1] = text end
    -- The game's hooksecurefunc: the hook runs after the original, with its arguments.
    _G.hooksecurefunc = function(tbl, name, hook)
      local original = tbl[name]
      tbl[name] = function(...) local result = original(...) hook(...) return result end
    end
    _G.UnitFactionGroup = function() return "Horde" end
    _G.GetNormalizedRealmName = function() return "" end
    _G.GetCurrentRegion = function() return 3 end
    _G.Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
    _G.C_GameRules = { IsGameRuleActive = function() return false end }
    _G.MakeSpaceAccountDB = {}
    local one = {}
    for id = 1, options.rows or 1 do
      one[id] = { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0 }, minPrice = 100, totalQuantity = 5 }
    end
    _G.Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 },
                AuctionHouseFilter = { PoorQuality = 1, CommonQuality = 2, UncommonQuality = 3, RareQuality = 4,
                                       EpicQuality = 5 },
                AuctionHouseSortOrder = { Price = 4 } }
    _G.C_AuctionHouse = {
      SendBrowseQuery = function()
        if options.answerInside then
          for _, f in ipairs(frames) do
            if f.scripts.OnEvent then answered = answered + 1 f.scripts.OnEvent(f, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
          end
        end
      end,
      GetBrowseResults = function() return one end,
      HasFullBrowseResults = function() return true end,
      RequestMoreBrowseResults = function() end,
    }
    dofile("src/scan.lua")                    -- a fresh listener, as on the first scan of a session
    MakeSpace.Scan.HouseOpened("Horde", true)
  end

  local function restore()
    for name, value in pairs(saved) do _G[name] = value end
  end

  it("listens before it asks, so an answer inside the asking call is not lost", function()
    install({ answerInside = true })
    local started = MakeSpace.Scan.StartFromGame()
    local run = MakeSpace.Scan.Session.run
    local state = run and run.state
    local text = MakeSpace.Scan.TraceText()
    restore()
    assert.are.equal(true, started)
    assert.are.equal(1, answered)
    assert.are.equal("reading", state)
    assert.is_truthy(text:find("asked the game", 1, true))
    assert.is_truthy(text:find("first rows arrived", 1, true))
  end)

  it("listens for the game's rows while it runs, and stops once it is done", function()
    install({})
    MakeSpace.Scan.StartFromGame()
    local frame = frames[1]
    local listening = frame.events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED and frame.events.AUCTION_HOUSE_BROWSE_RESULTS_ADDED
    frame.scripts.OnEvent(frame, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    for _ = 1, 5 do if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame) end end
    local stopped = frame.scripts.OnUpdate == nil
    local kept = MakeSpace.Scan.Stored(MakeSpaceAccountDB, "eu.PvE", "Horde")
    restore()
    assert.are.equal(true, listening)
    assert.are.equal(true, stopped)
    assert.is_truthy(kept)
  end)

  local function ticks(frame, n)
    for _ = 1, n or 20 do if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame) end end
  end
  local function askAsAnAddon(query)
    C_AuctionHouse.SendBrowseQuery(query)
    local frame = frames[1]
    frame.scripts.OnEvent(frame, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    ticks(frame)
  end
  local WHOLE = { searchString = "", sorts = {}, filters = { 1, 2, 3, 4, 5 }, itemClassFilters = {} }

  it("keeps listening after a scan, so a list another addon asks for is not missed", function()
    install({})
    MakeSpace.Scan.StartFromGame()
    local frame = frames[1]
    frame.scripts.OnEvent(frame, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    ticks(frame, 5)
    local listening = frame.scripts.OnEvent ~= nil and frame.events.AUCTION_HOUSE_BROWSE_RESULTS_ADDED == true
    restore()
    assert.are.equal(true, listening)
  end)

  it("makes one listener, however often it is asked to watch", function()
    install({})
    MakeSpace.Scan.Watch()
    MakeSpace.Scan.Watch()
    MakeSpace.Scan.StartFromGame()
    local count = #frames
    restore()
    assert.are.equal(1, count)
  end)

  it("reads a whole list another addon asked for, and says so once in chat", function()
    install({ rows = 800 })
    MakeSpace.Scan.Watch()
    askAsAnAddon(WHOLE)
    local kept = MakeSpace.Scan.Stored(MakeSpaceAccountDB, "eu.PvE", "Horde")
    local lines = #said
    local text = said[1]
    local trace = MakeSpace.Scan.TraceText()
    restore()
    assert.is_truthy(kept)
    assert.are.equal(800, kept.stats.items)
    assert.are.equal(1, lines)
    assert.is_truthy(text:find("Read the prices from the auction house", 1, true))
    assert.is_truthy(trace:find("another addon", 1, true))
  end)

  it("leaves a list that was asked for with a search, whatever its size", function()
    install({ rows = 800 })
    MakeSpace.Scan.Watch()
    askAsAnAddon({ searchString = "linen", sorts = {}, filters = {}, itemClassFilters = {} })
    local kept = MakeSpace.Scan.Stored(MakeSpaceAccountDB, "eu.PvE", "Horde")
    local trace = MakeSpace.Scan.TraceText()
    restore()
    assert.is_nil(kept)
    assert.is_truthy(trace:find("not taken", 1, true))
  end)

  it("does not take a list while the auction house is closed", function()
    install({ rows = 800 })
    MakeSpace.Scan.HouseClosed()
    MakeSpace.Scan.Watch()
    askAsAnAddon(WHOLE)
    local kept = MakeSpace.Scan.Stored(MakeSpaceAccountDB, "eu.PvE", "Horde")
    restore()
    assert.is_nil(kept)
  end)

  it("does not mistake its own scan for another addon's list", function()
    install({ rows = 800 })
    MakeSpace.Scan.StartFromGame()
    local frame = frames[1]
    frame.scripts.OnEvent(frame, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    ticks(frame)
    local trace = MakeSpace.Scan.TraceText()
    restore()
    assert.is_nil(trace:find("another addon", 1, true))
    assert.is_truthy(trace:find("asked the game", 1, true))
  end)

  it("still works when the game has no hooksecurefunc", function()
    install({ rows = 800 })
    _G.hooksecurefunc = nil
    local watching = MakeSpace.Scan.Watch()
    restore()
    assert.are.equal(true, watching)
  end)

  it("says there was no scan this session before one has run", function()
    install({})
    local text = MakeSpace.Scan.TraceText()
    restore()
    assert.are.equal("no scan this session", text)
  end)
end)
