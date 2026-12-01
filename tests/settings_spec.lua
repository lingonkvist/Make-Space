-- MakeSpace: settings (one list of definitions, kept account-wide)

local function fresh()
  _G.MakeSpace = nil
  _G.MakeSpaceDB = nil
  _G.MakeSpaceAccountDB = nil
  dofile("src/settings.lua")
end

describe("Settings definitions", function()
  fresh()
  local defs = MakeSpace.Settings.Definitions()

  it("lists the settings once each, with a default that is itself valid", function()
    local seen = {}
    for _, def in ipairs(defs) do
      assert.is_truthy(def.key)
      assert.is_nil(seen[def.key])
      seen[def.key] = true
      assert.is_true(MakeSpace.Settings.IsValid(def.key, def.default))
    end
    assert.is_true(seen.priceSource and seen.vendorPulse and seen.showYellow
      and seen.makeRoomPlan and seen.tooltipVerdict and seen.tooltipUses and seen.cheapIsSafe)
  end)

  it("gives every setting a label and a tooltip in plain ASCII, with no dash", function()
    for _, def in ipairs(defs) do
      for _, text in ipairs({ def.label, def.tooltip }) do
        assert.is_truthy(text and #text > 0)
        assert.is_nil(text:find("[^\32-\126]"))
        assert.is_nil(text:find("--", 1, true))
      end
      if def.kind == "choice" then
        assert.is_truthy(#def.choices >= 2)
        for _, choice in ipairs(def.choices) do
          assert.is_truthy(choice.value and choice.label)
        end
      end
    end
  end)

  it("words a tooltip as what the setting does, never as what happens when it is off", function()
    for _, def in ipairs(defs) do
      assert.is_nil(def.tooltip:find("^[Oo]ff"), def.key)
      assert.is_nil(def.tooltip:find("^[Oo]n[:%s]"), def.key)
    end
  end)

  it("names the cheap-stack setting for what happens to the dot", function()
    for _, def in ipairs(defs) do
      if def.key == "cheapIsSafe" then
        assert.are.equal("Cheap stacks are safe to delete", def.label)
        assert.is_truthy(def.tooltip:find("yellow", 1, true))
      end
    end
  end)

  it("has one tooltip setting for the dot's reason and one for what the item is used for", function()
    local labels = {}
    for _, def in ipairs(defs) do labels[def.key] = def.label end
    assert.are.equal("Dot reason in tooltips", labels.tooltipVerdict)
    assert.are.equal("Professions and quests in tooltips", labels.tooltipUses)
    assert.is_nil(labels.tooltipLines)
  end)

  it("calls the make-room setting what it does for the player", function()
    for _, def in ipairs(defs) do
      if def.key == "makeRoomPlan" then assert.are.equal("Make room for loot", def.label) end
    end
  end)

  it("keeps each label short and each tooltip a sentence that fits a tooltip", function()
    for _, def in ipairs(defs) do
      assert.is_truthy(#def.label <= 40, def.key)
      assert.is_truthy(#def.tooltip <= 150, def.key)
      assert.is_truthy(def.tooltip:find("%.$"), def.key)
      assert.is_truthy(def.tooltip:find("^%u"), def.key)
    end
  end)

  it("hands out copies, so a caller cannot change the list", function()
    local first = MakeSpace.Settings.Definitions()
    first[1].default = "changed"
    first[#first + 1] = { key = "extra" }
    local second = MakeSpace.Settings.Definitions()
    assert.are.equal(#defs, #second)
    assert.is_true(second[1].default ~= "changed")
  end)
end)

describe("Settings.Get", function()
  it("answers the defaults before anything is saved", function()
    fresh()
    assert.are.equal("auctionator", MakeSpace.Settings.Get("priceSource"))
    assert.is_true(MakeSpace.Settings.Get("vendorPulse"))
    assert.is_true(MakeSpace.Settings.Get("cheapIsSafe"))
  end)

  it("answers the saved value", function()
    fresh()
    _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm", showYellow = false } }
    assert.are.equal("tsm", MakeSpace.Settings.Get("priceSource"))
    assert.is_false(MakeSpace.Settings.Get("showYellow"))
  end)

  it("falls back to the default for a value that cannot be right", function()
    fresh()
    _G.MakeSpaceAccountDB = { settings = { priceSource = "gold", vendorPulse = "yes", tooltipVerdict = 0 } }
    assert.are.equal("auctionator", MakeSpace.Settings.Get("priceSource"))
    assert.is_true(MakeSpace.Settings.Get("vendorPulse"))
    assert.is_true(MakeSpace.Settings.Get("tooltipVerdict"))
  end)

  it("does not break on a saved file where settings is not a table", function()
    fresh()
    _G.MakeSpaceAccountDB = { settings = "oops" }
    assert.are.equal("auctionator", MakeSpace.Settings.Get("priceSource"))
  end)

  it("answers nil for a setting that does not exist", function()
    fresh()
    assert.is_nil(MakeSpace.Settings.Get("nonsense"))
  end)
end)

describe("Settings.Set", function()
  it("saves a valid value and says it changed", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    local ok, changed = MakeSpace.Settings.Set("vendorPulse", false)
    assert.is_true(ok)
    assert.is_true(changed)
    assert.is_false(_G.MakeSpaceAccountDB.settings.vendorPulse)
  end)

  it("says nothing changed when the value is the one already in force", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    local ok, changed = MakeSpace.Settings.Set("vendorPulse", true)
    assert.is_true(ok)
    assert.is_false(changed)
  end)

  it("refuses a wrong type, an unknown choice and an unknown setting", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    assert.is_false((MakeSpace.Settings.Set("vendorPulse", "off")))
    assert.is_false((MakeSpace.Settings.Set("priceSource", "gold")))
    assert.is_false((MakeSpace.Settings.Set("nonsense", true)))
    assert.is_nil(_G.MakeSpaceAccountDB.settings and _G.MakeSpaceAccountDB.settings.priceSource)
  end)

  it("tells the change listener which setting changed, once", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    local heard = {}
    MakeSpace.Settings.onChange = function(key) heard[#heard + 1] = key end
    MakeSpace.Settings.Set("priceSource", "tsm")
    MakeSpace.Settings.Set("priceSource", "tsm")   -- same again: nothing to tell
    MakeSpace.Settings.Set("priceSource", "gold")  -- refused: nothing to tell
    assert.are.equal(1, #heard)
    assert.are.equal("priceSource", heard[1])
  end)
end)

describe("Settings.Init", function()
  it("creates the table and fills every default, so nothing reads a nil", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    MakeSpace.Settings.Init()
    for _, def in ipairs(MakeSpace.Settings.Definitions()) do
      assert.are.equal(def.default, _G.MakeSpaceAccountDB.settings[def.key])
    end
  end)

  it("keeps what is saved and replaces what cannot be right", function()
    fresh()
    _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm", showYellow = "maybe" } }
    MakeSpace.Settings.Init()
    assert.are.equal("tsm", _G.MakeSpaceAccountDB.settings.priceSource)
    assert.is_true(_G.MakeSpaceAccountDB.settings.showYellow)
  end)

  it("replaces a settings entry that is not a table", function()
    fresh()
    _G.MakeSpaceAccountDB = { settings = 5 }
    MakeSpace.Settings.Init()
    assert.are.equal("table", type(_G.MakeSpaceAccountDB.settings))
  end)

  it("moves the two old per-character settings to the account", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    _G.MakeSpaceDB = { priceSource = "tsm", vendorPulse = false, version = 1 }
    MakeSpace.Settings.Init()
    assert.are.equal("tsm", _G.MakeSpaceAccountDB.settings.priceSource)
    assert.is_false(_G.MakeSpaceAccountDB.settings.vendorPulse)
    assert.is_nil(_G.MakeSpaceDB.priceSource)
    assert.is_nil(_G.MakeSpaceDB.vendorPulse)
    assert.are.equal(1, _G.MakeSpaceDB.version)
  end)

  it("lets the first character's old values stand and drops the next one's", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    _G.MakeSpaceDB = { priceSource = "tsm" }
    MakeSpace.Settings.Init()
    _G.MakeSpaceDB = { priceSource = "auctionator", vendorPulse = false }
    MakeSpace.Settings.Init()
    assert.are.equal("tsm", _G.MakeSpaceAccountDB.settings.priceSource)
    assert.is_true(_G.MakeSpaceAccountDB.settings.vendorPulse)
    assert.is_nil(_G.MakeSpaceDB.priceSource)
    assert.is_nil(_G.MakeSpaceDB.vendorPulse)
  end)

  it("ignores an old value that cannot be right", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    _G.MakeSpaceDB = { priceSource = "gold" }
    MakeSpace.Settings.Init()
    assert.are.equal("auctionator", _G.MakeSpaceAccountDB.settings.priceSource)
  end)

  it("is safe to run twice and with no per-character table", function()
    fresh()
    _G.MakeSpaceAccountDB = {}
    MakeSpace.Settings.Init()
    MakeSpace.Settings.Init()
    assert.are.equal("auctionator", _G.MakeSpaceAccountDB.settings.priceSource)
  end)
end)

describe("Settings.NotifyChanged", function()
  it("tells the listener, and does nothing when there is none", function()
    fresh()
    MakeSpace.Settings.NotifyChanged("vendorPulse")
    local heard
    MakeSpace.Settings.onChange = function(key) heard = key end
    MakeSpace.Settings.NotifyChanged("vendorPulse")
    assert.are.equal("vendorPulse", heard)
  end)
end)
