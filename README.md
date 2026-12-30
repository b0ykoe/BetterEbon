# BetterEbon

An addon for the World of Warcraft 3.3.5a server **Ebonhold**: automatic Hero's Call Board contracts,
mass quest abandon, shopping and craft lists for your quests, buying and selling at the auction house with a price
history, missing affixes and the tomes of your echo build,
a better skill tree with colors and the values of every rank, one friends list and one overview for all your characters,
the way to the nearest Demonic Portal, statistics with graphs about what you earn, the dungeons you have left this hour
and the raids you have left this week, and an info bar with FPS, latency, Soul Ashes, quests and more.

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
  again, close the bar, decline an invitation, leave the queue, die or have used up the dungeons of the hour.
- "Tier" sets the difficulty of the search: Normal, or any Torment you have unlocked. It is the same setting as in the
  Dungeon Finder. That one asks "Queue at Torment X?" before every search above Normal; the bar answers it for you,
  because the tier stands right beside its button. It can not be changed while you search or while Auto runs.
- The screen tells you when you are in the right dungeon.
- The Spirit Healer's window says on each contract whether the Dungeon Finder can bring its dungeon to you: "In finder",
  "From level 22", "Up to level 30", "Locked" or "Not in finder". Point at it, or at the bar, for the reason. So you
  know before you take it.
- Want to stay in another one? A second button accepts its board contracts anyway, for this visit.
- Drag the bar where you like. Its cross closes it for this visit or this contract, `/be contract` turns it on
  or off.

### Dungeon limit

From level 80 on, the server lets your account do ten dungeons in any hour. Raids do not count.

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

### Demonic Portals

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

### Mass Abandon

- Checkboxes for every quest and for whole areas, right in the quest log, in the Hero's Call Board and in
  the BetterEbon window. All three share one selection.
- Quick selection of all quests, unfinished quests or contracts.
- The confirmation lists the quests by name.

### Quest Summary

- Adds up every material your quests need and subtracts what is in your bags and banks: your own bank, the Extended
  Bank and the Warband Bank.
- "Take out of the bank" lists what you need and have, but not in your bags: how many to take, and out of which bank.
- The same list comes up beside your bank. A click on a row takes that out.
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

### Auction house

A list beside the auction house with five pages: "Quests" is the Quest Summary, "Affixes" and "Echoes" are described
below, and two more buy and sell. Its cross, our icon beside the cross of the auction house, or Options turns it off.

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

### Shopping list at merchants

- Comes up beside a merchant who sells something your quests or your wishlist still need, and only then.
- Every row says how many you miss and what they cost. One click buys them, each item with a click of its own.
- Only things sold for money are on it. What is in your bags or banks already is not bought again.
- Its cross, our icon in the merchant's window, `/be vendor` or Options turns it off.

### Craft list

- Sits beside the profession window and lists what your quests still want crafted, from all professions. What is in your
  bags or banks already is not crafted again. The sources are those of the Quest Summary.
- A click crafts as many as are missing, or as your materials are enough for. For another profession, the first click
  opens it and selects the recipe, the second one crafts.
- Materials you craft yourself have rows of their own, see "Craft chains" of the Quest Summary. What the quests want and is
  cheaper to buy ready made is not listed; the heading says how many items that are.
- Every row says whether you have the materials: "ready", "only 4", "in your bank", "parts first" if all it lacks can be
  crafted, or "no materials". Point at it for the details.
- "Craft for quests", a button in the profession window, crafts the next item for your quests in this profession, the
  materials for it first. It says before what and how many.
- Your wishlist below it is for whatever you craft often: select a recipe, set the number beside "Create" and click "Add
  selected recipe". A click crafts that many. Every character has its own.
- The search finds recipes of any profession, learned or not, by name or profession. Weapons, armor, gems, glyphs and
  most enchantments are found once you have opened their profession since the login.
- A search result, a right click on anything in the list, or "Its materials" for the selected recipe shows what it
  needs: how many you have, what is in your bank, which of your other characters have some, what a vendor sells, and
  what the rest costs in the auction house. Set how many you want there, and put it on your wishlist or take it off.
- A click on a material gets what is missing: out of the bank, from the merchant or in the auction house. A right click
  shows how to craft it, if somebody can.
- One click crafts one recipe, nothing starts by itself. In combat the list does not change until the fight is over.
- `/be craft` or Options turns the list and the button off.

### Affixes

- Lists every affix you have not learned yet, by kind. Search it by name or effect, and leave out what
  only other classes can use.
- Choose the rank you want, for example only V, or III or better.
- One click searches the auction house for items with the affix, a right click for all of its ranks. The
  list also sits beside the auction house window.
