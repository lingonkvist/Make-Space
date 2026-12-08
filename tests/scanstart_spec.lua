-- MakeSpace: starting a scan from the game (the listener and the first answer).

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

  local function install(options)
    options = options or {}
    for _, name in ipairs({ "CreateFrame", "date", "time", "GetTime", "debugprofilestop", "C_AuctionHouse",
                            "UnitFactionGroup", "GetNormalizedRealmName", "GetCurrentRegion", "Enum",
                            "C_GameRules", "MakeSpaceAccountDB", "print" }) do
      saved[name] = _G[name]
    end
    frames, answered = {}, 0
    _G.CreateFrame = function() return fakeFrame(frames) end
    _G.date = function() return "2026-12-08" end
    _G.time = function() return 1000000 end
    _G.GetTime = function() return 50 end
    _G.debugprofilestop = function() return 0 end
    _G.print = function() end
    _G.UnitFactionGroup = function() return "Horde" end
    _G.GetNormalizedRealmName = function() return "" end
    _G.GetCurrentRegion = function() return 3 end
    _G.Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
    _G.C_GameRules = { IsGameRuleActive = function() return false end }
    _G.MakeSpaceAccountDB = {}
    dofile("src/market.lua")
    _G.C_AuctionHouse = {
      ReplicateItems = function()
        if options.answerInside then
          for _, f in ipairs(frames) do
            if f.scripts.OnEvent then answered = answered + 1 f.scripts.OnEvent(f, "REPLICATE_ITEM_LIST_UPDATE") end
          end
        end
      end,
      GetNumReplicateItems = function() return 3 end,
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
    assert.are.equal("settling", state)
    assert.is_truthy(text:find("asked the game", 1, true))
    assert.is_truthy(text:find("game answered", 1, true))
  end)

  it("listens for the game's answer while it waits, and stops once it has come", function()
    install({})
    MakeSpace.Scan.StartFromGame()
    local frame = frames[1]
    local listening = frame.events.REPLICATE_ITEM_LIST_UPDATE
    frame.scripts.OnEvent(frame, "REPLICATE_ITEM_LIST_UPDATE")
    local after = frame.events.REPLICATE_ITEM_LIST_UPDATE
    restore()
    assert.are.equal(true, listening)
    assert.is_nil(after)
  end)

  it("says there was no scan this session before one has run", function()
    install({})
    local text = MakeSpace.Scan.TraceText()
    restore()
    assert.are.equal("no scan this session", text)
  end)
end)
