-- MakeSpace: the player's own auction scan.
--
-- Reads the lowest price of every item (the browse summary the auction house's own Buy tab
-- is built from) and turns the rows into the price tables the verdict reads: a ceiling per
-- item, a price per version of gear, and the items that sell for more than the cap. It is
-- Make Space's own price source, next to Auctionator and TradeSkillMaster, and it needs no
-- other addon and no history. The list comes from one of two places: Make Space asks for
-- it (SendBrowseQuery, about half a minute, repeatable at any time; the game's full list
-- takes minutes and may be asked for once in 15), or another addon has asked for it, most
-- likely Auctionator's own scan, and the finished list the game holds is read as it is
-- (Capture). A scan is stored account-wide per market and house, and used for a week
-- (Usable, UseOwnPrices); older than that it is not used at all.
--
-- What a row says is the lowest price and how many are listed. Gear has one row per item
-- level and suffix, so a version's row is its own price and what a green goes by; an item
-- without versions has one row, and a version with no row falls back on the dearest row
-- (see Auction.ScanCeilingFor), which src/curves.lua pads. A lowest
-- price can be a lowball, so the padding and the vendor-price check in src/auction.lua
-- stand between it and a green.
--
-- Two parts:
--   NewAccumulator   pure: rows in, tables out
--   NewRun           the scan itself, driven by the game's events and every frame, against
--                    a table of functions (`env`) so tests can stand in for the game
MakeSpace = MakeSpace or {}
MakeSpace.Scan = {}

local MAX_COPPER = MakeSpace.Auction.PRICE_CAP_COPPER -- an item over this gets no price, only a mention

MakeSpace.Scan.MAX_COPPER = MAX_COPPER
MakeSpace.Scan.MAX_STORED_SCANS = 8
-- What a stored scan was made with. A scan made another way (the full list, before 0.9.2)
-- priced items differently and is not used.
MakeSpace.Scan.METHOD = "browse"

-- ---------------------------------------------------------------------------
-- The part that decides.