- Remembers the lowest buyout and adds the cost of extracting the affix.
- Missing affixes on your wishlist (see Affix Plan) come first, in the rank a pasted list asks for.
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
- "Change build" lets you vary it: the list then shows every echo of your class with a search. A click wants one more
  stack of an echo, a right click one less, with Shift 5 at once. Every quality has a row of its own. A right click on an
  echo in the normal list takes you straight to it.
- The changed build is what counts from then on, for the list, the marks, "Match run" and "Echo Draws": what you take out
  is wrong for your run and goes first, what you add is missing. "Undo changes" brings the pasted build back. Your changes
  stay saved with its code, so they are there again when you paste the same one later.
- "Still locked" lists the echoes that can not be offered to you before you learn their Tome of Echo, with who
  drops the tome. One click searches the auction house, and the lowest buyout is remembered. The list also sits
  beside the auction house window.
- Shows which of these tomes are already in your bags or bank, which learned ones you have disabled, and which
  echoes your class can not get.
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
- It is always one Orb and one step for each click. Permanent echoes are left alone.
- "Auto", on the bar that comes up with "Match run", does these steps by itself: it takes what your build needs, then
  upgrades, redraws other choices, and forgets what is wrong or overflow. "Orbs" and "Rerolls" beside it say how many it
  may spend each time you start it. While it runs, the bar counts its hits: the cards it took because your build needs
  them or as an upgrade. It leaves a souvenir and the choice of your specialization to you, and a choice where
  nothing fits once it may not redraw any more. It stops when the build is complete, when the Orbs you allowed are spent
  at level 80, or when you take a step yourself or change the build, and it is off after a reload.
- The rules of the server forbid automation, and nobody has said yet that "Auto" is allowed. Use it at your own risk.
- Each character has its own build. It stays saved, so there is no need to paste it again after a relog.

### Echo Draws

Which echoes keep coming up? `/be draws` or "Echo Draws" in the BetterEbon window counts every card you are offered, so
you know what is worth a banish.

- The table says for each echo how often you were offered it, once in how many choices, in which qualities, what your
  build makes of it, and whether you have banished it. A click on the head of a column sorts by it.
- "Best to banish" names the three that came up most and are not in your build. It needs a build on the page "Echo
  Build". "Show" lists only what is in the build, not in it, or banished.
- "Count" switches between this run and all runs of the character. It begins with the first choice after you have
  installed this version; earlier ones are not known.
- Point at the server's "Banish" button on a card to see the numbers of that echo right there.
- Cards from levels, rerolls and Orbs count, and the one that comes for a banished one. A frozen card that comes back and
  a souvenir do not.
- The server does not say whether a banish takes every quality of an echo, so the qualities are listed one by one.
- It only counts. Nothing is banished without you.

### Friends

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
  can not answer and is a friend without a link.
- **Remove:** you disappear from each other's list, at once or, if your friend is offline, as soon as you meet again.
- "Do not link" in the menu of a right click keeps somebody from being linked automatically. So does
  "End the link".
- Who is online is asked with hidden addon messages: after your login, when you open the page, with "Look again", and
  after a loading screen if the last time was more than 5 minutes ago. So a friend who logs off can stay "online" until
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

### Characters

`/be chars` or "Characters" in the BetterEbon window shows all your characters in one table, so you need no notes.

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
  - The prices are the lowest ones of your searches and scans, see "Auction house". A large amount rarely sells for that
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
- "Linked friends see this character" is there, too. "Remove character" takes a deleted one off the list.
- All of it stays on your computer.

### Info bar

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
  experience. The portals are hidden inside a dungeon. "Info Bar" in the BetterEbon window has a card for each value,
  in the groups Current run, Skill tree, Echoes, Account and world, Friends, Computer, and Character; a right click on
  the bar opens it. Drag a value along the bar to change the order; a colored line shows where it lands. A thin gray
  line parts values of different groups.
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
  - Windows: BetterEbon, Characters, Statistics, Hero's Call Board, skill tree, Echoes and Dungeon Finder.
  - Actions: reset dungeons, travel to the waystone next to an open Demonic Portal, turn AutoHeroBoard on or off, and
    reload the interface.

  Point at one to read what it does, what a repair costs or what your junk is worth. "Sell junk", "Reset dungeons" and
  "Reload the interface" ask first: the first click makes the icon yellow, a second one does it.

### Statistics

What do you earn in an hour, what does a dungeon bring, and how long did the way to level 80 take? `/be stats` or
"Statistics" in the BetterEbon window shows it. Choose at the top whether it is about this character, another one or all
of them together, and about which time.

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

### Skill tree

- The search reads names **and** descriptions. `"quotes"` find an exact phrase.
- Result list with cost and rank. A click flies to the node, Enter steps through the results.
- Filters: learned or not, what you can learn now, currency, and only what stays when you Prestige.
- Sort by: best match, what you can learn now, cheapest or most expensive first, or name.
- Rings mark what you want to see: nodes you can learn now, have not finished or have learned, that stay when you
  Prestige, or that cost Soul Shards, Soul Essence or Artisan Soul. Turn them on and off on the page "Colors".
