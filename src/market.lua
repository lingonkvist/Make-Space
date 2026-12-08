--- Which region the player is in, for filing a scan under its market.
-- Pure: the entry point reads the realm name and the region id and passes them in.
MakeSpace = MakeSpace or {}
MakeSpace.Market = {}

-- GetCurrentRegion() returns these for the regions Forever runs in.
local REGION_BY_ID = { [1] = "us", [3] = "eu" }

--- The region from a realm name such as "CAMWOWEU4Realm2PvP", else from the
-- region id the game reports. nil when neither says us or eu.
function MakeSpace.Market.RegionOf(realmName, regionID)
  if type(realmName) == "string" then
    local code = realmName:upper():match("WOW(%u%u)")
    if code == "US" or code == "EU" then return code:lower() end
  end
  return REGION_BY_ID[regionID]
end
