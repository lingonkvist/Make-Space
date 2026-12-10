# Make Space

Debloat your bags. Colored dots on your bag items show what to delete, vendor, bank or keep.

Bags fill up with things you are not sure about: a quest item with no quest left, a reagent for a profession you do not have, armor your class cannot wear, a green that might be worth listing. None of it is gray, so junk addons ignore it. Make Space checks each item against your quests, professions, class, level and what it sells for, and puts a dot in the corner when it has a clear answer.

| Dot | Meaning |
|---|---|
| Green (round) | Safe to delete, or safe to vendor when it has a sell price. The tooltip says which, and why. |
| Yellow (diamond) | Worth a glance. The tooltip says what to look at. |
| None | No signal: Make Space does not know, or you still need the item. |

Hover an item for the reason. On an item with no dot, the tooltip names the quest that still needs it (unless it is more than 10 levels from acceptable) or the professions that use it. A quest item with no quest for you in the data says "Quest item, no quest found".

## What gets a dot

### Green

- Quest items whose quests are all done, unless the item has a Use effect (those stay quiet).
- Vendor-sold reagents for professions you do not have, and class reagents for other classes.
- Bound gear 20 or more levels below you (rare and better stay yellow). Gear with a Use effect, proc or special Equip effect is left alone, and so is any trinket.
- White armor your class cannot wear (yet), or that has no more armor than what you wear in that slot, whatever its quality.
- White weapons your class can never learn, or that the weapon in the same hand beats by half again in damage per second (a rogue keeps daggers; a one-hander that comes close to your off hand is left alone). Ammo for a class with no matching ranged weapon. Follows Forever's own skill data (rogues use axes there).
- Omokk's Head once you are out in the world (silent inside any dungeon). It drops again on the next run, so only the slot is at stake.
- The cheapest gray that sells for something. Deleting it lights the next. At a vendor, every gray that sells lights green (its price in the tooltip). Gray gear in a slot you wear nothing in gets no dot before level 10 and is never offered by the bags-full button, and an item with a Use effect never gets either.
- Trade goods that no recipe or quest uses.
- Recipes you already know, when they are soulbound (nothing can use or sell them).
- Lore books with no use: the Tale of I'lalai books. The Crystal Pylon User's Manual is tied to its quest, "Making Sense of It", and goes green with it. A quest that still asks for one keeps it safe.
- Worth very little: recipes and reagents you cannot use (or have outleveled) when the auction pays too little to list and the whole slot sells for under 50c (5c per level above 10). A missing price never counts.
- Tradable green gear (not for Enchanters) that auctions for about what a vendor pays: "Safe to vendor", with both prices shown.

### Yellow

- Bound gear 10 to 19 levels below you, and rare gear far below you.
- Tradable green gear that auctions for clearly more than a vendor: "Consider auctioning".
- Unused trade goods or a gray that sell for a fair price.
- Things to open: clams, loot bags, and lockboxes (for a rogue who can Pick Lock).
- Recipes for a profession you do not have (unbound ones).
- Recipes you already know that can still be traded: they may sell (`Consider auctioning`, with the price).
- **Needed later:** recipes more than 25 skill points above you, and reagents more than 50 above you (25 once you have stopped leveling that profession for 6 hours). A profession counts as idle after 12 hours without a skill gain and a new play session. Also a reagent whose next use is far ahead once your skill is past an earlier one. A listed stack that costs next to nothing to buy again (about half the value where a gray stops being plain junk) gets a green instead: `Cheap to rebuy, used from Cooking 145`.
- **Outleveled reagents:** once the last recipe that uses the item (directly, or through what it is turned into) has turned green. Copper bars stay safe while bronze still needs them. A quest that wants the item does not hold the hint back; the tooltip adds a quest row instead.
- **Outleveled consumables:** food, drink, potions, elixirs, flasks and stat scrolls that need a level 10 or more below yours (16 from level 55). Food, drink and stat scrolls only when your bags hold a better one you can use. Potions say which to use instead: `Best for you: Major Healing Potion (level 45)`. The best potion of its kind you can use gets no hint, however low its level. Items with their own level limit, non-stat elixirs and food with an effect are left alone. A quest you could still take that wants the item is named under the hint.
- Bandages that heal under 20% of your health (`Heals 9% of your health`), with your best known bandage named when you have one.
- Mana potions, drinks and Intellect scrolls for classes that cannot use them.
- Mage scrolls (`Scroll: DOST OREM` and the rest, found by their all-capitals names), with what the auction pays when it is known. A Mage deciphers them with Comprehension.
- Dropped crafting materials that none of your professions use (once both primary slots are taken; not for Cooking, First Aid or Fishing materials).
- Quest starters whose quest you finished, when something may still want them later: `Later quests may want it`. Items a quest only hands out are green as before.
- Quest items for the other faction only.
- Library books, with who to hand them in to.
- Blood Shards on a Horde character: 4 to Mangletooth for a buff.
- Items for a quest far below your level (`Outleveled quest`, naming the quest; nothing for a quest you are on, and a class quest is never called low), or one you cannot accept for another 10 levels (`Needed later`, `Far Quest, from level 55`). Darkmoon Faire and holiday quest items get that hint at any level, naming the event.
- Anything you mark yellow yourself.

