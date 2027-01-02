# BetterEbon - notes for agents

World of Warcraft 3.3.5a addon (Interface 30300, Lua 5.1) for the Ebonhold server. The repository root
is the addon folder itself: `Interface/AddOns/BetterEbon`. It builds on the server's own UI addon
`ProjectEbonhold` and has no other dependency.

## Rules

- Everything in the addon, the changelog and the releases is written in English.
- What the addon aims for (the maintainer, 2026-12-31): a clean, simple structure. Every feature is made easier and simpler to use,
  and can still be configured to the bone: a default that fits most players, and the options for the rest.
- No lag. Nothing polls: work starts from a game event or a click. Use the helpers in `Core.lua`:
  `BE.On` for events, `BE.OnServer` for messages of the server to its own UI, `BE.Once` / `BE.After` for timers,
  `BE.Work` for anything long. There are four exceptions, each only while it is needed on screen: the arrow of `Portals.lua`,
  the strip of `InfoBar.lua` (once a second; the maintainer has asked for FPS and latency in it, 2026-12-27), the countdown
  of `RunTimer.lua` (once a second as long as a timer runs; asked for by the maintainer as well, 2026-12-31), and
  `GroupInside.lua` (every two seconds, only in a group, for its view and for the light on the party and raid frames, which the
  maintainer has asked for, 2027-01-01; for the frames it rests in a fight and once everybody is in. We know of no event for the zone
  of somebody else).
- The maintainer tests in game. Do not build or run local tests; say that a change is untested.
- Every window looks and works alike: build it from the parts of `UI.lua`. A window of the game or the server that we add
  something to gets our icon beside its cross (`UI.Dock`). A new page goes into `TOPICS` of `Panel.lua`, not into the menu.
- The BetterEbon window has one entry at the left side for each topic, in the groups Quests, Character, Account and
  BetterEbon. What belongs together is one topic with tabs, never two entries, and a page that gets too full is split into
  tabs as well (the maintainer, 2026-12-31).
- Controls of a page are placed with its grid (`page:Put`, `page:Break`, `page:Heading`, `page:Fill`, and `page:Below` for
  what comes below the cards), never with positions of their own. A new option is a card on the page "Options" that says
  what it does (`listOptions` in `Panel.lua`); if a new player should decide about it, `Setup.lua` shows the same card. A
  new mark or color gets an entry in `BE.COLORS` and a card on the page "Colors".
- Every button says what it does (the maintainer has asked for it, 2027-01-01). Its label names the action and what it is for
  ("Delete template", not "Delete"), and the same action has the same words everywhere. Its tooltip (`UI.Tip`) has the label as
  its title, what it is in white and "Click: ..." in green; if it asks before, that line says so. A label that changes takes its
  tooltip along. Whatever else can be clicked, like a row, a box or an entry of a menu, has the "Click: ..." line as well. A button
  that can do nothing right now is gray, and hides its "Click: ..." by itself.
