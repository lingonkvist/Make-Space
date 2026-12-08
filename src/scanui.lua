-- MakeSpace: the scan button on the auction house window, and the offer to scan.
-- The words and the choice of when to ask are pure (and tested); the frames are thin.
-- Make Space gets its own tab in the auction house, as the other addons do, through the
-- shared LibAHTab library (adding a tab with the standard PanelTemplates functions
-- taints the bags). It holds the state of the prices, the Scan button, the offer's
-- checkbox and a link to the settings. Where the library is not there the control is one
-- quiet line of small gray text in the window's footer instead: "Make Space prices:
-- 2 days old - Scan". The offer
-- is a small dialog that "Later", Escape or a click anywhere outside closes.

MakeSpace = MakeSpace or {}
MakeSpace.ScanUI = {}

local PREFIX = "|cff54de7d[Make Space]|r "

--- The footer line: the state of the prices, and "Scan" when a scan can be started.
-- @param running boolean  a scan is running
-- @param progress number|nil  0 to 1
-- @param ageDays number|nil  age of the stored scan, nil when there is none
-- @param usable boolean  the stored scan is in use
-- @param canScan boolean  this is a house where a scan can start
function MakeSpace.ScanUI.FooterText(running, progress, ageDays, usable, canScan)
  if running then return "Make Space: scanning " .. math.floor((progress or 0) * 100) .. "%" end
  local text
  if not ageDays then
    text = "Make Space: no prices yet"
  else
    local age = ageDays == 0 and "from today" or ageDays == 1 and "1 day old" or (ageDays .. " days old")
    text = "Make Space prices: " .. age .. (usable and "" or ", not used")
  end
  if canScan then text = text .. " - Scan" end
  return text
end

--- The tab's Scan button: what it does, and how far a running scan is.
function MakeSpace.ScanUI.ButtonLabel(running, progress)
  if not running then return "Scan prices" end
  return "Scanning " .. math.floor((progress or 0) * 100) .. "%"
end

--- The tab's opening words.
function MakeSpace.ScanUI.TabIntro()
  return "Make Space judges what is safe to delete by what things sell for. Prices come from"
      .. " Auctionator or TradeSkillMaster when they have them, and from a scan of this"
      .. " auction house, which sees every listing and takes about 20 seconds."
end

--- The words of the offer.
function MakeSpace.ScanUI.PromptText()
  return "Make Space has no recent auction prices, so it plays safe with items that might"
      .. " sell well.\n\nScan the auction house now? It takes about 20 seconds."
end

-- ---------------------------------------------------------------------------
-- The game side. Everything below only runs in the game.

local button, prompt, catcher

local function now() return (_G.time or os.time)() end

local function context()
  local market, faction = MakeSpace.Scan.GameKey()
  local usable = MakeSpace.Scan.Usable(MakeSpaceAccountDB, market, faction, now())
  return {
    enabled = MakeSpace.Settings == nil or MakeSpace.Settings.Get("scanPrompt") ~= false,
    ownHouse = MakeSpace.Scan.CannotStartBecause(faction) == nil,
    knownMarket = not tostring(market):find("unknown", 1, true),
    usable = usable ~= nil,
    running = MakeSpace.Scan.IsRunning(),
  }
end

local function hidePrompt()
  if catcher then catcher:Hide() end
  if prompt then prompt:Hide() end
end

-- Closed without scanning: this counts as "Later".
local function dismissed()
  if not (prompt and prompt.open) then return end
  prompt.open = false
  MakeSpace.Scan.PromptLater(MakeSpaceAccountDB, now())
  hidePrompt()
end

local function scanNow()
  if prompt then prompt.open = false end
  hidePrompt()
  MakeSpace.Scan.StartFromGame()
end

local function buildPrompt()
  prompt = CreateFrame("Frame", "MakeSpaceScanPrompt", UIParent, "BackdropTemplate")
  prompt:SetSize(340, 150)
  prompt:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  prompt:SetFrameStrata("FULLSCREEN_DIALOG")
  prompt:EnableMouse(true)
  if prompt.SetBackdrop then
    prompt:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32,
      edgeSize = 32, insets = { left = 8, right = 8, top = 8, bottom = 8 } })
  end
  local text = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  text:SetPoint("TOP", prompt, "TOP", 0, -20)
  text:SetWidth(300)
  text:SetJustifyH("LEFT")
  text:SetText(MakeSpace.ScanUI.PromptText())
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

local function showPrompt()
  if not CreateFrame then return end
  if not prompt then buildPrompt() end
  MakeSpace.Scan.PromptShown(MakeSpaceAccountDB, now())
  prompt.open = true
  catcher:Show()
  prompt:Show()
end

local GRAY = { 0.6, 0.6, 0.6 }

local function storedAgeDays(market, faction)
  local scan = MakeSpace.Scan.Stored(MakeSpaceAccountDB, market, faction)
  if not (scan and type(scan.time) == "number") then return nil end
  return math.max(0, math.floor((now() - scan.time) / 86400))
end

