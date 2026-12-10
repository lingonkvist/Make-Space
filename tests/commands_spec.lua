-- MakeSpace: command parsing and override list tests

_G.MakeSpace = nil
_G.MakeSpaceDB = { version = 1 }
_G.MakeSpaceAccountDB = { marks = {} }

dofile("src/settings.lua")
dofile("src/overrides.lua")
dofile("src/curves.lua")
dofile("src/auction.lua")
dofile("src/scan.lua")
dofile("src/scanui.lua")
dofile("src/commands.lua")

describe("Commands.TierLines", function()
  local saved
  local function lines(api)
    return table.concat(MakeSpace.Commands.TierLines(api), "\n")
  end

  it("checks every item against what the game says", function()
    saved = MakeSpace.Data and MakeSpace.Data.ConsumableTiers
    MakeSpace.Data = MakeSpace.Data or {}
    dofile("data/consumable_tiers.lua")
    local info = {
      [3928] = { "Superior Healing Potion", 35, 0 },
      [13446] = { "Major Healing Potion", 50, 0 },     -- needs more than the table says
      [1710] = { "Greater Healing Potion", 21, 1 },    -- binds when picked up
      [929] = { "Healing Pot", 12, 0 },                -- called something else
    }
    local text = lines({
      itemInfo = function(id) local row = info[id]; if row then return row[1], row[2], row[3] end end,
      isKnown = function(spell) return false end,
    })
    assert.is_truthy(text:find("Superior Healing Potion (level 35): 3928 ok", 1, true))
    assert.is_truthy(text:find("13446 needs level 50", 1, true))
    assert.is_truthy(text:find("1710 binds when picked up", 1, true))
    assert.is_truthy(text:find('929 is called "Healing Pot"', 1, true))
    assert.is_truthy(text:find("118 not loaded yet", 1, true))
    assert.is_truthy(text:find("Run this again in a moment", 1, true))
  end)

  it("says which bandage recipes you know and which is the best", function()
    local recipe, id
    for _, bandage in ipairs(MakeSpace.Data.ConsumableTiers.bandages) do
      if bandage.name == "Wool Bandage" then recipe, id = bandage.recipe, bandage.id end
    end
    local text = lines({
      itemInfo = function() end,
      isKnown = function(spell) return spell == recipe end,
      bestBandageID = id,
    })
    assert.is_truthy(text:find("Wool Bandage (" .. id .. "), recipe " .. recipe .. ": known", 1, true))
    assert.is_truthy(text:find("Linen Bandage", 1, true))
    assert.is_truthy(text:find(": not known", 1, true))
    assert.is_truthy(text:find("Best bandage you can make: Wool Bandage", 1, true))
  end)

  it("cannot check recipes when the game has no such call, and has none then", function()
    local text = lines({ itemInfo = function() end })
    assert.is_truthy(text:find(": cannot check", 1, true))
    assert.is_truthy(text:find("Best bandage you can make: none", 1, true))
    MakeSpace.Data.ConsumableTiers = saved
  end)

  it("has nothing to say without tier data", function()
    assert.are.equal("No tier data is loaded.", lines({ itemInfo = function() end }))
  end)
end)

describe("Commands.ParseItemID", function()
  it("reads the ID out of a shift-clicked item link", function()
    local link = "|cff1eff00|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r"

    assert.are.equal(2589, MakeSpace.Commands.ParseItemID(link))
  end)

  it("accepts a bare numeric ID", function()
    assert.are.equal(2589, MakeSpace.Commands.ParseItemID("2589"))
  end)

  it("resolves a name through the injected lookup", function()
    local lookup = function(name)
      if name == "Linen Cloth" then return "|Hitem:2589::|h[Linen Cloth]|h" end
    end

    assert.are.equal(2589, MakeSpace.Commands.ParseItemID("Linen Cloth", lookup))
  end)

  it("returns nil for an unknown name or empty text", function()
    local lookup = function() return nil end

    assert.is_nil(MakeSpace.Commands.ParseItemID("Nonsense", lookup))
    assert.is_nil(MakeSpace.Commands.ParseItemID(""))
    assert.is_nil(MakeSpace.Commands.ParseItemID(nil))
  end)
end)

