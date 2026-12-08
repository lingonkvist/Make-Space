-- MakeSpace: the scan button on the auction house window, and the offer to scan.
-- The words and the choice of when to ask are pure (and tested); the frames are thin.
-- The control is one quiet line of small gray text at the right of the window's footer,
-- level with the gold: "Make Space prices: 2 days old - Scan". It reads as a status line,
-- not a button, and takes no room from the window. The offer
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
  if not button then buildButton(parent) end
  button:Show()
  refreshFooter()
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
