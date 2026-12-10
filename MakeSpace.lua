-- MakeSpace: entry point
-- Registers events, initialises saved variables, hooks bag frames.

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")

local function rescanAll()
  MakeSpace.Scanner.ScanAll()
  MakeSpace.Overlay.UpdateAll()
  -- Looting changes your bags a moment after the loot event, so the plan (and
  -- with it the marks, banner and tooltips) only becomes right on this scan.
  if MakeSpace.Scanner.HasLoot and MakeSpace.Scanner.HasLoot() then
    MakeSpace.Overlay.UpdateLoot()
  end
end

-- Bursts of events (item info arriving for a whole bag, several bag updates
-- in a row) become a single rescan a moment later.
local RESCAN_DELAY_SECONDS = 0.15
local rescanPending = false

local function rescanSoon()
  if not (C_Timer and C_Timer.After) then
    rescanAll()
    return
  end
  if rescanPending then return end
  rescanPending = true
  C_Timer.After(RESCAN_DELAY_SECONDS, function()
    rescanPending = false
    rescanAll()
  end)
end

-- A bank tab the client draws that MakeSpace did not know about: scan it.
MakeSpace.Bags.onNewBankBag = function() rescanSoon() end

-- Auctionator fills its price database while the auction house is open and nothing
-- tells us, so hook where a price is stored and rescan shortly after, once per burst.
local AUCTION_PRICES_RESCAN_DELAY_SECONDS = 2
local auctionPricesPending = false
local auctionatorHooked = false

local function auctionPricesChanged()
  if auctionPricesPending or not (C_Timer and C_Timer.After) then return end
  auctionPricesPending = true
  C_Timer.After(AUCTION_PRICES_RESCAN_DELAY_SECONDS, function()
    auctionPricesPending = false
    MakeSpace.Live.ClearCache()
    rescanAll()
  end)
end

local function hookAuctionatorPrices()
  if auctionatorHooked then return end
  local database = _G.Auctionator and _G.Auctionator.Database
  if not (database and database.SetPrice and hooksecurefunc) then return end
  if pcall(hooksecurefunc, database, "SetPrice", auctionPricesChanged) then
    auctionatorHooked = true
  end
end

-- A new level changes what is outdated. The client can still report the old
-- level for a moment after the event, so the bags are scanned once more after
-- a short wait.
local LEVEL_UP_RESCAN_DELAY_SECONDS = 2
local function onPlayerLevelUp()
  rescanAll()
  if not (C_Timer and C_Timer.After) then return end
  C_Timer.After(LEVEL_UP_RESCAN_DELAY_SECONDS, rescanAll)
end

-- Loot window: read it, work out what is worth a slot, repaint. LOOT_SLOT_CLEARED
-- carries the slot just taken; the client may still report its item and Blizzard
-- re-lays the rows after the event, so repaint now and on the next frame.
-- Fast-loot addons fire a burst of these events in one frame: the first does the
-- full rescan, the rest only note it and the next-frame pass covers them.
local lootStats = { events = 0, scans = 0, lastScanMs = nil }
MakeSpace.LootStats = lootStats
local lootRepaintQueued, lootEventsWaiting = false, false

local function timedRescan()
  local started = debugprofilestop and debugprofilestop()
  rescanAll()
  lootStats.scans = lootStats.scans + 1
  if started then lootStats.lastScanMs = debugprofilestop() - started end
end

local function onLootChanged(self, clearedSlot)
  local hadLoot = MakeSpace.Scanner.HasLoot()
  MakeSpace.Scanner.RefreshLoot(clearedSlot)
  -- Gold, or a window with no items before or after: the bags did not change
  -- and there is no plan to make, so a full scan would only cost time. This is
  -- most loot windows when farming.
  if not (hadLoot or MakeSpace.Scanner.HasLoot()) then return end
  lootStats.events = lootStats.events + 1
  if not MakeSpace.Scanner.HasLoot() then
    -- Last item taken: bring the banner and button down, nothing more to lay out.
    timedRescan()
    MakeSpace.Overlay.UpdateLoot()
    return
  end
  if lootRepaintQueued then
    lootEventsWaiting = true
    return
  end
  timedRescan() -- repaints the loot window itself while loot remains
  if C_Timer and C_Timer.After then
    lootRepaintQueued = true
    C_Timer.After(0, function()
      lootRepaintQueued = false
      if lootEventsWaiting then
        lootEventsWaiting = false
        timedRescan()
      end
      MakeSpace.Overlay.UpdateLoot()
    end)
  end
end

-- The bags are never opened from here (Forever's gamepad UI blocks addon code that
-- does); the banner names what to delete. LOOT_OPENED's first argument is the
-- auto-loot flag, not a cleared slot.
local function onLootOpened(self)
  lootStats.events, lootStats.scans, lootStats.lastScanMs = 0, 0, nil
  onLootChanged(self, nil)