A tradable green loses its dot when the auction pays clearly more than a vendor, and the tooltip says why in one line (`Vendor 5c, auction up to 8s`).

### Crafting materials in several stacks

A crafting material you carry in several stacks gets one verdict, judged on everything you carry of it, and one dot, on its smallest stack. Deleting that stack lights the next. At a vendor every stack keeps its dot.

### Never a dot

Anything that could still matter: reagents with a recipe use (apart from the hints above), items you can use that are not gear (a figurine that summons a companion), items a quest needs or starts, profession tools, the Hearthstone, soul shards, containers, gems and keys, and ammo your class can use. Gear in an equipment set never gets a green. Consumables get a dot only in the yellow cases above. Items you marked "No dot" never do.

## Auction prices

Make Space judges what is safe to vendor by what things sell for at the auction house. It has no price data of its own: prices come from Auctionator or TradeSkillMaster when you run them, and from a scan you make yourself. In the auction window the Make Space tab reads the lowest price of every item, which takes about half a minute, and the result is used for a week. You can scan again whenever you like. With Auctionator installed there is no Make Space tab: when Auctionator scans the auction house, Make Space reads the same list, so scan with Auctionator as you always do. When there are no recent prices, one line in chat says so, at most once a day. When your scan is 3 days old, and again at 6, one line at the auction house says so, once each per scan. For each item a recent Auctionator or TradeSkillMaster price is used first and your scan otherwise. Gear that comes in versions ("of the Monkey") is judged by your scan, which has a price for each version; a price from Auctionator or TradeSkillMaster only adds the hint to look at the auction house.

Without a price for a tradable item there is no green on it: it may be worth more than a vendor pays. Items that cannot be auctioned are unaffected.

- **Per market.** A scan is kept per region and ruleset (for example `eu.PvP`) and per house, and is used only in the market it was made in. If your market cannot be told, the scan is not used.
- **The price used** is the lowest price listed. A hint to auction an item and a green both go by that price, for gear by the price of that very version. Every scanned price is read 30% higher for it. A lowest price under half of what a vendor pays is a bait listing, not a market, and judges nothing. A single listing is no price (it can only hold a green back when it is dear).
- **Worth a trip** when 95% of the auction price (after the cut) clears the vendor price by a margin that grows smoothly with the vendor price, plus 1s for the trip. Otherwise the green stands.
- **Enchanters** are never told to vendor green gear, since it can be disenchanted.
- **Freshness.** A scan older than 7 days is not used at all, so an old scan goes quiet instead of wrong. `/makespace status` shows its age.

### With Auctionator or TradeSkillMaster

If you run Auctionator or TradeSkillMaster, Make Space uses their prices first and your scan for what they lack. Auctionator is asked first, then TradeSkillMaster; `/makespace prices tsm` puts TradeSkillMaster first. Their own tooltip lines already show the price, so a hint says only "Consider auctioning" for an item they have a price for, and shows its own price line ("auction about ...") only when they have none.

- Judged on the typical reading of the last 3 days, not the latest scan, so one lone listing never lifts the price.
- Reaches further than a scan: blue gear can get "Safe to vendor".
- A live price far below your scan (under half) is ignored unless several days agree on it, since Auctionator records the lowest listing. `/makespace why` says when this happens.
- A price must belong to exactly this item, and must be from the last 3 days.
- A price 4 to 14 days old is not trusted to judge, but a clearly low one still stops a hint from suggesting the auction house.

TradeSkillMaster gives its market value (`DBMarket`) with no age, and counts as current: its data comes from the TSM desktop app, and TSM itself warns you when the app has not synced. Random-suffix items are judged by your scan alone.

## In the bank

Dots work in the bank and warband bank. Since people bank things on purpose, a verdict stays only when it holds for any character. Anything that depends on your professions, class or quests is at most yellow, "Needed later" and vendor hints are dropped, and "Consider auctioning" stays. Grays are thinned like in your bags.

## Making room for loot

When the loot window is open and your bags cannot hold everything:

