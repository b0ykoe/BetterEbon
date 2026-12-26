# Changelog

All notable changes to BetterEbon. The newest version comes first; the section of a version is also
the text of its GitHub release.

## 1.13.0 - 2026-12-26

### Added
- Affix Plan: a wishlist for what your build needs. Search any affix of your class by name or effect, or
  browse all of them, and click it: it gets its place in the plan first, learned or not, however it is
  rated. The list at the top shows which wishes you wear, which are still to be engraved, which you have to
  get and where they go, and which find no piece.
- Affixes: missing affixes on your wishlist come first, also beside the auction house.

### Changed
- Affix Plan: the stars are the wishlist now. Those you have given stay.
- Affix Plan: "Clear marks" asks first.

## 1.12.0 - 2026-12-25

### Added
- Skill tree: the tooltip of a node with several ranks says what all the missing ranks cost together, e.g.
  "Soul Ashes until maxed". Green when you can afford it. Endless nodes have no last rank and do not show it.

## 1.11.0 - 2026-12-25

### Added
- Affix Plan: "Engrave now" engraves the whole plan, and every piece has a button of its own. Nothing has
  to be taken off. It asks first, names every step and the cost, and warns when an affix you have not
  learned would be lost. Needs an Enchanted Anvil next to you, or the Toolbelt's Portable Affix-Anvil.
- Affix Plan: "Worth getting" lists the affixes you should learn next, the best first, with the piece each
  one is for and its price. A click searches the auction house, a shift click for all of its ranks, and a
  right click takes one off the list.
- Affix Plan: every affix is rated for your class, specialization and role; point at one to see its rating.
  The role follows your talents, or choose damage, tank or healing yourself. The ratings are an estimate
  made from what the affixes do, not measured.

### Changed
- Affix Plan: the most useful affixes get a piece first, no longer the highest ranks. Affixes that do
  nothing for your role are left aside unless you give them a star.
- Affix Plan: knows that an affix counts twice on a two-handed weapon and puts a strong one there.
- Affix Plan: does not ask you to engrave a piece anew for a small gain.

## 1.10.0 - 2026-12-25

### Added
- Affixes: a list of every affix you have not learned yet, by kind, with search and a filter for your
  class. Choose the rank you want: an affix stays on the list until you know that rank or a higher one.
- Affixes: a click searches the auction house for the affix, a right click for all of its ranks. The
  lowest buyout is remembered, and the list adds up what buying and extracting would cost.
- Affixes: items in your bags that teach you a missing affix are listed first, so you do not buy it twice.
- Affix Plan: the affix on every piece you wear, and which piece should carry which of your affixes so
  that as many as possible fit. It knows which kinds each slot takes, keeps what can stay where it is and
  shows what to engrave and what that costs.
- Affix Plan: a star gives an affix its place first, a right click leaves it out. Kept per character.
- `/be affixes`, `/be plan` and two new entries in the minimap menu.

### Changed
- The BetterEbon window is a little wider.
- The list beside the auction house has two pages, Quest Summary and Affixes. Its button is now called
  BetterEbon.

## 1.9.0 - 2026-12-24

### Added
- The notice about new versions comes with a window and a button that opens the download page in your
  browser. It comes up once for each new version. `/be update` and a click on the version in the lower
  left corner of any window open it too.

### Changed
- New versions are found through a hidden chat channel of all BetterEbon users, not only through guild
  and group. Only the version number is sent. Turning the notice off under Options leaves the channel.

## 1.8.0 - 2026-12-24

### Added
- Skill tree: nodes that stay when you Prestige have a turquoise ring. Can be turned off under Options.
- Skill tree search: hits that stay have a star and glow turquoise instead of gold, and "Only what
  stays" hides all others.

## 1.7.0 - 2026-12-24

First public release.

### Added
- Notice about new versions: BetterEbon compares its version with guild and group members who use it
  and tells you once when a newer one is out. `/be update` shows the download link. Can be turned off
  under Options.

## 1.6.0 - 2026-12-24

### Added
- Hero Board: open world contracts can be limited to those within 200 to 1500 yards of you, the
  nearest first. More are accepted as you move through the zone.
- Quest Summary: "Show mats" and "Show finished items".
- Quest Summary: amounts up to the daily limit, e.g. 2x 10 for a contract you can turn in twice.
- Quest Summary: remembers the lowest buyout of every item you search at the auction house, shows it
  with its age, adds up what is missing and tells whether crafting or buying is cheaper.

### Changed
- Open world contracts are accepted within 400 yards by default. Set "Which ones" to "the whole zone"
  for the old behavior.

## 1.5.0 - 2026-12-24

### Added
- Quest Summary: every material your quests need, with what you already have in bags and bank. A click
  on an item searches the auction house for it.
- The same list beside the auction house.

## 1.4.0 - 2026-12-24

### Added
- Mass Abandon in the quest log and in the Hero's Call Board, with one shared selection.
- The confirmation lists the quests by name.

### Fixed
- Pages opened in the Hero's Call Board could be empty and covered its buttons.

## 1.3.0 - 2026-12-24

### Added
- `/be` opens a large window with every page; the small menu stays at the minimap button.
- The version is shown in every window.
- Custom List: search for daily, weekly or once.

## 1.2.0 - 2026-12-24

### Added
- Skill tree: filter by currency.
- Custom List: search and filter by reward.

### Changed
- Skill tree: stronger highlight for hits.

### Fixed
- Skill tree: results show the currency a node really costs.

## 1.1.0 - 2026-12-24

### Added
- Settings and Custom List inside the Hero's Call Board, with checkboxes on every contract and area.
- Mass Abandon: one checkbox for a whole area.
- Small menu at the minimap button.

### Fixed
- The skill tree was empty when it was opened for the first time.

## 1.0.0 - 2026-12-24

### Added
- AutoHeroBoard: accepts and turns in contracts for the current instance, the current area or a list
  of your own.
- Mass Abandon: check quests and abandon them together.
- Skill tree search that also reads the descriptions.