end

local function onLootClosed()
  local hadLoot = MakeSpace.Scanner.HasLoot()
  MakeSpace.Scanner.ClearLoot()
  -- Only a window that had items left has marks and a plan to take down.
  if hadLoot then rescanAll() end
  -- Always: the banner and the delete button come down with the window.
  MakeSpace.Overlay.UpdateLoot()
end

-- A setting changed, from the options panel or a slash command: judge and paint
-- again from scratch. Kept prices only go when the price source changed, and a
-- tooltip is read each time it shows, so those need nothing.
local TOOLTIP_SETTINGS = { tooltipVerdict = true, tooltipUses = true }

local function onSettingChanged(key)
  if TOOLTIP_SETTINGS[key] then return end
  if key == "priceSource" then MakeSpace.Live.ClearCache() end
  rescanAll()
  -- What is drawn may have changed with the scan results the same (yellow dots
  -- off), and Baganator only redraws a button it is asked to.
  MakeSpace.Overlay.RefreshBagAddons()
end

local function onAddonLoaded(self, addonName)
  if addonName ~= "MakeSpace" then return end

  -- Fill in anything missing, so a saved file from an older version (or one
  -- edited by hand) never leaves a nil list for the rest of the addon to trip on.
  MakeSpaceDB = MakeSpaceDB or {}
  MakeSpaceAccountDB = MakeSpaceAccountDB or {}
  MakeSpaceAccountDB.marks = MakeSpaceAccountDB.marks or {}
  MakeSpaceDB.autoOpenBags = nil -- opening the bags for loot was removed
  MakeSpaceDB.version = MakeSpaceDB.version or 1

  -- Settings are account-wide; the old per-character ones move over here. The
  -- panel is registered once the values are in place, so it never sees a nil.
  MakeSpace.Settings.Init()
  MakeSpace.Settings.onChange = onSettingChanged
  MakeSpace.SettingsPanel.Register()

  self:UnregisterEvent("ADDON_LOADED")
end

local function onPlayerLogin(self)
  self:RegisterEvent("BAG_UPDATE_DELAYED")
  self:RegisterEvent("PLAYER_LEVEL_UP")
  self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  self:RegisterEvent("QUEST_TURNED_IN")
  -- Registering an event a client does not have is an error, and it would stop
  -- the rest of the setup. These two only refresh quest hints, so try them safely.
  pcall(self.RegisterEvent, self, "QUEST_ACCEPTED")
  pcall(self.RegisterEvent, self, "QUEST_REMOVED")
  self:RegisterEvent("SKILL_LINES_CHANGED")
  self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  -- A learned recipe can change the bandage the hints suggest. Tried safely: it
  -- only refreshes a hint.
  pcall(self.RegisterEvent, self, "SPELLS_CHANGED")
  -- Equipment sets exist only on some clients; the event is there to refresh which
  -- items they hold.
  pcall(self.RegisterEvent, self, "EQUIPMENT_SETS_CHANGED")
  -- Walking into or out of a dungeon changes which items still matter.
  pcall(self.RegisterEvent, self, "ITEM_DATA_LOAD_RESULT")
  pcall(self.RegisterEvent, self, "PLAYER_ENTERING_WORLD")
  pcall(self.RegisterEvent, self, "ZONE_CHANGED_NEW_AREA")
  self:RegisterEvent("LOOT_OPENED")
  self:RegisterEvent("LOOT_SLOT_CLEARED")
  self:RegisterEvent("LOOT_CLOSED")
  self:RegisterEvent("MERCHANT_SHOW")
  self:RegisterEvent("MERCHANT_CLOSED")
  -- The bank can only be read while it is open. Which of these a client has
  -- differs, and an unknown event must not stop the rest of the setup.
  for _, bankEvent in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
      "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED",
      "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED" }) do
    pcall(self.RegisterEvent, self, bankEvent)
  end

  -- Hook every bag frame's Show so dots appear when bags open: the frame pool is
  -- shared, any frame can hold any bag. Includes the combined-bags frame and
  -- EllesmereUI Bags.
  for _, bagFrame in ipairs(MakeSpace.Overlay.BagWindows()) do
    bagFrame:HookScript("OnShow", rescanAll)
  end

  -- Prices come from the player's own scan, kept per market (region and ruleset) and
  -- house. Without a usable one, a tradable item with no live price gets no green.
  -- The player's own scan is the price data while it is fresh (see Scan.UseOwnPrices).
  MakeSpace.Scan.SelectPrices()
  -- Listen for the game's price lists from now on: one Auctionator (or the Buy tab) asks
  -- for is read too, so Make Space needs no scanner of its own beside it.
  MakeSpace.Scan.Watch()
  -- A finished scan changes the prices every verdict reads.
  MakeSpace.Scan.AfterStore = function()
    MakeSpace.Scan.SelectPrices()
    MakeSpace.Live.ClearCache()
    rescanAll()
  end

  hookAuctionatorPrices()
  -- Auctionator may load after MakeSpace, and its database is made at the first
  -- auction house visit on some builds: try again whenever the house opens.
  -- Closing it also settles prices a scan was still storing.
  pcall(self.RegisterEvent, self, "AUCTION_HOUSE_SHOW")
  pcall(self.RegisterEvent, self, "AUCTION_HOUSE_CLOSED")

  MakeSpace.Tooltip.Init()
  MakeSpace.Commands.Init()
  MakeSpace.Overlay.Init() -- <-- Registers the Baganator corner widget

  print("|cff54de7d[Make Space]|r v" .. MakeSpace.Commands.Version()
    .. " loaded. Type /makespace help for commands.")
