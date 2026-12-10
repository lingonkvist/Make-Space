-- MakeSpace: verdict engine
-- Pure functions only: no WoW API calls, testable outside the game client.

MakeSpace = MakeSpace or {}
MakeSpace.Verdict = {}

local LEVEL_GAP_YELLOW = 10
local LEVEL_GAP_GREEN = 20
local RARE_QUALITY = 3
-- bindType values from GetItemInfo.
local UNCOMMON_QUALITY = 2

--- Can the player sell this instead of destroying it? Any green on something a
-- vendor will buy. The tooltip then says "Safe to vendor" rather than "Safe to
-- delete", so the two always read the same way whichever rule made the green.
function MakeSpace.Verdict.Sellable(item, verdict)
  return verdict == "green" and (item.sellPrice or 0) > 0
end

-- An Enchanter can turn green and better gear into materials, so for them such
-- gear is never plain vendor trash, whatever a vendor or the auction house pays.
local function hasEnchanting(state)
  return state ~= nil and state.professionNames ~= nil and state.professionNames["Enchanting"] == true
end

local function needsAnyOf(lookupTable, keys)
  for i = 1, #keys do
    if lookupTable[keys[i]] then return true end
  end
  return false
end

local function professionNamesOf(profEntries)
  local names = {}
  for i = 1, #profEntries do
    names[#names + 1] = profEntries[i][1]
  end
  return names
end

-- Could this piece be an upgrade over something worn? Crude on purpose (no stats,
-- no class): it only keeps quiet when the answer is obviously "keep it", like a
-- blue in the bag while a white is worn. An empty slot counts; unknown gear (nil) does not.
local function couldBeUpgrade(item)
  local worn = item.equippedInSlots
  if not worn then return false end
  for i = 1, #worn do
    if (item.quality or 0) > worn[i].quality then return true end
    if (item.itemLevel or 0) > worn[i].itemLevel then return true end
  end
  return false
end

local note = MakeSpace.Notes.Get
MakeSpace.Verdict.Note = note

--- A yellow verdict for a rule to return: verdict, reason, detail, tag, heading.
local function yellow(key, ...)
  local reason, heading = note(key, ...)
  return "yellow", reason, nil, nil, heading
end

--- A green verdict for a rule to return: verdict, reason, detail. The words are in notes.lua.
local greenNote = MakeSpace.Notes.Green
local function green(key, ...)
  local reason, detail = greenNote(key, ...)
  return "green", reason, detail
end

local PLACEHOLDER_ITEM_LEVEL = 1

local function evaluateLevelGap(item, state)
  if not (item.isBound and item.isEquippable) then return nil end
  if item.hasEffect then return nil end
  -- A trinket is worn for what it does, so one read as plain is a missed Use line.
  if item.equipSlot == "INVTYPE_TRINKET" then return nil end
  if couldBeUpgrade(item) then return nil end

  -- A low required level does not make gear outdated by itself: plenty of
  -- items with a modest requirement have an item level a character at this
  -- level still wears. If its item level is at or above the player's level,
  -- it is not "low level".
  if item.itemLevel and item.itemLevel >= state.level then return nil end

  -- Judge by the higher of the two. Some items require level 1 but have an item
  -- level of their own (The Stitcher: requires 1, item level 24), and the item
  -- level is the truer picture. Gear is only outdated when both say so.
  local requiredLevel = item.reqLevel or 0
  local itemLevel = item.itemLevel or 0
  -- Item level 1 with no required level is a placeholder, not a level: special
  -- items carry it (the Argent Dawn Commission, insignias, holiday outfits,
  -- cosmetics), and so does starter gear. Neither says "outdated", so there is
  -- no basis to judge.
  if requiredLevel == 0 and itemLevel <= PLACEHOLDER_ITEM_LEVEL then return nil end
  local compareLevel = math.max(requiredLevel, itemLevel)
  if compareLevel <= 0 then return nil end

  local gap = state.level - compareLevel
  if gap < LEVEL_GAP_YELLOW then return nil end

  -- Rare and better gear can sell well or be disenchanted, so it is a hint
  -- at most, never a "safe".
  local canBeGreen = (item.quality or 0) < RARE_QUALITY
  if (item.quality or 0) >= UNCOMMON_QUALITY and hasEnchanting(state) then canBeGreen = false end

  local very = gap >= LEVEL_GAP_GREEN
  if very and canBeGreen then
    return green("outleveled_gear", requiredLevel, itemLevel, state.level)
  end
  return yellow("outleveled_gear", very, requiredLevel, itemLevel, state.level)
end

-- QuestInfo field indices (data/quest_items.lua is generated).
local QUEST_INFO_LEVEL = 1
local QUEST_INFO_NAME  = 3

-- QuestInfo[questID][QUEST_INFO_FACTION] is "A" or "H" when only that
-- faction can take the quest; absent means open to both.
local QUEST_INFO_FACTION = 4
local QUEST_INFO_CLASSES = 5 -- class bitmask, when only some classes can take the quest
local QUEST_INFO_SKILL   = 7 -- skillLine ID of the profession the quest needs, when it needs one
local QUEST_INFO_RACES = 6   -- race bitmask, when only some races of a faction can
local FACTION_CODES = { Alliance = "A", Horde = "H" }

-- The game's class and race bits, by class token and race file. A race this
-- table does not know (a newer one) is never filtered on.
local CLASS_BITS = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16,
                     SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local RACE_BITS = { Human = 1, Orc = 2, Dwarf = 4, NightElf = 8, Scourge = 16,
                    Tauren = 32, Gnome = 64, Troll = 128, BloodElf = 512, Draenei = 1024 }

-- Does a bitmask include a bit? Arithmetic, since masks can pass 32 bits.
local function maskHas(mask, bit)
  return mask % (2 * bit) >= bit
end

-- Standing turn-ins (the cloth donations, the war effort quests) would keep every
-- stack of that material quiet for good, so they do not count as a use.
local IGNORED_QUEST_PREFIXES = { "A Donation of ", "The Alliance Needs ", "The Horde Needs " }

-- Crafting writs name an item but ask nothing of you until one is in your log; they
-- would otherwise hold every bag, robe and potion of that kind. They count only while in the log.
local LOG_ONLY_QUEST_PREFIX = "Craftsman's Writ"

local function isLogOnlyQuest(questID)
  local info = MakeSpace.Data.QuestInfo and MakeSpace.Data.QuestInfo[questID]
  local name = info and info[QUEST_INFO_NAME]
  return name ~= nil and name:sub(1, #LOG_ONLY_QUEST_PREFIX) == LOG_ONLY_QUEST_PREFIX
end

-- Cooking, First Aid and Fishing can be learned any time, so a quest for one is
-- never out of reach (the same line the other-profession reagent hint draws).
local ANYONE_CAN_LEARN = { [185] = true, [129] = true, [356] = true }

--- Does this quest need a primary profession you do not have? A quest nobody
-- without it can finish never holds an item. Not knowing your professions
-- (skillLines nil) says no, so the item stays held.
-- @param skillLines table|nil  set of your profession skillLine IDs
function MakeSpace.Verdict.NeedsOtherProfession(questID, skillLines)
  local info = MakeSpace.Data.QuestInfo and MakeSpace.Data.QuestInfo[questID]
  local skill = info and info[QUEST_INFO_SKILL]
  return (skill and skillLines and not ANYONE_CAN_LEARN[skill] and not skillLines[skill]) and true or false
end

--- Is this a crafting writ, which counts only while it is in your quest log?
function MakeSpace.Verdict.IsLogOnlyQuest(questID)
  return isLogOnlyQuest(questID)
end

--- Is this quest one that never keeps an item in your bags?
function MakeSpace.Verdict.IsIgnoredQuest(questID)
  local info = MakeSpace.Data.QuestInfo and MakeSpace.Data.QuestInfo[questID]
  local name = info and info[QUEST_INFO_NAME]
  if not name then return false end
  for _, prefix in ipairs(IGNORED_QUEST_PREFIXES) do
    if name:sub(1, #prefix) == prefix then return true end
  end
  return false
end

--- The quests that can keep an item for this player: those their faction, class
-- and race can take, minus the standing turn-ins. Alliance and Horde versions have
-- separate IDs, so an item used by both would otherwise wait on the other side's
-- quest. Quests with no faction data are kept: when unsure, the item stays needed.
-- @param questIDs table        quest IDs from QuestItems
-- @param who  string|table|nil  "Alliance" or "Horde" (anything else keeps both), or
--   { faction, class (token), race (file), skillLines (set; nil: not known), inLog = function(questID) }
-- @return table  the quests that can matter (may be empty)
function MakeSpace.Verdict.QuestsThatMatter(questIDs, who)
  local faction = type(who) == "table" and who.faction or who
  local classBit = type(who) == "table" and CLASS_BITS[who.class] or nil
  local raceBit = type(who) == "table" and RACE_BITS[who.race] or nil
  local code = FACTION_CODES[faction]
  local info = MakeSpace.Data.QuestInfo
  local inLog = type(who) == "table" and who.inLog or nil
  local skillLines = type(who) == "table" and who.skillLines or nil
  local kept = {}
  for i = 1, #questIDs do
    local questInfo = info and info[questIDs[i]]
    local questFaction = questInfo and questInfo[QUEST_INFO_FACTION]
    local classes = questInfo and questInfo[QUEST_INFO_CLASSES]
    local races = questInfo and questInfo[QUEST_INFO_RACES]
    -- A quest for a profession you do not have can never be finished, unless you
    -- already took it. Not known which professions you have: it stays.
    local needsOtherProfession = MakeSpace.Verdict.NeedsOtherProfession(questIDs[i], skillLines)
        and not (inLog and inLog(questIDs[i]))
    if not MakeSpace.Verdict.IsIgnoredQuest(questIDs[i])
        and not (isLogOnlyQuest(questIDs[i]) and not (inLog and inLog(questIDs[i])))
        and (not code or questFaction == nil or questFaction == code)
        and not (classBit and classes and not maskHas(classes, classBit))
        and not (raceBit and races and not maskHas(races, raceBit))
        and not needsOtherProfession then
      kept[#kept + 1] = questIDs[i]
    end
  end
  return kept
end

local OTHER_FACTION = { Alliance = "Horde", Horde = "Alliance" }

--- Is every quest that uses this item one only the other faction can take?
-- Every quest needs a known faction: one open to both, or with no data, means the
-- item may still be wanted.
-- @param questIDs table|nil  all quests that use the item
-- @param faction string  "Alliance" or "Horde"
-- @return boolean
function MakeSpace.Verdict.OnlyOtherFactionQuests(questIDs, faction)
  local code = FACTION_CODES[faction]
  local info = MakeSpace.Data.QuestInfo
  if not (code and questIDs and #questIDs > 0 and info) then return false end
  for i = 1, #questIDs do
    local questFaction = info[questIDs[i]] and info[questIDs[i]][QUEST_INFO_FACTION]
    if not questFaction or questFaction == code then return false end
  end
  return true
end

--- Build "[level] name" from QuestInfo, using runtimeName as override.
-- The WoW API only returns quest names for quests still in the active log,
-- so completed quests need the static name from QuestInfo.
local function questLabel(questID, runtimeName)
  local info = MakeSpace.Data.QuestInfo and MakeSpace.Data.QuestInfo[questID]
  local name = runtimeName
  if not name and info then
    name = info[QUEST_INFO_NAME]
  end
  if not name then return nil end
  if info and info[QUEST_INFO_LEVEL] then
    return "[" .. info[QUEST_INFO_LEVEL] .. "] " .. name
  end
  return name
end

--- The quest's plain name from QuestInfo, or nil when it is not known.
local function questName(questID)
  local info = MakeSpace.Data.QuestInfo and MakeSpace.Data.QuestInfo[questID]
  return info and info[QUEST_INFO_NAME] or nil
end

-- Only the game's own quest items are certain to be finished with. Anything
-- else a quest happens to ask for (tools, mats, gear) may have other uses.
local QUEST_CLASS_ID = 12
local function isOrdinaryItem(item)
  return item.classID ~= nil and item.classID ~= QUEST_CLASS_ID and not item.questProvided
end

-- Quest givers' notes, crates and parchments are often not quest-class items in the
-- game, yet nothing else wants them. Items that quests only hand out count as
-- quest-bound in these kinds: scrolls, "other" consumables and plain miscellaneous.
-- Gear, food and potions never do.
local PROVIDED_KINDS = { [0] = { [4] = true, [8] = true }, [15] = { [0] = true } }

--- Is this a quest-provided note or crate that is safe once its quest is done?
function MakeSpace.Verdict.IsQuestProvided(itemID, classID, subClassID, isEquippable)
  local provided = MakeSpace.Data and MakeSpace.Data.QuestProvided
  if not (provided and provided[itemID]) or isEquippable then return false end
  local kinds = PROVIDED_KINDS[classID]
  return kinds ~= nil and kinds[subClassID] == true
end

-- A giver's note or crate that only the quest hands out, and a library book that is
-- handed in once: nothing else asks for them, so the finished quest ends their use.
local function endsWithItsQuest(item)
  local books = MakeSpace.Data.LibraryBooks
  return item.questProvided == true or (books ~= nil and books[item.id] ~= nil)
end

local function evaluateCompletedQuestStarter(item)
  if not (item.startsQuestID and item.startsQuestCompleted) then return nil end
  local label = questLabel(item.startsQuestID, item.startsQuestName)
  if isOrdinaryItem(item) then return nil end
  if endsWithItsQuest(item) then return green("quest_completed", label) end
  -- Any other starter may be wanted by a later quest the data does not list (Titan
  -- Relic), so the finished quest is worth a glance and nothing more.
  return yellow("quest_starter_done", label)
end

local function evaluateVendorReagent(item, state)
  local vendorData = MakeSpace.Data.VendorReagents
      and MakeSpace.Data.VendorReagents[item.id]
  if not vendorData then return nil end

  -- "You have no use for this" needs the full list of your professions. When
  -- the scanner could not read it all, say nothing.
  if state.professionsKnown == false then return nil end

  if vendorData.excludeClasses
      and state.playerClass
      and vendorData.excludeClasses[state.playerClass] then
    return nil
  end

  local profEntries = MakeSpace.Data.ReagentProfessions
      and MakeSpace.Data.ReagentProfessions[item.id]

  if profEntries and state.professionNames then
    local names = professionNamesOf(profEntries)
    if needsAnyOf(state.professionNames, names) then return nil end
    return green("vendor_reagent", names)
  end

  if not state.professionSkillLines then return nil end
  if needsAnyOf(state.professionSkillLines, vendorData) then return nil end
  return green("vendor_reagent")
end

local function evaluateClassReagent(item, state)
  local classReagent = MakeSpace.Data.ClassReagents
      and MakeSpace.Data.ClassReagents[item.id]
  if not classReagent or not state.playerClass then return nil end
  if classReagent.classes[state.playerClass] then return nil end

  local classList = {}
  for class in pairs(classReagent.classes) do
    classList[#classList + 1] = class:sub(1, 1) .. class:sub(2):lower()
  end
  table.sort(classList)

  local source = classReagent.verdict == "green" and "vendor" or "world drop"
  local classString = table.concat(classList, ", ")

  local whole = classString .. " only (" .. source .. ")"
  if classReagent.verdict == "yellow" then return yellow("wrong_class_reagent", whole) end
  return classReagent.verdict, whole
end

-- An open quest far below the player: its item is only held for a quest that
-- is barely worth finishing. Only a hint. Chains and rewards can still make a
-- low quest worth it, so it says "consider", never "delete".
local QUEST_TRIVIAL_GAP = 10

-- Is this open quest far below the player? A repeatable quest keeps wanting its
-- item at any level (Blood Shards), a class quest is never called low (it is worth doing
-- at any level, and a quest line of it goes on), and a quest with no level data is unknown.
local function isTrivialQuest(questID, state)
  local repeatable = MakeSpace.Data.RepeatableQuests
  if repeatable and repeatable[questID] then return false end
  local info = MakeSpace.Data.QuestInfo
  local entry = info and info[questID]
  if entry and entry[QUEST_INFO_CLASSES] then return false end
  local level = entry and entry[QUEST_INFO_LEVEL]
  return level ~= nil and level > 0 and level + QUEST_TRIVIAL_GAP <= (state.level or 1)
end

--- Is this quest so far below the level that nobody keeps an item for it?
function MakeSpace.Verdict.IsTrivialQuest(questID, level)
  return isTrivialQuest(questID, { level = level })
end

-- Does an open quest still hold this item? Quests far below you do not: nobody
-- keeps a reagent for a level 6 quest at level 60. A soft hint on a consumable
-- stays quiet while you are on such a quest. Reagent hints do not check quests:
-- the tooltip names the quest under the hint instead.
local function heldByOpenQuest(item, state)
  local open = item.openQuestIDs
  if not open and item.questItemQuestIDs and not item.allQuestObjectivesCompleted then
    open = item.questItemQuestIDs
  end
  if not open then return false end
  for i = 1, #open do
    if not isTrivialQuest(open[i], state) then return true end
  end
  return false
end

-- A quest you are on, or one this item starts, still wants a consumable: soft
-- hints on it stay quiet. A quest you have not taken does not hold it.
local function wantedByQuest(item, state)
  return item.startsQuestID or (item.onOpenQuest and heldByOpenQuest(item, state))
end

local function evaluateTrivialQuestItem(item, state)
  if not item.questItemQuestIDs or item.allQuestObjectivesCompleted then return nil end
  if isOrdinaryItem(item) then return nil end
  -- A quest you are on keeps its item without a word: the tooltip already names the quest.
  if item.onOpenQuest then return nil end
  local open = item.openQuestIDs or item.questItemQuestIDs
  if #open == 0 then return nil end
  for i = 1, #open do
    if not isTrivialQuest(open[i], state) then return nil end
  end
  local label = #open == 1 and questLabel(open[1], nil) or nil
  local verdict, reason, _, _, heading = yellow("quest_not_worth", label)
  return verdict, reason, label, nil, heading
end

-- An item wanted only by quests the player cannot do for a long while can wait in
-- the bank. A quest qualifies when it is
--   far off: judged by the level needed to ACCEPT it (data/quest_availability.lua),
--     not its own level (a level 60 war effort quest opens at level 1); or
--   event: a Darkmoon Faire or holiday quest, whatever your level (the addon cannot
--     tell if the event is on, so it only names it).
-- Every open quest must qualify; one in your log, within reach or with no data keeps
-- the item in your bags. A plain material is left alone when a recipe uses it.
local QUEST_DISTANT_GAP = 10

--- Is this quest too far off to accept for a long while? False when its accept
--- level is unknown. Events are not judged here.
function MakeSpace.Verdict.IsDistantQuest(questID, level)
  local required = MakeSpace.Data.QuestRequiredLevels
  local needed = required and required[questID]
  return needed ~= nil and needed > (level or 1) + QUEST_DISTANT_GAP
end

local function evaluateDistantQuestItem(item, state)
  if item.onOpenQuest then return nil end
  -- Things in constant use (Soul Shards, class reagents, the hearthstone, a
  -- profession's tools) are not "for later", whatever a far quest also asks for.
  if MakeSpace.Safety.InConstantUse(item) then return nil end
  local required = MakeSpace.Data.QuestRequiredLevels
  local events = MakeSpace.Data.QuestEvents
  if not (required or events) then return nil end
  local quests = item.openQuestIDs
  if not (quests and #quests > 0) then
    if not item.startsQuestID or item.startsQuestCompleted then return nil end
    quests = { item.startsQuestID }
  end
  if isOrdinaryItem(item) then
    if item.isEquippable then return nil end
    local data = MakeSpace.Data
    if data.ReagentProfessions and data.ReagentProfessions[item.id] then return nil end
    if data.VendorReagents and data.VendorReagents[item.id] then return nil end
  end

  local nearestLevel, nearestQuest, eventName, eventQuest
  for i = 1, #quests do
    local quest = quests[i]
    local event = events and events[quest]
    if event then
      if not eventName then eventName, eventQuest = event, quest end
    else
      local level = required and required[quest]
      if not level or level <= (state.level or 1) + QUEST_DISTANT_GAP then return nil end
      if not nearestLevel or level < nearestLevel then nearestLevel, nearestQuest = level, quest end
    end
  end
  if nearestLevel then
    return yellow("later_quest", nearestLevel, questName(nearestQuest))
  end
  return yellow("later_event", eventName, questName(eventQuest))
end

-- Items worth a word that no quest or recipe rule can say. Library books are
-- handed in one by one for rewards, and the game will not give a deleted one
-- back. Blood Shards are a currency for repeatable buffs. Both are only a hint.
local BLOOD_SHARD_ID = 5075

local function evaluateItemHint(item, state)
  local books = MakeSpace.Data.LibraryBooks
  if books and books[item.id] then
    -- A book whose quest is done can no longer be handed in.
    if item.startsQuestCompleted or item.allQuestObjectivesCompleted then return nil end
    return yellow("library_book", state.faction)
  end
  -- Mangletooth is a Horde NPC, so an Alliance character has no use for it.
  if item.id == BLOOD_SHARD_ID and state.faction ~= "Alliance" then
    return yellow("shard_buff")
  end
  return nil
end

local function evaluateQuestObjective(item)
  if not item.questItemQuestIDs then return nil end
  if not item.allQuestObjectivesCompleted then return nil end
  if isOrdinaryItem(item) then return nil end
  -- An item that also starts a quest is the starter rule's: it says "a later quest
  -- may want it", and a green here would overrule that hint.
  if item.startsQuestID and not endsWithItsQuest(item) then return nil end
  -- A quest item you can use may do more than the quests we know of: a summoning
  -- amulet, a ghost revealer, a piece that is combined later. Finished quests say
  -- nothing about that, so silence is the only safe answer.
  if item.hasEffect then return nil end
  local count = #item.questItemQuestIDs
  if count > 1 then
    return green("quests_completed", count)
  end
  local label = questLabel(item.questItemQuestIDs[1], nil)
  return green("quest_completed", label)
end

-- A quest item for the other faction: nothing here can ever hand it in. Only the
-- game's own quest items and plain miscellaneous drops count, since a quest that
-- asks for cloth or a tool says nothing about the item's other uses.
local MISC_CLASS_ID = 15
local function evaluateOtherFactionQuestItem(item, state)
  if not item.otherFactionQuestsOnly or item.questItemQuestIDs or item.startsQuestID then return nil end
  if item.isEquippable then return nil end
  local plainDrop = item.classID == MISC_CLASS_ID and item.subClassID == 0
  if item.classID ~= QUEST_CLASS_ID and not plainDrop then return nil end
  local other = OTHER_FACTION[state.faction or ""]
  if not other then return nil end
  return yellow("other_faction_quest", other)
end

local TRADE_GOODS_CLASS_ID = 7

-- Vendor value that counts as "worth a trip to the vendor", in copper. It
-- grows with the player's level because the same coins mean less later on, and
-- faster after level 30, when gold starts to flow: 30c at level 1, about 1s25c
-- at 20, 1s75c at 30, about 18s at 60. Nothing here is set by the player.
local WORTH_KEEPING_BASE_COPPER = 25
local WORTH_KEEPING_PER_LEVEL = 5
local STEEPER_AFTER_LEVEL = 30
local WORTH_KEEPING_STEEP_PER_LEVEL = 54
local POOR_QUALITY = 0

-- Where a gray stops being plainly safe to delete and starts being worth some
-- silver, in copper, by player level. A little higher than the general
-- threshold above: 50c at level 2, about 1s75c at 20, 2s45c at 30, about 25s
-- at 60.
local GRAY_WORTH_BASE_COPPER = 35
local GRAY_WORTH_PER_LEVEL = 7
local GRAY_WORTH_STEEP_PER_LEVEL = 76

--- base + perLevel * level, with steepPerLevel instead above STEEPER_AFTER_LEVEL.
local function levelCurve(base, perLevel, steepPerLevel, level)
  local early = math.min(level, STEEPER_AFTER_LEVEL)
  local late = math.max(level - STEEPER_AFTER_LEVEL, 0)
  return base + perLevel * early + steepPerLevel * late
end

local function grayThreshold(state)
  return levelCurve(GRAY_WORTH_BASE_COPPER, GRAY_WORTH_PER_LEVEL, GRAY_WORTH_STEEP_PER_LEVEL, state.level or 1)
end

-- Marks a verdict as "gray item" so the scanner can thin them out.
MakeSpace.Verdict.POOR_QUALITY_TAG = "poorQuality"
local POOR_QUALITY_TAG = MakeSpace.Verdict.POOR_QUALITY_TAG

local function valueThreshold(state)
  return levelCurve(WORTH_KEEPING_BASE_COPPER, WORTH_KEEPING_PER_LEVEL, WORTH_KEEPING_STEEP_PER_LEVEL, state.level or 1)
end

--- What the whole stack sells for to a vendor, in copper.
local function stackValue(item)
  return (item.sellPrice or 0) * (item.count or 1)
end

local COPPER_PER_SILVER = 100
local COPPER_PER_GOLD = 10000

--- "1g 20s 5c" for an amount in copper (zero parts left out).
function MakeSpace.Verdict.FormatMoney(copper)
  copper = math.floor(copper or 0)
  local gold = math.floor(copper / COPPER_PER_GOLD)
  local silver = math.floor((copper % COPPER_PER_GOLD) / COPPER_PER_SILVER)
  local rest = copper % COPPER_PER_SILVER
  local parts = {}
  if gold > 0 then parts[#parts + 1] = gold .. "g" end
  if silver > 0 then parts[#parts + 1] = silver .. "s" end
  if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "c" end
  return table.concat(parts, " ")
end

-- Colour code for item rarity names in tooltips.
local QUALITY_HEX = {
  [0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00",
  [3] = "|cff0070dd", [4] = "|cffa335ee", [5] = "|cffff8000",
}

--- Item name in its rarity colour.
function MakeSpace.Verdict.ColoredName(name, quality)
  local colors = _G and _G.ITEM_QUALITY_COLORS
  local hex = colors and colors[quality or 1] and colors[quality or 1].hex or QUALITY_HEX[quality or 1] or QUALITY_HEX[1]
  return hex .. name .. "|r"
end

--- The reason line for a gray. Only the cheapest gray keeps a dot, so it says so.
-- @param value     number   what the stack sells for, in copper
-- @param isWorthSilver boolean  a gray above the safe-to-delete value: yellow, and
--   the reason warns that it is worth something
function MakeSpace.Verdict.PoorQualityReason(value, isWorthSilver)
  if isWorthSilver then
    return note("gray_worth", MakeSpace.Verdict.FormatMoney(value))
  end
  return (greenNote("cheapest_gray", MakeSpace.Verdict.FormatMoney(value)))
end

-- Gray items. Cheap ones are safe to delete. One that sells for real money gets
-- a yellow warning instead, and the scanner keeps only the cheapest gray's dot,
-- so that warning only shows when no cheaper gray is green. Anything a quest or
-- recipe still lists is left alone.
-- Below this level gray gear in a slot you wear nothing in is still an upgrade: a new
-- character may well wear it, so it is not called junk.
local NAKED_SLOT_LEVEL = 10

local function fillsAnEmptySlot(item)
  for _, worn in ipairs(item.equippedInSlots or {}) do
    if worn.quality == 0 and worn.itemLevel == 0 then return true end
  end
  return false
end

--- Is this gear for a slot you wear nothing in, while you are still too low a level for
-- that to be on purpose? Such a piece is no junk, whatever it is worth. Shared by the
-- gray's verdict and by making room, so the two never disagree.
-- @param item table   the scanner's item fields
-- @param level number your level
function MakeSpace.Verdict.IsStarterGear(item, level)
  return (item.isEquippable and (level or 1) < NAKED_SLOT_LEVEL and fillsAnEmptySlot(item)) or false
end

local function evaluatePoorQuality(item, state)
  if item.quality ~= POOR_QUALITY then return nil end
  if item.questItemQuestIDs then return nil end
  -- A gray nobody will buy is a token, not junk (see "Gray items by vendor value").
  if (item.sellPrice or 0) <= 0 then return nil end
  if MakeSpace.Verdict.IsStarterGear(item, state.level) then return nil end
  if MakeSpace.Data.ReagentProfessions
      and MakeSpace.Data.ReagentProfessions[item.id] then
    return nil
  end

  local value = stackValue(item)
  if value >= grayThreshold(state) then
    local reason, heading = MakeSpace.Verdict.PoorQualityReason(value, true)
    return "yellow", reason, nil, POOR_QUALITY_TAG, heading
  end
  return "green", MakeSpace.Verdict.PoorQualityReason(value), nil, POOR_QUALITY_TAG
end

--- Keep only the cheapest few grays green, so a full bag is not a wall of dots.
-- Deleting one lights up the next.
-- @param entries table  list of { key, bag, slot, value } for every gray with a dot
-- @param maxDots number how many may stay green
-- @return table  set of keys that should go silent
function MakeSpace.Verdict.SilenceAllButCheapest(entries, maxDots)
  local sorted = {}
  for i = 1, #entries do sorted[i] = entries[i] end
  table.sort(sorted, function(a, b)
    if a.value ~= b.value then return a.value < b.value end
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
  end)

  local silenced = {}
  for i = maxDots + 1, #sorted do silenced[sorted[i].key] = true end
  return silenced
end

--- The reason line for a gray at a vendor, where every gray with a price is green.
function MakeSpace.Verdict.VendorGrayReason(value)
  return (greenNote("vendor_gray", MakeSpace.Verdict.FormatMoney(value)))
end

-- Only plain crafting materials can be called unused. The other Trade Goods
-- subclasses (generic, parts, explosives, devices, other, enchanting rods and
-- oils) hold things
-- you use directly, tokens, and every new item the data has not seen yet.
local MATERIAL_SUBCLASSES = {
  [4] = true,  -- Jewelcrafting
  [5] = true,  -- Cloth
  [6] = true,  -- Leather
  [7] = true,  -- Metal and Stone
  [8] = true,  -- Meat
  [9] = true,  -- Herb
  [10] = true, -- Elemental
  [13] = true, -- Materials
}

local function evaluateNoRecipeUse(item, state)
  -- Epic 5.1: crafting materials that no recipe uses for any profession.
  -- Gear, consumables, and quest items are excluded by the classID gate.
  if item.classID ~= TRADE_GOODS_CLASS_ID then return nil end
  if not MATERIAL_SUBCLASSES[item.subClassID] then return nil end
  -- Nothing to sell usually means a token or currency, not a leftover.
  if (item.sellPrice or 0) <= 0 then return nil end

  -- Already used in at least one recipe -- nothing to flag
  if MakeSpace.Data.ReagentProfessions
      and MakeSpace.Data.ReagentProfessions[item.id] then
    return nil
  end

  -- Quest objective or starter -- leave for quest rules / tooltip context
  if MakeSpace.Data.QuestItems
      and MakeSpace.Data.QuestItems[item.id] then
    return nil
  end

  -- Vendor reagent -- already handled by evaluateVendorReagent
  if MakeSpace.Data.VendorReagents
      and MakeSpace.Data.VendorReagents[item.id] then
    return nil
  end

  -- Class reagent -- already handled by evaluateClassReagent
  if MakeSpace.Data.ClassReagents
      and MakeSpace.Data.ClassReagents[item.id] then
    return nil
  end

  -- Unused is not the same as worthless: something that sells well might be
  -- worth the vendor trip, so it only gets a yellow.
  local value = stackValue(item)
  if value >= valueThreshold(state) then
    return yellow("no_known_use", MakeSpace.Verdict.FormatMoney(value))
  end

  return green("no_known_use")
end

-- Lore books and manuals that nothing uses (data/read_only_items.lua). The data
-- gives the reason. Safety still holds back an item a quest asks for.
local function evaluateReadOnly(item)
  local reason = MakeSpace.Data.ReadOnlyItems and MakeSpace.Data.ReadOnlyItems[item.id]
  if not reason then return nil end
  return green("read_only", reason)
end

-- Recipes and the reagents behind them. A recipe's item subclass says which
-- profession it teaches. Nothing here says "delete": a recipe for a profession
-- you do not have may sell, and one you cannot use yet is only taking up room,
-- so the advice is to bank it or sell it, and the player decides.
local RECIPE_CLASS_ID = 9
local RECIPE_PROFESSIONS = {
  [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering",
  [4] = "Blacksmithing", [5] = "Cooking", [6] = "Alchemy",
  [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing",
}
-- A reagent is "outleveled" once every recipe that needs it (counting what it is
-- turned into) has turned green: past that, skill-ups are under half and fall to
-- nothing at gray. The data holds the skill where the last one turns green. Older
-- data falls back to the best recipe's learnable-at skill, which is earlier, and
-- the wording then only says the recipes "use it".
local OUTLEVELED_FALLBACK_GAP = 0
-- A recipe you cannot learn yet gets the bank hint once it is this far out of
-- reach. A profession you have stopped leveling has nothing "close", so for
-- it any shortfall counts (see MakeSpace.Progress).
local RECIPE_SKILL_GAP = 25
local RECIPE_IDLE_SKILL_GAP = 0
local RECIPE_LEVEL_GAP = 3
-- A reagent is "a while away" when out of reach by this much. It is wider than a
-- recipe's gap because one reagent feeds many recipes. It shrinks to the recipe gap
-- once the profession goes quiet (half the idle time) and stays there when idle. A
-- reagent is never banked on any shortfall: the tooltip already says what it is for.
local BANK_SKILL_GAP = 50
local BANK_QUIET_SKILL_GAP = RECIPE_SKILL_GAP

local function evaluateRecipe(item, state)
  if item.classID ~= RECIPE_CLASS_ID then return nil end
  local profession = RECIPE_PROFESSIONS[item.subClassID]
  if not profession then return nil end
  -- A recipe you already know teaches nothing. Bound, it cannot be sold either; a
  -- tradeable one may still sell, so it only gets the auction hint.
  if item.recipeKnown then
    if item.isBound then return green("recipe_known") end
    return yellow("recipe_known")
  end
  if state.professionsKnown == false or not state.professionNames then return nil end

  if not state.professionNames[profession] then
    -- A bound recipe cannot be sold, so there is nothing to suggest.
    if item.isBound then return nil end
    return yellow("not_your_profession")
  end

  local rank = state.professionRanks and state.professionRanks[profession]
  local idle = state.professionIdle and state.professionIdle[profession]
  local skillGap = idle and RECIPE_IDLE_SKILL_GAP or RECIPE_SKILL_GAP
  if rank and item.requiredSkill and item.requiredSkill > rank + skillGap then
    return yellow("later_skill", profession, item.requiredSkill)
  end
  if item.reqLevel and item.reqLevel > (state.level or 1) + RECIPE_LEVEL_GAP then
    return yellow("later_level", item.reqLevel)
  end
  return nil
end

-- Where a reagent is used, directly and through what it is turned into (copper
-- bars go into bronze bars, which smithing and engineering use far higher up).
-- ReagentChains (generated) holds the downstream uses. A use through a conversion
-- counts only if you have the profession that makes it: a Blacksmith without
-- Leatherworking cannot turn Light Leather into Medium Leather. The professions a
-- chain entry needs are in its fifth field.
local CHAIN_NEEDED = 5

-- Can this player make every conversion on the way to this use? With the
-- professions unknown the use counts: when unsure, the item stays needed.
local function chainReachable(entry, state)
  local needed = entry[CHAIN_NEEDED]
  if not needed then return true end
  local have = state and state.professionNames
  if not have then return true end
  for i = 1, #needed do
    if not have[needed[i]] then return false end
  end
  return true
end

-- The uses as one list: direct recipes, then those that take something made from
-- the reagent. nearOnly keeps just the first conversion (ReagentChainsNear), for
-- the tooltip; the verdict always follows the whole chain. Data from before the
-- near table existed falls back to the full chains.
local function useList(itemID, state, nearOnly)
  local direct = MakeSpace.Data.ReagentProfessions and MakeSpace.Data.ReagentProfessions[itemID]
  if not direct then return nil end
  local chainTable = (nearOnly and MakeSpace.Data.ReagentChainsNear) or MakeSpace.Data.ReagentChains
  local chains = chainTable and chainTable[itemID]
  local list = {}
  local function add(name, minSkill, maxSkill, greenSkill)
    if greenSkill == 0 then greenSkill = nil end
    list[#list + 1] = { name = name, minSkill = minSkill, maxSkill = maxSkill, greenSkill = greenSkill }
  end
  for i = 1, #direct do add(direct[i][1], direct[i][3], direct[i][4], direct[i][5]) end
  if chains then
    for i = 1, #chains do
      if chainReachable(chains[i], state) then
        add(chains[i][1], chains[i][2], chains[i][3], chains[i][4])
      end
    end
  end
  return list
end

-- The uses merged per profession into { name, minSkill, maxSkill, greenSkill }.
-- Public so the tooltip shows the same ranges the verdict judges by.
local function reagentUses(itemID, state, nearOnly)
  local list = useList(itemID, state, nearOnly)
  if not list then return nil end
  local merged, order = {}, {}
  for i = 1, #list do
    local entry = list[i]
    local use = merged[entry.name]
    if not use then
      use = { name = entry.name, minSkill = entry.minSkill, maxSkill = entry.maxSkill,
              greenSkill = entry.greenSkill }
      merged[entry.name] = use
      order[#order + 1] = use
    else
      if entry.minSkill and (not use.minSkill or entry.minSkill < use.minSkill) then use.minSkill = entry.minSkill end
      if entry.maxSkill and (not use.maxSkill or entry.maxSkill > use.maxSkill) then use.maxSkill = entry.maxSkill end
      if entry.greenSkill and (not use.greenSkill or entry.greenSkill > use.greenSkill) then use.greenSkill = entry.greenSkill end
    end
  end
  return order
end
MakeSpace.Verdict.ReagentUses = reagentUses

-- Each use of a reagent on its own, direct and through what is made from it,
-- kept apart. Merged into one range they hide a gap ("used up to 65, then
-- again from 200"), and the gap is what tells a spent stack from one to bank.
local function reagentSegments(itemID, state)
  return useList(itemID, state)
end

--- What the recipes say about a reagent for each profession you have, one line
-- each, for /makespace why. A use needing a profession you lack is listed as not counted.
-- @return table list of strings (empty when the item is no reagent or professions are unknown)
function MakeSpace.Verdict.ReagentUseFacts(itemID, state)
  local direct = MakeSpace.Data.ReagentProfessions and MakeSpace.Data.ReagentProfessions[itemID]
  if not direct or not (state and state.professionNames and state.professionRanks) then return {} end
  local chains = MakeSpace.Data.ReagentChains and MakeSpace.Data.ReagentChains[itemID] or {}
  local lines = {}
  local function standing(rank, minSkill, maxSkill, green)
    if green and rank >= green then return "behind you" end
    if not green and maxSkill and rank > maxSkill + OUTLEVELED_FALLBACK_GAP then return "behind you" end
    if minSkill and minSkill > rank then return "ahead of you" end
    return "in use now"
  end
  local function describe(name, minSkill, maxSkill, green, via)
    local rank = state.professionRanks[name]
    if not rank then return end
    if green == 0 then green = nil end
    local range = (minSkill and maxSkill) and (minSkill .. " to " .. maxSkill) or "?"
    local text = name .. " " .. rank .. ": recipes " .. range
        .. (green and (", green at " .. green) or "") .. ", " .. standing(rank, minSkill, maxSkill, green)
    if via then text = text .. " (through " .. table.concat(via, ", ") .. ")" end
    lines[#lines + 1] = text
  end
  for i = 1, #direct do
    if state.professionNames[direct[i][1]] then
      describe(direct[i][1], direct[i][3], direct[i][4], direct[i][5])
    end
  end
  for i = 1, #chains do
    local entry = chains[i]
    if state.professionNames[entry[1]] then
      local missing
      for _, need in ipairs(entry[CHAIN_NEEDED] or {}) do
        if not state.professionNames[need] then missing = need break end
      end
      if missing then
        lines[#lines + 1] = entry[1] .. ": recipes " .. entry[2] .. " to " .. entry[3]
            .. " through " .. table.concat(entry[CHAIN_NEEDED], ", ")
            .. ", not counted, you have no " .. missing
      else
        describe(entry[1], entry[2], entry[3], entry[4], entry[CHAIN_NEEDED])
      end
    end
  end
  return lines
end

local Auction = MakeSpace.Auction
-- Below this a stack is not worth keeping: buying it again later costs next to
-- nothing. Half the bar where a gray stops being plainly junk, since a reagent
-- can still be wanted and a gray cannot; never less than a flat floor or 5c a level.
local WORTH_LITTLE_FLOOR_PER_SLOT = 50
local WORTH_LITTLE_PER_LEVEL = 5
local WORTH_LITTLE_GRAY_SHARE = 0.5
local function worthLittleCopper(state)
  return math.max(WORTH_LITTLE_FLOOR_PER_SLOT, (state.level or 1) * WORTH_LITTLE_PER_LEVEL,
      math.floor(grayThreshold(state) * WORTH_LITTLE_GRAY_SHARE))
end

--- The line under which a stack counts as costing next to nothing (copper).
function MakeSpace.Verdict.WorthLittleLine(state)
  return worthLittleCopper(state)
end

-- A reagent the player's own professions will not use for a good while. Every
-- use of theirs is either far above their skill or already behind them (past
-- the point where its recipes turn green), and at least one is still ahead.
local function evaluateDistantReagent(item, state)
  local segments = reagentSegments(item.id, state)
  if not segments or state.professionsKnown == false then return nil end
  if not (state.professionNames and state.professionRanks) then return nil end

  local nearest -- the smallest gap to a use of theirs that is still ahead
  for i = 1, #segments do
    local name, minSkill = segments[i].name, segments[i].minSkill
    if state.professionNames[name] then
      local rank = state.professionRanks[name]
      if not rank or not minSkill then return nil end
      local green = segments[i].greenSkill
      local behind = green and rank >= green
          or (not green and segments[i].maxSkill and rank > segments[i].maxSkill + OUTLEVELED_FALLBACK_GAP)
      if not behind then
        local quiet = (state.professionIdle and state.professionIdle[name])
            or (state.professionSettling and state.professionSettling[name])
        local gap = quiet and BANK_QUIET_SKILL_GAP or BANK_SKILL_GAP
        if minSkill <= rank + gap then return nil end
        if not nearest or minSkill - rank < nearest.gap then
          nearest = { gap = minSkill - rank, name = name, minSkill = minSkill, rank = rank }
        end
      end
    end
  end
  if not nearest then return nil end
  -- A stack that costs next to nothing to buy again turns green in runRule
  -- (cheapIsGreen), which needs a known price: an item nobody lists may be rare.
  return yellow("later_used_from", nearest.name, nearest.minSkill)
end

-- A reagent every one of your professions that uses it has left behind: the
-- best recipe that needs it is far below your skill. Only a hint, since an
-- alt or a low recipe may still want it.
local function evaluateOutleveledReagent(item, state)
  -- Without the downstream uses we cannot tell a finished material from an
  -- ingredient of something still in demand, so the rule stays silent.
  if not MakeSpace.Data.ReagentChains then return nil end
  local entries = reagentUses(item.id, state)
  if not entries or state.professionsKnown == false then return nil end
  if not (state.professionNames and state.professionRanks) then return nil end

  local newest -- the profession whose recipes are closest behind you
  for i = 1, #entries do
    local name, maxSkill = entries[i].name, entries[i].maxSkill
    if state.professionNames[name] then
      local rank = state.professionRanks[name]
      if not rank or not maxSkill then return nil end
      -- The skill where the last recipe turns green. At that skill it is green
      -- already, so a rank equal to it counts as past.
      local green = entries[i].greenSkill
      local past = green and rank >= green or (not green and rank > maxSkill + OUTLEVELED_FALLBACK_GAP)
      if not past then return nil end
      local until_ = green or (maxSkill + OUTLEVELED_FALLBACK_GAP)
      if not newest or until_ > newest.skill then
        newest = { name = name, skill = until_, green = green ~= nil }
      end
    end
  end
  if not newest then return nil end
  return yellow("outleveled_reagent", newest.name, newest.skill, newest.green)
end

-- The primary professions: a character holds two, so with both taken a
-- reagent for any other profession is not coming into use.
local PRIMARY_PROFESSIONS = {
  Alchemy = true, Blacksmithing = true, Enchanting = true, Engineering = true,
  Herbalism = true, Leatherworking = true, Mining = true, Skinning = true,
  Tailoring = true,
}
local GATHERING_PROFESSIONS = { Herbalism = true, Mining = true, Skinning = true }
local PRIMARY_PROFESSION_SLOTS = 2

--- How many primary professions the player has, and how many of them craft.
local function primaryProfessions(state)
  local total, crafting = 0, 0
  for name in pairs(state.professionNames) do
    if PRIMARY_PROFESSIONS[name] then
      total = total + 1
      if not GATHERING_PROFESSIONS[name] then crafting = crafting + 1 end
    end
  end
  return total, crafting
end

-- A dropped crafting material (no vendor sells it) that none of your professions
-- use, directly or through what it becomes. It may still sell, so the hint comes
-- with prices. Three things keep it quiet: a free primary slot (you may still pick
-- a profession that uses it), a use by Cooking, First Aid or Fishing (anyone can
-- learn those), and a bag of only gathering professions (gathered goods are meant to be sold).
local function evaluateOtherProfessionReagent(item, state)
  if item.classID ~= TRADE_GOODS_CLASS_ID then return nil end
  local entries = reagentUses(item.id, state)
  if not entries or state.professionsKnown == false or not state.professionNames then return nil end
  if not Auction.IsTradeable(item) then return nil end
  local data = MakeSpace.Data
  if data.VendorReagents and data.VendorReagents[item.id] then return nil end
  if data.ClassReagents and data.ClassReagents[item.id] then return nil end
  local total, crafting = primaryProfessions(state)
  if total < PRIMARY_PROFESSION_SLOTS or crafting == 0 then return nil end

  local professions = {}
  for i = 1, #entries do
    local name = entries[i].name
    if state.professionNames[name] or not PRIMARY_PROFESSIONS[name] then return nil end
    professions[#professions + 1] = name
  end
  return yellow("other_profession_reagent", professions)
end

-- Something you right-click to open (clams, bags of loot). It takes a slot now
-- and what is inside often stacks, so opening it usually frees room.
local function evaluateOpenable(item, state)
  if not item.hasLoot then return nil end
  -- A lockbox opens only for a rogue who can pick it, so for anyone else
  -- "open it" would be a hint they cannot act on.
  if item.isLocked and not (state and state.canPickLocks) then return nil end
  return yellow("open_it")
end

-- Food, drink, potions and bandages made for a much lower level than yours
-- restore little now. Only a hint: you may want the stack for an alt.
local CONSUMABLE_CLASS = 0
local OUTLEVELED_SUBCLASSES = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [7] = true } -- potion, elixir, flask, scroll, food and drink, bandage
-- How far below you an item's required level must be before it is called
-- low-level: 10 levels, and 16 from level 55, where much of the best stuff
-- needs 45 (a level 45 food or potion is still the best at 60). The line only moves
-- up, so something flagged at 54 is still flagged at 55, and it stays at 44 until
-- level 61.
local OUTLEVELED_GAP = 10
local LATE_GAME_FROM = 55
local LATE_GAME_GAP = 16
-- Food, drink and stat scrolls still do their job a tier down, so they get this
-- bigger gap, unless your bags hold a better one of the same kind that you can
-- already use: that makes the old one plainly spare, and the gap above applies.
local NO_BETTER_GAP = 15
local function outleveledCutoff(level)
  local cutoff = level - OUTLEVELED_GAP
  if level >= LATE_GAME_FROM then
    cutoff = math.max(LATE_GAME_FROM - 1 - OUTLEVELED_GAP, level - LATE_GAME_GAP)
  end
  return cutoff
end
local CONSUMABLE_NOUNS = { [1] = "potion", [2] = "elixir", [3] = "flask", [4] = "scroll", [5] = "food", [7] = "bandage" }
local FOOD_SUBCLASS = 5
local ELIXIR_SUBCLASS = 2
local FLASK_SUBCLASS = 3
local SCROLL_SUBCLASS = 4
local BANDAGE_SUBCLASS = 7
-- A bandage that heals less than this share of your health is a weak one (20%).
local WEAK_BANDAGE_FRACTION = 0.20
-- The stat scrolls (Strength, Agility, Stamina, Intellect, Spirit, Protection,
-- every rank). Other scrolls in the same class are not for this rule.
-- Which stat each one gives, so a Strength scroll is only ever compared with
-- another Strength scroll.
local SCROLL_STAT = {}
for stat, ids in pairs({
  strength = { 954, 2289, 4426, 10310 }, agility = { 3012, 1477, 4425, 10309 },
  stamina = { 1180, 1711, 4422, 10307 }, intellect = { 955, 2290, 4419, 10308 },
  spirit = { 1181, 1712, 4424, 10306 }, protection = { 3013, 1478, 4421, 10305 },
}) do
  for _, id in ipairs(ids) do SCROLL_STAT[id] = stat end
end
local STAT_SCROLLS = SCROLL_STAT
local POTION_SUBCLASS = 1

local CLASS_PLURALS = {
  WARRIOR = "Warriors", PALADIN = "Paladins", HUNTER = "Hunters",
  ROGUE = "Rogues", PRIEST = "Priests", MAGE = "Mages",
  WARLOCK = "Warlocks", SHAMAN = "Shamans", DRUID = "Druids",
}

-- Mana potions and drinks are no use to a class with no mana. The IDs are listed instead
-- of matched by name, so it works in every language.
local MANA_POTIONS = {
  [2455] = true,  -- Minor Mana Potion
  [3385] = true,  -- Lesser Mana Potion
  [3827] = true,  -- Mana Potion
  [6149] = true,  -- Greater Mana Potion
  [13443] = true, -- Superior Mana Potion
  [13444] = true, -- Major Mana Potion
}
local CLASSES_WITHOUT_MANA = { WARRIOR = true, ROGUE = true }

-- data/mana_consumables.lua is generated from game data and covers every
-- mana-only consumable. The short list above is the fallback when it is empty.
local function isManaOnly(itemID)
  local generated = MakeSpace.Data and MakeSpace.Data.ManaOnlyConsumables
  return MANA_POTIONS[itemID] or (generated and generated[itemID]) or false
end

-- Drinks work through an aura, so the generated list misses them. The scanner
-- reads the tooltip instead and says when an item restores mana and nothing else.
local function evaluateManaConsumable(item, state)
  if not (isManaOnly(item.id) or item.restoresManaOnly == true) then return nil end
  if wantedByQuest(item, state) then return nil end
  if not CLASSES_WITHOUT_MANA[state.playerClass or ""] then return nil end
  return yellow("no_mana", CLASS_PLURALS[state.playerClass])
end

-- A stat scroll for a stat your class gets nothing from: Intellect for a warrior
-- or a rogue (it only feeds mana and spell crit). The other stats help every class.
local CLASSES_WITHOUT_INTELLECT = { WARRIOR = true, ROGUE = true }
local function evaluateUselessStatScroll(item, state)
  if item.classID ~= CONSUMABLE_CLASS or item.subClassID ~= SCROLL_SUBCLASS then return nil end
  if SCROLL_STAT[item.id] ~= "intellect" then return nil end
  if not CLASSES_WITHOUT_INTELLECT[state.playerClass or ""] then return nil end
  if wantedByQuest(item, state) then return nil end
  -- An Enchanter may still want it: some scrolls are reagents for Enchanting.
  local uses = MakeSpace.Data.ReagentProfessions and MakeSpace.Data.ReagentProfessions[item.id]
  if uses and hasEnchanting(state) then return nil end
  return yellow("no_use_stat", CLASS_PLURALS[state.playerClass], "Intellect")
end

-- The untranslated scrolls a Mage deciphers. They drop all over the world and sell on the
-- auction house, so each is a hint with the price beside it. Nothing in an item's fields
-- marks them but the name: "Scroll:" and a scrambled name in capitals, so a scroll added
-- in a later patch is caught without a list to keep up to date. A client in another
-- language that names them differently gets no hint, which is the quiet way to be wrong.
local SCROLL_SUBCLASS_ID = 4
local function looksLikeMageScroll(item)
  return item.classID == 0 and item.subClassID == SCROLL_SUBCLASS_ID
    and type(item.name) == "string" and item.name:match("^Scroll: [A-Z][A-Z' %-]*$") ~= nil
end

local function evaluateMageScroll(item, state)
  if not looksLikeMageScroll(item) then return nil end
  if wantedByQuest(item, state) then return nil end
  return yellow("mage_scroll", state.playerClass == "MAGE")
end

-- The tiers of the healing and mana potions and of the bandages
-- (data/consumable_tiers.lua), looked up by item ID.
local tierIndex, tierIndexFor
local function tierLookup()
  local data = MakeSpace.Data and MakeSpace.Data.ConsumableTiers
  if tierIndexFor ~= data or not tierIndex then
    tierIndexFor = data
    tierIndex = { potions = {}, bandages = {} }
    if data then
      for line, tiers in pairs(data.potions or {}) do
        for index, tier in ipairs(tiers) do
          for _, id in ipairs(tier.ids) do tierIndex.potions[id] = { line = line, index = index } end
        end
      end
      for index, bandage in ipairs(data.bandages or {}) do tierIndex.bandages[bandage.id] = index end
    end
  end
  return tierIndex, data
end

-- The best potion of the same kind you can use, when it is a step up from this
-- one: "Major Healing Potion (level 45)". Nothing for a potion the data does
-- not list, so an unknown potion never gets a guess.
-- The second answer is true when the potion is listed and none of its line is a step up:
-- it is the best you can use, so there is nothing to say about it. The third is how many
-- usable tiers there are above this one, plus one: 1 for the best, 2 for the one below it.
local function betterPotion(item, state)
  local lookup, data = tierLookup()
  local here = lookup.potions[item.id]
  if not here then return nil, false end
  if here.line == "mana" and CLASSES_WITHOUT_MANA[state.playerClass or ""] then return nil, false end
  local tiers = data.potions[here.line]
  local best, rank = nil, 1
  for index = #tiers, here.index + 1, -1 do
    if (state.level or 0) >= tiers[index].level then
      best = best or (tiers[index].name .. " (level " .. tiers[index].level .. ")")
      rank = rank + 1
    end
  end
  return best, best == nil, rank
end

-- The best bandage you have learned to make, when it beats this one. The scanner
-- says which that is (state.bestBandageID); no First Aid, no suggestion.
local function betterBandage(item, state)
  local lookup, data = tierLookup()
  local here = lookup.bandages[item.id]
  local best = state.bestBandageID and lookup.bandages[state.bestBandageID]
  if here and best and best > here then return data.bandages[best].name end
  return nil
end

--- Which "kind" a food or scroll belongs to, for comparing like with like: food,
-- drink, or the scroll's stat. nil for anything else.
function MakeSpace.Verdict.ConsumableKind(item)
  if item.classID ~= CONSUMABLE_CLASS then return nil end
  if item.subClassID == FOOD_SUBCLASS then return item.restoresManaOnly and "drink" or "food" end
  if item.subClassID == SCROLL_SUBCLASS then return SCROLL_STAT[item.id] end
  return nil
end

--- The level a food or scroll is judged by: its required level, or for a scroll
-- with none, its item level. nil when it has neither.
function MakeSpace.Verdict.ConsumableLevel(item)
  local level = item.reqLevel
  if (not level or level <= 0) and item.subClassID == SCROLL_SUBCLASS then level = item.itemLevel end
  if not level or level <= 0 then return nil end
  return level
end

--- Mark each food and scroll that is spare because of what else you carry: a
-- different one of its kind that you can already use and that is better, for a
-- higher level or, at the same level, a stack worth more (stacks of one item are
-- added up). Sets item.betterInBags on every food and scroll in the list.
-- @param items table  the items you carry, as the scanner builds them
-- @param playerLevel number
function MakeSpace.Verdict.MarkBetterInBags(items, playerLevel)
  local byKind = {}
  for _, item in ipairs(items) do
    local kind = MakeSpace.Verdict.ConsumableKind(item)
    local level = kind and MakeSpace.Verdict.ConsumableLevel(item)
    if level then
      local group = byKind[kind] or {}
      byKind[kind] = group
      local entry = group[item.id]
      if not entry then
        entry = { id = item.id, level = level, value = 0 }
        group[item.id] = entry
      end
      entry.value = entry.value + (item.sellPrice or 0) * (item.count or 1)
    end
  end
  for _, item in ipairs(items) do
    local kind = MakeSpace.Verdict.ConsumableKind(item)
    local mine = kind and byKind[kind] and byKind[kind][item.id]
    if mine then
      item.betterInBags = false
      for id, other in pairs(byKind[kind]) do
        if id ~= item.id and other.level <= (playerLevel or 1) then
          local better = other.level > mine.level
              or (other.level == mine.level
                  and (other.value > mine.value or (other.value == mine.value and other.id < mine.id)))
          if better then item.betterInBags = true break end
        end
      end
    end
  end
end

local function evaluateOutleveledConsumable(item, state)
  if item.classID ~= CONSUMABLE_CLASS or not OUTLEVELED_SUBCLASSES[item.subClassID] then return nil end
  -- A quest you have not taken (a war effort turn-in for wool bandages) does not
  -- hold it: these are soft hints, and the item may be worth more as a keepsake.
  if wantedByQuest(item, state) then return nil end
  -- An effect with its own level limit ("cannot be used above level 20", "cures
  -- diseases up to level 25") says when it stops working: the item's level
  -- tells nothing.
  if item.levelLimited == true then return nil end
  -- Elixirs and flasks are judged by level only when they give stats, health or
  -- mana. Water breathing, speed and the like work at any level. Unknown (the
  -- tooltip was not read) is left alone.
  if (item.subClassID == ELIXIR_SUBCLASS or item.subClassID == FLASK_SUBCLASS)
      and item.givesStats ~= true then return nil end
  if item.subClassID == SCROLL_SUBCLASS then
    if not STAT_SCROLLS[item.id] then return nil end
    -- An Enchanter may still want it: some scrolls are reagents for Enchanting.
    local uses = MakeSpace.Data.ReagentProfessions and MakeSpace.Data.ReagentProfessions[item.id]
    if uses and hasEnchanting(state) then return nil end
  end
  -- A bandage is judged by what it heals against your health, when both are known.
  if item.subClassID == BANDAGE_SUBCLASS and item.healAmount and state.maxHealth
      and state.maxHealth > 0 then
    local share = item.healAmount / state.maxHealth
    if share >= WEAK_BANDAGE_FRACTION then return nil end
    return yellow("weak_bandage", math.floor(share * 100 + 0.5), betterBandage(item, state))
  end
  -- Utility potions (swimming speed, water walking, free action) stay useful
  -- at any level. Only a potion known to restore health or mana can be outleveled.
  if item.subClassID == POTION_SUBCLASS and item.restoresHealthOrMana ~= true then return nil end
  -- Food that gives a buff (Well Fed) or whose tooltip we could not read as plain
  -- healing is not flagged: its effect can still beat what you carry.
  if item.subClassID == FOOD_SUBCLASS
      and (item.restoresHealthOrMana ~= true or item.givesBuff == true) then return nil end
  -- Some scrolls have no required level; their item level stands in.
  local reqLevel = MakeSpace.Verdict.ConsumableLevel(item)
  if not reqLevel then return nil end
  local cutoff = outleveledCutoff(state.level or 1)
  if MakeSpace.Verdict.ConsumableKind(item) and not item.betterInBags then
    cutoff = math.min(cutoff, (state.level or 1) - NO_BETTER_GAP)
  end
  if reqLevel > cutoff then return nil end
  local better, isBest, rank
  if item.subClassID == POTION_SUBCLASS then better, isBest, rank = betterPotion(item, state) end
  -- The best potion of its kind you can use is worth keeping, however low its level. So is
  -- the one below it: no dot, only a line that says which is the best (the 7th answer).
  if isBest then return nil end
  if rank == 2 then return nil, nil, nil, nil, nil, nil, MakeSpace.Notes.BestForYou(better) end
  return yellow("low_level_consumable", CONSUMABLE_NOUNS[item.subClassID], reqLevel, state.level or 1, better)
end

local COMMON_QUALITY = 1
local ARMOR_CLASS_ID = 4

-- Armor and shield types by class. A number is the player level at which the
-- class learns to wear that type (warriors and paladins get plate at 40,
-- hunters and shamans get mail at 40); true means from the start; absent
-- means never.
local ARMOR_SUBCLASS_NAMES = {
  [2] = "leather", [3] = "mail", [4] = "plate",
}
local OTHER_SUBCLASS_PHRASES = {
  [6] = "shields", [7] = "librams", [8] = "idols", [9] = "totems",
}
local CAN_USE_SUBCLASSES = {
  WARRIOR = { [1] = true, [2] = true, [3] = true, [4] = 40, [6] = true },
  PALADIN = { [1] = true, [2] = true, [3] = true, [4] = 40, [6] = true, [7] = true },
  HUNTER  = { [1] = true, [2] = true, [3] = 40 },
  ROGUE   = { [1] = true, [2] = true },
  PRIEST  = { [1] = true },
  MAGE    = { [1] = true },
  WARLOCK = { [1] = true },
  SHAMAN  = { [1] = true, [2] = true, [3] = 40, [6] = true, [9] = true },
  DRUID   = { [1] = true, [2] = true, [8] = true },
}

local function unwearableWording(subClassID)
  if ARMOR_SUBCLASS_NAMES[subClassID] then
    return "wear " .. ARMOR_SUBCLASS_NAMES[subClassID]
  end
  if OTHER_SUBCLASS_PHRASES[subClassID] then
    return "use " .. OTHER_SUBCLASS_PHRASES[subClassID]
  end
  return nil
end

-- White armor the player can't wear right now: the class never can, or
-- can't until a later level. Unknown classes (anything not listed above)
-- get no verdict rather than a guess. The reason stays short; the game's own
-- tooltip already shows the sell price for anyone who would rather vendor it.
local function evaluateUnwearableWhite(item, state)
  if item.quality ~= COMMON_QUALITY then return nil end
  if not item.isEquippable or item.classID ~= ARMOR_CLASS_ID then return nil end

  local usable = CAN_USE_SUBCLASSES[state.playerClass]
  if not usable or not item.subClassID then return nil end

  local wording = unwearableWording(item.subClassID)
  if not wording then return nil end

  local rule = usable[item.subClassID]
  if rule == true then return nil end

  if rule ~= nil and (state.level or 1) >= rule then return nil end
  return green("class_cannot", CLASS_PLURALS[state.playerClass], wording, rule)
end

-- Weapons and ammo of a type your class can never learn. Read from the game's
-- skill data (data/weapon_skills.lua), so a class a type is missing from truly
-- cannot use it. White only: greens and better can sell well, and the auction
-- check holds a pricey one back.
local WEAPON_CLASS_ID = 2
local AMMO_CLASS_ID = 6
local WEAPON_WORDING = {
  [0] = "axes", [1] = "two-handed axes", [2] = "bows", [3] = "guns", [4] = "maces",
  [5] = "two-handed maces", [6] = "polearms", [7] = "swords", [8] = "two-handed swords",
  [10] = "staves", [13] = "fist weapons", [15] = "daggers", [16] = "thrown weapons",
  [18] = "crossbows", [19] = "wands",
}
local AMMO_WORDING = { [2] = "arrows", [3] = "bullets" }

local function classCannotUse(classes, state)
  local plural = CLASS_PLURALS[state.playerClass]
  if not (classes and plural) then return nil end
  if classes[state.playerClass] then return nil end
  return plural
end

-- A green when the class can never use this kind of weapon or ammo.
local function unusableByClass(wording, classes, state)
  local plural = wording and classCannotUse(classes, state)
  if not plural then return nil end
  return green("class_cannot", plural, "use " .. wording)
end

local function evaluateUnusableWeapon(item, state)
  if item.quality ~= COMMON_QUALITY or item.classID ~= WEAPON_CLASS_ID or item.hasEffect then return nil end
  return unusableByClass(WEAPON_WORDING[item.subClassID],
      MakeSpace.Data.WeaponClasses and MakeSpace.Data.WeaponClasses[item.subClassID], state)
end

local function evaluateUnusableAmmo(item, state)
  if item.quality ~= COMMON_QUALITY or item.classID ~= AMMO_CLASS_ID then return nil end
  return unusableByClass(AMMO_WORDING[item.subClassID],
      MakeSpace.Data.AmmoClasses and MakeSpace.Data.AmmoClasses[item.subClassID], state)
end

-- White gear you have already out-geared: armor that what you wear matches or beats in
-- armor value, or a weapon that hits for less than the one in the same hand. An empty
-- slot, or gear the game has not loaded (equippedInSlots nil), means no verdict.
local MISC_ARMOR_SUBCLASS_ID = 0 -- rings, necks, trinkets and the like: no armor value

-- Classes that can wear a weapon in each hand, so an empty off hand may still be filled.
local DUAL_WIELD_CLASSES = { WARRIOR = true, ROGUE = true, HUNTER = true, SHAMAN = true }
local DAGGER_SUBCLASS_ID = 15
-- A slow weapon can hit harder than a fast one with more damage per second, and the
-- abilities that strike once care about that. So what you wear must have this many times
-- the damage per second before a white weapon is called worse: a plain margin, not a
-- damage calculation.
local WEAPON_DPS_MARGIN = 1.5
local TWO_HAND_SLOT = "INVTYPE_2HWEAPON"
-- Bows, guns, crossbows, wands and thrown weapons: a class uses one kind, so a worse one
-- of another kind is not a spare.
local RANGED_SLOTS = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }

-- Is this white piece of armor no better than what you wear? Armor is all a white has,
-- so what you wear must have at least as much in every slot it fits, whatever its quality
-- (a gray with more armor still beats it). An amount the game did not give is no answer.
local function armorNoBetterThanWorn(item, equipped)
  if not item.armor then return false end
  for i = 1, #equipped do
    if not equipped[i].armor or equipped[i].armor < item.armor then return false end
  end
  return true
end

-- Is the off hand no use for this one-hander? It is when you wear a shield or a held
-- item there, or a weapon with the margin more damage per second. Empty it is still a spot to fill
-- for a class that can dual wield.
local function offHandIsNoUse(item, state)
  local off = item.offHand
  if not off then return false end
  -- A weapon whose damage could not be read is no answer, not "a shield".
  if off.isWeapon or off.dps then return off.dps ~= nil and off.dps >= item.dps * WEAPON_DPS_MARGIN end
  if off.quality == 0 and off.itemLevel == 0 then return not DUAL_WIELD_CLASSES[state.playerClass] end
  return true
end

-- Is this white weapon worse than the one in the same hand? Compared by damage per
-- second with a margin, one-handers with one-handers and two-handers with two-handers.
-- A rogue keeps daggers whatever they hit for, since the class's abilities need one.
local function weaponWorseThanWorn(item, state)
  if not item.dps or RANGED_SLOTS[item.equipSlot] then return false end
  if state.playerClass == "ROGUE" and item.subClassID == DAGGER_SUBCLASS_ID then return false end
  local worn = item.equippedInSlots and item.equippedInSlots[1]
  if not (worn and worn.dps and worn.equipSlot) then return false end
  if (worn.equipSlot == TWO_HAND_SLOT) ~= (item.equipSlot == TWO_HAND_SLOT) then return false end
  if worn.dps < item.dps * WEAPON_DPS_MARGIN then return false end
  if item.equipSlot == "INVTYPE_WEAPON" then return offHandIsNoUse(item, state) end
  return true
end

local function evaluateOutgearedWhite(item, state)
  if item.quality ~= COMMON_QUALITY then return nil end
  if not item.isEquippable or item.hasEffect then return nil end
  if item.classID ~= ARMOR_CLASS_ID and item.classID ~= WEAPON_CLASS_ID then return nil end
  -- "A white has no stats, only armor" holds for cloth to plate and shields. A
  -- white ring, neck or trinket is there for what it does, so it is not compared.
  if item.classID == ARMOR_CLASS_ID and item.subClassID == MISC_ARMOR_SUBCLASS_ID then return nil end

  local equipped = item.equippedInSlots
  if not equipped or #equipped == 0 then return nil end

  -- Gear you cannot wear yet is something to grow into, not something you have
  -- outgrown.
  if item.reqLevel and state and state.level and item.reqLevel > state.level then
    return nil
  end

  if item.classID == WEAPON_CLASS_ID then
    if weaponWorseThanWorn(item, state) then return green("worse_than_equipped") end
    return nil
  end

  if armorNoBetterThanWorn(item, equipped) then return green("worse_than_equipped") end

  -- Without the numbers: any green or better in the same slot beats a white, whatever
  -- the item levels.
  for i = 1, #equipped do
    if equipped[i].quality < UNCOMMON_QUALITY then return nil end
  end

  return green("worse_than_equipped")
end

-- Tradeable green gear the auction pays about the vendor price for: selling to a
-- vendor loses nothing. The player's scan is a ceiling per
-- item, so the call is only made when even that is near the vendor price (after the
-- auction's 5% cut). Every check above this rule still runs first, and the upgrade
-- check holds.
local EQUIPMENT_CLASSES = { [2] = true, [4] = true }
--- Everything the sell-at-vendor rule looks at, in one place: the rule and
-- /makespace why both read this, so they cannot disagree.
-- @return table|nil nil for items the rule never considers (not gear);
--   otherwise { passes = boolean, ceiling, limit, notes = { lines } }
local function checkSellAtVendor(item, state)
  if not EQUIPMENT_CLASSES[item.classID] then return nil end
  -- A gadget or proc is worth keeping for what it does, not its stats.
  if item.hasEffect then return nil end
  local money = MakeSpace.Verdict.FormatMoney
  local check = { passes = false, notes = {} }
  local function addNote(text) check.notes[#check.notes + 1] = "sell check: " .. text end

  local ceiling, source = Auction.CeilingFor(item)
  local _, liveNote = Auction.LiveCeiling(item)
  if liveNote then addNote(liveNote) end

  -- Green gear is judged on the scan. With a fresh live price the price is
  -- known, so blue gear can be judged too (epics never are).
  local quality = item.quality
  local considered = quality == UNCOMMON_QUALITY
      or (source == "live" and quality == RARE_QUALITY)
  if not considered then
    addNote("only green gear is considered without a live price (this is quality " .. tostring(quality) .. ")")
    return check
  end
  if item.isBound then
    addNote("soulbound, so it is not sold at auction")
    return check
  end
  if quality >= UNCOMMON_QUALITY and hasEnchanting(state) then
    addNote("you have Enchanting, so this gear may be worth disenchanting")
    return check
  end
  if not item.sellPrice or item.sellPrice <= 0 then
    addNote("no vendor price")
    return check
  end

  if source ~= "live" and Auction.PricesMissing() then
    -- Gear this rule would have judged, but for the missing prices.
    check.waitingForPrices = true
    addNote(Auction.MISSING_PRICES_REASON .. ", so no verdict")
    return check
  end
  local floorOnly = false
  if not ceiling and source == "unknown" then
    -- No price for this version and too few versions to stand in for it: Auctionator's
    -- price is still a floor (it may be another version's), and a floor far over the vendor
    -- price is enough for "consider auctioning", never for a green.
    local floor = Auction.LiveFloor(item)
    if floor and floor > Auction.SellLimit(item, "versions", state) then
      ceiling, source, floorOnly = floor, "versions", true
    end
  end
  if not ceiling then
    if source == "unknown" then
      addNote("this version has no auction price in your scan (version "
          .. tostring(item.versionKey) .. "), so no verdict")
    elseif source == "suspect" then
      addNote("the lowest price in your scan is far under the vendor price (" .. money(item.sellPrice)
          .. "), so it may be a lowball, no verdict")
    else
      addNote("no auction price in your scan (vendor " .. money(item.sellPrice) .. ")")
    end
    return check
  end
  local limit = Auction.SellLimit(item, source, state)
  local within = ceiling <= limit
  check.ceiling, check.limit, check.source = ceiling, limit, source
  -- Both "consider auctioning" and a green go by this version's own price.
  check.worthAuction = not within
  local exactWithin = within
  addNote("vendor " .. money(item.sellPrice) .. ", auction ceiling " .. money(ceiling)
      .. (source == "live" and " (live price from Auctionator)"
          or source == "version" and " (this version, " .. tostring(item.versionKey) .. ")"
          or source == "lone" and " (one listing in your scan)"
          or source == "versions" and floorOnly
              and " (this version has no price in your scan; Auctionator's price is taken as a floor)"
          or source == "versions" and " (this version has no price in your scan, so the dearest listed version)"
          or " (whole item, from your own scan)")
      .. ", limit " .. money(limit)
      .. (exactWithin and " (within)" or " (auction pays too much)"))

  if source == "lone" and within then
    addNote("the scan saw one listing of it, which is too little to call it safe, so no verdict")
    return check
  end
  if not item.equippedInSlots then
    addNote("worn gear in this slot could not be read, so no verdict")
    return check
  end
  if couldBeUpgrade(item) then
    local worn = {}
    for i = 1, #item.equippedInSlots do
      worn[#worn + 1] = "quality " .. item.equippedInSlots[i].quality .. " ilvl " .. item.equippedInSlots[i].itemLevel
    end
    addNote("could be an upgrade (this: quality " .. tostring(item.quality)
        .. " ilvl " .. tostring(item.itemLevel) .. "; worn: " .. table.concat(worn, ", ") .. ")")
    return check
  end
  -- Everything that could keep the call open has been weighed: the price is
  -- the only thing left, so a price clearly above the limit is a finding too.
  check.settled = true
  check.passes = within
  return check
end

local function evaluateSellAtVendor(item, state)
  local check = checkSellAtVendor(item, state)
  if check and check.settled and check.worthAuction and Auction.IsTradeable(item) then
    if check.source ~= "versions" then
      return yellow("auction_it", Auction.PriceNote(item, check.ceiling, check.source),
          check.source == "live" or Auction.AddonShowsPrice(item))
    end
    -- A price borrowed from another version only keeps a green away: quoting it as this
    -- item's price would be wrong by as much as the versions differ. What Auctionator
    -- shows may be another version's, so it is a floor, and it may be quoted as "from".
    local floor = Auction.LiveFloor(item)
    if floor and floor > check.limit then
      return yellow("auction_it", Auction.PriceNote(item, floor, "floor"), true)
    end
  end
  if check and check.waitingForPrices then return nil, nil, nil, nil, nil, true end
  if not (check and check.passes) then return nil end
  local money = MakeSpace.Verdict.FormatMoney
  return green("vendor_beats_auction", money(item.sellPrice), money(check.ceiling),
      check.source == "live" or check.source == "scan")
end

--- The facts behind the sell-at-vendor rule for one item, as short lines for
-- /makespace why. Empty for non-gear.
function MakeSpace.Verdict.SellAtVendorFacts(item, state)
  local check = checkSellAtVendor(item, state)
  return check and check.notes or {}
end

-- The only protections a hint may override when it turns into "worth very little":
-- recipe_reagent (a reagent for a profession you do not use) and, for recipes,
-- essential_item. A rule with worthlessIsGreen may name its own set in worthlessOverrides.
local WORTHLESS_OVERRIDES = { recipe_reagent = true }
local WORTHLESS_RECIPE_OVERRIDES = { recipe_reagent = true, essential_item = true }

--- The rules, in the order they speak; the first with a verdict wins. A rule only
-- proposes: Safety can drop a green, and `overrides` names the protections a green
-- may lift, each one a decision (quest rules lift "quest_item"; reagent rules decide
-- by profession or class themselves). Flags:
--   scope               "consumable" (only consumables), "any" (everything); default: all but consumables
--   steadyPricesOnly    the price line trusts a live price only once it has held steady
--   checksAuction       a green is held back when the auction pays clearly more
--   showsAuctionPrice   a yellow gets the price line, and may become "worth very little"
--   cheapIsGreen        a yellow on a listed stack that costs next to nothing to buy
--                       again loses its hint, and becomes green ("Cheap to rebuy") when
--                       it also sells to a vendor, can be traded and is not protected
--   worthlessIsGreen    a yellow whose stack is worth next to nothing becomes green
--   worthlessOnlyForAuctionHints  ...but only a hint that says "this may sell"
--   worthlessOverrides  protections that green may lift (default WORTHLESS_OVERRIDES)
--   overrides           protections a green of this rule may lift
local CONSUMABLE_CLASS_ID = 0

--- Is this item judged by the consumable rules? Quest-provided notes and crates are not.
local function isConsumable(item)
  return item.classID == CONSUMABLE_CLASS_ID and not item.questProvided
end

local function ruleApplies(rule, consumable)
  if rule.scope == "any" then return true end
  return (rule.scope == "consumable") == consumable
end

-- An item that only matters in the dungeon it drops in (data/dungeon_items.lua) and
-- drops again next run: green out in the world. Inside any instance, or when the game did
-- not say where you are, it says nothing. Not "outside its own dungeon": that would
-- need the dungeon's instance ID to be right, and a wrong ID is a wrong green.
local function evaluateDungeonItem(item, state)
  local entry = MakeSpace.Data and MakeSpace.Data.DungeonItems and MakeSpace.Data.DungeonItems[item.id]
  if not entry or state.instanceType ~= "none" then return nil end
  return green("dungeon_item", entry.where)
end

local RULES = {
  { name = "unwearable_white",   evaluate = evaluateUnwearableWhite, checksAuction = true },
  { name = "unusable_weapon",    evaluate = evaluateUnusableWeapon, checksAuction = true },
  -- Ammo is protected as a class (hunters need it); this rule only speaks for
  -- classes that can never use it, so it may lift that one protection.
  { name = "unusable_ammo",      evaluate = evaluateUnusableAmmo, checksAuction = true,
    overrides = { essential_item = true } },
  { name = "level_gap",          evaluate = evaluateLevelGap },
  { name = "outgeared_white",    evaluate = evaluateOutgearedWhite, checksAuction = true },
  -- A quest lists it, but it is the dungeon's own: the quest protections are lifted.
  { name = "dungeon_item",       evaluate = evaluateDungeonItem,
    overrides = { quest_item = true, open_quest_item = true } },
  { name = "quest_starter_done", evaluate = evaluateCompletedQuestStarter, checksAuction = true,
    overrides = { quest_item = true } },
  { name = "quest_objective_done", evaluate = evaluateQuestObjective, checksAuction = true,
    overrides = { quest_item = true } },
  -- The quest class protects an item until its quests are done; an open quest that
  -- asks for it is still held back by open_quest_item.
  { name = "read_only",          evaluate = evaluateReadOnly,
    overrides = { essential_item = true, quest_item = true } },
  { name = "item_hint",          evaluate = evaluateItemHint, scope = "any" },
  { name = "trivial_quest_item", evaluate = evaluateTrivialQuestItem },
  { name = "distant_quest_item", evaluate = evaluateDistantQuestItem },
  { name = "other_faction_quest", evaluate = evaluateOtherFactionQuestItem, showsAuctionPrice = true,
    worthlessIsGreen = true, worthlessOverrides = { quest_item = true, recipe_reagent = true } },
  { name = "vendor_reagent",     evaluate = evaluateVendorReagent, checksAuction = true,
    overrides = { vendor_reagent = true, recipe_reagent = true } },
  { name = "class_reagent",      evaluate = evaluateClassReagent, checksAuction = true,
    overrides = { spell_reagent = true, recipe_reagent = true } },
  { name = "openable",           evaluate = evaluateOpenable, scope = "any" },
  -- Consumables (food, drink, potions, bandages, scrolls) are used up in play, so
  -- "you don't need this" is never safe to say: only these rules speak for them,
  -- and only as yellow. They sell well, so the price line comes with the hint;
  -- the first two trust a live Auctionator price only once it has held steady.
  { name = "mana_consumable",    evaluate = evaluateManaConsumable, scope = "consumable",
    showsAuctionPrice = true, steadyPricesOnly = true },
  { name = "useless_stat_scroll", evaluate = evaluateUselessStatScroll, scope = "consumable",
    showsAuctionPrice = true, steadyPricesOnly = true },
  { name = "mage_scroll",        evaluate = evaluateMageScroll, scope = "consumable",
    showsAuctionPrice = true, steadyPricesOnly = true },
  { name = "outleveled_consumable", evaluate = evaluateOutleveledConsumable, scope = "consumable",
    showsAuctionPrice = true },
  { name = "recipe",             evaluate = evaluateRecipe, showsAuctionPrice = true,
    worthlessIsGreen = true, worthlessOnlyForAuctionHints = true,
    worthlessOverrides = WORTHLESS_RECIPE_OVERRIDES,
    -- Recipes are protected as a class; only a bound one you already know is lifted.
    overrides = { essential_item = true } },
  { name = "distant_reagent",    evaluate = evaluateDistantReagent, cheapIsGreen = true },
  { name = "outleveled_reagent", evaluate = evaluateOutleveledReagent, showsAuctionPrice = true,
    worthlessIsGreen = true },
  { name = "other_profession_reagent", evaluate = evaluateOtherProfessionReagent, showsAuctionPrice = true,
    worthlessIsGreen = true },
  { name = "poor_quality",      evaluate = evaluatePoorQuality },
  { name = "no_recipe_use",      evaluate = evaluateNoRecipeUse, checksAuction = true },
  { name = "sell_at_vendor",     evaluate = evaluateSellAtVendor },
}

-- Is this stack worth next to nothing, on a price we know? An item nobody lists may
-- be rare, so no price means no.
local function costsNextToNothing(item, state)
  local value = Auction.SlotValueIfKnown(item, state)
  return value ~= nil and value <= worthLittleCopper(state)
end

-- Cheap enough to call safe: also on a vendor price and buyable again. An untradeable
-- item cannot be bought, and no vendor price usually means a special item.
local function cheapToRebuy(item, state)
  return (item.sellPrice or 0) > 0 and Auction.IsTradeable(item) and costsNextToNothing(item, state)
end

-- An item no vendor buys and the auction pays next to nothing for: not worth listing, so
-- the auction check has nothing to hold a green back for. With a vendor price the
-- auction check stays, since selling beats deleting.
local function auctionPaysNothingWorthListing(item, state)
  return (item.sellPrice or 0) == 0 and costsNextToNothing(item, state)
end

-- The "Green for stacks worth very little" setting. Off, a stack worth next to
-- nothing gets no green: its yellow hint stays, or it stays silent. An unset state
-- counts as on. The setting can only take a green away, never give one.
local function greensForCheapStacks(state)
  return state.cheapIsSafe ~= false
end

--- Run one rule and apply the safety check to a green.
-- @return table  { verdict, reason, detail, tag, heading, blockedBy, auctionNote,
--   auctionNoteLive, worthLittle }. worthLittle: a green that only says the stack
--   is worth next to nothing. auctionNoteLive: a price addon shows a price for the item
--   itself, so the note would only repeat it.
local function runRule(rule, item, state)
  local verdict, reason, detail, tag, heading, waiting, infoNote = rule.evaluate(item, state)
  local answer = { verdict = verdict, reason = reason, detail = detail, tag = tag, heading = heading,
                   waitingForPrices = waiting, infoNote = infoNote }
  -- A quest in your log wants this item now: "needed later" would contradict the quest row.
  if verdict == "yellow" and item.onOpenQuest and type(heading) == "table"
      and heading.title == MakeSpace.Notes.NEEDED_LATER_TITLE then
    return {}
  end
  if verdict == "yellow" and rule.cheapIsGreen and costsNextToNothing(item, state) then
    -- No reason to keep a stack that costs next to nothing to buy again, so no hint.
    -- Green only when it is also safe to say so (and the player has not turned
    -- these greens off); otherwise the item stays silent.
    if greensForCheapStacks(state) and cheapToRebuy(item, state)
        and not MakeSpace.Safety.Blocker(item, rule.worthlessOverrides or WORTHLESS_OVERRIDES) then
      local what = type(heading) == "table" and heading.detail or nil
      return { verdict = "green", reason = greenNote("cheap_to_rebuy", what or reason), worthLittle = true }
    end
    return {}
  end
  if verdict == "yellow" and rule.showsAuctionPrice then
    local priceLine = rule.steadyPricesOnly and Auction.SteadyPriceLine or Auction.PriceLine
    local note, notWorth, noteIsLive = priceLine(item, state)
    answer.auctionNote = note
    answer.auctionNoteLive = note ~= nil and (noteIsLive or Auction.AddonShowsPrice(item)) or nil
    -- The auction pays too little to suggest it. When the whole stack is also
    -- worth next to nothing, it is safe to just vendor it.
    local hinted = type(heading) == "table" and heading.hintsAuction == true
    if notWorth and rule.worthlessIsGreen and greensForCheapStacks(state)
        and (hinted or not rule.worthlessOnlyForAuctionHints) then
      if costsNextToNothing(item, state)
          and not MakeSpace.Safety.Blocker(item, rule.worthlessOverrides or WORTHLESS_OVERRIDES) then
        local ceiling, source = Auction.CeilingFor(item)
        -- Say what the hint was ("Outleveled reagent, worth very little"), so the
        -- green is not left with only its price.
        local title = type(heading) == "table" and heading.title or heading
        return { verdict = "green",
                 reason = greenNote("worth_little", type(title) == "string" and title or nil),
                 auctionNote = note or (ceiling and Auction.PriceNote(item, ceiling, source)) or nil,
                 worthLittle = true }
      end
    end
  elseif verdict == "green" then
    answer.blockedBy = MakeSpace.Safety.Blocker(item, rule.overrides)
    if not answer.blockedBy and rule.checksAuction then
      local pricey, note = Auction.Blocker(item, state)
      if pricey == Auction.MISSING_PRICES_REASON then answer.waitingForPrices = true end
      if pricey and not auctionPaysNothingWorthListing(item, state) then
        answer.blockedBy, answer.auctionNote = pricey, note
        answer.auctionNoteLive = Auction.AddonShowsPrice(item) or nil
      end
    end
  end
  return answer
end

-- The decision for one item, by name: verdict, reason, detail, tag, rule (what
-- decided it), heading, auctionNote, auctionNoteLive, worthLittle and infoNote (a line for
-- the tooltip when there is no verdict).
-- Your own marks win over every rule: a kept item is silent, a flagged one yellow.
-- Consumables never get a green (used up in play, so "you don't need this" is never
-- safe) and some are vendor reagents (water, milk), so only the consumable rules
-- speak for them (see ruleApplies).
-- auctionNote is a "Vendor 5c, auction about 8s" line: it says why a green was
-- dropped (the auction pays clearly more) or shows a hint's price.
local function decide(item, state)
  -- Your own marks come before every rule. They are "marked", so the bank keeps
  -- them as they are and the tooltip can say whose call it is.
  if item.isKept then return {} end
  if item.isMarkedGreen then
    local _, reason = green("marked")
    return { verdict = "green", reason = reason, rule = "marked" }
  end
  if item.isFlagged then
    local verdict, reason, _, _, heading = yellow("flagged")
    return { verdict = verdict, reason = reason, rule = "marked", heading = heading }
  end
  -- A blocked green is dropped and the next rule gets its turn. A yellow is
  -- only a hint, so it waits: a later rule's green (already vetted by Safety)
  -- beats it. Otherwise the first yellow stands.
  local hint, auctionNote, auctionNoteLive, waiting, infoNote
  local consumable = isConsumable(item)
  for i = 1, #RULES do
    local rule = RULES[i]
    if ruleApplies(rule, consumable) then
      local answer = runRule(rule, item, state)
      if answer.verdict == "green" and not answer.blockedBy then
        answer.rule = rule.name
        return answer
      end
      if answer.waitingForPrices then waiting = true end
      infoNote = infoNote or answer.infoNote
      if answer.auctionNote and not auctionNote then
        auctionNote, auctionNoteLive = answer.auctionNote, answer.auctionNoteLive
      end
      if answer.verdict == "yellow" and not hint then
        hint = { verdict = "yellow", reason = answer.reason, detail = answer.detail, tag = answer.tag,
                 rule = rule.name, heading = answer.heading }
        -- No rule that speaks for a consumable gives a green, so nothing later can
        -- beat its first hint, and a later rule's price line must not join it.
        if consumable then break end
      end
    end
  end
  hint = hint or {}
  -- A line with no dot, for an item that says something without being flagged.
  if not hint.verdict then hint.infoNote = infoNote end
  hint.auctionNote, hint.auctionNoteLive = auctionNote, auctionNoteLive
  hint.waitingForPrices = waiting
  return hint
end

--- Evaluate a single item and return the decision as positional values.
-- Callers other than the tests should use Judge: these are easy to misorder.
-- @return verdict, reason, detail, tag, rule, heading, auctionNote, worthLittle, auctionNoteLive
function MakeSpace.Verdict.Evaluate(item, state)
  local r = decide(item, state)
  return r.verdict, r.reason, r.detail, r.tag, r.rule, r.heading, r.auctionNote, r.worthLittle, r.auctionNoteLive
end

MakeSpace.Verdict.WORTH_LITTLE_REASON = MakeSpace.Notes.WORTH_LITTLE_REASON

--- Evaluate an item and return the answer by name, which is what callers other
-- than the tests should use.
-- @return table { verdict, reason, detail, tag, rule, heading, auctionNote, auctionNoteLive, sellable, worthLittle }
--   verdict is "green", "yellow" or nil; rule names the rule that decided
function MakeSpace.Verdict.Judge(item, state)
  local result = decide(item, state)
  -- A green you set yourself says "Safe to delete", never "Safe to vendor".
  result.sellable = result.rule ~= "marked" and MakeSpace.Verdict.Sellable(item, result.verdict)
  return result
end

--- Every rule that had something to say about an item, including greens that
-- Safety dropped. For /makespace why and for tests.
-- @return table list of { rule, verdict, reason, blockedBy }
function MakeSpace.Verdict.Trace(item, state)
  local trace = {}
  local consumable = isConsumable(item)
  for i = 1, #RULES do
    if ruleApplies(RULES[i], consumable) then
      local answer = runRule(RULES[i], item, state)
      if answer.verdict then
        trace[#trace + 1] = { rule = RULES[i].name, verdict = answer.verdict,
                              reason = answer.reason, blockedBy = answer.blockedBy }
      end
    end
  end
  return trace
end
