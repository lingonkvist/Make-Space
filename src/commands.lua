-- MakeSpace: slash command handlers
-- Wired up in MakeSpace.lua; helpers live here to keep the entry point small.

MakeSpace = MakeSpace or {}
MakeSpace.Commands = {}

local PREFIX = "|cff54de7d[Make Space]|r "

local function say(text)
  print(PREFIX .. text)
end

--- Turn the text after a command into an item ID: a shift-clicked link, a bare
-- numeric ID, or an item name (only for items the client has cached).
-- @param lookupLink function|nil  name -> item link, injected for tests
-- @return number|nil
function MakeSpace.Commands.ParseItemID(argument, lookupLink)
  if not argument or argument == "" then return nil end

  local fromLink = argument:match("item:(%d+)")
  if fromLink then return tonumber(fromLink) end

  local fromNumber = argument:match("^%d+$")
  if fromNumber then return tonumber(fromNumber) end

  if lookupLink then
    local link = lookupLink(argument)
    local fromName = link and link:match("item:(%d+)")
    if fromName then return tonumber(fromName) end
  end

  return nil
end

local getAddOnMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata

--- The version from the TOC, so it lives in one place.
function MakeSpace.Commands.Version()
  local version = getAddOnMetadata and getAddOnMetadata("MakeSpace", "Version")
  return version or "unknown"
end

local function gameBuild()
  if not GetBuildInfo then return nil end
  local version, build = GetBuildInfo()
  return version .. " (" .. tostring(build) .. ")"
end

local function itemNameOf(itemID)
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local name = getInfo and getInfo(itemID)
  return name or ("item " .. itemID)
end

local function lookupItemLinkByName(name)
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not getInfo then return nil end
  local _, link = getInfo(name)
  return link
end

local function refreshDots()
  MakeSpace.Scanner.ScanAll()
  MakeSpace.Overlay.UpdateAll()
end

local MARK_CONFIRMATIONS = {
  green   = "%s will always get a green dot.",
  yellow  = "%s will always get a yellow dot.",
  none    = "%s will never get a dot.",
  default = "%s is back to the normal rules.",
}

-- What the setup looks like, in one list that /makespace status prints and
-- /makespace report lists as key=value, so the two cannot drift apart. `read`
-- returns the text, or nil to leave the fact out. `reportOnly` facts are for bug
-- reports and stay out of status.
local function sizeOf(tbl)
  local n = 0
  for _ in pairs(tbl or {}) do n = n + 1 end
  return n
end

function MakeSpace.Commands.SetupFacts()
  return {
    { key = "bagUIs", label = "Bag UIs painted", read = function()
      local found = MakeSpace.Overlay.DetectedBagAddons()
      return #found > 0 and table.concat(found, ", ") or "none found"
    end },
    { key = "bagsScanned", label = "Bags scanned", read = function()
      return "0-" .. MakeSpace.Bags.LastScanned()
    end },
    { key = "professionState", label = "Professions", read = function()
      return MakeSpace.Scanner.ProfessionSummary()
    end },
    { key = "dots", label = "Scanned items", read = function()
      local counts = MakeSpace.Scanner.Counts()
      return counts.items .. " (" .. counts.green .. " green, " .. counts.yellow .. " yellow)"
    end },
    { key = "scanTime", label = "Last scan", read = function()
      local ms = MakeSpace.Scanner.LastScanMilliseconds()
      if not ms then return "not timed" end
      return string.format("%.1f ms for %d items", ms, MakeSpace.Scanner.Counts().items)
    end },
    { key = "data", label = "Data", read = function()
      return sizeOf(MakeSpace.Data.QuestItems) .. " quest items, "
        .. sizeOf(MakeSpace.Data.ReagentProfessions) .. " recipe reagents"
    end },
    { key = "auctionPrices", label = "Auction prices", read = function()
      if MakeSpace.Data.AuctionFromScan then return "your own scan" end
      return "none from a scan, so tradable items get no green unless Auctionator or TradeSkillMaster has a price"
    end },
    { key = "livePrices", label = "Live prices", read = function() return MakeSpace.Live.StatusLine() end },
    { key = "ownScan", label = "Own price scan", read = function()
      local market, faction = MakeSpace.Scan.GameKey()
      local line = MakeSpace.Scan.StatusLine(MakeSpaceAccountDB, market, faction, (_G.time or os.time)())
      if MakeSpace.Scan.Session.ahOpen then
        line = line .. "; auction house open: " .. MakeSpace.Scan.Session.house
      else
        line = line .. "; auction house closed"
      end
      if MakeSpace.ScanUI.WantsTab() then
        line = line .. " (scan from the Make Space tab in the auction house, or /makespace scan)"
      else
        line = line .. " (scan with Auctionator and Make Space reads the list, or /makespace scan)"
      end
      return line .. "; " .. MakeSpace.Scan.TraceText()
    end },
    { key = "settings", label = "Settings", read = function() return MakeSpace.Commands.SettingsText() end },
    { key = "safetyChecks", label = "Safety checks", read = function()
      return table.concat(MakeSpace.Safety.Names(), ", ")
    end },
    { key = "marks", label = "Your marks", read = function()
      local counts = MakeSpace.Overrides.Counts()
      return counts.green .. " green, " .. counts.yellow .. " yellow, " .. counts.none .. " no dot"
    end },
    { key = "bagPrices", label = "Bag prices from", reportOnly = true, read = function()
      local counts = MakeSpace.Scanner.PriceSources()
      return counts.auctionator .. " Auctionator, " .. counts.tsm .. " TradeSkillMaster, " .. counts.scan
          .. " your scan, " .. counts.none .. " none (tradable items, each counted once)"
    end },
    { key = "scanTrace", label = "Last price scan", reportOnly = true, read = function()
      return MakeSpace.Scan.TraceText()
    end },
    { key = "lastScanError", label = "Last scan error", reportOnly = true, read = function()
      return MakeSpace.Scanner.LastError() or "none"
    end },
    { key = "makeRoom", label = "Make-room plan", reportOnly = true, read = function()
      local plan = MakeSpace.Scanner.MakeRoomSummary()
      return "lootItems " .. plan.lootItems .. ", freeSlots " .. plan.freeSlots
        .. ", junkCandidates " .. plan.junkCandidates .. ", active " .. tostring(plan.active)
    end },
  }