- Mark nodes yourself: right click one in the results of the search.
- The tooltip of a node says what its next ranks bring and what they cost. The one of a class says how many Soul Ashes
  it still needs for level 90.
- **Node Ranks**, a page of its own: type in a rank and see, for example, what Endless Harvest brings at rank 25, what it
  costs to get there from yours, and whether you can pay for it. Below it is a list of all ranks. Search a node, or
  look through the endless ones, those of your class or all classes, and the nodes with a few ranks. `/be ranks` or our
  icon in the window of the skill tree opens it. The values are computed like the tree of the server does it.

### Colors

`/be colors` or "Colors" in the BetterEbon window. Every card turns a mark on or off, and its square chooses the color:
from a list, or any color there is.

- The rings in the skill tree. A node has only one; if several fit, the upper one in the list counts.
- The search in the skill tree: the glow of what was found, the node you picked, the dark background and the pulsing.
- The marks in the server's Echoes window.
- The main color of our windows, the picked Demonic Portal on the world map, and what the auction house has too little of.

### Update notice

Tells you when a newer version is out, with a button that opens the download page in your browser. An addon
cannot look on the internet, so BetterEbon compares its version with other players who use it: through a hidden
chat channel, your guild and your group. Only the version number is sent. Adding a friend by "My name" asks
in the same channel. The channel uses one of your ten chat channels; turning the notice off under Options leaves it.

## Installation

1. Download `BetterEbon-x.y.z.zip` from the
   [latest release](https://github.com/b0ykoe/BetterEbon/releases/latest).
2. Extract it into `Interface\AddOns` of your Ebonhold folder. The result is
   `Interface\AddOns\BetterEbon\BetterEbon.toc`.
3. Start the game. The first time on an account a setup comes up and asks what you want to see. Close it if you like, then
   everything stays as it is, and `/be setup` opens it again.

To update, overwrite the folder. Your settings are kept.

With Git, clone the repository into `Interface\AddOns` and update with `git pull`:

```
git clone https://github.com/b0ykoe/BetterEbon.git
```

BetterEbon needs nothing but the Ebonhold client. Do not run it together with EbonAPI's AutoCallboard:
both would accept contracts.

## Usage

Click the minimap button, or type `/be`, for the BetterEbon window. Its pages are at the left side, and each says at its
top what it is for. "Options" is the first one: there you turn the bars, the lists beside other windows, the marks on the
map and the lines in the chat on or off, each with a line that says what it does. The gear at the top of every window,
list and bar leads there, too.

A right click on the minimap button opens a small menu, a shift click turns AutoHeroBoard on or off, and you can drag it.

The same icon is beside the cross of every window BetterEbon adds something to: auction house, merchant, bank, profession
window, Call Board, Enchanted Anvil, Echoes, skill tree and friends. A click shows or hides our list there, or opens the
page that belongs to it.

Tooltips say in green what a click does.

| Command | Opens |
| --- | --- |
| `/be` | the BetterEbon window, or closes it |
| `/be settings` | AutoHeroBoard |
| `/be list` | Custom List |
| `/be contract` | turns the contract bar on or off |
| `/be dungeons` | turns the dungeon limit on or off |
| `/be portals` | turns the bar with the nearest Demonic Portal on or off |
| `/be abandon` | Mass Abandon |
| `/be mats` | Quest Summary |
| `/be craft` | turns the craft list beside the profession window on or off |
| `/be vendor` | turns the shopping list at merchants on or off |
| `/be bank` | turns the list at the bank on or off |
| `/be affixes` | Affixes |
| `/be plan` | Affix Plan |
| `/be copy` | Copy Affixes |
| `/be echoes` | Echo Build |
| `/be draws` | Echo Draws |
| `/be ranks` | Node Ranks |
| `/be friends` | Friends |
| `/be chars` | Characters |
| `/be stats` | Statistics |
| `/be bar` | turns the info bar on or off |
| `/be info` | Info Bar: what it shows |
| `/be quick` | Quick Buttons: which icons are on the info bar |
| `/be setup` | the setup of the first start |
| `/be options` | Options: bars, lists, map, chat, tooltips and skill tree |
| `/be colors` | Colors: what is marked, and in which color |
| `/be board` | the Hero's Call Board |
| `/be tree` | the skill tree |
| `/be toggle` | turns AutoHeroBoard on or off |
| `/be update` | the download page |

## Problems and ideas

Open an [issue](https://github.com/b0ykoe/BetterEbon/issues). The version is shown in the lower left corner
of every BetterEbon window.
