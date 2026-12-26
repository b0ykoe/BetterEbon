# BetterEbon - notes for agents

World of Warcraft 3.3.5a addon (Interface 30300, Lua 5.1) for the Ebonhold server. The repository root
is the addon folder itself: `Interface/AddOns/BetterEbon`. It builds on the server's own UI addon
`ProjectEbonhold` and has no other dependency.

## Rules

- Everything in the addon, the changelog and the releases is written in English.
- No lag. Nothing polls: work starts from a game event or a click. Use the helpers in `Core.lua`:
  `BE.On` for events, `BE.Once` / `BE.After` for timers, `BE.Work` for anything long.
- The maintainer tests in game. Do not build or run local tests; say that a change is untested.
- `/reload` is enough to load changed and new files.
- The rules of the server forbid bots, scripts and automation (project-ebonhold.com/rules). The maintainer has
  stated (2026-12-26) that Ebonhold allows the auto mode of the contract bar (`ContractRun.lua`): searching in the
  Dungeon Finder and leaving a wrong dungeon by itself. That covers nothing else. Whatever spends or destroys
  something of the player needs a click for each step and says before what it will do.
- `ReferenceAddons/` holds other people's addons. Read them, never change, commit or ship them.
- `Recipes.lua` is generated from the client's data. Do not edit it by hand.
- Never commit personal data, local paths or files from `.claude/`.

## Files

| File | Content |
| --- | --- |
| `Core.lua` | version, saved settings and their defaults, events, timers, worker |
| `UI.lua` | widgets, lists, pages, windows |
| `UpdateCheck.lua` | notice about new versions |
| `QuestLog.lua` | reading and abandoning quests |
| `HeroBoard.lua` | AutoHeroBoard: what to accept and turn in next |
| `ContractRun.lua` | the Spirit Healer's contract: which dungeon it is for, whether the Dungeon Finder can bring it, and the bar that searches, enters and leaves again, by click or with its auto mode |
| `MassAbandon.lua` | Mass Abandon page and the checkboxes in the quest log |
| `Recipes.lua` | generated: what crafted items are made of |
| `QuestSummary.lua` | materials, auction house search and prices |
| `Affixes.lua` | affixes still to be learned; uses the auction house part of `QuestSummary.lua` |
| `AffixWorth.lua` | how much each affix is worth to each class, specialization and role; our own estimate |
| `AffixPlan.lua` | which worn piece should carry which learned affix, and engraving it |
| `AffixCopy.lua` | copies of the learned affixes to trade: how many items they require, and engraving them on spare gear, one click for each |
| `EchoBuild.lua` | compares the current run with a pasted echo build, and lists the tomes it still needs; uses the auction house part of `QuestSummary.lua` |
| `EchoMatch.lua` | brings the run closer to the build, one click for each step: buttons above the cards of an echo choice, and a window that forgets echoes with Orbs |
| `EchoMarks.lua` | marks in the server's Echoes window: which echoes of the run fit the build and which can go |
| `SkillTree.lua` | skill tree search |
| `BoardDock.lua` | pages inside the Hero's Call Board |
| `Panel.lua` | `/be` window, minimap button and menu, slash commands |

A new Lua file has to be added to `BetterEbon.toc` as well.

## Changelog

`CHANGELOG.md`, in English, newest version first. Every change a player notices gets a line under
`Added`, `Changed` or `Fixed`, written for players and not for developers.

## Readme

`README.md`, in English, tells players what the addon can do. Keep it up to date: a new, changed or removed
feature, setting or slash command changes the readme in the same commit. It describes the current state;
what is new in a version belongs in the changelog.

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
