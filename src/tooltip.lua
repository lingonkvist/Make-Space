-- MakeSpace: tooltip enrichment
-- Adds a single verdict line or clean profession icon rows.

MakeSpace                     = MakeSpace or {}
MakeSpace.Tooltip             = {}

local INFO_COLOR            = { r = 0.40, g = 0.74, b = 1.0 }  -- the blue of "Crafting Reagent" in the item tooltip

-- Profession entry field indices (data/reagent_professions.lua is generated,
-- so we name the positions here instead of restructuring the dataset).
local PROF_NAME             = 1
local PROF_RECIPE_COUNT     = 2
local PROF_MIN_LEVEL        = 3
local PROF_MAX_LEVEL        = 4

local VERDICT_COLORS        = {
  green  = { r = 0.30, g = 0.81, b = 0.38 },
  yellow = { r = 0.97, g = 0.79, b = 0.22 },
}

-- Detail text under a verdict header uses the same blue as every other
-- MakeSpace detail row, so all of it reads as one family.
local DETAIL_COLOR          = INFO_COLOR
local MUTED_COLOR           = { r = 0.66, g = 0.66, b = 0.66 } -- a fact, not a call
local QUEST_ITEM_CLASS_ID   = 12
local NO_QUEST_ROW          = "Quest item, no quest found"

--- Is this one of the game's own quest items? (Not known before the client has it.)
local function isQuestItem(itemID)
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not instant then return false end
  local _, _, _, _, _, classID = instant(itemID)
  return classID == QUEST_ITEM_CLASS_ID
end

-- The tooltip header carries the same shape as the bag slot (round for green, a diamond for yellow), without the
-- shadow and centred in its frame (colour is baked into each texture).
local DOT_TEXTURES          = {
  green  = "Interface\\AddOns\\MakeSpace\\textures\\pearl_green",
  yellow = "Interface\\AddOns\\MakeSpace\\textures\\pearl_yellow",
}
local DOT_ESCAPE_SIZE       = 14

local PROFESSION_ICONS      = {
  ["Alchemy"] = 136240,
  ["Blacksmithing"] = 136241,
  ["Cooking"] = 133971,
  ["Enchanting"] = 136244,
  ["Engineering"] = 136243,
  ["First Aid"] = 135966,
  ["Fishing"] = 136245,
  ["Herbalism"] = 136246,
  ["Leatherworking"] = 136247,
  ["Mining"] = 136248,
  ["Skinning"] = 134366,
  ["Tailoring"] = 136249,
}

local SECONDARY_PROFESSIONS = {
  Cooking = true,
  ["First Aid"] = true,
  Fishing = true,
}

local FALLBACK_LIMIT        = 2
local QUEST_DETAIL_LIMIT    = 2

local getBagName            = (C_Container and C_Container.GetBagName) or GetBagName

local function skillRange(entry)
  return entry[PROF_MIN_LEVEL] == entry[PROF_MAX_LEVEL]
      and tostring(entry[PROF_MIN_LEVEL])
      or (entry[PROF_MIN_LEVEL] .. "-" .. entry[PROF_MAX_LEVEL])
end

