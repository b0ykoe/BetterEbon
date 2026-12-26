# BetterEbon

An addon for the World of Warcraft 3.3.5a server **Ebonhold**: automatic Hero's Call Board contracts,
mass quest abandon, shopping lists for your quests, missing affixes and the tomes of your echo build, and a
better skill tree search.

It is event driven and does its longer work in small steps, so it does not cost you frames.

**[Download the latest version](https://github.com/b0ykoe/BetterEbon/releases/latest)** ·
[Changelog](CHANGELOG.md)

## Features

### AutoHeroBoard

Accepts and turns in Hero's Call Board contracts for you. It is off until you turn it on.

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
  are left alone, and those of the right one are accepted at once. See the contract bar below.
- Contracts that cost gold are never touched.

The server accepts and turns in contracts only next to a Hero's Call Board, or anywhere once you own the
Toolbelt's Call Board.

### Contract bar

For a Spirit Healer's contract like "Kill every boss of Maraudon", while the Dungeon Finder only knows random
dungeons.

- A small bar has the next step on one button: "Search" outside, "Enter" for the invitation, "Leave" in another
  dungeon.
- "Auto" searches and leaves by itself until you are in the right dungeon. The invitation still needs your click on
  "Enter", the game does not let an addon answer it. Auto is off until you click it, and stops when you click it
  again, close the bar, decline an invitation, leave the queue or die.
- The screen tells you when you are in the right dungeon.
- The Spirit Healer's window says on each contract whether the Dungeon Finder can bring its dungeon to you: "In finder",
  "From level 22", "Up to level 30", "Locked" or "Not in finder". Point at it, or at the bar, for the reason. So you
  know before you take it.
- Want to stay in another one? A second button accepts its board contracts anyway, for this visit.
- Drag the bar where you like. Its cross closes it for this visit or this contract, `/be contract` turns it on
  or off.

### Mass Abandon

- Checkboxes for every quest and for whole areas, right in the quest log, in the Hero's Call Board and in
  the BetterEbon window. All three share one selection.
- Quick selection of all quests, unfinished quests or contracts.
- The confirmation lists the quests by name.

### Quest Summary

- Adds up every material your quests need and subtracts what is in your bags and bank.
- Counts contracts up to their daily limit, for example 2x 10.
- Can include contracts you have not accepted yet, to shop ahead.
- One click on an item searches the auction house. The list also sits beside the auction house window.
- Remembers the lowest buyout of every item you searched, and tells whether crafting or buying is cheaper.

### Affixes

- Lists every affix you have not learned yet, by kind. Search it by name or effect, and leave out what
  only other classes can use.
- Choose the rank you want, for example only V, or III or better.
- One click searches the auction house for items with the affix, a right click for all of its ranks. The
  list also sits beside the auction house window.
- Remembers the lowest buyout and adds the cost of extracting the affix.
- Missing affixes on your wishlist (see Affix Plan) come first.
- Shows which missing affixes are already in your bags. The bank and the mailbox are not looked at.

### Affix Plan

- Shows the affix on every piece you wear, and all affixes you have learned.
- Rates every affix for your class, specialization and role. The role follows your talents, or you choose
  damage, tank or healing. The ratings are an estimate made from what the affixes do, not measured.
- Not every slot takes every affix: the plan spreads yours so that they do the most for you, counts an affix
  on a two-handed weapon twice, and names the pieces that stay free and the affixes that find no place.
- "Worth getting" lists the affixes to learn next, the best first, with the piece each one is for and its
  price. A click searches the auction house, a shift click for all ranks, a right click takes one off.
- What you wear stays unless something clearly better fits. The rest is listed with the cost of engraving it.
- "Engrave now" engraves the whole plan, or a single piece, while you wear it. It asks first and names every
  step and the cost. The server needs you next to an Enchanted Anvil, unless you own the Toolbelt's Portable
  Affix-Anvil.
- A wishlist for what your build needs: search any affix of your class by name or effect, or browse all of
  them, and click it. It gets its place first, learned or not, however it is rated. The list shows which
  wishes you wear, which are still to be engraved or to get, and which find no piece.
- Right click leaves an affix out of the plan. That and the wishlist are kept for each character.

### Copy Affixes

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

### Echo Build

- Paste an echo build: the in-game code (`EBH1:...`) or the link of the website's Echo Builder.
- "Still locked" lists the echoes that can not be offered to you before you learn their Tome of Echo, with who
  drops the tome. One click searches the auction house, and the lowest buyout is remembered. The list also sits
  beside the auction house window.
- Shows which of these tomes are already in your bags or bank, which learned ones you have disabled, and which
  echoes your class can not get.
- Compares your current run with the build: what is still missing and what is too many. The quality makes no
  difference, a common Swift Step does for a rare one; the list only notes how many are of a lower or higher
  quality than in the build.
- The server's Echoes window shows it, too: a green check on the echoes that fit your build, a red cross on those
  that can go, and "-2" where you have two stacks too many. Point at one for the details.
- With a build in place, every card of an echo choice has a button above it. "Take it (2 / 5)" marks a card the
  build still needs. "Upgrade available" marks one you have enough of, but in a lower quality, say common while the
  card is uncommon. "Overflow (6 / 5)" stands above one of your build you have enough of already, when it is no
  upgrade either. If the build needs none of them, the other buttons redraw the choice: with a reroll of the run,
  or with one Orb if an Orb has brought the choice.
- "Match run" turns echoes that are too many into new choices: a small window names one, and a click lets an Orb of
  Lost Memories forget it. It steps aside for the cards and comes back after them, until you close it.
- It is always one Orb and one step for each click, nothing happens without one. Permanent echoes are left alone.
- Each character has its own build. It stays saved, so there is no need to paste it again after a relog.

### Skill tree

- The search reads names **and** descriptions. `"quotes"` find an exact phrase.
- Result list with cost and rank. A click flies to the node, Enter steps through the results.
- Filters: learned or not, currency, and only what stays when you Prestige.
- Nodes that stay when you Prestige have a turquoise ring, and a star in the search.
- The tooltip of a node with several ranks says what it still costs until it is maxed.
- The tooltip of a class says how many Soul Ashes it still needs for level 90.

### Update notice

Tells you when a newer version is out, with a button that opens the download page in your browser. An addon
cannot look on the internet, so BetterEbon compares its version with other players who use it: through a hidden
chat channel, your guild and your group. Only the version number is sent. The channel uses one of your ten
chat channels; turning the notice off under Options leaves it.

## Installation

1. Download `BetterEbon-x.y.z.zip` from the
   [latest release](https://github.com/b0ykoe/BetterEbon/releases/latest).
2. Extract it into `Interface\AddOns` of your Ebonhold folder. The result is
   `Interface\AddOns\BetterEbon\BetterEbon.toc`.
3. Start the game.

To update, overwrite the folder. Your settings are kept.

With Git, clone the repository into `Interface\AddOns` and update with `git pull`:

```
git clone https://github.com/b0ykoe/BetterEbon.git
```

BetterEbon needs nothing but the Ebonhold client. Do not run it together with EbonAPI's AutoCallboard:
both would accept contracts.

## Usage

Left click the minimap button for the menu, right click it to turn AutoHeroBoard on or off.

| Command | Opens |
| --- | --- |
| `/be` | the BetterEbon window, or closes it |
| `/be settings` | Hero Board settings |
| `/be list` | Custom List |
| `/be contract` | the contract bar, or turns it off |
| `/be abandon` | Mass Abandon |
| `/be mats` | Quest Summary |
| `/be affixes` | Affixes |
| `/be plan` | Affix Plan |
| `/be copy` | Copy Affixes |
| `/be echoes` | Echo Build |
| `/be options` | skill tree and other options |
| `/be board` | the Hero's Call Board |
| `/be tree` | the skill tree |
| `/be toggle` | turns AutoHeroBoard on or off |
| `/be update` | the download page |

## Problems and ideas

Open an [issue](https://github.com/b0ykoe/BetterEbon/issues). The version is shown in the lower left corner
of every BetterEbon window.
