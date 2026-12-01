--- Which auction prices apply to this player.
-- Price data is kept per market: a region (us or eu) and a faction. A player reads
-- only their own, so a Horde player on EU is never judged by US or Alliance listings.
-- Pure: the entry point reads realm, region and faction and passes them in. When the
-- market is not in the data, Data.AuctionMarketMissing is set and verdict.lua refuses
-- to call a tradable item safe.
MakeSpace = MakeSpace or {}
MakeSpace.Market = {}

-- GetCurrentRegion() returns these for the regions the data covers.
local REGION_BY_ID = { [1] = "us", [3] = "eu" }
local FACTIONS = { Alliance = true, Horde = true }

--- The region from a realm name such as "CAMWOWEU4Realm2PvP", else from the
-- region id the game reports. nil when neither says us or eu.
function MakeSpace.Market.RegionOf(realmName, regionID)
  if type(realmName) == "string" then
    local code = realmName:upper():match("WOW(%u%u)")
    if code == "US" or code == "EU" then return code:lower() end
  end
  return REGION_BY_ID[regionID]
end

--- "eu.Horde" for a region and faction the data can cover, else nil.
function MakeSpace.Market.Key(region, faction)
  if not region or not FACTIONS[faction] then return nil end
  return region .. "." .. faction
end

--- Make the player's market the active price tables.
-- Data without markets (an older data file) is left alone.
-- @return string|nil the market key, nil when there is none
function MakeSpace.Market.Select(region, faction)
  local data = MakeSpace.Data
  local markets = data and data.AuctionMarkets
  if not markets then return nil end
  data.AuctionMarket, data.AuctionMarketMissing = nil, nil
  data.AuctionPriceCeiling, data.AuctionVariantCeiling, data.AuctionAboveCap = nil, nil, nil
  local key = MakeSpace.Market.Key(region, faction)
  local market = key and markets[key]
  if not market then
    data.AuctionMarketMissing = true
    return nil
  end
  data.AuctionMarket = key
  data.AuctionPriceCeiling = market.Ceiling
  data.AuctionVariantCeiling = market.Variant
  data.AuctionAboveCap = market.AboveCap
  return key
end

--- Let go of the markets this player does not read. All four are loaded with the
-- addon, and each holds a few hundred KB of tables. Nothing is released when no
-- market was chosen, so a later Select can still find one.
-- @return number how many markets were released
function MakeSpace.Market.ReleaseUnused()
  local data = MakeSpace.Data
  local markets = data and data.AuctionMarkets
  local chosen = data and data.AuctionMarket
  if not (markets and chosen) then return 0 end
  local released = 0
  for key in pairs(markets) do
    if key ~= chosen then
      markets[key] = nil
      released = released + 1
    end
  end
  return released
end
