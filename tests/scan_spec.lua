-- MakeSpace: the auction scan (src/scan.lua). Pure parts first, then the driver with a fake client.
--
-- The golden figures below were computed with the functions of
-- tools/build_auction_prices.py on the same rows, so the in-game scan and the
-- shipped snapshot read a market the same way: same outlier trim, same
-- percentile, same minimum number of listings. The python code needs two
-- auction houses to agree; the scan sees one, so the golden item figures come from
-- running it on that one house twice (the median of two equal figures is the figure).

_G.MakeSpace = nil
dofile("src/auction.lua")
dofile("src/scan.lua")

local MAX_COPPER = 50000

-- { item id, count, buyout of the whole stack, version key or nil }
local ROWS = {
    { 100, 1, 50, nil },
    { 100, 1, 60, nil },
    { 100, 1, 60, nil },
    { 100, 1, 70, nil },
    { 100, 1, 80, nil },
    { 100, 1, 90, nil },
    { 100, 1, 100, nil },
    { 100, 1, 110, nil },
    { 100, 1, 120, nil },
    { 100, 1, 5000, nil },
    { 200, 20, 2000, nil },
    { 200, 20, 2200, nil },
    { 200, 200, 20000, nil },
    { 200, 5, 600, nil },
    { 200, 10, 1100, nil },
    { 200, 10, 1200, nil },
    { 200, 20, 2600, nil },
    { 200, 1, 130, nil },
    { 200, 40, 4400, nil },
    { 200, 100, 12000, nil },
    { 200, 20, 9000, nil },
    { 300, 1, 100, nil },
    { 300, 1, 101, nil },
    { 300, 1, 102, nil },
    { 300, 1, 103, nil },
    { 300, 1, 104, nil },
    { 300, 1, 105, nil },
    { 300, 1, 106, nil },
    { 300, 1, 107, nil },
    { 300, 1, 108, nil },
    { 400, 1, 80000, nil },
    { 400, 1, 80100, nil },
    { 400, 1, 80200, nil },
    { 400, 1, 80300, nil },
    { 400, 1, 80400, nil },
    { 400, 1, 80500, nil },
    { 400, 1, 80600, nil },
    { 400, 1, 80700, nil },
    { 400, 1, 80800, nil },
    { 400, 1, 80900, nil },
    { 400, 1, 81000, nil },
    { 400, 1, 81100, nil },
    { 500, 1, 0, nil },
    { 500, 1, 0, nil },
    { 500, 1, 0, nil },
    { 500, 1, 0, nil },
    { 500, 1, 0, nil },
    { 500, 1, 200, nil },
    { 500, 1, 201, nil },
    { 500, 1, 202, nil },
    { 500, 1, 203, nil },
    { 500, 1, 204, nil },
    { 500, 1, 205, nil },
    { 500, 1, 206, nil },
    { 500, 1, 207, nil },
    { 500, 1, 208, nil },
    { 500, 1, 209, nil },
    { 600, 1, 300, "12751" },
    { 600, 1, 310, "12751" },
    { 600, 1, 320, "12751" },
    { 600, 1, 330, "12751" },
    { 600, 1, 340, "12751" },
    { 600, 1, 350, "12751" },
    { 600, 1, 360, "12751" },
    { 600, 1, 370, "12751" },
    { 600, 1, 380, "12751" },
    { 600, 1, 390, "12751" },
    { 600, 1, 900, "12800" },
    { 600, 1, 910, "12800" },
    { 600, 1, 920, "12800" },
    { 600, 1, 930, "12800" },
    { 600, 1, 940, "12800" },
    { 600, 1, 950, "12800" },
    { 600, 1, 960, "12800" },
    { 600, 1, 970, "12800" },
    { 600, 1, 980, "12800" },
    { 600, 1, 5000, "12999" },
    { 700, 1, 400, "1" },
    { 700, 1, 401, "1" },
    { 700, 1, 402, "1" },
    { 700, 1, 403, "1" },
    { 700, 1, 404, "1" },
    { 700, 1, 405, "1" },
    { 700, 1, 406, "1" },
    { 700, 1, 407, "1" },
    { 700, 1, 408, "1" },
    { 700, 1, 409, "1" },
    { 800, 1, 1000, nil },
    { 800, 1, 1001, nil },
    { 800, 1, 1002, nil },
    { 800, 1, 1003, nil },
    { 800, 1, 1004, nil },
    { 800, 1, 1005, nil },
    { 800, 1, 1006, nil },
    { 800, 1, 1007, nil },
    { 800, 1, 1008, nil },
    { 800, 1, 1009, nil },
    { 800, 1, 90000, "77" },
    { 800, 1, 90010, "77" },
    { 800, 1, 90020, "77" },
    { 800, 1, 90030, "77" },
    { 800, 1, 90040, "77" },
    { 800, 1, 90050, "77" },
    { 800, 1, 90060, "77" },
    { 800, 1, 90070, "77" },
    { 900, 1, 90000, "88" },
    { 900, 1, 90010, "88" },
    { 900, 1, 90020, "88" },
    { 900, 1, 90030, "88" },
    { 900, 1, 90040, "88" },
    { 900, 1, 90050, "88" },
    { 900, 1, 90060, "88" },
    { 900, 1, 90070, "88" }
}
local COMMODITIES = { [200] = true }
local GOLDEN_ITEMS = { [100] = 60, [200] = 100, [500] = 202, [600] = 340, [700] = 402, [800] = 1002 }
local GOLDEN_ABOVE = { 400 }
local GOLDEN_VARIANTS = { [600] = { ["12751"] = 370, ["12800"] = 960 }, [700] = { ["1"] = 407 }, [800] = { ["77"] = 90050 } }

