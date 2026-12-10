-- MakeSpace: how much more than a vendor the auction house may pay before a
-- "just vendor it" verdict is withheld.
--
-- The price comes from the player's own market, read in the last days: Auctionator's or
-- TradeSkillMaster's (source "live", taken as it is) or the player's own scan (at most a
-- week old; src/scan.lua), which is read as higher than it says (see SCAN_PADDING below).
--
-- Every source starts from the same break-even: selling at auction keeps 95% of the price, and
-- the deposit is lost when a listing expires. The auction is worth a trip when 95% of
-- its price clears the vendor price by a margin: a share of the vendor price (large for
-- cheap items, small for dear ones) plus a flat amount for the trip. Both parts grow
-- with the vendor price, so the limit never falls as it rises.
-- Three kinds of auction have their own settings (MakeSpace.Curves.Config):
--   stackable  Sold by the stack, priced per unit: a tight market of undercutters.
--   gear       Weapons and armor sold one at a time: random versions, slow sales.
--   other      Everything else sold singly (bags, recipes, quest items): thin markets,
--              so the price is the least certain.
MakeSpace = MakeSpace or {}
MakeSpace.Curves = {}

local NET_OF_CUT = 0.95 -- what a seller keeps at a faction auction house

-- One row per kind of auction; each figure is set only here.
--   shareCheap, shareDear, shareKnee   the margin over the vendor price as a share of it:
--       shareCheap for the cheapest items, shareDear for very dear ones, halfway at
--       shareKnee copper
--   flatMargin    copper for the trip itself
--   unitsPerListing   items one trip sells (a stack for stackables)
--   uncertainty   how much higher than an old reading the price may be now, measured on
--       the 75th percentile of one item across four markets (1.08 gear, 1.11 other,
--       1.16 stackables). A green is given when the
--       price raised by this much is still no better than the vendor.
--   outlierFactor   a price above this many times the typical one is a lone hopeful
--       listing and is left out (src/live.lua); tight markets get less room
--   saleFraction   what an old reading's cheap end is expected to fetch on a bad day
--       (10th percentile of the same comparison: 0.71 to 0.78)
-- The margin shape and trip cost are the same for every kind today; a row only states
-- what differs.
local function row(own)
  local r = { shareCheap = 0.45, shareDear = 0.04, shareKnee = 600,
              flatMargin = 100, unitsPerListing = 1 }
  for key, value in pairs(own) do r[key] = value end
  return r
end
local CONFIG = {
  stackable = row{ unitsPerListing = 20, uncertainty = 1.15, outlierFactor = 2, saleFraction = 0.75 },
  gear      = row{ uncertainty = 1.10, outlierFactor = 3, saleFraction = 0.8 },
  other     = row{ uncertainty = 1.12, outlierFactor = 3, saleFraction = 0.75 },
}
MakeSpace.Curves.Config = CONFIG

local GEAR_CLASSES = { [2] = true, [4] = true }

--- Which kind of auction an item is: "stackable", "gear" or "other". The one place
-- that decides it, so every price check treats an item the same way.
function MakeSpace.Curves.TypeOf(item)
  if (item.maxStack or 1) > 1 then return "stackable" end
  if GEAR_CLASSES[item.classID] then return "gear" end
  return "other"
end

local function configFor(kind) return CONFIG[kind] or CONFIG.other end

--- How far above the typical price a listing may be before it is left out.
function MakeSpace.Curves.OutlierFactor(kind)
  return configFor(kind).outlierFactor
end

-- Where a price comes from decides how much it is padded (see Uncertainty):
--   live         Auctionator's or TSM's current price: taken as it is
--   scan sources the player's own scan reads each item's lowest price, which is the cheap
--                end of its market, so every price taken from it is read as higher by
--                SCAN_PADDING: a lowest price 1.3 times too low is the usual miss, and the
--                miss that matters is the one that makes a dear item look cheap. Against
--                the price a full list gave (the cheaper quarter of all listings) the
--                lowest was the same for half of the items, up to 1.03 to 1.28 times lower
--                for nine in ten, and a few times lower for the rest (all of them bait
--                listings far under the vendor price, which Auction ignores).
--   unpadded     a version's own price is the lowest price of that very version, which is
--                what it sells for, so it gets no padding.
--   anything else  an old Auctionator reading ("item"): raised by the kind's uncertainty.
local SCAN_SOURCES = { scan = true, lone = true, overcap = true }
local UNPADDED_SOURCES = { version = true, versions = true }
local SCAN_PADDING = 1.3
MakeSpace.Curves.SCAN_PADDING = SCAN_PADDING

-- Prices move, most of all in the first weeks of a new realm. A reading older than a
-- week is read as a little higher for every day beyond it, up to a cap. This applies to an
-- old Auctionator reading, and to a scan that ages past the week during one long session
-- (the scan is chosen at login and after a scan, see Scan.SelectPrices).
local FREE_AGE_DAYS = 7
local UNCERTAINTY_PER_DAY = 0.01
local MAX_AGE_UNCERTAINTY = 0.15

--- The margin over the vendor price the auction must clear, per item, in copper.
-- @param vendor number  vendor sell price of one item
-- @param kind string  "stackable", "gear" or "other"
function MakeSpace.Curves.Margin(vendor, kind)
  local c = configFor(kind)
  local share = c.shareDear + (c.shareCheap - c.shareDear) / (1 + vendor / c.shareKnee)
  return vendor * share + c.flatMargin / c.unitsPerListing
end

--- How far the price may be off, as a factor the price is multiplied with.
-- 1 for a live price.
function MakeSpace.Curves.Uncertainty(source, kind, ageDays)
  if source == "live" then return 1 end
  local factor = SCAN_SOURCES[source] and SCAN_PADDING or UNPADDED_SOURCES[source] and 1
      or configFor(kind).uncertainty
  local over = (ageDays or 0) - FREE_AGE_DAYS
  if over > 0 then
    factor = factor + math.min(MAX_AGE_UNCERTAINTY, over * UNCERTAINTY_PER_DAY)
  end
  return factor
end

--- The most an item may fetch at auction (per item, copper) and still read as "about
-- the same as the vendor": at or under it, vendoring loses nothing worth the trip.
-- @param vendor number  vendor sell price of one item
-- @param source string  "live", "scan", "lone", "overcap", "version", "versions" or "item"
--   (an old Auctionator reading)
-- @param kind string  "stackable", "gear" or "other"
-- @param ageDays number|nil  days since the price was read
function MakeSpace.Curves.Limit(vendor, source, kind, ageDays)
  local needed = vendor + MakeSpace.Curves.Margin(vendor, kind)
  return needed / (NET_OF_CUT * MakeSpace.Curves.Uncertainty(source, kind, ageDays))
end

--- What one item is expected to fetch at auction after the cut, for weighing
-- loot against junk. Careful: a price that may be too high is scaled down.
-- A version's price is the pricey end, so about 0.6 of it is the cheap end.
local VERSION_SALE_FRACTION = 0.6
function MakeSpace.Curves.SaleValue(price, source, kind)
  if source == "live" then return price * NET_OF_CUT end
  if UNPADDED_SOURCES[source] then return price * VERSION_SALE_FRACTION end
  return price * NET_OF_CUT * configFor(kind).saleFraction
end
