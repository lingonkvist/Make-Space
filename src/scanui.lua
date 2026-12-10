-- MakeSpace: the auction house tab.
-- The words are pure (and tested); the frames are thin.
-- Make Space gets its own tab in the auction house, as the other addons do, through the
-- shared LibAHTab library (adding a tab with the standard PanelTemplates functions
-- taints the bags). It holds the state of the prices, the Scan button and a link to the
-- settings. With Auctionator installed there is no tab: its scan is read instead, and
-- two scanners would only be two tabs. Without the library there is no tab either, and
-- /makespace scan still works.

MakeSpace = MakeSpace or {}
MakeSpace.ScanUI = {}

--- The tab's Scan button: what it does, and how far a running scan is.
-- @param haveFresh boolean|nil  prices are in use, so this is "again"
function MakeSpace.ScanUI.ButtonLabel(running, progress, haveFresh)
  if running then return "Scanning " .. math.floor((progress or 0) * 100) .. "%" end
  return haveFresh and "Scan again" or "Scan prices"
end

local function ageText(days)
  if days == 0 then return "today" end
  return days == 1 and "1 day ago" or (days .. " days ago")
end

--- "6,120" for 6120.
local function withThousands(n)
  local text = tostring(math.floor(n))
  local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

-- From this many days old, prices in use are shown as about to expire.
local WARN_FROM_DAYS = 6

--- What the tab says about the prices: a tone (good, warn, bad, busy), a lead sentence, a
-- line under it, and the Scan button's label.
-- @param s table  running, progress, haveScan (one is stored), usable (it is in use),
--   ageDays, marketKnown, elsewhere (why a scan cannot be used from this auction house)
function MakeSpace.ScanUI.TabState(s)
  local maxDays = MakeSpace.Scan and MakeSpace.Scan.MAX_AGE_DAYS or 7
  local state = { button = MakeSpace.ScanUI.ButtonLabel(s.running, s.progress, s.usable) }
  if s.running then
    state.tone, state.lead = "busy", "Scanning"
    local phase = s.phase or ((s.progress or 0) > 0 and "reading" or (s.received or 0) > 0 and "receiving" or "waiting")
    if phase == "reading" then
      state.detail = "Reading the prices. Keep the auction house open."
    elseif phase == "receiving" then
      state.detail = "Receiving prices from the game, " .. withThousands(s.received or 0)
          .. " so far. Keep the auction house open."
    else
      state.detail = "Waiting for the game to send the prices. Keep the auction house open."
    end
  elseif s.usable and (s.ageDays or 0) < WARN_FROM_DAYS then
    state.tone, state.lead = "good", "Prices are up to date"
    state.detail = "You scanned " .. ageText(s.ageDays or 0) .. ". A scan stays good for " .. maxDays
        .. " days, then it is time to scan again."
  elseif s.usable then
    state.tone, state.lead = "warn", "Prices are " .. s.ageDays .. " days old"
    state.detail = "They are about to expire: after " .. maxDays .. " days Make Space stops using a scan."
        .. " Scan again to keep your green dots."
  elseif s.marketKnown == false then
    state.tone, state.lead = "bad", "No prices"
    state.detail = "Make Space can't tell which kind of realm you play on (normal, PvP, RP or Hardcore),"
        .. " so it can't use a scan."
  elseif s.haveScan then
    state.tone, state.lead = "bad", "Prices are out of date"
    local old = "Your last scan is " .. (s.ageDays or 0) .. " days old, so Make Space has stopped using it. "
    state.detail = old .. (s.elsewhere or "Scan again to get green dots back on items that might sell well.")
  else
    state.tone, state.lead = "bad", "No prices yet"
    state.detail = "Make Space checks what your items sell for at the auction house, so it never tells you to"
        .. " delete something valuable. " .. (s.elsewhere or "Scan to get started, it takes about half a minute.")
  end
  return state
end

--- The row for the player's own scan in the list of price sources.
-- @param items number|nil  items priced by the stored scan, nil when there is none
function MakeSpace.ScanUI.ScanRow(items, ageDays, usable)
  if not items then return "No scan yet." end
  return withThousands(items) .. " items, scanned " .. ageText(ageDays or 0) .. (usable and "" or ". Not used.")
end

--- How the sources are used, under "Where prices come from".
MakeSpace.ScanUI.RULE_TEXT = "If you use TradeSkillMaster, Make Space uses its prices first."
    .. " Your own scan fills in everything it does not cover."

--- The line about what a missing price is costing, or nil when nothing is waiting.
function MakeSpace.ScanUI.WaitingText(count)
  if not count or count < 1 then return nil end
  if count == 1 then return "1 item in your bags is waiting for a price before Make Space can judge it." end
  return count .. " items in your bags are waiting for a price before Make Space can judge them."
