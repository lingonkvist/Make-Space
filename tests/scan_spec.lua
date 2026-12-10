-- MakeSpace: the auction scan (src/scan.lua). Pure parts first, then the driver with a fake client.

_G.MakeSpace = nil
dofile("src/auction.lua")
dofile("src/scan.lua")

local MAX_COPPER = 50000

-- { item id, item level, suffix, lowest price, listed }
local ROWS = {
  { 100, 0, 0, 60, 12 },        -- a plain item: its price
  { 200, 0, 0, 100, 400 },      -- a stackable, per unit
  { 300, 0, 0, 80, 1 },         -- one listing: a lone mark
  { 400, 0, 0, 80000, 30 },     -- over the cap
  { 500, 0, 0, 0, 5 },          -- no price: not a row
  { 600, 25, 0, 300, 4 },       -- gear with three versions
  { 600, 25, -26, 900, 2 },
  { 600, 30, -26, 5000, 1 },
  { 700, 25, 0, 40000, 3 },     -- versions, one over the cap
  { 700, 40, 0, 90000, 1 },
}

local function accumulate(rows)
  local acc = MakeSpace.Scan.NewAccumulator({ maxCopper = MAX_COPPER })
  for _, row in ipairs(rows) do acc:Add(row[1], row[2], row[3], row[4], row[5]) end
  return acc:Finish()
end

describe("Scan: reading the rows", function()
  local result = accumulate(ROWS)

  it("prices a plain item by its lowest price", function()
    assert.are.equal(60, result.Ceiling[100])
    assert.are.equal(100, result.Ceiling[200])
    assert.is_nil(result.Variant[100])
  end)

  it("keeps a single listing as a lone mark, never as a price", function()
    assert.is_nil(result.Ceiling[300])
    assert.are.equal(80, result.Lone[300])
  end)

  it("marks an item over the cap, without a price", function()
    assert.is_nil(result.Ceiling[400])
    assert.is_truthy(result.AboveCap[400])
  end)

  it("skips a row with no price, and counts it as unreadable", function()
    assert.is_nil(result.Ceiling[500])
    assert.are.equal(1, result.stats.bad)
    assert.are.equal(9, result.stats.rows)
  end)

  it("gives gear a price per version and the item its dearest version's price", function()
    local key = MakeSpace.Auction.VersionKey
    assert.are.equal(300, result.Variant[600][key(25, 0)])
    assert.are.equal(900, result.Variant[600][key(25, -26)])
    assert.are.equal(5000, result.Variant[600][key(30, -26)])
    assert.are.equal(5000, result.Ceiling[600])
  end)

  it("leaves a version over the cap without a price, and marks the item", function()
    local key = MakeSpace.Auction.VersionKey
    assert.are.equal(40000, result.Variant[700][key(25, 0)])
    assert.is_nil(result.Variant[700][key(40, 0)])
    assert.is_truthy(result.AboveCap[700])
    assert.is_nil(result.Ceiling[700])
  end)

  it("counts the items it priced", function()
    assert.are.equal(3, result.stats.items) -- 100, 200 and 600
  end)

  it("matches a bag item to a row by the same key", function()
    assert.are.equal("25:-26", MakeSpace.Auction.VersionKey(25, -26))
    assert.are.equal("0:0", MakeSpace.Auction.VersionKey(nil, nil))
  end)
end)

-- ---------------------------------------------------------------------------
-- The driver, with a client that is a table.

local function gameRows(rows)
  local list = {}
  for _, row in ipairs(rows) do
    list[#list + 1] = { itemKey = { itemID = row[1], itemLevel = row[2], itemSuffix = row[3] },
                        minPrice = row[4], totalQuantity = row[5] }
  end
  return list
end