end

--- Read every fact on its own, so one failure does not lose the rest.
-- @return table list of { key, label, value, reportOnly }, without facts that gave nil
function MakeSpace.Commands.ReadFacts(facts)
  local read = {}
  for _, fact in ipairs(facts) do
    local ok, value = pcall(fact.read)
    if not ok then value = "error: " .. tostring(value) end
    if value ~= nil then
      read[#read + 1] = { key = fact.key, label = fact.label, value = tostring(value), reportOnly = fact.reportOnly }
    end
  end
  return read
end

--- Every setting and its value on one line, spelled as in the code so a bug report
-- says exactly what was on.
function MakeSpace.Commands.SettingsText()
  local parts = {}
  for _, def in ipairs(MakeSpace.Settings.Definitions()) do
    local value = MakeSpace.Settings.Get(def.key)
    if def.kind == "boolean" then value = value and "on" or "off" end
    parts[#parts + 1] = def.key .. " " .. tostring(value)
  end
  return table.concat(parts, ", ")
end

--- A line for /makespace why when a setting is the reason an item has no dot.
-- @param result table  the item's result
-- @return string|nil
function MakeSpace.Commands.SettingNote(result)
  if result and result.verdict == "yellow" and MakeSpace.Settings.Get("showYellow") == false then
    return "this one is yellow, and Show yellow dots is off in the settings, so no dot is drawn"
  end
  return nil
end

-- How many versions /makespace why lists before it says "and N more".
local VERSIONS_SHOWN = 12

local SOURCE_WORDS = {
  live = "a fresh Auctionator or TradeSkillMaster price",
  version = "this version's own lowest price",
  versions = "the dearest listed version",
  scan = "the item's lowest price",
  lone = "one unit listed",
  overcap = "over the price cap, read as at least the cap",
  suspect = "far under the vendor price, so ignored",
  unknown = "a version your scan does not price",
  none = "not in your scan",
}

--- What the auction side of the verdict reads, as chat lines for /makespace why: the scan's
-- own answer, the price judged by, the price a green would stand on, and the limit.
-- @return table list of strings (empty for an item that cannot be auctioned)
function MakeSpace.Commands.AuctionLines(item, state)
  local Auction, money = MakeSpace.Auction, MakeSpace.Verdict.FormatMoney
  if not Auction.IsTradeable(item) then return {} end
  local lines = {}
  local scanned, scanSource = Auction.ScanCeilingFor(item)
  local versions = MakeSpace.Data and MakeSpace.Data.AuctionVariantCeiling
      and MakeSpace.Data.AuctionVariantCeiling[item.id]
  local list = {}
  for key, price in pairs(versions or {}) do list[#list + 1] = { key = key, price = price } end
  table.sort(list, function(a, b)
    if a.price ~= b.price then return a.price < b.price end
    return a.key < b.key
  end)
  if versions and not item.versionKey then
    -- Not a copy you carry: no version to pick, so say what the scan holds for all of them.
    lines[#lines + 1] = "your scan: this item comes in " .. #list .. " priced versions (see below), none picked "
        .. "because it is not in your bags"
  else
    lines[#lines + 1] = "your scan: " .. (scanned and (money(scanned) .. ", ") or "") .. SOURCE_WORDS[scanSource]
        .. (item.versionKey and (" (version " .. item.versionKey .. ")") or "")
        .. (Auction.IsVersioned(item) and ", an item with versions" or "")
  end
  if #list > 0 then
    local parts = {}
    for i = 1, math.min(#list, VERSIONS_SHOWN) do
      parts[#parts + 1] = list[i].key .. " " .. money(list[i].price) .. (list[i].key == item.versionKey and " (yours)" or "")
    end
    lines[#lines + 1] = "versions in your scan, cheapest first: " .. table.concat(parts, ", ")
        .. (#list > VERSIONS_SHOWN and (", and " .. (#list - VERSIONS_SHOWN) .. " more") or "")
  end
  local ceiling, source = Auction.CeilingFor(item)
  if ceiling then
    lines[#lines + 1] = "price judged by: " .. money(ceiling) .. ", " .. SOURCE_WORDS[source]
    lines[#lines + 1] = "auction price limit for vendoring: "
        .. money(math.floor(Auction.SellLimit(item, source, state))) .. " (vendor pays "
        .. money(item.sellPrice or 0) .. ")"
  else
    lines[#lines + 1] = "price judged by: nothing, so no green"
  end
  return lines
end

--- One line per copy of an item in your bags: where it is, which version it is, what
-- the scan and the live price say about it, and what it got.
-- @param copy table { bag, slot, item, result }
-- @return string
function MakeSpace.Commands.CopyLine(copy)
  local Auction, money = MakeSpace.Auction, MakeSpace.Verdict.FormatMoney
  local item, result = copy.item, copy.result
  local scanned, scanSource = Auction.ScanCeilingFor(item)
  local judged, judgedSource = Auction.CeilingFor(item)
  local parts = {
    "bag " .. copy.bag .. " slot " .. copy.slot,
    "version " .. tostring(item.versionKey or "unknown"),
    "scan " .. (scanned and money(scanned) or "none") .. " (" .. tostring(scanSource) .. ")",
    "live " .. (item.livePrice and money(item.livePrice) or "none"),
    "judged by " .. (judged and (money(judged) .. " (" .. tostring(judgedSource) .. ")") or "nothing"),
    (result and result.verdict or "no dot")
        .. ((result and result.reason) and (", " .. result.reason) or ""),
  }
  return table.concat(parts, "; ")
end

--- Every field of an item key, sorted, as "name=value" pairs.
local function keyFields(key)
  local names = {}
  for name in pairs(key) do names[#names + 1] = tostring(name) end
  table.sort(names)
  local parts = {}
  for _, name in ipairs(names) do parts[#parts + 1] = name .. "=" .. tostring(key[name]) end
  return table.concat(parts, " ")
end

--- What the auction house holds right now for one item, next to what Make Space stored, as chat
-- lines for /makespace rows. Rows that share a version key are marked, because the stored
-- table keeps one price per key.
-- @param itemID number
-- @param rows table|nil  the browse rows the game holds ({ itemKey, minPrice, totalQuantity })
-- @param stored table|nil  version key -> stored price for this item
-- @param copies table  list of { bag, slot, key } from the bags
-- @return table list of strings
function MakeSpace.Commands.RowLines(itemID, rows, stored, copies)
  local money = MakeSpace.Verdict.FormatMoney
  local lines, mine, perKey = {}, {}, {}
  for _, row in ipairs(rows or {}) do
    local key = type(row) == "table" and row.itemKey
    if type(key) == "table" and key.itemID == itemID then
      mine[#mine + 1] = row
      local versionKey = MakeSpace.Auction.VersionKey(key.itemLevel, key.itemSuffix)
      perKey[versionKey] = (perKey[versionKey] or 0) + 1
    end
  end
  if #(rows or {}) == 0 then
    lines[#lines + 1] = "the game holds no browse list right now: open the auction house and search for the item"
  else
    lines[#lines + 1] = #mine .. " of " .. #rows .. " browse rows are this item:"
  end
  for _, row in ipairs(mine) do
    local versionKey = MakeSpace.Auction.VersionKey(row.itemKey.itemLevel, row.itemKey.itemSuffix)
    local saved = stored and stored[versionKey]
    lines[#lines + 1] = "  row " .. keyFields(row.itemKey) .. "; lowest " .. money(row.minPrice or 0)
        .. ", " .. tostring(row.totalQuantity) .. " listed; stored for " .. versionKey .. ": "
        .. (saved and money(saved) or "nothing")
        .. (perKey[versionKey] > 1 and "; SHARES ITS VERSION KEY WITH ANOTHER ROW" or "")
  end
  for _, copy in ipairs(copies or {}) do
    lines[#lines + 1] = "  your copy in bag " .. copy.bag .. " slot " .. copy.slot .. ": "
        .. (copy.key and keyFields(copy.key) or "the game gave no key")
  end
  return lines
end

--- The facts as chat lines for /makespace status.
function MakeSpace.Commands.StatusLines(read)
  local lines = {}
  for _, fact in ipairs(read) do
    if not fact.reportOnly then lines[#lines + 1] = "  " .. fact.label .. ": " .. fact.value end
  end
  return lines
end

--- The facts as key=value lines for /makespace report.
function MakeSpace.Commands.ReportLines(read)
  local lines = {}
  for _, fact in ipairs(read) do lines[#lines + 1] = fact.key .. "=" .. fact.value end
  return lines
end

--- Open the copyable report window. Each step is guarded so a failure says
-- where it broke instead of showing nothing.
local function openReport()
  local ok, snapshot = pcall(MakeSpace.Scanner.CollectInventory)
  if not ok then
    say("report failed while reading your bags: " .. tostring(snapshot))
    return
  end
  local formatted, text = pcall(MakeSpace.Dump.Format, snapshot,
    { version = MakeSpace.Commands.Version(), build = gameBuild(), extra = MakeSpace.Commands.ReportLines(MakeSpace.Commands.ReadFacts(MakeSpace.Commands.SetupFacts())) })
  if not formatted then
    say("report failed while formatting: " .. tostring(text))
    return
  end
  local shown, err = pcall(MakeSpace.Dump.Show, text)
  if not shown then
    say("report failed while opening the window: " .. tostring(err))
    return
  end
  say(#snapshot.rows .. " items listed. Press Ctrl+C in the window to copy, then paste it where you are reporting.")
end

-- The quest data tags a quest "A" or "H" when only one faction can take it.
local FACTION_TAGS = { Alliance = "A", Horde = "H" }

local function otherFaction(questFaction, playerFaction)
  local mine = FACTION_TAGS[playerFaction]
  return questFaction ~= nil and mine ~= nil and questFaction ~= mine
end

--- One line on what the dots in your bags add up to.
-- @param summary table { green, yellow, greenValue }
-- @return string|nil nil when there is nothing marked
function MakeSpace.Commands.SummaryLine(summary)
  local parts = {}
  if summary.green > 0 then
    parts[#parts + 1] = summary.green .. " green (" .. MakeSpace.Verdict.FormatMoney(summary.greenValue)
      .. " at a vendor)"
  end
  if summary.yellow > 0 and MakeSpace.Settings.Get("showYellow") ~= false then
    parts[#parts + 1] = summary.yellow .. " yellow"
  end
  if #parts == 0 then return nil end
  return table.concat(parts, ", ")
end

--- Say the summary.
function MakeSpace.Commands.PrintSummary()
  local line = MakeSpace.Commands.SummaryLine(MakeSpace.Scanner.Summary())
  if line then
    say("Your bags: " .. line .. ".")
  else
    say("Nothing marked in your bags.")
  end
end

--- What the game says about every item in the potion and bandage tables, one line
-- per tier, so the tables can be checked against the real client.
-- @param api table  { itemInfo(id), isKnown(spellID), bestBandageID }
-- @return table list of strings
function MakeSpace.Commands.TierLines(api)
  local data = MakeSpace.Data and MakeSpace.Data.ConsumableTiers
  if not data then return { "No tier data is loaded." } end
  local lines, notLoaded = {}, 0
  for _, key in ipairs({ "health", "mana" }) do
    lines[#lines + 1] = (key == "health" and "Healing" or "Mana") .. " potions:"
    for _, tier in ipairs(data.potions[key] or {}) do
      local notes = {}
      for _, id in ipairs(tier.ids) do
        local name, level, bind = api.itemInfo(id)
        if not name then
          notLoaded = notLoaded + 1
          notes[#notes + 1] = id .. " not loaded yet"
        else
          local problems = {}
          if name ~= tier.name then problems[#problems + 1] = 'is called "' .. name .. '"' end
          if level and level > tier.level then problems[#problems + 1] = "needs level " .. level end
          if bind == 1 then problems[#problems + 1] = "binds when picked up" end
          notes[#notes + 1] = id .. (#problems == 0 and " ok" or (" " .. table.concat(problems, ", ")))
        end
      end
      lines[#lines + 1] = "  " .. tier.name .. " (level " .. tier.level .. "): " .. table.concat(notes, "; ")
    end
  end
  lines[#lines + 1] = "Bandages, and whether you have learned the recipe:"
  for _, bandage in ipairs(data.bandages or {}) do
    local known = api.isKnown and api.isKnown(bandage.recipe)
    local answer = api.isKnown == nil and "cannot check" or (known and "known" or "not known")
    lines[#lines + 1] = "  " .. bandage.name .. " (" .. bandage.id .. "), recipe " .. bandage.recipe .. ": " .. answer
  end
  local best = "none"
  for _, bandage in ipairs(data.bandages or {}) do
    if bandage.id == api.bestBandageID then best = bandage.name end
  end
  lines[#lines + 1] = "Best bandage you can make: " .. best
  if notLoaded > 0 then
    lines[#lines + 1] = notLoaded .. " items were not loaded yet. Run this again in a moment."
  end
  return lines
end

local function itemFacts(itemID)
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not getInfo then return nil end
  local first, _, _, _, minLevel, _, _, _, _, _, _, _, _, bindType = getInfo(itemID)
  if type(first) == "table" then return first.itemName, first.itemMinLevel, first.bindType end
  return first, minLevel, bindType
end

--- Which price source a typed word names: "auctionator", "tsm" or nil.
function MakeSpace.Commands.ParsePriceSource(argument)
  local word = (argument or ""):lower():match("^%s*(%a*)")
  if word == "tsm" or word == "tradeskillmaster" then return "tsm" end
  if word == "auctionator" then return "auctionator" end
  return nil
end

local PRICE_ORDER_TEXT = {
  auctionator = "Auctionator first, then TradeSkillMaster",
  tsm = "TradeSkillMaster first, then Auctionator",
}

-- The order, with a note on what is not installed, since an order of two says nothing
-- about which of them is there.
local function priceOrderText(choice)
  local missing = {}
  if not MakeSpace.Live.Api() then missing[#missing + 1] = "Auctionator not found" end
  if not MakeSpace.Live.TsmApi() then missing[#missing + 1] = "TradeSkillMaster not found" end
  return PRICE_ORDER_TEXT[choice] .. (#missing > 0 and (" (" .. table.concat(missing, ", ") .. ")") or "")
end

local COMMAND_HANDLERS = {
  help = function()
    say("commands:")
    print("  /makespace mark green|yellow|none|default [item]")
    print("                            - Set the dot for this item (none: never a dot, default: normal rules)")
    print("  /makespace list           - Show your marked items")
    print("  Alt-right-click an item in your bags to set its dot from a menu.")
    print("  /makespace prices auctionator|tsm - Which addon's prices come first (the other fills in)")
    print("  /makespace settings       - Open the options panel (Options > AddOns > Make Space)")
    print("  /makespace scan           - Read the auction house prices (open the auction house first)")
    print("  /makespace summary        - What the dots in your bags add up to")
    print("  /makespace help           - Show this message")
    print("  [item] can be a shift-clicked link, an item ID or an item name.")
    print("Troubleshooting (paste the output when something looks wrong):")
    print("  /makespace report         - Copyable report of your bags, verdicts and setup")
    print("  /makespace why [item]     - Why an item does or doesn't get a dot")
    print("  /makespace loot           - What the make-room plan sees (loot window open)")
    print("  /makespace glow           - Test the delete glow on your first item")
    print("  /makespace rows [item]    - What the auction house lists for an item next to what was stored (at the auction house)")
    print("  /makespace status         - Version, bag UI and counts")
    print("  /makespace bank           - What Make Space sees of the bank")
    print("  /makespace tiers          - Check the potion and bandage tiers against your game")
  end,
  scan = function()
    MakeSpace.Scan.StartFromGame()
  end,
  rows = function(argument)
    local itemID = MakeSpace.Commands.ParseItemID(argument, lookupItemLinkByName)
    if not itemID then
      say("Usage: /makespace rows [item]  (at the auction house, after searching for the item)")
      return
    end
    local api = _G.C_AuctionHouse
    local ok, rows = pcall(function() return api and api.GetBrowseResults and api.GetBrowseResults() end)
    local stored = MakeSpace.Data and MakeSpace.Data.AuctionVariantCeiling
        and MakeSpace.Data.AuctionVariantCeiling[itemID]
    say("auction rows for item " .. itemID)
    for _, line in ipairs(MakeSpace.Commands.RowLines(itemID, ok and rows or nil, stored,
        MakeSpace.Scanner.ItemKeysInBags(itemID))) do
      print("  " .. line)
    end
  end,
  summary = function()
    MakeSpace.Commands.PrintSummary()
  end,
  tiers = function()
    say("potion and bandage tiers (" .. (gameBuild() or "unknown build") .. ", level " .. tostring(UnitLevel and UnitLevel("player")) .. "):")
    local known = IsPlayerSpell or IsSpellKnown
    for _, line in ipairs(MakeSpace.Commands.TierLines({
      itemInfo = itemFacts,
      isKnown = known,
      bestBandageID = MakeSpace.Scanner.BestBandageID(),
    })) do print("  " .. line) end
  end,
  bank = function()
    say("bank:")
    local ok, lines = pcall(MakeSpace.Overlay.BankDiagnostics)
    if not ok then lines = { "Diagnostics failed: " .. tostring(lines) } end
    for _, line in ipairs(lines) do print("  " .. line) end
  end,
  status = function()
    say("v" .. MakeSpace.Commands.Version() .. " on WoW " .. (gameBuild() or "?"))
    for _, line in ipairs(MakeSpace.Commands.StatusLines(
        MakeSpace.Commands.ReadFacts(MakeSpace.Commands.SetupFacts()))) do
      print(line)
    end
  end,
  why = function(argument)
    local itemID = MakeSpace.Commands.ParseItemID(argument, lookupItemLinkByName)
    if not itemID then
      say("Usage: /makespace why [item]")
      return
    end
    local explained = MakeSpace.Scanner.Explain(itemID)
    if not explained then
      say("item " .. itemID .. " is not loaded by the game yet. Try again in a moment.")
      return
    end
    local item, result = explained.item, explained.result
    say(item.name .. " (item " .. itemID .. ")")
    print("  class " .. tostring(item.classID) .. ", quality " .. tostring(item.quality)
      .. ", your faction " .. tostring(explained.faction))
    print("  verdict: " .. (result.verdict or "none") .. (result.reason and (" - " .. result.reason) or ""))
    local settingNote = MakeSpace.Commands.SettingNote(result)
    if settingNote then print("  " .. settingNote) end
    -- A green that Safety dropped is the most useful thing to see here.
    for _, entry in ipairs(explained.trace or {}) do
      if entry.blockedBy then
        print("  not used: rule " .. entry.rule .. " said " .. entry.verdict
          .. " (" .. tostring(entry.reason) .. "), but it was dropped: "
          .. entry.blockedBy)
      end
    end
    for _, line in ipairs(MakeSpace.Verdict.SellAtVendorFacts(item, explained.state)) do
      print("  " .. line)
    end
    for _, line in ipairs(MakeSpace.Commands.AuctionLines(item, explained.state)) do
      print("  " .. line)
    end
    if #(explained.copies or {}) > 1 then
      print("  your " .. #explained.copies .. " copies, each judged on its own:")
      for _, copy in ipairs(explained.copies) do
        print("    " .. MakeSpace.Commands.CopyLine(copy))
      end
    end
    print("  " .. MakeSpace.Live.Describe(item))
    print("  " .. MakeSpace.Live.DescribeTsm(item, MakeSpace.Live.TsmApi()))
    if explained.fromBag then
      print("  live price used: " .. (item.livePrice
        and (MakeSpace.Verdict.FormatMoney(item.livePrice) .. " from "
          .. (item.liveSource == "tsm" and "TradeSkillMaster" or "Auctionator")
          .. (item.liveSteady and ", steady" or ""))
        or "none, your own scan decides"))
    end
    if item.link then
      print("  link fields: " .. tostring(item.link:match("item:([^|]*)")))
    end
    if #(explained.protections or {}) > 0 then
      print("  protected as: " .. table.concat(explained.protections, ", "))
    end
    if #explained.quests == 0 then
      print("  quests: none use this item")
    else
      print("  quests that use this item:")
      for _, quest in ipairs(explained.quests) do
        print("    " .. quest.id .. " " .. tostring(quest.name)
          .. " [" .. (quest.faction or "both") .. "] "
          .. (quest.done and "done" or "not done")
          .. (otherFaction(quest.faction, explained.faction) and ", other faction, ignored" or "")
          .. (MakeSpace.Verdict.IsIgnoredQuest(quest.id) and ", standing turn-in quest, ignored" or "")
          .. (MakeSpace.Verdict.IsLogOnlyQuest(quest.id) and ", crafting writ, counts only while in your log" or "")
          .. (MakeSpace.Verdict.NeedsOtherProfession(quest.id,
                explained.state.professionsKnown ~= false and explained.state.professionSkillLines or nil)
              and ", needs a primary profession you do not have, ignored" or ""))
      end
    end
    print("  recipes: " .. (#explained.recipeProfessions > 0
      and table.concat(explained.recipeProfessions, ", ") or "none"))
    local useFacts = MakeSpace.Verdict.ReagentUseFacts(itemID, explained.state)
    if #useFacts > 0 then
      print("  your professions and this item:")
      for _, line in ipairs(useFacts) do print("    " .. line) end
    end
    if item.classID == 0 and (item.subClassID == 1 or item.subClassID == 5) and explained.fromBag then
      print("  read from the tooltip: restores health or mana " .. tostring(item.restoresHealthOrMana)
        .. ", mana only " .. tostring(item.restoresManaOnly) .. ", gives a buff " .. tostring(item.givesBuff)
        .. ", stats " .. tostring(item.givesStats) .. ", level limit " .. tostring(item.levelLimited))
    end
    if item.classID == 0 and item.subClassID == 7 then
      print("  bandage heal, read from the tooltip: " .. tostring(item.healAmount or "not found")
        .. ", your max health: " .. tostring(explained.state and explained.state.maxHealth or "unknown"))
    end
    if (item.isEquippable or item.hasEffect ~= nil or item.canBeUsed ~= nil) and explained.fromBag then
      -- Gear, or anything else you can use, with a Use or on-hit effect is kept for what it does; show what the
      -- scanner saw, and what the game itself says, when it found none.
      local effect = item.hasEffect
      if item.canBeUsed ~= nil then
        effect = item.canBeUsed
        print("  can be used, by the game's item spell or the tooltip's Use line: " .. (effect and "yes" or "no"))
      else
        print("  effect, read from the tooltip: " .. (effect and "found" or "none found"))
      end
      local getSpell = (_G.C_Item and _G.C_Item.GetItemSpell) or _G.GetItemSpell
      if getSpell then
        local ok, spellName, spellID = pcall(getSpell, item.link or item.id)
        print("  the game's item spell: " .. ((ok and (spellName or spellID))
          and (tostring(spellName) .. " (spell " .. tostring(spellID) .. ")") or "none"))
      end
      if not effect and MakeSpace.Scanner.TooltipTextOf then
        for _, text in ipairs(MakeSpace.Scanner.TooltipTextOf(item.id) or {}) do
          print("    tooltip: " .. text)
        end
      end
    end
    if item.isEquippable and item.quality == 1 and explained.fromBag then
      print("  armor, read from the tooltip: " .. tostring(item.armor or "not found")
        .. ", damage per second: " .. tostring(item.dps or "not found"))
      for _, worn in ipairs(item.equippedInSlots or {}) do
        print("    worn in slot " .. tostring(worn.inventorySlot or "?") .. ": quality " .. tostring(worn.quality)
          .. ", armor " .. tostring(worn.armor or "unknown") .. ", damage per second " .. tostring(worn.dps or "unknown"))
      end
    end
    if item.classID == 9 and explained.fromBag then
      print("  skill needed, read from the tooltip: " .. tostring(item.requiredSkill or "not found"))
      local ok, summary = pcall(MakeSpace.Scanner.ProfessionSummary)
      print("  your professions: " .. tostring(ok and summary or "could not be read"))
      if MakeSpace.Scanner.TooltipTextOf then
        for _, text in ipairs(MakeSpace.Scanner.TooltipTextOf(item.id) or {}) do
          print("    tooltip: " .. text)
        end
      end
    end
    if explained.fromBag then
      print("  Judged as the stack in your bags (opens for loot: "
        .. tostring(item.hasLoot) .. ").")
    else
      print("  Judged as if looted: you carry none, so soulbound, openable and quest-starter checks are skipped.")
    end
    if explained.professionsKnown == false then
      print("  Your professions could not be fully read (Skills tab collapsed or not loaded), so profession-based greens are held back.")
    end
  end,
  prices = function(argument)
    local choice = MakeSpace.Commands.ParsePriceSource(argument)
    if not choice then
      if (argument or ""):match("%S") then
        say("Usage: /makespace prices auctionator|tsm")
      end
      say("Live prices: " .. priceOrderText(MakeSpace.Live.PriceSource()))
      return
    end
    -- The change listener (the entry point) drops kept prices and repaints.
    MakeSpace.Settings.Set("priceSource", choice)
    say("Live prices: " .. priceOrderText(choice))
  end,
  settings = function()
    if not MakeSpace.SettingsPanel.Open() then
      say("The options panel is not available here. The price order can still be set with /makespace prices auctionator|tsm.")
    end
  end,
  loot = function()
    local plan = MakeSpace.Scanner.MakeRoomSummary()
    say("make-room plan")
    print("  Loot items in the window: " .. plan.lootItems
      .. (plan.lootItems == 0 and " (open a loot window first)" or ""))
    print("  Free bag slots: " .. plan.freeSlots)
    print("  Junk candidates in your bags: " .. plan.junkCandidates)
    print("  Plan active: " .. (plan.active and "yes" or "no")
      .. ", take " .. plan.takes .. ", delete " .. plan.deletes)
    if plan.lootItems > 0 and not plan.active then
      print("  Not active because everything fits in your free slots.")
    end
    local stats = MakeSpace.LootStats
    if stats and stats.events > 0 then
      print("  Since the window opened: " .. stats.events .. " loot events, " .. stats.scans .. " rescans"
        .. (stats.lastScanMs and string.format(", last rescan %.1f ms", stats.lastScanMs) or ""))
    end
  end,
  glow = function()
    local key = MakeSpace.Scanner.ForceTestGlow()
    if not key then
      say("Your bags are empty, nothing to glow.")
      return
    end
    MakeSpace.Overlay.UpdateAll()
    say("Test glow on bag:slot " .. key .. " until your bags next change.")
    print("  Seen it: the glow draws fine, so the make-room plan is not starting. Open a loot window and run /makespace loot.")
    print("  Not seen: the glow itself cannot draw on your bag UI. Tell me which bag addon you use.")
  end,
  report = function() openReport() end,
  mark = function(argument)
    local word, rest = (argument or ""):match("^(%a+)%s*(.-)$")
    word = word and word:lower() or ""
    if not MARK_CONFIRMATIONS[word] then
      say("Usage: /makespace mark green|yellow|none|default [item]")
      return
    end
    local itemID = MakeSpace.Commands.ParseItemID(rest, lookupItemLinkByName)
    if not itemID then
      say("Usage: /makespace mark " .. word .. " [item]")
      return
    end
    local name = itemNameOf(itemID)
    MakeSpace.Overrides.Set(itemID, word ~= "default" and word or nil, name)
    say(MARK_CONFIRMATIONS[word]:format(name))
    refreshDots()
  end,
  list = function()
    local groups = {
      { mark = "green", title = "Safe to delete" },
      { mark = "yellow", title = "Worth a glance" },
      { mark = "none", title = "No dot" },
    }
    local all = MakeSpace.Overrides.All()
    for _, group in ipairs(groups) do
      local lines = {}
      for _, entry in ipairs(all) do
        if entry.mark == group.mark then
          lines[#lines + 1] = entry.name or itemNameOf(entry.itemID)
        end
      end
      table.sort(lines)
      say(group.title .. " (" .. #lines .. ")")
      for i = 1, #lines do print("  " .. lines[i]) end
    end
  end,
}

--- The names of the commands, sorted.
function MakeSpace.Commands.Names()
  local names = {}
  for name in pairs(COMMAND_HANDLERS) do names[#names + 1] = name end
  table.sort(names)
  return names
end

--- Split what was typed after /makespace into a command word and its argument.
-- The command is the leading letters only, so a link shift-clicked right after the
-- word still splits where the link starts. The argument keeps its case.
-- @return string, string  lower-case command ("" if none), argument
function MakeSpace.Commands.SplitInput(msg)
  local text = (msg or ""):match("^%s*(.-)%s*$")
  local word, argument = text:match("^(%a*)%s*(.-)$")
  return word:lower(), argument
end

function MakeSpace.Commands.Init()
  SLASH_MAKESPACE1 = "/makespace"
  SLASH_MAKESPACE2 = "/bagwise"
  SlashCmdList["MAKESPACE"] = function(msg)
    local cmd, argument = MakeSpace.Commands.SplitInput(msg)
    if cmd == "" then cmd = "help" end
    local handler = COMMAND_HANDLERS[cmd]
    if handler then
      handler(argument)
    else
      say("Unknown command: " .. cmd)
      COMMAND_HANDLERS.help()
    end
  end
end