- Whatever deletes a build, a template, a message, a list or a character of the player asks before.
- `/reload` is enough to load changed and new files.
- The rules of the server forbid bots, scripts and automation (project-ebonhold.com/rules). The maintainer has
  stated (2026-12-26) that Ebonhold allows the auto mode of the contract bar (`ContractRun.lua`): searching in the
  Dungeon Finder and leaving a wrong dungeon by itself. That covers nothing else. Whatever spends or destroys
  something of the player needs a click for each step and says before what it will do. At the auction house that is one
  click for each auction bought and for each item posted; only the price scan goes on by itself, because it spends
  nothing (2026-12-27). At a merchant one click sells every stack the player has marked before (`CleanUp.lua`). It
  destroys the marked ones all at once as well, but only after a window that lists every one of them and asks (2026-12-31).
  There are four other exceptions. The GMs found everything fine so far, in a first assessment that is not final (the
  maintainer, 2027-01-01). The tooltips (`RULES` in `AlwaysOn.lua`) and the readme say just that, and not that it is allowed.
  The first two are started by hand and do not survive a `/reload`, the others are off until the player turns them on:
  - The auto mode of "Match run" (`EchoMatch.lua`): the maintainer has decided on it (2026-12-29) because other addons
    have one, too. It spends no more Orbs and rerolls than the player has set, and stops when the
    player takes a step. If the player checks the box for it, it also takes the best card of a choice where nothing fits
    (2026-12-31). It goes on in a fight (the maintainer, 2027-01-01); a step the server does not answer there makes it rest
    until the fight is over. With another box it decides about souvenirs: it gives up those the build does not need, without
    a question (2027-01-01). A third box lets it choose the specialization, which it leaves to the player otherwise and
    whenever two are equal (the maintainer, 2027-01-01). For that it gives up the souvenir in front of them even if the
    build needs it, as the mark above the cards has it, but not a mandatory one. All three boxes are off at first. "Hide
    this session" keeps the cards off the screen while it runs, but never when it is the player's turn (the maintainer,
    2027-01-01). The GMs found these fine so far as well (the maintainer, 2027-01-01).
  - "Disenchant all" for loot cards (`LootCards.lua`): the maintainer wants it to take all and everything, upgrades and
    gear caches included (2026-12-31). It asks once before it starts and names both, shows a bar with "Stop" as long as it
    runs, and leaves a choice to the player if something in it can not be disenchanted.
  - "Always on" (`AlwaysOn.lua`): the maintainer wants the talents to follow their build while leveling (2026-12-31). It
    stays as the player has set it for each character, over a `/reload` and a logout. Only free points, on the pasted build;
    taking points back always needs a click and a question. The echoes had it as well, but the maintainer has taken that out
    again because it did not work well in combat (2026-12-31): matching them needs a start by hand, which the box of the
    Twink helper is as well.
  - "Auto banish" (`EchoDraws.lua` has the list, `EchoMatch.lua` does it): the maintainer wants the echoes that come up most
    and are not in the build banished by themselves (2026-12-31). It is a box of its own for each character, only works
    within that auto mode, and goes by the player's own numbers, those of all characters of the class together (2027-01-02), and
    imported ones.
- A code for `ShareBuild.lua` can be from a stranger. Whatever reads a part of it checks every value, says on the page what
  importing it will do, and changes nothing before the click. Macros in it are named before they are made.
- `Messages.lua` posts a message once for each click and never again by itself, neither in a channel nor in the group. No timer
  that repeats an ad.
- The server tells the client about every open Demonic Portal, but its own map hides those the character has not come
  across. The maintainer has decided (2026-12-27) that `Portals.lua` shows all of them. It never travels by itself.
- `ReferenceAddons/` holds other people's addons. Read them, never change, commit or ship them.
- `Recipes.lua` is generated from the client's data. Do not edit it by hand.
- Never commit personal data, local paths or files from `.claude/`.

## Files

