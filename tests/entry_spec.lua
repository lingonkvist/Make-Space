-- The entry point's loot handling: a loot window with no items (gold) must not
-- cost a full bag scan, and one with items must still get one.

local handlers, scans, lootUpdates, hasLoot, planActive, opened, bagsShown, vendorSteps
local setupSteps, liveCleared, scannerCleared, bagAddonRefreshes

local function loadEntry()
  scans, lootUpdates, hasLoot, vendorSteps = 0, 0, false, {}
  planActive, opened, bagsShown = false, 0, false
  handlers = nil
  _G.CreateFrame = function()
    return {
      RegisterEvent = function() end,
      UnregisterEvent = function() end,
      SetScript = function(_, name, fn) if name == "OnEvent" then handlers = fn end end,
    }
  end
  _G.C_Timer = nil
  _G.OpenAllBags = function() opened = opened + 1 end
  _G.CloseAllBags = nil
  _G.ContainerFrameCombinedBags = { IsShown = function() return bagsShown end }
  _G.MakeSpaceDB = nil
  setupSteps, liveCleared, scannerCleared, bagAddonRefreshes = {}, 0, 0, 0
  _G.MakeSpace = {
    Bags = {},
    Settings = { Init = function() setupSteps[#setupSteps + 1] = "init" end },
    SettingsPanel = { Register = function() setupSteps[#setupSteps + 1] = "panel"; return true, {} end },
    Live = { ClearCache = function() liveCleared = liveCleared + 1 end },
    Scanner = {
      ScanAll = function() scans = scans + 1; vendorSteps[#vendorSteps + 1] = "scan" end,
      SetVendorOpen = function(open) vendorSteps[#vendorSteps + 1] = "scanner:" .. tostring(open) end,
      ClearCache = function() scannerCleared = scannerCleared + 1 end,
      HasLoot = function() return hasLoot end,
      RefreshLoot = function() end,
      ClearLoot = function() hasLoot = false end,
      MakeRoomSummary = function() return { active = planActive } end,
    },
    Overlay = {
      UpdateAll = function() end,
      UpdateLoot = function() lootUpdates = lootUpdates + 1 end,
      SetVendorOpen = function(open) vendorSteps[#vendorSteps + 1] = "overlay:" .. tostring(open) end,
      RefreshBagAddons = function() bagAddonRefreshes = bagAddonRefreshes + 1 end,
    },
  }
  dofile("MakeSpace.lua")
end

local frameStandIn = { RegisterEvent = function() end, UnregisterEvent = function() end }
local function fire(event, ...) handlers(frameStandIn, event, ...) end

describe("Entry point: walking into or out of a dungeon", function()
  it("rescans without clearing the cache, since the place is part of the cache key", function()
    loadEntry()
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
      scans, scannerCleared = 0, 0
      fire(event)
      assert.are.equal(1, scans, event)
      assert.are.equal(0, scannerCleared, event)
    end
  end)
end)

describe("Entry point: item data arriving", function()
  it("rescans when item data the scanner asked for has loaded", function()
    loadEntry()
    scans = 0
    fire("ITEM_DATA_LOAD_RESULT")
    assert.are.equal(1, scans)
  end)
end)

describe("Entry point: loot events", function()
  it("does not scan the bags for a window with no items", function()
    loadEntry()
    fire("LOOT_OPENED")
    fire("LOOT_SLOT_CLEARED", 1)
    fire("LOOT_CLOSED")
    assert.are.equal(0, scans)
  end)

  it("does not read the auto-loot flag of LOOT_OPENED as a cleared slot", function()
    loadEntry()
    local cleared = "unset"
    _G.MakeSpace.Scanner.RefreshLoot = function(slot) cleared = slot end
    fire("LOOT_OPENED", 1, false)
    assert.is_nil(cleared)
    fire("LOOT_SLOT_CLEARED", 2)
    assert.are.equal(2, cleared)
  end)

  it("scans when the window opens with items in it", function()
    loadEntry()
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = true end
    fire("LOOT_OPENED")
    assert.are.equal(1, scans)
  end)

  it("scans when the last item is taken, so the plan is taken down", function()
    loadEntry()
    hasLoot = true
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = false end
    fire("LOOT_SLOT_CLEARED", 1)
    assert.are.equal(1, scans)
    -- the banner and button come down with one repaint, not several
    assert.are.equal(1, lootUpdates)
  end)

  it("repaints the loot window twice while loot remains: now, and after Blizzard lays the rows out", function()
    loadEntry()
    local later = {}
    _G.C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
    hasLoot = true
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = true end
    fire("LOOT_SLOT_CLEARED", 1)
    assert.are.equal(1, lootUpdates)
    assert.are.equal(1, #later)
    later[1]()
    assert.are.equal(2, lootUpdates)
    _G.C_Timer = nil
  end)

  it("a burst of loot events in one frame costs one rescan now and one after", function()
    loadEntry()
    local later = {}
    _G.C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
    hasLoot = true
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = true end
    fire("LOOT_OPENED")
    fire("LOOT_SLOT_CLEARED", 1)
    fire("LOOT_SLOT_CLEARED", 2)
    fire("LOOT_SLOT_CLEARED", 3)
    assert.are.equal(1, scans)
    assert.are.equal(1, #later)
    later[1]()
    assert.are.equal(2, scans) -- the events that arrived meanwhile are covered
    assert.are.equal(4, _G.MakeSpace.LootStats.events)
    assert.are.equal(2, _G.MakeSpace.LootStats.scans)
    _G.C_Timer = nil
  end)

  it("no extra rescan after the frame when nothing else arrived", function()
    loadEntry()
    local later = {}
    _G.C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
    hasLoot = true
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = true end
    fire("LOOT_OPENED")
    later[1]()
    assert.are.equal(1, scans)
    _G.C_Timer = nil
  end)

  it("takes the banner down at once when the last item is taken in a burst", function()
    loadEntry()
    local later = {}
    _G.C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
    hasLoot = true
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = true end
    fire("LOOT_OPENED")
    local before = lootUpdates
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = false end
    fire("LOOT_SLOT_CLEARED", 1)
    assert.are.equal(before + 1, lootUpdates)
    _G.C_Timer = nil
  end)

  it("a vendor window sets the flag, rescans, then repaints, and undoes it on close", function()
    loadEntry()
    fire("MERCHANT_SHOW")
    assert.are.equal("scanner:true,scan,overlay:true", table.concat(vendorSteps, ","))
    vendorSteps = {}
    fire("MERCHANT_CLOSED")
    assert.are.equal("scanner:false,scan,overlay:false", table.concat(vendorSteps, ","))
  end)

  it("scans when the window closes with items left, and not otherwise", function()
    loadEntry()
    hasLoot = true
    fire("LOOT_CLOSED")
    assert.are.equal(1, scans)
    fire("LOOT_CLOSED")
    assert.are.equal(1, scans)
  end)

  it("always repaints the loot window parts on close, so the banner and button come down", function()
    loadEntry()
    fire("LOOT_CLOSED")
    fire("LOOT_CLOSED")
    assert.are.equal(2, lootUpdates)
  end)
end)

describe("Entry point: the bags are left alone", function()
  it("never opens them, even when the make-room plan is active", function()
    loadEntry()
    planActive = true
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = true end
    fire("LOOT_OPENED")
    fire("LOOT_SLOT_CLEARED", 1)
    fire("LOOT_CLOSED")
    assert.are.equal(0, opened)
  end)

  it("still scans for the plan when the window opens with items", function()
    loadEntry()
    planActive = true
    _G.MakeSpace.Scanner.RefreshLoot = function() hasLoot = true end
    fire("LOOT_OPENED")
    assert.are.equal(1, scans)
  end)

  it("drops the old open-the-bags setting from saved variables", function()
    loadEntry()
    _G.MakeSpaceDB = { autoOpenBags = true }
    fire("ADDON_LOADED", "MakeSpace")
    assert.is_nil(_G.MakeSpaceDB.autoOpenBags)
  end)
end)

describe("Entry point: settings", function()
  it("fills in the settings, then puts the options panel in the game", function()
    loadEntry()
    fire("ADDON_LOADED", "MakeSpace")
    assert.are.equal("init", setupSteps[1])
    assert.are.equal("panel", setupSteps[2])
  end)

  it("repaints from scratch when a setting changes, and drops kept prices for the price source", function()
    loadEntry()
    fire("ADDON_LOADED", "MakeSpace")
    local before = scans
    _G.MakeSpace.Settings.onChange("priceSource")
    assert.are.equal(1, liveCleared)
    assert.are.equal(1, scannerCleared)
    assert.are.equal(before + 1, scans)
  end)

  it("keeps kept prices for a setting that has nothing to do with them", function()
    loadEntry()
    fire("ADDON_LOADED", "MakeSpace")
    _G.MakeSpace.Settings.onChange("showYellow")
    assert.are.equal(0, liveCleared)
    assert.are.equal(1, scannerCleared)
  end)

  it("does nothing for the tooltip settings: tooltips are read when shown", function()
    loadEntry()
    fire("ADDON_LOADED", "MakeSpace")
    local before = scans
    _G.MakeSpace.Settings.onChange("tooltipVerdict")
    _G.MakeSpace.Settings.onChange("tooltipUses")
    assert.are.equal(before, scans)
    assert.are.equal(0, scannerCleared)
    assert.are.equal(0, bagAddonRefreshes)
  end)

  it("asks the bag addons to redraw, since a change in what is drawn leaves the scan results as they were", function()
    loadEntry()
    fire("ADDON_LOADED", "MakeSpace")
    _G.MakeSpace.Settings.onChange("showYellow")
    assert.are.equal(1, bagAddonRefreshes)
  end)
end)

-- Leave no stand-ins behind for the specs that run after this one.
describe("Entry point: cleanup", function()
  it("removes the globals this spec set", function()
    _G.ContainerFrameCombinedBags = nil
    _G.OpenAllBags = nil
    _G.CloseAllBags = nil
    _G.MakeSpaceDB = nil
    _G.MakeSpace = nil
    assert.is_nil(_G.ContainerFrameCombinedBags)
  end)
end)