describe("Item marks", function()
  it("one mark per item: the last one set wins", function()
    MakeSpace.Overrides.Set(100, "yellow", "Thing")
    MakeSpace.Overrides.Set(100, "none", "Thing")

    assert.is_truthy(MakeSpace.Overrides.IsKept(100))
    assert.is_false(MakeSpace.Overrides.IsFlagged(100))
    assert.are.equal("none", MakeSpace.Overrides.Get(100))

    MakeSpace.Overrides.Set(100, "green")

    assert.is_truthy(MakeSpace.Overrides.IsMarkedGreen(100))
    assert.are.equal("Thing", MakeSpaceAccountDB.marks[100].name) -- the name stays
  end)

  it("default or nil goes back to the normal rules, and says whether anything changed", function()
    MakeSpace.Overrides.Set(200, "none", "Thing")

    assert.is_true(MakeSpace.Overrides.Set(200, "default"))
    assert.is_false(MakeSpace.Overrides.Set(200, nil))
    assert.is_nil(MakeSpace.Overrides.Get(200))
    assert.is_true(MakeSpace.Overrides.Set(201, "green"))
    assert.is_true(MakeSpace.Overrides.Set(201, nil))
    assert.is_false(MakeSpace.Overrides.Set(201, nil))
  end)

  it("an unknown mark is refused", function()
    assert.is_false(MakeSpace.Overrides.Set(300, "purple"))
    assert.is_nil(MakeSpace.Overrides.Get(300))
  end)

  it("counts the marks of each kind", function()
    MakeSpaceAccountDB.marks = {}
    MakeSpace.Overrides.Set(1, "green")
    MakeSpace.Overrides.Set(2, "green")
    MakeSpace.Overrides.Set(3, "none")

    local counts = MakeSpace.Overrides.Counts()
    assert.are.equal(2, counts.green)
    assert.are.equal(0, counts.yellow)
    assert.are.equal(1, counts.none)
  end)
end)

describe("Commands.SplitInput", function()
  it("splits a command from its argument at the first space", function()
    local cmd, argument = MakeSpace.Commands.SplitInput("  keep Linen Cloth ")
    assert.are.equal("keep", cmd)
    assert.are.equal("Linen Cloth", argument)
  end)

  it("splits where a shift-clicked link starts when there is no space", function()
    local link = "|cnIQ1:|Hitem:5060::::::::24:1488::::::|h[Thieves' Tools]|h|r"
    local cmd, argument = MakeSpace.Commands.SplitInput("why" .. link)
    assert.are.equal("why", cmd)
    assert.are.equal(5060, MakeSpace.Commands.ParseItemID(argument))
  end)

  it("treats an empty message as no command", function()
    assert.are.equal("", (MakeSpace.Commands.SplitInput("")))
    assert.are.equal("", (MakeSpace.Commands.SplitInput(nil)))
  end)
end)

describe("Commands.SummaryLine", function()
  MakeSpace.Verdict = MakeSpace.Verdict or {}
  MakeSpace.Verdict.FormatMoney = MakeSpace.Verdict.FormatMoney or function(copper) return copper .. "c" end

  it("says greens with their vendor value and yellows", function()
    local line = MakeSpace.Commands.SummaryLine({ green = 9, yellow = 5, greenValue = 214 })
    assert.are.equal("9 green (214c at a vendor), 5 yellow", line)
  end)

  it("leaves out what is zero", function()
    assert.are.equal("5 yellow", MakeSpace.Commands.SummaryLine({ green = 0, yellow = 5, greenValue = 0 }))
    assert.are.equal("2 green (30c at a vendor)", MakeSpace.Commands.SummaryLine({ green = 2, yellow = 0, greenValue = 30 }))
  end)

  it("gives nothing when nothing is marked", function()
    assert.is_nil(MakeSpace.Commands.SummaryLine({ green = 0, yellow = 0, greenValue = 0 }))
  end)
end)

