# BetterEbon

An addon for the World of Warcraft 3.3.5a server **Ebonhold**: automatic Hero's Call Board contracts,
mass quest abandon, shopping lists for your quests and missing affixes, and a better skill tree search.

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
- Contracts that cost gold are never touched.

The server accepts and turns in contracts only next to a Hero's Call Board, or anywhere once you own the
Toolbelt's Call Board.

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

### Skill tree

- The search reads names **and** descriptions. `"quotes"` find an exact phrase.
- Result list with cost and rank. A click flies to the node, Enter steps through the results.
- Filters: learned or not, currency, and only what stays when you Prestige.
- Nodes that stay when you Prestige have a turquoise ring, and a star in the search.
- The tooltip of a node with several ranks says what it still costs until it is maxed.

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
| `/be abandon` | Mass Abandon |
| `/be mats` | Quest Summary |
| `/be affixes` | Affixes |
| `/be plan` | Affix Plan |
| `/be options` | skill tree and other options |
| `/be board` | the Hero's Call Board |
| `/be tree` | the skill tree |
| `/be toggle` | turns AutoHeroBoard on or off |
| `/be update` | the download page |

## Problems and ideas

Open an [issue](https://github.com/b0ykoe/BetterEbon/issues). The version is shown in the lower left corner
of every BetterEbon window.
