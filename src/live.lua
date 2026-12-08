-- MakeSpace: fresh auction prices from the addons that record them.
--
-- MakeSpace ships a price snapshot, which is careful but old and covers only some
-- items. Auctionator records what the player's own auction house charges and how many
-- days ago it last saw each item. A price seen in the last few days is trusted as the
-- real price; anything older is ignored and the snapshot decides.
-- TradeSkillMaster gives its market value with no age. Someone who runs TSM wants its
-- prices, so they count as current. Which of the two is asked first is a setting
-- (/makespace prices); the other fills in when the first has nothing fresh, and the
-- shipped snapshot decides only when neither has a price.
--
-- Every call into another addon is guarded: a missing addon or function, or an error,
-- means "no live price".
MakeSpace = MakeSpace or {}
MakeSpace.Live = {}

local CALLER_ID = "MakeSpace"
local CACHE_SECONDS = 30
local priceCache = {}

--- A price counts as fresh when Auctionator saw the item at most this many days
-- ago. Auctionator counts whole days, so 3 means "today or the last 3 days".
MakeSpace.Live.MAX_AGE_DAYS = 3

--- Auctionator's public price API, or nil when it is not installed.
function MakeSpace.Live.Api()
  local auctionator = rawget(_G, "Auctionator")
  local api = auctionator and auctionator.API and auctionator.API.v1
  if api and api.GetAuctionPriceByItemLink and api.GetAuctionAgeByItemLink then
    return api
  end
  return nil
end

--- A price older than MAX_AGE_DAYS is not used to judge, but up to this old it still
-- tells that an item is cheap: it only ever drops a "may sell at auction" hint.
MakeSpace.Live.MAX_STALE_DAYS = 14

--- TradeSkillMaster's price source for one item: its market value, which weighs many
-- scans and leaves lone listings out, so it is steady by nature. Its data comes from
-- the TSM desktop app and there is no public way to ask how old it is (checked in
-- TSM 4.15.10); TSM itself tells its user when the app has not synced.
MakeSpace.Live.TSM_SOURCE = "DBMarket"

--- The source asked first: "auctionator" (the default) or "tsm", from the options panel
-- or /makespace prices.
function MakeSpace.Live.PriceSource()
  -- The settings module always answers a valid choice; "auctionator" is the
  -- default for the odd place it is not loaded.
  if not MakeSpace.Settings then return "auctionator" end
  return MakeSpace.Settings.Get("priceSource")
end

--- TradeSkillMaster's public API, or nil when it is not installed.
function MakeSpace.Live.TsmApi()
  local tsm = rawget(_G, "TSM_API")
  -- rawget: a TSM_API that raises an error for a name it lacks must not break a scan
  if type(tsm) == "table" and type(rawget(tsm, "GetCustomPriceValue")) == "function" then
    return tsm
  end
  return nil
end

-- An addon only "covers" the player's prices when it has seen a fair share of the
-- commonly listed items lately: having it installed says nothing about its data.
local COVERAGE_SAMPLE = 40
local COVERED_SHARE = 0.5