local function refreshFooter()
  if not button then return end
  local market, faction = MakeSpace.Scan.GameKey()
  local why = MakeSpace.Scan.CannotStartBecause(faction)
  local running = MakeSpace.Scan.IsRunning()
  local usable = MakeSpace.Scan.Usable(MakeSpaceAccountDB, market, faction, now()) ~= nil
  local text = MakeSpace.ScanUI.FooterText(running, MakeSpace.Scan.Progress(),
      storedAgeDays(market, faction), usable, why == nil)
  button.text:SetText(text)
  local width = button.text:GetStringWidth()
  if type(width) == "number" then button:SetWidth(width + 4) end
  button.reason = why
end

local function buildButton(parent)
  button = CreateFrame("Button", "MakeSpaceScanButton", parent)
  button:SetSize(200, 16)
  button:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 12)
  button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  button.text:SetPoint("RIGHT", button, "RIGHT")
  button.text:SetTextColor(GRAY[1], GRAY[2], GRAY[3])
  button:SetScript("OnClick", function() MakeSpace.Scan.StartFromGame() refreshFooter() end)
  button:SetScript("OnEnter", function(self)
    self.text:SetTextColor(1, 1, 1)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Make Space prices", 1, 1, 1)
    GameTooltip:AddLine("Reading every price here lets Make Space judge items by them. Takes about 20 seconds.", nil, nil, nil, true)
    local market, faction = MakeSpace.Scan.GameKey()
    GameTooltip:AddLine(MakeSpace.Scan.StatusLine(MakeSpaceAccountDB, market, faction, now()), 0.7, 0.7, 0.7, true)
    if self.reason then GameTooltip:AddLine(self.reason, 1, 0.8, 0.2, true) end
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function(self)
    self.text:SetTextColor(GRAY[1], GRAY[2], GRAY[3])
    if GameTooltip then GameTooltip:Hide() end
  end)
  local waited = 0
  button:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + (elapsed or 0)
    if waited >= 0.25 then waited = 0 refreshFooter() end
  end)
end

-- The tab. Built once, when the auction house first opens and the library is there.
local TAB_ID = "MakeSpace"
local tab -- { panel, status, sources, scan, reason, offer }

local function ahTabLibrary()
  if not LibStub then return nil end
  local ok, lib = pcall(LibStub, "LibAHTab-1-0", true)
  if ok and type(lib) == "table" and lib.CreateTab then return lib end
  return nil
end

local function refreshTab()
  if not tab then return end
  local market, faction = MakeSpace.Scan.GameKey()
  local why = MakeSpace.Scan.CannotStartBecause(faction)
  local running = MakeSpace.Scan.IsRunning()
  tab.status:SetText("Your scan: " .. MakeSpace.Scan.StatusLine(MakeSpaceAccountDB, market, faction, now()))
  tab.sources:SetText("Other price sources: " .. MakeSpace.Live.StatusLine())
  tab.scan:SetText(MakeSpace.ScanUI.ButtonLabel(running, MakeSpace.Scan.Progress()))
  if why or running then tab.scan:Disable() else tab.scan:Enable() end
  tab.reason:SetText(running and "" or why or "")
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
  local MARGIN_X, MARGIN_Y = 20, 16

  local function text(font, width, y)
    local line = panel:CreateFontString(nil, "OVERLAY", font)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", MARGIN_X, -MARGIN_Y + y)
    line:SetWidth(width)
    line:SetJustifyH("LEFT")
    return line
  end
  local title = text("GameFontNormalHuge", 600, 0)
  title:SetText("Make Space")
  text("GameFontHighlight", 600, -34):SetText(MakeSpace.ScanUI.TabIntro())
  widgets.status = text("GameFontHighlight", 600, -80)
  widgets.sources = text("GameFontDisable", 600, -112)

  widgets.scan = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  widgets.scan:SetSize(140, 26)
  widgets.scan:SetPoint("TOPLEFT", panel, "TOPLEFT", MARGIN_X, -MARGIN_Y - 152)
  widgets.scan:SetScript("OnClick", function() MakeSpace.Scan.StartFromGame() refreshTab() end)
  widgets.reason = text("GameFontNormalSmall", 440, -158)
  widgets.reason:ClearAllPoints()
  widgets.reason:SetPoint("LEFT", widgets.scan, "RIGHT", 12, 0)

  widgets.offer = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  widgets.offer:SetPoint("TOPLEFT", panel, "TOPLEFT", MARGIN_X - 4, -MARGIN_Y - 198)
  widgets.offer:SetScript("OnClick", function(self)
    if MakeSpace.Settings then MakeSpace.Settings.Set("scanPrompt", self:GetChecked() == true) end
  end)
  local offerLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  offerLabel:SetPoint("LEFT", widgets.offer, "RIGHT", 4, 0)
  offerLabel:SetText("Ask me to scan when there are no recent prices")

  local settings = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  settings:SetSize(140, 24)
  settings:SetPoint("TOPLEFT", panel, "TOPLEFT", MARGIN_X, -MARGIN_Y - 236)
  settings:SetText("Make Space settings")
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
  -- The tab when the library is there; the footer line when it is not, or fails.
  if library and not tab then
    if not buildTab(library) then library = nil end
  end
  if tab then
    refreshTab()
  else
    if not button then buildButton(parent) end
    button:Show()
    refreshFooter()
  end
  local ok, show = pcall(function() return MakeSpace.Scan.ShouldPrompt(MakeSpaceAccountDB, context(), now()) end)
  if ok and show then showPrompt() end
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
  button, prompt, catcher, tab = nil, nil, nil, nil
end
