-- MakeSpace: the auction house tab, and the offer to scan.
-- The words and the choice of when to ask are pure (and tested); the frames are thin.
-- Make Space gets its own tab in the auction house, as the other addons do, through the
-- shared LibAHTab library (adding a tab with the standard PanelTemplates functions
-- taints the bags). It holds the state of the prices, the Scan button, the offer's
-- checkbox and a link to the settings. The offer is a small dialog that "Later",
-- Escape or a click anywhere outside closes. Without the library there is no tab: the
-- offer and /makespace scan still work.

MakeSpace = MakeSpace or {}
MakeSpace.ScanUI = {}

local PREFIX = "|cff54de7d[Make Space]|r "

--- The tab's Scan button: what it does, and how far a running scan is.
-- @param haveFresh boolean|nil  prices are in use, so this is "again"
-- @param cooldown number|nil  seconds until the game allows another scan
function MakeSpace.ScanUI.ButtonLabel(running, progress, haveFresh, cooldown)
  if running then return "Scanning " .. math.floor((progress or 0) * 100) .. "%" end
  if cooldown then return "Scan again in " .. MakeSpace.Scan.ClockText(cooldown) end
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
--   ageDays, marketKnown, elsewhere (why a scan cannot be used from this auction house),
--   cooldown (seconds until the game allows another scan)
function MakeSpace.ScanUI.TabState(s)
  local maxDays = MakeSpace.Scan and MakeSpace.Scan.MAX_AGE_DAYS or 7
  local state = { button = MakeSpace.ScanUI.ButtonLabel(s.running, s.progress, s.usable, s.cooldown) }
  if s.running then
    state.tone, state.lead = "busy", "Scanning"
    local phase = s.phase or ((s.progress or 0) > 0 and "reading" or (s.received or 0) > 0 and "receiving" or "waiting")
    if phase == "reading" then
      state.detail = "Reading every listing. Keep the auction house open."
    elseif phase == "receiving" then
      state.detail = "Receiving the listings from the game, " .. (s.received or 0)
          .. " so far. Keep the auction house open."
    else
      state.detail = "Waiting for the game to send the listings, which can take several minutes."
          .. " Keep the auction house open."
    end
  elseif s.usable and (s.ageDays or 0) < WARN_FROM_DAYS then
    state.tone, state.lead = "good", "Prices are up to date"
    state.detail = "Scanned " .. ageText(s.ageDays or 0) .. ". A scan is used for " .. maxDays .. " days."
  elseif s.usable then
    state.tone, state.lead = "warn", "Prices are " .. s.ageDays .. " days old"
    state.detail = "A scan older than " .. maxDays .. " days is not used, and tradable items then lose"
        .. " their green until you scan again."
  elseif s.marketKnown == false then
    state.tone, state.lead = "bad", "No prices"
    state.detail = "Make Space cannot tell which ruleset you play, so it cannot use a scan."
  elseif s.haveScan then
    state.tone, state.lead = "bad", "Prices are out of date"
    state.detail = "Your last scan is " .. (s.ageDays or 0) .. " days old and is not used. Tradable items that"
        .. " might sell well get no green until you scan again."
    if s.elsewhere then state.detail = "Your last scan is " .. (s.ageDays or 0) .. " days old and is not used. "
        .. s.elsewhere end
  else
    state.tone, state.lead = "bad", "No prices yet"
    state.detail = "Without prices, tradable items that might sell well get no green. "
        .. (s.elsewhere or "A scan reads every listing here and takes a few minutes.")
  end
  return state
end

--- The row for the player's own scan in the list of price sources.
-- @param items number|nil  items priced by the stored scan, nil when there is none
function MakeSpace.ScanUI.ScanRow(items, ageDays, usable)
  if not items then return "No scan yet." end
  return withThousands(items) .. " items, scanned " .. ageText(ageDays or 0) .. (usable and "" or ". Not used.")
end

--- The rows for Auctionator and TradeSkillMaster in the list of price sources.
function MakeSpace.ScanUI.AddonRows(hasAuctionator, hasTsm)
  return hasAuctionator and "Found. Prices seen in the last 3 days are used first." or "Not installed.",
      hasTsm and "Found. Its market value is used." or "Not installed."