end

-- ---------------------------------------------------------------------------
-- The game side. Everything below only runs in the game.

local function now() return (_G.time or os.time)() end

--- Does Make Space build its own tab? Not when Auctionator is installed: its scan is read.
function MakeSpace.ScanUI.WantsTab()
  return not (MakeSpace.Live and MakeSpace.Live.Api and MakeSpace.Live.Api() ~= nil)
end

-- The tab. Built once, when the auction house first opens and the library is there.
local TAB_ID = "MakeSpace"
local tab -- the widgets of the tab
local tabFailed = false -- the library could not make the tab: not tried again every visit

local TONE_COLORS = {
  good = { 0.25, 0.68, 0.35 }, warn = { 0.85, 0.65, 0.13 },
  bad = { 0.82, 0.29, 0.23 }, busy = { 0.23, 0.48, 0.82 },
}

local function ahTabLibrary()
  if not LibStub then return nil end
  local ok, lib = pcall(LibStub, "LibAHTab-1-0", true)
  if ok and type(lib) == "table" and lib.CreateTab then return lib end
  return nil
end

local function storedAgeDays(scan)
  if not (scan and type(scan.time) == "number") then return nil end
  return math.max(0, math.floor((now() - scan.time) / 86400))
end

local function waitingCount()
  local scanner = MakeSpace.Scanner
  if not (scanner and scanner.WaitingForPrices) then return 0 end
  local ok, count = pcall(scanner.WaitingForPrices)
  return ok and count or 0
end

local function refreshTab()
  if not tab then return end
  local market, faction = MakeSpace.Scan.GameKey()
  local why = MakeSpace.Scan.CannotStartBecause(faction, market)
  local elsewhere = MakeSpace.Scan.HouseReason(faction)
  local running = MakeSpace.Scan.IsRunning()
  local scan = MakeSpace.Scan.Stored(MakeSpaceAccountDB, market, faction)
  local usable = MakeSpace.Scan.Usable(MakeSpaceAccountDB, market, faction, now()) ~= nil
  local age = storedAgeDays(scan)
  local state = MakeSpace.ScanUI.TabState({
    running = running, progress = MakeSpace.Scan.Progress(), received = MakeSpace.Scan.Received(), phase = MakeSpace.Scan.Phase(), haveScan = scan ~= nil, usable = usable,
    ageDays = age, marketKnown = not tostring(market):find("unknown", 1, true),
    elsewhere = elsewhere,
  })
  local color = TONE_COLORS[state.tone]
  tab.dot:SetColorTexture(color[1], color[2], color[3], 1)
  tab.lead:SetText(state.lead)
  tab.detail:SetText(state.detail)
  tab.scan:SetText(state.button)
  if why or running then tab.scan:Disable() else tab.scan:Enable() end
  -- A reason that is already the card's own words is not said twice.
  tab.reason:SetText((running or why == elsewhere) and "" or why or "")
  if running then
    tab.bar:SetValue(MakeSpace.Scan.Progress())
    tab.bar:Show()
  else
    tab.bar:Hide()
  end
  tab.scanRow:SetText(MakeSpace.ScanUI.ScanRow(scan and scan.stats and scan.stats.items, age, usable))
  tab.waiting:SetText(MakeSpace.ScanUI.WaitingText(waitingCount()) or "")
end