describe("Commands: one list of setup facts for status and report", function()
  local facts = {
    { key = "bagUIs", label = "Bag UIs painted", read = function() return "Baganator" end },
    { key = "broken", label = "Broken", read = function() error("boom") end },
    { key = "absent", label = "Absent", read = function() return nil end },
    { key = "lastScanError", label = "Last scan error", read = function() return "none" end, reportOnly = true },
  }

  it("reads each fact on its own, so one failure loses nothing else", function()
    local read = MakeSpace.Commands.ReadFacts(facts)
    assert.are.equal(3, #read)
    assert.are.equal("Baganator", read[1].value)
    assert.is_truthy(read[2].value:find("^error: "))
    assert.are.equal("none", read[3].value)
  end)

  it("leaves out a fact that has nothing to say", function()
    for _, fact in ipairs(MakeSpace.Commands.ReadFacts(facts)) do
      assert.is_truthy(fact.key ~= "absent")
    end
  end)

  it("prints the facts for status, without the ones only a report needs", function()
    local lines = MakeSpace.Commands.StatusLines(MakeSpace.Commands.ReadFacts(facts))
    assert.are.equal("  Bag UIs painted: Baganator", lines[1])
    assert.are.equal(2, #lines)
  end)

  it("lists every fact as key=value for the report", function()
    local lines = MakeSpace.Commands.ReportLines(MakeSpace.Commands.ReadFacts(facts))
    assert.are.equal("bagUIs=Baganator", lines[1])
    assert.are.equal("lastScanError=none", lines[3])
    assert.are.equal(3, #lines)
  end)

  it("the real facts hold what status shows, so a report carries it too", function()
    local keys = {}
    for _, fact in ipairs(MakeSpace.Commands.SetupFacts()) do keys[fact.key] = true end
    for _, key in ipairs({ "bagUIs", "bagsScanned", "professionState", "dots", "data", "auctionPrices",
        "livePrices", "ownScan", "settings", "safetyChecks", "marks", "scanTime" }) do
      assert.is_truthy(keys[key], key)
    end
  end)
end)

describe("Commands: the own scan fact", function()
  local function fact()
    for _, f in ipairs(MakeSpace.Commands.SetupFacts()) do if f.key == "ownScan" then return f end end
  end

  it("says there is no scan yet, and which house is open once one opens", function()
    _G.UnitFactionGroup = function() return "Horde" end
    _G.GetNormalizedRealmName = function() return "RealmOne" end
    MakeSpace.Scan.Session.ahOpen, MakeSpace.Scan.Session.house = false, "unknown"
    assert.is_truthy(fact().read():find("none yet", 1, true))
    assert.is_truthy(fact().read():find("auction house closed", 1, true))
    MakeSpace.Scan.HouseOpened(nil, true)
    assert.is_truthy(fact().read():find("auction house open: neutral", 1, true))
    MakeSpace.Scan.HouseClosed()
    assert.is_truthy(fact().read():find("auction house closed", 1, true))
    assert.is_nil(fact().read():find("auction house open", 1, true))
    MakeSpace.Scan.Session.ahOpen, MakeSpace.Scan.Session.house = false, "unknown"
    _G.UnitFactionGroup, _G.GetNormalizedRealmName = nil, nil
  end)

  it("reads a stored scan for this realm and faction", function()
    _G.UnitFactionGroup = function() return "Horde" end
    _G.GetNormalizedRealmName = function() return "RealmOne" end
    MakeSpaceAccountDB.scans = nil
    MakeSpace.Scan.Store(MakeSpaceAccountDB, (MakeSpace.Scan.GameKey()), "Horde",
        { Ceiling = { [1] = 5 }, Variant = {}, AboveCap = {}, stats = { items = 1 } },
        { time = 100, date = "2026-12-08" })
    assert.is_truthy(fact().read():find("2026-12-08", 1, true))
    MakeSpaceAccountDB.scans = nil
    _G.UnitFactionGroup, _G.GetNormalizedRealmName = nil, nil
  end)
end)

describe("Commands: report facts and the report's own header", function()
  it("no fact reuses a header key, since a reader of the report takes the last one", function()
    local header = { makespace = true, wow = true, class = true, race = true, faction = true,
      level = true, professions = true, columns = true }
    for _, fact in ipairs(MakeSpace.Commands.SetupFacts()) do
      assert.is_nil(header[fact.key], fact.key)
    end
  end)
end)

describe("Commands: the list of commands", function()
  local function run(text)
    local printed = {}
    local savedPrint, savedList = _G.print, _G.SlashCmdList
    _G.print = function(...)
      local parts = {}
      for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
      printed[#printed + 1] = table.concat(parts, " ")
    end
    _G.SlashCmdList = {}
    MakeSpace.Commands.Init()
    _G.SlashCmdList.MAKESPACE(text)
    _G.print, _G.SlashCmdList = savedPrint, savedList
    return printed
  end

  it("one name for each job: report, and mark with a value", function()
    local names = {}
    for _, name in ipairs(MakeSpace.Commands.Names()) do names[name] = true end
    assert.is_truthy(names.report)
    assert.is_truthy(names.mark)
    for _, gone in ipairs({ "dump", "keep", "flag", "reset" }) do
      assert.is_nil(names[gone], gone)
    end
  end)

  it("says a removed name is unknown instead of doing something", function()
    for _, gone in ipairs({ "dump", "keep", "flag", "reset" }) do
      assert.is_truthy(run(gone)[1]:find("Unknown command: " .. gone, 1, true), gone)
    end
  end)

  it("help lists every command there is, and only those", function()
    local listed = {}
    for _, line in ipairs(run("help")) do
      local word = line:match("^%s*/makespace (%a+)")
      if word then listed[word] = true end
    end
    local names = MakeSpace.Commands.Names()
    for _, name in ipairs(names) do assert.is_truthy(listed[name], name) end
    local count = 0
    for _ in pairs(listed) do count = count + 1 end
    assert.are.equal(#names, count)
  end)
end)

describe("Commands: choosing the price source", function()
  it("reads auctionator or tsm from what was typed", function()
    assert.are.equal("tsm", MakeSpace.Commands.ParsePriceSource("tsm"))
    assert.are.equal("tsm", MakeSpace.Commands.ParsePriceSource("  TSM "))
    assert.are.equal("tsm", MakeSpace.Commands.ParsePriceSource("TradeSkillMaster"))
    assert.are.equal("auctionator", MakeSpace.Commands.ParsePriceSource("auctionator"))
    assert.are.equal("auctionator", MakeSpace.Commands.ParsePriceSource("Auctionator first"))
    assert.is_nil(MakeSpace.Commands.ParsePriceSource(""))
    assert.is_nil(MakeSpace.Commands.ParsePriceSource("snapshot"))
    assert.is_nil(MakeSpace.Commands.ParsePriceSource(nil))
  end)

  it("saves the choice as an account setting and tells the change listener", function()
    local printed, heard = {}, {}
    local savedPrint, savedList = _G.print, _G.SlashCmdList
    _G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
    _G.SlashCmdList = {}
    _G.MakeSpaceAccountDB = {}
    MakeSpace.Settings.onChange = function(key) heard[#heard + 1] = key end
    MakeSpace.Live = { PriceSource = function() return MakeSpace.Settings.Get("priceSource") end,
                       Api = function() return {} end, TsmApi = function() return {} end }
    MakeSpace.Commands.Init()
    _G.SlashCmdList.MAKESPACE("prices tsm")
    _G.print, _G.SlashCmdList = savedPrint, savedList
    MakeSpace.Settings.onChange = nil
    assert.are.equal("tsm", _G.MakeSpaceAccountDB.settings.priceSource)
    assert.are.equal(1, #heard)
    assert.are.equal("priceSource", heard[1])
    assert.is_truthy(printed[1]:find("TradeSkillMaster first", 1, true))
    _G.MakeSpaceAccountDB = nil
  end)

  it("says which of the two it cannot find, so the order is not mistaken for both being there", function()
    local printed = {}
    local savedPrint, savedList = _G.print, _G.SlashCmdList
    _G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
    _G.SlashCmdList = {}
    _G.MakeSpaceAccountDB = {}
    MakeSpace.Live = { PriceSource = function() return MakeSpace.Settings.Get("priceSource") end,
                       Api = function() return nil end, TsmApi = function() return {} end }
    MakeSpace.Commands.Init()
    _G.SlashCmdList.MAKESPACE("prices")
    _G.SlashCmdList.MAKESPACE("prices tsm")
    _G.print, _G.SlashCmdList = savedPrint, savedList
    assert.are.equal("[Make Space] Live prices: Auctionator first, then TradeSkillMaster (Auctionator not found)",
        (printed[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    assert.is_truthy(printed[2]:find("TradeSkillMaster first, then Auctionator (Auctionator not found)", 1, true))
    _G.MakeSpaceAccountDB = nil
  end)

  it("tells what it takes when the word is not one of them, and changes nothing", function()
    local printed = {}
    local savedPrint, savedList = _G.print, _G.SlashCmdList
    _G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
    _G.SlashCmdList = {}
    _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm" } }
    MakeSpace.Commands.Init()
    _G.SlashCmdList.MAKESPACE("prices snapshot")
    _G.print, _G.SlashCmdList = savedPrint, savedList
    assert.are.equal("tsm", _G.MakeSpaceAccountDB.settings.priceSource)
    assert.is_truthy(printed[1]:find("Usage: /makespace prices auctionator|tsm", 1, true))
    _G.MakeSpaceAccountDB = nil
  end)
end)

describe("Commands: settings", function()
  local function run(text, panelOpens)
    local printed = {}
    local savedPrint, savedList = _G.print, _G.SlashCmdList
    _G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
    _G.SlashCmdList = {}
    local opened = 0
    MakeSpace.SettingsPanel = { Open = function() opened = opened + 1; return panelOpens end }
    MakeSpace.Commands.Init()
    _G.SlashCmdList.MAKESPACE(text)
    _G.print, _G.SlashCmdList = savedPrint, savedList
    return printed, opened
  end

  it("settings opens the options panel", function()
    local printed, opened = run("settings", true)
    assert.are.equal(1, opened)
    assert.are.equal(0, #printed)
  end)

  it("says so when the panel cannot be opened, and where the price order still can be set", function()
    local printed, opened = run("settings", false)
    assert.are.equal(1, opened)
    assert.is_truthy(printed[1]:find("options panel", 1, true))
    assert.is_truthy(printed[1]:find("/makespace prices", 1, true))
  end)

  it("pulse is no longer a command: the panel has it", function()
    local names = {}
    for _, name in ipairs(MakeSpace.Commands.Names()) do names[name] = true end
    assert.is_truthy(names.settings)
    assert.is_nil(names.pulse)
    assert.is_truthy(run("pulse")[1]:find("Unknown command: pulse", 1, true))
  end)

  it("lists every setting with its value, for status and the report", function()
    _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm", showYellow = false } }
    assert.are.equal("priceSource tsm, cheapIsSafe on, showYellow off, vendorPulse on, makeRoomPlan on, tooltipVerdict on, tooltipUses on",
      MakeSpace.Commands.SettingsText())
    _G.MakeSpaceAccountDB = nil
  end)

  it("notes a yellow dot the player has hidden, and says nothing for anything else", function()
    _G.MakeSpaceAccountDB = { settings = { showYellow = false } }
    assert.is_truthy(MakeSpace.Commands.SettingNote({ verdict = "yellow" }):find("Show yellow dots", 1, true))
    assert.is_nil(MakeSpace.Commands.SettingNote({ verdict = "green" }))
    assert.is_nil(MakeSpace.Commands.SettingNote({}))
    _G.MakeSpaceAccountDB = nil
    assert.is_nil(MakeSpace.Commands.SettingNote({ verdict = "yellow" }))
  end)
end)

describe("Commands.SummaryLine with yellow dots turned off", function()
  it("counts only what is drawn", function()
    _G.MakeSpaceAccountDB = { settings = { showYellow = false } }
    assert.are.equal("2 green (30c at a vendor)",
      MakeSpace.Commands.SummaryLine({ green = 2, yellow = 5, greenValue = 30 }))
    assert.is_nil(MakeSpace.Commands.SummaryLine({ green = 0, yellow = 5, greenValue = 0 }))
    _G.MakeSpaceAccountDB = nil
  end)
end)

describe("Commands.AuctionLines", function()
  local function lines(item, data)
    MakeSpace.Data = data
    MakeSpace.Verdict = MakeSpace.Verdict or {}
    MakeSpace.Verdict.FormatMoney = MakeSpace.Verdict.FormatMoney or tostring
    local text = table.concat(MakeSpace.Commands.AuctionLines(item, {}), "\n")
    MakeSpace.Data = nil
    return text
  end

  it("says nothing for an item that cannot be auctioned", function()
    assert.are.equal("", lines({ id = 1, isBound = true, sellPrice = 10 }, {}))
  end)

  it("shows the scan's answer, the price judged by, and the limit", function()
    local text = lines({ id = 1, sellPrice = 100, classID = 15 }, { AuctionPriceCeiling = { [1] = 900 } })
    assert.is_truthy(text:find("your scan: 900c, the item's lowest price", 1, true))
    assert.is_truthy(text:find("price judged by: 900c", 1, true))
    assert.is_truthy(text:find("auction price limit for vendoring", 1, true))
  end)

  it("shows which version the price is for on gear with versions", function()
    local data = { AuctionVariantCeiling = { [2] = { ["36:0"] = 400 } }, AuctionPriceCeiling = { [2] = 1200 } }
    local text = lines({ id = 2, sellPrice = 100, classID = 4, versionKey = "36:0", bonusKey = "12753" }, data)
    assert.is_truthy(text:find("version 36:0", 1, true))
    assert.is_truthy(text:find("an item with versions", 1, true))
    assert.is_truthy(text:find("price judged by: 400c, this version's own lowest price", 1, true))
  end)

  it("lists every version the scan holds, cheapest first, and marks yours", function()
    local data = { AuctionVariantCeiling = { [2] = { ["36:0"] = 400, ["36:7"] = 2500, ["36:9"] = 90 } },
                   AuctionPriceCeiling = { [2] = 2500 } }
    local text = lines({ id = 2, sellPrice = 100, classID = 4, versionKey = "36:0", bonusKey = "12753" }, data)
    local list = text:match("versions in your scan[^\n]*")
    local first, second, third = list:find("36:9", 1, true), list:find("36:0", 1, true), list:find("36:7", 1, true)
    assert.is_truthy(first and second and third and first < second and second < third)
    assert.is_truthy(list:find("(yours)", 1, true))
  end)

  it("says what the scan holds for an item you do not carry, with no version picked", function()
    local data = { AuctionVariantCeiling = { [2] = { ["36:0"] = 400, ["36:7"] = 2500 } }, AuctionPriceCeiling = { [2] = 2500 } }
    local text = lines({ id = 2, sellPrice = 100, classID = 4 }, data)
    assert.is_truthy(text:find("comes in 2 priced versions", 1, true))
    assert.is_truthy(text:find("36:7", 1, true))
    assert.is_nil(text:find("(yours)", 1, true))
  end)

  it("says so when the item is not in the scan", function()
    local text = lines({ id = 3, sellPrice = 100 }, { AuctionPriceCeiling = {} })
    assert.is_truthy(text:find("not in your scan", 1, true))
    assert.is_truthy(text:find("price judged by: nothing, so no green", 1, true))
  end)
end)

describe("Commands.CopyLine", function()
  it("shows where a copy is, its version, the scan and live prices, and its verdict", function()
    MakeSpace.Data = { AuctionVariantCeiling = { [2] = { ["36:0"] = 400, ["36:7"] = 2500 } },
                       AuctionPriceCeiling = { [2] = 2500 } }
    MakeSpace.Verdict = MakeSpace.Verdict or {}
    MakeSpace.Verdict.FormatMoney = MakeSpace.Verdict.FormatMoney or tostring
    local item = { id = 2, sellPrice = 100, classID = 4, versionKey = "36:7", bonusKey = "12753", livePrice = 90 }
    local line = MakeSpace.Commands.CopyLine({ bag = 1, slot = 4, item = item,
      result = { verdict = "green", reason = "Sells for more at a vendor" } })
    MakeSpace.Data = nil
    assert.is_truthy(line:find("bag 1 slot 4", 1, true))
    assert.is_truthy(line:find("version 36:7", 1, true))
    assert.is_truthy(line:find("scan 2500c (version)", 1, true))
    assert.is_truthy(line:find("live 90c", 1, true))
    assert.is_truthy(line:find("green, Sells for more at a vendor", 1, true))
  end)

  it("says none for a copy with no scan price, live price or verdict", function()
    MakeSpace.Data = { AuctionPriceCeiling = {} }
    local line = MakeSpace.Commands.CopyLine({ bag = 0, slot = 1, item = { id = 9, sellPrice = 5 }, result = {} })
    MakeSpace.Data = nil
    assert.is_truthy(line:find("scan none", 1, true))
    assert.is_truthy(line:find("live none", 1, true))
    assert.is_truthy(line:find("no dot", 1, true))
  end)
end)

describe("Commands.RowLines", function()
  local function setup()
    MakeSpace.Verdict = MakeSpace.Verdict or {}
    MakeSpace.Verdict.FormatMoney = MakeSpace.Verdict.FormatMoney or tostring
  end

  it("shows each row of the item with its key fields, its price, and what was stored", function()
    setup()
    local rows = {
      { itemKey = { itemID = 5, itemLevel = 21, itemSuffix = 14336 }, minPrice = 5900, totalQuantity = 1 },
      { itemKey = { itemID = 5, itemLevel = 21, itemSuffix = 14300 }, minPrice = 1999, totalQuantity = 2 },
      { itemKey = { itemID = 6, itemLevel = 1, itemSuffix = 0 }, minPrice = 10, totalQuantity = 9 },
    }
    local text = table.concat(MakeSpace.Commands.RowLines(5, rows, { ["21:14336"] = 800 }, {}), "\n")
    assert.is_truthy(text:find("2 of 3 browse rows", 1, true))
    assert.is_truthy(text:find("itemID=5 itemLevel=21 itemSuffix=14336", 1, true))
    assert.is_truthy(text:find("stored for 21:14336: 800", 1, true))
    assert.is_truthy(text:find("stored for 21:14300: nothing", 1, true))
    assert.is_nil(text:find("itemID=6", 1, true))
  end)

  it("marks rows that share a version key", function()
    setup()
    local rows = {
      { itemKey = { itemID = 5, itemLevel = 21, itemSuffix = 7, other = 1 }, minPrice = 800, totalQuantity = 1 },
      { itemKey = { itemID = 5, itemLevel = 21, itemSuffix = 7, other = 2 }, minPrice = 5900, totalQuantity = 1 },
    }
    local text = table.concat(MakeSpace.Commands.RowLines(5, rows, nil, {}), "\n")
    assert.is_truthy(text:find("SHARES ITS VERSION KEY", 1, true))
    assert.is_truthy(text:find("other=2", 1, true))
  end)

  it("lists the full key of each copy you carry, and says when there is no browse list", function()
    setup()
    local text = table.concat(MakeSpace.Commands.RowLines(5, nil, nil,
      { { bag = 3, slot = 13, key = { itemID = 5, itemLevel = 21, itemSuffix = 14336 } },
        { bag = 3, slot = 14 } }), "\n")
    assert.is_truthy(text:find("no browse list", 1, true))
    assert.is_truthy(text:find("bag 3 slot 13: itemID=5 itemLevel=21 itemSuffix=14336", 1, true))
    assert.is_truthy(text:find("bag 3 slot 14: the game gave no key", 1, true))
  end)
end)