end

-- A vendor window changes which grays are green, so rescan before repainting.
local function vendorChanged(open)
  MakeSpace.Scanner.SetVendorOpen(open)
  MakeSpace.Scanner.ScanAll()
  MakeSpace.Overlay.SetVendorOpen(open)
end

local EVENT_HANDLERS = {
  ADDON_LOADED           = onAddonLoaded,
  PLAYER_LOGIN           = onPlayerLogin,
  BAG_UPDATE_DELAYED     = rescanSoon,
  GET_ITEM_INFO_RECEIVED = rescanSoon,
  ITEM_DATA_LOAD_RESULT  = rescanSoon,
  PLAYER_LEVEL_UP        = onPlayerLevelUp,
  QUEST_TURNED_IN        = rescanAll,
  QUEST_ACCEPTED         = rescanAll,
  QUEST_REMOVED          = rescanAll,
  SKILL_LINES_CHANGED    = rescanAll,
  SPELLS_CHANGED         = function(self)
    -- Learning a recipe changes what every copy of it in the bags says.
    MakeSpace.Scanner.ForgetKnownRecipes()
    rescanAll()
  end,
  PLAYER_EQUIPMENT_CHANGED = rescanAll,
  PLAYER_ENTERING_WORLD  = rescanSoon,
  ZONE_CHANGED_NEW_AREA  = rescanSoon,
  EQUIPMENT_SETS_CHANGED = function(self)
    MakeSpace.Scanner.ForgetEquipmentSets()
    rescanAll()
  end,
  LOOT_OPENED            = onLootOpened,
  LOOT_SLOT_CLEARED      = onLootChanged,
  LOOT_CLOSED            = onLootClosed,
  BANKFRAME_OPENED       = function()
    rescanSoon()
    -- Blizzard fills the bank panel after the event; paint once it has.
    if C_Timer and C_Timer.After then
      C_Timer.After(0.5, function() MakeSpace.Overlay.UpdateAll() end)
    end
  end,
  AUCTION_HOUSE_SHOW     = function()
    hookAuctionatorPrices()
    -- The market may not have been known at login: choose the prices again.
    if MakeSpace.Scan.ReselectPrices() then
      MakeSpace.Live.ClearCache()
      rescanAll()
    end
    -- Which house this is decides whose prices a scan would be: the auctioneer's
    -- faction, and none at all for the neutral goblin house.
    local function noteHouse()
      local faction = UnitFactionGroup and select(1, UnitFactionGroup("npc"))
      MakeSpace.Scan.HouseOpened(faction, UnitExists and UnitExists("npc") or false)
      MakeSpace.ScanUI.HouseOpened()
      MakeSpace.Scan.MaybeHint()
    end
    noteHouse()
    -- The auctioneer may not be a unit yet on the frame the window opens: look again
    -- once, so a house that could not be told apart is not lost for the whole visit.
    if MakeSpace.Scan.Session.house == "unknown" and C_Timer and C_Timer.After then
      C_Timer.After(0.5, function()
        if MakeSpace.Scan.Session.ahOpen and MakeSpace.Scan.Session.house == "unknown" then noteHouse() end
      end)
    end
  end,
  AUCTION_HOUSE_CLOSED   = function()
    MakeSpace.Scan.HouseClosed()
    auctionPricesChanged()
  end,
  BANKFRAME_CLOSED       = rescanSoon,
  MERCHANT_SHOW          = function() vendorChanged(true) end,
  MERCHANT_CLOSED        = function() vendorChanged(false) end,
  PLAYERBANKSLOTS_CHANGED = rescanSoon,
  PLAYERBANKBAGSLOTS_CHANGED = rescanSoon,
  PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED = rescanSoon,
}

frame:SetScript("OnEvent", function(self, event, ...)
  local handler = EVENT_HANDLERS[event]
  if handler then handler(self, ...) end
end)