--- Collects rows and works out the tables.
-- @param opts table  maxCopper
function MakeSpace.Scan.NewAccumulator(opts)
  opts = opts or {}
  local maxCopper = opts.maxCopper or MAX_COPPER
  local items = {}
  local stats = { rows = 0, bad = 0, items = 0 }
  local acc = { stats = stats }

  --- One row: the lowest price (per unit for stackables) of one version of an item, and how
  -- many are listed.
  function acc:Add(itemID, itemLevel, itemSuffix, price, quantity)
    if type(itemID) ~= "number" or type(price) ~= "number" or price <= 0 then
      stats.bad = stats.bad + 1
      return
    end
    stats.rows = stats.rows + 1
    local list = items[itemID]
    if not list then list = {}; items[itemID] = list end
    list[#list + 1] = { key = MakeSpace.Auction.VersionKey(itemLevel, itemSuffix), price = price,
                        quantity = tonumber(quantity) or 1 }
  end

  function acc:Finish()
    local ceiling, aboveCap, variant, lone = {}, {}, {}, {}
    for itemID, rows in pairs(items) do
      local dearest, listed = 0, 0
      for _, row in ipairs(rows) do
        if row.price > dearest then dearest = row.price end
        listed = listed + row.quantity
      end
      if dearest > maxCopper then
        aboveCap[itemID] = true
      elseif listed < 2 then
        -- One unit says what one seller asks, nothing more: it may only keep a green away.
        -- (The browse list counts units, not listings, so one seller's stack is not "lone".)
        lone[itemID] = dearest
      else
        ceiling[itemID] = dearest
        stats.items = stats.items + 1
      end
      -- An item with several versions gets a price for each. A version over the cap has none:
      -- "has an entry, none for my version" reads as "unknown version, say nothing", so a
      -- rare expensive version never borrows the cheap one's price.
      if #rows >= 2 then
        local entry = {}
        for _, row in ipairs(rows) do
          if row.price <= maxCopper then entry[row.key] = row.price end
        end
        variant[itemID] = entry
      end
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

-- GetCurrentRegion() returns these for the regions Forever runs in.
local REGION_BY_ID = { [1] = "us", [3] = "eu" }

--- The region from a realm name such as "CAMWOWEU4Realm2PvP" when the game gives one, else
-- from the region id it reports. nil when neither says us or eu.
function MakeSpace.Scan.RegionOf(realmName, regionID)
  if type(realmName) == "string" then
    local code = realmName:upper():match("WOW(%u%u)")
    if code == "US" or code == "EU" then return code:lower() end
  end
  return REGION_BY_ID[regionID]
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
    Lone = result.Lone, stats = result.stats, Rows = result.Rows, method = MakeSpace.Scan.METHOD,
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
  if scan.method ~= MakeSpace.Scan.METHOD then
    return nil, "the scan is from an older version of Make Space and priced items differently"
  end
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
-- The hint. A player who runs Auctionator gets no tab from Make Space: its scan is read as
-- it is made (see Capture). When no recent list has been read, one line in chat says so, at
-- most once a day, at the auction house. Nothing else asks for anything.

local HINT_MIN_SECONDS = 20 * 3600
MakeSpace.Scan.HINT_TEXT = "Make Space has no recent prices from this auction house yet."
    .. " Scan with Auctionator and Make Space reads the list too."

--- Should the hint show now?
-- @param db table  the account saved variables (the time of the last hint is db.scanHintAt)
-- @param ctx table  auctionator (it is installed), ownHouse, knownMarket,
--   usable (a fresh scan is in use), running (a scan is running now)
-- @return boolean, string|nil why not
function MakeSpace.Scan.ShouldHint(db, ctx, nowSeconds)
  if not ctx.auctionator then return false, "Auctionator is not installed" end
  if not ctx.ownHouse then return false, "a scan cannot be used from this auction house" end
  if not ctx.knownMarket then return false, "the region or ruleset is not known" end
  if ctx.running then return false, "a scan is running" end
  if ctx.usable then return false, "a fresh scan is in use" end
  local last = db and tonumber(db.scanHintAt)
  if last and nowSeconds >= last and nowSeconds - last < HINT_MIN_SECONDS then
    return false, "already said today"
  end
  return true
end

--- The hint was shown.
function MakeSpace.Scan.HintShown(db, nowSeconds) db.scanHintAt = nowSeconds end

-- The age nudge: a scan is used for seven days, and a line in chat at the auction house says
-- when it is 3 days old and again at 6, once each per scan, while there is still time to act.
local NUDGE_DAYS = { 3, 6 }
MakeSpace.Scan.NUDGE_DAYS = NUDGE_DAYS

--- Which nudge is due, if any. Only the latest threshold reached counts, so a player who first
-- comes back on day 6 hears the day-6 line and not both.
-- @param db table  the account saved variables (db.scanNudge = { time, days } for the last one said)
-- @param ctx table  ownHouse, knownMarket, running, scanTime and ageDays of the scan in use (nil when
--   none is in use: the hint covers that)
-- @return number|nil the threshold in days
function MakeSpace.Scan.AgeNudge(db, ctx)
  if not (ctx.ownHouse and ctx.knownMarket) or ctx.running then return nil end
  if type(ctx.scanTime) ~= "number" or type(ctx.ageDays) ~= "number" then return nil end
  local due
  for _, threshold in ipairs(NUDGE_DAYS) do
    if ctx.ageDays >= threshold then due = threshold end
  end
  if not due then return nil end
  local said = db and db.scanNudge
  if said and said.time == ctx.scanTime and (tonumber(said.days) or 0) >= due then return nil end
  return due
end

--- The nudge was shown for this scan.
function MakeSpace.Scan.NudgeShown(db, scanTime, threshold)
  db.scanNudge = { time = scanTime, days = threshold }
end

--- The nudge line: how old the prices are, what that costs, and how to scan.
function MakeSpace.Scan.NudgeText(ageDays, withAuctionator)
  local left = MakeSpace.Scan.MAX_AGE_DAYS - ageDays
  local how = withAuctionator and "Scan with Auctionator and Make Space reads the list too."
      or "Scan from the Make Space tab, or with /makespace scan."
  local cost = left <= 1
      and "They stop being used after " .. MakeSpace.Scan.MAX_AGE_DAYS .. " days."
      or "A fresh scan keeps the verdicts accurate."
  return "Make Space prices are " .. ageDays .. " days old. " .. cost .. " " .. how
end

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

-- Seconds to wait for the game's first rows before giving up.
local ANSWER_TIMEOUT_SECONDS = 60
-- A request made while the game says it is busy waits for it to be ready, but not longer
-- than this.
local READY_WAIT_SECONDS = 10
-- The game sends the rows in pages of about 500 and the next page is asked for when one
-- arrives. A page that does not come is asked for again after this long, and the scan gives
-- up when nothing has arrived for STALL_SECONDS.
local RE_ASK_SECONDS = 3
local STALL_SECONDS = 30
-- While receiving, how many rows have arrived is looked at this often (for the bar). Reading
-- the whole list is the costly way to count, so it is done at most every RESYNC_SECONDS;
-- in between the pages the game announces are added up (see OnResults).
local POLL_SECONDS = 1
local RESYNC_SECONDS = 10
-- How many rows to expect when no earlier scan says.
local DEFAULT_EXPECTED_ROWS = 25000
-- The bar: this much of it is for receiving, the rest for reading.
local RECEIVE_SHARE = 0.85
-- A list another addon asked for is taken only when it is at least this long: a short one
-- is a search, not the auction house.
local MIN_CAPTURE_ROWS = 500
-- A frame has to stay smooth.
local MAX_ROWS_PER_TICK = 3000
local FRAME_BUDGET_MS = 8

local NO_ANSWER = "The game did not send any prices in a minute. Close the auction house, open it again and try again."
local STALLED = "The game stopped sending prices. Try again."
local REPLACED = "Something else asked the auction house for a list while the scan was running. Try again."

--- A scan, driven by Request, OnResults (the game's event) and Tick (every frame).
-- @param env table  send() asks the game for the prices, read() -> the rows it holds (each
--   { itemKey = { itemID, itemLevel, itemSuffix }, minPrice, totalQuantity }), more() ->
--   true while rows are still to come, requestMore(), ready() (optional), now() seconds,
--   clock() ms, maxRowsPerTick (optional)
function MakeSpace.Scan.NewRun(env)
  local run = { state = "idle", message = nil, ticks = 0 }
  local startedAt, sentAt, lastGrowthAt, lastAskedAt, lastPollAt, lastCount
  local rows, index, acc
  local known, lastReadAt -- rows the game holds, counted from its events between real reads
  run.trace = {}
  local function trace(text)
    local at = startedAt and env.now() - startedAt or 0
    run.trace[#run.trace + 1] = string.format("%+.1fs %s", at, text)
  end

  local function fail(message)
    run.state, run.message = "failed", message
    trace("failed: " .. message)
  end

  -- Is the game able to take a request now? Without a way to ask, it is.
  local function ready()
    if not env.ready then return true end
    local ok, answer = pcall(env.ready)
    return not ok or answer ~= false
  end

  local function send()
    sentAt = env.now()
    trace("asked the game")
    if not pcall(env.send) then
      fail("The auction house would not start a scan.")
      return false
    end
    return true
  end

  local function isRunning()
    return run.state == "waiting" or run.state == "receiving" or run.state == "reading"
  end

  --- Ask the game for the prices. False (and a reason) when a scan is running.
  function run:Request()
    if isRunning() then return false, "a scan is already running" end
    run.state, run.message, run.result, run.total, run.ticks = "waiting", nil, nil, nil, 0
    startedAt, sentAt, lastCount, rows, index = env.now(), nil, 0, nil, 1
    lastGrowthAt, lastAskedAt, lastPollAt = startedAt, startedAt, startedAt
    known, lastReadAt = nil, nil
    run.trace = {}
    trace("scan requested (game ready: " .. tostring(ready()) .. ")")
    if ready() and not send() then return false, run.message end
    return true
  end

  local function finish()
    run.result = acc:Finish()
    run.result.Rows = run.total
    run.state = "done"
    local st = run.result.stats
    run.message = st.items .. " items priced from " .. st.rows .. " rows"
    trace(string.format("done: %d rows used, %d unreadable", st.rows, st.bad or 0))
  end

  -- The game holds every row: they are read next, a few thousand a frame.
  local function startReading(minimum)
    rows = env.read()
    run.total = type(rows) == "table" and #rows or 0
    if run.total == 0 then fail("The auction house returned no prices.") return end
    if run.total < (minimum or 1) then
      fail("The list is too short to be the whole auction house (" .. run.total .. " rows).")
      return
    end
    run.state, index = "reading", 1
    acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER })
    trace("reading " .. run.total .. " rows")
  end

  --- The game holds a complete list that another addon asked for: read it as it is.
  function run:Capture()
    run.state, run.message, run.result, run.total, run.ticks, run.passive = "waiting", nil, nil, nil, 0, true
    startedAt, sentAt, lastCount = env.now(), env.now(), 0
    lastGrowthAt, lastAskedAt, lastPollAt = startedAt, startedAt, startedAt
    run.trace = {}
    trace("took the list another addon asked for")
    startReading(MIN_CAPTURE_ROWS)
  end

  local function count()
    local ok, current = pcall(env.read)
    return ok and type(current) == "table" and #current or 0
  end

  -- An update from the game (or a page that never came): ask for the next page, or start
  -- reading once the last one is in.
  local function next_page()
    local more = env.more()
    if more == nil then fail("This game cannot tell when the prices are all in.") return end
    lastAskedAt = env.now()
    if more then pcall(env.requestMore) else startReading() end
  end

  --- The game's AUCTION_HOUSE_BROWSE_RESULTS_UPDATED or _ADDED. Updates before the scan asked
  -- for anything are another addon's.
  -- @param added table|nil  the rows an _ADDED event brings; counted instead of reading the list
  function run:OnResults(added)
    if not sentAt then return end
    if run.state == "waiting" then
      run.state = "receiving"
      trace("the first rows arrived")
    elseif run.state ~= "receiving" then
      return
    end
    lastGrowthAt = env.now()
    -- A page that names its rows adds to what is known; any other update means the list may
    -- have been replaced, so the next look reads it.
    if type(added) == "table" and known then
      known = known + #added
      lastCount = known
    else
      known = nil
    end
    next_page()
  end

  --- Called every frame while a scan runs.
  function run:Tick()
    local now = env.now()
    if run.state == "waiting" then
      if not sentAt then
        if ready() or now - startedAt >= READY_WAIT_SECONDS then send() end
      elseif now - sentAt > ANSWER_TIMEOUT_SECONDS then
        fail(NO_ANSWER)
      end
    elseif run.state == "receiving" then
      if now - lastGrowthAt > STALL_SECONDS then
        fail(STALLED)
      elseif now - lastAskedAt >= RE_ASK_SECONDS then
        next_page() -- an update was missed
      elseif now - lastPollAt >= POLL_SECONDS then
        lastPollAt = now
        local held = known
        if not held or now - (lastReadAt or 0) >= RESYNC_SECONDS then
          held, lastReadAt = count(), now
        end
        if held < lastCount then fail(REPLACED) else lastCount, known = held, held end
      end
    elseif run.state == "reading" then
      run.ticks = run.ticks + 1
      local limit = env.maxRowsPerTick or MAX_ROWS_PER_TICK
      local started, done = env.clock(), 0
      while index <= run.total and done < limit and (done == 0 or env.clock() - started < FRAME_BUDGET_MS) do
        local row = rows[index]
        local key = type(row) == "table" and row.itemKey
        if type(key) == "table" then
          acc:Add(key.itemID, key.itemLevel, key.itemSuffix, row.minPrice, row.totalQuantity)
        else
          acc:Add(nil)
        end
        index, done = index + 1, done + 1
      end
      if index > run.total then finish() end
    end
  end

  --- How many rows the game has handed over so far (while waiting for them).
  function run:Received()
    if run.state ~= "receiving" then return 0 end
    return lastCount or 0
  end

  --- 0 to 1: the share of the expected rows received (an estimate, from the last scan's
  -- size when there is one), then the reading.
  function run:Progress()
    if run.state == "done" then return 1 end
    if run.state == "receiving" then
      local got = lastCount or 0
      local expected = math.max(tonumber(run.expected) or DEFAULT_EXPECTED_ROWS, got * 1.05)
      return RECEIVE_SHARE * got / expected
    end
    if run.state ~= "reading" or not run.total or run.total == 0 then return 0 end
    return RECEIVE_SHARE + (1 - RECEIVE_SHARE) * math.min(1, (index - 1) / run.total)
  end

  return run
end

--- The functions the scan uses, bound to the game. Each one is looked up when it is
-- called, so a missing function is a failed scan, not an error at load.
function MakeSpace.Scan.GameEnv()
  local function house() return C_AuctionHouse end
  local env = {}
  -- Every item, cheapest first, of every quality: one row per item (per item level and
  -- suffix for gear) with its lowest price and how many are listed.
  function env.send()
    local api = house()
    local filters = {}
    for _, name in ipairs({ "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality",
        "LegendaryQuality", "ArtifactQuality" }) do
      local value = Enum.AuctionHouseFilter and Enum.AuctionHouseFilter[name]
      if value ~= nil then filters[#filters + 1] = value end
    end
    api.SendBrowseQuery({
      searchString = "",
      sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } },
      filters = filters,
    })
  end
  -- Whether the game can take a request now (false for a moment after the window opens).
  function env.ready()
    local api = house()
    if api and api.IsThrottledMessageSystemReady then return api.IsThrottledMessageSystemReady() end
    return true
  end
  function env.read() return house().GetBrowseResults() end
  -- HasFullBrowseResults is true once every row has arrived.
  function env.more()
    local api = house()
    if not api.HasFullBrowseResults then return nil end
    return not api.HasFullBrowseResults()
  end
  function env.requestMore() house().RequestMoreBrowseResults() end
  function env.now() return GetTime() end
  function env.clock() return debugprofilestop() end
  return env
