-- MakeSpace: the player's own auction scan.
--
-- Reads the whole auction house the game hands over (C_AuctionHouse.ReplicateItems)
-- and turns it into the price tables the verdict reads: a ceiling per item,
-- a ceiling per version of random-suffix gear, and the items that sell for more than
-- the cap. It is Make Space's own price source, next to Auctionator and TradeSkillMaster:
-- a scan is stored account-wide per market and house, and used for a week (Usable,
-- UseOwnPrices); older than that it is not used at all. Ten listings in the house you
-- are standing at are the evidence for an item's price.
--
-- Two parts:
--   NewAccumulator   pure: listings in, tables out
--   NewRun           the scan itself, read a few rows a frame, against a table of
--                    functions (`env`) so tests can stand in for the game
MakeSpace = MakeSpace or {}
MakeSpace.Scan = {}

-- The trim factors and percentiles below (and outlierFactor in src/curves.lua).
local MAX_COPPER = 50000         -- an item over this gets no price, only a mention
local PERCENTILE = 0.25          -- the cheap end: cheap listings sell first
local VARIANT_PERCENTILE = 0.75  -- a version is judged nearer the pricey end
local ORDINARY_TRIM_FACTOR = 3
local COMMODITY_TRIM_FACTOR = 2
local TRIM_MIN_LISTINGS = 3
local FULL_LISTINGS = 10         -- from here on, the percentile of the trimmed listings
-- Between 2 and 9 listings the price is the second cheapest (the cheapest may be a
-- lowball); one listing is no price, only a "lone" mark that can hold a green back.
local MIN_VARIANT_LISTINGS = 2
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
-- player's own scan, which has no other house to check a cheap listing against.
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
    local ceiling, aboveCap, variant, lone = {}, {}, {}, {}
    for itemID, flat in pairs(items) do
      local listings = #flat / 2
      if listings >= 2 and listings < FULL_LISTINGS then
        -- Few listings: the second cheapest, not the cheapest, in case it is a lowball.
        local price = sortedPairs(flat)[2][1]
        if price <= maxCopper then
          ceiling[itemID] = price
          stats.items = stats.items + 1
        else
          aboveCap[itemID] = true
        end
      elseif listings == 1 then
        -- One listing says what one seller asks, nothing more: it may only keep a green
        -- away (a gear version is not judged by it, see below).
        if flat[1] <= maxCopper then lone[itemID] = flat[1] else aboveCap[itemID] = true end
      elseif listings >= FULL_LISTINGS then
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
    -- Gear is priced by version, so one listing of a version says nothing about another.
    for itemID in pairs(lone) do
      if versions[itemID] or unlinked[itemID] then lone[itemID] = nil end
    end
    return { Ceiling = ceiling, Variant = variant, AboveCap = aboveCap, Lone = lone, stats = stats }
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

--- Is this the player's own side's house, the only one a scan is offered at?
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
    Lone = result.Lone, stats = result.stats, Rows = result.Rows,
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
  if not scan or type(scan.Ceiling) ~= "table" then return nil, "no scan yet" end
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

--- Make a usable scan the price tables the verdict reads (`data` is MakeSpace.Data).
-- With none usable there are no tables and the prices are marked missing: a tradeable
-- item with no live price from Auctionator or TradeSkillMaster is then never called safe.
-- @return boolean true when the scan is in use
function MakeSpace.Scan.UseOwnPrices(data, db, market, faction, nowSeconds)
  local scan = MakeSpace.Scan.Usable(db, market, faction, nowSeconds)
  if not scan then
    data.AuctionPriceCeiling, data.AuctionVariantCeiling, data.AuctionAboveCap = nil, nil, nil
    data.AuctionLone = nil
    data.AuctionFromScan, data.AuctionScanTime = nil, nil
    data.AuctionPricesMissing = true
    return false
  end
  data.AuctionPriceCeiling = scan.Ceiling
  data.AuctionVariantCeiling = scan.Variant
  data.AuctionAboveCap = scan.AboveCap
  data.AuctionLone = scan.Lone
  data.AuctionPricesMissing = nil
  data.AuctionFromScan, data.AuctionScanTime = true, scan.time
  return true