--- Evenly spread item ids out of a price table, for asking an addon about.
-- @return table list of up to `count` ids, ascending
function MakeSpace.Live.SampleIds(prices, count)
  local ids = {}
  for id in pairs(prices or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  local wanted = count or COVERAGE_SAMPLE
  if #ids <= wanted then return ids end
  local sample, step = {}, #ids / wanted
  for i = 0, wanted - 1 do sample[#sample + 1] = ids[math.floor(i * step) + 1] end
  return sample
end

--- The share of these items Auctionator has a price for, seen in the last few days.
-- @param ids table  item ids
-- @param api table|nil  Auctionator's API (defaults to the installed one)
-- @return number 0 to 1
function MakeSpace.Live.AuctionatorCoverage(ids, api)
  api = api or MakeSpace.Live.Api()
  if not api or not ids or #ids == 0 then return 0 end
  local fresh = 0
  for _, id in ipairs(ids) do
    local link = "|cffffffff|Hitem:" .. id .. ":::::::::::::|h[x]|h|r"
    local priceOk, price = pcall(api.GetAuctionPriceByItemLink, CALLER_ID, link)
    local ageOk, age = pcall(api.GetAuctionAgeByItemLink, CALLER_ID, link)
    if priceOk and ageOk and type(price) == "number" and price > 0
        and type(age) == "number" and age >= 0 and age <= MakeSpace.Live.MAX_AGE_DAYS then
      fresh = fresh + 1
    end
  end
  return fresh / #ids
end

--- Does a price addon give this player prices, so that a scan of their own adds little?
-- TradeSkillMaster does when it is there (its data comes from its app); Auctionator
-- does when it has seen at least half of a spread of common items in the last days.
function MakeSpace.Live.GivesPrices(sampleIds, tsm, api)
  if tsm == nil then tsm = MakeSpace.Live.TsmApi() end
  if tsm then return true end
  return MakeSpace.Live.AuctionatorCoverage(sampleIds, api) >= COVERED_SHARE
end

--- The addons that can give a price, by name, for /makespace status.
-- @return table list of names
function MakeSpace.Live.SourceNames()
  local names = {}
  if MakeSpace.Live.Api() then names[#names + 1] = "Auctionator" end
  if MakeSpace.Live.TsmApi() then names[#names + 1] = "TradeSkillMaster" end
  return names
end

local AUCTIONATOR_NOTE = "seen in the last " .. MakeSpace.Live.MAX_AGE_DAYS .. " days"
local TSM_NOTE = "its data has no age, so it counts as current"

--- The /makespace status line for live prices.
function MakeSpace.Live.StatusLine()
  local auctionator = MakeSpace.Live.Api() and ("Auctionator (" .. AUCTIONATOR_NOTE .. ")")
  local tsm = MakeSpace.Live.TsmApi() and ("TradeSkillMaster (" .. TSM_NOTE .. ")")
  if not auctionator and not tsm then
    return "none found (Auctionator or TradeSkillMaster), using the price snapshot only"
  end
  if not (auctionator and tsm) then return (((auctionator or tsm):gsub(" %(", " found (", 1))) end
  local first, second = auctionator, tsm
  if MakeSpace.Live.PriceSource() == "tsm" then first, second = tsm, auctionator end
  return (first:gsub(" %(", " first (", 1)) .. ", then " .. second
end

--- Auctionator's recorded days for this item, newest first, or nil when they cannot be
-- read. Each entry is { day, low, high }: the lowest and highest "lowest price" seen
-- that day (copper). Reads Auctionator's internals, so every step is guarded.
function MakeSpace.Live.History(item, auctionator)
  auctionator = auctionator or rawget(_G, "Auctionator")
  if type(auctionator) ~= "table" or not item or not item.link then return nil end
  local ok, days = pcall(function()
    local db, util = auctionator.Database, auctionator.Utilities
    if not (db and db.GetPrice and db.GetPriceHistory and util and util.DBKeyFromLink) then return nil end
    local keys
    util.DBKeyFromLink(item.link, function(found) keys = found end)
    if type(keys) == "string" then keys = { keys } end
    if type(keys) ~= "table" then return nil end
    local key
    for _, candidate in ipairs(keys) do
      if db:GetPrice(candidate) ~= nil then key = candidate break end
    end
    if not key then return nil end
    local found = {}
    for _, entry in ipairs(db:GetPriceHistory(key)) do
      local day, high = tonumber(entry.rawDay), entry.maxSeen
      if day and type(high) == "number" then
        found[#found + 1] = { day = day, high = high,
          low = type(entry.minSeen) == "number" and entry.minSeen or high }
      end
    end
    table.sort(found, function(x, y) return x.day > y.day end)
    return found
  end)
  if ok and type(days) == "table" and #days > 0 then return days end
  return nil
end

--- The readings behind a live price: Auctionator's current price and the lowest
-- and highest reading of each recent day, newest first.
-- @return table list of copper values (empty when the history cannot be read)
function MakeSpace.Live.Samples(item, price, auctionator)
  local samples = { price }
  local days = MakeSpace.Live.History(item, auctionator)
  if days then
    local newest = days[1].day
    for _, d in ipairs(days) do
      if d.day >= newest - (MakeSpace.Live.MAX_AGE_DAYS - 1) then
        samples[#samples + 1] = d.low
        if d.high ~= d.low then samples[#samples + 1] = d.high end
      end
    end
  end
  return samples
end

local function median(values)
  local sorted = {}
  for i = 1, #values do sorted[i] = values[i] end
  table.sort(sorted)
  local n = #sorted
  if n % 2 == 1 then return sorted[(n + 1) / 2] end
  return (sorted[n / 2] + sorted[n / 2 + 1]) / 2
end

--- The typical price among some readings, with hopeful highs left out: a reading above
-- `factor` times the median is one lone listing (the cheap ones sold out), not the
-- market. Fewer than 3 readings drop nothing (a median of one or two says nothing);
-- the lowest is then the price.
-- @param samples table  copper values
-- @param factor number  how far above the median a reading may be
-- @return number|nil copper
function MakeSpace.Live.Typical(samples, factor)
  if #samples == 0 then return nil end
  if #samples < 3 then
    local lowest = samples[1]
    for i = 2, #samples do if samples[i] < lowest then lowest = samples[i] end end
    return lowest
  end
  local limit = median(samples) * factor
  local kept = {}
  for i = 1, #samples do
    if samples[i] <= limit then kept[#kept + 1] = samples[i] end
  end
  return math.floor(median(kept))
end

--- Whether the recent days agree on the price: at least two recorded days in the last 3,
-- and the dearest reading no more than a quarter above the cheapest. A one-off lowball is
-- a single day or a wide range; a price several days agree on is the market's own, even
-- when it differs from the snapshot (realms differ).
function MakeSpace.Live.IsSteady(item, auctionator)
  local days = MakeSpace.Live.History(item, auctionator)
  if not days then return false end
  local newest, count, lowest, highest = days[1].day, 0, nil, nil
  for _, d in ipairs(days) do
    if d.day >= newest - (MakeSpace.Live.MAX_AGE_DAYS - 1) then
      count = count + 1
      if not lowest or d.low < lowest then lowest = d.low end
      if not highest or d.high > highest then highest = d.high end
    end
  end
  return count >= 2 and lowest > 0 and highest <= lowest * 1.25
end

--- The fresh auction price in copper for one item, and its age in days, or nil. Also,
-- when the newest price is too old to judge by, that stale price and its age. Soulbound
-- items cannot be sold at auction, so they never get one.
-- @param item table  needs link and isBound (and id, for TradeSkillMaster)
-- @param api  table|nil  Auctionator's API, for tests; defaults to the real one
-- @param auctionator table|nil  Auctionator itself, for tests
-- @param tsm table|nil  TradeSkillMaster's API, for tests; defaults to the real one
function MakeSpace.Live.FreshPrice(item, api, auctionator, tsm)
  if not item or not item.link or item.isBound then return nil end
  local injected = api ~= nil or auctionator ~= nil or tsm ~= nil
  api = api or MakeSpace.Live.Api()
  tsm = tsm or (not injected and MakeSpace.Live.TsmApi()) or nil
  if not api and not tsm then return nil end

  -- Reading Auctionator's history is not free and a bag scan asks for every
  -- slot, so answers are kept briefly. Its data only changes at the auction house.
  local now = GetTime and GetTime() or nil
  local cached = not injected and now and priceCache[item.link]
  if cached and now - cached.at < CACHE_SECONDS then
    return cached.price, cached.age, cached.steady, cached.stale, cached.staleAge, cached.source
  end
  local price, age, steady, stale, staleAge, source = MakeSpace.Live.ReadSources(item, api, auctionator, tsm)
  if not injected and now then
    priceCache[item.link] = { at = now, price = price, age = age, steady = steady,
                              stale = stale, staleAge = staleAge, source = source }
  end
  return price, age, steady, stale, staleAge, source
end

--- Ask the sources in the order of the setting: the first fresh price wins. An old
-- Auctionator price is handed back apart when nothing fresh was found.
-- @return price, age, steady, stalePrice, staleAge, source ("auctionator" or "tsm")
function MakeSpace.Live.ReadSources(item, api, auctionator, tsm)
  local stale, staleAge
  local order = { "auctionator", "tsm" }
  if MakeSpace.Live.PriceSource() == "tsm" then order = { "tsm", "auctionator" } end
  for _, name in ipairs(order) do
    if name == "auctionator" and api then
      local price, age, steady, oldPrice, oldAge = MakeSpace.Live.ReadPrice(item, api, auctionator)
      if price then return price, age, steady, nil, nil, "auctionator" end
      stale, staleAge = oldPrice, oldAge
    elseif name == "tsm" and tsm then
      local price = MakeSpace.Live.ReadTsm(item, tsm)
      if price then return price, 0, true, nil, nil, "tsm" end
    end
  end
  return nil, nil, nil, stale, staleAge, nil
end

--- TradeSkillMaster's market value for an item, in copper, or nil. Items that come in
-- versions (random suffixes) are left out: TSM's price for "i:id" is for the base item.
function MakeSpace.Live.ReadTsm(item, tsm)
  if not (tsm and type(item.id) == "number") or item.bonusKey then return nil end
  local ok, price = pcall(tsm.GetCustomPriceValue, MakeSpace.Live.TSM_SOURCE, "i:" .. item.id)
  if not ok or type(price) ~= "number" or price <= 0 then return nil end
  return price
end

--- What TradeSkillMaster reports for an item, for /makespace why.
-- @return string one line
function MakeSpace.Live.DescribeTsm(item, tsm)
  if not tsm then return "TradeSkillMaster: not found" end
  local price = MakeSpace.Live.ReadTsm(item, tsm)
  if not price then return "TradeSkillMaster says: no usable price (" .. MakeSpace.Live.TSM_SOURCE .. ")" end
  return "TradeSkillMaster says: " .. MakeSpace.Live.TSM_SOURCE .. " " .. price
      .. " copper, no age, counted as current"
end

--- Forget kept prices (a test hook, and used when Auctionator's data may have changed).
function MakeSpace.Live.ClearCache() priceCache = {} end

--- The uncached read behind FreshPrice.
function MakeSpace.Live.ReadPrice(item, api, auctionator)

  -- Auctionator falls back to a price saved under another version of the item
  -- when it has none for this one; only prices for this item itself count.
  if api.IsAuctionDataExactByItemLink then
    local exactOk, exact = pcall(api.IsAuctionDataExactByItemLink, CALLER_ID, item.link)
    if exactOk and exact == false then return nil end
  end

  local ok, price = pcall(api.GetAuctionPriceByItemLink, CALLER_ID, item.link)
  if not ok or type(price) ~= "number" or price <= 0 then return nil end

  local ageOk, age = pcall(api.GetAuctionAgeByItemLink, CALLER_ID, item.link)
  if not ageOk or type(age) ~= "number" or age < 0 or age > MakeSpace.Live.MAX_STALE_DAYS then
    return nil
  end
  -- Typical, not highest: a lone overpriced listing never lifts the price.
  local factor = MakeSpace.Curves.OutlierFactor(MakeSpace.Curves.TypeOf(item))
  local typical = MakeSpace.Live.Typical(MakeSpace.Live.Samples(item, price, auctionator), factor)
  if typical and typical > 0 then price = typical end
  -- Too old to judge by: handed back apart, as the stale price and its age.
  if age > MakeSpace.Live.MAX_AGE_DAYS then return nil, nil, nil, price, age end
  return price, age, MakeSpace.Live.IsSteady(item, auctionator)
end

--- What Auctionator reports for an item, unfiltered, for /makespace why.
-- @return string one line
function MakeSpace.Live.Describe(item, api)
  api = api or MakeSpace.Live.Api()
  if not api then return "Auctionator: not found" end
  if not item or not item.link then return "Auctionator: no item link" end
  local function ask(fn)
    if not fn then return "n/a" end
    local ok, value = pcall(fn, CALLER_ID, item.link)
    if not ok then return "error" end
    return tostring(value)
  end
  return "Auctionator says: price " .. ask(api.GetAuctionPriceByItemLink) .. " copper, last seen "
      .. ask(api.GetAuctionAgeByItemLink) .. " days ago, exact item "
      .. ask(api.IsAuctionDataExactByItemLink)
      .. ", typical over the last days " .. tostring(MakeSpace.Live.Typical(
          MakeSpace.Live.Samples(item, tonumber((select(2, pcall(api.GetAuctionPriceByItemLink, CALLER_ID, item.link)))) or 0, nil),
          MakeSpace.Curves.OutlierFactor(MakeSpace.Curves.TypeOf(item))))
      .. " copper (readings above " .. MakeSpace.Curves.OutlierFactor(MakeSpace.Curves.TypeOf(item))
      .. "x the median are left out; " .. MakeSpace.Curves.TypeOf(item) .. ")"
      .. (MakeSpace.Live.IsSteady(item) and ", steady over the last days" or "")
      .. (item.bonusKey and "; versioned item: Auctionator cannot tell versions apart, so this is the cheapest version's price" or "")
      .. MakeSpace.Live.HistoryText(item)
end

--- The recorded days as text for /makespace why: "day 2505: 3s-5s, day 2504: ...".
function MakeSpace.Live.HistoryText(item, auctionator)
  local days = MakeSpace.Live.History(item, auctionator)
  if not days then return "" end
  local parts = {}
  for i = 1, math.min(#days, 5) do
    local d = days[i]
    parts[#parts + 1] = "day " .. d.day .. ": " .. MakeSpace.Verdict.FormatMoney(d.low)
        .. (d.high ~= d.low and (" to " .. MakeSpace.Verdict.FormatMoney(d.high)) or "")
  end
  return "\n  Auctionator history: " .. table.concat(parts, ", ")
end