-- A game that hands over `pageSize` rows at a time, and the next page when asked.
local function fakeClient(rows, options)
  options = options or {}
  local all = gameRows(rows)
  local client = { sent = 0, asked = 0, now = 1000, ms = 0, held = 0, pageSize = options.pageSize or 4 }
  local function held() return client.held end
  client.env = {
    send = function() client.sent = client.sent + 1 client.held = math.min(client.pageSize, #all) end,
    read = function()
      local out = {}
      for i = 1, client.held do out[i] = all[i] end
      return out
    end,
    more = function()
      if options.noMore then return nil end
      return client.held < #all
    end,
    requestMore = function()
      client.asked = client.asked + 1
      if not options.stuck then client.held = math.min(client.held + client.pageSize, #all) end
    end,
    now = function() return client.now end,
    clock = function() client.ms = client.ms + (options.msPerCall or 0) return client.ms end,
    maxRowsPerTick = options.maxRowsPerTick,
    ready = options.readyFlag and function() return client.ready ~= false end or nil,
  }
  return client
end

-- The game sends an event for a page, the run asks for the next.
local function deliver(run, client)
  run:OnResults()
  client.now = client.now + 0.3
end

local function runToEnd(run, client, ticks)
  for _ = 1, ticks or 400 do
    if run.state == "done" or run.state == "failed" then return end
    if run.state == "waiting" or run.state == "receiving" then deliver(run, client) end
    client.now = client.now + 0.1
    run:Tick()
  end
end

describe("Scan: running a scan", function()
  it("asks the game once, then waits for it", function()
    local client = fakeClient(ROWS)
    local run = MakeSpace.Scan.NewRun(client.env)
    assert.are.equal(true, (run:Request()))
    assert.are.equal(1, client.sent)
    assert.are.equal("waiting", run.state)
    for _ = 1, 20 do client.now = client.now + 1 run:Tick() end
    assert.are.equal(1, client.sent)
  end)

  it("asks for the next page on every update, and reads the rows once they are all in", function()
    local client = fakeClient(ROWS)
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    assert.are.equal("receiving", run.state)
    assert.are.equal(1, client.asked)
    run:OnResults()
    assert.are.equal(2, client.asked)
    run:OnResults() -- 12 rows of 10: the last page is in
    assert.are.equal("reading", run.state)
    runToEnd(run, client)
    assert.are.equal("done", run.state)
    assert.are.equal(10, run.total)
    assert.are.equal(10, run.result.Rows)
    assert.are.equal(60, run.result.Ceiling[100])
    assert.is_truthy(run.message:find("items priced from 9 rows", 1, true))
  end)

  it("is done at once when the first page holds everything", function()
    local client = fakeClient(ROWS, { pageSize = 100 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    assert.are.equal("reading", run.state)
    assert.are.equal(0, client.asked)
  end)

  it("ignores the game's updates from before it asked, and after it is done", function()
    local client = fakeClient(ROWS)
    client.env.ready = function() return false end
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults() -- another addon's list, before our query was sent
    assert.are.equal("waiting", run.state)
    assert.are.equal(0, client.asked)
    runToEnd(run, client, 200)
    assert.are.equal("done", run.state)
    run:OnResults()
    assert.are.equal("done", run.state)
  end)

  it("waits for the game to be ready, but not for ever", function()
    local client = fakeClient(ROWS, { readyFlag = true })
    client.ready = false
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    assert.are.equal(0, client.sent)
    client.now = client.now + 5
    run:Tick()
    assert.are.equal(0, client.sent)
    client.ready = true
    run:Tick()
    assert.are.equal(1, client.sent)
    client = fakeClient(ROWS, { readyFlag = true })
    client.ready = false
    run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    client.now = client.now + 11
    run:Tick()
    assert.are.equal(1, client.sent)
  end)

  it("fails, with what to do, when the game sends nothing in a minute", function()
    local client = fakeClient(ROWS)
    client.env.send = function() client.sent = client.sent + 1 end
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    client.now = client.now + 61
    run:Tick()
    assert.are.equal("failed", run.state)
    assert.is_truthy(run.message:find("did not send any prices", 1, true))
  end)

  it("asks for a page again when an update never came, and fails when none comes for 30 seconds", function()
    local client = fakeClient(ROWS, { stuck = true })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    assert.are.equal(1, client.asked)
    client.now = client.now + 4
    run:Tick()
    assert.are.equal(2, client.asked)
    client.now = client.now + 31
    run:Tick()
    assert.are.equal("failed", run.state)
    assert.is_truthy(run.message:find("stopped sending", 1, true))
  end)

  it("fails when the rows it holds fall: something else asked for a list", function()
    local client = fakeClient(ROWS)
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    client.now = client.now + 1.1
    run:Tick()
    client.held = 1
    run:OnResults() -- the game announces the new list
    client.now = client.now + 1.1
    run:Tick()
    assert.are.equal("failed", run.state)
    assert.is_truthy(run.message:find("Something else", 1, true))
  end)

  local function manyRows(count)
    local list = {}
    for i = 1, count do list[i] = { 1000 + i, 0, 0, 100, 5 } end
    return list
  end

  it("counts the pages the game announces instead of reading the whole list each second", function()
    local client = fakeClient(manyRows(40))
    local reads = 0
    local read = client.env.read
    client.env.read = function() reads = reads + 1 return read() end
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    client.now = client.now + 1.1
    run:Tick()
    assert.are.equal(1, reads) -- the first look has to read
    for _ = 1, 3 do
      run:OnResults({ {}, {}, {}, {} }) -- a page that names its rows (the fake client sends it)
      client.now = client.now + 1.1
      run:Tick()
    end
    assert.are.equal(1, reads)
    assert.are.equal(client.held, run:Received())
  end)

  it("reads the list again now and then, and whenever an update names no rows", function()
    local client = fakeClient(manyRows(40))
    local reads = 0
    local read = client.env.read
    client.env.read = function() reads = reads + 1 return read() end
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    client.now = client.now + 1.1
    run:Tick()
    client.now = client.now + 11 -- long enough for a real look again
    run:OnResults({ {} })
    run:Tick()
    assert.are.equal(2, reads)
    run:OnResults() -- no rows named: the list may be another one
    client.now = client.now + 1.1
    run:Tick()
    assert.are.equal(3, reads)
  end)

  it("fails when the game cannot say whether rows are still to come", function()
    local client = fakeClient(ROWS, { noMore = true })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    assert.are.equal("failed", run.state)
  end)

  it("fails on an empty answer", function()
    local client = fakeClient({}, { pageSize = 100 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    assert.are.equal("failed", run.state)
    assert.is_truthy(run.message:find("no prices", 1, true))
  end)

  it("will not start twice at once, and can start again when it is over", function()
    local client = fakeClient(ROWS)
    local run = MakeSpace.Scan.NewRun(client.env)
    assert.are.equal(true, (run:Request()))
    local ok, why = run:Request()
    assert.are.equal(false, ok)
    assert.is_truthy(why:find("already running", 1, true))
    runToEnd(run, client)
    assert.are.equal("done", run.state)
    client.held = 0
    assert.are.equal(true, (run:Request()))
    assert.are.equal("waiting", run.state)
  end)

  it("never reads more rows in a frame than its cap", function()
    local client = fakeClient(ROWS, { pageSize = 100, maxRowsPerTick = 3 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    local ticks = 0
    while run.state == "reading" do run:Tick() ticks = ticks + 1 end
    assert.are.equal(4, ticks) -- 10 rows, 3 at a time
    assert.are.equal("done", run.state)
  end)

  it("stops reading in a frame once its time is used up", function()
    local client = fakeClient(ROWS, { pageSize = 100, msPerCall = 5 })
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    run:OnResults()
    run:Tick()
    assert.are.equal("reading", run.state)
    runToEnd(run, client)
    assert.are.equal("done", run.state)
  end)

  it("reports its progress, by the rows of the last scan when it knows them", function()
    local client = fakeClient(ROWS)
    local run = MakeSpace.Scan.NewRun(client.env)
    run.expected = 20
    assert.are.equal(0, run:Progress())
    run:Request()
    run:OnResults()
    client.now = client.now + 1.1
    run:Tick() -- polls the count: 8 of about 20
    assert.are.equal("receiving", run.state)
    assert.is_truthy(run:Progress() > 0.3 and run:Progress() < 0.4)
    assert.are.equal(8, run:Received())
    runToEnd(run, client)
    assert.are.equal(1, run:Progress())
    assert.are.equal(0, run:Received())
  end)

  it("notes what happened and when", function()
    local client = fakeClient(ROWS)
    local run = MakeSpace.Scan.NewRun(client.env)
    run:Request()
    runToEnd(run, client)
    local text = table.concat(run.trace, "; ")
    assert.is_truthy(text:find("asked the game", 1, true))
    assert.is_truthy(text:find("first rows arrived", 1, true))
    assert.is_truthy(text:find("done: 9 rows used", 1, true))
  end)
end)

-- ---------------------------------------------------------------------------
-- Which ruleset, which house, where it is kept.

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
    assert.are.equal(5000, kept.Ceiling[600])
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
  it("asks for every item, cheapest first, of every quality", function()
    local query
    _G.Enum = { AuctionHouseFilter = { PoorQuality = 1, CommonQuality = 2, EpicQuality = 5 },
                AuctionHouseSortOrder = { Price = 4 } }
    _G.C_AuctionHouse = { SendBrowseQuery = function(q) query = q end }
    MakeSpace.Scan.GameEnv().send()
    assert.are.equal("", query.searchString)
    assert.are.equal(3, #query.filters)
    assert.are.equal(1, query.filters[1])
    assert.are.equal(5, query.filters[3])
    assert.are.equal(4, query.sorts[1].sortOrder)
    assert.are.equal(false, query.sorts[1].reverseSort)
    _G.C_AuctionHouse, _G.Enum = nil, nil
  end)

  it("reads the rows, whether more are to come, and asks for the next page", function()
    local asked = 0
    _G.C_AuctionHouse = {
      GetBrowseResults = function() return { { itemKey = { itemID = 4599 }, minPrice = 150, totalQuantity = 3 } } end,
      HasFullBrowseResults = function() return false end,
      RequestMoreBrowseResults = function() asked = asked + 1 end,
      IsThrottledMessageSystemReady = function() return false end,
    }
    local env = MakeSpace.Scan.GameEnv()
    assert.are.equal(4599, env.read()[1].itemKey.itemID)
    assert.are.equal(true, env.more())
    env.requestMore()
    assert.are.equal(1, asked)
    assert.are.equal(false, env.ready())
    _G.C_AuctionHouse = nil
  end)

  it("says nothing is known when the game cannot say whether rows are to come", function()
    _G.C_AuctionHouse = {}
    assert.is_nil(MakeSpace.Scan.GameEnv().more())
    _G.C_AuctionHouse = nil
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
  local function deps(rows, said)
    local client = fakeClient(rows)
    local d = { playerFaction = "Horde", say = function(text) said[#said + 1] = text end,
                env = client.env, db = {}, market = "Realm One", time = 5, date = "2026-12-08" }
    return d, client
  end
  local function finish(d, client)
    for _ = 1, 400 do
      if not MakeSpace.Scan.IsRunning() then return end
      local phase = MakeSpace.Scan.Phase()
      if phase == "waiting" or phase == "receiving" then MakeSpace.Scan.OnResults() end
      client.now = client.now + 0.1
      MakeSpace.Scan.Tick(d)
    end
  end

  it("says to open the auction house first when it is closed", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[1]:find("Open the auction house", 1, true))
  end)

  it("does not size the bar by an older scan, which counted listings by the hundred thousand", function()
    for _, scan in ipairs({
      { Ceiling = {}, Rows = 387000 },                                       -- no method: an old scan
      { Ceiling = {}, Rows = 387000, method = "replicate" },
      { Ceiling = {}, Rows = 387000, method = MakeSpace.Scan.METHOD },       -- not a sensible size
      { Ceiling = {}, Rows = 12, method = MakeSpace.Scan.METHOD },
    }) do
      reset()
      local d = deps(ROWS, {})
      d.db = { scans = { ["Realm One.Horde"] = scan } }
      MakeSpace.Scan.HouseOpened("Horde", true)
      MakeSpace.Scan.Begin(d)
      assert.is_nil(MakeSpace.Scan.Session.run.expected)
    end
  end)

  it("sizes the progress bar by the rows of the last scan kept for this market", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    d.db = { scans = { ["Realm One.Horde"] = { Ceiling = {}, Rows = 25000, method = MakeSpace.Scan.METHOD } } }
    MakeSpace.Scan.HouseOpened("Horde", true)
    assert.are.equal(true, MakeSpace.Scan.Begin(d))
    assert.are.equal(25000, MakeSpace.Scan.Session.run.expected)
    reset()
    local other = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    MakeSpace.Scan.Begin(other)
    assert.is_nil(MakeSpace.Scan.Session.run.expected)
  end)

  it("tells the tab which part of the scan it is in", function()
    reset()
    local said = {}
    local d, client = deps(ROWS, said)
    assert.is_nil(MakeSpace.Scan.Phase())
    MakeSpace.Scan.HouseOpened("Horde", true)
    MakeSpace.Scan.Begin(d)
    assert.are.equal("waiting", MakeSpace.Scan.Phase())
    MakeSpace.Scan.OnResults()
    assert.are.equal("receiving", MakeSpace.Scan.Phase())
    client.now = client.now + 1.1
    MakeSpace.Scan.Tick(d)
    assert.are.equal(8, MakeSpace.Scan.Received())
    MakeSpace.Scan.OnResults()
    MakeSpace.Scan.OnResults()
    assert.are.equal("reading", MakeSpace.Scan.Phase())
  end)

  it("refuses at the neutral house, an unknown house and the other faction's", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened(nil, true)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("main city", 1, true))
    MakeSpace.Scan.HouseOpened(nil, false)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("Close it and open it again", 1, true))
    MakeSpace.Scan.HouseOpened("Alliance", true)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("main city", 1, true))
    assert.is_nil(said[#said]:find("Alliance", 1, true))
    assert.is_nil(said[#said]:find("neutral", 1, true))
  end)

  it("scans at the player's own house and keeps the result under realm and faction", function()
    reset()
    local said = {}
    local d, client = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    assert.are.equal(true, MakeSpace.Scan.Begin(d))
    assert.are.equal(1, client.sent)
    assert.is_truthy(MakeSpace.Scan.IsRunning())
    finish(d, client)
    assert.is_truthy(not MakeSpace.Scan.IsRunning())
    local kept = MakeSpace.Scan.Stored(d.db, "Realm One", "Horde")
    assert.are.equal(5000, kept.Ceiling[600])
    assert.are.equal("browse", kept.method)
    assert.is_nil(MakeSpace.Scan.Stored(d.db, "Realm One", "Alliance"))
    assert.is_truthy(said[#said]:find("Scan done", 1, true))
  end)

  it("can scan again at once: there is no pause between scans", function()
    reset()
    local said = {}
    local d, client = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    MakeSpace.Scan.Begin(d)
    finish(d, client)
    client.held = 0
    assert.are.equal(true, MakeSpace.Scan.Begin(d))
    assert.are.equal(2, client.sent)
  end)

  it("will not start when the region or ruleset is unknown: the scan could never be used", function()
    reset()
    local said = {}
    local d = deps(ROWS, said)
    d.market = "eu.unknown"
    MakeSpace.Scan.HouseOpened("Horde", true)
    assert.are.equal(false, MakeSpace.Scan.Begin(d))
    assert.is_truthy(said[#said]:find("kind of realm", 1, true))
    assert.is_nil(MakeSpace.Scan.CannotStartBecause("Horde", "eu.PvP"))
  end)

  it("asks the game for the market only when the scan has ended, if given a function", function()
    reset()
    local said, asked = {}, 0
    local d, client = deps(ROWS, said)
    MakeSpace.Scan.HouseOpened("Horde", true)
    MakeSpace.Scan.Begin(d)
    for _ = 1, 400 do
      if not MakeSpace.Scan.IsRunning() then break end
      local phase = MakeSpace.Scan.Phase()
      if phase == "waiting" or phase == "receiving" then MakeSpace.Scan.OnResults() end
      client.now = client.now + 0.1
      MakeSpace.Scan.Tick(function() asked = asked + 1 return d end)
    end
    assert.are.equal(1, asked)
    assert.is_truthy(MakeSpace.Scan.Stored(d.db, "Realm One", "Horde"))
  end)

  it("reports a failed scan once, and a second start is allowed", function()
    reset()
    local said = {}
    local d, client = deps(ROWS, said)
    client.env.send = function() end
    MakeSpace.Scan.HouseOpened("Horde", true)
    MakeSpace.Scan.Begin(d)
    client.now = client.now + 70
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

-- A query the way an addon's whole scan sends it: no text, no category, every quality.
local FILTERS = { PoorQuality = 1, CommonQuality = 2, UncommonQuality = 3, RareQuality = 4, EpicQuality = 5,
                  LegendaryQuality = 6, ArtifactQuality = 7 }
local function wholeQuery(extra)
  local q = { searchString = "", sorts = {}, filters = { 1, 2, 3, 4, 5 }, itemClassFilters = {} }
  for k, v in pairs(extra or {}) do q[k] = v end
  return q
end

describe("Scan: which query asks for everything", function()
  local saved
  local function enum() saved = _G.Enum _G.Enum = { AuctionHouseFilter = FILTERS } end
  local function restore() _G.Enum = saved end

  it("takes a query with no search, no category, no level limit and no filters", function()
    enum()
    local full = MakeSpace.Scan.IsFullQuery({ searchString = "", sorts = {} })
    local noFilters = MakeSpace.Scan.IsFullQuery(wholeQuery({ filters = {} }))
    restore()
    assert.are.equal(true, full)
    assert.are.equal(true, noFilters)
  end)

  it("takes the qualities Poor to Epic, with or without the two rarest", function()
    enum()
    local five = MakeSpace.Scan.IsFullQuery(wholeQuery())
    local seven = MakeSpace.Scan.IsFullQuery(wholeQuery({ filters = { 1, 2, 3, 4, 5, 6, 7 } }))
    restore()
    assert.are.equal(true, five)
    assert.are.equal(true, seven)
  end)

  it("refuses a search for a name", function()
    enum()
    local ok, why = MakeSpace.Scan.IsFullQuery(wholeQuery({ searchString = "linen" }))
    restore()
    assert.are.equal(false, ok)
    assert.is_truthy(why:find("name", 1, true))
  end)

  it("refuses a category, a level limit, and a quality list that leaves one out", function()
    enum()
    local category = MakeSpace.Scan.IsFullQuery(wholeQuery({ itemClassFilters = { { classID = 2 } } }))
    local minLevel = MakeSpace.Scan.IsFullQuery(wholeQuery({ minLevel = 20 }))
    local maxLevel = MakeSpace.Scan.IsFullQuery(wholeQuery({ maxLevel = 30 }))
    local missing = MakeSpace.Scan.IsFullQuery(wholeQuery({ filters = { 1, 2, 3, 4 } }))
    restore()
    assert.are.equal(false, category)
    assert.are.equal(false, minLevel)
    assert.are.equal(false, maxLevel)
    assert.are.equal(false, missing)
  end)

  it("refuses any filter that is not a quality, such as only usable items", function()
    enum()
    local ok, why = MakeSpace.Scan.IsFullQuery(wholeQuery({ filters = { 1, 2, 3, 4, 5, 99 } }))
    restore()
    assert.are.equal(false, ok)
    assert.is_truthy(why:find("filter", 1, true))
  end)

  it("refuses what is not a query", function()
    assert.are.equal(false, (MakeSpace.Scan.IsFullQuery(nil)))
    assert.are.equal(false, (MakeSpace.Scan.IsFullQuery("search")))
  end)
end)

describe("Scan: reading a list another addon asked for", function()
  local saved
  local BIG = {}
  for id = 1, 600 do BIG[id] = { id, 0, 0, 100 + id, 5 } end

  local function setup(options)
    options = options or {}
    saved = _G.Enum
    _G.Enum = { AuctionHouseFilter = FILTERS }
    local session = MakeSpace.Scan.Session
    session.ahOpen, session.house, session.run, session.handled = false, "unknown", nil, true
    session.queryFull, session.captured, session.skipped = false, true, nil
    if options.open ~= false then MakeSpace.Scan.HouseOpened("Horde", true) end
    local said = {}
    local client = fakeClient(options.rows or BIG, { pageSize = options.pageSize or 1000 })
    client.env.send() -- the game holds what the other addon asked for
    local d = { playerFaction = "Horde", say = function(text) said[#said + 1] = text end,
                env = client.env, db = {}, market = "Realm One", time = 5, date = "2026-12-08" }
    return d, client, said
  end
  local function finish(d, client)
    for _ = 1, 400 do
      if not MakeSpace.Scan.IsRunning() then return end
      client.now = client.now + 0.1
      MakeSpace.Scan.Tick(d)
    end
  end
  local function done() _G.Enum = saved end

  it("reads the whole list once, quietly, and keeps it", function()
    local d, client, said = setup()
    MakeSpace.Scan.NoteQuery(wholeQuery())
    assert.are.equal(true, MakeSpace.Scan.Capture(d))
    finish(d, client)
    done()
    assert.is_truthy(MakeSpace.Scan.Stored(d.db, "Realm One", "Horde"))
    assert.are.equal(600, MakeSpace.Scan.Stored(d.db, "Realm One", "Horde").stats.items)
    assert.are.equal(1, #said)
    assert.is_truthy(said[1]:find("Read the prices from the auction house", 1, true))
    assert.is_truthy(said[1]:find("600", 1, true))
    assert.is_truthy(MakeSpace.Scan.TraceText():find("another addon", 1, true))
  end)

  it("does not read the same list twice", function()
    local d, client = setup()
    MakeSpace.Scan.NoteQuery(wholeQuery())
    MakeSpace.Scan.Capture(d)
    finish(d, client)
    local again = MakeSpace.Scan.Capture(d)
    done()
    assert.are.equal(false, again)
  end)

  it("waits while the game is still sending the list", function()
    local d, client = setup({ pageSize = 100 })
    MakeSpace.Scan.NoteQuery(wholeQuery())
    local early = MakeSpace.Scan.Capture(d)
    client.env.requestMore()
    local still = MakeSpace.Scan.Capture(d)
    for _ = 1, 10 do client.env.requestMore() end
    local complete = MakeSpace.Scan.Capture(d)
    done()
    assert.are.equal(false, early)
    assert.are.equal(false, still)
    assert.are.equal(true, complete)
  end)

  it("leaves a list that was asked for with a search or a filter", function()
    local d = setup()
    MakeSpace.Scan.NoteQuery(wholeQuery({ searchString = "linen" }))
    local taken = MakeSpace.Scan.Capture(d)
    local trace = MakeSpace.Scan.TraceText()
    done()
    assert.are.equal(false, taken)
    assert.is_truthy(trace:find("not taken", 1, true))
    assert.is_truthy(trace:find("name", 1, true))
  end)

  it("takes nothing before any query has been seen", function()
    local d = setup()
    local taken = MakeSpace.Scan.Capture(d)
    done()
    assert.are.equal(false, taken)
  end)

  it("takes a list only while the auction house is open, and says why not in the trace", function()
    local d = setup({ open = false })
    MakeSpace.Scan.NoteQuery(wholeQuery())
    local taken = MakeSpace.Scan.Capture(d)
    local trace = MakeSpace.Scan.TraceText()
    done()
    assert.are.equal(false, taken)
    assert.is_truthy(trace:find("not taken", 1, true))
  end)

  it("takes nothing from someone else's auction house", function()
    local d = setup({ open = false })
    MakeSpace.Scan.HouseOpened("Alliance", true)
    MakeSpace.Scan.NoteQuery(wholeQuery())
    local taken = MakeSpace.Scan.Capture(d)
    done()
    assert.are.equal(false, taken)
  end)

  it("says nothing in chat when the list is too short to be the whole house", function()
    local d, client, said = setup({ rows = ROWS })
    MakeSpace.Scan.NoteQuery(wholeQuery())
    MakeSpace.Scan.Capture(d)
    finish(d, client)
    local trace = MakeSpace.Scan.TraceText()
    local kept = MakeSpace.Scan.Stored(d.db, "Realm One", "Horde")
    done()
    assert.are.equal(0, #said)
    assert.is_nil(kept)
    assert.is_truthy(trace:find("too short", 1, true))
  end)

  it("does not try a list again after it was left, until a new query comes", function()
    local d, client = setup({ rows = ROWS })
    MakeSpace.Scan.NoteQuery(wholeQuery())
    MakeSpace.Scan.Capture(d)
    finish(d, client)
    local again = MakeSpace.Scan.Capture(d)
    done()
    assert.are.equal(false, again)
  end)

  it("sends the game's updates to a scan of its own first", function()
    local d, client, said = setup()
    MakeSpace.Scan.NoteQuery(wholeQuery())
    assert.are.equal(true, MakeSpace.Scan.Begin(d))
    -- Begin asked, and the query it sent is its own: nothing is taken a second time.
    MakeSpace.Scan.OnResults(d)
    finish(d, client)
    done()
    assert.is_truthy(said[#said]:find("Scan done", 1, true))
    assert.is_nil(MakeSpace.Scan.TraceText():find("another addon", 1, true))
  end)
end)

describe("Scan: the hint at the auction house", function()
  local NOW = 100 * 86400
  local function ctx(extra)
    local c = { auctionator = true, ownHouse = true, knownMarket = true, usable = false, running = false }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
  end

  it("shows when Auctionator is installed and no recent prices are in use", function()
    assert.are.equal(true, (MakeSpace.Scan.ShouldHint({}, ctx(), NOW)))
  end)

  it("never shows without Auctionator: the tab has the scan button", function()
    assert.are.equal(false, (MakeSpace.Scan.ShouldHint({}, ctx({ auctionator = false }), NOW)))
  end)

  it("never shows when prices are in use, at a house a scan cannot use, or while scanning", function()
    for _, extra in ipairs({ { usable = true }, { ownHouse = false }, { knownMarket = false }, { running = true } }) do
      assert.are.equal(false, (MakeSpace.Scan.ShouldHint({}, ctx(extra), NOW)))
    end
  end)

  it("shows once a day at most", function()
    local db = {}
    MakeSpace.Scan.HintShown(db, NOW)
    assert.are.equal(false, (MakeSpace.Scan.ShouldHint(db, ctx(), NOW + 2 * 3600)))
    assert.are.equal(false, (MakeSpace.Scan.ShouldHint(db, ctx(), NOW + 19 * 3600)))
    assert.are.equal(true, (MakeSpace.Scan.ShouldHint(db, ctx(), NOW + 21 * 3600)))
  end)

  it("says what is missing and what to do, in one line", function()
    local text = MakeSpace.Scan.HINT_TEXT
    assert.is_truthy(text:find("no recent prices", 1, true))
    assert.is_truthy(text:find("Scan with Auctionator", 1, true))
    assert.is_nil(text:find("\n", 1, true))
  end)
end)

describe("Scan: the age nudge at the auction house", function()
  local function ctx(extra)
    local c = { ownHouse = true, knownMarket = true, running = false, scanTime = 5000, ageDays = 3 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
  end

  it("is due at 3 days and again at 6, but not before", function()
    assert.is_nil(MakeSpace.Scan.AgeNudge({}, ctx({ ageDays = 0 })))
    assert.is_nil(MakeSpace.Scan.AgeNudge({}, ctx({ ageDays = 2 })))
    assert.are.equal(3, MakeSpace.Scan.AgeNudge({}, ctx({ ageDays = 3 })))
    assert.are.equal(3, MakeSpace.Scan.AgeNudge({}, ctx({ ageDays = 5 })))
    assert.are.equal(6, MakeSpace.Scan.AgeNudge({}, ctx({ ageDays = 6 })))
  end)

  it("says each threshold once per scan, and the day-6 line even after the day-3 one", function()
    local db = {}
    MakeSpace.Scan.NudgeShown(db, 5000, 3)
    assert.is_nil(MakeSpace.Scan.AgeNudge(db, ctx({ ageDays = 4 })))
    assert.are.equal(6, MakeSpace.Scan.AgeNudge(db, ctx({ ageDays = 6 })))
    MakeSpace.Scan.NudgeShown(db, 5000, 6)
    assert.is_nil(MakeSpace.Scan.AgeNudge(db, ctx({ ageDays = 6 })))
  end)

  it("starts over for a newer scan", function()
    local db = {}
    MakeSpace.Scan.NudgeShown(db, 5000, 6)
    assert.are.equal(3, MakeSpace.Scan.AgeNudge(db, ctx({ scanTime = 9000, ageDays = 3 })))
  end)

  it("says nothing without a scan in use, away from your house, or while scanning", function()
    assert.is_nil(MakeSpace.Scan.AgeNudge({}, ctx({ scanTime = false, ageDays = false })))
    for _, extra in ipairs({ { ownHouse = false }, { knownMarket = false }, { running = true } }) do
      assert.is_nil(MakeSpace.Scan.AgeNudge({}, ctx(extra)))
    end
  end)

  it("says the age, how to scan, and warns of the cutoff on day 6", function()
    local early = MakeSpace.Scan.NudgeText(3, true)
    assert.is_truthy(early:find("3 days old", 1, true))
    assert.is_truthy(early:find("Scan with Auctionator", 1, true))
    assert.is_nil(early:find("stop being used", 1, true))
    local late = MakeSpace.Scan.NudgeText(6, false)
    assert.is_truthy(late:find("6 days old", 1, true))
    assert.is_truthy(late:find("stop being used after 7 days", 1, true))
    assert.is_truthy(late:find("Make Space tab", 1, true))
    assert.is_nil(late:find("\n", 1, true))
  end)
end)

describe("Scan: region", function()
  it("reads the region from a Forever realm name", function()
    assert.are.equal("eu", MakeSpace.Scan.RegionOf("CAMWOWEU4Realm2PvP", nil))
    assert.are.equal("us", MakeSpace.Scan.RegionOf("CAMWOWUS1Realm1", 3))
  end)

  it("falls back to the region id when the name says nothing", function()
    assert.are.equal("eu", MakeSpace.Scan.RegionOf("Stormrage", 3))
    assert.are.equal("us", MakeSpace.Scan.RegionOf(nil, 1))
  end)

  it("is nil for a region the data does not cover", function()
    assert.is_nil(MakeSpace.Scan.RegionOf("Stormrage", 5))
    assert.is_nil(MakeSpace.Scan.RegionOf("CAMWOWKR1Realm1", nil))
    assert.is_nil(MakeSpace.Scan.RegionOf(nil, nil))
  end)
end)