local function accumulate(rows)
  local acc = MakeSpace.Scan.NewAccumulator({
    maxCopper = MAX_COPPER,
    isStackable = function(id) return COMMODITIES[id] == true end,
  })
  for _, row in ipairs(rows) do acc:Add(row[1], row[2], row[3], row[4]) end
  return acc:Finish()
end

describe("Scan: reading a market like the snapshot builder", function()
  local result = accumulate(ROWS)

  it("prices every item the builder prices, to the same copper", function()
    for id, price in pairs(GOLDEN_ITEMS) do
      assert.are.equal(price, result.Ceiling[id])
    end
    local count = 0
    for _ in pairs(result.Ceiling) do count = count + 1 end
    local expected = 0
    for _ in pairs(GOLDEN_ITEMS) do expected = expected + 1 end
    assert.are.equal(expected, count)
  end)

  it("lists the items over the cap, and gives them no price", function()
    assert.is_nil(result.Ceiling[400])
    assert.is_truthy(result.AboveCap[400])
    for _, id in ipairs(GOLDEN_ABOVE) do assert.is_truthy(result.AboveCap[id]) end
  end)

  it("prices versions of an item on their own, with the builder's figures", function()
    for id, versions in pairs(GOLDEN_VARIANTS) do
      for key, price in pairs(versions) do
        assert.are.equal(price, result.Variant[id][key])
      end
    end
  end)

  it("keeps an over-cap version of an item that has a price, and drops it for one that has none", function()
    assert.are.equal(90050, result.Variant[800]["77"])
    assert.is_nil(result.Variant[900])
  end)

  it("leaves out a version seen in too few listings, but keeps the item's entry", function()
    assert.is_nil(result.Variant[600]["12999"])
    assert.is_truthy(result.Variant[600])
  end)

  it("gives no price for an item with fewer than 10 listings", function()
    assert.is_nil(result.Ceiling[300])
    assert.is_nil(result.AboveCap[300])
  end)

  it("does not count a listing with no buyout, and counts the rest", function()
    -- item 500 has 5 bid-only listings and 10 with a buyout: 10 is enough
    assert.are.equal(202, result.Ceiling[500])
    assert.are.equal(5, result.stats.noBuyout)
  end)

  it("never lets a lone hopeful listing move a price", function()
    -- item 100 lists once at 5000; the 25th percentile of the rest stays at 60
    assert.are.equal(60, result.Ceiling[100])
    assert.is_truthy(result.stats.trimmed >= 1)
  end)

  it("reads a stack's buyout as the price of the whole stack", function()
    local acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER })
    for _ = 1, 10 do acc:Add(7, 20, 2000) end   -- 20 for 20s: 100c each
    assert.are.equal(100, acc:Finish().Ceiling[7])
  end)

  it("rounds a unit price down, as the builder does", function()
    local acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER })
    for _ = 1, 10 do acc:Add(8, 3, 100) end     -- 33.3c each
    assert.are.equal(33, acc:Finish().Ceiling[8])
  end)

  it("ignores rows without an item, a count or a price", function()
    local acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER })
    acc:Add(nil, 1, 100)
    acc:Add(9, 0, 100)
    acc:Add(9, 1, nil)
    acc:Add(9, nil, 100)
    local finished = acc:Finish()
    assert.are.equal(0, finished.stats.items)
  end)

  it("treats an item as stackable when the game says so or a stack was listed", function()
    local acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER })
    -- commodities trim at 2x the median, ordinary items at 3x: 25 stacked units at 250c
    -- among units at 100c are dropped for a stackable item and kept for an ordinary one
    for i = 1, 12 do acc:Add(21, 5, 500) end          -- 100c, listed in stacks
    for i = 1, 5 do acc:Add(21, 5, 1250) end           -- 250c: above 2x the median
    local stacked = acc:Finish()
    assert.are.equal(100, stacked.Ceiling[21])
    assert.is_truthy(stacked.stats.trimmed >= 5)
  end)

  it("leaves no price table for an item every listing of which is over the cap but lists it", function()
    local acc = MakeSpace.Scan.NewAccumulator({ maxCopper = 1000 })
    for _ = 1, 10 do acc:Add(31, 1, 5000) end
    local finished = acc:Finish()
    assert.is_nil(finished.Ceiling[31])
    assert.is_truthy(finished.AboveCap[31])
  end)