| File | Content |
| --- | --- |
| `Core.lua` | version, saved settings and their defaults, the colors the player can change (`BE.COLORS`), short texts (`BE.Count`, `BE.Clock`, `BE.Cut`, `BE.Short`), events, messages of the server, timers, worker |
| `UI.lua` | widgets, pages, lists, windows, bars, small windows at the side (`UI.Aside`), menus and tooltips, and our icon in the windows of others. Its top says which part to use where, so that every window looks and works alike |
| `UpdateCheck.lua` | notice about new versions, and the hidden chat channel for it, which `Friends.lua` uses to find a player by "My name" |
| `QuestLog.lua` | reading and abandoning quests |
| `HeroBoard.lua` | AutoHeroBoard: what to accept and turn in next |
| `ContractRun.lua` | the Spirit Healer's contract: which dungeon it is for, whether the Dungeon Finder can bring it, and the bar that sets the difficulty, searches, enters and leaves again, by click or with its auto mode |
| `DungeonLimit.lua` | how many dungeons the account has had this hour and when the next one is free: the bar for it with the button that resets the dungeons, says who of the group is still in one (`ZONES`) and can tell the group, and the answer for the auto mode of `ContractRun.lua` and for `Messages.lua` |
| `Portals.lua` | open Demonic Portals: the bar with the arrow, travel to the waystone next to one, and the marks on the world map |
| `Stats.lua` | counts what every character earns, how long it takes and where: totals, days, hours, sessions, runs, and a log of dungeons, portals and contracts. The counters are listed at its top |
| `Charts.lua` | the charts of that page: lines or bars with a legend, small lines, and a map of squares |
| `StatsPage.lua` | the page with the statistics. Its views are listed at the end: overview, graph, share, week, comparison, portals, history, levels, records, auctions and raids |
| `MassAbandon.lua` | Mass Abandon page and the checkboxes in the quest log |
| `Recipes.lua` | generated: what crafted items are made of |
| `Bank.lua` | what lies in the personal bank, the Extended Bank and the Warband Bank, for `QuestSummary.lua`, `BankPull.lua` and `CraftList.lua`, and which bags and affixes the two of the server have, for `Characters.lua` |
| `Vendor.lua` | which materials merchants sell and for how much, and the list beside a merchant of what is missing and sold there; one click buys one item |
| `QuestSummary.lua` | materials for the quests and the wishlist, auction house search, the remembered prices with how many are for sale, and the list beside the auction house with its pages; what a click on a material does: bank, merchant or auction house. `breakDown` follows the craft chains, `split` finds the cheapest way that is possible: buying, crafting, or a part of each |
| `Auction.lua` | searches all auctions of an item, page after page through the game's own search, and scans prices. It only reads, runs only after a click, and looks for the answer every 0.1 s only as long as it runs |
| `AuctionBuy.lua` | the page "Buy" beside the auction house: buys up to an amount or a gold limit, one click for each auction |
| `AuctionSell.lua` | the page "Sell" beside it: fills the game's own form with stacks and prices, one click posts one item. Picked items come into the form one after the other, but none is posted without its own click |
| `AuctionLog.lua` | what every item was bought, posted and sold for (counted in the buckets of `Stats.lua`), and the course of its price from day to day; the view "Auctions" of `StatsPage.lua` shows both. It looks nothing up by itself |
| `PriceTip.lua` | the remembered price in the tooltip of every item. A row of ours whose tooltip says the price itself sets `row.priced` |
| `BankPull.lua` | the list beside the bank and the button below it that takes out what the list of `QuestSummary.lua` names; one click moves the stacks one after the other |
| `CraftList.lua` | the list beside the profession window: what the quests still want crafted, a wishlist, and a search for any recipe with its materials; one click crafts one recipe, or opens its profession. Also the button "Craft for quests" in the window |
| `Affixes.lua` | affixes still to be learned; uses the auction house part of `QuestSummary.lua` |
| `AffixWorth.lua` | how much each affix is worth to each class, specialization and role; our own estimate. `ON_TWO_HANDS` names those that belong on a two-handed weapon whatever their rating, like Devastation (the maintainer, 2027-01-01) |
| `AffixPlan.lua` | which worn piece should carry which learned affix, and engraving it. A wish can have a place the player has chosen (`BE.db.planPlace`), which outweighs every rating but never another wish |
| `AffixPaste.lua` | the window that reads a pasted list of affixes and makes it the wishlist of that plan: ranks, comments and misspelled names. `guess` only takes a name if a single affix comes closest, the rest is shown as not recognized |
| `AffixCopy.lua` | copies of the learned affixes to trade: how many items they require, and engraving them on spare gear, one click for each |
| `CleanUp.lua` | the topic "Clean Up Bags": three pages with the same list, for what to sell, what to destroy and what to break down (`buildPage`), the window that lists what will be destroyed and asks, and the button below the merchant's window that sells what is marked. `reasonOf` lists what is protected, the server's locked bag places and its Alt + click protection included; whatever else must not be lost by accident goes in there. Not to be mixed up with `AuctionSell.lua` |
| `BreakDown.lua` | milling, prospecting and disenchanting (the maintainer, 2027-01-01): what an item can be broken down by (`KINDS`; herbs and ore by the line of their tooltip), and the bar with the button that does it. The client lets no addon cast these, so it is a secure button, and each step takes a click, a key or a turn of the mouse wheel. The marks, the list and what is protected are those of `CleanUp.lua`. Keys are taken back one by one, never with `ClearOverrideBindings`: the server's UI would read all of its keys again |
| `SideWindow.lua` | the small window at the side of the screen, one for everything a player wants at hand (the maintainer, 2026-12-31): its tabs, as names or icons, and for which character it is open. It is as long as its open tab needs (`D.Fit`) or as the player has dragged it, for each tab (`D.Room`; the maintainer, 2027-01-01). The tabs add themselves with `BE.Side.Add`: `Twink.lua`, `Waystones.lua`, `RaidWays.lua`, `ShareBuild.lua` and `Messages.lua`. No second window like it |
| `Twink.lua` | the Twink helper, a tab of `SideWindow.lua`: a line and a button for each part of a character that levels. The parts add themselves with `BE.Twink.Add` and say how far they are and what a click does: `TalentBuild.lua`, `EchoMatch.lua`, `EchoDraws.lua`, `AffixPlan.lua` and `ActionBars.lua`. One click is one step, with the same questions as on the pages; it does nothing by itself, only its boxes turn on what the parts have for that. |
| `Waystones.lua` | the ten waystones of the server's Toolbelt with a note for each, as a page and as a tab of `SideWindow.lua`, with the raids beside them (`RaidWays.lua`), and their part of `ShareBuild.lua`. Sets a place only on import, through the server's own `SetWaystone` |
| `AlwaysOn.lua` | the switch "Always on": keeps for each character whether it is on. What it turns on adds itself with `BE.Always.Add` and does the work: `TalentBuild.lua`, not the echoes |
| `ShareBuild.lua` | the page "Export / Import": one code for the setup of a character (Base64, made shorter by `pack`), or a template with a name for the account, and `X.BuildImport` for the tab "Import", which `Setup.lua` shows as well. Its parts add themselves with `BE.Share.Add` and write, check and take over their own piece: `EchoBuild.lua`, `EchoDraws.lua`, `TalentBuild.lua`, `AffixPlan.lua`, `Waystones.lua` and `ActionBars.lua`. `X.From` reads the parts of another character of the account without a code. `X.BuildManage` is the tab "Templates", where whatever can be done with a saved one is (the maintainer, 2027-01-01): load, update, rename, copy the code, delete. The tab "Setups" of `SideWindow.lua` only loads. Which talents (the saved build, or what is learned) and which bars go in, the player chooses with `NewSource` of `TalentBuild.lua` and `ActionBars.lua`, for an export and for an update alike (the maintainer, 2027-01-01). `listSources` proposes the newest template of the class to a new character. A part that only waits for the server (`soon`) follows the click (`takeLater`). An update says what gets lost, for a part that can tell (`gone`), and a part with templates of its own hears of every save (`kept`). Exporting is on the page alone, no other page or window has a button for it (the maintainer, 2026-12-31) |
| `ActionBars.lua` | templates of the action bars: saving them, putting one on the bars after a question, "Undo", which bars are shown (`HIDEABLE`, set in the interface options of the game and in the server's UI), and `B.Load`, which brings the bars up to date with one click. A template has versions (the maintainer, 2027-01-02): an update of a setup adds one to the template it is linked with (`keepSetup`, `setup.bars`) and never makes another template, every character gets the newest, and one that wants an older one keeps it (`BE.db.bars.pins`, `wanted`). `current` says which template it is about: an imported one comes first until the question about it is answered (`BE.db.bars.next`). `B.Choose` is the menu that puts any template on the bars, always within reach in the Twink helper (the maintainer, 2027-01-01). `follow` puts new spells on their buttons and takes them off any other (the maintainer, 2027-01-01): only what was learned just now, never what the player has put there. `remember` keeps the bars of each character for the others (`templateOf`), and `barsNow` counts what still waits for its spell as being there, so that a twink does not spoil a template |
| `TalentBuild.lua` | reads a link of the website's talent calculator and learns the talents by it: all free points with one click, or new ones by itself, and points of other talents taken back through the plan of the server's talent window. One build for each specialization of each character. Loading a setup learns the free points with that click (`loaded`), also without "Always on" |
| `EchoBuild.lua` | compares the current run with a pasted echo build, and lists the tomes it still needs; uses the auction house part of `QuestSummary.lua`. Keeps what the player has changed in that build and which echoes are mandatory (`E.IsMust`), and counts it in for all the others. A build belongs to a class or to one character, see `owner()` |
| `EchoChange.lua` | the list to change the build with, on the same page: one echo more or less for each click |
| `EchoMatch.lua` | brings the run closer to the build, one click for each step: buttons above the cards of an echo choice, and a window that forgets echoes with Orbs. Its bar has an auto mode that does these steps by itself, up to a limit, also in a fight, and can put the cards away meanwhile (`conceal`). Banishes for "Auto banish" |
| `EchoMarks.lua` | marks in the server's Echoes window: which echoes of the run fit the build and which can go |
| `LootCards.lua` | "Disenchant all" for the server's loot card choices: presses the "Disenchant" button of that window for every choice, with a bar to stop it, and is an entry in both menus of the "Card Loot Setting". Sets that to "Always choose" while it runs and back afterwards |
| `EchoDraws.lua` | counts how often each echo was offered, in this run and in all, and for all characters of a class together (`together`; the maintainer, 2027-01-02), for the page "Echo Draws" and the tooltip of the server's "Banish" button. Has the list of "Auto banish", but never banishes anything itself |
| `Friends.lua` | friends list for all characters: who is in it, who is online, requests, finding somebody by "My name", and the hidden messages between linked friends |
| `FriendsPage.lua` | the page of the friends list, its menu and its questions, and the list beside the friends window of the game |
| `Characters.lua` | remembers what every character has: level, gear, gold, run, offerings of the week, bags and banks, and finds an item over all of them, also for `QuestSummary.lua` and `CraftList.lua`. Works out what of it could be sold, with the prices of `QuestSummary.lua` |
| `Raids.lua` | which raid bosses each character can still loot this week, from the messages of the server, and which raids are open on the realm. `InfoBar.lua`, `CharactersPage.lua` and the view "Raids" of `StatsPage.lua` show it |
| `GroupInside.lua` | who of the group is in the raid or dungeon already (the maintainer asked for it, 2027-01-01): the view below the raids in `SideWindow.lua`, and "Announce missing". Each row has "Paid" and a note, kept in the list of players of `Messages.lua` (the maintainer, 2027-01-01); rows keep their place while the mouse is on them. The party and raid frames glow for whoever is in as well (`shine`; the maintainer, 2027-01-01), with a light of our own on each frame, and nothing of the frames themselves is changed. `watch` looks for both. Goes by the zones of the members (`ZONES` here for raids, those of `DungeonLimit.lua` for dungeons). `I.Say` is the only place that writes for it and for "Announce" |
| `RaidWays.lua` | the tab "Raids" of the waystones, on the page and in `SideWindow.lua`: the way to each raid (`STONES`), which raids are highlighted in which chats, in party and raid only from the leader unless the player wants all, the words they go by (`WORDS`), and the message filter that colors them. `hear` understands the leader of the group (the maintainer, 2027-01-01): several raids in one message are an order, which the list keeps (`route`), unless an "or" stands between two of them or it explains them with "="; "Announce" makes its raid the next one of it. "Announce next raid with dangers" (the maintainer, 2027-01-02) goes by that order (`upcoming`) and adds what is dangerous there (`DANGERS`, or the text of the player). And a short yes (`YES`) to a question of somebody else counts as naming its raid. It only changes how a message looks, and travels only on a click. "Announce" writes one message for one click, with the text of the player |
| `Messages.lua` | the topic "Messages & Notes" and the tab "Messages" of `SideWindow.lua`: messages for a channel or the group, the ones everybody begins with (`DEFAULTS`), their variables in curly brackets with a type each (`KINDS`; "runs left" asks `DungeonLimit.lua`), the small window that asks for their values, and the list of players with a note and paid or not |
| `PaidMark.lua` | "Paid" above the head of whoever is marked as paid in the list of `Messages.lua` (the maintainer, 2027-01-01). It hangs on the nameplates of the server's UI (`DragonUI.Nameplates`) and looks whenever that writes a name on one, so nothing polls |
| `RunTimer.lua` | the countdown a message of `Messages.lua` starts with a variable of the type "timer": a bar, and a sound at the end, for the player alone |
| `RaidPay.lua` | the Soul Shards a raid pays for its clear (`BASE`, or what the server has said inside), and how many clears and weeks a rank of the skill tree takes. It is a part of the page of `NodeRanks.lua` |
| `CharactersPage.lua` | the page that shows it, with a search for items, the list of valuables, a note for each character and whether linked friends see it |
| `InfoBar.lua` | the strip at the edge of the screen with FPS, latency, Soul Ashes, quests and more. `ITEMS` lists its values, each gets a card on the page "Info Bar" by itself. It moves the upper or lower edge of `UIParent`, so that everything makes room: a position read from the screen needs `UIParent:GetBottom()` taken off before it is set against `UIParent` |
| `QuickButtons.lua` | the icons at the left end of that strip, one click for one action. `ACTIONS` lists them, each gets a card on the page "Quick Buttons" by itself. No secure buttons: they would lock the strip in combat |
| `SkillTree.lua` | skill tree search, the rings around nodes (`RINGS`), and the lines in the tooltips of the tree |
| `NodeRanks.lua` | what a node of the skill tree brings at any rank and what it costs, or how many raids pay for it (`RaidPay.lua`): a page, and lines for those tooltips. Mirrors the formulas of the server's own tooltip |
| `BoardDock.lua` | pages inside the Hero's Call Board |
| `Setup.lua` | one window with two routes (`ROUTES`): the first start on an account (presets, bars, lists, the name for friends), and a new character (takes over builds, and what goes on by itself). The button that goes on imports what is chosen there and was not imported yet, and says so. It uses the cards of `BE.Options` and has no settings of its own |
| `Panel.lua` | `/be` window with its topics and their pages (`TOPICS`), the options (`BE.Options`), minimap button and menu, slash commands, our icon in windows that have a page here |
| `Dev.lua` | `/bedev`, only in a build with a suffix like `-dev`: pictures for the readme of every page, of the side window, of the skill tree and other windows and bars we add something to (`SCENES`), and with `/bedev watch` of those only the player can open, like a merchant (`WATCHED`; it looks twice a second for them, only while it runs). Everything else is black, and names and notes are replaced on the screen (`known`). It never buys, sells, rolls or travels, and puts settings back. For an echo choice it shows labels of our choosing (`pose`). A new page goes into its `PAGES`, a new window into `SCENES` and `WINDOWS` or `WATCHED`, and a new place where names are saved into `known` |

A new Lua file has to be added to `BetterEbon.toc` as well.

## Changelog

`CHANGELOG.md`, in English, newest version first. Every change a player notices gets a line under
`Added`, `Changed` or `Fixed`, written for players and not for developers.

## Readme

`README.md`, in English, tells players what the addon can do. Keep it up to date: a new, changed or removed
feature, setting or slash command changes the readme in the same commit. It describes the current state;
what is new in a version belongs in the changelog.

It is made to be skimmed (the maintainer, 2026-12-31). At the top stand, in this order: "Quick info", "Quickstart", "Could this
count as automation?" with the other addons that do the same as a comparison (it is meant to take away worries, but never says that
anything is allowed), and how the friends list works with what happens to the data. After that "I want to ..." leads to a feature,
"Where is what" says where everything is, and each feature has a short part that is always visible and the rest under "All
details". So a new feature needs

