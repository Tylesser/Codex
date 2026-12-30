# Changelog

## Unreleased

- Map: with the Wuber addon installed, Codex's revealed map pieces and its dungeon, town service, quest and writ icons no longer cover Wuber's drivers or take their clicks. On the game's own zone map this counts for the parts you haven't explored: over explored parts the game's own map art hides Wuber's drivers, which Codex can't change.

## 1.50.1

- Professions: fixed stutter and freezes while a profession window is open. Codex read all your recipes again for every item the game loaded, and never stopped when an item could not be loaded. It now reads them again only for items in the list, and waits longer between two reads when they take long.

## 1.50.0

- Raids: dungeon lockouts for every character, with the bosses down and when each dungeon opens again, in the raid window and the info bar's tooltip, ready for Hardcore. If the game lists no lockout for a Hardcore character, the dungeons entered in the last 24 hours show, marked as not confirmed.
- Stat Delta: "Equip:" bonuses such as spell damage, healing, crit and hit now count in German, French, Spanish, Russian and Portuguese too, not only in English.
- Vendor search: gear whose appearance you already have is marked Known, and the "Unknown" filter also keeps gear whose look you haven't collected yet.
- Professions: crafted gear shows what it is worth disenchanted, and a recipe that earns more disenchanted than sold gets a "DE" mark in the profit list. The values come from disenchants players recorded (Tylesser - Data), or from Auctionator when it is installed.
- Commerce: Self-Found mode. On Self-Found characters, who can't use the auction house, writs and crates are ranked by what the character can gather or craft, and what you can't do yet says which profession, skill or recipe it needs. You can also switch it on yourself.

## 1.49.1

- Since the game's update of 20 November it can leave out your realm's name, and one character could be saved twice. Commerce, Raids, crafting cooldowns and the crafter list now keep one record per character and join the ones already saved; an alt's records may join when you next play it.
- Mail names, auction prices and places in a character's own Edit Mode layout also stay when the game names the realm again.
- Commerce: the Characters tab shows names in their class colour.

## 1.49.0