end)

describe("Scan: the percentile and the trim", function()
  it("counts a stack as its units when it finds a percentile", function()
    -- one listing of 200 at 10c and one of 1 at 500c: the 25th percentile is 10c
    assert.are.equal(10, MakeSpace.Scan.WeightedPercentile({ { 10, 200 }, { 500, 1 } }, 0.25))
    assert.are.equal(500, MakeSpace.Scan.WeightedPercentile({ { 10, 1 }, { 500, 200 } }, 0.25))
  end)

  it("drops nothing when there are fewer than 3 listings", function()
    local kept, dropped = MakeSpace.Scan.TrimOutliers({ { 10, 1 }, { 5000, 1 } }, 3)
    assert.are.equal(2, #kept)
    assert.are.equal(0, dropped)
  end)

  it("drops only listings above the factor times the median, never the cheap end", function()
    local kept, dropped = MakeSpace.Scan.TrimOutliers(
        { { 1, 1 }, { 100, 1 }, { 100, 1 }, { 100, 1 }, { 301, 1 } }, 3)
    assert.are.equal(1, dropped)
    assert.are.equal(1, kept[1][1])
  end)
end)

-- ---------------------------------------------------------------------------
-- The driver, with a client that is a table.

local function fakeClient(rows, options)
  options = options or {}
  local client = { requested = 0, now = 1000, ms = 0, rowCalls = 0, linkCalls = 0 }
  client.env = {
    replicate = function() client.requested = client.requested + 1 end,
    count = function() return client.count or #rows end,
    row = function(i)
      client.rowCalls = client.rowCalls + 1
      local row = rows[i]
      if not row then return nil end
      return row[1], row[2], row[3]
    end,
    link = function(i)
      client.linkCalls = client.linkCalls + 1
      local row = rows[i]
      if options.noLinks or not row or not row[4] then return nil end
      -- a link that has not loaded yet: nil until the game has been asked `loadAfter` times
      if options.loadAfter and (client.loadRequests or 0) < options.loadAfter then return nil end
      return "|cffffffff|Hitem:" .. row[1] .. "::::::::60:1491:::1:" .. row[4] .. "::::::|h[x]|h|r"
    end,
    classOf = function(id) return (options.gear and options.gear[id]) and 4 or 7 end,
    stackable = function(id) return COMMODITIES[id] == true end,
    now = function() return client.now end,
    clock = function() client.ms = client.ms + (options.msPerCall or 0) return client.ms end,
    maxRowsPerTick = options.maxRowsPerTick,
    request = function(itemID) client.loadRequests = (client.loadRequests or 0) + 1 end,
  }
  return client
end

local function runToEnd(run, client, ticks)
  for _ = 1, ticks or 200 do
    if run.state == "done" or run.state == "failed" then return end
    client.now = client.now + 0.1
    run:Tick()
  end
end

describe("Scan: running a scan", function()
  local rows = {}
  for _, row in ipairs(ROWS) do rows[#rows + 1] = row end
  local gear = { [600] = true, [700] = true, [800] = true, [900] = true }

  it("asks the game once, then waits for it", function()
    local client = fakeClient(rows, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    assert.are.equal("idle", run.state)
    assert.is_truthy(run:Request())
    assert.are.equal(1, client.requested)
    assert.are.equal("waiting", run.state)
    run:Tick()
    assert.are.equal("waiting", run.state)
    assert.are.equal(false, (run:Request())) -- already running
    assert.are.equal(1, client.requested)
  end)

  it("reads every listing once the game has answered, and finishes with the builder's figures", function()
    local client = fakeClient(rows, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client)
    assert.are.equal("done", run.state)
    assert.are.equal(340, run.result.Ceiling[600])
    assert.are.equal(370, run.result.Variant[600]["12751"])
    assert.are.equal(960, run.result.Variant[600]["12800"])
  end)

  it("waits until the number of listings stops changing before it reads", function()
    local client = fakeClient(rows, { gear = gear })
    client.count = 5
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    run:Tick(); run:Tick()
    client.count = 60
    run:Tick(); run:Tick()
    assert.is_truthy(run.state ~= "reading")
    client.count = #rows
    runToEnd(run, client)
    assert.are.equal("done", run.state)
    assert.are.equal(#rows, run.total)
  end)

  it("reads a few rows per frame, not the whole list at once", function()
    local client = fakeClient(rows, { gear = gear, maxRowsPerTick = 10 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    local ticks = 0
    while run.state ~= "done" and ticks < 200 do
      local before = client.rowCalls
      client.now = client.now + 0.1
      run:Tick()
      assert.is_truthy(client.rowCalls - before <= 10)
      ticks = ticks + 1
    end
    assert.are.equal("done", run.state)
    assert.is_truthy(ticks >= #rows / 10)
  end)

  it("stops reading for the frame when its time budget is spent", function()
    local client = fakeClient(rows, { gear = gear, msPerCall = 1 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client)
    assert.are.equal("done", run.state)
    assert.is_truthy(run.ticks > 1)
  end)

  it("asks for the link of gear only, and only to find its version", function()
    local client = fakeClient(rows, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client)
    local gearRows = 0
    for _, row in ipairs(rows) do if gear[row[1]] then gearRows = gearRows + 1 end end
    -- every gear row is asked once; the rows that had none are asked again after the retry
    assert.is_truthy(client.linkCalls >= gearRows)
    assert.is_truthy(client.linkCalls < #rows)
  end)

  it("counts a piece of gear whose link has not loaded, and keeps its price in the item's", function()
    local client = fakeClient(rows, { gear = gear, noLinks = true })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client)
    assert.are.equal("done", run.state)
    assert.is_truthy(run.result.stats.noLink > 0)
    assert.is_nil(next(run.result.Variant[600]))
    assert.is_truthy(run.result.Ceiling[600])
  end)

  it("fails with a reason when the game never answers, as when another addon used the scan", function()
    local client = fakeClient(rows, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    client.now = client.now + 60
    run:Tick()
    assert.are.equal("failed", run.state)
    assert.is_truthy(run.message:find("15 minutes", 1, true))
  end)

  it("fails when the answer is an empty list", function()
    local client = fakeClient({}, {})
    client.count = 0
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client)
    assert.are.equal("failed", run.state)
  end)

  it("ignores the events that arrive for each item the game caches after the first", function()
    local client = fakeClient(rows, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    for _ = 1, 50 do run:OnReplicate() end
    runToEnd(run, client)
    assert.are.equal("done", run.state)
    assert.are.equal(340, run.result.Ceiling[600])
  end)

  it("ignores an event that nobody asked for", function()
    local client = fakeClient(rows, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:OnReplicate()
    assert.are.equal("idle", run.state)
  end)

  it("can run again after it has finished or failed", function()
    local client = fakeClient(rows, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    client.now = client.now + 60
    run:Tick()
    assert.are.equal("failed", run.state)
    assert.is_truthy(run:Request())
    assert.are.equal("waiting", run.state)
  end)

  it("reports progress while reading", function()
    local client = fakeClient(rows, { gear = gear, maxRowsPerTick = 10 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    local seen
    for _ = 1, 40 do
      client.now = client.now + 0.1
      run:Tick()
      if run.state == "reading" and run.ticks >= 2 then seen = run:Progress() break end
    end
    assert.is_truthy(seen and seen > 0 and seen < 1)
  end)
end)

describe("Scan: gear whose link has not loaded yet", function()
  local gear = { [600] = true, [700] = true, [800] = true, [900] = true }

  it("asks the game to load them and tries again, so versions are not lost", function()
    local client = fakeClient(ROWS, { gear = gear, loadAfter = 2 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client, 2000)
    assert.are.equal("done", run.state)
    assert.is_truthy(client.loadRequests >= 2)
    assert.are.equal(370, run.result.Variant[600]["12751"])
    assert.are.equal(960, run.result.Variant[600]["12800"])
    -- the ten listings of item 800 have no link in this data, however often it is asked
    assert.are.equal(10, run.result.stats.noLink)
  end)

  it("gives up after a few rounds and keeps those listings in the item's price only", function()
    local client = fakeClient(ROWS, { gear = gear, noLinks = true })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client, 2000)
    assert.are.equal("done", run.state)
    assert.is_truthy(run.result.stats.noLink > 0)
    assert.is_truthy(run.result.Ceiling[600])
    -- an entry with no version in it: "this item has versions, none known", so no
    -- version is ever priced as the item
    assert.is_truthy(run.result.Variant[600])
    assert.is_nil(next(run.result.Variant[600]))
    assert.is_truthy(client.loadRequests <= MakeSpace.Scan.MAX_LINK_ROUNDS * 4)
  end)

  it("stops asking when a round finds nothing new", function()
    local client = fakeClient(ROWS, { gear = gear, noLinks = true })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client, 2000)
    assert.are.equal(true, run.rounds <= MakeSpace.Scan.MAX_LINK_ROUNDS)
  end)

  it("does not wait for links when none are missing", function()
    local linked = {}
    for _, row in ipairs(ROWS) do
      if not (gear[row[1]] and not row[4]) then linked[#linked + 1] = row end
    end
    local client = fakeClient(linked, { gear = gear })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnReplicate()
    runToEnd(run, client)
    assert.are.equal(0, run.rounds)
    assert.is_nil(client.loadRequests)
  end)
end)

describe("Scan: which ruleset a scan belongs to", function()
  local function rules(active)
    return function(name) return active[name] == true end
  end

  it("reads the five rulesets from the game rules", function()
    assert.are.equal("PvE", MakeSpace.Scan.RulesetOf(rules({})))
    assert.are.equal("PvP", MakeSpace.Scan.RulesetOf(rules({ PvPRuleset = true })))
    assert.are.equal("RP", MakeSpace.Scan.RulesetOf(rules({ RPRuleset = true })))
    assert.are.equal("RPPvP", MakeSpace.Scan.RulesetOf(rules({ PvPRuleset = true, RPRuleset = true })))
    assert.are.equal("HC", MakeSpace.Scan.RulesetOf(rules({ HardcoreRuleset = true })))
  end)

  it("says unknown when the game cannot be asked, never guesses PvE", function()
    assert.are.equal("unknown", MakeSpace.Scan.RulesetOf(nil))
    assert.are.equal("unknown", MakeSpace.Scan.RulesetOf(function() return nil end))
    -- one rule the game does not know is as good as none
    assert.are.equal("unknown", MakeSpace.Scan.RulesetOf(function(name)
      if name == "RPRuleset" then return nil end
      return false
    end))
  end)

  it("reads the rules through C_GameRules, by the name of each rule", function()
    _G.Enum = { GameRule = { PvPRuleset = 7, RPRuleset = 8, HardcoreRuleset = 9 } }
    _G.C_GameRules = { IsGameRuleActive = function(rule) return rule == 7 end }
    local ask = MakeSpace.Scan.GameRules()
    assert.are.equal("PvP", MakeSpace.Scan.RulesetOf(ask))
    _G.C_GameRules, _G.Enum = nil, nil
    assert.is_nil(MakeSpace.Scan.GameRules())
  end)

  it("tells the market apart by region and ruleset when the realm name is empty", function()
    assert.are.equal("eu.PvE", MakeSpace.Scan.MarketOf("eu", "PvE"))
    assert.are.equal("us.PvP", MakeSpace.Scan.MarketOf("us", "PvP"))
    assert.are.equal("unknown.unknown", MakeSpace.Scan.MarketOf(nil, nil))
  end)
end)

-- ---------------------------------------------------------------------------
-- Which house, where it is kept.

describe("Scan: which auction house a scan belongs to", function()
  it("files a scan under the auctioneer's faction", function()
    assert.are.equal("Horde", MakeSpace.Scan.HouseOf("Horde"))
    assert.are.equal("Alliance", MakeSpace.Scan.HouseOf("Alliance"))
  end)

  it("files a goblin house, which has no faction, as neutral", function()
    assert.are.equal("neutral", MakeSpace.Scan.HouseOf(nil, true))
  end)

  it("files a house it cannot identify as unknown, which no verdict reads", function()
    assert.are.equal("unknown", MakeSpace.Scan.HouseOf(nil))
    assert.are.equal("unknown", MakeSpace.Scan.HouseOf("Elves"))
  end)

  it("only offers a scan to the player's own faction house", function()
    assert.are.equal(true, MakeSpace.Scan.IsOwnHouse("Horde", "Horde"))
    assert.are.equal(false, MakeSpace.Scan.IsOwnHouse("Alliance", "Horde"))
    assert.are.equal(false, MakeSpace.Scan.IsOwnHouse("neutral", "Horde"))
    assert.are.equal(false, MakeSpace.Scan.IsOwnHouse("unknown", "Horde"))
  end)
end)

describe("Scan: keeping a result", function()
  local result = accumulate(ROWS)

  it("stores it under the realm and the house, with the day it was read", function()
    local db = {}
    MakeSpace.Scan.Store(db, "Realm One", "Horde", result, { time = 1700000000, date = "2026-12-08" })
    local kept = db.scans["Realm One.Horde"]
    assert.are.equal("2026-12-08", kept.date)
    assert.are.equal(1700000000, kept.time)
    assert.are.equal("Horde", kept.house)
    assert.are.equal(340, kept.Ceiling[600])
    assert.is_truthy(kept.AboveCap[400])
  end)

  it("replaces an older scan of the same house, and keeps other houses apart", function()
    local db = {}
    MakeSpace.Scan.Store(db, "Realm One", "Horde", result, { time = 1, date = "2026-12-01" })
    MakeSpace.Scan.Store(db, "Realm One", "Alliance", result, { time = 2, date = "2026-12-02" })
    MakeSpace.Scan.Store(db, "Realm One", "Horde", result, { time = 3, date = "2026-12-03" })
    assert.are.equal("2026-12-03", db.scans["Realm One.Horde"].date)
    assert.are.equal("2026-12-02", db.scans["Realm One.Alliance"].date)
  end)

  it("keeps only the newest few scans", function()
    local db = {}
    for i = 1, 12 do
      MakeSpace.Scan.Store(db, "Realm " .. i, "Horde", result, { time = i, date = "2026-12-01" })
    end
    local count = 0
    for _ in pairs(db.scans) do count = count + 1 end
    assert.are.equal(MakeSpace.Scan.MAX_STORED_SCANS, count)
    assert.is_nil(db.scans["Realm 1.Horde"])
    assert.is_truthy(db.scans["Realm 12.Horde"])
  end)

  it("never touches the shipped price tables", function()
    MakeSpace.Data = { AuctionPriceCeiling = { [1] = 5 } }
    MakeSpace.Scan.Store({}, "Realm One", "Horde", result, { time = 1, date = "2026-12-08" })
    assert.are.equal(5, MakeSpace.Data.AuctionPriceCeiling[1])
    assert.is_nil(MakeSpace.Data.AuctionPriceCeiling[600])
    MakeSpace.Data = nil
  end)

  it("describes the stored scan for /makespace status", function()
    local db = {}
    assert.is_truthy(MakeSpace.Scan.StatusLine(db, "Realm One", "Horde"):find("none yet", 1, true))
    MakeSpace.Scan.Store(db, "Realm One", "Horde", result, { time = 1, date = "2026-12-08" })
    local line = MakeSpace.Scan.StatusLine(db, "Realm One", "Horde")
    assert.is_truthy(line:find("2026-12-08", 1, true))
  end)
end)

describe("Scan: the game's side", function()
  it("reads a listing from the row the game returns, as seen on build 1.60.1", function()
    _G.C_AuctionHouse = {
      GetReplicateItemInfo = function(i)
        -- the row printed in game for the first listing: item 4599 for 150 copper
        return "Cured Ham Steak", 133970, 1, 1, true, 35, "REQ_LEVEL_ABBR", 0, 0, 150, 0,
            nil, nil, nil, nil, 0, 4599, true
      end,
      GetNumReplicateItems = function() return 132096 end,
      GetReplicateItemLink = function(i) return "link" .. i end,
      ReplicateItems = function() _G.REPLICATED = true end,
    }
    local env = MakeSpace.Scan.GameEnv()
    local itemID, count, buyout = env.row(1)
    assert.are.equal(4599, itemID)
    assert.are.equal(1, count)
    assert.are.equal(150, buyout)
    assert.are.equal(132096, env.count())
    assert.are.equal("link7", env.link(7))
    env.replicate()
    assert.is_truthy(_G.REPLICATED)
    _G.C_AuctionHouse, _G.REPLICATED = nil, nil
  end)

  it("knows the class of an item without asking the server, and what stacks", function()
    _G.C_Item = {
      GetItemInfoInstant = function(id) return id, "Armor", "Cloth", "INVTYPE_CHEST", 1, 4, 1 end,
      GetItemMaxStackSizeByID = function(id) return id == 5 and 20 or 1 end,
    }
    local env = MakeSpace.Scan.GameEnv()
    assert.are.equal(4, env.classOf(100))
    assert.are.equal(true, env.stackable(5))
    assert.are.equal(false, env.stackable(6))
    _G.C_Item = nil
  end)

  it("fails the scan, not the game, when the auction house calls are missing", function()
    _G.C_AuctionHouse = nil
    local env = MakeSpace.Scan.GameEnv()
    env.now = function() return 0 end
    local run = MakeSpace.Scan.NewRun(env)
    assert.are.equal(false, (run:Request()))
    assert.are.equal("failed", run.state)
  end)
end)

describe("Scan: starting from the auction house", function()
  local function reset()
    local session = MakeSpace.Scan.Session
    session.ahOpen, session.house, session.run, session.handled = false, "unknown", nil, true
  end
  local function deps(rows, said, extra)
    local client = fakeClient(rows, { gear = { [600] = true, [700] = true, [800] = true, [900] = true } })
    local d = { playerFaction = "Horde", say = function(text) said[#said + 1] = text end,
                env = client.env, db = {}, market = "Realm One", time = 5, date = "2026-12-08" }
    return d, client
  end

  it("says to open the auction house first when it is closed", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[1]:find("Open the auction house", 1, true))
  end)

  it("refuses at the neutral house, an unknown house and the other faction's", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened(nil, true)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("neutral", 1, true))
    MakeSpace.Scan.HouseOpened(nil, false)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("cannot tell", 1, true))
    MakeSpace.Scan.HouseOpened("Alliance", true)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("Alliance", 1, true))
  end)

  it("scans at the player's own house and keeps the result under realm and faction", function()
    reset()
    local said = {}
    local d, client = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    assert.are.equal(true, MakeSpace.Scan.Begin(d))
    assert.are.equal(1, client.requested)
    assert.is_truthy(MakeSpace.Scan.IsRunning())
    MakeSpace.Scan.OnReplicate()
    for _ = 1, 200 do
      client.now = client.now + 0.1
      MakeSpace.Scan.Tick(d)
    end
    assert.is_truthy(not MakeSpace.Scan.IsRunning())
    local kept = MakeSpace.Scan.Stored(d.db, "Realm One", "Horde")
    assert.are.equal(340, kept.Ceiling[600])
    assert.is_nil(MakeSpace.Scan.Stored(d.db, "Realm One", "Alliance"))
    assert.is_truthy(said[#said]:find("Scan done", 1, true))
  end)

  it("reports a failed scan once, and a second start is allowed", function()
    reset()
    local said = {}
    local d, client = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    MakeSpace.Scan.Begin(d)
    client.now = client.now + 60
    MakeSpace.Scan.Tick(d)
    MakeSpace.Scan.Tick(d)
    local failures = 0
    for _, line in ipairs(said) do if line:find("Scan failed", 1, true) then failures = failures + 1 end end
    assert.are.equal(1, failures)
    assert.are.equal(true, MakeSpace.Scan.Begin(d))
  end)

  it("will not start a second scan while one runs", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    assert.are.equal(true, MakeSpace.Scan.Begin(d))
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("already running", 1, true))
  end)

  it("loses a scan when the auction house closes", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    MakeSpace.Scan.Begin(d)
    MakeSpace.Scan.HouseClosed()
    MakeSpace.Scan.Tick(d)
    assert.is_truthy(said[#said]:find("closed", 1, true))
    assert.is_nil(d.db.scans)
  end)
end)

describe("Scan: a lone dump at the cheap end", function()
  -- Ten single listings near 1000 and one stack of 200 dumped at 5 each: counted in
  -- units the dump is most of the cheap end, so the plain 25th percentile reads 5.
  local function market(lowTrimFactor)
    local acc = MakeSpace.Scan.NewAccumulator({ lowTrimFactor = lowTrimFactor })
    for i = 1, 10 do acc:Add(900, 1, 1000 + i, nil) end
    acc:Add(900, 200, 1000, nil) -- 5 a unit
    return acc:Finish()
  end

  it("is left alone when no low trim is asked for (the builder's way)", function()
    assert.are.equal(5, market(nil).Ceiling[900])
  end)

  it("is dropped when listings far under the median are trimmed", function()
    local result = market(3)
    assert.are.equal(1003, result.Ceiling[900])
    assert.are.equal(1, result.stats.trimmedLow)
  end)

  it("keeps an honest cheap end", function()
    local acc = MakeSpace.Scan.NewAccumulator({ lowTrimFactor = 3 })
    for i = 1, 12 do acc:Add(901, 1, 700 + i * 20, nil) end
    local result = acc:Finish()
    assert.is_truthy(result.Ceiling[901] <= 800)
    assert.are.equal(0, result.stats.trimmedLow)
  end)

  it("does not trim when there are too few listings to know a median", function()
    local kept, dropped = MakeSpace.Scan.TrimLow({ { 1, 1 }, { 1000, 1 } }, 3)
    assert.are.equal(2, #kept)
    assert.are.equal(0, dropped)
  end)
end)

describe("Scan: listings whose version is not known", function()
  it("make every version of that item unknown unless it was seen often enough", function()
    local acc = MakeSpace.Scan.NewAccumulator({})
    for i = 1, 10 do acc:Add(950, 1, 1000 + i, nil) end
    for i = 1, 3 do acc:AddUnlinked(950, 1, 1100 + i) end
    local result = acc:Finish()
    assert.is_truthy(result.Ceiling[950])
    assert.is_truthy(result.Variant[950])
    assert.is_nil(next(result.Variant[950]))
    assert.are.equal(3, result.stats.noLink)
  end)

  it("still price a version that has enough linked listings of its own", function()
    local acc = MakeSpace.Scan.NewAccumulator({})
    for i = 1, 9 do acc:Add(951, 1, 2000 + i, "12751") end
    acc:AddUnlinked(951, 1, 500)
    local result = acc:Finish()
    assert.is_truthy(result.Variant[951]["12751"])
  end)
end)