- a row in "I want to ...", and one in the tables of "Where is what" that it shows up in
- its own section under "Features": how to open it, two or three sentences, and the details folded
- a row in "What goes on by itself" if it does anything without a click, and in "What leaves your computer" if it sends anything
- a row in "Could this count as automation?" if it does several steps without a click for each. The GMs found
  everything fine so far, in a first assessment that is not final (the maintainer, 2027-01-01). A new function is not covered
  by that. Once there is a final answer, that section and the tooltips have to say it
- a second look at "Your data never leaves the Ebonhold server" if it sends anything: that has to stay true
- its slash command under "Commands"

Every picture is made from screenshots of the game, never drawn (the maintainer, 2026-12-31). `docs/where-is-what.png` shows all
topics of the window, and its numbers are those of the table below it: a new topic or place needs a new one. Pictures go into `docs`,
cut out, and only after somebody has looked at each of them for names of players, notes and chat. Few pictures are better than many (the maintainer, 2026-12-31): one at the top, and one for a feature that
needs to be seen. `docs` is not a part of the zip.

## Versions

The version is in two places that must match: `BE.version` in `Core.lua` and `## Version` in
`BetterEbon.toc`. The addon tells other players about a higher version, so a build that is not
released yet carries a suffix, e.g. `1.8.0-dev`; such a build stays silent. The suffix goes away in the
release commit.