- Proc glow: new procs. Maelstrom Weapon lights Lightning Bolt at 5 stacks and its art counts the five; Fingers of Frost lights Ice Lance, Eclipse lights Starfire, Infusion of Light lights Holy Light, Decimation lights Soul Fire. Each has its own moving art.
- Buffs: your action buttons glow while they would give you a missing tracked buff (Blizzard's bars, Bartender4, Dominos). New option "Return the favour" (off by default): when someone buffs you (a group member, or someone you can see as your target, mouseover or nameplate), the next-buff key gives one of your buffs back to them.
- Professions: profit tags (+12g / -35s) on the profession window's own recipe rows; a Vendor box that values crafts at what a vendor pays; profit and payback at profession trainers; a leveling route (`/codex route`) with the cheapest way to a target skill and a shopping list.
- Bags: with full bags the least valuable item is marked, loot worth more gets a coin, and a Delete button with a confirm window sits under the bag and loot windows. The backpack shows your free slots, the ammo slot and quivers your whole ammo count. New characters overview (`/codex alts`).
- Tooltips: what an item is still used for (your and your alts' recipes, writs and crates, quests; Shift for the names), and for enchanters the disenchant value from players' recorded disenchants (needs Tylesser - Data).
- Raids: every dungeon and raid run is recorded (time, deaths, XP, money, bosses, your loot) with best and average times, a live panel inside, and how many new instances you entered in the last hour (`/codex raid runs`).
- Commerce: a goal on the Writs and Crates tabs (a standing, more reputation or an amount of Merchant's Favor) shows what it takes and puts it on the buy list. Empty crates in your bags count toward a Favor goal (only their fill goes on the list).
- Auction house upgrades: the best upgrade for each slot (or why there is none), a budget per item, and a second score of your class with both gains shown.
- Trade Crier: share what your recipes make with your guild and group, find who can craft an item (`/codex crier crafters`) and see "Crafted by" in item tooltips.

## 1.48.0

- Proc glow: Arcane Blast also gets the two moving designs and the burst-in look. Each stack lights its part of the gauge and pops a new arcane charge in (circling the orb in design A, in a row under a turning rune circle in design B); at four stacks the orb fills and bursts with a flash, a shock ring and sparks.

## 1.47.0

- Proc glow: Arcane Blast gets its own art beside your character. It counts your stacks: each one lights another of four segments along the arc and another of four diamonds under the orb, and at four the orb bursts. This works in fights too, where the count is read from Arcane Blast's mana cost.
- Ready for WoW Forever 1.60.2: the Whisper button in the group finder, the Legacy points on the info bar and in the loot text, the guild bank's Log button (it opens the game's menu, pick Log there), the restyled bank, the Commerce Authority tab's place in the auction house, a clear message for self-found characters buying at the auction house, and the out-of-range shade on round cooldown icons.

## 1.46.2

- Raids: Blizzard's tuning of 16 and 17 December is marked (Barrow Deeps, Hyjal Summit and, for the first time, Onyxia's Lair), so numbers from before and after it aren't compared without a note.

## 1.46.1

- Professions' profit list: the queued mark (Q2) and the craftable count ([3]) now sit at the right end of the name column, and a long recipe name is shortened before them. Before, a long name pushed them out of sight.

## 1.46.0

- Codex now works with **OpenMap** (the addon that draws every zone as one map you zoom and drag). Your quests and the dungeon entrances on its zoomed-out map were hidden under its art: they show again. Zoomed in on a zone, the innkeepers, flight masters, mailboxes, dungeons and Commerce's writ NPCs of the zones around it have their icons too.
- The zone levels line on OpenMap's map names the zone under your cursor (it could show the zone next to it) and no longer repeats the levels and fishing skill OpenMap writes itself; the Mining and Herbalism ranges are added below.
- Town services on the map: with OpenMap's own town icons switched on but no Questie data for them, the map showed neither. Codex shows its own then, and leaves out only the professions' trainers OpenMap shows.

## 1.45.1

- Raids: the "tuned" mark on your numbers per boss now knows Blizzard's later raid changes too: Hyjal Summit on 2026-12-11, Barrow Deeps and Hyjal Summit on 2026-12-15.

## 1.45.0

- Cast bars: every class cast and channel now has its look, including Forever's talents and runes (Arcane Blast, Arcane Wrath, Frostfire and Spellfrost Bolt, Mind Sear, Mind Spike, Penance, Vampiric Touch, Chaos Bolt, Incinerate, Shadowflame, Healing Rain, Nourish, Wild Growth, Revive, Slam, Sniper Shot and more). Channels like Mind Sear and Arcane Wrath show their ticks.

## 1.44.1

- Commerce: on non-English clients the window, the Writ NPCs window, map pins and the "also takes" tooltip line now show the items writs ask for in your game's language (they showed the English names). The search box finds writs by either name.

## 1.44.0

- Cast bars: **realistic looks** (sixteen new looks, made like Proc Glow's realistic shows): Wildfire, Fel Pyre, Frostbite, Arcane Torrent, Umbral, Dawnlight, Overgrowth, Thunderhead, Lava Flow, Breaking Wave, Plague, Comet, Homecoming, Forge, Sands of Time and Spirit Wisps. Each has a moving fill (burning coals, cracked ice, lava with a glowing crust, water with caustic light...), a frame of its own (forged iron, gold, elven silver, carved stone, bound wood) and effects that leave the bar: flames licking up with embers and smoke, ice crystals growing on the frame and shattering when the cast ends, lightning running along it, a vine with leaves and flowers, molten drops, a breaking wave, a comet with shooting stars, wisps with trails. **Match the spell, realistic** gives each spell its realistic look (drains get Plague, summons Sands of Time, resurrections Spirit Wisps, portals Homecoming), or pick one for every cast. They show in the Show all looks window too.
- Experience bar: **realistic liquids** (fourteen new looks, in a glass tube with a housing of brass, iron, silver, stone or wood): Mana with moving caustic light, Quicksilver, Molten Gold, Lava, Healing Draught (fizzing), Arcane Plasma, Fel Ooze, Starlight, Amber Honey (slow, with specks), Frost Slush (floating ice, frosted glass), Shadow Smoke, Hourglass Sand, Spirit and Standing Colours (your reputation standing's colour). Each sloshes at its own pace: honey and lava ooze, quicksilver bounces.
- Experience bar: **Show all liquids** opens a window with every liquid filling side by side.

## 1.43.0

- Commerce Authority, Crates tab: a **Cheapest / Per Favor** button sorts the crate ranking by the total cost or by what each Merchant's Favor costs, so the most Favor for your gold comes first. The Buy list takes the first crate of the order you chose.

## 1.42.0

- **Cast bars** (new, off until you switch it on; Unit frames > Bars): your cast bar takes the look of what you cast. Fire, frost, arcane, shadow, holy, nature and physical spells each get their own fill, moving texture and edge (a flame, a frost shard, a star, a leaf). Your hearthstone, a mount, fishing, crafting, mining, herbs, skinning, opening a lock and bandages get a picture of the task. **Match the spell, ornate** adds a frame, end caps and particles (Inferno, Glacier, Void Maw, Radiance, Stormcaller, Magma, Tidecaller, Starfall, Felblaze, Orrery, Wildgrowth, Blossom), or pick one look for every cast. Channels show a mark per tick, casts a latency zone at the end, pushback marks the time lost, an interrupt turns the bar red with a shake, a finished cast flashes, and a craft queue counts its items ("3 / 20"). Enemy casts on nameplates, the target and focus glow gold while you can interrupt them and get grey stripes and a shield when you can't. **Show all looks** opens a window with every look casting side by side.
- **Experience bar** (new, off until you switch it on; Info bars > Experience bar): experience poured like a liquid. It sloshes in as you earn it, with waves, bubbles and sparkles; completed quests wait as an orange striped part ahead of it (all, or only tracked ones) and rested experience as a pale band; a level up pours to the end and flashes. It can follow your watched faction in the standing's colour (always, or at max level), and a new standing pours and flashes too. Hover it for this session's numbers: per hour, time to level, time at this level (after /played). Its own bar, moved in Edit Mode with any width and height, or over the game's experience bar; 20 segments, glass shine, gains floating up, a choice of texts and colours (theme, game purple, class, faction, the cast bar schools). While nothing changes it can stay, fade or hide after 3 to 60 seconds, and hide in combat; a real change or pointing at its place brings it back.

## 1.41.0

- Bags: items kept in your reagent bag show a small green mark (a pouch with a leaf) in the bottom-left corner, and the tooltip says how many are in there.

## 1.40.0

- Buffs: **Add world buffs** (or `/codex buffs world`) tracks your faction's Rend buff and Rallying Cry with their time left. **World buff alerts** (on by default) give a raid warning when a herald announces one ("Warchief's Blessing in about 6 seconds"), also from guild members with Codex or Buff Tracker in another city, and a chat line when one has 5 minutes left.
- Professions: new **Darkmoon** tab (`/codex darkmoon`): each Darkmoon Faire deck's price against its eight cards, the cards you have and what the missing ones cost.
- Raids: your numbers per boss are marked when Blizzard tuned the raid since last week (Barrow Deeps and Hyjal Summit, 2026-12-10), so a nerf doesn't read as better play.

## 1.39.0

- Raids (a page of its own, on by default): every character's lockouts in The Barrow Deeps, Hyjal Summit and Onyxia's Lair and how far each is in Onyxia's attunement, in one window (`/codex raids` or the info bar's new **Raids** text). At a raid's door, a line says whether you are saved there and how many bosses are down, and in Onyxia's Lair your fire resistance. After each boss, your damage or healing per second from the game's damage meter against last week. Boss notes you write show when the fight starts; the raid leader can send theirs to the group. Tabs for a raid check (everyone's attunement, lockouts, durability, fire resistance, flask and food, from group members with Codex or Raid Ready), what to carry per raid, a loot wish list with every boss's loot and alerts when a wished item drops, and Pull / Break timers. Also a new addon of its own: Tylesser - Raid Ready.
- Buffs: **Add raid buffs** (or `/codex buffs raid`) tracks a flask or elixir and a food buff that show only inside Onyxia's Lair, Hyjal Summit and the Barrow Deeps, plus Fire Protection (either potion) and, for paladins, Fire Resistance Aura in Onyxia's Lair. The Natural flasks now also show in Hyjal Summit and the Barrow Deeps, and zone rules name raids and dungeons in your language.
- Professions: a **Raid** filter in the profit list keeps only recipes for raid supplies: flasks, elixirs, protection and other potions, food that makes you well fed, weapon stones and oils, armor kits, bombs, bandages, and gear with fire resistance for Onyxia's Lair. Their tooltips say so too.
- Drop sources in tooltips also name raid and dungeon bosses with their raid or dungeon and the chance per kill ("Onyxia (Onyxia's Lair, 12%)"), from what players record with Tylesser - Collector 1.6.0.
- Raid warnings and boss emotes in the middle of the screen now use your theme's heading font with a dark outline, so they stay readable over any scene; their colours stay the game's (restyle part on the Chat page).
- The Tylesser settings window lists the addons in one column, each with its icon and name.
- Buffs: a tracked buff counts as on while you have its Greater or group version (Greater Blessing of Kings for Blessing of Kings, Arcane Brilliance for Arcane Intellect, Prayer of Fortitude, Gift of the Wild and the others), so the row and ready checks no longer call it missing.

## 1.38.0

- Proc shows: an object's glow now always draws under the object. The game drew them in no fixed order, and a glow on top washed objects out into flat bright shapes (Echo of Command's crowns).
- Nameplates and unit frames: a mob of level ?? (a boss) shows the game's skull on its level badge again; the nameplate restyle had hidden it, leaving an empty disc.
- Unit frames (portrait style): the name sits in the health bar's top left corner and the health numbers in its bottom right one, so a long name no longer runs into the numbers (frames whose health bar is too short for two lines keep them side by side).
- Proc art no longer shows during a fight while the ability's own cooldown runs (Hammer of Wrath at 20 % health showed its art on cooldown: the game hides cooldown times in fights, so the art now reads the cooldown state it still gives).
- Themes reach the standalone Tylesser addons: they take the theme you pick in Codex, and the Tylesser settings window (yours too) has a **Theme** button with all eight looks.

## 1.37.0

- Commerce: Blizzard's writ hotfix of December 8: writs give 175 / 225 / 300 reputation (Journeyman / Expert / Artisan), each writ can be turned in only once (they were daily), and Expert writs need level 20, Artisan writs level 35. Tooltips, the cheapest lists and the costs per 100 reputation use the new amounts; the amounts your turn-ins taught before the hotfix are forgotten once. All NPCs shows "done" and "needs level 20 / 35", and **Not done yet** replaces Not done today. The cheapest lists leave out writs you have turned in or can't turn in yet.
- Commerce: writ tooltips show the gold a writ pays when turned in (up to 1g / 2g 50s / 6g since the hotfix), and say when you have turned it in already or need a higher level for it.
- Commerce: the trade hub's two new quests after "Shipping Label" show as the last line of **Next standings**: "You're Hired!" (stock 3 more crates: 3,000 reputation, 25 Favor) and then "Special Deliveries" (3 writs, counting the ones you turned in since the hotfix: 4,000 reputation, 30 Favor). While a quest is in your log, the line counts what is left from its objective. The game has no data on these quests yet: the Alliance's are built in, the Horde's are learned when Dokimi shows them to you (until then the line says "(if not done yet)").
- Professions: the profit list's status line says how many recipes your filters hide ("3 hidden"); point at it to see which filter (the profession window's own search, Craftable now, Has AH price, Often listed, Min profit) hides how many.
- Commerce: **All NPCs** now opens the Writ NPCs list on top of the Commerce window, like a page laid over it (same corner, drawn above it, moving with it). Opened on its own it still uses its own place.

## 1.36.0

