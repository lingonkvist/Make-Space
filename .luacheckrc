-- For editors that run luacheck. CI uses tools/check_globals.js instead.
std = "lua51"
max_line_length = false
unused_args = false
exclude_files = { "data/*", "tests/*" }
globals = { "MakeSpace", "MakeSpaceDB", "MakeSpaceAccountDB", "SLASH_MAKESPACE1", "SLASH_MAKESPACE2", "SlashCmdList" }
read_globals = {
  "Baganator", "Bagnon", "ItemLocation", "LibStub", "C_AddOns", "C_Bank", "C_Container", "C_Item", "C_QuestLog", "C_SkillInfo", "C_Spell", "C_Timer", "debugprofilestop",
  "BankFrame", "ChatFontNormal", "ContainerFrame1", "ContainerFrameCombinedBags", "CreateFrame", "GetCursorPosition", "InCombatLockdown", "IsAltKeyDown",
  "EUI_Bags", "EllesmereUI", "Enum", "GameTooltip", "GetAddOnMetadata", "GetBagName", "GetBuildInfo",
  "GetInventoryItemLink", "GetItemInfo", "GetItemInfoInstant", "GetLootSlotInfo", "GetLootSlotLink",
  "GetNumLootItems", "GetNumSkillLines", "GetProfessionInfo", "GetProfessions", "GetRealmName",
  "GetServerTime", "GetSpellInfo", "GetTime", "GetSkillLineInfo", "ITEM_OPENABLE", "ITEM_QUALITY_COLORS",
  "LOOTFRAME_NUMBUTTONS", "LootFrame", "LootSlotHasItem", "NUM_BAG_SLOTS", "NUM_CONTAINER_FRAMES",
  "NUM_REAGENTBAG_SLOTS", "TooltipDataProcessor", "UIParent", "UISpecialFrames",
  "UnitClass", "UnitFactionGroup", "UnitLevel", "UnitName", "UnitRace", "hooksecurefunc", "time", "tinsert",
  "C_AuctionHouse", "C_GameRules", "ClearCursor", "CursorHasItem", "DeleteCursorItem", "GetCurrentRegion", "GetInstanceInfo", "GetItemSpell", "GetNormalizedRealmName", "IsPlayerSpell", "IsSpellKnown", "UnitExists", "UnitHealthMax", "date",
}
