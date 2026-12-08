-- MakeSpace: your settings
-- One list of definitions feeds everything: the options panel draws its controls
-- from it, the slash commands set values through it, and the rest of the addon
-- reads them with Get. Values are kept account-wide in MakeSpaceAccountDB.settings.
--
-- A setting may only make the addon quieter or change what is drawn. The one
-- exception is the price source, which changes whose prices judge an item.

MakeSpace = MakeSpace or {}
MakeSpace.Settings = {}

-- kind "boolean": a checkbox. kind "choice": a dropdown over `choices`.
-- Order is the order of the panel.
local DEFINITIONS = {
  { key = "priceSource", kind = "choice", default = "auctionator",
    choices = {
      { value = "auctionator", label = "Auctionator" },
      { value = "tsm", label = "TradeSkillMaster" },
    },
    label = "Prefer prices from",
    tooltip = "Which addon's auction prices are used first. When it has none for an item, the other is used, then the built-in price list." },
  { key = "scanPrompt", kind = "boolean", default = true,
    label = "Offer to scan the auction house",
    tooltip = "Without Auctionator or TradeSkillMaster, offers to scan your faction's auction house for prices. At most once a day; the first Later waits 3 days." },
  { key = "cheapIsSafe", kind = "boolean", default = true,
    label = "Cheap stacks are safe to delete",
    tooltip = "Items that would get a yellow hint, like a reagent for a profession you don't have, get a green dot when the whole stack is worth next to nothing." },
  { key = "showYellow", kind = "boolean", default = true,
    label = "Show yellow dots",
    tooltip = "Yellow marks an item worth a look before you delete or sell it." },
  { key = "vendorPulse", kind = "boolean", default = true,
    label = "Pulse sellable greens at a vendor",
    tooltip = "Green items the vendor will buy swell gently while the vendor window is open." },
  { key = "makeRoomPlan", kind = "boolean", default = true,
    label = "Make room for loot",
    tooltip = "When loot won't fit in your bags, marks the items to delete and adds a delete button under the loot window." },
  { key = "tooltipVerdict", kind = "boolean", default = true,
    label = "Dot reason in tooltips",
    tooltip = "Item tooltips say why the item has its dot, and what it sells for." },
  { key = "tooltipUses", kind = "boolean", default = true,
    label = "Professions and quests in tooltips",
    tooltip = "Item tooltips list the professions and quests that use the item." },
}

local byKey = {}
for _, def in ipairs(DEFINITIONS) do byKey[def.key] = def end

-- Settings that used to be kept per character, and are now account-wide.
local LEGACY_KEYS = { "priceSource", "vendorPulse" }

--- Called with the key after a setting changes. The entry point sets this to the
-- repaint; it stays nil in tests that do not care.
MakeSpace.Settings.onChange = nil

--- Every definition, as copies, in panel order.
function MakeSpace.Settings.Definitions()
  local copies = {}
  for i, def in ipairs(DEFINITIONS) do
    local copy = {}
    for k, v in pairs(def) do copy[k] = v end
    if def.choices then
      copy.choices = {}
      for j, choice in ipairs(def.choices) do
        copy.choices[j] = { value = choice.value, label = choice.label }
      end
    end
    copies[i] = copy
  end
  return copies
end

--- Can this value be saved for this setting?
function MakeSpace.Settings.IsValid(key, value)
  local def = byKey[key]
  if not def then return false end
  if def.kind == "boolean" then return type(value) == "boolean" end
  for _, choice in ipairs(def.choices) do
    if choice.value == value then return true end
  end
  return false
end

local function savedTable()
  local db = rawget(_G, "MakeSpaceAccountDB")
  local saved = type(db) == "table" and db.settings
  return type(saved) == "table" and saved or nil
end

--- The value in force: the saved one, or the default when nothing valid is saved.
-- @return any|nil  nil only for a setting that does not exist
function MakeSpace.Settings.Get(key)
  local def = byKey[key]
  if not def then return nil end
  local saved = savedTable()
  local value = saved and saved[key]
  if MakeSpace.Settings.IsValid(key, value) then return value end
  return def.default
end

--- Save a value. Nothing is written for one that cannot be right.
-- @return boolean accepted, boolean changed
function MakeSpace.Settings.Set(key, value)
  if not MakeSpace.Settings.IsValid(key, value) then return false, false end
  local changed = MakeSpace.Settings.Get(key) ~= value
  _G.MakeSpaceAccountDB = rawget(_G, "MakeSpaceAccountDB") or {}
  if type(_G.MakeSpaceAccountDB.settings) ~= "table" then _G.MakeSpaceAccountDB.settings = {} end
  _G.MakeSpaceAccountDB.settings[key] = value
  if changed then MakeSpace.Settings.NotifyChanged(key) end
  return true, changed
end

--- Tell the listener a setting changed. The options panel calls this after the game
-- has written a value straight into the saved table.
function MakeSpace.Settings.NotifyChanged(key)
  if MakeSpace.Settings.onChange then MakeSpace.Settings.onChange(key) end
end

--- Run once the saved variables are loaded. Moves the old per-character values to
-- the account (the first character to log in sets them; the next ones are dropped),
-- then fills every missing or invalid value with its default, so the options panel
-- and every reader always find a real value.
function MakeSpace.Settings.Init()
  _G.MakeSpaceAccountDB = rawget(_G, "MakeSpaceAccountDB") or {}
  local account = _G.MakeSpaceAccountDB
  if type(account.settings) ~= "table" then account.settings = {} end
  local saved = account.settings

  local legacy = rawget(_G, "MakeSpaceDB")
  if type(legacy) == "table" then
    for _, key in ipairs(LEGACY_KEYS) do
      if not MakeSpace.Settings.IsValid(key, saved[key]) and MakeSpace.Settings.IsValid(key, legacy[key]) then
        saved[key] = legacy[key]
      end
      legacy[key] = nil
    end
  end

  for _, def in ipairs(DEFINITIONS) do
    if not MakeSpace.Settings.IsValid(def.key, saved[def.key]) then saved[def.key] = def.default end
  end
end