- Proc art: 86 new pieces to choose from under Art. Each proc with Codex art has two more moving designs (design A and B) and a show that bursts in when it lights (swords clash in a shower of sparks, an axe falls, a hammer drops down a beam of light, a seal stamps down when the stacks are full, a fire blast at full Heating Up). For any proc: twelve moving styles (storm ribbon, phoenix wing, orrery, rune river, spirit flames, blooming thorns, floating prisms, void rift, comet, shockwave, dragon scales, halo wing) and fourteen shows with real-looking fire, smoke, sparks, lightning, ice and steel (fire blast, summoning circle, portal, pillar of light, lightning strike, crystal growth, wings unfold, blade storm, crest slam, meteor, arcane bloom, frost nova, shadow smoke, totem rise). "Show all arts" has a tab for each kind: the moving ones move there, a show plays when you point at it. "Show detail" is Full by default (as many particles as the preview, with their soft glow, long glowing trails, motion blur on flying weapons and light sliding along the steel); "Lighter" uses fewer for slower computers.

## 1.35.0

- Edit Mode layouts: what you move or size in Edit Mode now belongs to the layout you're on. Switch layouts and Codex's unit frames, party stack, quest tracker, personal bars, loot text, buff row and proc art go to that layout's places and sizes. A layout you haven't arranged yet uses the places you had before.
- Professions: new Leather tab next to Herb, Metal & Stone and Cloth on the profit list: every leather and hide with an auction price or in your bags, what it sells for and what yours are worth. `/codex leather` opens it without a profession window.

## 1.34.0

- Filter the group list (Chat page, on by default): the Looking For Group window gets role and class buttons above its list. Pick roles to see only players who signed up for them (and groups that still need them), or classes to see only players of those classes. The bar says how many rows the filter hides; with nothing picked the list is the game's own.

## 1.33.0

- Professions: new Herb, Metal & Stone and Cloth tabs on the profit list: every herb, ore, bar, stone and cloth with an auction price or in your bags, with what it sells for at the auction house (after the cut) and at a vendor, how many you own and what they are worth. No crafting needed: `/codex herb`, `/codex ore` and `/codex cloth` open them in a window of their own without a profession window (`/codex materials` opens or closes it). The first time (and after a game patch) Codex reads the game's item list, which takes a moment.

## 1.32.0

- Gamepad mode: Codex's windows and menus work with a controller. The cursor moves into a window when it opens (bags, bank, guild bank, quest windows, the Codex window, pickers, menus and the rest), B closes it, and menus and small dialogs hand the cursor back to the window they came from. Panels that open by themselves beside another window (Restock beside the vendor, the quest window's side panel) join without taking the controller from the game. The game's own bag, bank and NPC windows that Codex stands in for no longer catch the cursor off screen. A window opened in a fight joins when the fight ends (the game allows it only then).
- Info bar: in gamepad mode the bar makes room for the gamepad's button help at the top left (its first line was under the bar).

## 1.31.0