end

-- ---------------------------------------------------------------------------
-- When to offer a scan. The offer must not nag: it is for a player with no fresh scan in
-- use (whether Auctionator or TSM is installed does not matter: the scan reads the whole
-- house, which no price addon does). Each "Later" waits longer (3 days, then 7, then 14 and
-- every 14 after that), and it is only ever shown on a visit to the auction house.

MakeSpace.Scan.PROMPT_SNOOZE_DAYS = { 3, 7, 14 }
local PROMPT_MIN_SECONDS = 20 * 3600

--- Should the offer show now?
-- @param db table  the account saved variables (the offer's state is kept in db.scanPrompt)
-- @param ctx table  enabled, ownHouse, knownMarket,
--   usable (a fresh scan is in use), running (a scan is running now)
-- @return boolean, string|nil why not
function MakeSpace.Scan.ShouldPrompt(db, ctx, nowSeconds)
  if not ctx.enabled then return false, "switched off in the options" end
  if ctx.open == false then return false, "the auction house is not open" end
  if not ctx.ownHouse then return false, "a scan cannot be used from this auction house" end
  if ctx.running then return false, "a scan is running" end
  if not ctx.knownMarket then return false, "the region or ruleset is not known" end
  if ctx.usable then return false, "a fresh scan is in use" end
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

--- "Later", or the offer was closed another way: the next offer waits, longer each time.
function MakeSpace.Scan.PromptLater(db, nowSeconds)
  local state = promptState(db)
  local laters = (state.laters or 0) + 1
  local steps = MakeSpace.Scan.PROMPT_SNOOZE_DAYS
  state.snoozeUntil = nowSeconds + steps[math.min(laters, #steps)] * 86400
  state.laters = laters
end

--- A scan was kept: the next time prices are missing starts afresh.
function MakeSpace.Scan.PromptReset(db) db.scanPrompt = nil end

--- The /makespace status line.
function MakeSpace.Scan.StatusLine(db, market, faction, nowSeconds)
  local scan = MakeSpace.Scan.Stored(db, market, faction)
  if not scan then
    return "none yet (market " .. tostring(market) .. ")"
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

-- Seconds to wait for the game's first batch of listings before giving up. The game builds
-- the list on its own schedule (minutes on a busy realm), allows one full scan every 15
-- minutes shared by every addon, and says nothing when it refuses.
local ANSWER_TIMEOUT_SECONDS = 600
-- The game's pause between two full scans, which starts when the scan is asked for.
local THROTTLE_SECONDS = 900
-- A request made while the game says it is busy waits for it to be ready, but not longer
-- than this. The request is made once: asking again while the game is still working on
-- the first only makes it start over.
local READY_WAIT_SECONDS = 10
-- While it waits, a line goes into the trace this often.
local STILL_WAITING_EVERY_SECONDS = 15
-- The game sends the list in batches of about a thousand listings, a third of a second
-- apart. Without its event, the list is complete once its length has held for this many
-- seconds.
local SETTLE_SECONDS = 10
local SETTLE_TOTAL_SECONDS = 600
local GROWTH_TRACE_LINES = 12
-- Once the game has sent its event, a list that has held for this many seconds is complete
-- (a first scan got one event, after the last of 386,894 listings; the game may send it
-- again for each item it caches, which says nothing about the list).
local SETTLE_AFTER_EVENT_SECONDS = 3
-- Rows are read while the list is still arriving, with a smaller share of each frame.
local RECEIVING_FRAME_BUDGET_MS = 4
-- The bar: this much of it is for receiving, which is most of the time; reading the rest
-- and linking take the remainder. How many listings to expect when no earlier scan says.
local RECEIVE_SHARE = 0.85
local LINKING_PROGRESS = 0.97
local DEFAULT_EXPECTED_ROWS = 400000
-- The game delivers about 2000 rows a frame at most, and a frame has to stay smooth.
local MAX_ROWS_PER_TICK = 2000
local FRAME_BUDGET_MS = 8

-- Gear is priced per version, and the version is in the item link, which the game only
-- has once it has loaded the item. Rows without a link are set aside, the game is
-- asked to load them, and they are tried again after a short wait.
local LINK_WAIT_SECONDS = 2
MakeSpace.Scan.MAX_LINK_ROUNDS = 4

local NO_ANSWER = "The game did not send the listings in ten minutes. It allows one full scan every"
    .. " 15 minutes, shared with other addons, so wait a little and try again."

--- A scan, driven by Request, OnReplicate (the game's answer) and Tick (every frame).
-- @param env table  replicate(), count(), row(i) -> itemID, count, buyout,
--   link(i), classOf(itemID), stackable(itemID), now() seconds, clock() ms,
--   maxRowsPerTick (optional)
function MakeSpace.Scan.NewRun(env)
  local run = { state = "idle", message = nil, ticks = 0, rounds = 0 }
  local classes = {}
  local acc, index, lastCount, stable, startedAt, sentAt, lastNoted, sentCount
  local events, settleStartedAt, growthLines = 0, nil, 0
  -- What happened and when, for the report: the next failure explains itself.
  run.trace = {}
  local function trace(text)
    local at = startedAt and env.now() - startedAt or 0
    run.trace[#run.trace + 1] = string.format("%+.1fs %s", at, text)
  end
  -- Gear rows whose link was not there: index, item, count, buyout, four numbers each.
  local pending, nextPending, linkPhase, linkStartedAt, pendingIndex, resolved
  local requestedLoad = {}

  -- Rows are read as they arrive, so the reader is set up when the first ones do.
  local function beginReading()
    index, pending, requestedLoad = 1, {}, {}
    acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER, isStackable = env.stackable,
                                          lowTrimFactor = LOW_TRIM_FACTOR })
  end

  local function fail(message)
    run.state, run.message = "failed", message
    if run.trace then run.trace[#run.trace + 1] = "failed: " .. message end
  end

  -- Is the game able to take a request now? Without a way to ask, it is.
  local function ready()
    if not env.ready then return true end
    local ok, answer = pcall(env.ready)
    return not ok or answer ~= false
  end

  -- The request itself. False (and the run has failed) when the game refuses to take it.
  local function send()
    sentAt = env.now()
    local counted, count = pcall(env.count)
    sentCount = counted and tonumber(count) or 0
    trace("asked the game")
    if env.noteAsked and env.wall then pcall(env.noteAsked, env.wall()) end
    if not pcall(env.replicate) then
      fail("The auction house would not start a scan.")
      return false
    end
    return true
  end

  --- Ask the game for the whole list. False (and a reason) when a scan is running.
  function run:Request()
    if run.state == "waiting" or run.state == "settling" or run.state == "reading" or run.state == "linking" then
      return false, "a scan is already running"
    end
    run.state, run.message, run.result, run.total, run.ticks, run.rounds = "waiting", nil, nil, nil, 0, 0
    pending = {}
    startedAt, sentAt, lastNoted = env.now(), nil, 0
    run.trace = {}
    events, settleStartedAt, growthLines = 0, nil, 0
    trace("scan requested (game ready: " .. tostring(ready()) .. ")")
    -- The game starts its 15 minute pause when a scan is asked for, and ignores a second
    -- ask inside it. So inside it, take the list the game already holds, or keep waiting
    -- for the answer to the earlier ask.
    local wall = env.wall and env.wall()
    local askedAt = env.askedAt and env.askedAt()
    if wall and askedAt and wall >= askedAt and wall - askedAt < THROTTLE_SECONDS then
      local minutes = math.floor((wall - askedAt) / 60)
      local counted, held = pcall(env.count)
      held = counted and tonumber(held) or 0
      sentAt, sentCount = env.now(), held
      if held > 0 then
        trace("using the list the game holds from the scan asked " .. minutes .. " min ago")
        run.state, lastCount, stable, settleStartedAt = "settling", held, env.now(), env.now()
        beginReading()
      else
        trace("the game was asked " .. minutes .. " min ago, which still counts: waiting for that answer")
      end
      return true
    end
    if ready() and not send() then return false, run.message end
    return true
  end

  -- The first batch of listings is there: from now on the scan waits for the list to
  -- be complete.
  local function answered()
    run.state = "settling"
    lastCount, stable, settleStartedAt = env.count() or 0, env.now(), env.now()
    beginReading()
    trace("the list holds " .. lastCount)
  end

  --- The game's REPLICATE_ITEM_LIST_UPDATE. It fires again for each item the game
  -- caches afterwards, so only the first one after a request counts.
  function run:OnReplicate()
    events = events + 1
    if events == 1 then trace("game answered (state " .. run.state .. ")") end
    if run.state == "waiting" then answered() end
  end

  -- The list is complete: what is left of it is read, then the rows without a link.
  local function startReading(total)
    run.state, run.total = "reading", total
  end

  local function finish()
    run.result = acc:Finish()
    run.result.Rows = run.total
    run.state = "done"
    run.message = run.result.stats.items .. " items priced from " .. run.result.stats.listings .. " listings"
    local st = run.result.stats
    trace(string.format("done: %d of %d rows used, %d without buyout, %d unreadable, %d trimmed, %d without a link",
        st.listings, run.total or 0, st.noBuyout or 0, st.bad or 0,
        (st.trimmed or 0) + (st.trimmedLow or 0), st.noLink or 0))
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
  local function chunk(from, last, step, budgetMs)
    local limit = env.maxRowsPerTick or MAX_ROWS_PER_TICK
    local budget = budgetMs or FRAME_BUDGET_MS
    local started = env.clock()
    local done, position = 0, from
    while position <= last and done < limit and (done == 0 or env.clock() - started < budget) do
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
        -- Ask for the item now: by the time the list is complete, the link is usually there.
        if env.request and not requestedLoad[itemID] then
          requestedLoad[itemID] = true
          pcall(env.request, itemID)
        end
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
      local now = env.now()
      if now - startedAt > ANSWER_TIMEOUT_SECONDS then
        fail(NO_ANSWER)
      elseif not sentAt then
        if ready() or now - startedAt >= READY_WAIT_SECONDS then send() end
      else
        -- The listings count as the answer when they show up, event or not: the game
        -- sends its event on its own schedule, and the list is what the scan needs.
        local counted, count = pcall(env.count)
        if counted and (tonumber(count) or 0) > 0 and tonumber(count) ~= sentCount then
          trace("listings appeared before the game's event")
          answered()
        elseif now - startedAt - lastNoted >= STILL_WAITING_EVERY_SECONDS then
          lastNoted = lastNoted + STILL_WAITING_EVERY_SECONDS
          trace("still waiting")
        end
      end
    elseif run.state == "settling" then
      local count = env.count() or 0
      local now = env.now()
      if count ~= lastCount then
        lastCount, stable = count, now
        growthLines = growthLines + 1
        if growthLines <= GROWTH_TRACE_LINES then trace("the list grew to " .. count) end
      end
      -- What has arrived is read now, so little is left to do once the list is complete.
      if index <= count then index = chunk(index, count, readRow, RECEIVING_FRAME_BUDGET_MS) end
      local quiet = now - stable
      local complete = quiet >= (events > 0 and SETTLE_AFTER_EVENT_SECONDS or SETTLE_SECONDS)
      if complete or now - settleStartedAt >= SETTLE_TOTAL_SECONDS then
        if count == 0 then
          fail("The auction house returned no listings.")
        else
          trace(string.format("reading %d listings (%d game events, the list last grew at %+.1fs)",
              count, events, stable - startedAt))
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

  --- How many listings the game has handed over so far (while waiting for them).
  function run:Received()
    if run.state ~= "settling" then return 0 end
    return lastCount or 0
  end

  --- 0 to 1: the share of the expected listings received (an estimate, from the last scan's
  -- size when there is one), then the reading and the rest.
  function run:Progress()
    if run.state == "done" then return 1 end
    if run.state == "linking" then return LINKING_PROGRESS end
    if run.state == "settling" then
      local got = lastCount or 0
      if got <= 0 then return 0 end
      local expected = math.max(tonumber(run.expected) or DEFAULT_EXPECTED_ROWS, got * 1.05)
      return RECEIVE_SHARE * got / expected
    end
    if run.state ~= "reading" or not run.total or run.total == 0 then return 0 end
    return RECEIVE_SHARE + (LINKING_PROGRESS - RECEIVE_SHARE) * math.min(1, (index - 1) / run.total)
  end

  return run
end

--- The functions the scan uses, bound to the game. Each one is looked up when it is
-- called, so a missing function is a failed scan, not an error at load.
function MakeSpace.Scan.GameEnv()
  local function house() return C_AuctionHouse end
  local env = {}
  function env.replicate() house().ReplicateItems() end
  -- Whether the game can take a request now (false for a moment after the window opens).
  function env.ready()
    local api = house()
    if api and api.IsThrottledMessageSystemReady then return api.IsThrottledMessageSystemReady() end
    return true
  end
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
  -- The game's pause between full scans is account wide and counts from the ask, so the
  -- time of the last ask is kept with the account.
  function env.wall() local clock = time or (os and os.time) return clock and clock() or nil end
  function env.askedAt() return MakeSpaceAccountDB and tonumber(MakeSpaceAccountDB.scanAskedAt) or nil end
  function env.noteAsked(at) if MakeSpaceAccountDB then MakeSpaceAccountDB.scanAskedAt = at end end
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

--- What happened in the last scan of this session, for the report.
function MakeSpace.Scan.TraceText()
  local run = session.run
  if not (run and run.trace and #run.trace > 0) then return "no scan this session" end
  return table.concat(run.trace, "; ")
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

-- One sentence for every auction house a scan cannot be used from (the other side's, the
-- neutral one, one that cannot be identified). The player sees one auction house, so the
-- reason is where to go, never a description of the others.
local SCAN_ELSEWHERE = "Make Space cannot use a scan from here. Try again in your faction's main city."

--- Why a scan cannot be used from the auction house that is open, or nil when it is the
-- player's own side's.
function MakeSpace.Scan.HouseReason(playerFaction)
  if session.house == "unknown" then
    return "Make Space could not identify this auction house. Close it and open it again."
  end
  if not MakeSpace.Scan.IsOwnHouse(session.house, playerFaction) then return SCAN_ELSEWHERE end
  return nil
end

--- Seconds until the game allows another full scan, or nil when it does. The pause counts
-- from the ask and is account wide. It only stops a new scan once the last ask was answered
-- (a scan was kept after it): until then a new try uses the list the game is still sending.
function MakeSpace.Scan.CooldownLeft(db, nowSeconds)
  local asked = db and tonumber(db.scanAskedAt)
  if not asked or type(nowSeconds) ~= "number" or nowSeconds < asked then return nil end
  local left = THROTTLE_SECONDS - (nowSeconds - asked)
  if left <= 0 then return nil end
  for _, scan in pairs(db.scans or {}) do
    if type(scan.time) == "number" and scan.time >= asked then return math.ceil(left) end
  end
  return nil
end

--- "12:05" for 725 seconds.
function MakeSpace.Scan.ClockText(seconds)
  seconds = math.max(0, math.ceil(seconds or 0))
  return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

--- Why a scan cannot start now, or nil when it can.
-- @param market string|nil  the player's market; when it has an unknown part a scan would be
--   filed where it can never be used, so none is started
function MakeSpace.Scan.CannotStartBecause(playerFaction, market, db, nowSeconds)
  if type(market) == "string" and market:find("unknown", 1, true) then
    return "Make Space could not tell which version of the game this is, so it could not use a scan."
  end
  if not session.ahOpen then
    return "Open the auction house first, then type /makespace scan."
  end
  local elsewhere = MakeSpace.Scan.HouseReason(playerFaction)
  if elsewhere then return elsewhere end
  local run = session.run
  if run and (run.state == "waiting" or run.state == "settling" or run.state == "reading" or run.state == "linking") then
    return "A scan is already running."
  end
  local wait = MakeSpace.Scan.CooldownLeft(db, nowSeconds)
  if wait then
    return "The game allows one full scan every 15 minutes. You can scan again in "
        .. MakeSpace.Scan.ClockText(wait) .. "."
  end
  return nil
end

--- Start a scan, if one can start.
-- @param deps table  playerFaction, say(text), env (defaults to the game's)
-- @return boolean started
function MakeSpace.Scan.Begin(deps)
  local why = MakeSpace.Scan.CannotStartBecause(deps.playerFaction, deps.market, deps.db, deps.time)
  if why then deps.say(why) return false end
  session.run = MakeSpace.Scan.NewRun(deps.env or MakeSpace.Scan.GameEnv())
  local before = MakeSpace.Scan.Stored(deps.db, deps.market, deps.playerFaction)
  session.run.expected = before and tonumber(before.Rows) or nil
  local ok, reason = session.run:Request()
  if not ok then deps.say(reason or session.run.message or "The scan could not start.") return false end
  session.handled = false
  deps.say("Scanning the auction house...")
  return true
end

--- Every frame: advance a running scan, and keep or report the result once.
-- @param deps table|function  db, market, playerFaction, say(text), time (seconds), date
--   ("YYYY-MM-DD"), stored() called once a scan has been kept (optional); or a function
--   returning that table
function MakeSpace.Scan.Tick(deps)
  local run = session.run
  if not run or session.handled then return end
  run:Tick()
  -- deps may be a function, called only once the scan has ended: what it reads from the
  -- game (market, date) is not needed on the frames in between.
  if (run.state == "done" or run.state == "failed") and type(deps) == "function" then deps = deps() end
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

--- How many listings a running scan has been handed so far, 0 when it is not receiving.
function MakeSpace.Scan.Received()
  local run = session.run
  return run and run.Received and run:Received() or 0
end

--- Where a running scan is: "waiting" for the first listings, "receiving" the rest,
-- "reading" what it has; nil when none is running.
function MakeSpace.Scan.Phase()
  local run = session.run
  if not run or session.handled then return nil end
  if run.state == "waiting" then return "waiting" end
  if run.state == "settling" then return "receiving" end
  return "reading"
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

--- Choose the price tables for this player: the own scan when one may be used, else none.
-- Called at login and after a scan.
-- @return boolean true when the own scan is in use
function MakeSpace.Scan.SelectPrices()
  local market, faction = gameKey()
  return MakeSpace.Scan.UseOwnPrices(MakeSpace.Data or {}, MakeSpaceAccountDB, market, faction, time())
end

--- Choose the prices again, for a game that could not say which market it is at login.
-- @return boolean true when what the verdicts read has changed
function MakeSpace.Scan.ReselectPrices()
  local data = MakeSpace.Data or {}
  local time, missing = data.AuctionScanTime, data.AuctionPricesMissing
  MakeSpace.Scan.SelectPrices()
  return data.AuctionScanTime ~= time or data.AuctionPricesMissing ~= missing
end

--- The market and faction a stored scan is filed under for this player.
function MakeSpace.Scan.GameKey() return gameKey() end

local scanFrame

--- /makespace scan: start a scan and drive it every frame until it is done.
-- @return boolean started
function MakeSpace.Scan.StartFromGame()
  if not CreateFrame then return false end
  scanFrame = scanFrame or CreateFrame("Frame")
  -- Listening comes first: the game may answer within the very call that asks, and an
  -- answer that comes before the handler is set is lost (the scan then times out, and the
  -- next try, with the handler already there, works).
  scanFrame:SetScript("OnEvent", function(self)
    MakeSpace.Scan.OnReplicate()
    -- The game repeats this event for each item it caches; only the first counts.
    if session.run and session.run.state ~= "waiting" then
      self:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    end
  end)
  scanFrame:SetScript("OnUpdate", function(self)
    MakeSpace.Scan.Tick(gameDeps)
    if not MakeSpace.Scan.IsRunning() then
      self:SetScript("OnUpdate", nil)
      self:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    end
  end)
  scanFrame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
  if not MakeSpace.Scan.Begin(gameDeps()) then
    scanFrame:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    scanFrame:SetScript("OnUpdate", nil)
    return false
  end
  return true
end