local function buildTab(library)
  -- The panel covers the whole area between the title bar and the gold bar, over what
  -- the other tabs leave standing (the category sidebar and its lines), with a plain
  -- dark background of its own.
  local ah = _G.AuctionHouseFrame
  local panel = CreateFrame("Frame", "MakeSpaceScanTab", ah)
  panel:SetPoint("TOPLEFT", ah, "TOPLEFT", 3, -26)
  panel:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -3, 30)
  if panel.SetFrameLevel and ah.GetFrameLevel then
    local level = ah:GetFrameLevel()
    if type(level) == "number" then panel:SetFrameLevel(level + 20) end
  end
  local background = panel:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(panel)
  background:SetColorTexture(0.07, 0.07, 0.07, 1)
  local widgets = { panel = panel }
  local MARGIN = 20

  local function text(parent, font, justify)
    local line = parent:CreateFontString(nil, "OVERLAY", font)
    line:SetJustifyH(justify or "LEFT")
    return line
  end

  local title = text(panel, "GameFontNormalHuge")
  title:SetPoint("TOPLEFT", panel, "TOPLEFT", MARGIN, -MARGIN)
  title:SetText("Make Space")
  local subtitle = text(panel, "GameFontDisable")
  subtitle:SetPoint("LEFT", title, "RIGHT", 12, -2)
  subtitle:SetText("Auction prices")

  -- The state of the prices, with the one thing to do about it.
  local card = CreateFrame("Frame", nil, panel, "BackdropTemplate")
  card:SetPoint("TOPLEFT", panel, "TOPLEFT", MARGIN, -(MARGIN + 40))
  card:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -MARGIN, -(MARGIN + 40))
  card:SetHeight(100)
  if card.SetBackdrop then
    card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    card:SetBackdropColor(0.04, 0.04, 0.035, 1)
    card:SetBackdropBorderColor(0.5, 0.42, 0.2, 1)
  end
  widgets.dot = card:CreateTexture(nil, "ARTWORK")
  widgets.dot:SetSize(12, 12)
  widgets.dot:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -20)
  -- Round: the colour is cut to a circle with a mask (a square if the game has no masks).
  if card.CreateMaskTexture and widgets.dot.AddMaskTexture then
    local mask = card:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(widgets.dot)
    widgets.dot:AddMaskTexture(mask)
  end
  widgets.scan = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
  widgets.scan:SetSize(130, 26)
  widgets.scan:SetPoint("RIGHT", card, "RIGHT", -16, 0)
  widgets.scan:SetScript("OnClick", function() MakeSpace.Scan.StartFromGame() refreshTab() end)
  widgets.lead = text(card, "GameFontHighlightLarge")
  widgets.lead:SetPoint("TOPLEFT", card, "TOPLEFT", 38, -16)
  widgets.lead:SetPoint("RIGHT", widgets.scan, "LEFT", -16, 0)
  widgets.detail = text(card, "GameFontDisable")
  widgets.detail:SetPoint("TOPLEFT", widgets.lead, "BOTTOMLEFT", 0, -6)
  widgets.detail:SetPoint("RIGHT", widgets.scan, "LEFT", -16, 0)
  widgets.bar = CreateFrame("StatusBar", nil, card)
  widgets.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  widgets.bar:SetStatusBarColor(0.23, 0.48, 0.82)
  widgets.bar:SetMinMaxValues(0, 1)
  widgets.bar:SetHeight(10)
  widgets.bar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 38, 12)
  widgets.bar:SetPoint("BOTTOMRIGHT", widgets.scan, "BOTTOMLEFT", -16, 0)
  widgets.reason = text(panel, "GameFontNormalSmall")
  widgets.reason:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 2, -6)
  widgets.reason:SetPoint("RIGHT", card, "RIGHT")

  -- Where the prices come from.
  local heading = text(panel, "GameFontNormal")
  heading:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -34)
  heading:SetText("Where prices come from")
  local note = text(panel, "GameFontDisable")
  note:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
  note:SetPoint("RIGHT", card, "RIGHT")
  note:SetText(MakeSpace.ScanUI.RULE_TEXT)
  local function row(label, above)
    local name = text(panel, "GameFontHighlight")
    name:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -10)
    name:SetWidth(150)
    name:SetText(label)
    local value = text(panel, "GameFontDisable")
    value:SetPoint("LEFT", name, "RIGHT", 8, 0)
    value:SetPoint("RIGHT", card, "RIGHT")
    return value, name
  end
  local scanRow, scanName = row("Your scan", note)
  widgets.scanRow = scanRow
  widgets.waiting = text(panel, "GameFontHighlight")
  widgets.waiting:SetPoint("TOPLEFT", scanName, "BOTTOMLEFT", 0, -24)

  -- The footer: the settings.
  local settings = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  settings:SetSize(130, 24)
  settings:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -MARGIN, 16)
  settings:SetText("Open settings")
  settings:SetScript("OnClick", function() if MakeSpace.SettingsPanel then MakeSpace.SettingsPanel.Open() end end)

  local waited = 0
  panel:SetScript("OnShow", refreshTab)
  panel:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + (elapsed or 0)
    if waited >= 0.25 then waited = 0 refreshTab() end
  end)

  tab = widgets
  local created = pcall(library.CreateTab, library, TAB_ID, panel, "Make Space", "Make Space")
  if not created then tab = nil end
  return created
end

--- The auction house opened (after Scan.HouseOpened has noted which house it is).
function MakeSpace.ScanUI.HouseOpened()
  if not CreateFrame then return end
  if not _G.AuctionHouseFrame then return end
  local library = ahTabLibrary()
  if library and not tab and not tabFailed and MakeSpace.ScanUI.WantsTab() then
    tabFailed = not buildTab(library)
  end
  if tab then refreshTab() end
end

--- Forget every frame built so far. For tests, which start each case on a fresh game.
function MakeSpace.ScanUI.Reset()
  tab, tabFailed = nil, false
end
