-- MakeSpace: the player's own auction scan.
--
-- Reads the whole auction house the game hands over (C_AuctionHouse.ReplicateItems)
-- and turns it into the same tables the shipped snapshot holds: a ceiling per item,
-- a ceiling per version of random-suffix gear, and the items that sell for more than
-- the cap. It follows tools/build_auction_prices.py step by step (same outlier trim,
-- same percentile, same minimum number of listings), so a scan and the snapshot read
-- a market the same way; tests/scan_spec.lua holds figures computed with that script.
--
-- The scan sees one auction house, not the several the snapshot is built from, so
-- the rule "at least two houses must agree" has no counterpart here: ten listings
-- in the house you are standing at are the evidence.
--
-- Nothing here changes a verdict. A scan is only stored (account-wide, per market and
-- house); wiring it into the price rules is a separate step.
--
-- Two parts:
--   NewAccumulator   pure: listings in, tables out
--   NewRun           the scan itself, read a few rows a frame, against a table of
--                    functions (`env`) so tests can stand in for the game
MakeSpace = MakeSpace or {}
MakeSpace.Scan = {}

-- Same figures as tools/build_auction_prices.py (and outlierFactor in src/curves.lua).
local MAX_COPPER = 50000         -- an item over this gets no price, only a mention
local PERCENTILE = 0.25          -- the cheap end: cheap listings sell first
local VARIANT_PERCENTILE = 0.75  -- a version is judged nearer the pricey end
local ORDINARY_TRIM_FACTOR = 3
local COMMODITY_TRIM_FACTOR = 2
local TRIM_MIN_LISTINGS = 3
local MIN_LISTINGS = 10          -- fewer listings and an item says nothing
local MIN_VARIANT_LISTINGS = 8
-- The player's scan also drops listings under a third of the median (see TrimLow).
local LOW_TRIM_FACTOR = 3
-- Gear comes in versions: weapons and armor.
local GEAR_CLASSES = { [2] = true, [4] = true }

MakeSpace.Scan.MAX_COPPER = MAX_COPPER
MakeSpace.Scan.MAX_STORED_SCANS = 8

-- ---------------------------------------------------------------------------
-- The part that decides.

