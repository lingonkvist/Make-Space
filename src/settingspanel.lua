-- MakeSpace: the options panel (Options > AddOns > Make Space)
-- Built on the game's own Settings API, from the definitions in settings.lua.
-- Each setting is registered with RegisterAddOnSetting on the saved table, so a
-- click writes straight to MakeSpaceAccountDB.settings. Proxy settings are not
-- used: their setter can be called with the default while the panel is built,
-- which would write a default over what the player saved. The API is only touched
-- through pcall, so a client that differs costs the panel, never the dots.

MakeSpace = MakeSpace or {}
MakeSpace.SettingsPanel = {}

local CATEGORY_NAME = "Make Space"
local VARIABLE_PREFIX = "MAKESPACE_"

local category -- set by Register

local function gameApi()
  return rawget(_G, "Settings")
end

--- The variable name the game knows a setting by.
function MakeSpace.SettingsPanel.VariableName(key)
  return VARIABLE_PREFIX .. key:upper()
end

-- Tell the addon a value changed. A frame later when the client has a timer, so
-- the game's own settings code has finished with the value first.
local function notifyLater(key)
  local notify = function() MakeSpace.Settings.NotifyChanged(key) end
  local timer = rawget(_G, "C_Timer")
  if timer and timer.After then timer.After(0, notify) else notify() end
end

local function watchValue(api, setting, variable, key)
  local changed = function() notifyLater(key) end
  if type(setting) == "table" and type(setting.SetValueChangedCallback) == "function" then
    pcall(setting.SetValueChangedCallback, setting, changed)
  elseif type(api.SetOnValueChangedCallback) == "function" then
    pcall(api.SetOnValueChangedCallback, variable, changed)
  end
end

-- Is the addon behind a choice there? Only the price source depends on one. A look-up
-- that fails counts as found, so a choice is never labelled wrongly.
local function choiceFound(def, choice)
  local live = MakeSpace.Live
  if def.key ~= "priceSource" or not live then return true end
  local lookup = choice.value == "auctionator" and live.Api or choice.value == "tsm" and live.TsmApi
  if not lookup then return true end
  local ok, found = pcall(lookup)
  return not ok or found ~= nil
end

-- Asked each time the dropdown opens, since an addon can load after the panel is made.
-- An addon that is not there stays selectable, with a note.
local function dropdownOptions(api, def)
  return function()
    local container = api.CreateControlTextContainer()
    for _, choice in ipairs(def.choices) do
      container:Add(choice.value, choice.label .. (choiceFound(def, choice) and "" or " (not found)"))
    end
    return container:GetData()
  end
end

local function addControl(api, savedTable, def)
  local variable = MakeSpace.SettingsPanel.VariableName(def.key)
  local setting = api.RegisterAddOnSetting(category, variable, def.key, savedTable,
    type(def.default), def.label, def.default)
  watchValue(api, setting, variable, def.key)
  if def.kind == "choice" then
    api.CreateDropdown(category, setting, dropdownOptions(api, def), def.tooltip)
  else
    api.CreateCheckbox(category, setting, def.tooltip)
  end
end

--- Put the panel in the game's addon options. Run after the saved variables have
-- loaded and Settings.Init has run.
-- @param api table|nil  the game's Settings table (tests pass a fake)
-- @return boolean registered, table|nil keys of the controls that could not be made
function MakeSpace.SettingsPanel.Register(api)
  api = api or gameApi()
  if type(api) ~= "table" or not (api.RegisterVerticalLayoutCategory and api.RegisterAddOnCategory
      and api.RegisterAddOnSetting and api.CreateCheckbox) then
    return false
  end
  local db = rawget(_G, "MakeSpaceAccountDB")
  local savedTable = type(db) == "table" and db.settings
  if type(savedTable) ~= "table" then return false end

  local made, created = pcall(api.RegisterVerticalLayoutCategory, CATEGORY_NAME)
  if not made or type(created) ~= "table" then return false end
  category = created
  if not pcall(api.RegisterAddOnCategory, category) then
    category = nil
    return false
  end

  local failed = {}
  for _, def in ipairs(MakeSpace.Settings.Definitions()) do
    if not pcall(addControl, api, savedTable, def) then failed[#failed + 1] = def.key end
  end
  return true, failed
end

--- Open the panel. False when it was never registered or the game refuses.
function MakeSpace.SettingsPanel.Open(api)
  api = api or gameApi()
  if not category or type(api) ~= "table" or type(api.OpenToCategory) ~= "function" then return false end
  local gotId, id = pcall(category.GetID, category)
  if not gotId or id == nil then id = category.ID or CATEGORY_NAME end
  return (pcall(api.OpenToCategory, id))
end
