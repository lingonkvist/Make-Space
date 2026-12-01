-- MakeSpace: the options panel, against a fake of Blizzard's Settings API

_G.MakeSpace = nil
dofile("src/settings.lua")
dofile("src/settingspanel.lua")

local calls

-- A recording stand-in for Settings. `overrides` replaces or removes entries.
local function fakeApi(overrides)
  calls = { registered = {}, checkboxes = {}, dropdowns = {}, categories = {}, opened = {}, callbacks = {},
            proxies = 0 }
  local api = {}
  function api.RegisterVerticalLayoutCategory(name)
    local category = { name = name, GetID = function() return 42 end }
    calls.categories[#calls.categories + 1] = category
    return category, {}
  end
  function api.RegisterAddOnCategory(category) calls.addOnCategory = category end
  function api.RegisterAddOnSetting(category, variable, variableKey, variableTbl, variableType, name, default)
    local setting = { variable = variable, key = variableKey, tbl = variableTbl, type = variableType,
                      name = name, default = default, category = category }
    function setting:SetValueChangedCallback(fn) calls.callbacks[variable] = fn end
    calls.registered[#calls.registered + 1] = setting
    return setting
  end
  function api.RegisterProxySetting() calls.proxies = calls.proxies + 1 end
  function api.CreateCheckbox(category, setting, tooltip)
    calls.checkboxes[#calls.checkboxes + 1] = { setting = setting, tooltip = tooltip }
  end
  function api.CreateDropdown(category, setting, optionsFn, tooltip)
    calls.dropdowns[#calls.dropdowns + 1] = { setting = setting, options = optionsFn, tooltip = tooltip }
  end
  function api.CreateControlTextContainer()
    local container = { items = {} }
    function container:Add(value, label) self.items[#self.items + 1] = { value = value, label = label } end
    function container:GetData() return self.items end
    return container
  end
  function api.OpenToCategory(id) calls.opened[#calls.opened + 1] = id end
  for key, value in pairs(overrides or {}) do
    if value == false then api[key] = nil else api[key] = value end
  end
  return api
end

local function freshSettings()
  _G.MakeSpaceDB = nil
  _G.MakeSpaceAccountDB = {}
  MakeSpace.Settings.onChange = nil
  MakeSpace.Settings.Init()
end

describe("Options panel: registering", function()
  it("makes one category named after the addon and adds it to the addon list", function()
    freshSettings()
    assert.is_true((MakeSpace.SettingsPanel.Register(fakeApi())))
    assert.are.equal(1, #calls.categories)
    assert.are.equal("Make Space", calls.categories[1].name)
    assert.are.equal(calls.categories[1], calls.addOnCategory)
  end)

  it("registers every setting on the saved table, in the 11.0.2 argument order", function()
    freshSettings()
    MakeSpace.SettingsPanel.Register(fakeApi())
    local defs = MakeSpace.Settings.Definitions()
    assert.are.equal(#defs, #calls.registered)
    for i, def in ipairs(defs) do
      local setting = calls.registered[i]
      assert.are.equal(def.key, setting.key)
      assert.are.equal(_G.MakeSpaceAccountDB.settings, setting.tbl)
      assert.are.equal(def.label, setting.name)
      assert.are.equal(def.default, setting.default)
      assert.are.equal(type(def.default), setting.type)
      assert.are.equal(calls.categories[1], setting.category)
    end
  end)

  it("gives each setting its own variable name", function()
    freshSettings()
    MakeSpace.SettingsPanel.Register(fakeApi())
    local seen = {}
    for _, setting in ipairs(calls.registered) do
      assert.is_nil(seen[setting.variable])
      seen[setting.variable] = true
      assert.is_truthy(setting.variable:find("^MAKESPACE_"))
    end
  end)

  it("never uses a proxy setting: its setter can write a default back at login", function()
    freshSettings()
    MakeSpace.SettingsPanel.Register(fakeApi())
    assert.are.equal(0, calls.proxies)
  end)

  it("draws a checkbox for a yes or no and a dropdown for a choice, with the tooltip", function()
    freshSettings()
    MakeSpace.SettingsPanel.Register(fakeApi())
    local defs = MakeSpace.Settings.Definitions()
    local choices = 0
    for _, def in ipairs(defs) do if def.kind == "choice" then choices = choices + 1 end end
    assert.are.equal(#defs - choices, #calls.checkboxes)
    assert.are.equal(choices, #calls.dropdowns)
    assert.is_truthy(calls.checkboxes[1].tooltip)
    assert.is_truthy(calls.dropdowns[1].tooltip)
  end)

  it("lists the choices of a dropdown by value and label", function()
    freshSettings()
    local api = fakeApi()
    MakeSpace.SettingsPanel.Register(api)
    local items = calls.dropdowns[1].options()
    assert.are.equal("auctionator", items[1].value)
    assert.are.equal("Auctionator", items[1].label)
    assert.are.equal("tsm", items[2].value)
    assert.are.equal("TradeSkillMaster", items[2].label)
  end)

  it("says in the dropdown which price addon it cannot find, and still lets you pick it", function()
    freshSettings()
    MakeSpace.Live = { Api = function() return nil end, TsmApi = function() return {} end }
    MakeSpace.SettingsPanel.Register(fakeApi())
    local items = calls.dropdowns[1].options()
    MakeSpace.Live = nil
    assert.are.equal("Auctionator (not found)", items[1].label)
    assert.are.equal("auctionator", items[1].value)
    assert.are.equal("TradeSkillMaster", items[2].label)
  end)

  it("looks again each time the dropdown opens, since an addon can load later", function()
    freshSettings()
    local tsmThere = false
    MakeSpace.Live = { Api = function() return {} end, TsmApi = function() return tsmThere and {} or nil end }
    MakeSpace.SettingsPanel.Register(fakeApi())
    assert.are.equal("TradeSkillMaster (not found)", calls.dropdowns[1].options()[2].label)
    tsmThere = true
    assert.are.equal("TradeSkillMaster", calls.dropdowns[1].options()[2].label)
    MakeSpace.Live = nil
  end)

  it("a failing look-up leaves the plain labels, never an error", function()
    freshSettings()
    MakeSpace.Live = { Api = function() error("boom") end, TsmApi = function() error("boom") end }
    MakeSpace.SettingsPanel.Register(fakeApi())
    local items = calls.dropdowns[1].options()
    MakeSpace.Live = nil
    assert.are.equal("Auctionator", items[1].label)
    assert.are.equal("TradeSkillMaster", items[2].label)
  end)

  it("keeps the values already saved: registering must not overwrite them", function()
    _G.MakeSpaceAccountDB = { settings = { priceSource = "tsm", showYellow = false } }
    MakeSpace.Settings.Init()
    MakeSpace.SettingsPanel.Register(fakeApi())
    assert.are.equal("tsm", _G.MakeSpaceAccountDB.settings.priceSource)
    assert.is_false(_G.MakeSpaceAccountDB.settings.showYellow)
  end)
end)

describe("Options panel: when the client differs", function()
  it("does nothing, and says so, when there is no Settings API", function()
    freshSettings()
    assert.is_false((MakeSpace.SettingsPanel.Register(nil)))
    assert.is_false((MakeSpace.SettingsPanel.Register({})))
    assert.is_false((MakeSpace.SettingsPanel.Register(fakeApi({ RegisterAddOnSetting = false }))))
  end)

  it("does nothing before the saved settings exist", function()
    freshSettings()
    _G.MakeSpaceAccountDB = {}
    assert.is_false((MakeSpace.SettingsPanel.Register(fakeApi())))
    assert.are.equal(0, #calls.categories)
  end)

  it("a control that fails does not stop the others, and is named", function()
    freshSettings()
    local api = fakeApi({ CreateDropdown = function() error("no dropdown here") end })
    local ok, failed = MakeSpace.SettingsPanel.Register(api)
    assert.is_true(ok)
    assert.are.equal(1, #failed)
    assert.are.equal("priceSource", failed[1])
    assert.is_truthy(#calls.checkboxes >= 5)
  end)

  it("an error from the API itself is caught, not raised into the addon", function()
    freshSettings()
    local api = fakeApi({ RegisterVerticalLayoutCategory = function() error("boom") end })
    assert.is_false((MakeSpace.SettingsPanel.Register(api)))
  end)

  it("uses the API's older callback hook when the setting has no callback method", function()
    freshSettings()
    local hooked = {}
    local api = fakeApi({ SetOnValueChangedCallback = function(variable, fn) hooked[variable] = fn end })
    local plain = api.RegisterAddOnSetting
    api.RegisterAddOnSetting = function(...)
      local setting = plain(...)
      setting.SetValueChangedCallback = nil
      return setting
    end
    MakeSpace.SettingsPanel.Register(api)
    assert.are.equal("function", type(hooked["MAKESPACE_VENDORPULSE"]))
  end)
end)

describe("Options panel: changing a value", function()
  it("tells the addon which setting changed, once the game has written it", function()
    freshSettings()
    MakeSpace.SettingsPanel.Register(fakeApi())
    local heard = {}
    MakeSpace.Settings.onChange = function(key) heard[#heard + 1] = key end
    calls.callbacks["MAKESPACE_SHOWYELLOW"]()
    assert.are.equal(1, #heard)
    assert.are.equal("showYellow", heard[1])
  end)

  it("waits a frame when the client has a timer, so the settings code is done first", function()
    freshSettings()
    MakeSpace.SettingsPanel.Register(fakeApi())
    local queued, heard = {}, {}
    _G.C_Timer = { After = function(seconds, fn) queued[#queued + 1] = { seconds, fn } end }
    MakeSpace.Settings.onChange = function(key) heard[#heard + 1] = key end
    calls.callbacks["MAKESPACE_VENDORPULSE"]()
    local waiting = #heard == 0 and #queued == 1
    queued[1][2]()
    _G.C_Timer = nil
    assert.is_true(waiting)
    assert.are.equal("vendorPulse", heard[1])
  end)
end)

describe("Options panel: opening", function()
  it("opens to the category by its ID", function()
    freshSettings()
    local api = fakeApi()
    MakeSpace.SettingsPanel.Register(api)
    assert.is_true((MakeSpace.SettingsPanel.Open(api)))
    assert.are.equal(42, calls.opened[1])
  end)

  it("says no when the panel was never registered, or the call fails", function()
    freshSettings()
    dofile("src/settingspanel.lua") -- a fresh module: nothing registered yet
    local api = fakeApi()
    assert.is_false((MakeSpace.SettingsPanel.Open(api)))
    MakeSpace.SettingsPanel.Register(api)
    api.OpenToCategory = function() error("blocked") end
    assert.is_false((MakeSpace.SettingsPanel.Open(api)))
  end)
end)