--- Nearest-rank percentile of listings sorted by unit price, counted in units: a
-- listing of 200 counts 200 times.
-- @param sorted table  { {unit price, quantity}, ... } ascending
function MakeSpace.Scan.WeightedPercentile(sorted, fraction)
  local total = 0
  for i = 1, #sorted do total = total + sorted[i][2] end
  local target = math.max(1, math.ceil(fraction * total))
  local seen = 0
  for i = 1, #sorted do
    seen = seen + sorted[i][2]
    if seen >= target then return sorted[i][1] end
  end
  return sorted[#sorted][1]
end

--- Drop the hopeful listings: those above `factor` times the median (counted in
-- units), so one overpriced listing never moves a price. The cheap end is never
-- touched. With fewer than TRIM_MIN_LISTINGS there is no median worth trusting.
-- @return table kept, number dropped
function MakeSpace.Scan.TrimOutliers(sorted, factor)
  if #sorted < TRIM_MIN_LISTINGS then return sorted, 0 end
  local limit = MakeSpace.Scan.WeightedPercentile(sorted, 0.5) * factor
  local kept = {}
  for i = 1, #sorted do
    if sorted[i][1] <= limit then kept[#kept + 1] = sorted[i] end
  end
  return kept, #sorted - #kept
end

--- Drop the dumped listings: those under the median divided by `factor`. A lone seller
-- clearing a stack at a fraction of the market would otherwise set the cheap end of the
-- price, and a price that looks too low is what lets a wrong green stand. Used on the
-- player's own scan only; the snapshot builder keeps the cheap end as it is.
-- @return table kept, number dropped
function MakeSpace.Scan.TrimLow(sorted, factor)
  if #sorted < TRIM_MIN_LISTINGS then return sorted, 0 end
  -- The median of the listings, not of the units: the dump is a big stack, and counted
  -- in units it would be the median itself.
  local limit = sorted[math.ceil(#sorted / 2)][1] / factor
  local kept = {}
  for i = 1, #sorted do
    if sorted[i][1] >= limit then kept[#kept + 1] = sorted[i] end
  end
  return kept, #sorted - #kept
end

local function byPrice(a, b)
  if a[1] ~= b[1] then return a[1] < b[1] end
  return a[2] < b[2]
end

-- Flat { unit, quantity, unit, quantity, ... } into sorted pairs.
local function sortedPairs(flat)
  local pairsList = {}
  for i = 1, #flat, 2 do pairsList[#pairsList + 1] = { flat[i], flat[i + 1] } end
  table.sort(pairsList, byPrice)
  return pairsList
end

--- Collects listings and works out the tables.
-- @param opts table  maxCopper, isStackable(itemID) -> boolean, lowTrimFactor (see TrimLow;
--   none by default)
function MakeSpace.Scan.NewAccumulator(opts)
  opts = opts or {}
  local maxCopper = opts.maxCopper or MAX_COPPER
  local isStackable = opts.isStackable
  local items, stacked, versions, unlinked = {}, {}, {}, {}
  local stats = { listings = 0, noBuyout = 0, bad = 0, trimmed = 0, trimmedLow = 0, noLink = 0, items = 0 }
  local acc = { stats = stats }

  local function append(list, unit, quantity)
    local n = #list
    list[n + 1], list[n + 2] = unit, quantity
  end

  --- One listing. The buyout is for the whole stack; a listing with none (bid
  -- only) is not a price anyone can pay now and is not counted.
  function acc:Add(itemID, count, buyout, versionKey)
    if type(itemID) ~= "number" or type(count) ~= "number" or count < 1
        or type(buyout) ~= "number" then
      stats.bad = stats.bad + 1
      return
    end
    if buyout <= 0 then
      stats.noBuyout = stats.noBuyout + 1
      return
    end
    local unit = math.floor(buyout / count)
    stats.listings = stats.listings + 1
    local list = items[itemID]
    if not list then list = {}; items[itemID] = list end
    append(list, unit, count)
    if count > 1 then stacked[itemID] = true end
    if versionKey then
      local byKey = versions[itemID]
      if not byKey then byKey = {}; versions[itemID] = byKey end
      local versionList = byKey[versionKey]
      if not versionList then versionList = {}; byKey[versionKey] = versionList end
      append(versionList, unit, count)
    end
  end

  --- A piece of gear whose link never loaded: it counts towards the item's price, and
  -- marks the item as one whose versions are not all known.
  function acc:AddUnlinked(itemID, count, buyout)
    local before = stats.listings
    acc:Add(itemID, count, buyout, nil)
    if stats.listings > before then
      unlinked[itemID] = true
      stats.noLink = stats.noLink + 1
    end
  end

  function acc:Finish()
    local ceiling, aboveCap, variant = {}, {}, {}
    for itemID, flat in pairs(items) do
      if #flat / 2 >= MIN_LISTINGS then
        local stackable = stacked[itemID] or (isStackable and isStackable(itemID)) or false
        local factor = stackable and COMMODITY_TRIM_FACTOR or ORDINARY_TRIM_FACTOR
        -- The dump goes first: counted in units it would also be the median the
        -- hopeful listings are measured against.
        local sorted, droppedLow = sortedPairs(flat), 0
        if opts.lowTrimFactor then
          sorted, droppedLow = MakeSpace.Scan.TrimLow(sorted, opts.lowTrimFactor)
          stats.trimmedLow = stats.trimmedLow + droppedLow
        end
        local kept, dropped = MakeSpace.Scan.TrimOutliers(sorted, factor)
        stats.trimmed = stats.trimmed + dropped
        local price = MakeSpace.Scan.WeightedPercentile(kept, PERCENTILE)
        if price <= maxCopper then
          ceiling[itemID] = price
          stats.items = stats.items + 1
        else
          aboveCap[itemID] = true
        end
      end
    end
    -- An item that has versions always gets an entry, empty if no version had
    -- enough listings: "has an entry, none for my version" means "unknown
    -- version, say nothing", so a rare expensive version never borrows the
    -- cheap item's price. A version over the cap is kept for an item with a price
    -- (it blocks a green) and dropped otherwise (nothing to block).
    for itemID, byKey in pairs(versions) do
      local entry = {}
      for key, flat in pairs(byKey) do
        if #flat / 2 >= MIN_VARIANT_LISTINGS then
          local kept = MakeSpace.Scan.TrimOutliers(sortedPairs(flat), ORDINARY_TRIM_FACTOR)
          local price = MakeSpace.Scan.WeightedPercentile(kept, VARIANT_PERCENTILE)
          if price <= maxCopper or ceiling[itemID] then entry[key] = price end
        end
      end
      if next(entry) or ceiling[itemID] then variant[itemID] = entry end
    end
    -- Gear with listings of unknown version: an empty entry at least, so the version in
    -- a bag is never priced as the item.
    for itemID in pairs(unlinked) do
      if ceiling[itemID] and not variant[itemID] then variant[itemID] = {} end
    end
    return { Ceiling = ceiling, Variant = variant, AboveCap = aboveCap, stats = stats }
  end

  return acc
end

-- ---------------------------------------------------------------------------
-- Which auction house, and where a scan is kept.

--- The house a scan came from. Forever has an Alliance, a Horde and a neutral
-- (Blackwater) house per ruleset, with different prices and cuts, so a scan must
-- not be filed as the player's own unless the auctioneer is.
-- @param auctioneerFaction string|nil  UnitFactionGroup("npc") at the auction house
-- @param auctioneerKnown boolean|nil  the game gave an auctioneer unit at all
-- @return string "Alliance", "Horde", "neutral" or "unknown"
function MakeSpace.Scan.HouseOf(auctioneerFaction, auctioneerKnown)
  if auctioneerFaction == "Alliance" or auctioneerFaction == "Horde" then
    return auctioneerFaction
  end
  if auctioneerFaction == nil and auctioneerKnown == true then return "neutral" end
  return "unknown"
end

--- Is this the player's own faction's house, the only one a scan is offered at?
function MakeSpace.Scan.IsOwnHouse(house, playerFaction)
  return (house == "Alliance" or house == "Horde") and house == playerFaction
end

--- Forever has no realms: a market is a region and a ruleset (GetRealmName has been
-- empty since build 71037, so it cannot tell two markets apart).
function MakeSpace.Scan.MarketOf(region, ruleset)
  return (region or "unknown") .. "." .. (ruleset or "unknown")
end

--- The ruleset from the game rules: "PvE", "PvP", "RP", "RPPvP" or "HC", or "unknown"
-- when the game cannot be asked. Never a guess: a wrong ruleset would file one
-- market's prices under another's.
-- @param isActive function|nil  name of a game rule -> true, false or nil (unknown)
function MakeSpace.Scan.RulesetOf(isActive)
  if type(isActive) ~= "function" then return "unknown" end
  local pvp, rp, hardcore = isActive("PvPRuleset"), isActive("RPRuleset"), isActive("HardcoreRuleset")
  if pvp == nil or rp == nil or hardcore == nil then return "unknown" end
  if hardcore then return "HC" end
  if pvp and rp then return "RPPvP" end
  if pvp then return "PvP" end
  if rp then return "RP" end
  return "PvE"
end

--- The game's rules as a function for RulesetOf, or nil without C_GameRules.
function MakeSpace.Scan.GameRules()
  local rules, enum = C_GameRules, Enum and Enum.GameRule
  if not (rules and rules.IsGameRuleActive and enum) then return nil end
  return function(name)
    local value = enum[name]
    if value == nil then return nil end
    local ok, active = pcall(rules.IsGameRuleActive, value)
    if not ok then return nil end
    return active == true
  end
end

local function storeKey(market, house) return tostring(market) .. "." .. tostring(house) end

--- Keep a result, per market (region and ruleset) and house, in `db` (the account-wide
-- saved variables).
-- Only the newest MAX_STORED_SCANS are kept.
-- @param meta table  time (seconds), date ("YYYY-MM-DD")
function MakeSpace.Scan.Store(db, market, house, result, meta)
  db.scans = db.scans or {}
  db.scans[storeKey(market, house)] = {
    market = market, house = house,
    time = meta and meta.time, date = meta and meta.date,
    Ceiling = result.Ceiling, Variant = result.Variant, AboveCap = result.AboveCap,
    stats = result.stats,
  }
  local count = 0
  for _ in pairs(db.scans) do count = count + 1 end
  while count > MakeSpace.Scan.MAX_STORED_SCANS do
    local oldestKey, oldestTime
    for key, scan in pairs(db.scans) do
      if not oldestTime or (scan.time or 0) < oldestTime then oldestKey, oldestTime = key, scan.time or 0 end
    end
    db.scans[oldestKey] = nil
    count = count - 1
  end
end

--- The stored scan for this market and house, or nil.
function MakeSpace.Scan.Stored(db, market, house)
  return db and db.scans and db.scans[storeKey(market, house)] or nil
end

-- A scan older than this is not used: prices move, and a green must never rest on a
-- market that has moved. Until then it is taken as it is.
MakeSpace.Scan.MAX_AGE_DAYS = 7

--- The scan that may be used for prices now, or nil and why not.
-- @return table|nil scan, number|string ageDays or the reason
function MakeSpace.Scan.Usable(db, market, faction, nowSeconds)
  if type(market) ~= "string" or market:find("unknown", 1, true) then
    return nil, "the region or ruleset is not known"
  end
  local scan = MakeSpace.Scan.Stored(db, market, faction)
  if not scan or type(scan.Ceiling) ~= "table" then return nil, "no scan of your faction's house" end
  if type(scan.time) ~= "number" or type(nowSeconds) ~= "number" then
    return nil, "the scan has no time"
  end
  if scan.time > nowSeconds + 86400 then return nil, "the scan is dated in the future" end
  local days = math.max(0, math.floor((nowSeconds - scan.time) / 86400))
  if days > MakeSpace.Scan.MAX_AGE_DAYS then
    return nil, "the scan is older than " .. MakeSpace.Scan.MAX_AGE_DAYS .. " days"
  end
  return scan, days
end

--- Let a usable scan stand in for the price tables (`data` is MakeSpace.Data, with the
-- snapshot's market already selected). When none is usable the data is left as it is, the
-- snapshot, and any earlier mark of a scan is cleared.
-- @return boolean true when the scan is in use
function MakeSpace.Scan.UseOwnPrices(data, db, market, faction, nowSeconds)
  local scan = MakeSpace.Scan.Usable(db, market, faction, nowSeconds)
  if not scan then
    data.AuctionFromScan, data.AuctionScanTime = nil, nil
    return false
  end
  data.AuctionPriceCeiling = scan.Ceiling
  data.AuctionVariantCeiling = scan.Variant
  data.AuctionAboveCap = scan.AboveCap
  data.AuctionMarketMissing = nil
  data.AuctionFromScan, data.AuctionScanTime = true, scan.time
  return true
end

-- ---------------------------------------------------------------------------
-- When to offer a scan. The offer must not nag: it is for a player with no price
-- addon and no fresh scan, the first "Later" waits three days, and after that it
-- comes at most once a day, on a visit to the auction house.

MakeSpace.Scan.PROMPT_FIRST_SNOOZE_DAYS = 3
local PROMPT_MIN_SECONDS = 20 * 3600

--- Should the offer show now?
-- @param db table  the account saved variables (the offer's state is kept in db.scanPrompt)
-- @param ctx table  enabled, ownHouse, knownMarket, covered (a price addon is there),
--   usable (a fresh scan is in use), running (a scan is running now)
-- @return boolean, string|nil why not
function MakeSpace.Scan.ShouldPrompt(db, ctx, nowSeconds)
  if not ctx.enabled then return false, "switched off in the options" end
  if not ctx.ownHouse then return false, "not your faction's house" end
  if ctx.running then return false, "a scan is running" end
  if not ctx.knownMarket then return false, "the region or ruleset is not known" end
  if ctx.usable then return false, "a fresh scan is in use" end
  if ctx.covered then return false, "Auctionator or TradeSkillMaster gives prices" end
  local state = db and db.scanPrompt or {}
  if state.snoozeUntil and nowSeconds < state.snoozeUntil then return false, "snoozed" end
  if state.lastShown and nowSeconds - state.lastShown < PROMPT_MIN_SECONDS then
    return false, "already asked today"
  end
  return true
end

local function promptState(db)
  db.scanPrompt = db.scanPrompt or {}
  return db.scanPrompt
end

--- The offer was shown.
function MakeSpace.Scan.PromptShown(db, nowSeconds) promptState(db).lastShown = nowSeconds end

--- "Later", or the offer was closed another way. The first one snoozes for three days.
function MakeSpace.Scan.PromptLater(db, nowSeconds)
  local state = promptState(db)
  if (state.laters or 0) == 0 then
    state.snoozeUntil = nowSeconds + MakeSpace.Scan.PROMPT_FIRST_SNOOZE_DAYS * 86400
  end
  state.laters = (state.laters or 0) + 1
end

--- A scan was kept: the next time prices are missing starts afresh.
function MakeSpace.Scan.PromptReset(db) db.scanPrompt = nil end

--- The /makespace status line.
function MakeSpace.Scan.StatusLine(db, market, faction, nowSeconds)
  local scan = MakeSpace.Scan.Stored(db, market, faction)
  if not scan then
    return "no scan of your faction's auction house yet (open the auction house and type /makespace scan; market " .. tostring(market) .. ")"
  end
  local age = ""
  if type(nowSeconds) == "number" and type(scan.time) == "number" then
    local days = math.max(0, math.floor((nowSeconds - scan.time) / 86400))
    age = ", " .. days .. (days == 1 and " day" or " days") .. " old"
  end
  local priced = scan.stats and scan.stats.items or 0
  local usable, why = MakeSpace.Scan.Usable(db, market, faction, nowSeconds)
  local use = usable and ", in use" or (", not used: " .. tostring(why))
  return "scanned " .. tostring(scan.date) .. age .. ", " .. priced .. " items priced ("
      .. tostring(market) .. ")" .. use
end

-- ---------------------------------------------------------------------------
-- The scan itself.

-- Seconds to wait for the game's answer before giving up. The game allows one full
-- scan every 15 minutes, shared by every addon, and says nothing when it refuses.
local ANSWER_TIMEOUT_SECONDS = 30
-- The list grows while the game fills it; read it once its length has held for this
-- many frames.
local SETTLE_TICKS = 3
-- The game delivers about 2000 rows a frame at most, and a frame has to stay smooth.
local MAX_ROWS_PER_TICK = 2000
local FRAME_BUDGET_MS = 8

-- Gear is priced per version, and the version is in the item link, which the game only
-- has once it has loaded the item. Rows without a link are set aside, the game is
-- asked to load them, and they are tried again after a short wait.
local LINK_WAIT_SECONDS = 2
MakeSpace.Scan.MAX_LINK_ROUNDS = 4

local NO_ANSWER = "The game did not answer. It allows one full scan every 15 minutes, shared"
    .. " with other addons, so wait a little and try again."

--- A scan, driven by Request, OnReplicate (the game's answer) and Tick (every frame).
-- @param env table  replicate(), count(), row(i) -> itemID, count, buyout,
--   link(i), classOf(itemID), stackable(itemID), now() seconds, clock() ms,
--   maxRowsPerTick (optional)
function MakeSpace.Scan.NewRun(env)
  local run = { state = "idle", message = nil, ticks = 0, rounds = 0 }
  local classes = {}
  local acc, index, lastCount, stable, startedAt
  -- Gear rows whose link was not there: index, item, count, buyout, four numbers each.
  local pending, nextPending, linkPhase, linkStartedAt, pendingIndex, resolved

  local function fail(message)
    run.state, run.message = "failed", message
  end

  --- Ask the game for the whole list. False (and a reason) when a scan is running.
  function run:Request()
    if run.state == "waiting" or run.state == "settling" or run.state == "reading" or run.state == "linking" then
      return false, "a scan is already running"
    end
    run.state, run.message, run.result, run.total, run.ticks, run.rounds = "waiting", nil, nil, nil, 0, 0
    pending = {}
    startedAt = env.now()
    local ok = pcall(env.replicate)
    if not ok then fail("The auction house would not start a scan.") return false, run.message end
    return true
  end

  --- The game's REPLICATE_ITEM_LIST_UPDATE. It fires again for each item the game
  -- caches afterwards, so only the first one after a request counts.
  function run:OnReplicate()
    if run.state ~= "waiting" then return end
    run.state = "settling"
    lastCount, stable = env.count() or 0, 0
  end

  local function startReading(total)
    run.state, run.total, index = "reading", total, 1
    acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER, isStackable = env.stackable,
                                          lowTrimFactor = LOW_TRIM_FACTOR })
    pending = {}
  end

  local function finish()
    run.result = acc:Finish()
    run.state = "done"
    run.message = run.result.stats.items .. " items priced from " .. run.result.stats.listings .. " listings"
  end

  local function classOf(itemID)
    local class = classes[itemID]
    if class == nil then
      class = env.classOf(itemID) or false
      classes[itemID] = class
    end
    return class
  end

  -- Up to the frame's limits, call `step(position)` for position = from .. last.
  -- @return number the next position
  local function chunk(from, last, step)
    local limit = env.maxRowsPerTick or MAX_ROWS_PER_TICK
    local started = env.clock()
    local done, position = 0, from
    while position <= last and done < limit and (done == 0 or env.clock() - started < FRAME_BUDGET_MS) do
      step(position)
      position, done = position + 1, done + 1
    end
    return position
  end

  local function readRow(i)
    local itemID, count, buyout = env.row(i)
    if itemID and buyout and buyout > 0 and GEAR_CLASSES[classOf(itemID)] then
      local key = MakeSpace.Auction.BonusKey(env.link(i))
      if not key then
        local n = #pending
        pending[n + 1], pending[n + 2], pending[n + 3], pending[n + 4] = i, itemID, count, buyout
        return
      end
      acc:Add(itemID, count, buyout, key)
      return
    end
    acc:Add(itemID, count, buyout, nil)
  end

  local function readRows()
    index = chunk(index, run.total, readRow)
    if index <= run.total then return end
    if #pending == 0 then finish() return end
    run.state, linkPhase = "linking", "request"
  end

  -- Ask the game to load every item that is missing a link, once per round.
  local function requestLinks()
    if env.request then
      local seen = {}
      for j = 1, #pending, 4 do
        local itemID = pending[j + 1]
        if not seen[itemID] then
          seen[itemID] = true
          pcall(env.request, itemID)
        end
      end
    end
    linkStartedAt, linkPhase = env.now(), "wait"
  end

  local function endLinkRound()
    run.rounds = run.rounds + 1
    local left = #nextPending / 4
    pending = nextPending
    if left == 0 then finish() return end
    if resolved == 0 or run.rounds >= MakeSpace.Scan.MAX_LINK_ROUNDS then
      -- Give up: these still count towards the item's price, but not towards any version.
      for j = 1, #pending, 4 do
        acc:AddUnlinked(pending[j + 1], pending[j + 2], pending[j + 3])
      end
      pending = {}
      finish()
      return
    end
    linkPhase = "request"
  end

  local function retryRows()
    if linkPhase == "request" then
      requestLinks()
    elseif linkPhase == "wait" then
      if env.now() - linkStartedAt >= LINK_WAIT_SECONDS then
        linkPhase, pendingIndex, resolved, nextPending = "process", 1, 0, {}
      end
    else
      local count = #pending / 4
      pendingIndex = chunk(pendingIndex, count, function(entry)
        local j = (entry - 1) * 4
        local key = MakeSpace.Auction.BonusKey(env.link(pending[j + 1]))
        if key then
          acc:Add(pending[j + 2], pending[j + 3], pending[j + 4], key)
          resolved = resolved + 1
        else
          local n = #nextPending
          nextPending[n + 1], nextPending[n + 2], nextPending[n + 3], nextPending[n + 4] =
              pending[j + 1], pending[j + 2], pending[j + 3], pending[j + 4]
        end
      end)
      if pendingIndex > count then endLinkRound() end
    end
  end

  --- Called every frame while a scan runs.
  function run:Tick()
    if run.state == "waiting" then
      if env.now() - startedAt > ANSWER_TIMEOUT_SECONDS then fail(NO_ANSWER) end
    elseif run.state == "settling" then
      local count = env.count() or 0
      if count == lastCount then stable = stable + 1 else stable, lastCount = 0, count end
      if stable >= SETTLE_TICKS then
        if count == 0 then
          fail("The auction house returned no listings.")
        else
          startReading(count)
        end
      end
    elseif run.state == "reading" then
      run.ticks = run.ticks + 1
      readRows()
    elseif run.state == "linking" then
      run.ticks = run.ticks + 1
      retryRows()
    end
  end

  --- 0 to 1 while reading.
  function run:Progress()
    if run.state == "done" then return 1 end
    if run.state == "linking" then return 0.95 end
    if run.state ~= "reading" or not run.total or run.total == 0 then return 0 end
    return (index - 1) / run.total
  end

  return run
end

--- The functions the scan uses, bound to the game. Each one is looked up when it is
-- called, so a missing function is a failed scan, not an error at load.
function MakeSpace.Scan.GameEnv()
  local function house() return C_AuctionHouse end
  local env = {}
  function env.replicate() house().ReplicateItems() end
  function env.count() return house().GetNumReplicateItems() end
  -- GetReplicateItemInfo(i), i from 1: name, texture, count, quality, usable, level,
  -- levelType, minBid, minIncrement, buyout (of the whole stack), bidAmount, highBidder,
  -- bidderFullName, owner, ownerFullName, saleStatus, itemID, hasAllInfo.
  -- Checked in game on build 1.60.1: item 4599 listed at 150 for a count of 1.
  function env.row(i)
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = house().GetReplicateItemInfo(i)
    return itemID, count, buyout
  end
  function env.link(i) return house().GetReplicateItemLink(i) end
  function env.classOf(itemID)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not instant then return nil end
    return (select(6, instant(itemID)))
  end
  function env.stackable(itemID)
    local size = C_Item and C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(itemID)
    return type(size) == "number" and size > 1
  end
  function env.request(itemID)
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
  end
  function env.now() return GetTime() end
  function env.clock() return debugprofilestop() end
  return env
end

-- ---------------------------------------------------------------------------
-- Starting a scan from the auction house and keeping the result. The entry point
-- passes what the game says (see MakeSpace.lua); nothing here reads the game
-- except GameEnv.

local session = { ahOpen = false, house = "unknown", run = nil, handled = true }
MakeSpace.Scan.Session = session

--- The auction house opened. `auctioneerFaction` is UnitFactionGroup("npc").
function MakeSpace.Scan.HouseOpened(auctioneerFaction, auctioneerKnown)
  session.ahOpen = true
  session.house = MakeSpace.Scan.HouseOf(auctioneerFaction, auctioneerKnown)
end

--- The auction house closed. A scan still running is lost: the list goes with it.
function MakeSpace.Scan.HouseClosed()
  session.ahOpen = false
  local run = session.run
  if run and (run.state == "waiting" or run.state == "settling" or run.state == "reading" or run.state == "linking") then
    run.state = "failed"
    run.message = "The auction house was closed before the scan finished."
  end
end

--- Why a scan cannot start now, or nil when it can.
function MakeSpace.Scan.CannotStartBecause(playerFaction)
  if not session.ahOpen then
    return "Open the auction house first, then type /makespace scan."
  end
  if session.house == "neutral" then
    return "This is the neutral auction house, which has its own prices and a larger cut."
        .. " Scan at your own faction's house in your capital."
  end
  if session.house == "unknown" then
    return "Make Space cannot tell which auction house this is, so it will not file a scan."
  end
  if not MakeSpace.Scan.IsOwnHouse(session.house, playerFaction) then
    return "This is the " .. session.house .. " auction house, not your faction's."
  end
  local run = session.run
  if run and (run.state == "waiting" or run.state == "settling" or run.state == "reading" or run.state == "linking") then
    return "A scan is already running."
  end
  return nil
end

--- Start a scan, if one can start.
-- @param deps table  playerFaction, say(text), env (defaults to the game's)
-- @return boolean started
function MakeSpace.Scan.Begin(deps)
  local why = MakeSpace.Scan.CannotStartBecause(deps.playerFaction)
  if why then deps.say(why) return false end
  session.run = MakeSpace.Scan.NewRun(deps.env or MakeSpace.Scan.GameEnv())
  local ok, reason = session.run:Request()
  if not ok then deps.say(reason or session.run.message or "The scan could not start.") return false end
  session.handled = false
  deps.say("Scanning the auction house...")
  return true
end

--- Every frame: advance a running scan, and keep or report the result once.
-- @param deps table  db, market, playerFaction, say(text), time (seconds), date ("YYYY-MM-DD"),
--   stored() called once a scan has been kept (optional)
function MakeSpace.Scan.Tick(deps)
  local run = session.run
  if not run or session.handled then return end
  run:Tick()
  if run.state == "done" then
    session.handled = true
    MakeSpace.Scan.Store(deps.db, deps.market, deps.playerFaction, run.result,
        { time = deps.time, date = deps.date })
    deps.say("Scan done: " .. run.message .. ".")
    MakeSpace.Scan.PromptReset(deps.db)
    if deps.stored then deps.stored() end
  elseif run.state == "failed" then
    session.handled = true
    deps.say("Scan failed: " .. tostring(run.message))
  end
end

--- How far a running scan is, 0 to 1 (0 when none is running).
function MakeSpace.Scan.Progress()
  local run = session.run
  return run and run:Progress() or 0
end

--- Is a scan running (so the entry point should call Tick every frame)?
function MakeSpace.Scan.IsRunning()
  local run = session.run
  return run ~= nil and not session.handled
end

--- The game's REPLICATE_ITEM_LIST_UPDATE.
function MakeSpace.Scan.OnReplicate()
  if session.run then session.run:OnReplicate() end
end

-- ---------------------------------------------------------------------------
-- The game side of /makespace scan.

local function read(call, ...)
  local ok, value = pcall(call, ...)
  return ok and value or nil
end

local function gameKey()
  local region = MakeSpace.Market and MakeSpace.Market.RegionOf(
      GetNormalizedRealmName and read(GetNormalizedRealmName),
      GetCurrentRegion and read(GetCurrentRegion))
  local market = MakeSpace.Scan.MarketOf(region, MakeSpace.Scan.RulesetOf(MakeSpace.Scan.GameRules()))
  return market, UnitFactionGroup and read(UnitFactionGroup, "player"), region
end

local function gameDeps()
  local market, faction = gameKey()
  return {
    stored = MakeSpace.Scan.AfterStore,
    db = MakeSpaceAccountDB or {},
    market = market,
    playerFaction = faction,
    say = function(text) print("|cff54de7d[Make Space]|r " .. text) end,
    time = time(),
    date = date("%Y-%m-%d"),
  }
end

--- Choose the price tables for this player: the snapshot's market, then the own scan
-- over it when one may be used. Called at login and after a scan.
-- @return boolean true when the own scan is in use
function MakeSpace.Scan.SelectPrices()
  local market, faction, region = gameKey()
  MakeSpace.Market.Select(region, faction)
  return MakeSpace.Scan.UseOwnPrices(MakeSpace.Data or {}, MakeSpaceAccountDB, market, faction, time())
end

--- The market and faction a stored scan is filed under for this player.
function MakeSpace.Scan.GameKey() return gameKey() end

local scanFrame

--- /makespace scan: start a scan and drive it every frame until it is done.
-- @return boolean started
function MakeSpace.Scan.StartFromGame()
  if not CreateFrame then return false end
  scanFrame = scanFrame or CreateFrame("Frame")
  scanFrame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
  if not MakeSpace.Scan.Begin(gameDeps()) then
    scanFrame:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    return false
  end
  scanFrame:SetScript("OnEvent", function(self)
    MakeSpace.Scan.OnReplicate()
    -- The game repeats this event for each item it caches; only the first counts.
    if session.run and session.run.state ~= "waiting" then
      self:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    end
  end)
  scanFrame:SetScript("OnUpdate", function(self)
    MakeSpace.Scan.Tick(gameDeps())
    if not MakeSpace.Scan.IsRunning() then
      self:SetScript("OnUpdate", nil)
      self:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    end
  end)
  return true
end