- The cheapest junk in your bags glows green, and every other dot goes quiet.
- Loot worth a slot gets a green check ("Take it"): quest items, and anything worth more than the cheapest junk.
- Other loot gets a red X ("Skip it").
- A button under the loot window (`Delete Torn Rag +1`) deletes the first glowing item per click, since the game allows one delete per click. Click again for the next. Hover it for the list and prices. Nothing is deleted if your bags changed since the last scan.
- When there is nothing to click, one line above the loot window says why.
- Deleting a glowing item yourself moves the glow to the next cheapest.

Loot and junk are weighed by vendor price, or by the auction price after its cut when Auctionator has a recent price the last few days agree on. Old, single-reading or per-version prices are not used. Soulbound items count at vendor price. Loot that joins a stack you carry needs no slot, and quiver, ammo and profession bags do not count as room.

Item links in chat get the blue info (what a crafting item is used for, which quests need it) but no verdict, since it is not your item.

## Settings

Options > AddOns > Make Space, or `/makespace settings`. They are kept account-wide.

- **Prefer prices from**: Auctionator or TradeSkillMaster. The other is used when the first has no price, then the built-in list. An addon that is not loaded is marked "(not found)".
- **Cheap stacks are safe to delete**: an item that would only get a yellow hint gets a green dot when the whole stack is worth next to nothing.
- **Show yellow dots**
- **Pulse sellable greens at a vendor**
- **Make room for loot**: when loot won't fit, the glow, the banner and the delete button under the loot window.
- **Dot reason in tooltips** and **Professions and quests in tooltips**

Apart from the price source, which changes whose prices judge an item, a setting can only make Make Space quieter or change what is drawn.

## Commands

`/makespace` and `/bagwise` are the same.

- **Alt-right-click** an item in your bags: **Default**, **Safe to delete**, **Worth a glance** or **No dot**. Marks are kept account-wide.
- `/makespace mark green|yellow|none|default [item]`: the same as a command. `[item]` is a shift-clicked link, an ID or a name.
- `/makespace list`: your marked items.
- `/makespace scan`: with the auction house open, reads the lowest price of every item (about half a minute) and uses them for seven days. It also works with Auctionator installed, though Auctionator's own scan is read without it.
- `/makespace summary`: what the dots add up to, for example `9 green (2g 14s at a vendor), 5 yellow`.
- `/makespace settings`: opens the options panel (Options > AddOns > Make Space), see Settings below.
- `/makespace prices auctionator|tsm`: which addon's prices come first. The other fills in when the first has nothing, and your own scan only when neither has.
- `/makespace why [item]`: why an item does or does not get a dot.
- `/makespace report`: copyable report of your bags, verdicts and setup (everything `status` shows too), for bug reports.
- `/makespace rows [item]`: at the auction house, what it lists for an item next to the price Make Space stored for each version, for checking a price that looks wrong.
- `/makespace loot`: what the make-room plan sees (with a loot window open).
- `/makespace status`, `bank`, `glow`: version and counts, what the bank looks like to Make Space, and a test of the delete glow.
- `/makespace tiers`: checks the potion and bandage tiers behind `Best for you` against your game.

## Compatibility

Blizzard bags and bank, Baganator (with Syndicator), EllesmereUI Bags and Bagnon. WoW Forever (Interface 16001).

## Reporting a bug

Run `/makespace report` and paste it, with the bag addon you use. For one wrong item add `/makespace why [item]`. For a missing glow add `/makespace loot` with the loot window open.

## Development

See `DESIGN.md` for the principles, the invariants and the ideas we turned down, and why.

- Tests: `python3 -I tests/run_tests.py [name]` (needs `lupa`; a name runs only matching specs). `node tools/check_globals.js` catches stray globals. CI runs both.
- `src/verdict.lua` decides and is pure. Use `Verdict.Judge` (named answer); `Evaluate` returns the same by position.
- `src/notes.lua` holds the wording of every yellow (reason, title, detail). `src/safety.lua` holds the protections that veto a green. `src/bank.lua` turns a verdict into what the bank shows.
- `src/auction.lua` joins the live price, your scan (`src/scan.lua`) and the curves in `src/curves.lua`. A new price rule goes there, a new per-kind setting in `curves.lua`.
- `src/scanner.lua` is the only module that reads the game. It judges every item again on every scan, so a new verdict input needs no other bookkeeping.
- `src/overlay.lua` paints dots and glows, `src/tooltip.lua` adds hover text, `src/makeroom.lua` plans the deletes (pure), `src/lootbutton.lua` is the delete button.
- `tools/` rebuilds the data in `data/` (reagent professions, weapon skills, locked items, consumable tiers, library books, quest availability) and the textures. Most scripts have a `--selftest`, which CI runs.
- Release: bump `## Version` in `MakeSpace.toc`, tag, and let the packager build it.

## License

Make Space is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.

This addon includes data derived from QuestieDB (https://github.com/Questie/QuestieDB), which is also licensed under the GPLv3.

Copyright (C) 2026 lingonkvist