end

--- Which source the prices of the items in the bags come from, in a sentence.
-- @param counts table  { auctionator = n, tsm = n, scan = n, none = n } of tradable items
function MakeSpace.ScanUI.InUseText(counts)
  counts = counts or {}
  local parts = {}
  if (counts.auctionator or 0) > 0 then parts[#parts + 1] = counts.auctionator .. " priced by Auctionator" end
  if (counts.tsm or 0) > 0 then parts[#parts + 1] = counts.tsm .. " priced by TradeSkillMaster" end
  if (counts.scan or 0) > 0 then parts[#parts + 1] = counts.scan .. " priced by your scan" end
  if (counts.none or 0) > 0 then parts[#parts + 1] = counts.none .. " with no price" end
  if #parts == 0 then return "No items in your bags can be sold at auction." end
  return "Items in your bags that can be sold at auction: " .. table.concat(parts, ", ") .. "."
end

--- The line about what a missing price is costing, or nil when nothing is waiting.
function MakeSpace.ScanUI.WaitingText(count)
  if not count or count < 1 then return nil end
  if count == 1 then return "1 item in your bags is waiting for a price." end
  return count .. " items in your bags are waiting for a price."
end

--- The words of the offer.
function MakeSpace.ScanUI.PromptText()
  return "Without recent auction prices, Make Space can't tell which of your items are worth more at"
      .. " auction than at a vendor, so they get no green dot. A scan reads every listing and takes"
      .. " a few minutes. Keep the auction house open until it is done."
end

--- The heading of the offer.
MakeSpace.ScanUI.PROMPT_TITLE = "Scan the auction house?"

--- What is said once, when the player asks not to be offered a scan again.
function MakeSpace.ScanUI.NeverText()
  return "Make Space won't offer to scan again. You can turn the offer back on in the Make Space tab."
end

-- ---------------------------------------------------------------------------
-- The game side. Everything below only runs in the game.

local prompt, catcher

local function now() return (_G.time or os.time)() end

local function context()
  local market, faction = MakeSpace.Scan.GameKey()
  local usable = MakeSpace.Scan.Usable(MakeSpaceAccountDB, market, faction, now())
  return {
    enabled = MakeSpace.Settings == nil or MakeSpace.Settings.Get("scanPrompt") ~= false,
    open = MakeSpace.Scan.Session.ahOpen,
    ownHouse = MakeSpace.Scan.HouseReason(faction) == nil,
    knownMarket = not tostring(market):find("unknown", 1, true),
    usable = usable ~= nil,
    running = MakeSpace.Scan.IsRunning(),
  }
end

local function hidePrompt()
  if catcher then catcher:Hide() end
  if prompt then prompt:Hide() end
end

-- "Don't ask again" was ticked: switch the offer off, the same setting as the tab's
-- checkbox, and say so once.
local function applyNever()
  if not (prompt and prompt.never and prompt.never:GetChecked() == true) then return false end
  if MakeSpace.Settings then MakeSpace.Settings.Set("scanPrompt", false) end
  print(PREFIX .. MakeSpace.ScanUI.NeverText())
  return true
end

-- Closed without scanning: this counts as "Later", unless the offer was switched off.
local function dismissed()
  if not (prompt and prompt.open) then return end
  prompt.open = false
  -- A preview (/makespace offer) is not an offer: closing it is not a "Later".
  if not applyNever() and not prompt.preview then MakeSpace.Scan.PromptLater(MakeSpaceAccountDB, now()) end
  hidePrompt()
end

local function scanNow()
  if prompt then prompt.open = false end
  applyNever()
  hidePrompt()
  MakeSpace.Scan.StartFromGame()
end

local function buildPrompt()
  prompt = CreateFrame("Frame", "MakeSpaceScanPrompt", UIParent, "BackdropTemplate")
  prompt:SetSize(380, 230)
  prompt:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  prompt:SetFrameStrata("FULLSCREEN_DIALOG")
  prompt:EnableMouse(true)
  if prompt.SetBackdrop then
    prompt:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32,
      edgeSize = 32, insets = { left = 8, right = 8, top = 8, bottom = 8 } })
  end
  local title = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", prompt, "TOP", 0, -20)
  title:SetText(MakeSpace.ScanUI.PROMPT_TITLE)
  local text = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("TOP", title, "BOTTOM", 0, -12)
  text:SetWidth(330)
  text:SetJustifyH("LEFT")
  text:SetText(MakeSpace.ScanUI.PromptText())
  -- The checkbox and its words are one block, centred under the text.
  local neverRow = CreateFrame("Frame", nil, prompt)
  neverRow:SetHeight(26)
  neverRow:SetPoint("BOTTOM", prompt, "BOTTOM", 0, 46)
  prompt.never = CreateFrame("CheckButton", nil, neverRow, "UICheckButtonTemplate")
  prompt.never:SetPoint("LEFT", neverRow, "LEFT", 0, 0)
  local neverLabel = neverRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  neverLabel:SetPoint("LEFT", prompt.never, "RIGHT", 4, 0)
  neverLabel:SetText("Don't ask again")
  local labelWidth = neverLabel.GetStringWidth and neverLabel:GetStringWidth()
  if type(labelWidth) ~= "number" then labelWidth = 100 end
  neverRow:SetWidth(26 + 4 + labelWidth)
  local scan = CreateFrame("Button", nil, prompt, "UIPanelButtonTemplate")
  scan:SetSize(110, 24)
  scan:SetPoint("BOTTOMRIGHT", prompt, "BOTTOM", -6, 16)
  scan:SetText("Scan now")
  scan:SetScript("OnClick", scanNow)
  local later = CreateFrame("Button", nil, prompt, "UIPanelButtonTemplate")
  later:SetSize(110, 24)
  later:SetPoint("BOTTOMLEFT", prompt, "BOTTOM", 6, 16)
  later:SetText("Later")
  later:SetScript("OnClick", dismissed)
  prompt:SetScript("OnHide", dismissed) -- Escape closes it through UISpecialFrames
  if UISpecialFrames then table.insert(UISpecialFrames, "MakeSpaceScanPrompt") end
  -- A click anywhere else closes it: a frame over the whole screen, just behind.
  catcher = CreateFrame("Frame", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("DIALOG")
  catcher:EnableMouse(true)
  catcher:SetScript("OnMouseDown", dismissed)
end

local function showPrompt(preview)
  if not CreateFrame then return end
  if not prompt then buildPrompt() end
  prompt.preview = preview == true
  if not prompt.preview then MakeSpace.Scan.PromptShown(MakeSpaceAccountDB, now()) end
  prompt.open = true
  prompt.never:SetChecked(false)
  catcher:Show()
  prompt:Show()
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
  local why = MakeSpace.Scan.CannotStartBecause(faction, market, MakeSpaceAccountDB, now())
  local elsewhere = MakeSpace.Scan.HouseReason(faction)
  local running = MakeSpace.Scan.IsRunning()
  local cooldown = not running and MakeSpace.Scan.CooldownLeft(MakeSpaceAccountDB, now()) or nil
  local scan = MakeSpace.Scan.Stored(MakeSpaceAccountDB, market, faction)
  local usable = MakeSpace.Scan.Usable(MakeSpaceAccountDB, market, faction, now()) ~= nil
  local age = storedAgeDays(scan)
  local state = MakeSpace.ScanUI.TabState({
    running = running, progress = MakeSpace.Scan.Progress(), received = MakeSpace.Scan.Received(), phase = MakeSpace.Scan.Phase(), haveScan = scan ~= nil, usable = usable,
    ageDays = age, marketKnown = not tostring(market):find("unknown", 1, true),
    elsewhere = elsewhere, cooldown = cooldown,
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
  local addon, tsm = MakeSpace.ScanUI.AddonRows(MakeSpace.Live.Api() ~= nil, MakeSpace.Live.TsmApi() ~= nil)
  tab.scanRow:SetText(MakeSpace.ScanUI.ScanRow(scan and scan.stats and scan.stats.items, age, usable))
  tab.auctionatorRow:SetText(addon)
  tab.tsmRow:SetText(tsm)
  local scanner = MakeSpace.Scanner
  local counts = scanner and scanner.PriceSources and scanner.PriceSources() or nil
  tab.inUse:SetText(MakeSpace.ScanUI.InUseText(counts))
  tab.waiting:SetText(MakeSpace.ScanUI.WaitingText(waitingCount()) or "")
  if MakeSpace.Settings then tab.offer:SetChecked(MakeSpace.Settings.Get("scanPrompt") ~= false) end
end

local function buildTab(library)
  -- The panel covers the whole area between the title bar and the gold bar, over what
  -- the other tabs leave standing (the category sidebar and its lines), with a plain
  -- dark background of its own.
  local ah = _G.AuctionHouseFrame
  local panel = CreateFrame("Frame", "MakeSpaceScanTab", ah)
  panel:SetPoint("TOPLEFT", ah, "TOPLEFT", 3, -34)
  panel:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -3, 38)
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
  widgets.scan:SetSize(160, 26)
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
  note:SetText("For each item, a recent price from Auctionator or TradeSkillMaster is used first, and your scan"
      .. " otherwise.")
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
  local auctionatorRow, auctionatorName = row("Auctionator", scanName)
  local tsmRow, tsmName = row("TradeSkillMaster", auctionatorName)
  widgets.scanRow, widgets.auctionatorRow, widgets.tsmRow = scanRow, auctionatorRow, tsmRow
  widgets.inUse = text(panel, "GameFontHighlight")
  widgets.inUse:SetPoint("TOPLEFT", tsmName, "BOTTOMLEFT", 0, -24)
  widgets.inUse:SetPoint("RIGHT", card, "RIGHT")
  widgets.waiting = text(panel, "GameFontHighlight")
  widgets.waiting:SetPoint("TOPLEFT", widgets.inUse, "BOTTOMLEFT", 0, -8)

  -- The footer: the offer, and the settings.
  widgets.offer = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  widgets.offer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", MARGIN - 4, 14)
  widgets.offer:SetScript("OnClick", function(self)
    if MakeSpace.Settings then MakeSpace.Settings.Set("scanPrompt", self:GetChecked() == true) end
  end)
  local offerLabel = text(panel, "GameFontHighlight")
  offerLabel:SetPoint("LEFT", widgets.offer, "RIGHT", 4, 0)
  offerLabel:SetText("Offer to scan when prices are missing")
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

--- For /makespace status: whether the offer would show now, or why not.
function MakeSpace.ScanUI.OfferStatus()
  local ok, show, why = pcall(function()
    return MakeSpace.Scan.ShouldPrompt(MakeSpaceAccountDB or {}, context(), now())
  end)
  if not ok then return "unknown" end
  return show and "would show at the auction house" or ("not shown: " .. tostring(why))
end

--- The auction house opened (after Scan.HouseOpened has noted which house it is).
function MakeSpace.ScanUI.HouseOpened()
  if not CreateFrame then return end
  local parent = _G.AuctionHouseFrame
  if not parent then return end
  local library = ahTabLibrary()
  if library and not tab and not tabFailed then tabFailed = not buildTab(library) end
  if tab then refreshTab() end
  local ok, show = pcall(function() return MakeSpace.Scan.ShouldPrompt(MakeSpaceAccountDB, context(), now()) end)
  if ok and show then showPrompt() end
end

--- /makespace offer: show the offer now, whatever was said before, to see how it looks.
-- It is not counted as asked or as "Later".
function MakeSpace.ScanUI.PreviewOffer()
  local parent = _G.AuctionHouseFrame
  if not (parent and parent.IsShown and parent:IsShown()) then
    print(PREFIX .. "Open the auction house first, then type /makespace offer.")
    return false
  end
  showPrompt(true)
  return true
end

--- The auction house closed: the offer goes with it, and is not counted as asked.
function MakeSpace.ScanUI.HouseClosed()
  if prompt and prompt.open then
    prompt.open = false
    hidePrompt()
  end
end

--- Forget every frame built so far. For tests, which start each case on a fresh game.
function MakeSpace.ScanUI.Reset()
  prompt, catcher, tab, tabFailed = nil, nil, nil, false
end
