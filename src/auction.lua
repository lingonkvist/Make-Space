-- MakeSpace: what the auction house pays for an item, as the verdict reads it.
-- Pure, like the verdict (it reads the price tables in MakeSpace.Data, never the game).
-- Joins the limit curves (src/curves.lua), live prices (src/live.lua) and the player's own
-- scan (src/scan.lua) into one answer per item:
--   CeilingFor, ScanCeilingFor, LiveCeiling, LiveFloor
--                 the price to judge by and where it came from (the sources are listed
--                 below), and the parts it is made of
--   SellLimit     the most it may pay and still read as "just vendor it"
--   Blocker       why a green must not stand (auction pays more)
--   PriceLine, SteadyPriceLine, PriceNote
--                 the tooltip line for a hint that suggests the auction house
--   SlotValueIfKnown, SaleValue   what a stack or one item fetches
--   SteadyValue   what one item fetches for weighing loot against junk, trusting
--                 only a live price that has held steady
--   PriceSourceOf, TallySources   which source an item is priced from, and how many items
--                 each covers, for the tab
--   BonusKey, VersionKey, IsVersioned   telling the versions of one item apart
--   IsTradeable, AddonShowsPrice, PricesMissing, MISSING_PRICES_REASON, PRICE_CAP_COPPER
--
-- Where a ceiling comes from (its "source"):
--   live      a fresh price from Auctionator or TradeSkillMaster
--   version   the scan's price for this very version of a random-suffix item
--   versions  the dearest listed version, when the scan has none for this one
--   scan      the scan's price for the whole item
--   lone      one unit listed: what one seller asks (it can keep a green away, never give one)
--   overcap   over PRICE_CAP_COPPER: no number, read as at least the cap
--   suspect   far under the vendor price: a bait listing, it judges nothing
--   unknown   a version the scan does not price (it may be the dear one)
--   none      the scan does not list the item at all
-- (PriceNote also takes "floor": Auctionator's price as the least a version fetches.)

MakeSpace = MakeSpace or {}
MakeSpace.Auction = {}

MakeSpace.Auction.MISSING_PRICES_REASON =
    "no recent auction prices (scan the auction house, or use Auctionator or TradeSkillMaster)"

-- An item whose lowest price is over this has no price of its own in the scan, only a mark
-- (see Scan.NewAccumulator): it is dear, so a green never stands on it.
local PRICE_CAP_COPPER = 50000
MakeSpace.Auction.PRICE_CAP_COPPER = PRICE_CAP_COPPER

-- bindType values from GetItemInfo.
local BIND_ON_PICKUP = 1
local BIND_QUEST = 4

-- Can this be listed at the auction house? Not once it is soulbound or bound to
-- a quest.
local function isTradeable(item)
  return not (item.isBound or item.bindType == BIND_ON_PICKUP or item.bindType == BIND_QUEST)
end

--- The most the auction may pay for this item and still read as "just vendor it". Stackables
-- are sold by the stack, gear one at a time, the rest in thin markets: src/curves.lua holds
-- the configuration of each kind and the limit curves.
local function sellLimit(item, source, state)
  return MakeSpace.Curves.Limit(item.sellPrice or 0, source, MakeSpace.Curves.TypeOf(item),
      state and state.priceAgeDays)
end

--- The bonus ids of an item link as "12744" or "12727-12800" (sorted), or nil
-- when it has none or the link is not in the shape we expect. Links read
-- itemID:enchant:gem1..gem4:suffix:unique:linkLevel:spec:modifiersMask:context:
-- numBonusIDs:bonus1... so the count is the 13th field.
local BONUS_COUNT_FIELD = 13
local function bonusKey(link)
  if type(link) ~= "string" then return nil end
  local body = link:match("item:([^|]*)")
  if not body then return nil end
  local fields, position = {}, 1
  while true do
    local colon = body:find(":", position, true)
    fields[#fields + 1] = body:sub(position, colon and colon - 1 or #body)
    if not colon then break end
    position = colon + 1
  end
  local count = tonumber(fields[BONUS_COUNT_FIELD])
  if not count or count < 1 then return nil end
  local ids = {}
  for i = 1, count do
    local id = tonumber(fields[BONUS_COUNT_FIELD + i])
    if not id then return nil end
    ids[#ids + 1] = id
  end
  table.sort(ids)
  return table.concat(ids, "-")
end

--- The key of one version of an item as the auction house lists it: gear comes in one row
-- per item level and suffix. The game's item key gives both for a row of the scan and for
-- an item in the bags, so the two are matched on this.
local function versionKey(itemLevel, itemSuffix)
  return tostring(tonumber(itemLevel) or 0) .. ":" .. tostring(tonumber(itemSuffix) or 0)
end

--- Does this item come in versions with their own prices (random-suffix gear, or anything
-- the scan lists more than once)? Auctionator answers for the exact item link and may know
-- a version's own price, but it is not known to hold one for every version, and
-- TradeSkillMaster files every version under one key. So a price from either only works as
-- a floor here, and the scan's price for the player's version judges.
local function isVersioned(item)
  if item.bonusKey then return true end
  local suffix = item.versionKey and tonumber(item.versionKey:match(":(-?%d+)$"))
  if suffix and suffix ~= 0 then return true end
  local variants = MakeSpace.Data and MakeSpace.Data.AuctionVariantCeiling
  return variants ~= nil and variants[item.id] ~= nil
end

-- A lowest price this far under the vendor price is not a market, it is a bait listing or
-- a mistake: nobody sells for less than half of what a vendor pays. It judges nothing.
-- (In a real scan no lowest price was under two thirds of the vendor price.)
local SUSPECT_FRACTION = 0.5

--- The auction ceiling for this very item, from the scan alone. Random-suffix gear is one
-- item id with very different prices, so when the data lists versions only the player's
-- own counts: a version with no price gives nothing (it may be the rare, expensive one),
-- never the item's price.
-- @return number|nil ceiling, string source (see the list at the top)
local function scanCeilingFor(item)
  local data = MakeSpace.Data or {}
  local vendor = item.sellPrice or 0
  local function trusted(price) return not (vendor > 0 and price < vendor * SUSPECT_FRACTION) end
  local versions = data.AuctionVariantCeiling and data.AuctionVariantCeiling[item.id]
  if versions then
    local own = item.versionKey and versions[item.versionKey]
    if own and not trusted(own) then return nil, "suspect" end
    if own then return own, "version" end
    return nil, "unknown"
  end
  local prices = data.AuctionPriceCeiling
  local price = prices and prices[item.id]
  if price and not trusted(price) then return nil, "suspect" end
  if price then return price, "scan" end
  local lone = data.AuctionLone and data.AuctionLone[item.id]
  if lone and not trusted(lone) then return nil, "suspect" end
  if lone then return lone, "lone" end
  if data.AuctionAboveCap and data.AuctionAboveCap[item.id] then return PRICE_CAP_COPPER, "overcap" end
  return nil, "none"
end

--- The player has no recent scan: with no live price either, nothing is known about what
-- a tradeable item sells for, so none is called safe (see `Scan.UseOwnPrices`).
local function pricesMissing()
  return MakeSpace.Data ~= nil and MakeSpace.Data.AuctionPricesMissing == true
end

-- A fresh price from Auctionator or TSM (item.livePrice, set only when it saw the item in
-- the last few days). It is the lowest listing, so one cheap listing can make an item look
-- worth less than it is: a live price far below the player's own scan is not trusted,
-- unless several days agree on it, and the scan decides.
local LIVE_LOWBALL_FRACTION = 0.5
local LOWBALL_CHECKED = { scan = true, lone = true, overcap = true }

--- The live price to use for this item, or nil, and a note for /makespace why when it is far
-- below the scan: said when the price is ignored, and when it is trusted all the same.
-- A versioned item has no live price to judge by, but its price is still a floor (LiveFloor).
-- @param scanned, scannedSource  the scan's ceiling for the item, when already known
-- @return number|nil price, string|nil note
local function liveCeiling(item, scanned, scannedSource)
  local live = item.livePrice
  if type(live) ~= "number" or live <= 0 then return nil end
  if isVersioned(item) then return live end
  if scannedSource == nil then scanned, scannedSource = scanCeilingFor(item) end
  if scanned and LOWBALL_CHECKED[scannedSource] and live < scanned * LIVE_LOWBALL_FRACTION then
    local money = MakeSpace.Verdict.FormatMoney
    local far = "live price " .. money(live) .. " is far below your scan (" .. money(scanned) .. ")"
    if item.liveSteady then return live, far .. " but steady over the last days, so it is trusted" end
    return nil, far .. ", so it may be a lowball and is ignored"
  end
  return live
end

--- Auctionator's or TSM's fresh price, as it is. For a version the scan has no price for it
-- may be another version's (the cheapest, as TSM gives), so it is taken as a floor: that is
-- enough to say "it may fetch more at auction", though the dearest version's price is not
-- (it belongs to another version). It need not be steady: the hint only says "look".
-- @return number|nil copper
local function liveFloor(item)
  local live = item.livePrice
  if type(live) == "number" and live > 0 then return live end
  return nil
end

--- Does a price addon (Auctionator or TradeSkillMaster) have a reading for this item,
-- fresh or old? Its tooltip lines show that reading whatever number Make Space judged by,
-- so a price repeated under the hint adds nothing.
local function addonShowsPrice(item)
  return type(item.livePrice) == "number" or type(item.stalePrice) == "number"
end

-- Versions the scan must list before the dearest of them stands in for a version it has no
-- price for. A handful of listed versions means the market was seen well; a single one
-- proves nothing about the rest.
local MIN_LISTED_VERSIONS = 3

--- The dearest listed version of a random-suffix item, for when the scan has no price for
-- the player's version (it needs 2 listings of its own). Most such items cost about the
-- same in every version, and the dearest keeps a green away when it is dear.
-- @return number|nil
local function dearestVersionCeiling(item)
  local data = MakeSpace.Data or {}
  local versions = data.AuctionVariantCeiling and data.AuctionVariantCeiling[item.id]
  if not versions then return nil end
  local count, dearest = 0, 0
  for _, price in pairs(versions) do
    count = count + 1
    if price > dearest then dearest = price end
  end
  if count < MIN_LISTED_VERSIONS or dearest <= 0 then return nil end
  return dearest
end

-- @return number|nil ceiling, string source (see the list at the top)
local function ceilingFor(item)
  local stored, source = scanCeilingFor(item)
  if source == "unknown" then
    local dearest = dearestVersionCeiling(item)
    if dearest then stored, source = dearest, "versions" end
  end
  if isVersioned(item) then return stored, source end
  local live = liveCeiling(item, stored, source)
  if live then return live, "live" end
  return stored, source
end

--- Where the price Make Space judges this item by comes from: "auctionator" or "tsm" (a
-- fresh price from the addon), "scan" (your own scan, in any of its forms), or "none".
-- Items that cannot be listed have no auction price to speak of: nil.
local function priceSourceOf(item)
  if not isTradeable(item) then return nil end
  local ceiling, source = ceilingFor(item)
  if not ceiling then return "none" end
  if source == "live" then return item.liveSource == "tsm" and "tsm" or "auctionator" end
  return "scan"
end

--- How many different tradable items come from each source, for the tab.
-- @param items table  list of items as the scanner gathers them
-- @return table { auctionator = n, tsm = n, scan = n, none = n }
local function tallySources(items)
  local counts = { auctionator = 0, tsm = 0, scan = 0, none = 0 }
  local seen = {}
  for _, item in ipairs(items) do
    local key = tostring(item.id) .. ":" .. tostring(item.versionKey or item.bonusKey)
    if not seen[key] then
      seen[key] = true
      local source = priceSourceOf(item)
      if source then counts[source] = counts[source] + 1 end
    end
  end
  return counts
end

--- What one of this item fetches when sold the better way, careful about the
-- auction side so that a loot decision never leans on a price that is too high.
-- Used to weigh loot against the junk it would replace.
-- @return number copper per item (the vendor price at least)
local function saleValue(item)
  local vendor = item.sellPrice or 0
  if not isTradeable(item) then return vendor end
  local ceiling, source = ceilingFor(item)
  if not ceiling or source == "unknown" or source == "lone" then return vendor end
  -- Careful: a version is valued at no more than the cheap end of what it may fetch.
  return math.max(vendor, math.floor(MakeSpace.Curves.SaleValue(ceiling, source, MakeSpace.Curves.TypeOf(item))))
end

--- What one item is worth when loot is weighed against the junk it would replace:
-- the vendor price, or more when Auctionator has a fresh price that the recent days
-- agree on (see Live.IsSteady), after the auction cut. A scanned price, a lone
-- reading or a versioned item never counts, so the value is never the optimistic
-- side of a guess.
-- @return number copper per item
local function steadyValue(item)
  local vendor = item.sellPrice or 0
  if not isTradeable(item) or isVersioned(item) then return vendor end
  if not (item.livePrice and item.liveSteady) then return vendor end
  local net = math.floor(MakeSpace.Curves.SaleValue(item.livePrice, "live", MakeSpace.Curves.TypeOf(item)))
  return math.max(vendor, net)
end

--- "Vendor 5c, auction about 8s": the real prices, not the rounded ones.
-- The auction side is a guess, so it is shown in whole silver. Under 10s it rounds to
-- the nearest silver (1s 3c is "1s"); from 10s up it rounds up so a dear item is never
-- undersold. Under a silver the copper stays.
local COPPER_PER_SILVER = 100
local ROUND_UP_FROM = 10 * COPPER_PER_SILVER
local function roundToSilver(copper)
  if copper < COPPER_PER_SILVER then return copper end
  local silver = copper / COPPER_PER_SILVER
  if copper < ROUND_UP_FROM then silver = math.floor(silver + 0.5) else silver = math.ceil(silver) end
  return silver * COPPER_PER_SILVER
end

local function priceNote(item, ceiling, source)
  local money = MakeSpace.Verdict.FormatMoney
  -- A live price is the real price now ("about"), and so is the player's own scan; a
  -- version's price is the pricey end ("up to").
  local approx = (source == "live" or source == "scan") and "about " or source == "overcap" and "over "
      or source == "lone" and "listed at " or source == "floor" and "from " or "up to "
  -- A floor is a lowest price, so it is rounded down.
  if source == "floor" then
    ceiling = ceiling < COPPER_PER_SILVER and ceiling or math.floor(ceiling / COPPER_PER_SILVER) * COPPER_PER_SILVER
  end
  local vendor = item.sellPrice or 0
  local vendorText = vendor > 0 and ("vendor " .. money(vendor)) or "no vendor price"
  return vendorText:sub(1, 1):upper() .. vendorText:sub(2) .. ", auction " .. approx .. money(roundToSilver(ceiling))
end

--- The dearest price Auctionator has shown for this item, however old or
-- unconfirmed. It is never trusted to say an item is cheap, but it is enough to
-- say it might not be: a green waits for a price that may be high, even when
-- that price is a week old or the scan has nothing to back it.
local function dearestReading(item)
  local reading
  for _, price in ipairs({ item.livePrice or 0, item.stalePrice or 0 }) do
    if type(price) == "number" and price > (reading or 0) then reading = price end
  end
  return reading
end

--- Why a green on a vendor-trash item must not stand: the auction may pay more than a
-- vendor. Only for tradeable items. With no price in the data nobody lists it often
-- enough to matter, so the green stands; a version the data does not know (it may be
-- the pricey one) is silenced, as in the sell rule.
-- @return string|nil the reason it is blocked, for /makespace why
-- @return string|nil a short "Vendor 5c, auction about 8s" for the tooltip, only when
--   the block is about the price (not an unknown version or market)
local function blocker(item, state)
  if not isTradeable(item) then return nil end
  local ceiling, source = ceilingFor(item)
  if source ~= "live" and pricesMissing() then return MakeSpace.Auction.MISSING_PRICES_REASON end
  if source == "unknown" then
    return "this version may sell for more at auction"
  end
  if source == "suspect" then
    return "its lowest auction price is far under the vendor price, so it may be a lowball"
  end
  -- A reading the price rules did not trust (older than a few days, or not
  -- backed by the scan) still blocks when it is high, never when it is low.
  local reading = dearestReading(item)
  if reading and (not ceiling or reading > ceiling)
      and reading > sellLimit(item, "live", state) then
    ceiling, source = reading, "live"
  end
  if not ceiling or ceiling <= sellLimit(item, source, state) then return nil end
  -- The same facts for the tooltip, which tells the player why there is no dot.
  local note = priceNote(item, ceiling, source)
  return "it may be worth more at auction (" .. note:sub(1, 1):lower() .. note:sub(2) .. ")", note
end

-- Under this a stack is not worth the trip to the auction house, whatever a
-- vendor pays: a reagent that lists for a couple of copper is vendor trash.
local MIN_LISTING_PER_ITEM = 50

--- An old Auctionator price (too old to judge a green by) that is still clearly
-- under the listing limit, even raised for its age: the item is cheap, so the
-- hint to auction it can go, and its price is shown in place of the scan's. It stands in
-- for the scan only when it is the newer of the two, or the scan does not list the item.
-- Never gives a green by itself, and never unblocks one: `blocker` only lets an old
-- reading raise the price, whatever its age.
local function staleSaysCheap(item, state)
  local price = item.stalePrice
  if type(price) ~= "number" or price <= 0 then return false end
  local scanAge = state and state.priceAgeDays
  if scanAge and (item.staleAge or math.huge) >= scanAge and scanCeilingFor(item) then return false end
  local kind = MakeSpace.Curves.TypeOf(item)
  local raised = price * MakeSpace.Curves.Uncertainty("item", kind, item.staleAge)
  return raised <= sellLimit(item, "live", state)
end

--- The price line for a hint that suggests the auction house. It shows only when the
-- auction is worth it: at least the listing floor and clearly above what the sell
-- check allows over a vendor. A price that is known but not worth it returns nothing
-- and says so, so the hint can stop suggesting the auction. Never blocks anything.
-- @return string|nil the price line
-- @return boolean true when the price is known and not worth listing
-- @return boolean|nil true when the line is Auctionator's own number, which its
--   tooltip already shows
local function priceLine(item, state)
  if not isTradeable(item) then return nil end
  local ceiling, source = ceilingFor(item)
  -- Your own auction house's old reading beats the scan's price:
  -- show it, and say the auction is not worth it.
  if source ~= "live" and staleSaysCheap(item, state) then
    return priceNote(item, item.stalePrice, "live"), true, true
  end
  -- The same high reading that blocks a green is shown as the price.
  local reading = dearestReading(item)
  if reading and (not ceiling or reading > ceiling) and reading >= MIN_LISTING_PER_ITEM
      and reading > sellLimit(item, "live", state) then
    return priceNote(item, reading, "live"), nil, true
  end
  if source ~= "live" and pricesMissing() then return nil end
  if not ceiling or source == "unknown" then return nil end
  if ceiling >= MIN_LISTING_PER_ITEM
      and ceiling > sellLimit(item, source, state) then
    return priceNote(item, ceiling, source), nil, source == "live"
  end
  return nil, true
end

--- The same price line, but a live Auctionator price counts only when it has held
-- steady (see Live.IsSteady). A lone reading is dropped, so the line falls back
-- to the player's scan or to nothing.
local function steadyPriceLine(item, state)
  if item.livePrice and not item.liveSteady then
    local withoutLive = {}
    for key, value in pairs(item) do withoutLive[key] = value end
    withoutLive.livePrice, withoutLive.liveAge = nil, nil
    return priceLine(withoutLive, state)
  end
  return priceLine(item, state)
end

--- What the stack in this slot fetches, careful about the auction side, or nil when the
-- price is not known. A price is known only when the data lists the item: a missing one
-- means nobody lists it, which may mean rare, so it is never read as "worth little". An
-- item that cannot be traded is worth its vendor price.
-- A stackable item counts for everything you carry of it (item.heldCount, set by the
-- scanner), so its stacks do not get different answers.
-- @return number|nil copper for the whole slot
local function slotValueIfKnown(item, state)
  local vendor = item.sellPrice or 0
  local count = item.heldCount or item.count or 1
  if not isTradeable(item) then return vendor * count end
  local ceiling, source = ceilingFor(item)
  -- An old but clearly low reading from your own auction house stands in for
  -- the scan, raised for its age. What is at stake is bounded by the
  -- worth-little bar the caller compares this with.
  if source ~= "live" and staleSaysCheap(item, state) then
    local raised = item.stalePrice * MakeSpace.Curves.Uncertainty("item", MakeSpace.Curves.TypeOf(item), item.staleAge)
    return math.max(vendor, raised) * count
  end
  if source ~= "live" and pricesMissing() then return nil end
  if not ceiling or source == "unknown" then return nil end
  local padded = ceiling * MakeSpace.Curves.Uncertainty(source, MakeSpace.Curves.TypeOf(item),
      state and state.priceAgeDays)
  return math.max(vendor, padded) * count
end

local Auction = MakeSpace.Auction
Auction.IsTradeable = isTradeable
Auction.SellLimit = sellLimit
Auction.AddonShowsPrice = addonShowsPrice
Auction.BonusKey = bonusKey
Auction.VersionKey = versionKey
Auction.IsVersioned = isVersioned
Auction.LiveFloor = liveFloor
Auction.ScanCeilingFor = scanCeilingFor
Auction.LiveCeiling = liveCeiling
Auction.CeilingFor = ceilingFor
Auction.PriceSourceOf = priceSourceOf
Auction.TallySources = tallySources
Auction.SaleValue = saleValue
Auction.SteadyValue = steadyValue
Auction.PriceNote = priceNote
Auction.Blocker = blocker
Auction.PriceLine = priceLine
Auction.SteadyPriceLine = steadyPriceLine
Auction.SlotValueIfKnown = slotValueIfKnown
Auction.PricesMissing = pricesMissing
Auction.LIVE_LOWBALL_FRACTION = LIVE_LOWBALL_FRACTION
