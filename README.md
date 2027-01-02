<div align="center">

# BetterEbon

**One addon for the World of Warcraft 3.3.5a server Ebonhold.**<br>
It gets what your quests need, keeps your builds in line, and knows what all your characters have.

[![Latest version](https://img.shields.io/github/v/release/b0ykoe/BetterEbon?label=version&color=b048f8)](https://github.com/b0ykoe/BetterEbon/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/b0ykoe/BetterEbon/total?color=b048f8)](https://github.com/b0ykoe/BetterEbon/releases)
![Client 3.3.5a](https://img.shields.io/badge/client-3.3.5a-2a2145)
![No other addon needed](https://img.shields.io/badge/needs-nothing_else-2a2145)

**[Download](https://github.com/b0ykoe/BetterEbon/releases/latest)** ·
[Quickstart](#quickstart) ·
[Automation](#could-this-count-as-automation) ·
[Other addons](#other-addons-that-do-the-same) ·
[Friends and your data](#how-the-friends-list-works) ·
[I want to ...](#i-want-to-) ·
[Where is what](#where-is-what) ·
[Features](#features) ·
[Commands](#commands) ·
[Changelog](CHANGELOG.md)

![The BetterEbon window with the Affix Plan, the side window with the Twink Helper, and the info bar at the top](docs/title.png)

</div>

## Quick info

BetterEbon builds on the server's own windows and adds what is missing there: lists beside the auction house, the bank and
your profession, small bars for dungeons and portals, and one window with everything else.

> **What it aims for: clean and simple.** I try to make every feature easier and simpler to use, and you can still configure it to
> the bone.

| For | What it does |
| --- | --- |
| 📜 **Quests** | accepts and turns in contracts, and lists every material you still need and the cheapest way to get it |
| ⚔️ **Dungeons and raids** | gets you into the dungeon of your contract, counts the dungeons of the hour, points to Demonic Portals |
| 💰 **Gold and bags** | prices in every tooltip, help with buying and selling at the auction house, one click to clean up your bags, one button to mill, prospect and disenchant |
| 🧙 **Your build** | compares talents, echoes, affixes and action bars with the build you want, and brings them there |
| 👥 **Your account** | what all your characters have, what you earn in an hour, and one friends list for all of them |
| ⚙️ **Good to know** | needs no other addon, and does longer work in small steps, so it does not cost you frames |

It buys, posts, sells and destroys nothing unless you click for it.

## Quickstart

1. **Download** `BetterEbon-x.y.z.zip` from the [latest release](https://github.com/b0ykoe/BetterEbon/releases/latest).
2. **Extract** it into `Interface\AddOns` of your Ebonhold folder. The result is
   `Interface\AddOns\BetterEbon\BetterEbon.toc`.
3. **Start the game.** A short setup asks what you want to see. Close it if you like, then everything stays as it is;
   `/be setup` opens it again.
4. **Type `/be`** or click the button at the minimap. Everything is in that window, sorted by topic.

<details>
<summary><b>Five things that are worth a minute</b></summary>

| Do this once | What you get from it |
| --- | --- |
| Log in with each of your characters and open its bank | [Characters](#characters) knows what everybody has, and your quests find it there |
| "Scan prices" at the auction house | prices in tooltips, the cheapest way for your quests, and what your bags are worth |
| Turn on [AutoHeroBoard](#autoheroboard) with `/be toggle` | contracts come and go by themselves, see [below](#could-this-count-as-automation) |
| Paste your [talents](#talents) and your [echo build](#echo-build) | the Twink helper and the marks in the Echoes window know what you want |
| Try the [info bar](#info-bar) with `/be bar` | Soul Ashes, dungeons, raids and quick buttons at the edge of the screen |

</details>

<details>
<summary><b>Updating, Git and other addons</b></summary>

Overwrite the folder, your settings are kept. With Git, clone the repository into `Interface\AddOns` and update with
`git pull`:

```
git clone https://github.com/b0ykoe/BetterEbon.git
```

BetterEbon needs nothing but the Ebonhold client. Do not run it together with EbonAPI's AutoCallboard: both would accept
contracts.

</details>

## Could this count as automation?

> [!WARNING]
> BetterEbon is not an official addon of Ebonhold, and the [rules of the server](https://project-ebonhold.com/rules) forbid bots,
> scripts and automation. Some functions do several steps without a click for each, so they could count as that. **I have talked to
> the GMs, and their first assessment was that everything is fine so far (January 1, 2027). That is not a final answer:** it can
> still change, so use them at your own risk, or leave them off.

None of them runs before you turn it on or start it, and BetterEbon works without them: you do the same steps by hand then.

| Function | What it does by itself | Why it could count as automation |
| --- | --- | --- |
| [AutoHeroBoard](#autoheroboard) | accepts and turns in contracts | does that without a click for each contract, as long as it is on |
| "Auto" of the [contract bar](#contract-bar) | searches in the Dungeon Finder and leaves a wrong dungeon | repeats that until the right one comes; only "Enter" is yours |
| "Auto" of [Match run](#echo-build) | takes echo cards, redraws them and forgets echoes, also in a fight. With a box for each, it also gives up souvenirs and chooses the specialization, and it can hide the cards meanwhile | decides for you and spends Orbs and rerolls, as many as you allow |
| [Auto banish](#echo-draws) | banishes echoes that come up often and are not in your build | uses up banishes without a click, while "Auto" of Match run is on |
| ["Disenchant all"](#loot-cards) | disenchants the loot cards of every choice that waits | one click and one question for any number of choices |
| [Always on](#always-on) | puts new talent points into your build | spends them without a click, also after a logout |

Three more are smaller. "Scan prices" at the [auction house](#auction-house) does many searches after one click, but only reads.
[Clean Up Bags](#clean-up-bags) sells or destroys everything you have marked with one click, and asks before it destroys. Your
[action bars](#action-bars) get a spell of their template once you learn it, and a new one that is not in it comes off again.

[Break Down](#break-down) is none of them: every herb, ore or item you mill, prospect or disenchant takes a click, a key or a turn of
the mouse wheel from you.

By itself, BetterEbon never moves or fights for you, buys something, or posts an auction or an ad. How each of these functions starts
and ends is listed under [What goes on by itself](#what-goes-on-by-itself).

### Other addons that do the same

To put that into proportion: BetterEbon is not the only addon with such functions. The `addon` channel of the Ebonhold Discord has
several that do the same, or a part of it:

| Addon | What it does | The same in BetterEbon |
| --- | --- | --- |
| **EbonAPI** | a set of addons. If you turn it on or start it, it takes and claims contracts, teleports you to them, rerolls until an echo you want is dealt, and puts new nodes into your skill tree | [AutoHeroBoard](#autoheroboard) and [Match run](#echo-build). BetterEbon never travels by itself, and it leaves the skill tree to you |
| **EchoPicker** | helps with the echoes of your run | [Match run](#echo-build) |
| **Material Grabber** | select a recipe and click "Grab materials": it counts what is in your bags, pulls what is missing from your Personal, Extended and Warband Bank, and tells you what you still need | "Pull from bank" of the [Quest Summary](#quest-summary), and the [Craft list](#craft-list) |

So functions like these are common on Ebonhold. That alone does not make them allowed: only the Ebonhold team can say that, and that is
why I have asked them. Their answer so far is at the top of this section.

**What BetterEbon does differently** is how it is built. It aims for a clean, simple structure, and I try to make every feature as easy
and simple to use as I can, while you can still configure it to the bone:

- **Simple:** one window with one entry for each topic, the same look everywhere, a short setup at the start, and every option says
  what it does.
- **Configurable:** the rules for contracts, what counts as mandatory in your echo build, every value of the info bar, every color,
  every list and every bar. You do not have to touch any of it.

Take what suits you best. Only do not let two addons do the same job at the same time: with EbonAPI's AutoCallboard, for example, both
would accept contracts.

## How the friends list works

The game has a friends list for each character. BetterEbon has one for all of yours, and can link it with that of a friend:

1. **You add somebody:** by the name of a character, from your target, from the game's own list, or by what they call themselves.
2. **BetterEbon asks theirs** with a hidden message. Your friend sees a window with "Accept" and "Decline". If you have each other
   in the list already, there is no question.
3. **You are linked:** both of you see who is online, on which character, with level, class and zone. New characters are there by
   themselves, and you can keep any of them to yourself.
4. **You end it** whenever you like: "End the link" stops the exchange, "Remove" takes you off each other's list.

Friends without BetterEbon can be in the list as well. Then you only see whether they are online.

### Your data never leaves the Ebonhold server

- **I run no server for it.** No website, no database, no statistics for me. All that BetterEbon sends are chat messages of the
  game, most of them hidden: they go through the Ebonhold server to other players there, and nowhere else.
- **Linked friends get** your "My name", the names, classes and levels of your characters, and your zone. Their BetterEbon keeps your
  characters in its settings, as yours does with theirs.
- **Other players with BetterEbon get** the number of your version. Whoever types exactly your "My name" also learns which character
  you play right now; you can turn that off.
- **Your computer keeps the rest:** gold, bags, prices, statistics, notes and nicknames are in the settings file of the addon and are
  not sent. The name of your account is not even read.
- **Only you can take something out:** with a code from [Export / Import](#export--import) that you give to somebody. The one link to
  the web is the button "Open the download page" for a new version, which opens your browser.

Everything that is sent, to whom, and how to turn it off: [What leaves your computer](#what-leaves-your-computer). Every detail of the
list: [Friends](#friends).

## I want to ...

| I want to ... | Go to | Open it with |
| --- | --- | --- |
| **Quests** | | |
| get everything my quests need | [Quest Summary](#quest-summary) | `/be mats` |
| have contracts accepted and turned in for me | [AutoHeroBoard](#autoheroboard) | `/be settings` |
| craft what my quests ask for | [Craft list](#craft-list) | your profession |
| get rid of a whole pile of quests | [Mass Abandon](#mass-abandon) | `/be abandon` |
| **Dungeons and raids** | | |
| get into the dungeon of my Spirit Healer's contract | [Contract bar](#contract-bar) | comes up by itself |
| know how many dungeons I have left this hour | [Dungeon limit](#dungeon-limit) | comes up by itself |
| find the nearest Demonic Portal | [Demonic Portals](#demonic-portals) | `/be portals` |
| travel to a raid with one click | [Waystones and raids](#waystones-and-raids) | `/be waystones` |
| announce a raid, and see who of my group is in it already | [Waystones and raids](#waystones-and-raids) | `/be side`, tab "Raids" |
| see which bosses I can still loot | [Characters](#characters) | `/be chars` |
| disenchant all my loot cards | [Loot cards](#loot-cards) | "Disenchant all" beside "Pass" |
| **Gold and bags** | | |
| buy cheaply and sell well | [Auction house](#auction-house) | the auction house |
| empty my bags | [Clean Up Bags](#clean-up-bags) | `/be clean` |
| mill herbs, prospect ore or disenchant gear | [Break Down](#break-down) | `/be breakdown` |
| know what an item is worth | [Prices in tooltips](#auction-house) | point at it |
| find an item on one of my characters | [Characters](#characters) | `/be chars` |
| **My character** | | |
| start a new character with my builds | [Twink Helper](#twink-helper) | `/be new` |
| learn my talents by a link | [Talents](#talents) | `/be talents` |
| bring my run in line with an echo build | [Echo Build](#echo-build) | `/be echoes` |
| know which echo is worth a banish | [Echo Draws](#echo-draws) | `/be draws` |
| learn the affixes I miss, and put them on the right piece | [Affixes](#affixes) | `/be affixes`, `/be plan` |
| have the same action bars on another character | [Action Bars](#action-bars) | `/be bars` |
| go back to older action bars on one character | [Action Bars](#action-bars), "Version" | `/be bars` |
| give somebody my whole setup | [Export / Import](#export--import) | `/be share` |
| rename, update or delete a setup I have saved | [Export / Import](#export--import), tab "Templates" | `/be templates` |
| see what a node of the skill tree brings and costs | [Skill tree and Node Ranks](#skill-tree-and-node-ranks) | `/be ranks` |
| **Everything else** | | |
| know what I earn in an hour | [Statistics](#statistics) | `/be stats` |
| have one friends list on all characters | [Friends](#friends) | `/be friends` |
| post an ad for my run, and note who has paid | [Messages & Notes](#messages--notes) | `/be messages` |
| have Soul Ashes, quests and FPS in view | [Info bar](#info-bar) | `/be bar` |

## Where is what

![The info bar, the menu of the minimap button, the portal bar, the side window, the BetterEbon window and the craft list beside a profession, with numbers](docs/where-is-what.png)

<div align="center"><sub>Put together from screenshots: nobody has all of it open at once. The numbers are those of the table.</sub></div>

### On the screen

| | What | When it is there | Turn it on or off |
| --- | --- | --- | --- |
| **1** | [Info bar](#info-bar), with quick buttons at its left end | off at first | `/be bar` |
| **2** | Minimap button: a click opens the window, a right click the small menu in the picture, a shift click turns AutoHeroBoard on or off | always | Options |
| **3** | [Portal bar](#demonic-portals) | outdoors while a portal is open, off at first | `/be portals` |
| | [Dungeon limit](#dungeon-limit), a bar like it | at level 80, once you have done a dungeon this hour | `/be dungeons` |
| | [Contract bar](#contract-bar), a bar like it | with a Spirit Healer's contract for a dungeon | `/be contract` |
| **4** | [Side window](#side-window) with five tabs | by itself below level 80 | `/be side` |
| **5** | The BetterEbon window, see below | when you open it | `/be` |
| **6** | Our icon and our lists in [other windows](#in-other-windows) | with that window | Options, or our icon |
| | [Prices](#auction-house) in the tooltip of every item | once you have searched or scanned it | Options |

Bars and windows can be dragged where you like. Three more bars are only there while something runs: "Match run" for your
[echoes](#echo-build), "Disenchant all" for your [loot cards](#loot-cards), and a [timer](#messages--notes). The bar of
[Break Down](#break-down) is there from "Show the bar" until you close it.

### In the BetterEbon window

`/be` or a click on the minimap button. The topics are at the left side, and some have tabs.

| Topic | Tabs | What it is for |
| --- | --- | --- |
| **Quests** | | |
| [Quest Summary](#quest-summary) | | what your quests still need, and where to get it |
| [AutoHeroBoard](#autoheroboard) | Rules, Custom List | contracts, accepted and turned in for you |
| [Mass Abandon](#mass-abandon) | | many quests gone at once |
| **Character** | | |
| [Twink Helper](#twink-helper) | | everything for a character that levels |
| [Talents](#talents) | | talents by a link of the talent calculator |
| Echoes | [Echo Build](#echo-build), [Echo Draws](#echo-draws) | your run against a build, and what to banish |
| [Affixes](#affixes) | To Learn, Affix Plan, Copy Affixes | which to learn, where to put them, copies to trade |
| [Action Bars](#action-bars) | | templates for your bars |
| [Clean Up Bags](#clean-up-bags) | Sell, Destroy, [Break Down](#break-down) | what you do not need, sold, destroyed, or milled, prospected and disenchanted |
| [Waystones](#waystones-and-raids) | Toolbelt, Raids | travelling, with your notes |
| **Account** | | |
| [Characters](#characters) | | gear, gold, raids, bags and banks of all characters |
| [Statistics](#statistics) | | what you earn, and what is worth your time |
| [Friends](#friends) | | one list for all characters |
| [Node Ranks](#skill-tree-and-node-ranks) | | what any rank brings and costs |
| [Messages & Notes](#messages--notes) | Messages, Player Notes | ads and calls with one click, and who has paid |
| **BetterEbon** | | |
| [Options](#options-and-colors) | General, Windows, Colors | everything to turn on and off |
| [Info Bar](#info-bar) | Values, Quick Buttons | what the bar shows |
| [Export / Import](#export--import) | Export, Import, Templates | your setup as a code or a template, and the list of your templates |

### In other windows

| When you open ... | you find ... |
| --- | --- |
| the auction house | a list with the pages [Quests, Affixes, Echoes, Buy and Sell](#auction-house) |
| a merchant | the [shopping list](#shopping-list), and the button ["Sell marked"](#clean-up-bags) |
| your bank | the [bank list](#quest-summary), and the button "Pull from bank" |
| a profession | the [craft list](#craft-list), and the button "Craft for quests" |
| the quest log | boxes and buttons to [abandon many quests](#mass-abandon) |
| the Hero's Call Board | the pages of [AutoHeroBoard](#autoheroboard), Mass Abandon and the Quest Summary, and boxes in its list |
| the Spirit Healer's contracts | whether the Dungeon Finder can [bring you there](#contract-bar) |
| the world map | every open [Demonic Portal](#demonic-portals) of the continent |
| the skill tree | a better [search, rings and tooltips](#skill-tree-and-node-ranks) |
| the Echoes window | marks for what [fits your build](#echo-build) |
| a choice of echoes | a button above each card, and ["Match run"](#echo-build) |
| your loot cards | ["Disenchant all"](#loot-cards) beside "Pass" |
| the friends window | your [friends of all characters](#friends) |
| the talents, or an Enchanted Anvil | our icon, which opens [Talents](#talents) or the [Affix Plan](#affixes) |

### Good to know everywhere

- **Our icon** beside the cross of a window shows or hides our list there, or opens the page that belongs to it.
- **Point at anything** to read what it does. What a click does is written in green.
- **A gray button** has nothing to do right now. Point at it to read what it is for.
- **The gear** at the top of our windows, lists and bars leads to the options, or to the page that belongs there.
- **A cross** closes a window, or turns a list or a bar off. Its tooltip says how to bring it back.

## Features

Each one in short. Click "All details" to read everything about it.

**Quests:** [Quest Summary](#quest-summary) · [Craft list](#craft-list) · [Shopping list](#shopping-list) ·
[AutoHeroBoard](#autoheroboard) · [Mass Abandon](#mass-abandon)<br>
**Dungeons and raids:** [Contract bar](#contract-bar) · [Dungeon limit](#dungeon-limit) · [Demonic Portals](#demonic-portals) ·
[Waystones and raids](#waystones-and-raids) · [Loot cards](#loot-cards)<br>
**Gold and bags:** [Auction house](#auction-house) · [Clean Up Bags](#clean-up-bags) · [Break Down](#break-down)<br>
**Your character:** [Side window](#side-window) · [Twink Helper](#twink-helper) · [Talents](#talents) ·
[Echo Build](#echo-build) · [Echo Draws](#echo-draws) · [Affixes](#affixes) · [Action Bars](#action-bars) ·
[Export / Import](#export--import) · [Skill tree and Node Ranks](#skill-tree-and-node-ranks)<br>
**Your account:** [Characters](#characters) · [Statistics](#statistics) · [Friends](#friends) ·
[Messages & Notes](#messages--notes)<br>
**The addon itself:** [Info bar](#info-bar) · [Options and colors](#options-and-colors)

---

### Quest Summary

`/be mats` · also beside the auction house and in the Hero's Call Board

Adds up everything your quests need and takes off what is in your bags, in your banks and on your other characters. For the
rest it finds the cheapest way: buy it ready made, craft it, or a part of each. **One click on an item gets it**, from the
bank, the merchant or the auction house.

Beside your bank, the "Bank list" shows what your quests need from there, and "Pull from bank" takes all of it out.

<details>
<summary><b>All details</b></summary>

- Adds up every material your quests need and subtracts what is in your bags and banks: your own bank, the Extended
  Bank and the Warband Bank.
- "Take out of the bank" lists what you need and have, but not in your bags: how many to take, and out of which bank.
- The same list comes up beside your bank, as the "Bank list". A click on a row takes that out. `/be bank` or Options turns it
  off.
- "Pull from bank", a button below the window of your bank, puts all of that into your bags with one click. Point at
  it to see what it takes. It goes through all three banks, takes only as many as you need, and stops when your bags
  are full or you click again. Should the server not split a stack of the Extended or the Warband Bank, you get the
  whole one.
- The Extended Bank and the Warband Bank are read whenever you open your bank, and remembered until the next time. The
  Warband Bank belongs to all your characters, so the newest look at it counts for each of them.
- "On your other characters" lists what you need and another character of yours has in its bags or banks: how many to
  send, and who has them. A click shows them on the page "Characters", or searches the auction house while that is open.
  It goes by what they had when you last played them, only on the same realm, and leaves out what is bound or what a
  merchant sells. It counts as if you had it; uncheck "Other characters" to leave it out.
- "From a vendor" lists the materials merchants sell. Their price is known once you have been at such a merchant.
- Counts contracts up to their daily limit, for example 2x 10.
- Can include contracts you have not accepted yet, to shop ahead.
- Counts the wishlist of the craft list, too, until you have the finished items. Uncheck "Wishlist" to see only your
  quests.
- One click on an item gets it: out of the bank if that is open, from the merchant if he sells it, else it looks for it
  in the auction house. Point at the item to see which.
- **The cheapest way:** for everything the quests want, it compares buying it ready made with crafting it.
  - A way counts only if there is enough for sale for it. What you have in your bags, banks and mail costs nothing.
  - If a part of both is cheaper, or the only way, you see for example "buy 4, craft 6".
  - "Buy ready made" and "To craft" list which is which. Every item names both ways with their price, the better one in
    green, and the line at the top says what all of it comes to. The other lists go by it as well: materials, merchant,
    "Buy" and the craft list.
  - Without the profession or the recipe, it is bought if that is possible.
  - A right click on an item says that you always buy or always craft it, and is remembered. Another one takes it back.
- **Craft chains:** a material that you can craft yourself, for example a bolt of cloth, is compared in the same way, step
  by step. What is cheaper to craft is broken down and listed below "Craft on the way".
  - That goes for materials of the same profession as the item, and for those of any other profession you have.
  - As long as prices are missing, such materials are crafted, but leather and the like, which is mostly gathered, is
    not. Bars are not broken down into ore.
  - Uncheck "Craft chains" to see only what the recipes themselves ask for.
- **Scan quests** looks up all of that at the auction house, ready made and as materials, one item after the other, and
  says in the chat what the cheapest way costs. It only reads. What there is too little of either way gets a mark, for
  example "only 5" or "none". How many there are is known for a day, then scan again.
- Remembers what every item you searched costs, also for several pieces: the cheapest auctions added up. An auction is
  only sold as a whole, so in the end you may pay a little more for a stack that is larger than what you need.

</details>

### Craft list

Beside your profession window · `/be craft` turns it on or off

What your quests still want crafted, from all professions, with the materials for it. One click crafts one recipe. Below it is
a wishlist for whatever you craft often, and a search for any recipe with what it needs.

<details>
<summary><b>All details</b></summary>

- Sits beside the profession window and lists what your quests still want crafted, from all professions. What is in your
  bags or banks already is not crafted again. The sources are those of the Quest Summary.
- A click crafts as many as are missing, or as your materials are enough for. For another profession, the first click
  opens it and selects the recipe, the second one crafts.
- Materials you craft yourself have rows of their own, see "Craft chains" of the [Quest Summary](#quest-summary). What the quests want and is
  cheaper to buy ready made is not listed; the heading says how many items that are.
- Every row says whether you have the materials: "ready", "only 4", "in your bank", "parts first" if all it lacks can be
  crafted, or "no materials". Point at it for the details.
- "Craft for quests", a button in the profession window, crafts the next item for your quests in this profession, the
  materials for it first. It says before what and how many.
- Your wishlist below it is for whatever you craft often: select a recipe, set the number beside "Create" and click "Add
  selected recipe". A click crafts that many. Every character has its own.
- The search finds recipes of any profession, learned or not, by name or profession. Weapons, armor, gems, glyphs and
  most enchantments are found once you have opened their profession since the login.
- A search result, a right click on anything in the list, or "Show its materials" for the selected recipe shows what it
  needs: how many you have, what is in your bank, which of your other characters have some, what a vendor sells, and
  what the rest costs in the auction house. Set how many you want there, and put it on your wishlist or take it off.
- A click on a material gets what is missing: out of the bank, from the merchant or in the auction house. A right click
  shows how to craft it, if somebody can.
- One click crafts one recipe, nothing starts by itself. In combat the list does not change until the fight is over.
- `/be craft` or Options turns the list and the button off.

</details>

### Shopping list

Beside a merchant · `/be vendor` turns it on or off

- Comes up beside a merchant who sells something your quests or your wishlist still need, and only then.
- Every row says how many you miss and what they cost. One click buys them, each item with a click of its own.
- Only things sold for money are on it. What is in your bags or banks already is not bought again.
- Its cross, our icon in the merchant's window, `/be vendor` or Options turns it off.

### AutoHeroBoard

`/be settings` · `/be toggle` turns it on or off · also in the Hero's Call Board

Accepts and turns in Hero's Call Board contracts for you. It is off until you turn it on.

- **Two modes:** the contracts of the place you are in, or only those you have checked on the Custom List.
- **It keeps order:** you choose what happens to unfinished contracts when you leave: ask, abandon or keep.
- **It costs nothing:** contracts that cost gold are never touched.

![The rules of AutoHeroBoard inside the Hero's Call Board](docs/call-board.png)

<details>
<summary><b>All details</b></summary>

- **Current instance:** takes the contracts of the dungeon or raid you are in.
- **Current area:** takes the open world contracts around you, within 200 to 1500 yards or in the whole
  zone, the nearest first. More are taken as you move.
- **Custom List:** takes only the contracts you checked. Search them by name, area or reward, for
  example `weekly artisan soul`.
- **Repeat:** takes a contract again right after it was turned in, as long as the board offers it.
- **Leaving:** asks, abandons or keeps unfinished contracts when you leave an instance or area.
- **Waiting:** the contracts of an instance are accepted only after you have been in it for some seconds, so you do
  not collect those of an instance you leave right away. The question about unfinished ones comes when you search
  again in the Dungeon Finder, or some seconds after you left, but never in the middle of the next instance.
- **Contract only:** while you hold a Spirit Healer's contract for a dungeon, the board contracts of other dungeons
  are left alone, and those of the right one are accepted at once. See the [contract bar](#contract-bar).
- Contracts that cost gold are never touched.

The server accepts and turns in contracts only next to a Hero's Call Board, or anywhere once you own the
Toolbelt's Call Board.

</details>

### Mass Abandon

`/be abandon` · also in the quest log and in the Hero's Call Board

- Checkboxes for every quest and for whole areas, right in the quest log, in the Hero's Call Board and in
  the BetterEbon window. All three share one selection.
- Quick selection of all quests, unfinished quests or contracts.
- The confirmation lists the quests by name.

### Contract bar

Comes up with a Spirit Healer's contract for a dungeon · `/be contract` turns it on or off

For a Spirit Healer's contract like "Kill every boss of Maraudon", while the Dungeon Finder only knows random dungeons. The bar
has the next step on one button: search, enter, or leave a wrong dungeon. "Auto" searches and leaves by itself until you are in
the right one, and only "Enter" is left to you.

<details>
<summary><b>All details</b></summary>

- A small bar has the next step on one button: "Search" outside, "Enter" for the invitation, "Leave" in another
  dungeon.
- "Auto" searches and leaves by itself until you are in the right dungeon. The invitation still needs your click on
  "Enter", the game does not let an addon answer it. Auto is off until you click it, and stops when you click it
  again, close the bar, decline an invitation, leave the queue, die or have used up the dungeons of the hour.
- "Tier" sets the difficulty of the search: Normal, or any Torment you have unlocked. It is the same setting as in the
  Dungeon Finder. That one asks "Queue at Torment X?" before every search above Normal; the bar answers it for you,
  because the tier stands right beside its button. It cannot be changed while you search or while Auto runs.
- If the Dungeon Finder hangs, the button leads out of it: "Cancel" gives up a search or an invitation that does not come,
  "Enter" goes in once more if you have accepted but are still outside. What the game still holds from the dungeon you have
  just left can go at once, without waiting for it to run out. After a loading screen the finder needs a moment, then the
  button says so. Point at it to read why the last try did not work.
- The screen tells you when you are in the right dungeon.
- The Spirit Healer's window says on each contract whether the Dungeon Finder can bring its dungeon to you: "In finder",
  "From level 22", "Up to level 30", "Locked" or "Not in finder". Point at it, or at the bar, for the reason. So you
  know before you take it.
- Want to stay in another one? A second button accepts its board contracts anyway, for this visit.
- Drag the bar where you like. Its cross closes it for this visit or this contract, `/be contract` turns it on
  or off.

</details>

### Dungeon limit

Comes up once you have done a dungeon · `/be dungeons` turns it on or off

From level 80 on, the server lets your account do ten dungeons in any hour; raids do not count. The bar counts them, says when
the next one is free, and has a button to reset your dungeons, which warns you if somebody of your group is still inside.

<details>
<summary><b>All details</b></summary>

- A small bar shows how many you had this hour and when the next one comes back. Once you have used them all, it
  counts down by the second, and a line in the chat tells you when you can go on.
- Point at it for the list: which dungeons they were, and when each one comes back.
- "Reset" resets your dungeons, like "Reset all instances" in the menu of your portrait: all bosses are back the next time
  you walk in. The first click turns the button into "OK?", a second one within four seconds does it. Point at it to see
  which dungeons you have begun or cleared, as far as the server names them. The chat says what was reset. It is gray
  inside a dungeon, when somebody else leads your group, in a group of the Dungeon Finder, and after a reset until you
  have been in a dungeon again; in a group only for half a minute, since the others can go in without you. It does not
  give back a dungeon of the hour.
- In a group, the first click on "Reset" names who is still in a dungeon and where, and "OK?" turns red. A second click
  resets all the same, but the game leaves out a dungeon somebody is in. Point at "Reset" to see it without a click. For
  whoever is offline nobody can tell. "Reset: is everybody out?" under Options turns this off.
- "Reset: tell the group" under Options writes into the group chat what was reset, once for each reset and only after the
  game has confirmed it. It is off until you turn it on. Both also hold for "Reset dungeons" on the info bar.
- It is there only while there is something to show. Drag it where you like, its cross or `/be dungeons` turns it off.

</details>

### Demonic Portals

`/be portals` turns the bar on or off · marks on the world map

An arrow to the nearest open portal, how far it is, and "Travel" to the waystone next to it. The world map marks every portal
that is open on your continent, also those you have not come across.

<details>
<summary><b>All details</b></summary>

- The world map marks every Demonic Portal that is open on your continent, on the map of a zone and on that of the
  continent. The server's own map only shows those you have come across.
- `/be portals` brings up a small bar: an arrow to the nearest open portal, its zone and how far it is. Point at it for
  the next ones.
- Click a mark on the map to go to that portal instead. Another click on it, or a right click on the bar, leads back to
  the nearest one.
- "Travel" takes you to a waystone you have discovered: the one with the shortest way left to an open portal, or to the
  one you picked. Point at it to see where it goes. It is gray while you are closer than any waystone.
- After a fight at a portal, the bar counts down "Drained by the Rift", the time until you can fight at another one.
- Nothing travels by itself. The bar is there outdoors, while a portal is open. Drag it where you like, its cross or
  `/be portals` turns it off.

</details>

### Waystones and raids

`/be waystones` · the tabs "Waystones" and "Raids" of the side window

The ten waystones of your Toolbelt, each with a note of your own, and **one click to each raid** that is open on the realm.
Announce the next raid to your group, and **see who is in it already**, so that you know when to start. Highlight a raid, and
messages in the chat that name it get a color of their own.

<details>
<summary><b>All details</b></summary>

The page "Waystones" has two tabs, "Toolbelt" with the ten places the server's Toolbelt has for waystones, and "Raids". The
side window has the same two, `/be waystones` opens it there.

**Toolbelt**

- A click travels to the waystone. An empty place opens the Toolbelt, where you choose what is in it.
- Each has room for a short note, for example which boss is near it. The note belongs to the waystone and is there for all your
  characters. The menu of the icon "Waystones" on the info bar shows it, too.
- "Export / Import" takes places and notes to another character, or to a friend.

**Raids**

- All raids that are open on the realm. A click travels to the waystone next to it, without a place in the Toolbelt. It is gray
  as long as you have not discovered that waystone. Point at a raid to see which bosses you have looted this week.
- "Announce" behind a raid writes to your group which one is next, for example "Next raid: Molten Core". It is a raid warning if you
  lead the raid or assist in it, else it goes into the normal chat of the group. The page has a box for the text, in which {raid}
  becomes the name of the raid, and "As a raid warning" to always use the normal chat. One click is one message.
- **"Announce next raid with dangers"** at the top of the tab in the side window says what is dangerous there as well, for example "Next
  raid: The Eye of Eternity. Careful: Malygos can oneshot you, please use Divine Shield or Last Resort". The next raid is that of the
  order (see below), or the one you have announced last; the button names it, and its tooltip has the whole message. A right click on
  "Announce" does the same for any raid. You write the dangers of each raid on the page, with "Dangers of". Only The Eye of Eternity
  has a text from the start; a raid without one is announced without dangers.
- **Who is in already:** in a group, the tab "Raids" of the side window shows below the raids how many are in, for example "7 of 10 in
  Molten Core", and a line for each member, those who are missing first: in which zone they are, near you, or offline. The name of
  whoever is in lights up, the others are pale; the color is under "Options", on the tab "Colors". It works for dungeons, too. Once
  the last one comes in, your screen says "Everybody is in".
  - It is about the raid or dungeon you are in. Outside it is the raid you have announced or the next one of your leader's order, or
    else the one where most of your group are.
  - Each player has a box for "Paid" and one for a note, and the line above says how many have paid. Both are those of
    [Messages & Notes](#messages--notes): whoever gets one is on the list there as well. Click a name to whisper.
  - **"Paid" above heads:** whoever you have marked as paid has "Paid" above the head as well, for you alone. An addon can only write on
    nameplates, so those of other players have to be on: Shift + V, unless you have another key for that. It works with the nameplates
    of the server's UI, as far as they reach. "Paid above heads" under "Options", on the tab "Windows", turns it off.
  - As long as the mouse is on the list or you write a note, nobody changes places.
  - "Announce missing" writes the names of those who are still missing to your group.
  - **Party and raid frames:** the frame of whoever is in glows in the same color, also without the side window. The light goes out as
    long as you fight, and ten seconds after everybody is in. "Light up who is in" under "Options", on the tab "Windows", turns it off.
  - It goes by the zone the game tells about each member, and looks every two seconds, in a group only, while the list is on your
    screen or the frames wait for somebody. Somebody in another copy of the same raid or dungeon counts as well, and at Onyxia whoever
    stands in front of the portal.
- "Highlight" behind a raid: messages that name it get a color of their own, and the raid lights up in the list for a minute, so
  it is one click to go there. It is off until you pick a raid.
- Each raid has the words it goes by, for example "naxx" or "ulda", and you can change them. A word counts on its own or with a
  number, so "icc" is also in "ICC25". Links in a message do not count.
- The page also has the boxes for the chats it looks at: channels with say and yell, party, raid, guild.
- In the chat of your party or raid only what the leader writes is highlighted, and the same goes for raid warnings. Uncheck "Party,
  raid: leader only" on the page if everybody there should count.
- When somebody in the group asks "mc?" and the leader answers with a short "yes", "ye", "+" or "ja" within half a minute, that counts
  as if the leader had named the raid.
- **The order of the evening:** when the leader writes "mc -> gruul -> mag", these raids go to the top of the list with a number, and
  the next one stays lit. Once you come out of it, the one after that is lit, and the chat names it. Point at a raid for its place, a
  right click takes one off. "Announce" makes its raid the next one. The message "Route" of
  [Messages & Notes](#messages--notes) is such an order, too, if you lead the group, but "mc or gruul" is none. The order is gone once
  you leave the group or reload. A box on the page turns it off. You still travel with a click of your own.

</details>

### Loot cards

"Disenchant all" beside "Pass" below the loot cards

The server's own "Card Loot Setting" can disenchant boss loot, but it keeps upgrades and does nothing about the choices that are
waiting already. "Disenchant all" takes all and everything, **upgrades and gear caches included**, after one question.
<sup>[at your own risk](#could-this-count-as-automation)</sup>

<details>
<summary><b>All details</b></summary>

- It goes through every choice that waits, one after the other, and goes on with new ones until you stop it or log out.
  **Upgrades and gear caches are disenchanted, too**, and that cannot be undone. It asks once before it starts.
- Of each choice it disenchants the piece of the highest quality, the others are lost, as with every pick. You need
  Enchanting. A choice with something that cannot be disenchanted is left to you, then it goes on.
- You can also start it from the "Card Loot Setting" itself: right click on your portrait or on the bag, or `/lootmode`.
- While it runs, a bar counts what is done and what is left, with a button to stop it. It also stops when you close the
  cards, when your bags are full, or when you choose another "Card Loot Setting".
- It sets the server's setting to "Always choose" while it runs, and brings yours back afterwards, after a logout with
  your next login.
- "Skip Card Animations" below the cards makes it a good deal faster.
- The rules of the server forbid automation. The GMs found this fine so far, in a first assessment that is not final. Use it at your
  own risk.

</details>

### Auction house

Beside the auction house · `/be auction` turns it on or off

| Page | What it does |
| --- | --- |
| Quests | the [Quest Summary](#quest-summary): a click searches what you still need |
| Affixes | the [affixes](#affixes) you have not learned yet |
| Echoes | the tomes your [echo build](#echo-build) still needs |
| **Buy** | buys up to an amount or a gold limit, always the cheapest, one click for each auction |
| **Sell** | puts your items into the form of the game, with stacks and a price below the others, one click for each item |

"Scan prices" at the bottom looks up many items at once. From then on **the tooltip of an item says what it costs**, wherever
you point at it.

![The list beside the auction house on its page "Affixes", and in front of it the page "Sell"](docs/auction-house.png)

<details>
<summary><b>All details</b></summary>

- **Buy** shops up to a limit: an amount, an amount of gold, or both. You can also set the most you want to pay for each.
  Click an item on the page "Quests" and then open "Buy": it goes on with that item and how many you miss. "Next of my
  quests" brings up one after the other.
  - It looks at every auction of the item and picks the cheapest for what you still want. The button says before what it
    buys, for example "Buy 20 for 3g 40s". One click buys one auction, then the next one comes up.
  - At a limit the button turns gray. The gold limit is never exceeded. The last stack can have more than you still
    want if that is the cheapest way; the page says so, and "Not one more" leaves such stacks out.
  - A click on an auction in the list picks that one instead. Your own auctions are left out.
  - What you have bought is in your mail. Until you take it out, it is not asked for a second time.
- **Sell** lists what is in your bags and can be sold, the most valuable first. A click on an item puts it into the
  game's own form, looks at what others ask, and fills in stacks and prices. You can still change everything there.
  - Choose how far below the cheapest offer you want to be: the same, 1 copper, 1% or 5% less, or "custom" with your own
    percent or coins in "Less", for example "10%" or "50s" for one piece. It never goes below your own auctions.
  - "Stacks" and "Size" split the pieces, for example into 10 stacks of 20. Left empty, it is the biggest stacks and as
    many as you have. Post an item in another size through the form, and it keeps that one. "Time" is how long the
    auctions run.
  - Pick several items with their boxes, with "Pick all", or with Ctrl + click in your bags. They come into the form one
    after the other, the most valuable first, with stacks and price filled in. One click posts each of them, "Skip"
    leaves one out. Without a known price an item is left out by itself.
  - "Lowest" is the least you want for one piece. It is remembered for every item, and nothing is posted below it.
  - It says what you would get and what the deposit is, and warns you if a merchant pays more.
  - The button says before what it posts, for example "Post 5 x 20 for 23s a stack". One click posts all stacks of this
    item, gear one piece at a time. Bid and buyout are the same unless you change them.
- **Scan prices**, at the bottom, looks up what you still need, what is in your bags, what all your characters have, or
  the whole auction house, page by page. The last one can take some minutes. The button shows the page, how many there are
  and the time that is left, for example "12 / 340 ~4 min"; a click stops it. It only reads. Of gear, the big scan notes
  only affixes and what your characters have.
- **Prices in tooltips:** point at an item, in your bags, in the chat or anywhere else, and its tooltip says what one costs
  and how old that price is, for a stack also what all of it comes to, and for gear what anything with its affix costs. An
  item you have never searched or scanned has no price. "Prices in tooltips" under Options turns it off.
- "Valuables" on the page "Characters" shows what of all that is worth selling, and where it lies.
- What you bought and sold, your profit and how the price of an item went are on the page "Statistics", under
  "Auctions".
- Nothing is bought or posted by itself: each time it takes your click.

</details>

### Clean Up Bags

`/be clean` to sell, `/be destroy` to destroy · "Sell marked" below a merchant's window

Mark what you do not need. At a merchant **one click sells all of it**. What no merchant buys you mark on the second tab, and
after a last look at the list it is destroyed at once. Marks stay, so the next one of the same item is marked, too.

**Protected and never touched:** quest items, what your quests and your wishlist need, gear with an affix you have not learned,
equipment sets, legendary items, and whatever you right click.

<details>
<summary><b>All details</b></summary>

- **Sell** lists what a merchant buys, with what all of it brings. A click marks an item, a second one takes the mark back.
  - At a merchant one click on "Sell marked" sells every marked stack, one after the other. The button is on the page and below
    the merchant's window; it says how many stacks that are, and its tooltip names them. A second click stops it, a right click
    on the one below the window opens the page.
  - With the vendor of the Toolbelt the button on the page opens that one first.
  - The marks stay for the character: the next one of the same item is marked as well. Nothing is sold without your click.
  - "Mark all shown" marks everything the search and the quality leave in the list, but not what is known to bring more at the
    auction house. "Unmark all" takes all marks back.
  - A merchant keeps only the last 12 things to buy back.
- **Destroy** lists everything in your bags: what is worth nothing first, then the cheapest. You mark items here in the same way.
  - "Destroy marked" opens a window that lists all of it, the most valuable first, with what it is worth. "Destroy all" in there
    destroys every stack on that list, one after the other, and nothing brings them back. A click on "Stop" ends it early.
  - If your bags or your marks have changed since the window came up, nothing is destroyed and it asks again.
  - "Mark worthless" marks what no merchant buys and what has no known price at the auction house.
  - An item is marked to be sold, to be destroyed or to be [broken down](#break-down), never for two of them. The last click counts.
- **Protected** items stand at the end of every tab, and are left alone here. Point at one to see why:
  - quest items, and as many as your quests and your wishlist need of anything
  - gear with an affix you have not learned in that rank
  - pieces of an equipment set, legendary items, heirlooms and the Hearthstone
  - what you can still give back for what it cost
  - what lies in a locked place of your bags, or what you have protected from the server's junk sale, both with Alt + click
  - whatever you protect yourself with a right click in the list
- If an item is worth more at the auction house than at a merchant, the list says so. That price is from your searches and scans.
- "Sell junk" of the server's Toolbelt is something else: it sells by the rules you have set there.
- Options turns the button below the merchant's window off.

</details>

### Break Down

`/be breakdown` · the third tab of Clean Up Bags · a bar with one button

Mills herbs, prospects ore and disenchants gear. Mark in the list what you do not need, and click "Show the bar". Its **one button goes
through all of it**: it says what comes next, and every click does one step. You do not have to look for anything in your bags.

Faster than clicking: point at the button and **turn the mouse wheel**, or choose a key for it.

<details>
<summary><b>All details</b></summary>

- **The list** has what this character can mill, prospect or disenchant, with how often and with the price at the auction house. What
  your profession is not high enough for is there as well, and says so.
  - "Mark all shown" marks everything the search and the quality leave, but no epic gear: that takes a click on each.
  - Marks stay for the character, so the next herb of the same kind is marked, too. An item that is marked here is not marked to be
    sold or to be destroyed.
- **The bar** has the button, and "Choose items" leads back to the list. A right click on the button takes the mark of that item back.
  - One step is five herbs, five ore or one piece of gear. First it mills, then it prospects, then it disenchants.
  - Stacks with fewer than five are put together first, if that makes five. That is a click as well.
  - What comes out goes into your bags, also without the game's own "Auto Loot". The button waits until it is there, so nothing is
    lost if you turn the wheel too fast. It needs up to three free places in your bags.
  - If the game says that an item cannot be disenchanted, or that your skill is too low, the button goes on with the next one.
- **A key:** "Key" on the page takes any key, a button of your mouse or its wheel. It only does that while the bar is there.
- **Protected** is the same as in [Clean Up Bags](#clean-up-bags): what your quests and your wishlist need, equipment sets, gear with an
  affix you have not learned, legendary items, and whatever you right click in the list.
- **Nothing goes on by itself.** The game lets no addon cast a spell without a click, a key or the wheel, and BetterEbon does not work
  around that. In a fight the bar is away, and it comes back after it.
- Disenchanting destroys the item, and nothing brings it back.
- Tormented Herbs have a recipe of the server: "Mill Tormented Herb", also for 10 and 100 at once. The search of the
  [Craft list](#craft-list) finds it, and if your character knows it, one click there makes any number.

</details>

### Side window

`/be side` · by itself for every character below level 80

One small window at the side of the screen for what you want at hand while you play. It has a tab for each thing:

| Tab | What it is for |
| --- | --- |
| Twink | what is left to do for a character that levels, see [Twink Helper](#twink-helper) |
| Waystones | the places of your Toolbelt with your notes, see [Waystones and raids](#waystones-and-raids) |
| Raids | one click to each raid, announcing it, who of your group is in already and who has paid, and raids to highlight in the chat, see [Waystones and raids](#waystones-and-raids) |
| Setups | your templates and your other characters of this class. "Load" takes such a setup over again, see [Export / Import](#export--import) |
| Messages | messages for the chat, and notes about the players you take along, see [Messages & Notes](#messages--notes) |

- The button "Aa" beside the tabs switches between names and icons. The page "Options" has it as well.
- It comes up by itself for every character below level 80. Its cross closes it for that character; `/be side`, the menu of the
  minimap button, or its icon on the info bar show and hide it at any level. `/be twink`, `/be waystones`
  and `/be messages` open it on that tab.
- It has the same place for all of your characters, drag it where you like. It is as long as the open tab needs. Drag its
  lower edge to make it longer or shorter, each tab keeps its own length. Its lower right corner does the same, and dragged to the
  side it makes all of it larger or smaller. A right click there brings back the first size.
- The gear leads to the page of the open tab.

### Twink Helper

`/be twink` · the tab "Twink" of the side window

What is left to do for a character that levels, a line and a button each for talents, echoes, banishes, affixes and action
bars. When you log in with a new character, a setup offers to take over the builds of another one.

<details>
<summary><b>All details</b></summary>

- **The tab "Twink"** of the side window has the next steps.
  A line each for talents, echoes, banishes, affixes and action bars says how far it is, and its button does the next step:
  "Learn 3" puts your free points into the build, "Engrave 2" engraves the affixes of your plan, "Load" brings the bars up to
  date. The button says before what it will do. It is gray when a part is done, or waits for your next levels. Only "Load" is always
  there: it then lists your templates for this class, to put another one on your bars. A right click on it does that at any time.
- The box beside a line lets that go on by itself:
  - Talents: see [Always on](#always-on).
  - Echoes: "Auto" of "Match run", see [Echo Build](#echo-build). Check it again after a reload. Its bar comes up with it.
  - Ban echoes: "Auto banish", see [Echo Draws](#echo-draws).
  - Action bars: new spells go to their button and come off any other, see [Action Bars](#action-bars). It is on from the start.
- **A new character:** when you log in with one that was never played with BetterEbon, a setup comes up once. It takes over a
  template, the builds of another character of the same class, or a code (see [Export / Import](#export--import)), and shows before
  what each part will do. It begins with your newest template for the class, and "Import and go on" takes it over. Then it asks what
  shall go on by itself. `/be new` opens it at any time, "Ask on a new character" turns it off.

</details>

#### Always on

For leveling: every new talent point goes into the build of the page "Talents", without a click. It does nothing where you
have no build.

- Turn it on or off with `/be always`, with the box on that page or in the side window, in the menu of the minimap button,
  under Options, or with its icon on the info bar.
- It stays on for this character until you turn it off, also after a reload or a logout. The chat names what it learns.
- It never takes a talent point back. That is yours.
- Echoes are not a part of it: "Auto" of "Match run" is started by hand, see [Echo Build](#echo-build).
- The rules of the server forbid automation. The GMs found this fine so far, in a first assessment that is not final. Use it at your
  own risk.

### Talents

`/be talents` · our icon in the talent window

Choose your talents in the talent calculator on project-ebonhold.com, copy the address of that page and paste it here. One click
puts all your free points into the build, and "Change to build" moves points that are in the wrong place.

<details>
<summary><b>All details</b></summary>

- "Learn 12 points" puts all your free talent points into the build with one click, each tree from top to bottom. Point at
  the button to see which talents these are.
- "First" chooses the tree that gets your points first, for leveling. Without it that is the one with the most points.
- "Always on: learn new points by itself" does the same whenever you get a new point, and with those that are free when you
  check it. It never takes a point back, and it waits while the talent window is open. It stays on for this character, for
  every specialization that has a build, until you uncheck it. See [Always on](#always-on).
- If you have points in talents the build does not want, "Change to build" takes them back and learns the build instead,
  in one go and without a reset. It says how many points that are and asks before. It does not work in combat.
- The list shows every talent of the build with what you have and what it wants, and marks what can be learned now.
- Each of your five specializations has a build of its own. A link for another class is refused.
- Loading a setup (see [Export / Import](#export--import)) learns your free points by its build with the same click.

</details>

### Echo Build

`/be echoes` · our icon in the server's Echoes window

Paste an echo build, and BetterEbon compares your run with it: what fits, what is missing, what is too much. The Echoes window
gets a green check or a red cross on every echo, and **every card of a choice says whether your build needs it**. "Match run"
turns what does not fit into new choices, one Orb for each click, or by itself with "Auto".
<sup>[at your own risk](#could-this-count-as-automation)</sup>

![An example of an echo choice: one card is an upgrade, one is still needed, and one is too many](docs/echoes.png)

<details>
<summary><b>All details</b></summary>

- Paste an echo build: the in-game code (`EBH1:...`) or the link of the website's Echo Builder.
- "Change build" lets you vary it: the list then shows every echo of your class with a search. A click wants one more
  stack of an echo, a right click one less, with Shift 5 at once. Every quality has a row of its own. A right click on an
  echo in the normal list takes you straight to it.
- The changed build is what counts from then on, for the list, the marks, "Match run" and "Echo Draws": what you take out
  is wrong for your run and goes first, what you add is missing. "Undo changes" brings the pasted build back. Your changes
  stay saved with its code, so they are there again when you paste the same one later.
- The star at the end of a row marks an echo as mandatory, in any quality. The top of the list then says how many of them
  this run has, "Mandatory: 3 of 5 hit", with what is still missing first. The info bar, the Twink helper and the window of
  "Match run" show it, too, the server's Echoes window has a star on those you have, and the chat tells you when one has
  come. "Match run" and "Auto" take them before all others and never give one up to get it better. The stars are saved
  with the build, and "Export / Import" takes them along.
- "Still locked" lists the echoes that cannot be offered to you before you learn their Tome of Echo, with who
  drops the tome. One click searches the auction house, and the lowest buyout is remembered. The list also sits
  beside the auction house window.
- Shows which of these tomes are already in your bags or bank, which learned ones you have disabled, and which
  echoes your class cannot get.
- Compares your current run with the build and lists every echo as same, better or lower than in the build, missing,
  overflow (the build wants it, but not so many) or wrong (not in the build), each group with its number. An echo of
  another quality counts for the build, too: a common Swift Step does for a rare one.
- "Upgradeable" names those that fit your build already, but can still be offered in a better quality, say an uncommon one
  your build has as uncommon, while there is a rare one. "Match run" takes such a card when it comes up, but spends
  nothing to look for one.
- The server's Echoes window shows it, too: a green check on the echoes that fit your build, a red cross on those
  that can go, and "-2" where you have two stacks too many. Point at one for the details.
- With a build in place, every card of an echo choice has a button above it. "Take it (2 / 5)" marks a card the
  build still needs. "Upgrade available" marks one you have enough of, but in a lower quality, say common while the
  card is uncommon. "Overflow (6 / 5)" stands above one of your build you have enough of already, when it is no
  upgrade either. If the build needs none of them, the other buttons redraw the choice: with a reroll of the run,
  or with one Orb if an Orb has brought the choice.
- A souvenir of your last build gets such a button, too, and there is one more above the hidden cards beside it:
  "Draw 3 cards" is marked when your build has no use for the souvenir. Giving it up loses it for this run, so the
  server asks once more.
- When you choose your echo specialization, the button above each card says how many of its echoes your build still
  needs, and marks the one with the most. If a souvenir hides these cards, "Show the specs" is marked as long as
  your build is missing echoes of a specialization.
- "Match run" turns echoes that are too many into new choices: a small window shows the numbers of these groups and
  names one echo, and a click lets an Orb of Lost Memories forget it. Echoes that are not in your build go first, then
  those you have more of than it wants, each time the lowest quality first. It steps aside for the cards and comes back
  after them, until you close it.
- When nothing is missing any more, it goes on as long as an echo is of a lower quality than in the build and can still be
  offered in a better one: it turns what is wrong or overflow into new choices, to look for an upgrade. Once neither is
  left, it forgets the lowest echo your build wants better, and looks until it is back in at least that quality. "Auto"
  does so only with 10 Orbs or more left to spend, and should they run out, that echo can be missing.
- At level 80 it does the same while something is missing: a build that was exported with the permanent echoes of its player
  has more echoes than your run can hold without them. Another echo that is missing may then take the place, as long as it is
  not worse. What you have marked as mandatory is never given up.
- It is always one Orb and one step for each click. Permanent echoes are left alone.
- "Auto", on the bar that comes up with "Match run", does these steps by itself: it takes what your build needs, then
  upgrades, redraws other choices, and forgets what is wrong or overflow. "Orbs" and "Rerolls" beside it say how many it
  may spend each time you start it. While it runs, the bar counts its hits: the cards it took because your build needs
  them or as an upgrade, but not one that is no better than the echo it has just forgotten for it. Without the boxes
  below it leaves a choice where nothing fits, a souvenir and the choice of your specialization to you. It stops when
  the build is complete, when the Orbs you allowed are spent at level 80, or when you take a step yourself or change the
  build, and it is off after a reload.
- "Stop on next hit", on the same bar, lets "Auto" go on until it has taken the next of those cards, and stops it then. Another
  click takes that back. "Stop" ends it at once, even when it has just forgotten an echo and has no card for it yet.
- "Auto" goes on in a fight. Should the server not answer there, it waits until the fight is over and goes on then. The box beside
  "Echoes" in the Twink helper (`/be twink`) turns it on and off as well.
- "Take the best card when nothing fits", on the same bar and on the page "Twink Helper", is for leveling: "Auto" then takes
  the card of the highest quality instead of waiting for you, and goes on up to level 80 even once your build is complete.
  With 0 Orbs it only takes cards and forgets nothing. Cards your build avoids are still left to you.
- "Decide about souvenirs", in the same two places: "Auto" keeps a souvenir your build needs, or that is an upgrade, and gives up any
  other for the three hidden cards without asking. A souvenir that is given up is lost for this run, and only comes back once that
  build is finished again. It is off until you check it.
- "Choose the specialization", in the same two places: "Auto" takes the specialization your build is missing the most echoes of,
  mandatory ones first. If a souvenir hides these cards, it gives that up without asking, even if your build needs it: a
  specialization brings more than one echo. It waits for you if the souvenir is mandatory, if two specializations are equal, or if
  your build needs none or avoids the echo on the card. The choice holds for the whole run. It is off until you check it.
- "Hide this session", on the same bar, keeps the cards off your screen while "Auto" runs. It chooses all the same, and the chat says
  what it takes, gives up or banishes. The cards come up when it is your turn, and when "Auto" ends.
  It stays like this until you click again, reload or log out.
- The rules of the server forbid automation. The GMs found "Auto" with all of these options fine so far, in a first assessment that
  is not final. Use it at your own risk.
- "For" says whose build it is: all characters of your class share one, or this character has its own. Both are kept, so
  you can go back and forth. It stays saved, so there is no need to paste it again after a relog.

</details>

### Echo Draws

`/be draws`

Which echoes keep coming up? This page counts every card you are offered, with all your characters of a class together, so you know
what is worth a banish, and names the best three. "Auto banish" can do it for you while "Auto" of "Match run" runs.
<sup>[at your own risk](#could-this-count-as-automation)</sup>

<details>
<summary><b>All details</b></summary>

- The table says for each echo how often you were offered it, once in how many choices, in which qualities, what your
  build makes of it, and whether you have banished it. A click on the head of a column sorts by it.
- "Best to banish" names the three that came up most and are not in your build. It needs a build on the page "Echo
  Build". "Show" lists only what is in the build, not in it, or banished.
- "Count" switches between this run, all runs of the character, and all your characters of this class. It begins with the first
  choice after you have installed BetterEbon; earlier ones are not known.
- "Best to banish" and "Auto banish" always go by all your characters of the class, so a new one does not begin at nothing. Other
  classes do not count, they are offered other echoes.
- Point at the server's "Banish" button on a card to see the numbers of that echo right there.
- Cards from levels, rerolls and Orbs count, and the one that comes for a banished one. A frozen card that comes back and
  a souvenir do not.
- The server does not say whether a banish takes every quality of an echo, so the qualities are listed one by one.
- "Auto banish" lets "Auto" of "Match run" banish by these numbers: an echo that is offered, is among those
  that came up most for all your characters of this class, and is not in your build. Another card comes in its place. "List" says
  whether it takes the top 5, 10, 20 or 40, and the table marks them.
  - It uses the banishes of the run until there are none left. Frozen cards, souvenirs and the choice of your specialization
    are left alone.
  - It is off until you check it, here or on the bar of "Match run", for each character. So is the length of the list. "Export /
    Import" takes the numbers to another account or to somebody else, where they count for the class as well.
  - The rules of the server forbid automation. The GMs found this fine so far, in a first assessment that is not final. Use it at
    your own risk.
- Without that it only counts. Nothing is banished without you.

</details>

### Affixes

`/be affixes` to learn, `/be plan` for your gear, `/be copy` to trade · our icon at the Enchanted Anvil

| Tab | What it does |
| --- | --- |
| **To Learn** | every affix you have not learned yet, with its price. A click searches the auction house |
| **Affix Plan** | which piece should carry which affix, what is worth getting next, and "Engrave now" for all of it |
| **Copy Affixes** | puts affixes you have learned on spare gear, one click for each |

<details>
<summary><b>All details: To Learn</b></summary>

- Lists every affix you have not learned yet, by kind. Search it by name or effect, and leave out what
  only other classes can use.
- Choose the rank you want, for example only V, or III or better.
- One click searches the auction house for items with the affix, a right click for all of its ranks. The
  list also sits beside the auction house window.
- Remembers the lowest buyout and adds the cost of extracting the affix.
- Missing affixes on your wishlist (see Affix Plan) come first, in the rank a pasted list asks for.
- Shows which missing affixes are already in your bags. The bank and the mailbox are not looked at.

</details>

<details>
<summary><b>All details: Affix Plan</b></summary>

- Shows the affix on every piece you wear, and all affixes you have learned.
- Rates every affix for your class, specialization and role. The role follows your talents, or you choose
  damage, tank or healing. The ratings are an estimate made from what the affixes do, not measured.
- Not every slot takes every affix: the plan spreads yours so that they do the most for you, counts an affix
  on a two-handed weapon twice, and names the pieces that stay free and the affixes that find no place. Devastation is the first
  choice for a two-handed weapon: 100% critical damage there instead of 50%.
- "Worth getting" lists the affixes to learn next, the best first, with the piece each one is for and its
  price. A click searches the auction house, a shift click for all ranks, a right click takes one off.
- What you wear stays unless something clearly better fits. The rest is listed with the cost of engraving it.
- "Engrave now" engraves the whole plan, or a single piece, while you wear it. It asks first and names every
  step and the cost. The server needs you next to an Enchanted Anvil, unless you own the Toolbelt's Portable
  Affix-Anvil.
- A wishlist for what your build needs: search any affix of your class by name or effect, or browse all of
  them, and click it. It gets its place first, learned or not, however it is rated. The list shows which
  wishes you wear, which are still to be engraved or to get, and which find no piece.
- "Place" in the row of a wish chooses the piece you want it on, from those that can take it. It goes there whatever the ratings
  say. If that piece does not take it, or two wishes want the same one, the row says where it goes instead. "Automatic" leaves
  it to the plan.
- **Paste a list** makes a whole list of affixes your wishlist, for example from a guide or a chat: one for each line, or
  separated by commas.
  - A rank behind a name, "Speed IV" or "Speed 4", is the one you want. A better one is fine, too, and the price is that
    of the cheapest. Without a rank it is the highest.
  - You see what it has read before anything changes. Comments are left out, "Head: Warding" works as well, and small
    mistakes in a name are corrected and listed on their own, so that you can check them.
  - "Not recognized" is on top: names no affix has, or that could be more than one, then with the names it could be.
    Correct them in the text and it reads them again. The others are taken all the same.
  - Use it as your new wishlist, or add it to the one you have. The text is kept for each character.
- Right click leaves an affix out of the plan. That and the wishlist are kept for each character.

</details>

<details>
<summary><b>All details: Copy Affixes</b></summary>

- Puts affixes you have learned on spare gear, to trade it. You keep the affix.
- "Copy all 42 - requires 37 items" counts what is still missing, split by kind with the slots that take it, and
  what the engraving costs. A search by name or effect, the rank and the kind narrow it down.
- Pairs the affixes with the gear in your bags: rare or, if you allow it, epic, not soulbound, without an affix or a
  random enchantment. The cheapest goes first. The bank and the mailbox are not looked at.
- "Engrave next" engraves one copy for each click. The affix, the item and the price stand below it before you
  click. Every row has a button of its own, too. The server needs you next to an Enchanted Anvil, unless you own the
  Toolbelt's Portable Affix-Anvil.
- "Ready to trade" lists the copies in your bags. A shift click links one in the chat.
- Right click leaves an affix out, shift right click an item you want to keep. That is kept for each character.
- Affixes of other classes can only be engraved by a character of that class.
- Should an engraving bind the item to you, it stops and says so.

</details>

### Action Bars

`/be bars` · `/be load` brings your bars up to date

Your bars as templates, for all of your characters, with the extra bars that are shown. A template keeps its older versions, and every
character gets the newest. Spells you have not learned yet go to their button by themselves once you have them, and "Undo" brings back
what was there before.

<details>
<summary><b>All details</b></summary>

- "Save my bars" keeps what is on all of your bars: spells, items, macros, mounts and small pets, and equipment sets, also
  on the bars of your stances and forms and on the extra bar of the server's UI. Buttons that still wait for a spell you have not
  learned are in it as well. Key bindings are not.
- "Put on my bars" makes the bars of a character look like that. It says before how many buttons it can fill and what comes off,
  and asks once. It works out of combat and not in a vehicle.
- A template has versions. Saving your bars under its name again makes a new one, and so does "Update template" for a setup it belongs
  to (see [Export / Import](#export--import)). The last 10 are kept.
  - Every character gets the newest. If another one is on its bars, the Twink helper says so, and "Load" changes it after a question.
  - With "Version" a character keeps an older one instead. That is for this character alone, until you choose "always the newest"
    again.
- A template also knows which bars are shown: the boxes for the bottom left, bottom right and the two right bars in the interface
  options of the game are set the same way. One that was saved before version 1.29.1 turns on every bar it has buttons for.
- Spells come in the highest rank you have, unless you had put a lower one on your bars on purpose. What you have not
  learned yet goes to its button by itself once you have learned it, if nothing else is there by then.
- While you level, the game puts every new spell on the first free button. If your template does not have it there, it comes off
  again and the button stays free. What you put on your bars yourself stays. The box beside "Action bars" in the Twink helper, or
  "Bars follow their template" on the page "Twink Helper", turns both off.
- "Tidy up" in the Twink helper is there when something lies on your bars that is not in the template. It asks before.
- To change to another template while you play, click "Load" in the Twink helper, or right click the button if it has something else
  to do. It lists the newest templates for your class and asks before it puts one on your bars.
- A macro this character does not have is made. There has to be room for it in your macro list.
- "Load action bars" (`/be load`, an icon on the info bar, the menu of the minimap button, or the Twink helper) brings your bars
  up to date with the template: it fills buttons that are empty and puts new ranks in the place of old ones. What you have
  put there yourself stays. The first time, and when there is a new version, it asks whether to replace your bars. Without a template
  on them it takes the one you have loaded last, or the newest for your class.
- "Undo" brings back what was there before the last template, for each specialization. Another click changes it again.
- The list shows every button of a template and what is missing, and why. A template of another class is of little use: its
  spells are nothing you can learn.

</details>

### Export / Import

`/be share`, `/be import` and `/be templates` · the tab "Setups" of the side window

One code for your whole setup: echo build, banish list, talents, affix wishes, waystones and action bars. Give it to somebody
else, or keep it as a template for your own characters. You see what each part will do before anything changes.

<details>
<summary><b>All details</b></summary>

- Check what you want in it: your echo build with your changes, the banish list with its setting, your talents, the wishlist
  of your affix plan, the waystones of your Toolbelt with their notes, and your bars.
- "Talents:" chooses between the build you have saved, like a link, and your talents as they are now. "Bars:" chooses between your
  bars as they are now and one of your templates. Without a talent build it takes the talents you have learned.
- "Export" writes the code, copy it with Ctrl+C. It is made short and has only letters and digits (Base64), so no chat or forum
  breaks it. Your macros are in it with all of their text.
- "Save as template" keeps the same for all characters of your account, under a name you choose. No code is needed for that.
- The tab "Templates" lists everything you have saved, of all classes, with what is in it. Click a template to choose it, then:
  - "Load template" opens it on the tab "Import", where you can leave parts out before you take it.
  - "Update template" replaces what is in it with what this character has now, after a question that says what each part gets, and what
    will no longer be on its bars. It takes the same parts as before, and "Talents:" and "Bars:" choose which ones, as on the tab
    "Export". Only a character of the same class can do that. The bars become a new version of their template, the older ones stay
    on the page "Action Bars".
  - "Rename template" gives it the name you have typed in the box beside it.
  - "Copy code" shows its code, to send it to somebody.
  - "Delete template" takes it off the list, after a question. What your characters have taken from it stays.
- The tab "Setups" of the side window loads a template, or another character of the same class, with one click. Point at "Load" to
  see what each part of it will do. It also says when a template has changed since you loaded it.
- On the tab "Import" choose where it comes from: a pasted code, a template, or another character of the same class. You see
  what is in it and what each part will do before anything changes. Click a row to leave that part out, then "Import".
- The talents become your build, and your free points are learned by it right away. No point is taken back.
- Another character gives you its builds and the bars it had when you played it last. BetterEbon knows these bars once you have logged
  in with it since version 1.36.0; until then you get one of your templates, and it says if that is not its own.
- Right after the login the server may not have sent everything yet. What waits for that follows by itself a moment after your click.
  If a part cannot be loaded, the chat names it and says why.
- The bars of a setup are one template of the page "Action Bars", with a version for each update. Loading the setup takes the newest, or
  the one this character keeps. Bars from a code become a new template, unless you have one with the same buttons. It asks before it
  puts them on yours. In a fight it cannot, and Escape closes the question: then "Load action bars" asks again. If the code
  is from somebody else, read its macros on the page "Action Bars" before you use them; it warns you if one of them runs a script.
- Waystones you have not discovered yet are left out. The others are set one after the other, that takes a few seconds.
- Echoes, banish list and talents are only taken by a character of the same class. A code that was cut off or changed is refused.

</details>

### Skill tree and Node Ranks

`/be tree` · `/be ranks` · our icon in the skill tree

A search that also reads descriptions, colored rings around the nodes you look for, and tooltips that say what the next ranks
bring and cost. **Node Ranks** shows it for any rank you type in, and how many raids pay for it.

![The skill tree with colored rings, and the same tree while it is searched: the hit glows, and a list has all results](docs/skill-tree.png)

<details>
<summary><b>All details</b></summary>

- The search reads names **and** descriptions. `"quotes"` find an exact phrase.
- Result list with cost and rank. A click flies to the node, Enter steps through the results.
- Filters: learned or not, what you can learn now, currency, and only what stays when you Prestige.
- Sort by: best match, what you can learn now, cheapest or most expensive first, or name.
- Rings mark what you want to see: nodes you can learn now, have not finished or have learned, that stay when you
  Prestige, or that cost Soul Shards, Soul Essence or Artisan Soul. Turn them on and off under "Options", on the tab "Colors".
- Mark nodes yourself: right click one in the results of the search.
- The tooltip of a node says what its next ranks bring and what they cost. The one of a class says how many Soul Ashes
  it still needs for level 90.
- **Node Ranks**, a page of its own: type in a rank and see, for example, what Endless Harvest brings at rank 25, what it
  costs to get there from yours, and whether you can pay for it. Below it is a list of all ranks. Search a node, or
  look through the endless ones, those of your class or all classes, and the nodes with a few ranks. `/be ranks` or our
  icon in the window of the skill tree opens it. The values are computed like the tree of the server does it.
- "Show: raids for it" on that page tells how many raids pay for the rank, if it costs Soul Shards or, like Endless
  Harvest, Soul Essence: what each raid pays for its clear on any Torment, without and with your multiplier, how many of
  your characters can still go this week, and how many clears and weeks it takes. What is banked and what your characters
  carry in their runs is taken off. Champion's Standards and contracts in a raid pay extra, that is not counted in. Soul
  Essence is counted at the price of your next Prestige, which goes up with each of the first ones.

</details>

### Characters

`/be chars`

All your characters in one table, so you need no notes: item level, gold, offerings, raids left this week, bags and banks of
each. A search finds any item over all of them, and "Valuables" lists what in there is worth selling.

![All characters in one table, and below it the gear of the one that is selected](docs/characters.png)

<details>
<summary><b>All details</b></summary>

- **For each one:** item level, level, whether it wears its gear (equipped, how many slots are empty, or stripped),
  gold, the bonus of its contracts, the Soul Ashes of its run, the offerings and the raids it has left this week, and a
  note of your own. The line at the top adds up the gold and the offerings. A click on the head of a column sorts by it.
- **Item level:** point at a character in the table to see how it is made up: the item level of every piece, empty
  slots, which count as 0, and the sum.
- **Gear:** below the table is every piece the chosen character wears, with its name, item level and affix.
- **Search:** type the name of an item at the top to see who has it, in the bags and banks of all characters. A click on
  a result shows it there.
- **Valuables:** the button at the top lists what in all these bags and banks would bring more at the auction house than
  at a merchant, the most valuable first, with who has it where. The search narrows it down, a click shows the item
  there.
  - The prices are the lowest ones of your searches and scans, see [Auction house](#auction-house). A large amount rarely sells for that
    much, and for things only one player sells the price can be far too high. Point at an item to see how old the price
    is and what it was over the last days.
  - Gear with an affix counts with the lowest price of anything with this affix. Rare items without a price stand at
    the end. Bound items are left out; the Extended Bank does not tell which gear is bound.
  - What is in the mail or up for auction is not in it.
- **Bags, Bank, Extended Bank, Warband Bank:** every bag beside the others, how many slots are free, and all items in
  them, the best quality first. Point at a bag to see what is in that one: a list of it comes up, and the other items
  below are dimmed. The Warband Bank is the one all characters of the realm share: you see the newest look at it,
  whoever of them took it, and how old it is. Point at an item to read more.
- **Raids:** all raids that are open on the realm, and how many bosses the chosen character can still loot in each: free,
  "9 of 15 left" or done. Point at one to see which bosses are looted. Raids have no ID on Ebonhold: you can join any
  group at any time and loot each boss once a week. All of them are back on Tuesday, 3:00 UTC. "Raids" in the table is
  the number of raids with a boss left to loot, for characters of level 80.
- The game only tells about the character you play. So each one has to be logged in once, and to open the bank once
  for its banks. After that you see what it had at its last logout.
- "Linked friends see this character" is there, too. "Remove character" in the lower right corner takes a
  deleted one off the list.
- All of it stays on your computer.

</details>

### Statistics

`/be stats`

What do you earn in an hour, what does a dungeon bring, and how long did the way to level 80 take? For this character, another
one or all of them together, and for any time you choose.

| View | The question it answers |
| --- | --- |
| Overview | What have I earned, in total and in an hour? |
| Graph, Share, Week | How did it go, what did it come from, and when do I play best? |
| Compare | Which dungeon, portal or Torment is worth my time? |
| Portals, History | What did each of them bring? |
| Leveling, Records | How fast am I, and what was my best? |
| Auctions | What have I made at the auction house, and where do prices go? |
| Raids | Who of my characters can still go where this week? |

<details>
<summary><b>All details</b></summary>

- **Overview**: more than 40 numbers, in total and in an hour, next to what is usual for you. Experience, Soul Ashes with
  your average multiplier, Soul Shards, gold by where it came from and went, kills, bosses, deaths, dungeons, portals,
  contracts, quests, loot and more. "New session" starts to count from zero, to measure one way of playing. The tiles
  at the top show how things went lately; a click opens the graph for it.
- **Graph**: lines for the last 24 or 48 hours, 7, 30 or 90 days, or for your last sessions. One for everything, one for
  each thing you did, or one for each character; in total, in an hour or added up. Point at it for the numbers, click a
  name below it to hide its line. "Style" turns the lines into bars.
- **Share**: what your time and your earnings came from.
- **Week**: at which hours of the week you play and earn the most.
- **Compare**: dungeons, portals, raids, battlegrounds, the open world and contracts side by side. Or every dungeon in
  every Torment, or Torments, days, sessions and characters. In an hour, each time or in total. Click a column to sort by
  it, point at a row for everything else.
- **Portals**: the Demonic Portals by zone, by Torment, or each single one, because some bring more than others. What is
  in the Champion's Cache counts to its portal.
- **History**: every dungeon, raid, portal and contract with its time, what it brought and your multiplier. Your epic loot
  is in it, too. After each dungeon, raid and portal the same comes up as a line in the chat; the checkbox turns
  that off.
- **Leveling**: every run from level 1 on, as a line next to the average of your other runs and the fastest one: how long
  each level took, or how long until you had it.
- **Records**: your best hour, day and dungeon, the fastest clear of every dungeon, and your fastest way to level 80.
- **Auctions**: what you bought and sold at the auction house, item by item: how many, for how much each, your profit,
  and the price now against a week before. Click an item to see below how its price went, next to what you paid and
  got. "Show: every price" lists every item with a known price, also those you never traded.
- **Raids**: what all your characters have looted this week, a line for each character and a column for each raid. A
  check mark means every boss is looted, a number how many of them, a dash none yet. Point at it to see the bosses, or
  at the head of a column to see who can still go; a click shows the character on the page "Characters". Characters
  below level 80 are left out, and each one has to be logged in once. It shows this week only, no earlier ones.

Good to know:

- It counts from the moment you have this version, and only while you play. Time while you are marked as away is left out.
- Soul Ashes and Soul Shards are counted three times on their way: when your run collects them, when they reach your
  account with the contract bonus, by an offering or at the end of the run, and when you spend them in the skill tree. A
  Prestige counts as none of that.
- A visit to the same dungeon goes on if you are back within ten minutes, for example after you died.
- In an hour of portals, the way there counts as well, up to 15 minutes for each. Otherwise a fight of 45 seconds
  would look far too good.
- What a contract brings counts where you turn it in. Its own row says how much of that it was.
- Gold from mail, trades and the shared banks is not earned, so it does not count. What you sold at the auction house
  does, once you take it out of the mail.
- Profit at the auction house is what you got, less the deposits and what the pieces you sold had cost you there. Pieces
  you found or made cost nothing in it. An auction you win with a bid is not counted as bought.
- Prices are the lowest of each day and come in whenever you search or scan. After 30 days the lowest of each week is
  kept, for 90 days in all.

</details>

### Friends

`/be friends` · also beside the friends window of the game

One friends list for all your characters: who is online, on which character and where. Friends who have BetterEbon as well can
link their lists, and then you see each other on every character, new ones included.

<details>
<summary><b>All details</b></summary>

- One friends list for all your characters on a realm. The game keeps one for each character; this one is saved with
  the addon on your computer, and the game's own lists stay as they are.
- Shows who is online. Click a friend to whisper, shift click to invite, right click for more.
- Also beside the friends window of the game: requests to answer, who is online, and who is not. Our icon beside its
  cross, or "Friends list" under Options, turns that off. "Whole list" at its bottom opens the page.
- Type a name, target somebody, or add everybody from the game's own friends list of a character with one click. A
  friend can have several characters and a note.
- The name can be that of a character, or what a friend has as "My name". Whoever is online and called that comes up
  under "Found", with the character they play, and you choose. Names are not unique and anybody can take any, so look at
  the character. This needs BetterEbon 1.19 on both sides and the hidden channel of "New versions" under Options.
- Whoever you add by hand is asked, too, if BetterEbon is there and both of you are online: a window says who has added
  them, with "Accept" and "Decline". Escape closes it for later, the request stays on the page "Friends". Friends added
  from the game's own list are asked only when you click "Link".
- **Link:** once accepted you are linked and see each other on every character, new ones included, with level, class and
  zone. A line in the chat tells when a linked friend comes online, and after your login who is there. Two friends who
  have each other in the list already are linked automatically, without a question.
- Open requests have sections of their own: "Friend requests" are those you can accept or decline, "Sent requests" those
  you have sent, with "Take back". Whoever declines disappears from your list. A friend who is online without BetterEbon
  cannot answer and is a friend without a link.
- **Remove:** you disappear from each other's list, at once or, if your friend is offline, as soon as you meet again.
- "Do not link" in the menu of a right click keeps somebody from being linked automatically. So does
  "End the link".
- Who is online is asked with hidden addon messages: after your login, when you open the page, with "Check who is online",
  and after a loading screen if the last time was more than 5 minutes ago. So a friend who logs off can stay "online" until
  then. Friends in your group need no question.
- **Names:** "My name" at the top of the list is what you want to be called, on all your characters and realms. Linked
  friends see it, and so does whoever you ask. Without one they see the character they have added. "Nickname ..." in the
  menu of a right click is what you call a friend: only you see it, and it goes before the name your friend has chosen.
- **You:** each of your characters is shared by itself once you have logged in with it. "Characters" at the top of the
  list opens the page of that name, where "Linked friends see this character" keeps one to yourself.
- "Others find me by "My name"" can be turned off above the list. While it is on, whoever types exactly that name learns
  which character you play right now, with class and level. A search does not send the name but a number made from it.
- Linked friends get "My name", the names, classes and levels of your characters and your zone. Somebody you ask sees
  "My name" and the character you ask from, with class and level. Your nicknames for others and your notes are never
  sent. BetterEbon also finds out by itself whether the others in your list have you in theirs; the players see
  nothing of it unless they do. The name of your account is never read or sent.
- Friends of the other faction are reached only if the server lets you whisper to them.

</details>

### Messages & Notes

`/be messages` for the side window · "Messages & Notes" in `/be` to change them

For those who take others along, for gold or for free: messages to post with one click, with prices, runs left and timers in
them, and a list of the players with your notes and who has paid.

<details>
<summary><b>All details</b></summary>

- **Messages** go to a chat channel, to your raid or party, or out as a raid warning. These are there from the start: ads for
  Violet Hold and a World Tour, both for gold and for free, the route of the tour, where the entrances are, "Starting in 5
  minutes", "Waiting for 1 more" and a hint about Lifeburn. Change them, delete them or add your own, up to 6 variables in each;
  "Default messages" brings back what is missing.
- **Variables:** anything in curly brackets in a text is one, like `{gold}`, `{minutes}` or `{next raid}`. Write it into the
  text, and it has a box below. What you enter there stands in the chat, so for a price you type `500g`. Its type is text, number,
  runs left, minutes or timer; the last two make "5 minutes" of a 5.
- **Runs left:** `{runs}` needs no typing. It is what you have left of your 10 dungeons this hour: 10 before the first one, 7 after
  three. A number you enter, or set with the mouse wheel, goes first. Empty the box, and it counts by itself again.
- **Timer:** a variable of this type is written as minutes, and a countdown runs on your own screen once you have posted the
  message. A sound and a line across the screen say when the time is up. Only you see it, it goes on over a `/reload`, and the
  cross of its bar stops it. `{minutes}` is one from the start.
- **Fill out before posting:** with this box a click on the message opens a small window first. Enter the values, and Enter posts
  it. A right click opens that window for every message with variables, and so does a click as long as a value is missing, like
  your price in the ads. Without the window the mouse wheel on a button of the side window changes the number.
- "Channel" chooses where the ads go, from the channels you are in. Without a choice it is `world`; the
  server's `/channels` joins it.
- A long text becomes several lines in raid and party, 8 at most. A channel gets one line.
- Each click posts one message once, nothing goes out by itself. After an ad the buttons for the channel rest for 10 seconds.
- **Player Notes:** "Add group" puts everybody on the list who is in your raid or party. A target or a typed name works as well.
  Each has a note, for example "only Naxx", and a button that says "Paid" or "Not paid". Click a name to whisper. Gray names are
  not in your group. Whoever has paid has "Paid" above the head, too, as long as nameplates of other players are on, see
  [Waystones and raids](#waystones-and-raids).
- The list is the same for all your characters and stays until you click "Clear list", which asks before.

</details>

### Info bar

`/be bar` turns it on or off · `/be info` for its values · `/be quick` for its buttons

A thin bar at the upper or lower edge of the screen: Soul Ashes, quests, dungeons of the hour, free raids, FPS and more than
20 other values, in the order you want. The **quick buttons** at its left end open your Toolbelt, your windows, or do things
like resetting your dungeons. It is off at first.

<details>
<summary><b>All details</b></summary>

A thin bar along the upper or lower edge of the screen. It is off at first: `/be bar` or Options turns it on.

- At first it shows frames per second, latency, memory, Soul Ashes and Soul Shards of the run, free Soul Ashes, Artisan
  Souls, Orbs of Lost Memories, contract bonus, offerings, quests, dungeons of the hour, free raids and the length of
  the session.
- "Free Raids" is in how many raids this character can still loot a boss this week, for example 9/11. Point at it for the
  list; a click opens the page "Characters", which has it for all of them. It comes up at level 80.
- "Run Ashes" is what death or an offering would bring you; point at it to see both amounts, for the offering with your
  contract bonus. "Free Ashes" is what your account has banked and the skill tree can spend, the same number as in its
  window. The same goes for Soul Shards.
- More can be added: free Soul Shards, Soul Essence, Marks of Torment, the emblems you show on the backpack, Soul
  Ashes an hour, rerolls, banishes and freezes of the run, open Demonic Portals, BetterEbon friends online, friends
  online from the game's own list of the character, a clock, gold, free bag slots, durability, item level and
  experience, and how many of your mandatory echoes this run has. The portals are hidden inside a dungeon. "Info Bar" in
  the BetterEbon window has a card for each value, in the groups Current run, Skill tree, Echoes, Account and world,
  Friends, Computer, and Character; a right click on the bar opens it. Drag a value along the bar to change the order; a
  colored line shows where it lands. A thin gray line parts values of different groups.
- Point at a value to read more: the gold of all your characters, room in the banks, what this session has brought and
  how much that is in an hour. A click on the memory lists the addons that take the most.
- Everything else makes room for it, wherever you have put it: portrait, minimap and buffs move down, or the action
  bars and the chat move up. In combat the game does not allow that, then it happens right after. While the server's
  Edit Mode is open, the bar is gone from the lower edge, so that the Edit Mode saves the right positions.
- It looks at its values only while it is on the screen.
- **Quick buttons** at its left end: one click for one action. "Quick Buttons" in the BetterEbon window (`/be quick`,
  or a right click on one of them) has a card for each:
  - Toolbelt: your waystones, bank, guild bank, mailbox, auction house, vendor, repair, sell junk, Affix-Anvil and
    forge. Apart from the waystones they are only on the bar if your character owns that part of the server's
    Toolbelt.
  - Windows: BetterEbon, Characters, Statistics, the side window, Hero's Call Board, skill tree, Echoes and Dungeon Finder.
  - Actions: turn "Always on" on or off, load your action bars, reset dungeons, travel to the waystone next to an open Demonic
    Portal, turn AutoHeroBoard on or off, and reload the interface.

  Point at one to read what it does, what a repair costs or what your junk is worth. "Sell junk", "Reset dungeons" and
  "Reload the interface" ask first: the first click makes the icon yellow, a second one does it.

</details>

### Options and colors

`/be options` · `/be colors`

Everything BetterEbon shows or does is a card you turn on or off, with a line that says what it does. "General" has the bars,
the map, the chat and the tooltips, "Windows" has the lists beside other windows, the skill tree and the frames of
your group.

<details>
<summary><b>All details: colors</b></summary>

`/be colors` or "Colors" in the BetterEbon window. Every card turns a mark on or off, and its square chooses the color:
from a list, or any color there is.

- The rings in the skill tree. A node has only one; if several fit, the upper one in the list counts.
- The search in the skill tree: the glow of what was found, the node you picked, the dark background and the pulsing.
- The marks in the server's Echoes window.
- The main color of our windows, the picked Demonic Portal on the world map, what the auction house has too little of, messages that name
  a raid you have picked, who of your group is in the raid already, and who has paid.

</details>

<details>
<summary><b>All details: the notice about new versions</b></summary>

Tells you when a newer version is out, with a button that opens the download page in your browser. An addon
cannot look on the internet, so BetterEbon compares its version with other players who use it: through a hidden
chat channel, your guild and your group. Only the version number is sent. Adding a friend by "My name" asks
in the same channel. The channel uses one of your ten chat channels; turning the notice off under Options leaves it.

</details>

## What goes on by itself

Most of BetterEbon waits for your click. These things do not, once you have started them:

| What | How it starts | How it ends |
| --- | --- | --- |
| [AutoHeroBoard](#autoheroboard) accepts and turns in contracts | you turn it on | `/be toggle` |
| "Auto" of the [contract bar](#contract-bar) searches and leaves dungeons | a click, each time | a click, a declined invitation, and more |
| "Scan prices" at the [auction house](#auction-house), which only reads | a click, each time | a click, or when it is done |
| Spells of your [action bars](#action-bars) go to their button once you learn them, and new ones that are not in the template come off | you put a template on your bars | you uncheck the box beside "Action bars" in the Twink helper |
| ⚠️ [Always on](#always-on) puts new talent points into your build | you turn it on for a character | `/be always` |
| ⚠️ "Auto" of [Match run](#echo-build) picks cards and spends Orbs and rerolls, as many as you allow. It gives up souvenirs and chooses the specialization only with their boxes checked | a click, each time | a click, a step of your own, or a reload |
| ⚠️ [Auto banish](#echo-draws) banishes what comes up often and is not in your build, while that runs | you check it for a character | you uncheck it |
| ⚠️ ["Disenchant all"](#loot-cards) for your loot cards | a click and a question | "Stop", or your bags are full |

⚠️ **At your own risk:** the GMs found these four fine so far, in a first assessment that is not final, see
[Could this count as automation?](#could-this-count-as-automation). Without them every step has a button.

## What leaves your computer

Your statistics, prices, bags and notes stay in the settings file of the addon. Other players get this and nothing else:

| Who | What | Turn it off |
| --- | --- | --- |
| Players who use BetterEbon | your version number, through a hidden chat channel, your guild and your group; and when you look for somebody by "My name", a number made from that name | Options: "New versions" |
| Everybody on your list of friends | a hidden question whether they are online, and whether you are in their list, too | take them off the list |
| Linked friends | your "My name", the names, classes and levels of your characters, and your zone | "End the link", or hide a character on the page "Characters" |
| Somebody you add as a friend | your "My name", and the character you ask from with class and level | |
| Whoever types exactly your "My name" | the character you play, with class and level | "Others find me by "My name"" on the page "Friends" |
| The chat | what you post with a click, and what was reset if you turn on "Reset: tell the group" | |
| Whoever gets a code from you | what you have checked for it; with the action bars your macros with all of their text, with the waystones your notes on them | |

Your nicknames for others, your notes about friends, players and characters, and the name of your account are never sent. More about it under [Friends](#friends).

## Commands

`/be` opens or closes the window, `/betterebon` does the same.

| Quests | |
| --- | --- |
| `/be mats` | Quest Summary; `/be summary` does the same |
| `/be settings` | the rules of AutoHeroBoard |
| `/be list` | its Custom List |
| `/be toggle` | turns AutoHeroBoard on or off |
| `/be board` | the Hero's Call Board |
| `/be abandon` | Mass Abandon |

| Character | |
| --- | --- |
| `/be new` | the setup for a new character: takes over the builds of another one |
| `/be talents` | Talents |
| `/be always` | turns "Always on" for your talents on or off |
| `/be echoes` | Echo Build |
| `/be draws` | Echo Draws |
| `/be affixes` | Affixes: to learn |
| `/be plan` | Affix Plan |
| `/be copy` | Copy Affixes |
| `/be bars` | Action Bars |
| `/be load` | brings your action bars up to date with your template |
| `/be clean` | Clean Up Bags, to sell; `/be sell` does the same |
| `/be destroy` | Clean Up Bags, to destroy |
| `/be breakdown` | Break Down: mill, prospect and disenchant; `/be mill`, `/be prospect` and `/be disenchant` do the same |
| `/be tree` | the skill tree |

| Account | |
| --- | --- |
| `/be chars` | Characters; `/be characters` does the same |
| `/be stats` | Statistics |
| `/be friends` | Friends |
| `/be ranks` | Node Ranks |
| `/be share` | Export; `/be export` does the same |
| `/be import` | Import |
| `/be templates` | Templates: your saved setups |

| Side window | |
| --- | --- |
| `/be side` | shows or hides it for this character |
| `/be twink` | the same, on the tab "Twink" |
| `/be waystones` | the same, on the tab "Waystones"; `/be ways` does the same |
| `/be messages` | the same, on the tab "Messages" |

| Turn on or off | |
| --- | --- |
| `/be bar` | the info bar |
| `/be contract` | the contract bar |
| `/be dungeons` | the bar with the dungeon limit |
| `/be portals` | the bar with the nearest Demonic Portal |
| `/be craft` | the craft list beside the profession window |
| `/be vendor` | the shopping list beside a merchant |
| `/be auction` | the list beside the auction house |
| `/be bank` | the list beside the bank |

| The addon | |
| --- | --- |
| `/be options` | Options |
| `/be colors` | Colors |
| `/be info` | which values are on the info bar |
| `/be quick` | which quick buttons are on it |
| `/be setup` | the setup of the first start |
| `/be update` | the download page |

## Problems and ideas

Open an [issue](https://github.com/b0ykoe/BetterEbon/issues). The version is shown in the lower left corner of every BetterEbon
window.