- Tylesser settings window: the addon list is narrower: each addon is a small square icon tile, three to a row; an addon with sub-pages (Buff Tracker's Party buffs and Dispels, ...) has a +/- in its tile's corner that shows or hides them.
- Tidy the quest log: Abandon grey quests and Share quests moved from the bottom of the quest list, where they hid the last quests, into the menu of the gear beside the quest list's search box.
- Bags: your own categories. Drag an item onto a category's name and it always goes there; while you hold an item, the bag window's footer becomes a New category spot. Right-click a category's name to make, rename, move or delete your own categories (deleting one sends its items back).
- Quest windows: when you hand in items, the count shows everything you carry, also above what the quest asks (23/10 instead of 10/10).
- Commerce writs: the Elixir of Defense writ now asks for the right item (the game renamed the old one Elixir of Lesser Defense, so prices and buy lists showed the wrong potion), the Potion of Demonslaying writ knows its item, and 9 more Artisan writs know who takes them (142 of 150).
- Commerce crates: Artisan crates (20 Merchant's Favor, 40 for made goods) are no longer marked as a guess.
- Commerce crates: an empty Waylaid Crate's tooltip says it can also be turned in with a Forged Delivery Receipt (15 Merchant's Favor, from Friendly) for 50 reputation (55 with Diplomat); not shown at Exalted.

## 1.30.0

- Hold **Alt** and drag a corner of any Codex window (the Codex window, bags, bank, guild bank, price history, quest windows, Commerce Authority, buff windows, ring picker, copy chat and more) to make it bigger or smaller; the opposite corner stays where it is. The Codex window's drag is its Window size setting. Alt + right-click a corner gives it its normal size back; each window keeps its size.

## 1.29.0

- Buffs: ready check report (what you're missing or what runs out soon), your group's flasks and food (`/codex buffs group`), a restock panel at vendors, and export / import of your tracked list (shared with Buff Tracker).
- Trade Crier: quiet while you are queued for a group, in a group inside an instance or away (three options, on by default; a click still posts), and posts and whispers counted per message (on its row and its button's tooltip, right-click resets).
- **Smaller raid frames in big groups** (Unit frames > Raid, off by default): the game's raid frames shrink to the size you pick (70-95 %) while your group is bigger than 10-30 players, or in battlegrounds. Out of combat only; the top-left corner stays put, and Edit Mode shows them at their own size.
- **Repair warning** (Trade > Merchants, on): entering a dungeon or raid with gear under 30 % durability (20-50 %) names the worst item in chat and flashes the info bar's durability slot, once per entry.
- **Tidy the quest log** (Quests > Quest log, on): Abandon grey quests and Share quests buttons at the bottom of the quest list; both list the quests and ask first, never in a fight.
- **Drop sources in tooltips** (Tooltips > Extra lines, on; needs Tylesser - Data): item tooltips show the three likeliest creatures, chests or fishing spots that drop the item, with the chance players saw.
- Tylesser settings window: each addon's row in the list shows only its icon (hover it for the name); sub-pages keep their names.

## 1.28.0

- Buffs: **items from your bags** in the list of buffs to add: pick an elixir, flask, scroll or other usable item and its buff is tracked with the item attached, so a click on the icon uses it. Food, bandages and weapon oils aren't offered (weapon oils have their own weapon enchant entries).
- **Items with rules of their own** (you can change them like any other rules):
  - Arcane Censer and Elemental Attractor: Magical Awareness, only in dungeons.
  - Against the Scourge (Eastern and Western Plaguelands, Stratholme, Scholomance, Naxxramas): Argent Dawn Commission and Lichbane (a click puts them on; worn anywhere else they say so, and the click puts back the trinket they replaced), Holy Mightstone, and Consecrated Sharpening Stone and Blessed Wizard Oil on your main hand (only their own enchant counts).
  - Flasks of Natural Accuracy, Aggression, Precision and Swiftness: only in Mount Hyjal, where their bonus works.
  - Westfall Stew in Westfall and Sweetpaw Jam in Mount Hyjal (their own Well Fed, not any other), and the Hoof-Shaped Foot Pedal in Desolace.
  - Seal of the Dawn: only in Naxxramas.
  - Battleground supplies (rations, bandages, draughts, battle standards): shown while you carry some, in the battleground where they work, so you remember to use them.
- **Only in these zones:** a new part of the "Where buffs show" window. **Add where I am** adds your zone (or the dungeon you're in), **Clear** removes them all. A buff with zones shows only there.

## 1.27.0

- Trade Crier: new option **Move each button on its own**: drag one message's button anywhere without moving the others. Buttons you never drag stay together in the bar; "Put the buttons back" brings them all home.

## 1.26.0

- Unit frames: while you cast, the end of your player frame's mana bar darkens by what the spell will cost, with a light line where your mana will be once it lands (as on Personal bars).

## 1.25.0

- Tooltips: quest items name the quest they belong to, also when no objective names them: the item you use for a quest (like the Beacon Torch), one that started a quest you have, or one the quest's text mentions.
- Quest tracker: clicking a quest whose zone is folded in the quest log opens that zone and shows the quest, instead of only opening the log.
- Party buff buttons: in a party, or alone, they cast the single-target buff (Arcane Intellect, Power Word: Fortitude, Mark of the Wild...) and keep your reagents. The group spell (Arcane Brilliance, Prayer of Fortitude, Gift of the Wild...) is only used in a raid, as Greater Blessings already were.
- Buffs: where the game hides buffs (like in battlegrounds), a buff you cast there no longer stays as a "When missing" icon.
- Rings: fixed a Lua error when Codex loads ("table index is nil") after switching to a profile with fewer rings. Switching profiles no longer leaves empty rings and slots behind, and ones already saved are cleaned up.

## 1.24.0

- Info bar: the game's objectives and scores at the top of the screen (like Alliance and Horde 0/3) move below the bar instead of under it.
- Rings: the slot picker shows each spell's rank, and **Only the highest rank** (on by default) hides the lower ones. A lower rank you pick is cast at that rank; the highest rank keeps following new ranks you learn.
- Rings: the slot picker closes with the Rings page and the Codex window.

## 1.23.0

- Tylesser settings window: drag its bottom right corner to make it bigger, and each addon in its list shows its icon.
- Trade Crier: messages can also go to General chat (for all of them or one message), and its icon and where-and-when lists close when you click anywhere else.
- New option **Track the quests of your zone** (Quests page, off by default): entering a zone tracks its quests from your log, and leaving untracks the ones Codex tracked. Quests you track yourself stay, and one you untrack stays off until you change zone.
- Professions: the profit block no longer covers an enchant's "Select Item to Enchant" slot (or other optional reagents): it moves under them.
- Quest tracker: dungeon and raid quests get the game's dungeon or raid icon at the end of their title.

## 1.22.1

- Proc art on the top and bottom places: the emblems of the Codex art now stand upright there, moving parts included, instead of lying on their side. The spell's icon look also shows its icons above and below you now, upright.

## 1.22.0

- Professions: the profit block shows the recipe's **craft time**, and how long all you can make right now takes ("30 s, all 4: 2:00").
- Trade Crier: a click posts a message whenever you want; the countdown only shows when it is due. Each message is written in a box of several lines, and its **-** button folds it to one line.

## 1.21.1

- Backspace and other keys work again in a search box or chat while the Buffs, Trade Crier, Rings or skull key pages are open. Their key buttons took key presses even when they weren't waiting for a key.

## 1.21.0

- Proc glow: Heating Up now lights Pyroblast at 3 stacks in fights where the game hides your whole buff list (seen in a dungeon). The stacks are then counted from Pyroblast's cast time. `/codex procglow` says when the game hides your buffs.
- Buffs: no dispel button for **Mother's Milk**, the poison a Lower Blackrock Spire quest needs you to keep.
- New `/codex procglow record`: records what the proc glow sees during your next fights (buff stacks, Heating Up's reading from Pyroblast's cast time, what glows) into Codex's saved file, for 10 minutes or until `/codex procglow record stop`. Type `/reload` afterwards and send `WTF\Account\<account>\<realm>\<character>\SavedVariables\Codex.lua` with your bug report. It changes nothing the glow does.

## 1.20.1

- Clicking a quest in the Codex quest tracker opens it on the world map again, with its details, as the game's own tracker does. Codex now lets the game's own buttons do the opening, so the "Interface actions failed" messages fixed in 1.19.3 stay gone. In a fight a click still only focuses the quest. Quests the game's hidden tracker has no room for open too: Codex opens the quest log and then clicks the quest in it, so its details show and the map moves to it.

## 1.20.0

- Proc art comes alive: on every Codex art piece the emblem moves (Overpower's swords clash, Execute's axe and the Hammer of Wrath swing, rays and seal rings turn, flames flicker, the shaman's lightning flashes, Victory Rush's arrow and the arcane missiles surge, Mongoose Bite's fangs snap, the scales of Justice tip, the claws of Counterattack flash in turn), and the sparkles, embers and motes drift along the arc, fading in and out. The sixteen styles move too: flames lick, runes light up in turn, feathers flutter, moons rock, lightning flashes, leaves sway, shards glint, stars twinkle, swords thrust, daggers rock, arrows fly along the arc, claw marks flash, skulls float, snowflakes turn and drift, the rays pulse and the sigils turn. Also in the preview and in the gallery of all arts. Needs a game restart, not just a reload, the first time (new texture files).

## 1.19.3

- Fixed "Interface actions failed because of this AddOn" piling up when you open the world map in a fight. Codex no longer opens or changes the map itself: clicking a quest in the Codex quest tracker focuses it (it shows on your map, and chat says which key opens the map), Codex's quest pins on continent maps let the click through to the map (it opens the zone, as clicking any zone does), the info bar's location says which key opens the map, and a Commerce writ without a known delivery spot is focused on your map.

## 1.19.2

- Commerce: the window no longer opens by itself with the auction house: the new **Commerce Authority** tab at the bottom of the auction house opens it beside it, and closes it again. Tick **Open beside the auction house** on the Commerce page to have it open by itself as before.

## 1.19.1

- Highlights: the "!" on quest objects, quest mobs and quest-starting items is now a sharp drawn mark instead of a blurry font character.

## 1.19.0

- Buffs: **Paladins share their blessings** (with Buff Tracker or Codex users in your group: their choices on the Party buff buttons page, a chat line when two of you chose the same, and buttons that leave a blessing to the paladin giving it), and **one key for the next missing buff** (Buff tracker section, or `/click CodexBuffsNextBuff`).
- Mail (new module, off until you switch it on): **Open all** and **Gold only** in the inbox (skips Cash on Delivery and Game Master mails, keeps taking gold with full bags, one chat line with what you got), **recent names** and your characters beside the To box, and **Alt-click** a bag item to attach every stack of it. Leaves the mailbox to Postal when it is loaded.
- Trade Crier: **Buyers in Trade chat** (off until you switch it on): players asking in Trade chat for something you make (a link to an item your recipes make, your profession, an item's name or your own keywords, with a request word like LF, WTB or need) give a chat line with their name to click, a sound if you like, and a row in `/codex crier requests` with a **Whisper** button. Whisper only opens the chat box with your reply in it; nothing is ever sent for you.
- Professions: **Crafting cooldowns** of all your characters (the clock on the profit list, the page, `/codex cooldowns`, a chat line when one is ready; a cooldown shows after its first use with the profession window open).
- Professions: the **shopping list expands crafted reagents**: a reagent that is cheaper to craft is replaced by what it is made from.
- Professions: **Owned free can count your other characters** (off by default; the Bags module's records, or Syndicator).
- Professions: **Days on the AH**: recipe tooltips say on how many of the recent days Codex scanned the item was up for sale, and an **Often listed** filter keeps those seen on at least half of them. Codex sees listings, not sales.
- Stat Delta: **Best in your bags**: `/codex statdelta best` or the page's button lists, per slot, the bag item that beats what you wear; a worn item's tooltip names a better one. Upgrade arrows in the auction house lists too.
- Auction house: **Upgrades** in the panel lists gear on sale that beats what you wear by Stat Delta's score (prices of the last two days), biggest gain first.
- Commerce: **Delivery route**: Route on the Writs tab (`/codex commerce route`) puts waypoints on the NPCs who take your ready writs, nearest first; with TomTom every stop gets one, else the first and chat names the rest.
- Commerce: **Writ NPCs on the map**: the world map shows who takes your writs, green when one is ready, gold while it needs its item; hover for the writs, click for a waypoint.
- Commerce: **Characters tab**: every character's standing, Merchant's Favor, writs and crates, with totals and when each was last played.
- Commerce: **Crate price alert** (off until you switch it on): a chat line when a crate plus its cheapest fill costs at most the amount you type, once per crate each session.
- Vendor search: **Mounts and pets** get the green Known mark when you have them; **Unknown recipes** is now **Unknown** (recipes, mounts and pets you don't have). **Can afford** shows only what you can buy right now. **Alt-click** a stackable item to buy several stacks at once: type how many or click Max, and Buy makes one purchase per stack, as many as your gold, the vendor's stock and your bags allow.
- Proc glow: **Warning before a proc ends** (off until you switch it on): in a buff proc's last seconds (2 by default, 1 to 5) its glow pulses faster and its art flashes, with a sound if you pick one. Buff procs only (Shadow Trance, Clearcasting, Heating Up, Missile Barrage, the seal echoes, your own); in a fight it counts from when the proc lit, for buffs you track in the cooldown manager.

## 1.18.1

- Professions: **Fix: vendors that sell above the auction house**: a reagent now costs the cheaper of its vendor price and its auction price, and a dearer merchant (such as the Black Market) no longer replaces the price a cheaper one sells it for. Before, recipes like the dyes could show a big loss after a visit to the Black Market.

## 1.18.0

- Commerce: **Beside the auction house**: the Commerce window opens docked to the auction house's right edge (right of the Codex auction panel) when you open it, and closes with it. When it's closed, a Commerce Authority button on that edge opens it. Drag it away to keep it open where you put it. Option **Open beside the auction house** (on by default).
- Commerce: **Writs and Crates tabs**: the Commerce window has two tabs. **Writs** holds your reputation, the writs in your bags, your deliveries, the next standings and the cheapest reputation (by writ, NPC or zone). **Crates** holds your Merchant's Favor, the crates in your bags, the crates you have to fill and every crate on the auction house by what turning it in costs: the crate's price plus the cheapest way to fill it (a Sealed crate's price alone), cheapest first, with the cost per Merchant's Favor. Scroll that list with the mouse wheel. Click a crate at the auction house to search for it and everything that fills it (each result opens with one crate's worth), elsewhere to put it and its cheapest fill on the Codex buy list (also the Crates tab's own Buy list button). The window remembers the tab you used last.
- Commerce: **Crate fills come with their amount**: when you click a crate at the auction house and open one of the items that fill it, the game's buy box already holds how many your crates still need (less what your bags hold). The crate buy list keeps that amount too. You still press Buy yourself.
- Proc glow: **One preview for all its options**: instead of a glow preview beside the glow style and one beside each per-ability list, a single preview shows a proc as it will look: its button with its glow, its art on its side or sides, and its art, side and glow style written under it, with Play. Hover or pick an ability in any list to see it there. It shows in the info panel on the right, above the section's description.
- **Clearer settings**: more room between sections; the proc glow options come in titled groups (Glow, Art, Sound); thin lines split up the Commerce, Trade Crier and Stat Delta pages.
- **Open Codex from Options > AddOns**: the **Tylesser** entry there (shared with the other Tylesser addons) has an **Open Codex** button.

## 1.17.0

- **In your language**: Codex is translated into German, French, Spanish, Russian and Brazilian Portuguese (other clients stay in English). Russian clients get the game's font where a theme's font has no Cyrillic letters (Runestone, Hearthwood), Korean and Chinese clients everywhere; the What's new window stays in English.
- Commerce: **Fills its gaps from players' data**: with Tylesser - Data installed, writs whose NPC isn't known yet show who takes them and where, and crates show the Merchant's Favor players' recorded turn-ins gave, once someone has collected them with Tylesser - Collector. Your own turn-ins still come first.
- Commerce: **The plain Waylaid Crate** says to read its label (using it turns it into a crate of one kind), and **Waylaid Herbs** says to read its shipping bill, or shows the bill from players' data.
- Trade Crier: **A channel and a time of day per message**: the city button's list now also picks the channel a message goes to (Trade or Trade (Services), or the one set for all) and the time of day it is for (mornings, afternoons, evenings or nights, by your clock). Outside its hours a message's button hides and the post key skips it. The list stays open, so you can set all three at once.
- Proc glow: **A tip for paladins**: with Unsealed Wrath, a one-time chat line explains when the seal echoes glow (3 stacks, on the seals you could switch to) and that in a fight Unsealed Wrath has to be tracked in the cooldown manager.
- Proc glow: **Other game languages**: the paladin's seal echoes and Clearcasting's spells now light on German, French and other clients too (they were matched by their English names).
- Buffs: **Other game languages**: party buff buttons, blessings, dispel buttons and "Add class basics" now work on German, French and other clients (they used the spells' English names, so no button showed).
- Commerce: **Other game languages**: your faction is found by its ID, so the window's standing and the reputation per writ work on every client; "Only my professions" finds your professions in any language; the NPC who takes a writ no longer shows twice when you turned one in on another client.
- Commerce: Four writs that only knew their item by name now know its ID (Catseye Draught, Gyromatic Micro-Adjuster, Draught of Detect Demon, Gnomish Alarm-O-Bot), so they get prices and a buy list on every client.
- Quest info in tooltips: kill objectives are read in the game's language too (it looked for the English "slain").
- Highlight: objects named in a quest objective now get the quest mark (the lookup never matched).
- Auction: the stack's sell price line is found on French clients too.

## 1.16.1

- Commerce: **Herb crates from Expert on now show their lines**: "Waylaid Crate: Earthly Artisan Herbs" and the other Earthly and Flowering crates showed no Favor, price or fill list in their tooltip. Crates are now known by their item, so this also works in every game language.
- Commerce: **Sealed Elite Crates** are known too (their Favor is a guess until you turn one in).

## 1.16.0

- Trade Crier: **a message for one city only**: the new city button next to a message's icon picks the city it is for (or any city). Its button then shows only there, and the post key skips it elsewhere, so you can write a different message for each city you trade in.
- Trade Crier: **city icons**: the icon picker has the six capitals' teleport icons, so a message's button can show which city it is for.

## 1.15.0

- Bags: **items that start a quest get a "!"** in the top-right corner of their slot in Codex's bag window (the game's own "!" was hidden along with its quest border). Part of Highlights > Quest items in bags.
- Stat Delta: **talents that turn one stat into another now count** under "Your character", at the rank you have. Mental Dexterity adds your Intellect to your Attack Power, so a +10 Intellect ring now shows +10 Attack Power for an Enhancement shaman. Also Careful Aim, Mental Quickness, Champion of the Light, Spiritual Guidance and Arcane Resilience, and the talents that raise a stat by a percentage (Ancestral Knowledge, Toughness, Lightning Reflexes and others). The upgrade score and arrows use these totals too.

## 1.14.0

- Auction House: **a Buy button for "Below vendor"**. Each click buys the top item of the list while it is still under the vendor price: stackable goods every one under it, other items the cheapest one (gear is left to the auction house window). The price is checked again just before paying, and if it is no longer under what a vendor pays (or more than you have), nothing is bought. The line above the button says what the next click buys and the profit. "Stacks only" beside it limits it to stackable goods (cloth, herbs, ore...). The game needs a click for every purchase, so Codex never buys on its own.
- Auction House: a search started outside the Codex panel (the Search and Reagents buttons of a recipe, the Commerce buy list) now shows its results there even while "Below vendor" is open.
- Chat: **Whisper group leaders**. Write a message once (Chat > Whisper group leaders), and every group in the Looking For Group window gets a Whisper button: one click sends your message to the group's leader. The button says "Sent" afterwards, and the same leader can be whispered again after two minutes.
- Buffs: Dispels: **debuffs now show in combat too**. In a fight WoW Forever hides a debuff's name and type from addons, so no dispel button lit up and no icon appeared. Now the game is asked which debuffs you can remove: if you know one dispel, its button lights up as before (with the spell's icon) and an icon appears where no button was; if you know several, an icon with your dispel's icon shows (not clickable, since the game doesn't say which spell fits).

## 1.13.0

- Chat (with the restyled chat on): **every chat tab stays in view**. When a new whisper tab (or any new window) would push tabs off the chat bar, all tabs get the same smaller width so they fit, instead of hiding behind the arrow button. Names that don't fit are cut short.
- Auction House: **items on sale for less than a vendor pays**. A full scan notes every auction priced under the item's vendor sell price; click "Below vendor" in the Codex panel beside the auction house to list them, ordered by what buying every cheap one and selling it to a vendor makes, or with the Total / Each button by the profit on one item (each row shows that amount and how many there are). Click one to open it in the auction house. Browsing and searching keep the list current: an item bought up or no longer cheap leaves it. Without a recent full scan the list still fills from your saved auction prices: every item last seen under its vendor price shows, with the profit for one (the tooltip says when the price was seen).
- Auction House: **fixed prices of items listed several at a time**. A full scan and the item buy view divided the price per item by how many were in the row, so such items were saved (and shown in tooltips and on the Prices page) several times too cheap. The wrong prices from your last full scan are removed once; scan again to fill them in.

## 1.12.0

- Trade Crier: **a button per message** by your character, each with its own icon, countdown and glow. Click the one you want to post; the post key still posts the one that has waited longest. The buttons sit side by side (or in a column: "Stack the buttons in a column"), and dragging any of them moves them all.

## 1.11.0

- Trade Crier: **several messages** (up to 8 per character), **each with its own time in seconds** (30 at least): a message goes out again only once its time has passed, and the button posts the one that has waited longest. Untick a message to keep it without posting it. Your message and your time from before become the first message.
- Trade Crier: **an icon per message**. Click a message's icon to pick another; until you do, it shows the profession the message links. The button shows the icon of the message that goes next.

## 1.10.0

- New, optional: **Skull mark** (Unit frames > Skull mark, or `/codex skull`). Pick a key: pressing it puts the skull on your target, and so does clicking the small skull button. It works only while your group role is the one you gave the skull to (Tank by default; Healer, Damage or any role too, and optionally when you have no role set), and by default only in a party or raid. The game doesn't let addons put markers on by themselves, so it marks when you press the key: press it as you pull. It never takes a skull off. Off until you switch it on.
- Buffs: **your group role in "Where buffs show"**. Show a tracked buff only as tank, healer or damage, or with no role set. A role change updates the row.

## 1.9.2

- Bags: a key button above the bags (beside the view and combine buttons) hides or shows your keyring and other keys, in categories and in bag order, also when you look at another character's bags. The same switch is "Show keys" in the bag options.

## 1.9.1

- Trade Crier: no more Lua error every frame while a post is due (the button's glow).

## 1.9.0

- New module, **Trade Crier** (Chat page, off until you switch it on): write a message with your profession links once (`<Tailoring>` becomes your Tailoring link, `<professions>` all of them), and while you are in a city with Trade chat a button lights up every few minutes. One click, a key you pick or `/codex crier post` posts it; the game doesn't let addons post on their own. Also out as its own addon, Tylesser - Trade Crier.
- Auction house: a **price history window** for each item. Click an item on the Auction prices page, Shift-click a result in the panel beside the auction house, or type `/codex history` and an item link or name. It charts the item's lowest price per day with how many were up, shows the lowest, highest and average price and the change, and lists every saved day. Pick 7 days, 30 days, 90 days or All.
- Each day now also keeps its highest price and how many were up, not only the lowest price.
- Price history can be kept up to a year (7, 14, 30, 60, 90, 180 or 365 days). Days older than 90 are kept as one entry per week, so the saved file stays small.
- Item tooltips show the past week's average price and how today's price compares (+12%, -5%). Hold Shift to see the last five days. Switch it off with "Price history in item tooltips".

## 1.8.1

- World map: the Map extras (funnel) button sits inside the breadcrumb bar at its right end, as tall as the zone buttons and on their middle. It used to hang 2 pixels low over the bar's edge, squeezed against the filter button.

## 1.8.0

- Professions: a **Min profit** filter under the profit list hides every recipe that loses money or earns less than the amount you type per craft (like `1s`, `50s` or `1g 50s`). Typing an amount turns it on.

## 1.7.1

- Proc glow: Heating Up now shows in a fight at 3 stacks with "Show stacking procs as they build up" off too. Its stacks are read from Pyroblast's cast time, which can change a moment after the buff; one early reading could switch that reading off until the fight ended.
- Quest windows: quests are marked with the game's own quest icons (new, in progress, ready, repeatable) instead of a "!" or "?" in text.

## 1.7.0

- New theme, **Bronze**: the calm one. Warm dark brown close to the game's own frames, one thin bronze line, panels you can see the world through and the game's own font; gold only for titles and what is selected. Its quest window book page is a dull parchment with every text colour made to read on it. Pick it in Look > Theme.
- The Codex window has an info panel on the right: hover a section or an option and it tells you what it changes. For the parts of the game Codex restyles it shows the "Game default" and "Codex" pictures, larger, one above the other.
- Fonts per kind of text: a **Fonts** tab on the Quests, Unit frames, Chat and Info bars pages. Each text (the tracker's header, quest names and objectives, quest window titles and text, unit frame names and bar texts, nameplate names and health, personal bars, chat lines and tabs, info bar texts) gets its own font, size, outline and shadow, with Reset. Anything left on "Own" stays as before; the info panel shows samples drawn with your choices.
- Quest windows, book page: the ornament's line no longer runs through the text, and the text has no drop shadow on the light paper (it looked blurry).
- Unit frames: with the bar gradient set to "Left to right", frames with the portrait on the right (target, focus) get it mirrored too, dark next to the portrait.
- Restyled Options window: the Game and AddOns tabs have their labels centred and show which one is selected.
- Proc glow, Your own procs: the Buff and Spell labels no longer run into each other, and the boxes no longer touch the Pick buttons.

## 1.6.1

- Bags: "Combine identical items" no longer stays off after you leave a vendor, bank, mailbox or auction house without its close being noticed: the game is asked whether that window is still open.
- Bags: the two Free boxes say which bags they count, "bags" or "reagent" under the number, with a tooltip.

## 1.6.0

- Proc art: **Top and bottom** as an Art side (also per ability): one proc's art above and below you, a second on the other edge, then left and right.
- Commerce, **Start**: a writ that is ready but not opened yet (your bags hold what it asks for) gets a Start button: in the window's Deliveries (one writ per click) and on its line in the Writ NPCs window. It opens the writ's quest as a right-click on it does; not in a fight, and not while a vendor, bank, mail, trade or auction house window is open (the writ would go there).
- Commerce: **more writ NPCs**: 133 of the 150 writs now know who takes them (20 more Artisan writs: Blasted Lands, Deadwind Pass, Winterspring, Silithus and more). The other 17 are still learned at your first turn-in.
- Commerce, **Writ NPCs window**: zones are grouped under their continents (Eastern Kingdoms, Kalimdor), each folding like a zone; Fold all folds the continents.
- Proc glow, new options: **your own procs** (a buff of yours lights a spell on your bars, with art and sound like the others; pick both from a window of your buffs, gear, bag consumables by type and spells by spellbook tab, no spell IDs needed; in a fight track the buff in the cooldown manager), a **faint glow** while you can't cast the spell yet (no rage or mana, or its cooldown), a **glow style and colour per ability**, **stacking procs building up** (Heating Up and the seal echoes: the inner arc at one stack, both arcs at two, the symbol when the stacks are full), **Move the art** (also while Edit Mode is open), **art only in combat**, **Play** in the preview panel (the proc's art, glow and sound for a few seconds) and the **time between sounds**.
- Professions: opening a reagent from the Reagents search in the auction panel puts the amount the recipe needs into the game's buy view (what you're missing for the crafts in the count box, or all of it when you have enough).
- Proc sounds: the fourteen proc sounds are new, real recordings (blades, shield, axe, fanfare, choir, whispers, fire, chimes, lightning, ...) instead of the synthesised ones.
- Professions: the Reagents button at the auction house searches every reagent of the recipe, also the ones you already have.
- Proc glow options: the per-ability lists (sound, art side, art) show only your class's procs and fold up under a header, and a row lights up under the pointer. The art and side lists have a preview beside them: the art of the proc you point at (or last picked for) on its side. With the art per ability, each ability can also get a colour of its own (the square after its art; right-click goes back to the Art colour). The glow style's preview shows one of your class's buttons. The Art colour has a Reset button (back to each proc's own colour), and "Show all arts" follows colour changes while it is open.

## 1.5.1

- Heating Up: the stack count now comes from Pyroblast's cast time (each stack takes 25 % off it), so a critical strike that gives two stacks at once is counted right, and Pyroblast lights at 3 stacks in combat even when Heating Up isn't tracked in the cooldown manager. `/codex procglow` shows the reading.

## 1.5.0

- Quest windows: a long gossip option goes on to a new line (up to three) instead of being cut off with "...".
- Gathering skill in tooltips: Heavy Thorium Vein shows that it needs 300 Mining.
- Proc art: a new **Art side** option shows the art on both sides of your character (as before), or only on one side: left, right, top or bottom. With one side, a second proc goes further out on that side, a third and fourth on the two sides next to it.
- Proc art: **Choose the side per ability** gives each proc a side of its own (both, left, right, top or bottom); the others keep following Art side.
- Proc sounds: fourteen new sounds, each made for a kind of proc: blades clash (Overpower), shield bash (Revenge), axe blow (Execute), victory horn, parry (Riposte, Counterattack), beast snap (Mongoose Bite), holy hammer (Hammer of Wrath), holy echo (the paladin's echoes), shadow whisper (Shadow Trance), arcane shimmer, nature chimes and lightning crackle (Clearcasting for mages, druids and shamans), arcane missiles (Missile Barrage) and fire catching (Heating Up). Pick **Each proc's own sound** and every proc plays the one made for it.
- Proc art: sixteen new art styles for any proc: flames, runes, feathers, crescent moons, lightning, vines, crystal shards, stars, and game themes: swords, daggers, arrows, claw marks, skulls, snowflakes, rays of light and arcane sigils. Pick one for every proc under **Art**, or turn on **Choose the art per ability** to give each proc its own; "Show all arts" shows them too.
- Proc art colour: styles and the arc now show in each proc's own colour (fire orange for Heating Up, purple for Shadow Trance, gold for Hammer of Wrath, ...). **Art colour** switches to the glow colour, or to any colour you pick in the game's colour picker (**Pick**). The drawn pieces keep their own colours.
- Proc art: the "game's art" look is gone. Whoever had it chosen gets the drawn art; procs without a drawn piece show their icon.
- Proc glow and art stay lit through the global cooldown after another spell (Heating Up's art used to blink out after every Fireball). A proc still goes dark while its spell is on its own cooldown or you lack the mana.

## 1.4.0

- Commerce Authority: the **Waylaid Crates** you still have to fill show in the window under Deliveries, with the cheapest way to fill each. At the auction house a click searches for everything that fills it; elsewhere it puts the cheapest fill on the Codex buy list.
- Commerce Authority: when a writ's item is cheaper to craft than to buy, a click at the auction house searches for its **materials** instead of the item, and the buy list holds the materials.
- Proc glow is also its own addon now, **Tylesser - Proc Glow**, for players who don't use Codex. While it is loaded, Codex leaves proc glow to it.
- The game's **cast bar** in Codex's look (with the unit frame restyle): a flat fill in your theme's accent (grey when the cast can't be interrupted, red when interrupted), the spell's name inside the bar and the **time left** on its right. Its place and size stay with Edit Mode.

## 1.3.0

- Unit frames: set the **width and height apart** in Edit Mode: Shift + mouse wheel over a frame's box for the width, Ctrl + wheel for the height (the plain wheel still sizes the whole frame). Shift + right-click puts all three back.
- Fixed: the **cooldown swipe** on restyled action buttons now covers the whole icon (it stopped short of the edges).
- Proc art: **several procs show together** instead of taking turns. Two go left and right, a third on top, a fourth below.
- Nameplates: set the **bar width and height** apart: in Edit Mode turn the mouse wheel over the new Nameplates box (Shift + wheel for the height), or pick them in the Nameplates options.
- Proc glow: **Heating Up** at 3 stacks lights Pyroblast, with its own Codex art.
- Proc glow: **Clearcasting** now shows only its art beside your character, no glow on the action buttons.
- Fixed: **Bind keys by hovering** now covers the whole button, also the frame the restyle draws round it.
- Fixed: the **bag window didn't open in a fight** when it hadn't been opened since logging in, or since your bags changed. It now gets ready when the fight starts.
- Unit frames: a new **Bar gradient** choice, top to bottom (as before) or left to right.

## 1.2.0

- New: **What's new** opens once after Codex is updated, with what changed since the version you had. Open it any time with `/codex whatsnew` or from General; switch it off there or in the window.
- Personal bars: **what the cast will spend**. While you cast, the end of the power bar darkens by the spell's cost, with a line where your power will be. On by default; not on the arc layout.
- New: **Hide empty slots** (Action bars > Buttons, off until you switch it on). Empty slots come back while you drag a spell, in Edit Mode and while binding keys.
- New: **Grey out what you can't use** (Action bars > Buttons, off until you switch it on): buttons out of range, short of mana or not usable turn grey, and the key text keeps its colour instead of turning red.
- New: **Interface scale** (General): the game's interface from 50 % to 115 %, below the game's own 64 % too, or pixel perfect for your screen.
- Loot rolls: Need, Greed and Pass keep their own colours on Codex's buttons.
- Rings: **click a slot to choose** what goes in it from a list (spells, items, mounts, toys, macros, raid markers, actions, windows and your other rings), with a search box. Dragging still works.
- Rings: **rings inside rings**. Put another ring in a slot; choosing it opens that ring where you let go. Works in combat.
- Unit frames: incoming heals show in the health bar's own colour, faded, instead of green.
- Fixed: the quest tracker tried to change a row's click area during a fight, which the game blocks.
- Two new themes, darker than Dusk: **Obsidian** (near-black with a warm gold accent) and **Onyx** (cool black with a soft teal). Pick one in Settings > Theme.
- Unit frames: mana and energy fill smoothly while they regenerate (as Personal bars do); with class-coloured health the name inside the bar is white so it can be read; a stronger gradient on the health bars.
- Rings: slices can now **open windows**: character, spellbook, talents, professions, Legacy, quest log, guild, group finder, collections, bags, world map and the game menu ("Open a window" in a slot's menu). They work in combat, like the game's own buttons.
- Unit frames: choose where the **auras** go for the target, focus and party frames: below (as before), above, right or left of the frame.
- Fixed: the highlight of **Bind keys by hovering** now covers the whole button, icon included.
- Nameplates: the target's glow is now optional (**Glow round the target's nameplate**); the accent line stays.
- Proc glow: **Missile Barrage** lights Arcane Missiles, with its own Codex art.
- Unit frames: **resize them in Edit Mode**. Turn the mouse wheel over a frame's box (5 % a notch, 50 to 200 %); Shift + right-click puts it back to 100 %. The party frames resize together.
- Unit frames: a new option, **Players by first name only (no surname)**.
- Experience and reputation bars in Codex's bar design: a gradient fill like the unit frames and Personal bars, rounded on the Dusk theme, and the rested marker as a thin line in the theme's colour.
- Fixed: Codex's drop-down menus (the pickers on the pages, the Info bar's slot menus, the minimap menu) didn't close on a click elsewhere the first time one was opened after a login or reload.
- Personal bars: a new layout, **arcs beside the character**. Health curves on the left, power on the right, filling from the bottom; the five-second rule and tick sparks follow the curve. Pick it under Layout; Side gap, height and width work as for the upright bars.
- Personal bars: a new Show choice, **When not full**. Each bar shows only while it isn't full: health while you're hurt, mana and energy while they're below their max, rage while you have some. Edit Mode still shows them all.
- Personal bars: with **Health bars in class colours** (Unit frames) on, the health bar takes your class colour.

## 1.1.1

- Fixed: quest pins on the continent map grouped quests of different zones into one pin that sat between them. Each quest now counts for the zone where it stands, so a pin's count is that zone's quests only.
- Dungeons on the map: added **Alcaz Prison** (Dustwallow Marsh, in the keep's basement on Alcaz Island) and **Blackmaw Hold** (Azshara, at the tunnel's entrance). Every WoW Forever dungeon now has its entrance on the map.

## 1.1.0

- New: **talents in "Where buffs show"**. Show a tracked buff only with your primary or your secondary talents (dual spec). Switching talents updates the row.
- New: **one upgrade score for each talent group** (Stat Delta). Switching talents brings back that group's preset and points; the first switch starts from a copy. The score line says which talents it is for.
- New: **a gear set for your talents** (Info bars, Gear set slot). Click the slot to pick a set for your primary and for your secondary talents; switching talents puts it on (out of combat).
- New Info bar slot: **Legacy points**. Your account's points, what this character has left to spend, and the next reward.
- Loot text: a line when you earn **Legacy points** (with its own switch).
- Party buttons: a member with a **camp buff** (Boosted Stamina from a First Aid Kit, Boosted Intellect, Boosted Attack Power...) already has the class buff it stands in for, as the two don't stack, so no button offers that buff.
- Zone levels on the world map use **WoW Forever's own level ranges** (as its Looking for Group tool shows them) instead of Classic's, and include Riverglades, Mount Hyjal and Zephras Isle.
- Dungeons on the map: added **Krol'dok Stronghold, The Drowned City and The Shaper's Terrace**; town services updated.
- Fixed: Future spells for **Skyborne** characters. Spells for some races only (such as the mage's city teleports and portals) were missing or wrong for them.

## 1.0.2

- New, optional: **warn me to remove a buff** that is on where its rules say no (tick it in the "Where buffs show" window). Its icon shows in red with "remove" under it, chat names it once, and a click on the icon removes it (out of combat). Off by default.

## 1.0.1

- Paladin blessings: the party buttons use Greater Blessings only in a raid. In a party (or alone) they cast the normal Blessing, which costs no Symbol of Kings.
- Fixed: a Lua error in a raid ("attempt to compare local 'same' (a secret boolean value)") while the party buttons read who cast a buff. When the game keeps the answer secret, the caster now counts as unknown.

## 1.0.0

Codex leaves beta: the first full release.

- New: **Bind keys by hovering** (Action bars > Buttons, or `/codex bind`). Point at an action button and press a key to bind it; Escape clears the button's keys. Done saves, Cancel puts your old keys back. Not in a fight.
- New: **Numbers on cooldowns** (Action bars > Buttons, off until you switch it on): the time left on every button and buff that is cooling down. Switching it off gives back the game setting you had.
- New: **Learn all at trainers** (Trade > Trainers): a Learn all button on the class trainer's window learns every spell you can learn now and afford, cheapest first. Professions are left to you.
- Info bars: two new things a slot can show. **Experience per hour**, with the time to your next level. **Gear set**: the set you wear; click it to put on another.
- Shopping lists: **From Auctionator** copies Auctionator's saved shopping lists into Codex (exact names stay exact). Lists you already have get only the terms they lack.
- Fixed: on the Rings page the help text ran into the Ring size row.

## 1.0.0-beta5

- Fixed: a Lua error ("calling 'IsShown' on bad self") when a quest window opened in style B or C with "Fade the game's interface" on.

## 1.0.0-beta4

- The Codex window's pages have tabs now: each feature (or a few related ones) on its own tab instead of one long page of folded sections. Your last tab on each page is remembered.
- Loot text: a third look, "Floating down".
- Quest windows: the three style pictures are little painted scenes now (an NPC in a meadow and the window in your theme) instead of flat boxes.
- New: **Loot text** (Bags and items > Loot text, off until you switch it on). Floating text for items (how many you now have, what they are worth), money, reputation, experience, honor, currencies and skill-ups, floating up or as a list beside the chat. Valuable and purple drops glow, a watch list announces the items you farm, the game's loot toasts can be hidden, and the info bar's gold tooltip shows this session's loot.
- Echo of <seal> in combat: the glow and art now wait for the third stack in a fight too (before, the game hid the count, so they showed from the first stack). Codex counts the stacks from the cooldown manager's Unsealed Wrath icon (keep it tracked there, as before) and tells the echoes apart by the seal you have on.
- Fixed: a Lua error at some writ hand-ins ("attempt to compare local 'name'"): when the game keeps the NPC's name hidden, that hand-in simply isn't used to learn where the customer stands.
- **Resurrect the dead.** When a party or raid member dies (and hasn't released), their buff buttons give way to one button with your class's resurrection spell (Resurrection, Redemption, Ancestral Spirit, Rebirth...): click it to raise them. It dims while someone else is already resurrecting them. Like every party button it appears out of combat. Untick **Resurrect the dead** under Buffs > Party buff buttons to turn it off.
- Codex art: the glow round the emblems no longer ends in a hard, square-looking edge (Hammer of Wrath's showed it most); every piece fades out softly towards its edges.

## 1.0.0-beta3

- The fold arrows (Codex window sections, the quest tracker's zones, Commerce Authority's zones) are smooth now instead of jagged.
- Fixed: a character could be listed twice (in the gold list, the bag window's characters and recipe knowledge) when the game gave no realm name for a session, or gave the name with the surname in one session and without it in another. The two records become one; nothing is lost. Character lists now show the full name with the surname. Auction prices stay with your realm in such a session too.
- Fixed: Copy chat showed an empty box: the text is there now (on WoW Forever a text box nested in a scroll area isn't drawn).
- Fixed: Codex quest tracker's quest item buttons couldn't be clicked (the quest's line took the click).
- Fixed: Codex quest tracker put another zone's quests under your zone after you opened the world map on that zone.

## 1.0.0-beta2

- Buffs: choose where and when the tracked buffs show: places (open world, cities and inns, dungeons, raids, battlegrounds and arenas), solo or in a party or raid group, and in or out of combat, for the whole row (Where the row shows) or for one buff (its Where button). For example: hidden in dungeons and raids, shown in a party out in the world.
- New module, **Codex quest tracker** (Quests page, on by default): Codex's own quest tracker in your theme. Your tracked quests sit under a heading per zone, the zone you are in first and the nearest quest first; click a zone to fold it, click a quest to open it, Shift-click to stop tracking, right-click for focus, the map, sharing and more. Quest items have their own button. It is as tall as the game's own tracker (or the height you pick); quests that don't fit scroll with the mouse wheel. Move it while Edit Mode is open. While the game's tracker has something besides quests (a dungeon scenario, a tracked recipe or achievement), it comes back for that time and Codex's steps aside. If another addon already replaces the game's tracker, Codex leaves it alone.
- Quest tracker order (Quests page, on by default): the quests of the zone you are in go to the top of the quest tracker, nearest first, and the others follow grouped by zone. Sorted again when you change zone or subzone, never during a fight.

## 1.0.0-beta1

First beta of Tylesser - Codex, the all-in-one interface for WoW Forever.

- Five themes (Runestone, Hearthwood, Classic, Slate, Dusk) for Codex's windows, and an optional restyle of the game's own interface in the same theme: action bars, unit frames, nameplates, raid frames, minimap, chat, tooltips, quest tracker, quest log, world map, menus, loot rolls, the damage meter and the game's windows.
- The Codex window: one page per part of the game, foldable sections with every option of a feature in one place, a search box for any option, profiles with export and import, and a first-run setup.
- Every Tylesser addon is built in: Buff Tracker, Profit Sort, Vendor Search, Stat Delta and Commerce Authority. If you still have one of them installed, Codex leaves that feature to it.
- New in Codex: its own auction house scans and shopping lists, a bag, bank and guild bank window with your other characters' items, quest windows in three styles with keyboard keys, ring menus in the style of the game's ping wheel, info bars, personal health and power bars, highlights on herbs, ore and quest objects, action bar visibility, moving game windows, junk selling and repairs, and a set of quality-of-life options (faster loot, quest and gathering info in tooltips, map reveal, dungeons and town services on the map, proc glows with Codex's own proc art, new spell ranks on your bars, future spells in the spellbook, the minimap's addon buttons in a list).