local function playerProfessionsFrom(entries, myProfs)
  local main, secondary = {}, {}
  for i = 1, #entries do
    local entry = entries[i]
    if myProfs[entry[PROF_NAME]] then
      local bucket = SECONDARY_PROFESSIONS[entry[PROF_NAME]] and secondary or main
      bucket[#bucket + 1] = entry
    end
  end
  local result = {}
  for i = 1, #main do result[#result + 1] = main[i] end
  for i = 1, #secondary do result[#result + 1] = secondary[i] end
  return result
end

local function widestRangesFirst(entries)
  local copy = {}
  for i = 1, #entries do copy[i] = entries[i] end
  table.sort(copy, function(a, b)
    local rangeA = a[PROF_MAX_LEVEL] - a[PROF_MIN_LEVEL]
    local rangeB = b[PROF_MAX_LEVEL] - b[PROF_MIN_LEVEL]
    if rangeA ~= rangeB then return rangeA > rangeB end
    if a[PROF_MAX_LEVEL] ~= b[PROF_MAX_LEVEL] then
      return a[PROF_MAX_LEVEL] > b[PROF_MAX_LEVEL]
    end
    return a[PROF_RECIPE_COUNT] > b[PROF_RECIPE_COUNT]
  end)
  return copy
end

-- Loot window rows live somewhere under LootFrame (named buttons on Classic
-- Era, list elements on Forever), so walk up from the tooltip's owner.
local LOOT_ANCESTOR_LIMIT = 6

local function isLootOwner(owner)
  if not (LootFrame and owner) then return false end
  local frame = owner
  for _ = 1, LOOT_ANCESTOR_LIMIT do
    if frame == LootFrame then return true end
    frame = frame.GetParent and frame:GetParent() or nil
    if not frame then return false end
  end
  return false
end

-- The loot row's slot: Mainline rows know it, classic loot buttons keep .slot.
local function lootSlotOf(owner)
  if not owner then return nil end
  if owner.GetSlotIndex then return owner:GetSlotIndex() end
  return owner.slot
end

local LOOT_CHECK_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t "
local LOOT_TAKE_LINE = LOOT_CHECK_ICON .. "Take it"
local LOOT_CONSIDER_DETAIL = "May be needed"
local LOOT_LEAVE_REASON = "Not worth a slot"
local LOOT_NOROOM_REASON = "Nothing safe to delete"
local LOOT_NOROOM_HEADING = { title = "Make room first", detail = LOOT_NOROOM_REASON }

-- Name the junk the loot lost to, so the comparison is visible:
-- "Worth less than Odd Bauble (8s)", item and coins coloured.
local function lootLeaveReason()
  local summary = MakeSpace.Scanner.MakeRoomSummary and MakeSpace.Scanner.MakeRoomSummary()
  if not (summary and summary.cheapestJunkValue and summary.cheapestJunkName) then return LOOT_LEAVE_REASON end
  return "Worth less than "
      .. MakeSpace.Verdict.ColoredName(summary.cheapestJunkName, summary.cheapestJunkQuality)
      .. " (" .. MakeSpace.Verdict.FormatMoney(summary.cheapestJunkValue) .. ")"
end

-- The loot window gives no "opens for loot" flag, but the item's own tooltip
-- says "Right Click to Open". Read it so a clam is not called unneeded.
local function tooltipSaysOpenable(tooltip)
  local openable = _G.ITEM_OPENABLE
  local name = tooltip.GetName and tooltip:GetName()
  if not (openable and name) then return false end
  for line = 2, (tooltip.NumLines and tooltip:NumLines() or 0) do
    local text = _G[name .. "TextLeft" .. line]
    local content = text and text.GetText and text:GetText()
    if content and content:find(openable, 1, true) then return true end
  end
  return false
end

local function bagSlotOf(tooltip)
  local owner = tooltip:GetOwner()
  -- Forever's tabbed bank: each button knows its own tab (a bag ID) and slot.
  if owner and owner.GetBankTabID and owner.GetContainerSlotID then
    local tabID, slotID = owner:GetBankTabID(), owner:GetContainerSlotID()
    if tabID and slotID and MakeSpace.Bags.IsScanned(tabID) then return tabID, slotID end
    return nil
  end
  if not (owner and owner.GetParent and owner.GetID) then return nil end

  local slotID = owner:GetID()
  if not slotID then return nil end

  -- Forever (Mainline bag code): every item button knows its own bag.
  -- Combined bags put all buttons under one frame, so the parent's ID
  -- says nothing about which bag an item is in.
  if owner.GetBagID then
    local bagID = owner:GetBagID()
    if MakeSpace.Bags.IsScanned(bagID) then
      return bagID, slotID
    end
    return nil
  end

  -- Classic Era: one ContainerFrameN per bag, and the button's ID is the slot.
  local parent = owner:GetParent()
  if not (parent and parent.GetID) then return nil end

  local bagID = parent:GetID()
  if not bagID then return nil end

  if parent.GetName then
    local parentName = parent:GetName()
    if parentName and parentName:match("^ContainerFrame%d+$") then
      return bagID, slotID
    end
  end

  if owner.BGR then
    return bagID, slotID
  end

  if not getBagName or not getBagName(bagID) then return nil end
  if not (C_Container and C_Container.GetContainerItemInfo) then return nil end

  local _, link = tooltip:GetItem()
  if not link then return nil end
  local tooltipItemID = tonumber(link:match("item:(%d+)"))
  if not tooltipItemID then return nil end

  local containerInfo = C_Container.GetContainerItemInfo(bagID, slotID)
  if not containerInfo or containerInfo.itemID ~= tooltipItemID then
    return nil
  end

  return bagID, slotID
end

-- An amount of money (4g 12s 5c): the numbers in white and the letters in the
-- coin colours the game uses, whatever colour the rest of the line is.
local COIN_COLORS = { g = "|cffffd700", s = "|cffc7c7cf", c = "|cffeda55f" }

local function colorCoins(text)
  if type(text) ~= "string" then return text end
  return (text:gsub("%f[%w](%d+)([gsc])%f[%W]", function(amount, coin)
    return "|cffffffff" .. amount .. "|r" .. COIN_COLORS[coin] .. coin .. "|r"
  end))
end

-- Lines this addon has added to the tooltip being built. A tooltip stays at three
-- lines or fewer (see DESIGN.md), and the optional rows check this before they join.
local MAX_TOOLTIP_LINES = 3
local linesAdded = 0

local function addLine(tooltip, text, color)
  tooltip:AddLine(colorCoins(text), color.r, color.g, color.b)
  linesAdded = linesAdded + 1
end

local function hasRoom(reserved)
  return linesAdded + (reserved or 0) < MAX_TOOLTIP_LINES
end

-- The price line is left out when Auctionator or TradeSkillMaster has a price for the
-- item, since their lines already show it. With no such reading it is what makes a hint
-- that suggests the auction house, or a missing dot, make sense.
local function addPriceNote(tooltip, result)
  -- A stack worth next to nothing says so in its reason; a vendor price under "Safe to delete" would send mixed signals.
  if not (result and result.auctionNote) or result.worthLittle then return end
  addLine(tooltip, result.auctionNote, INFO_COLOR)
end

-- The profession rows as the verdict judges them: recipes that take the item directly
-- plus those that take something made from it (Heavy Stone is a Blacksmithing 100
-- reagent, but its sharpening stones reach 240). Only one conversion deep. Positional,
-- like the generated data, so the rest of the rendering is unchanged.
local function mergedProfessionEntries(itemID, profEntries, myProfs)
  local verdict = MakeSpace.Verdict
  if not (itemID and verdict and verdict.ReagentUses) then return profEntries end
  local uses = verdict.ReagentUses(itemID, { professionNames = myProfs }, true)
  if not uses then return profEntries end
  local counts = {}
  for i = 1, #profEntries do counts[profEntries[i][PROF_NAME]] = profEntries[i][PROF_RECIPE_COUNT] end
  local merged = {}
  for i = 1, #uses do
    local use = uses[i]
    if use.minSkill and use.maxSkill then
      merged[#merged + 1] = { use.name, counts[use.name] or 1, use.minSkill, use.maxSkill, use.greenSkill }
    end
  end
  return #merged > 0 and merged or profEntries
end

local function renderProfessionDetails(tooltip, profEntries, itemID)
  local myProfs = MakeSpace.Scanner and MakeSpace.Scanner.professionNames
  profEntries = mergedProfessionEntries(itemID, profEntries, myProfs)
  local playerEntries = myProfs
      and playerProfessionsFrom(profEntries, myProfs) or {}

  local entriesToShow = {}
  local suffix = nil

  if #playerEntries > 0 then
    for i = 1, #playerEntries do
      entriesToShow[i] = playerEntries[i]
    end
  else
    local sorted = widestRangesFirst(profEntries)
    local count = math.min(#sorted, FALLBACK_LIMIT)
    for i = 1, count do
      entriesToShow[i] = sorted[i]
    end
    if #sorted > count then
      suffix = "+" .. (#sorted - count)
    end
  end

  for i = 1, #entriesToShow do
    local entry = entriesToShow[i]
    local icon = PROFESSION_ICONS[entry[PROF_NAME]]
    local iconStr = icon and ("|T" .. icon .. ":16:16|t ") or ""

    local text = iconStr .. entry[PROF_NAME] .. " (" .. skillRange(entry) .. ")"

    if i == #entriesToShow and suffix then
      text = text .. " " .. suffix
    end

    addLine(tooltip, text, INFO_COLOR)
  end
end

-- Classic Era uses GetQuestInfo; retail renamed it to GetTitleForQuestID.
local getQuestTitle    = C_QuestLog.GetTitleForQuestID or C_QuestLog.GetQuestInfo

-- QuestInfo field indices (data/quest_items.lua is generated).
local QUEST_INFO_LEVEL = 1
local QUEST_INFO_ZONE  = 2
local QUEST_INFO_NAME  = 3

local function formatQuestLine(questID)
  local info = MakeSpace.Data.QuestInfo and MakeSpace.Data.QuestInfo[questID]

  -- Try runtime API first, fall back to static data (API returns nil
  -- for completed quests no longer in the active quest log).
  local name = getQuestTitle and getQuestTitle(questID)
  if not name and info then
    name = info[QUEST_INFO_NAME]
  end
  if not name then return nil end

  if info then
    local level = info[QUEST_INFO_LEVEL]
    local zone  = info[QUEST_INFO_ZONE]
    if level and zone then
      return "[" .. level .. "] " .. name .. " (" .. zone .. ")"
    elseif level then
      return "[" .. level .. "] " .. name
    elseif zone then
      return name .. " (" .. zone .. ")"
    end
  end

  return name
end

local function renderQuestDetails(tooltip, questIDs)
  -- Build unique display lines (Alliance/Horde versions share names).
  local unique = {}
  local seen = {}
  for i = 1, #questIDs do
    local text = formatQuestLine(questIDs[i])
    if text and not seen[text] then
      seen[text] = true
      unique[#unique + 1] = text
    end
  end

  local shown = 0
  for i = 1, math.min(#unique, QUEST_DETAIL_LIMIT) do
    local text = unique[i]
    if i == QUEST_DETAIL_LIMIT and #unique > QUEST_DETAIL_LIMIT then
      text = text .. " +" .. (#unique - QUEST_DETAIL_LIMIT)
    end
    addLine(tooltip, text, INFO_COLOR)
    shown = shown + 1
  end
  return shown
end

-- One row about the quests that want a reagent, for an item with recipe uses. Only
-- quests that could keep it count: not repeatable ones (they would be on every row),
-- quests far below your level, or finished ones.
--   A quest in your log: "In log: Name", for any reagent (the row decides something).
--   No quest in your log: "[level] Name (Zone)" in grey, only for a reagent few recipes
--   use (a common material is wanted by some quest somewhere and would carry the row
--   for good), and only when some open quest is within reach (not 10+ levels from
--   acceptable): a far quest is no reason to keep a cheap item.
-- @return string|nil text
-- @return boolean|nil inLog  true when the row is about a quest in your log
local QUEST_ROW_MAX = MakeSpace.Notes.LINE_MAX
local COMMON_REAGENT_RECIPES = 4 -- a reagent in this many recipes or more is a common material

local function recipeCount(profEntries)
  local total = 0
  for _, entry in ipairs(profEntries or {}) do
    total = total + (entry[PROF_RECIPE_COUNT] or 0)
  end
  return total
end

local function questNameOf(questID)
  local info = MakeSpace.Data.QuestInfo and MakeSpace.Data.QuestInfo[questID]
  return (getQuestTitle and getQuestTitle(questID)) or (info and info[QUEST_INFO_NAME])
end

-- A long quest name is cut so the row stays one short line.
local function questRowText(prefix, text, more)
  local count = more > 0 and (" +" .. more) or ""
  return prefix .. MakeSpace.Notes.Cut(text, QUEST_ROW_MAX - #prefix - #count) .. count
end

local function openQuestRow(questIDs, profEntries)
  local level = UnitLevel and UnitLevel("player") or nil
  local repeatable = MakeSpace.Data.RepeatableQuests
  local open, inLog = {}, {}
  for i = 1, #questIDs do
    local id = questIDs[i]
    local isRepeatable = repeatable and repeatable[id]
    local done = C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id)
    local trivial = level and MakeSpace.Verdict.IsTrivialQuest(id, level)
    if not isRepeatable and not done and not trivial then
      local taken = C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id)
      if taken then inLog[#inLog + 1] = id end
      if taken or not (level and MakeSpace.Verdict.IsDistantQuest(id, level)) then
        open[#open + 1] = id
      end
    end
  end

  if #inLog > 0 then
    local name = questNameOf(inLog[1])
    if not name then return nil end
    return questRowText("In log: ", name, #inLog - 1), true
  end

  if #open == 0 or recipeCount(profEntries) >= COMMON_REAGENT_RECIPES then return nil end
  local text = formatQuestLine(open[1])
  if not text then return nil end
  return questRowText("", text, #open - 1), false
end

local function addQuestRow(tooltip, row, inLog)
  local color = inLog and INFO_COLOR or MUTED_COLOR
  addLine(tooltip, row, color)
end

local VERDICT_LINE_WRAP = MakeSpace.Notes.LINE_MAX

-- The header names the verdict in words, so it never depends on color alone.
-- In a bag green means you can delete it; in the loot window the item is not
-- yours yet, so green says you don't need it.
local BAG_GREEN = "Safe to delete"
-- A green on something a vendor will buy says so, since selling beats
-- destroying when there is a vendor around.
local BAG_GREEN_VENDOR = "Safe to vendor"
local LOOT_GREEN = "Not needed"

-- The pop-out you get from clicking an item link in chat. The item is not in
-- your bags, so it gets the general info rows and no verdict.
local function isLinkTooltip(tooltip)
  local name = tooltip.GetName and tooltip:GetName()
  return name == "ItemRefTooltip"
end

-- With full bags and loot that loses to your junk, the header says it outright.
local LOOT_LEAVE_GREEN = "Skip it"

local function dotEscape(verdict)
  return "|T" .. DOT_TEXTURES[verdict] .. ":" .. DOT_ESCAPE_SIZE .. ":" .. DOT_ESCAPE_SIZE .. "|t"
end

local function renderVerdict(tooltip, verdict, reason, greenHeading, keepWhole, specific, hasPriceLine)
  local color = VERDICT_COLORS[verdict]
  if not reason then return end

  -- A yellow that comes with its own heading (the rule's words, 3-4 of them) is
  -- named by what was found with the detail underneath. A yellow without one
  -- (the slot picked to make room) is named by its own reason.
  local heading = greenHeading
  if verdict == "yellow" then
    if specific then
      heading, reason = specific.title, specific.detail
    else
      heading, reason = reason, nil
    end
  end

  addLine(tooltip, dotEscape(verdict) .. " " .. heading, color)
  if not reason then return end
  -- "Worth very little" repeats what the price line right under the heading shows.
  if hasPriceLine and verdict == "green" and reason == MakeSpace.Verdict.WORTH_LITTLE_REASON then return end
  -- The recipe's own tooltip already says "Already known" in red.
  if verdict == "green" and reason == MakeSpace.Notes.KNOWN_RECIPE_REASON then return end

  -- A detail of two lines ("Heals 9%...", then "Best for you: ...") is already broken.
  if reason:find("\n", 1, true) then
    for part in reason:gmatch("[^\n]+") do
      addLine(tooltip, part, DETAIL_COLOR)
    end
    return
  end

  -- Break long reasons at the last comma before the wrap threshold so
  -- multi-profession lists don't make the tooltip wider than the item's own.
  if not keepWhole and #reason > VERDICT_LINE_WRAP then
    for i = VERDICT_LINE_WRAP, 1, -1 do
      if reason:sub(i, i) == "," then
        addLine(tooltip, reason:sub(1, i), DETAIL_COLOR)
        addLine(tooltip, reason:sub(i + 2), DETAIL_COLOR)
        return
      end
    end
  end

  addLine(tooltip, reason, DETAIL_COLOR)
end

-- Full bags: loot worth less than the junk you would delete is a skip. An item with its
-- own verdict keeps it and gets the loot decision as an extra line, so the X (or the
-- missing X) is always explained.
-- @param shown table  { verdict, reason, heading, greenHeading }, adjusted in place
-- @return string|nil  an extra line for the tooltip
local function applyLootDecision(shown, decision, result)
  if decision == "leave" then
    shown.greenHeading = LOOT_LEAVE_GREEN
    local leaveReason = lootLeaveReason()
    -- A gray's own "sells for ..." line would only repeat the comparison, so the
    -- skip reason replaces it.
    local isGray = result and result.tag == MakeSpace.Verdict.POOR_QUALITY_TAG
    if shown.verdict and not isGray then return leaveReason end
    shown.verdict, shown.reason, shown.keepWhole = "green", leaveReason, true -- the comma sits inside the parentheses
  elseif decision == "noroom" then
    if shown.verdict then return LOOT_NOROOM_REASON end
    shown.verdict, shown.reason, shown.heading = "yellow", LOOT_NOROOM_REASON, LOOT_NOROOM_HEADING
  elseif (decision == "take" or decision == "consider") and shown.verdict == "green" then
    -- The plan says take it, so the item's own "not needed" would contradict the
    -- check mark and the "Take it" line. A yellow hint can stand beside them.
    shown.verdict, shown.reason, shown.heading = nil, nil, nil
  end
end

-- Only quests this player's faction can take: an Alliance quest on a Horde
-- tooltip is noise, and the verdict already ignores it.
-- Hints on consumables that a quest you have not taken does not hold back.
local CONSUMABLE_HINT_RULES = {
  outleveled_consumable = true, mana_consumable = true, useless_stat_scroll = true,
}

local function questsForTooltip(itemID)
  local questIDs = MakeSpace.Data.QuestItems and MakeSpace.Data.QuestItems[itemID]
  if not questIDs then return nil end
  local scanner = MakeSpace.Scanner
  questIDs = MakeSpace.Verdict.QuestsThatMatter(questIDs,
      scanner and scanner.QuestAudience and scanner.QuestAudience()
      or (UnitFactionGroup and UnitFactionGroup("player")))
  return #questIDs > 0 and questIDs or nil
end

-- The context rows of an item with no verdict: profession and/or quest rows, never
-- more than two. A vendor reagent is cheap and repurchasable, so it gets none.
local function renderContextRows(tooltip, itemID, profEntries, questIDs, isVendorReagent)
  if profEntries and not isVendorReagent then
    renderProfessionDetails(tooltip, profEntries, itemID)
    local row, inLog
    if questIDs then row, inLog = openQuestRow(questIDs, profEntries) end
    if row then addQuestRow(tooltip, row, inLog) end
  elseif questIDs and not isVendorReagent then
    renderQuestDetails(tooltip, questIDs)
  elseif MakeSpace.Data.ProtectedItems and MakeSpace.Data.ProtectedItems[itemID] then
    addLine(tooltip, MakeSpace.Data.ProtectedItems[itemID], INFO_COLOR)
  elseif not questIDs and isQuestItem(itemID) then
    -- The one case that would otherwise say nothing at all: the game calls it a
    -- quest item and the quest data has no quest for you that wants it.
    addLine(tooltip, NO_QUEST_ROW, MUTED_COLOR)
  end
end

-- A part of the tooltip the player has not turned off in the settings.
local function tooltipPartOn(key)
  return not (MakeSpace.Settings and MakeSpace.Settings.Get(key) == false)
end

function MakeSpace.Tooltip.OnTooltipSetItem(tooltip)
  -- Two parts: the dot's reason (verdict, its detail, the price note and the loot
  -- plan) and what the item is used for (profession and quest rows).
  local showVerdict, showUses = tooltipPartOn("tooltipVerdict"), tooltipPartOn("tooltipUses")
  if not (showVerdict or showUses) then return end
  -- The TooltipDataProcessor fires for every tooltip that shows an item,
  -- including ShoppingTooltip1/2 (the Shift-hover comparison tooltips).
  -- Those don't have GetItem() and have no bag-slot owner, so skip them.
  if not tooltip.GetItem then return end

  local _, link = tooltip:GetItem()
  if not link then return end

  local itemID = tonumber(link:match("item:(%d+)"))
  if not itemID then return end

  linesAdded = 0
  local result, greenHeading
  if isLootOwner(tooltip:GetOwner()) then
    -- Checked before the bag lookup: a loot row's ID could otherwise match a
    -- backpack slot holding the same item.
    result = MakeSpace.Scanner.EvaluateItem(itemID, tooltipSaysOpenable(tooltip), link)
    greenHeading = LOOT_GREEN
  elseif isLinkTooltip(tooltip) then
    -- An item link in chat gets the general blue info only (what it is used
    -- for, which quests need it), never a verdict: it is not your item.
    result = nil
    greenHeading = LOOT_GREEN
  else
    local bag, slot = bagSlotOf(tooltip)
    if not bag then
      tooltip:Show()
      return
    end
    result = (MakeSpace.Scanner.GetTooltipResult or MakeSpace.Scanner.GetResult)(bag, slot)
    -- A stack worth next to nothing is not worth a trip to the vendor: it says delete.
    greenHeading = (result and result.sellable and not result.worthLittle) and BAG_GREEN_VENDOR or BAG_GREEN
  end
  local shown = { verdict = result and result.verdict, reason = result and result.reason,
                  heading = result and result.heading, greenHeading = greenHeading }
  local lootSlot = isLootOwner(tooltip:GetOwner()) and lootSlotOf(tooltip:GetOwner())
  local lootDecision = lootSlot and MakeSpace.Scanner.LootDecision
      and MakeSpace.Scanner.LootDecision(lootSlot)
  local lootNote = applyLootDecision(shown, lootDecision, result)

  local profEntries = MakeSpace.Data.ReagentProfessions
      and MakeSpace.Data.ReagentProfessions[itemID]
  local questIDs = questsForTooltip(itemID)
  local isVendorReagent = MakeSpace.Data.VendorReagents and MakeSpace.Data.VendorReagents[itemID]

  if shown.verdict then
    if showVerdict then
      renderVerdict(tooltip, shown.verdict, shown.reason, shown.greenHeading, shown.keepWhole, shown.heading,
          result and result.auctionNote ~= nil and not result.worthLittle)
      -- Quest-completed verdicts: show quest detail on a second line in info-blue.
      if result and result.detail then
        addLine(tooltip, result.detail, INFO_COLOR)
      end
    end
    -- A reagent, or a consumable flagged as spare, still says which quest wants it,
    -- so the hint and the reason to keep the item are side by side.
    local spareConsumable = result and CONSUMABLE_HINT_RULES[result.rule]
    local row, inLog
    if showUses and (profEntries or spareConsumable) and questIDs and not isVendorReagent then
      row, inLog = openQuestRow(questIDs, profEntries)
    end
    -- A price addon's tooltip already shows its own number right above: repeating it
    -- adds nothing. Only without one is the price Make Space's alone, so it stays.
    -- Within the line budget a quest in your log comes first, then the price, then
    -- any other quest row.
    if showVerdict and not (result and result.auctionNoteLive) and hasRoom(inLog and 1 or 0) then
      addPriceNote(tooltip, result)
    end
    -- A quest in your log always shows: it is why the item must not be deleted.
    if row and (inLog or hasRoom()) then addQuestRow(tooltip, row, inLog) end
  else
    -- An item that would have been green but sells for more at auction: say so,
    -- so the missing dot is not a mystery. One row, leaving room for one more.
    if showVerdict and not (result and result.auctionNoteLive) then addPriceNote(tooltip, result) end
    if showVerdict and result and result.infoNote then addLine(tooltip, result.infoNote, INFO_COLOR) end
    if showUses then renderContextRows(tooltip, itemID, profEntries, questIDs, isVendorReagent) end
  end

  if lootNote and showVerdict then
    addLine(tooltip, lootNote, INFO_COLOR)
  end

  if showVerdict and (lootDecision == "take" or lootDecision == "consider") then
    local green = VERDICT_COLORS.green
    addLine(tooltip, LOOT_TAKE_LINE, green)
    if lootDecision == "consider" then
      addLine(tooltip, LOOT_CONSIDER_DETAIL, INFO_COLOR)
    end
  end

  tooltip:Show()
end

function MakeSpace.Tooltip.Init()
  -- Forever uses the modern TooltipDataProcessor API.
  -- Classic Era still uses the old GameTooltip:HookScript.
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
      MakeSpace.Tooltip.OnTooltipSetItem(tooltip)
    end)
  elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
      MakeSpace.Tooltip.OnTooltipSetItem(tooltip)
    end)
  end
end