## After a change

Finish every change by asking the maintainer whether to push it and build a release. Ask once, at the
end of the answer, and name the version it would become. Until the answer is yes, nothing is
committed, pushed or published. A yes to "push and build" covers all steps below.

## Release

Publish only after that yes. The zip is built from the committed files and contains
one folder, `BetterEbon`. In Git Bash, from the repository root:

1. Set the version in both places, date its section in `CHANGELOG.md`, check `README.md` against the
   changes, commit and push.
2. Build the zip and the notes:

   ```bash
   V=$(sed -n 's/^## Version: *//p' BetterEbon.toc | tr -d '\r')
   grep -q "BE.version = \"$V\"" Core.lua || echo "versions differ"
   mkdir -p release
   git archive --format=zip --prefix=BetterEbon/ -o "release/BetterEbon-$V.zip" HEAD BetterEbon.toc '*.lua' Textures
   awk -v v="$V" '/^## /{on = ($2 == v); next} on' CHANGELOG.md > "release/notes-$V.md"
   ```

3. Look into the zip (`unzip -l`): the `.toc`, every file it names and `Textures`, nothing else.
4. Publish it. The tag is `v` plus the version:

   ```bash
   gh release create "v$V" "release/BetterEbon-$V.zip" --title "BetterEbon $V" --notes-file "release/notes-$V.md" --target "$(git rev-parse HEAD)"
   ```
