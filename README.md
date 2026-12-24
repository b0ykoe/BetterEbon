# BetterEbon

An addon for the World of Warcraft 3.3.5a server **Ebonhold**: automatic Hero's Call Board contracts,
mass quest abandon, a shopping list for your quests and a better skill tree search.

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

### Skill tree

- The search reads names **and** descriptions. `"quotes"` find an exact phrase.
- Result list with cost and rank. A click flies to the node, Enter steps through the results.
- Filters: learned or not, currency, and only what stays when you Prestige.
- Nodes that stay when you Prestige have a turquoise ring, and a star in the search.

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
| `/be options` | skill tree and other options |
| `/be board` | the Hero's Call Board |
| `/be tree` | the skill tree |
| `/be toggle` | turns AutoHeroBoard on or off |
| `/be update` | the download page |

## Problems and ideas

Open an [issue](https://github.com/b0ykoe/BetterEbon/issues). The version is shown in the lower left corner
of every BetterEbon window.