end

-- ---------------------------------------------------------------------------
-- Starting a scan from the auction house and keeping the result. The entry point
-- passes what the game says (see MakeSpace.lua); nothing here reads the game
-- except GameEnv.

local session = { ahOpen = false, house = "unknown", run = nil, handled = true,
                  queryFull = false, captured = true }
MakeSpace.Scan.Session = session

--- The auction house opened. `auctioneerFaction` is UnitFactionGroup("npc").
function MakeSpace.Scan.HouseOpened(auctioneerFaction, auctioneerKnown)
  session.ahOpen = true
  session.house = MakeSpace.Scan.HouseOf(auctioneerFaction, auctioneerKnown)
end

--- What happened in the last scan of this session, for the report.
function MakeSpace.Scan.TraceText()
  local run = session.run
  local text = (run and run.trace and #run.trace > 0) and table.concat(run.trace, "; ") or "no scan this session"
  if session.skipped then text = text .. "; the last list asked for was not taken: " .. session.skipped end
  return text
end

--- The auction house closed. A scan still running is lost: the list goes with it.
function MakeSpace.Scan.HouseClosed()
  session.ahOpen = false
  local run = session.run
  if run and (run.state == "waiting" or run.state == "receiving" or run.state == "reading") then
    run.state = "failed"
    run.message = "The auction house was closed before the scan finished."
  end
end

-- One sentence for every auction house a scan cannot be used from (the other side's, the
-- neutral one, one that cannot be identified). The player sees one auction house, so the
-- reason is where to go, never a description of the others.
local SCAN_ELSEWHERE = "This is not your faction's auction house, and prices differ between them. Scan in your faction's main city."

--- Why a scan cannot be used from the auction house that is open, or nil when it is the
-- player's own side's.
function MakeSpace.Scan.HouseReason(playerFaction)
  if session.house == "unknown" then
    return "Make Space could not identify this auction house. Close it and open it again."
  end
  if not MakeSpace.Scan.IsOwnHouse(session.house, playerFaction) then return SCAN_ELSEWHERE end
  return nil
end

--- Why a scan cannot start now, or nil when it can.
-- @param market string|nil  the player's market; when it has an unknown part a scan would be
--   filed where it can never be used, so none is started
function MakeSpace.Scan.CannotStartBecause(playerFaction, market)
  if type(market) == "string" and market:find("unknown", 1, true) then
    return "Make Space can't tell which kind of realm this is, so it can't use a scan."
  end
  if not session.ahOpen then
    return "Open the auction house first, then type /makespace scan."
  end
  local elsewhere = MakeSpace.Scan.HouseReason(playerFaction)
  if elsewhere then return elsewhere end
  local run = session.run
  if run and (run.state == "waiting" or run.state == "receiving" or run.state == "reading") then
    return "A scan is already running."
  end
  return nil
end

-- How many rows the last scan had, for the bar. Only a scan made the same way says: an
-- older scan counted listings (hundreds of thousands), which would hold the bar near zero.
local MIN_SENSIBLE_ROWS, MAX_SENSIBLE_ROWS = 1000, 200000
local function expectedRowsFrom(scan)
  local rows = scan and scan.method == MakeSpace.Scan.METHOD and tonumber(scan.Rows)
  if rows and rows >= MIN_SENSIBLE_ROWS and rows <= MAX_SENSIBLE_ROWS then return rows end
  return nil
end

--- Start a scan, if one can start.
-- @param deps table  playerFaction, say(text), env (defaults to the game's)
-- @return boolean started
function MakeSpace.Scan.Begin(deps)
  local why = MakeSpace.Scan.CannotStartBecause(deps.playerFaction, deps.market)
  if why then deps.say(why) return false end
  session.run = MakeSpace.Scan.NewRun(deps.env or MakeSpace.Scan.GameEnv())
  session.run.expected = expectedRowsFrom(MakeSpace.Scan.Stored(deps.db, deps.market, deps.playerFaction))
  -- The scan counts as running before it asks: the game may answer inside the call.
  session.handled = false
  local ok, reason = session.run:Request()
  if not ok then
    session.handled = true
    deps.say(reason or session.run.message or "The scan could not start.")
    return false
  end
  session.captured = true -- the list is ours: it is not taken a second time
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
    session.skipped = nil
    deps.say((run.passive and "Read the prices from the auction house: " or "Scan done: ") .. run.message .. ".")
    if deps.stored then deps.stored() end
  elseif run.state == "failed" then
    session.handled = true
    -- A list taken from another addon is not something the player asked for: its failure
    -- is in the trace, not in chat.
    if run.passive then session.skipped = tostring(run.message) else deps.say("Scan failed: " .. tostring(run.message)) end
  end
end

--- How far a running scan is, 0 to 1 (0 when none is running).
function MakeSpace.Scan.Progress()
  local run = session.run
  return run and run:Progress() or 0
end

--- How many rows a running scan has been handed so far, 0 when it is not receiving.
function MakeSpace.Scan.Received()
  local run = session.run
  return run and run.Received and run:Received() or 0
end

--- Where a running scan is: "waiting" for the first rows, "receiving" the rest,
-- "reading" what it has; nil when none is running.
function MakeSpace.Scan.Phase()
  local run = session.run
  if not run or session.handled then return nil end
  if run.state == "waiting" then return "waiting" end
  if run.state == "receiving" then return "receiving" end
  return "reading"
end

--- Is a scan running (so the entry point should call Tick every frame)?
function MakeSpace.Scan.IsRunning()
  local run = session.run
  return run ~= nil and not session.handled
end

-- A query asks for the whole auction house when it names nothing: no search text, no
-- category, no level limit, and no filter but the qualities (all of the five a player
-- lists, Poor to Epic, when it names any).
local REQUIRED_QUALITIES = { "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality" }
local ALL_QUALITIES = { "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality",
                        "LegendaryQuality", "ArtifactQuality" }

--- Does this browse query ask for every item? An addon's scan does; a search does not.
-- @return boolean, string|nil why not
function MakeSpace.Scan.IsFullQuery(query)
  if type(query) ~= "table" then return false, "no query to read" end
  if type(query.searchString) == "string" and query.searchString ~= "" then return false, "a search for a name" end
  if type(query.itemClassFilters) == "table" and #query.itemClassFilters > 0 then
    return false, "limited to some categories"
  end
  if (tonumber(query.minLevel) or 0) > 0 or (tonumber(query.maxLevel) or 0) > 0 then
    return false, "limited to some levels"
  end
  if type(query.filters) == "table" and #query.filters > 0 then
    local enum = Enum and Enum.AuctionHouseFilter or {}
    local quality, listed = {}, {}
    for _, name in ipairs(ALL_QUALITIES) do
      if enum[name] ~= nil then quality[enum[name]] = true end
    end
    for _, value in ipairs(query.filters) do
      if not quality[value] then return false, "limited by a filter" end
      listed[value] = true
    end
    for _, name in ipairs(REQUIRED_QUALITIES) do
      if enum[name] ~= nil and not listed[enum[name]] then return false, "limited to some qualities" end
    end
  end
  return true
end

--- The game was asked for a browse list (by anyone). From now on the next complete list is
-- the answer to this query, and is taken only if the query was for everything.
function MakeSpace.Scan.NoteQuery(query)
  local full, why = MakeSpace.Scan.IsFullQuery(query)
  session.queryFull, session.captured = full, false
  session.skipped = (not full) and ("the last query was " .. tostring(why)) or nil
end

--- The game holds a complete list that someone else asked for, and it was for everything:
-- read it as it is, quietly.
-- @param deps table|function  as for Tick, called only when a list is about to be taken
-- @return boolean taken
function MakeSpace.Scan.Capture(deps)
  if session.captured then return false end
  local env = (type(deps) == "table" and deps.env) or MakeSpace.Scan.GameEnv()
  -- Only a complete list is worth reading what the game says about the player.
  if env.more == nil or env.more() ~= false then return false end
  if not session.queryFull then
    -- Said in /makespace report: a complete list nobody told us the query of is left alone.
    session.skipped = session.skipped or "a complete list came, but the query that asked for it was not seen"
    return false
  end
  if type(deps) == "function" then deps = deps() end
  local why = MakeSpace.Scan.CannotStartBecause(deps.playerFaction, deps.market)
  if why then session.skipped = why return false end
  session.captured = true
  session.run = MakeSpace.Scan.NewRun(env)
  session.run:Capture()
  session.handled = false
  return true
end

--- The game's AUCTION_HOUSE_BROWSE_RESULTS_UPDATED and _ADDED: pages of our own scan, or
-- another addon's list that may now be complete.
-- @param deps table|function  what a capture needs (see Capture)
-- @param added table|nil  the rows an _ADDED event brings
function MakeSpace.Scan.OnResults(deps, added)
  local run = session.run
  if run and not session.handled and (run.state == "waiting" or run.state == "receiving") then
    run:OnResults(added)
    return
  end
  if deps then MakeSpace.Scan.Capture(deps) end
end

-- ---------------------------------------------------------------------------
-- The game side of /makespace scan.

local function read(call, ...)
  local ok, value = pcall(call, ...)
  return ok and value or nil
end

local function gameKey()
  local region = MakeSpace.Scan.RegionOf(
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

local watchFrame
local RESULT_EVENTS = { "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }

-- Every frame until the scan (ours or a list taken) is over.
local function tickUntilDone()
  watchFrame:SetScript("OnUpdate", function()
    MakeSpace.Scan.Tick(gameDeps)
    if not MakeSpace.Scan.IsRunning() then watchFrame:SetScript("OnUpdate", nil) end
  end)
end

--- Listen for the game's browse lists, and note every query anyone sends, so that a
-- complete list another addon asked for is read as it arrives. Called once at login.
-- @return boolean true when listening
function MakeSpace.Scan.Watch()
  if watchFrame then return true end
  if not CreateFrame then return false end
  watchFrame = CreateFrame("Frame")
  -- Listening comes first: the game may answer within the very call that asks, and an
  -- answer that comes before the handler is set is lost.
  watchFrame:SetScript("OnEvent", function(_, event, added)
    MakeSpace.Scan.OnResults(gameDeps, event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and added or nil)
    if MakeSpace.Scan.IsRunning() then tickUntilDone() end
  end)
  for _, event in ipairs(RESULT_EVENTS) do watchFrame:RegisterEvent(event) end
  if hooksecurefunc and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
    -- After the call, with the same arguments: it changes nothing for the game or the caller.
    -- pcall: it runs inside the other addon's call, and must never be the reason that fails.
    pcall(hooksecurefunc, C_AuctionHouse, "SendBrowseQuery", function(query) pcall(MakeSpace.Scan.NoteQuery, query) end)
  end
  return true
end

--- /makespace scan: start a scan and drive it every frame until it is done.
-- @return boolean started
function MakeSpace.Scan.StartFromGame()
  if not MakeSpace.Scan.Watch() then return false end
  if not MakeSpace.Scan.Begin(gameDeps()) then return false end
  tickUntilDone()
  return true
end

--- At the auction house: the one line of hint, when it is due (see ShouldHint).
function MakeSpace.Scan.MaybeHint()
  if not MakeSpaceAccountDB then return false end
  local market, faction = gameKey()
  local now = time()
  local scan, ageDays = MakeSpace.Scan.Usable(MakeSpaceAccountDB, market, faction, now)
  local ctx = {
    auctionator = MakeSpace.Live ~= nil and MakeSpace.Live.Api() ~= nil,
    ownHouse = MakeSpace.Scan.HouseReason(faction) == nil,
    knownMarket = not tostring(market):find("unknown", 1, true),
    usable = scan ~= nil,
    running = MakeSpace.Scan.IsRunning(),
    scanTime = scan and scan.time or nil,
    ageDays = scan and ageDays or nil,
  }
  local prefix = "|cff54de7d[Make Space]|r "
  if MakeSpace.Scan.ShouldHint(MakeSpaceAccountDB, ctx, now) then
    MakeSpace.Scan.HintShown(MakeSpaceAccountDB, now)
    print(prefix .. MakeSpace.Scan.HINT_TEXT)
    return true
  end
  local threshold = MakeSpace.Scan.AgeNudge(MakeSpaceAccountDB, ctx)
  if threshold then
    MakeSpace.Scan.NudgeShown(MakeSpaceAccountDB, ctx.scanTime, threshold)
    print(prefix .. MakeSpace.Scan.NudgeText(ctx.ageDays, ctx.auctionator))
    return true
  end
  return false
end
