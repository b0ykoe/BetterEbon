# Changelog

All notable changes to BetterEbon. The newest version comes first; the section of a version is also
the text of its GitHub release.

## 1.39.0 - 2027-01-02

### Added
- Action bars: a template has versions now. Each character gets the newest one. With "Version" on the page "Action Bars" a character
  can keep an older one instead, until you choose something else. The last 10 versions are kept.
- Action bars: when there is a new version of the template on your bars, the Twink helper says so, and "Load" puts it there after a
  question.
- Echo Draws: all your characters of a class share their numbers. "Count" has "all characters of this class" for that, and what you
  have counted so far is in it.

### Changed
- Export / Import: "Update template" makes a new version of its action bars, and loading it on another character no longer adds
  "Name 2", "Name 3" and so on. Those you have from before become versions of the first, in the order they were made.
- Action bars: "Save my bars" with the name of a template you have adds a version and keeps the old one. Before, it replaced it.
- "Auto banish" and "Best to banish" go by the numbers of all your characters of the class, so a new character begins with a full list.
  Whether "Auto banish" is on and how long its list is stays with each character. Echo numbers from a code count for the whole class,
  and numbers of your own characters never count twice.
- Messages: the message "Route" now ends with MC -> Gruul -> Mag -> Obsidian Sanctum. If yours still ends with "Gruul -> Obsidian
  Sanctum -> Mag", these two are swapped once; the rest of it stays as you wrote it.

## 1.38.0 - 2027-01-02

### Added
- Side window, tab "Raids": "Announce next raid with dangers" writes to your group which raid comes next and what is dangerous there,
  for example "Next raid: The Eye of Eternity. Careful: Malygos can oneshot you, please use Divine Shield or Last Resort". It goes by
  the order you have named as the leader, or by the raid you have announced last. A right click on "Announce" does the same for any
  raid.
- The page "Waystones", tab "Raids": with "Dangers of" you write what is dangerous in each raid. Only The Eye of Eternity has a text
  from the start.

## 1.37.1 - 2027-01-02

### Changed
- Raids: "Announce" makes its raid the next one in the order of the evening as well.

### Fixed
- Raids: the list takes over the order of a route with an "or" in it that is not about raids, like "Maly (use Divine Shield or Last
  Resort) -> Nax -> Kara". Before, the list stayed as it was, also for the message "Route" that is there from the start.
- Raids: a message that explains where the raids are, like "Entrances", no longer changes that order.

## 1.37.0 - 2027-01-01

### Added
- Raids: "Announce" behind each raid writes to your group which one is next, for example "Next raid: Molten Core". It is a raid warning
  if you may write one. The page "Waystones", tab "Raids", has a box for the text and one to use the normal chat instead.
- Side window, tab "Raids": as long as you are in a group, it shows who is in the raid or dungeon already, for example "7 of 10 in
  Molten Core", and for everybody else where they are or that they are offline. The name of whoever is in lights up, in a color you
  can choose. Once the last one comes in, your screen says so.
- The party and raid frames glow for whoever is in already, also without the side window. The light goes out in a fight, and ten
  seconds after everybody is in. "Light up who is in" under "Options", on the tab "Windows", turns it off. Turn it on
  again in a group, and all of them glow for a moment to show you how.
- Each player there has a box for "Paid" and one for a note. They are the same as on the page "Messages & Notes". Click a name to
  whisper.
- "Paid" stands above the head of whoever you have marked as paid. Nameplates of other players have to be on for it: Shift + V, unless
  you have another key for that. "Options", tab "Windows", turns it off, and the tab "Colors" has its color.
- "Announce missing" beside that writes the names of those who are still missing to your group.
- Side window: drag its lower edge, or its lower right corner down, to make it longer, so that more raids, players or setups fit in.
  Each tab keeps its own length.

### Changed
- Side window: its lower right corner only makes everything larger or smaller when you drag it to the side.

## 1.36.1 - 2027-01-01

### Fixed
- The setup for a new character took nothing over if you chose a template and clicked "Next": only "Import" did that, and nothing said
  so. Now the button is called "Import and go on" as long as something is chosen that was not imported, and does just that.
- Talents, affix wishes and waystones are no longer left out if you import or load right after the login, when the server has not sent
  everything yet. They follow by themselves a moment later, and the chat says so.

## 1.36.0 - 2027-01-01

### Changed
- Loading a setup learns your free talent points by its build right away, with "Load" in the side window and with "Import". Before, it
  only kept the build, and the points waited for another click. It never takes a point back, and says before how many it will learn.
- The setup for a new character begins with your newest template for the class. Before, that was another character, not always the one
  you play. Without a template it is the one of the highest level you have played last.
- "Update template", and saving a template under a name you have already, say in their question what will no longer be on its bars.

### Fixed
- Taking over the setup of another character gives you the bars it really has. Before, it could be any template of your class.
  BetterEbon knows the bars of a character once you have logged in with it again; until then it says if they are not its own.
- A template made or updated by a character that still levels no longer loses the buttons that wait for a spell.
- If a part of a setup cannot be loaded, the chat names it and says why. Before, it was left out without a word.

## 1.35.1 - 2027-01-01

### Changed
- Match run: the GMs found "Decide about souvenirs", "Choose the specialization" and "Hide this session" fine so far as well. Their
  tooltips and the readme say so now. It is not a final answer.

## 1.35.0 - 2027-01-01

### Added
- Match run: "Decide about souvenirs", a box on the bar and on the page "Twink Helper". "Auto" then keeps a souvenir your build needs
  and gives up any other for the three hidden cards, instead of waiting for you. It is off until you check it: a souvenir that is
  given up is lost for this run.
- Match run: "Hide this session" on the bar keeps the cards off your screen while "Auto" runs. It chooses all the same, and the chat
  says what it takes. The cards come up when it is your turn, and when "Auto" ends.
- Match run: "Choose the specialization", a box in the same two places. "Auto" then takes the specialization your build is missing the
  most echoes of, and gives up a souvenir that hides them, unless it is mandatory. It waits for you if two of them are equal. It is
  off until you check it: the choice holds for the whole run.
- Export / Import: "Talents:" chooses which talents go into a code or a template: the build you have saved, like a link of the
  talent calculator, or your talents as they are now. Before, it always took the saved build if there was one.
- The tab "Templates" has the same choice for "Update template", and the one for the bars as well.

### Changed
- "Update template" says in its question what each part of the template gets, for example which talents and which bars.

## 1.34.1 - 2027-01-01

### Added
- Twink helper: "Load" in the line of the action bars is always there now, and no longer gray once everything is done. It then lists
  your templates for this class, and puts the one you choose on your bars after a question. While there is still something to
  fill or to tidy up, a right click on the button opens the same list.

## 1.34.0 - 2027-01-01

### Added
- Affix Plan: each affix on your wishlist has a button "Place", to choose the piece it should go on, like Devastation on your main
  hand. It goes there if what you wear there takes it, and the row says so if it cannot. "Automatic" leaves it to the plan.
- Export / Import: the affix wishes have these places with them. Older versions read such a code as before, without the places.

### Changed
- Affix Plan: Devastation goes on a two-handed weapon by itself, where it gives 100% critical damage instead of 50%, also before
  affixes that are rated higher. That can list a few pieces to engrave again. Nothing is engraved before you say yes, and a
  place of your own always counts more.

## 1.33.1 - 2027-01-01

### Changed
- Loading a setup names its bars after it: "Paladin v2" on the page "Action Bars", too, and no longer "Paladin 5". If you have a
  template with the same buttons already, it takes that one and does not add another.
- Twink helper: the line of the action bars says which template is on them.

### Fixed
- Action bars: "Load action bars" and the Twink helper put the oldest template of your class on a new character, and then said that
  all of it is there, while the bars of the setup you had loaded were left out. They now take the one you have loaded last, or the
  newest one.
- If you load a setup in a fight, or close the question about its bars with Escape, "Load action bars" asks about them again. "No"
  leaves your bars as they are.

## 1.33.0 - 2027-01-01

### Added
- Export / Import, tab "Templates" (`/be templates`): all setups you have saved, of all classes, and what is in them. There you can
  load a template, update it with what your character has now, rename it, copy its code and delete it. Updating and deleting ask
  before.

### Changed
- "Delete template" has moved from the tab "Import" to the tab "Templates".

## 1.32.0 - 2027-01-01

### Added
- Match run: "Stop on next hit" on its bar. "Auto" goes on until it has taken the next card your build needs, or an upgrade, and
  stops then, not between forgetting an echo and the card for it. Another click takes it back.

### Changed
- Match run: a card that is no better than the echo "Auto" has just forgotten for it no longer counts as a hit.
- The functions that do steps by themselves now say in their tooltips, like the readme, what the GMs think of them: fine so far, in a
  first assessment that is not final. Using them is still at your own risk.

## 1.31.1 - 2027-01-01

### Fixed
- "Match run" and its "Auto" said "Nothing to do" at level 80 although echoes of a lower quality than in the build were left. That
  came up with builds that have more echoes than your run can hold, like those exported with the permanent echoes of their
  player. It now goes on with the lowest of them, looks for a better one or for one that is missing, and redraws what would be
  worse. Mandatory and permanent echoes stay. "Auto" needs 10 Orbs or more for it: set "Orbs" on its bar.
- "Match run" no longer speaks of your next levels at level 80. When nothing can be forgotten, it says why what is lower stays.

## 1.31.0 - 2027-01-01

### Added
- Clean Up Bags, tab "Break Down" (`/be breakdown`): mill herbs, prospect ore and disenchant gear. Mark what you do not need, and
  a bar with one button goes through all of it. The button says what comes next, and does one step for each click.
  - Point at the button and turn the mouse wheel, that is a step for each turn. Or choose a key of your own on the page; it only does
    that while the bar is there.
  - What comes out goes into your bags, also without the game's "Auto Loot". Stacks that are too small are put together first.
  - It lists only what your character can do. What your quests and your wishlist need, equipment sets, gear with an affix you
    have not learned and everything else Clean Up Bags protects stays.
  - The game does not let an addon cast by itself, so each step takes a click, a key or a turn of the wheel. In a fight the bar
    is away.

## 1.30.1 - 2027-01-01

### Changed
- Every button now says in its tooltip what a click does, in green, and whether it asks before. Many had no tooltip, or one without
  that line. A gray button still says what it is for. The same goes for boxes, for the rows of lists and for the menus of friends and
  waystones.
- Buttons for the same thing have the same name everywhere, and the name says what it is about: "Check all" and "Uncheck all" in Mass
  Abandon, "Mark all shown" in Clean Up Bags, "Clear build" for talents and echoes, "Delete template", "Delete message", "Delete
  statistics", "Browse affixes", "Show its materials" in the craft list, "Check who is online" for friends, and "Learn 3" for talents
  in the Twink helper.
- "Clear build" for talents and echoes asks before.
- Characters: the search and "Valuables" are above the table, like on the other pages. "Remove character" is in the lower right corner
  of the character it is about.
- Statistics: the charts and lists use the whole height of the window.
- Waystones: the numbers have a column of their own, so all names begin below each other.
- AutoHeroBoard: the choice beside "Accept automatically" says what it is for.
- "Pull from bank" is gray when there is nothing to take.

### Fixed
- The buttons below the cards of "Options", "Twink helper" and "Colors" stood out of line and had sizes of their own.
- A long text in an empty list was cut off. It now goes on in the next line.
- A button lost its light under the mouse when its name changed after a click.
- Gray buttons in the windows of the game did not show their tooltip.
- The last date below a chart ran over its edge.
- The heads of a table that can be sorted by a click all say so now.
- "Enter" on the bar of the contract has the color you have chosen for our windows.
- Boxes for a text could look empty until you clicked into them: the notes of your waystones, and the words a raid goes by.

## 1.30.0 - 2027-01-01

### Added
- Waystones, tab "Raids": the order your leader names. After "mc -> gruul -> mag" in party or raid these raids are at the top of the
  list with a number, and the next one stays lit until you were in it. A right click takes one off. A box on the page turns it off.
- Waystones, tab "Raids": when somebody in the group asks "mc?" and the leader says "yes", "ye", "+", "ja" or the like, the raid is
  highlighted as if the leader had named it.

## 1.29.1 - 2027-01-01

### Added
- Twink helper: a box beside "Echoes" and the button "Start auto" turn "Auto" of "Match run" on, and off again. You no longer have
  to look for its bar after a reload.
- Action Bars: a template also knows which of the extra bars are shown, and turns on the same ones in your interface options. The
  question before says which. A template from before this version turns on every bar it has buttons for. Codes of
  "Export / Import" have it as well, and "Undo" brings back what you had.
- Action Bars: while you level, the game puts every new spell on the first free button. If your template does not have it there,
  it comes off again. What you put on your bars yourself stays. The new box beside "Action bars" in the Twink helper turns that
  off, and with it that new spells go to their button.
- Twink helper: "Tidy up" when something lies on your bars that is not in the template, and "Show bars" when the template has
  buttons on a bar you do not see. "Tidy up" says what comes off and asks first.

### Changed
- "Auto" of "Match run" now goes on in a fight: it takes cards, rerolls and forgets echoes there, too. Should the server not answer,
  it waits until the fight is over and goes on then, instead of turning itself off.
- Twink helper: the button says "Waiting" and no longer "Nothing" when a part waits for your next levels.

### Fixed
- Action Bars: a template put on a new character looked incomplete, because the bars it uses were turned off there.
- Action Bars: a button that waited for its spell stayed empty or kept the wrong one, because the game had put another new spell there.
- Action Bars: spells from before could come back right after a template was put on.
- "Match run": after a reroll the server had not answered, every other one was refused until the next choice.

## 1.29.0 - 2026-12-31

### Added
- Waystones, tab "Raids": "Party, raid: leader only". In the chat of your party or raid a raid is only highlighted if the leader
  names it. It is on from the start; uncheck it if everybody there should count, as before.

## 1.28.1 - 2026-12-31

### Changed
- The readme is new: a quick info and a quickstart at the top, pictures, where to find what, which functions could count as
  automation and why, and how the friends list works and what happens to your data.

### Fixed
- Characters: the button "Valuables" covered the end of the line below the name of the page.

## 1.28.0 - 2026-12-31

### Added
- Clean Up Bags, a new page with two tabs (`/be clean`).
  - Sell: click what you do not need to mark it. At a merchant one click sells every marked stack, from the page or from the
    button "Sell marked" below his window. It says before how many stacks that are and what they bring. The marks stay for the
    character, so the next one of the same item is marked, too.
  - Destroy: everything in your bags, what is worth nothing first. Mark what you want to get rid of, and "Destroy marked" shows
    you a list of all of it with what it is worth. One more click there destroys it, and nothing brings it back.
  - Protected on both: quest items, what your quests and your wishlist still need, gear with an affix you have not learned,
    equipment sets, legendary items, the Hearthstone, and what you have locked or protected with Alt + click in your bags. A
    right click protects anything else.
  - Both say what an item costs at the auction house if that is more than a merchant pays.
- Options, Windows: "Sell button" turns the button below the merchant's window off.

## 1.27.1 - 2026-12-31

### Fixed
- The page "Echo Build" stayed empty: a pasted build was saved but never shown, and two of its buttons had no text. The same page
  beside the auction house was affected as well. A build you have pasted in 1.27.0 is there after the update.

## 1.27.0 - 2026-12-31

### Added
- Side window (`/be side`): one small window at the side of the screen with the tabs Twink, Waystones, Raids, Setups and
  Messages. The button "Aa" switches between names and icons, and its lower right corner makes it smaller or larger. It comes up by
  itself for every character below level 80, until you close it there.
- Twink helper, a tab of that window (`/be twink`) with what is left to do for a character that levels:
  talents, echoes, banishes, affixes and action bars. Each line says how far it is and has one button for its next step,
  for example "Put in 3" or "Engrave 2". The box beside talents and banishes lets that go on by itself.
  - The page "Twink Helper" has everything for it in one place.
- Setup for a new character (`/be new`): takes over echo build, banish list, talents, affix wishes, waystones and bars from
  another character of the same class, a template or a code, and asks what shall go on by itself. It shows first what each part
  will do. It comes up once when you log in with a character that is new; "Ask on a new character" turns that off.
- Waystones, a new page with the ten places of your Toolbelt, and a tab of the side window with the same list
  (`/be waystones`). A click travels there, and each waystone has room for a note, for
  example which boss is near it.
  The notes are the same for all your characters, and the icon "Waystones" on the info bar shows them, too.
  - Its tab "Raids" has all raids that are open on the realm. A click travels to the waystone next to one, without a place in
    the Toolbelt.
  - "Highlight" makes messages that name a raid stand out, in the channels, party, raid or guild chat, and the raid lights up in
    the list for a minute. Each raid has the words it goes by, like "naxx" or "ulda", and you can change them.
- Messages & Notes, a new page and a tab of the side window (`/be messages`), for those who take others along on runs.
  - Messages to post with one click: ads for the world channel, for gold or for free, and for raid or party the route of a World
    Tour, where the entrances are, "Starting in 5 minutes", "Waiting for 1 more" and more. All of them can be changed, and you
    can add your own.
  - {runs} in a message is by itself what you have left of your 10 dungeons this hour, unless you enter another number.
  - Variables: anything in curly brackets, like {gold} or {next raid}, has a box, and what you enter there stands in the chat.
    "Fill out before posting" opens a small window for them with each click; a right click opens it, too.
  - A variable of the type "timer" also runs as a countdown on your own screen, with a sound at the end.
  - Player Notes: put your group on the list with one click, write a note beside each name, like "only Naxx", and mark who has
    paid.
  - Each click posts one message once. Nothing goes out by itself.
- Echo Build: mark echoes as mandatory with the star at the end of a row, and see whether this run has them: at the top of the
  list, on the info bar, in the Twink helper and in the window of "Match run". The chat tells you when one has come.
  - "Match run" and "Auto" take a mandatory echo before all others, prefer the specialization that has them, and never give
    one up to get it in a better quality. The button above its card says "Mandatory".
- "Load action bars", an icon on the info bar, a button of the Twink helper and `/be load`: brings your bars up to date with
  your template. It fills empty buttons and puts new ranks in the place of old ones, and leaves alone what you have put
  there yourself.
- Node Ranks: "Show: raids for it" tells how many raids it takes to pay for a rank, for example of Endless Harvest. It
  turns Soul Essence into Soul Shards at the price of your next Prestige, and takes off what is banked and what your
  characters still carry in their runs. It works for the Milestones that cost Soul Shards, too.
  - For each raid: what its clear pays on the Torment you choose, what that is with your multiplier, how many of your
    characters can still go this week, and how many clears it takes. Point at a raid for the exact numbers, the Elixir of
    Shards, your contract bonus, your last clear, and who has looted what.
  - Above the raids: what is left to earn, what your characters can earn this week and in a whole one, and how many weeks
    that makes.
  - The amounts of the raids that are open now are built in. When the server names another one inside a raid, BetterEbon
    takes that from then on, so new raids fill in by themselves.
- Loot cards: "Disenchant all" beside "Pass" disenchants all and everything, upgrades and gear caches included: every
  choice that waits and every new one, one after the other, until you stop it or log out. It asks before it starts.
  - Of each choice it takes the piece of the highest quality, the others are lost. A choice with something that cannot be
    disenchanted is left to you.
  - It is in the server's "Card Loot Setting" as well: right click on your portrait or on the bag, or `/lootmode`.
  - A bar counts what is done and what is left, and has the button "Stop". Closing the cards stops it, too. Your own
    "Card Loot Setting" comes back afterwards.
  - The rules of the server forbid automation, and nobody has said yet that this is allowed. Use it at your own risk.
- Talents, a new page (`/be talents`): paste a link of the talent calculator on project-ebonhold.com, and one click
  learns all your free talent points by it, in an order the trees allow. Our icon in the talent window opens it, too.
  - "Always on: learn new points by itself" does that with every level, without a click. See "Always on" below.
  - "First" chooses the tree that gets your points first. The list shows what you have, what can be learned now, and what
    comes later.
  - Points in talents the build does not want can be taken back in one go, without a reset. It asks before.
  - Each of your five specializations has a build of its own.
- "Always on" keeps your talents on your build while you level. It stays on for the character, also after a reload or a logout,
  until you turn it off. It is the box on the page "Talents" and in the side window, a button in the menu of the minimap
  button, a card under Options, an icon of the info bar, and `/be always`. It never takes a talent point back.
  - The rules of the server forbid automation, and nobody has said yet that this is allowed. Use it at your own risk.
- "Auto banish": while "Auto" of "Match run" runs, it banishes the echoes that come up most and are not in your
  build, by the numbers of the page "Echo Draws". The box is there and on the bar of "Match run", "List" says whether it
  takes the top 5, 10, 20 or 40. It is off until you check it, for each character. The same rules and the same risk.
- Action Bars, a new page (`/be bars`): keeps what is on your bars as a template and puts it on the bars of another
  character: spells, items, macros, mounts and equipment sets, also those of your stances and forms.
  - A spell you have not learned yet goes to its button by itself once you have learned it, if that is still empty.
  - It says before what it can do and asks once. "Undo" brings your bars back.
- Export / Import, a new page (`/be share`): one short code with your echo build, banish list, talents, affix wishes, waystones
  with their notes and bars, for another character or somebody else. Check what you want in it. "Save as template" keeps the
  same for all your characters. The tab "Import" takes a code, a template or another character: you see what is in it and what
  each part will do, and choose what you take. The tab "Setups" of the side window loads one again with one click.
- Match run: "Take the best card when nothing fits", a box on its bar and on the page "Twink Helper", for leveling. "Auto"
  then takes the card of the highest quality instead of waiting for you, and goes on up to level 80 even once your build is
  complete. It is off until you check it.

### Changed
- The BetterEbon window is sorted anew. At its left side are topics in four groups: Quests, Character, Account and BetterEbon.
  Pages that belong together are one topic with tabs: Echo Build and Echo Draws, the three pages for affixes, AutoHeroBoard
  and its Custom List, the info bar and its Quick Buttons. "Options" has tabs, too, and the colors are one of them.
- Tabs look the same everywhere: a line below the open one, in our windows, the statistics and beside the auction house.
- Echo Build: a build now counts for all characters of the class, with your changes in it. "For: this character" on that
  page gives a character its own. Builds you have pasted are kept: the first character of a class that logs in shares its
  build, and one that has another build keeps that for itself.
- Match run: "Auto" takes, redraws and forgets nothing in a fight. It waits until that is over and goes on by itself.
- Contract bar: "Cancel" gives up a search or an invitation that hangs, and "Enter" goes in once more if you have accepted
  but are still outside. While the Dungeon Finder makes you wait, the button counts down.
- Gears and buttons that lead to a page always open it now. They no longer close BetterEbon if it shows that page already.
- The lists beside other windows have one name everywhere: craft list, shopping list, auction list, bank list and friends
  list. `/be auction` turns the auction list on or off, as the others have it.
- Colors and texts are the same all over the addon: green is fine, orange needs a look, red does not work.
- Statistics: the saved file is tidied once a day, so that it grows more slowly.

### Fixed
- Drop-down lists left out their last entry at some UI scales, and one with a single entry was empty.
- Contract bar: joining and leaving dungeons quickly no longer leaves it stuck until a timeout. It hears what the game says
  against a step at once, waits the moment the Dungeon Finder needs after a loading screen, and tells you why something did
  not work. What is left of the last dungeon can be given up right away.
- Auction house: Escape no longer deletes the lowest price of an item, the limits of "Buy", or "Stacks", "Size" and "Less".
- Craft list: an error while the game did not know the name of a material yet, as after its cache was deleted.
- Quest Summary and craft list: an enchantment on your wishlist no longer counts as not learned, and without any
  profession what is for sale ready made is bought, not crafted.
- Friends: somebody who takes back a request and asks again and again is announced once every ten minutes at most.
- Texts that ran out of their place: long entries in menus, the names below a graph, and the pages "Buy" and "Sell".

## 1.26.0 - 2026-12-31

### Added
- Statistics: "Raids" shows all your characters side by side with what they have looted this week: a line for each
  character, a column for each raid. A check mark means every boss is looted, a number how many of them, a dash none yet.
  - Point at a raid in the line of a character to see its bosses, or at the head of a column to see who still can go.
  - It also says when all bosses are back. Each character has to be logged in once for it.
- Contract bar: "Tier" sets the difficulty of the search, Normal or any Torment you have unlocked, without opening the
  Dungeon Finder. Both always show the same one. Pick it before you click "Search" or "Auto".
- Contract bar: it answers the question "Queue at Torment X?" by itself, for "Search" as well as for "Auto". A search from
  the window of the Dungeon Finder still asks.

### Fixed
- A Lua error in the statistics after the login, whenever the server told what your account can spend in the skill tree.
- Statistics: because of it, what you spend in the skill tree and what the contract bonus adds to an offering were never
  counted, although 1.21.1 said so. Both count from this version on; what is missing cannot be made up for.

## 1.25.0 - 2026-12-30

### Added
- Affix Plan: "Paste a list" reads a list of affixes from a guide or a chat, one for each line, and makes it your wishlist.
  The plan then gives them their places on your gear first, and shows which ones you still have to learn and for how much.
  - A rank behind a name, for example "Speed IV", is the rank you want: once you have it, nothing better is looked for.
  - Comments are left out, and small mistakes in a name are corrected. What was corrected is listed on its own.
  - What is not recognized, or could be more than one affix, is listed on top with what it could be. Correct it in the
    text, or leave it: the others are taken all the same.
- Affix Plan: the wishlist says how many of its affixes you still have to learn.

## 1.24.0 - 2026-12-30

### Added
- Quest Summary: the cheapest way to finish your quests. For everything they want it compares buying it ready made with
  crafting it, step by step down to the materials, and only counts what there is enough of for sale. What you have
  already costs nothing. If a part of both is cheapest, or the only way, it says so, for example "buy 4, craft 6".
- Quest Summary: "Buy ready made" lists what is better bought than crafted, and every item names both ways with their
  price. The line at the top says what all of it comes to.
- "Scan quests" also looks up the ways that are not taken so far, and says in the chat which one is the cheapest.

### Changed
- What is cheaper to buy is no longer on the lists of what to craft, and its materials are not on the shopping lists.
- A right click on an item in the Quest Summary now sets it for good: always buy it, or always craft it. Another right
  click takes that back, and it goes by the price again.
- The cost of several pieces is what the cheapest auctions really add up to, no longer the lowest price times the number.
  It needs a new scan for that.

### Fixed
- Quest Summary: "too few" for crafting something was all it said, even if there was enough of it ready made.

## 1.23.0 - 2026-12-30

### Added
- "Echo Draws", a new page (`/be draws`): how often you were offered each echo, in this run and in all runs, once in how
  many choices, and in which qualities. With a build in place it also names what is best to banish: the echoes that
  come up most and are not in your build. Counting begins with this version.
- Echo choice: the tooltip of the "Banish" button on a card says how often you were offered that echo.
- Echo Build: "Change build" varies the build you have pasted. Click an echo to want one more of it, right click for one
  less; the search finds any echo of your class. A right click on an echo in the normal list leads there, too. The list,
  the marks and "Match run" go by the changed build. "Undo changes" brings the pasted one back.
- Dungeon limit: before you reset the dungeons of a group, the first click on "Reset" names who is still in a dungeon.
  "Reset: is everybody out?" under Options turns that off. Works for "Reset dungeons" on the info bar, too.
- Dungeon limit: "Reset: tell the group" under Options writes into the group chat which dungeons were reset. It is off
  until you turn it on.
- Quest Summary: "Scan quests" looks up everything your quests need at the auction house. What there is too little of gets
  a mark, for example "only 5", and so does what you wanted to craft of it. The chat names it as well. Its color is on the
  page "Colors".
- Quest Summary: craft chains. A material that is crafted itself, for example a bolt of cloth, is broken down into what it
  is made of, step by step, and listed below "Craft on the way". Right click an item to say whether you craft or buy it.
  Leather and the like, which is mostly gathered, is not broken down until you say so. Uncheck "Craft chains" to turn it off.
- Prices in tooltips: point at an item, in your bags, in the chat or anywhere else, and its tooltip says what it costs at
  the auction house, how old that price is, and what the whole stack comes to. It goes by your searches and scans.
  "Prices in tooltips" under Options turns it off.
- Craft list: the materials you craft yourself are in the list, too, and "Craft for quests" makes them first. "parts first"
  says that everything an item lacks can be crafted.

### Changed
- "Auto" of "Match run" stops when you change the build or paste another one.
- Auction house: a click on an item of the page "Quests" searches it and stays on that page, "Buy" no longer comes up by
  itself. Open "Buy" afterwards, and it goes on with this item and the amount you miss.

### Fixed
- Craft list: where a recipe also comes in a version for ten or a hundred at once, a click could pick that one and craft far
  too many.

## 1.22.0 - 2026-12-29

### Added
- Auction house, page "Sell": pick several items to sell, with their boxes, "Pick all" or Ctrl + click in your bags. They
  come into the form one after the other, with stacks and price filled in. You post each with one click, or skip it.
  Without a known price an item is left out.
- Auction house, page "Sell": the price can be "custom". Type into "Less" how far below the cheapest offer you want to
  be, in percent or in coins for one piece, for example "10%" or "50s".
- Auction house, page "Sell": "Stacks" and "Size" say how the pieces are split, for example 10 stacks of 20. With fewer
  pieces it is as many stacks as they make. Both hold for every item and are remembered.
- Auction house, page "Sell": "Time" sets how long the auctions run, and is remembered as well.
- Info bar: "Free Raids" says in how many raids your character can still loot a boss this week. Point at it for the
  list, with how many bosses are left in each.
- Characters: a column with the free raids of every character, and "Raids" below the table with all raids of the chosen
  one. Point at a raid to see which bosses are looted. Each character has to be logged in once for it.
- Echo Build: the list sorts the echoes of your run into "Same as in the build", "Better than in the build", "Lower than
  in the build", "Missing", "Overflow" and "Wrong", each with its number. "Match run" shows the same numbers.
- Echo Build: "Upgradeable" shows which echoes fit your build already, but can still be offered in a better quality, for
  example uncommon in your build while there is a rare one. The number is in "Match run", too, and the tooltips of the
  server's Echoes window name the best quality.
- "Match run" has a bar with "Auto": it takes, redraws and forgets echoes by itself, for as many Orbs and rerolls as you
  allow, and counts its hits. It is off until you start it, and stops when you take a step yourself. The rules of the
  server forbid automation, and nobody has said yet that this is allowed, so use it at your own risk.

### Changed
- Auction house, page "Sell": the line about the price says how much it is below the cheapest offer.
- The page "Info Bar" is arranged anew, and the Marks of Torment are now in the group "Character".
- "Match run" no longer stops when nothing is missing, as long as an echo is of a lower quality than in your build and can
  still be offered in a better one. It then turns what is wrong or overflow into new choices, to look for upgrades, and
  once neither is left, the low echo itself.
- Echo choice: after a reroll the buttons above the cards come up together with the new cards, no longer half a second
  later. After an Orb they wait only for your new list of echoes.

### Fixed
- Auction house, page "Sell": the price "1 copper less" went back to "1% less" after every login or reload. Please choose
  it once more.

## 1.21.2 - 2026-12-28

### Changed
- "Match run" first forgets echoes that are not in your build at all, and only then those you have too many of. Until now
  only the quality counted, so an overflow could go before an echo you have no use for. The window says which of the two
  it is.

### Fixed
- "Match run" waits for the new list of your echoes after every card you take, also if you click the card itself, before
  it names the next one to forget.

## 1.21.1 - 2026-12-28

### Added
- Choosing your echo specialization: the button above each card says how many echoes of that specialization your
  build still needs, and the one with the most is marked. A click brings up the question of the server first.
- Statistics: the overview follows your Soul Ashes and Soul Shards all the way: what the run has brought, what has
  reached your account, how much of that the contract bonus has added, and what you have spent in the skill tree.
  "Soul Ashes banked" and "Soul Ashes spent" are in the graph and the week as well.
- Skill tree: the results of the search can be sorted: best match, what you can learn now, cheapest or most expensive
  first, or by name. Enter steps through them in that order. The choice is remembered.
- A souvenir of your last build: one more button above the hidden cards. "Draw 3 cards" is marked when your build has
  no use for the souvenir. It says what you lose, and the server asks once more.

### Fixed
- There was no recommendation at all while you chose your echo specialization, not even for the souvenir.
- Statistics: what you spend in the skill tree was not counted at all, "Soul Ashes spent" only meant resurrections and the
  anchor. Those are now "paid in the run".
- Statistics: "Soul Ashes banked" left out the contract bonus. With a bonus of 400% five times as much reaches your
  account. Both count from this version on; what you have offered or spent before cannot be made up for.
- Info bar and Characters: the free Soul Ashes, Soul Shards, Soul Essence and Artisan Souls kept their old amount after
  you had spent some in the skill tree. They now come from the window of the tree itself, so both always show the same,
  also while you pick nodes.
- Info bar and Characters: the contract bonus could lag behind the one below the Soul Ashes of your run, and with it what
  an offering would bring.
- Info bar: the Orbs of Lost Memories showed 0 until the server had told their number. They now appear once it is known.
- Info bar: inside a dungeon the number of open Demonic Portals could be out of date, because the server only reports
  those of the map you are on. It is hidden there now.
- Info bar: the tooltip of the free Soul Ashes shows the exact amount, as the skill tree does. The line "Banked in all"
  is gone, it left out what you have spent on permanent nodes.

## 1.21.0 - 2026-12-28

### Added
- Characters: "Valuables" at the top lists what lies in the bags and banks of all your characters and would bring more at
  the auction house than at a merchant: the most valuable first, what it is worth, and who has it where. Gear with an
  affix counts with the price of the affix. A click shows the item where it is, and the search narrows the list down.
- Auction house: "Scan prices" can also look up just what your characters have.

### Changed
- Auction house: the scan of the whole auction house also notes the prices of gear your characters have.
- Auction house: if a page does not arrive, a scan asks for it again, twice at most, before it gives up. If it ends early,
  the chat says why.

## 1.20.0 - 2026-12-28

### Added
- Auction house: a page "Buy" in the list beside it shops up to a limit, an amount, an amount of gold or both, and at
  most at your price for each. It finds the cheapest auctions, the button says before what it buys, and one click buys
  one auction.
- Auction house: a click on something your quests or your wishlist miss opens that page with the amount filled in. "Next
  of my quests" goes on with the next item.
- Auction house: a page "Sell" lists what in your bags can be sold. A click fills stacks and prices into the game's own
  form, a bit below the cheapest offer, but never below your lowest price or what a merchant pays. A second click posts
  all stacks of this item.
- Auction house: "Scan prices" looks up what you still need, what is in your bags, or the whole auction house. The
  button shows the page, how many there are and how long it still takes. It buys nothing, and a click stops it.
- Statistics: the new view "Auctions" shows for every item how much of it you bought and sold, for how much each, and
  your profit, with the totals for the time you choose. It counts from this version on.
- Statistics: the same view remembers the price of every item you look up or scan at the auction house, and shows as a
  graph how it went over the last 7, 30 or 90 days, next to what you paid and got.
- Auction house: the tooltips of the list and of the page "Sell" show the lowest, highest and average price of the last
  30 days.

### Changed
- Auction house: the pages of the list are called "Quests", "Affixes", "Echoes", "Buy" and "Sell".
- Prices: a search that has not seen every page no longer replaces a lower price of the last hour.

## 1.19.2 - 2026-12-27

### Changed
- Info bar: a value you drag along the bar has a color now, and a line shows where it lands when you let go. Both use
  the color "Our windows" of the page "Colors".

## 1.19.1 - 2026-12-27

### Fixed
- Friends: a friend could count as offline until you opened the list, even in your group. Whoever is in your group and
  online counts as online now, right away.
- Friends: who is online is also looked up again after a loading screen, if the last time was more than 5 minutes ago.
- Info bar: "BE Friends" changes at the same time as the list.

## 1.19.0 - 2026-12-27

### Added
- Setup: a window with five short pages comes up when BetterEbon runs on an account for the first time. Pick how much
  you want to see, look through the bars and lists, and give yourself a name for your friends. It changes nothing
  before you click. `/be setup` or "Open the setup" on the page "Options" brings it up again, also if you have used
  BetterEbon before.
- Characters: a new page with all your characters in one table: item level, level, whether they wear their gear, gold,
  contract bonus, Soul Ashes, the offerings left this week and a note of your own. Click the head of a column to sort.
  Point at a character to see how its item level is made up, piece by piece. `/be chars` opens it.
- Characters: a click on one shows every piece it wears with its name, item level and affix, and what lies in its
  bags, its bank, the Extended Bank and the Warband Bank. For each of them you see how many slots are free and every
  bag beside the others. Point at a bag to see what is in it: the other items below are dimmed meanwhile. The Warband
  Bank is the same for all of them: you always see the newest look at it, and who took it.
- Characters: a search for an item in the bags and banks of all characters. It says how many there are and who has them;
  a click shows them there.
- Quest Summary: "On your other characters" lists what your quests and your wishlist need and another character of yours
  has, for materials, crafted items and everything else that can be sent. A click shows that character's bags. Uncheck
  "Other characters" to leave it out.
- Craft list: the materials of a recipe say which of your other characters have some, and so does the tooltip.
- Info bar: a thin bar at the upper or lower edge of the screen with frames per second, latency, memory, the Soul Ashes
  and Soul Shards of your run, free Soul Ashes, Artisan Souls, Orbs of Lost Memories, contract bonus, offerings, quests,
  dungeons of the hour and the length of the session. Everything else makes room for it. It is off until you turn it on
  under Options or with `/be bar`.
- Info bar: "Run Ashes" are those that death or an offering would bring you, "Free Ashes" those you can spend in the
  skill tree. Point at the first to see what an offering is worth with your contract bonus.
- Info bar: the page "Info Bar" chooses what it shows, in groups: current run, skill tree, Echoes, account and world,
  friends, computer, and character. A thin line on the bar parts them. There is more to turn on: free Soul Shards,
  Soul Essence, Marks of Torment, what you show on the backpack, Soul Ashes an hour, rerolls of the run, open Demonic
  Portals, friends online (your BetterEbon friends and those of the game's own list, each on its own), a clock, gold,
  free bag slots, durability, item level and experience. Drag a value along the bar to change the order.
- Info bar: quick buttons at its left end, one click for one action. At first there are your waystones, bank, mailbox,
  auction house, vendor, repair and Affix-Anvil of the Toolbelt, as far as your character owns them, and BetterEbon, the
  Hero's Call Board, the skill tree and "Reset dungeons". The page "Quick Buttons" (`/be quick`) has more of them, for
  example "To a Demonic Portal", "Sell junk" and AutoHeroBoard. What sells or resets something asks for a second click.
- Friends: your list also comes up beside the friends window of the game, with requests to answer, who is online, and
  who is not. Our icon there turns it on or off now, "Whole list" at its bottom opens the page.
- Friends: "My name" at the top of the list is the name you want to be called. Linked friends see it on every
  character of yours instead of the one they have added, and so does whoever you add. Both need this version. It is
  empty until you type one.
- Friends: "Nickname ..." in the menu of a right click is what you call a friend. Only you see it, and it goes before
  the name your friend has chosen.
- Friends: "Add" also takes what a friend has as "My name". Whoever is online and called that comes up to choose from,
  with the character they play. Both need this version. "Others find me by "My name"" above the list turns it off for you.

### Changed
- Friends: removing somebody works for both. You disappear from each other's list, at once or, if your friend is offline,
  as soon as you meet again. Both need this version.
- Friends: open requests have sections of their own, "Friend requests" for those you have got and "Sent requests" for
  yours, with "Take back". "Online" and "Offline" only have friends now, and "waiting" and "no answer" are gone.
- Friends: whoever declines your request disappears from your list, and the chat says so.
- Friends: "Characters" at the top of the list opens the new page. There you choose which characters linked friends see.

### Fixed
- Friends: a request that came from several characters of the same friend had to be answered for each of them. Now one
  answer counts for all.
- Friends: nobody can fill your chat any more by sending the same request again and again.

## 1.18.1 - 2026-12-27

### Fixed
- Dungeon limit: "Reset" could stay gray and say that there is nothing to reset although there was. It went by a list of
  the server that leaves dungeons out. Now it works wherever the game allows a reset, and the chat says if the game has
  not reported any. After a reset it stays gray until you have been in a dungeon again.

## 1.18.0 - 2026-12-27

### Added
- Friends: a window tells you when somebody adds you, with "Accept" and "Decline". Escape closes it for later; the request
  stays on the page "Friends". It comes when somebody types your name or targets you and clicks "Add", or clicks "Link".

### Changed
- Friends: "Add" asks the other player, unless you are in that list already. "Add from friends list" asks nobody.
- Friends: "My name" is gone. Friends see each other by the name of the character they have added.

## 1.17.0 - 2026-12-27

### Changed
- Friends: two players who have each other in the list are linked automatically, also those who are in there already.
  Before, one of you had to click "Link" and the other one "Accept". Both need this version. Linked friends see all your
  characters except hidden ones. To leave somebody out, right click the name and choose "Do not link".
- Friends: "asked" is gone. "waiting" means that your request has arrived and your friend has to accept it, "no answer"
  that nothing has come back yet. The tooltip says what is missing.

### Fixed
- Friends: a request that was taken back stayed in the other player's list, and accepting it led to nothing.
- Friends: a friend who asked from two characters was left in the list twice.

## 1.16.0 - 2026-12-27

### Added
- Dungeon limit: "Reset" on the bar resets your dungeons, like "Reset all instances" in the menu of your portrait. The
  first click turns the button into "OK?", a second one there does it, without a window in between. Point at it to see
  which dungeons you have begun or cleared.

### Changed
- Dungeon limit: "+1 in 12 min" on the bar says when you get the next dungeon of the hour back.

## 1.15.1 - 2026-12-27

### Fixed
- Spirit Healer's contracts and the contract bar: a dungeon could stay "Locked" until you opened the Dungeon Finder.
  Now it is checked again whenever you open the Spirit Healer's window, after each loading screen, with a new level,
  when your party changes, and when you point at a locked one.

## 1.15.0 - 2026-12-27

### Added
- Friends: one friends list for all your characters on a realm, not one for each. Shows who is online, a click
  whispers and a shift click invites. Type a name, target somebody, or add everybody from the game's own friends list
  of a character with one click. Notes, a search and several characters for one friend are in it, too. Under
  "Friends" in the BetterEbon window or with `/be friends`.
- Friends: does your friend have BetterEbon as well? Then link your lists. Once they accept, you see each other on every
  character, with level, class and zone, and are told in the chat when the other one comes online. Either of you can
  end that at any time.
- Friends: "My name" is what linked friends see instead of the name of your character. "Characters" lists yours: each one
  is in there once you have logged in with it, and "Hide" keeps it to yourself.
- Dungeon limit: from level 80 on, your account can do ten dungeons in an hour. A small bar shows how many you had and
  when the next one is free, by the second once you have used them all. Point at it for the list. Drag it where you
  like. Its cross, `/be dungeons` or Options turn it off.
- Demonic Portals: `/be portals` brings up a bar with an arrow to the nearest open portal and how far it is. It also
  counts down "Drained by the Rift", the time until you can fight at the next one. Drag it where you like.
- Demonic Portals: "Travel" on that bar takes you to the waystone with the shortest way left to an open portal. Point at
  it to see which one, and how far it is from there.
- Demonic Portals: the world map marks every open portal of your continent, not only those you have come across. Click
  one, and the arrow points there. Options or the map's own filter hides the marks.
- Statistics: everything your characters earn, in total and in an hour: experience, Soul Ashes with your average
  multiplier, Soul Shards, gold by where it came from and went, kills, bosses, deaths, contracts, loot and more, about 40
  numbers. For this session, today, the last 7 or 30 days or all time, for one character or all of them together. Open
  it under "Statistics" in the BetterEbon window or with `/be stats`.
- Statistics: "Compare" shows what pays off: dungeons, portals, raids and the open world side by side, every dungeon in
  every Torment, days, sessions or characters. Click a column to sort by it.
- Statistics: "History" lists every dungeon, raid, portal and contract with its time, what it brought and your multiplier,
  and your epic loot. The same line comes up in the chat when you are done; turn that off there.
- Statistics: "Graph" draws lines for the last 24 or 48 hours, 7, 30 or 90 days, or your last sessions: one for
  everything, one for each thing you did, or one for each character. In total, in an hour or added up. Point at it for
  the numbers, click a name below it to hide its line. Prefer bars? Choose them under "Style".
- Statistics: the tiles at the top of "Overview" show how things went lately. A click opens the graph for it.
- Statistics: "Share" shows what your time and your earnings came from, "Week" at which hours of the week you play and
  earn the most.
- Statistics: "Portals" compares the Demonic Portals by zone, by Torment, or each single one, because some bring more
  than others. The Champion's Cache counts to its portal.
- Statistics: "Leveling" keeps every run from level 1 to 80, as lines next to your average and your fastest run.
- Statistics: "Records" has your best hour, day and dungeon, your fastest clears and your fastest way to level 80.
- Colors: choose what is marked, and in which color, on the new page "Colors" or with `/be colors`. Click the square of a
  card for a color of the list or any other one; the skill tree changes at once.
- Skill tree: rings around nodes you can learn now, have not finished or have learned, that cost Soul Shards, Soul
  Essence or Artisan Soul, or that stay when you Prestige. Turn on those you want, each has a color of its own.
- Skill tree: mark nodes yourself with a right click in the results of the search. "Show" lists only the marked ones, or
  only what you can learn now.
- Skill tree: the glow of found nodes, the pulsing and the dark background of a search can be turned off or get another
  color, too.
- Node Ranks: "Endless Harvest at rank 25" - a page that shows what a node brings at any rank, and what it costs to get
  there from yours. Type in a rank, or go through the list of all of them. `/be ranks`, or our icon in the window of
  the skill tree.
- Skill tree: the tooltip of a node says what its next ranks bring and cost: the next step of ten and the rank you typed
  in on "Node Ranks" for the endless ones, the last rank for all others.
- Quest Summary: counts what is in the Extended Bank and the Warband Bank, too. Open your bank once, BetterEbon
  remembers what is in there.
- Quest Summary: "Take out of the bank" lists what your quests need and you have, but not in your bags: how many to
  take, and out of which bank.
- Bank: the button "Pull from bank" takes all of that out with one click, only as many as you need. It is right below the
  window of your bank, the Extended Bank and the Warband Bank. Point at it to see what it takes, click again to stop.
- Bank: the same as a list beside the bank. It comes up when there is something to take, and a click on a row takes only
  that. `/be bank` or Options turns it off.
- Craft list: beside the profession window, everything your quests still want crafted. A click crafts what is missing; if
  it belongs to another profession, the first click opens that one. Every row says whether you have the materials, or
  whether they are in your bank.
- Craft list: "Craft for quests", a button in the profession window, crafts the next item your quests need. It says before
  what and how many.
- Craft list: your own wishlist for quick crafts. Select a recipe, set the number beside "Create" and click "Add
  selected recipe". Every character has a wishlist of its own. `/be craft` or Options turns the list off.
- Craft list: a search for recipes of any profession, whether you have learned them or not. Weapons, armor, gems, glyphs
  and most enchantments are found once you have opened their profession.
- Craft list: every recipe shows what it needs. Click a search result, or right click anything on the list: what you
  have, what is in your bank, what a vendor sells and what the auction house wants for the rest. Set how many you want,
  and put it on your wishlist from there.
- Craft list: a click on a material gets it. It takes the missing ones out of your bank, buys them from the merchant you
  are at, or searches the auction house.
- Merchants: a shopping list comes up beside a merchant who sells something you still need. Every row says how many you
  miss and what they cost, one click buys them. `/be vendor` or Options turns it off.
- Quest Summary: counts your wishlist, too, so "Pull from bank" and the list beside the auction house include it. Uncheck
  "Wishlist" to see only your quests.
- Quest Summary: "From a vendor" lists the materials merchants sell, apart from the rest, with their price once you have
  been at such a merchant.

### Changed
- The BetterEbon window has its pages at the left side, in groups, and every page says at its top what it is for. "Hero
  Board" is now called "AutoHeroBoard".
- The minimap button opens that window with a click. A right click opens the menu, and a shift click turns AutoHeroBoard
  on or off.
- The menu is much shorter: AutoHeroBoard and its mode, the BetterEbon window, the Call Board and the skill tree.
  Everything else is in the window.
- Buttons with several choices open a list of them. No more clicking through one after the other.
- The BetterEbon icon is beside the cross of every window we add something to: auction house, merchant, bank, profession
  window, Call Board, Enchanted Anvil, Echoes, skill tree and friends. It shows or hides our list, or opens our page.
- One look for every window, list and bar: the same title strip with a cross, the version in the lower left corner, the
  same buttons and boxes, and all of them in line. In the windows of the game and the server, our buttons look
  like theirs.
- Options: the first page of the BetterEbon window. Every option is a card that says what it does, sorted into bars, lists
  beside other windows, map and chat, and skill tree. The gear at the top of every window, list and bar opens it, too.
  The list beside the auction house can be turned off there as well.
- AutoHeroBoard settings: the same thing has the same name everywhere, such as "Repeat when done" for all three kinds of
  contracts.
- Tooltips say in green what each click does, on every button and in every list. Gray buttons have a tooltip, too.
- The cross of a list beside another window turns that list off, and our icon in the window brings it back. Its tooltip
  says so.
- Quest Summary: a click on an item takes it out of the bank or buys it from the merchant, if you are at one. Everywhere
  else it searches the auction house, as before. Point at the item to see what the click does.
- Contract bar: as wide as the other bars, with the same places for its buttons.
- Contract bar: "Auto" stops when you have used up the dungeons of the hour, and says when the next one is free.

### Fixed
- Quest Summary: quest items that nobody crafts were listed as missing although they were in your bank.

## 1.14.0 - 2026-12-26

### Added
- Echo Build: paste a build, as in-game code or as a link of the website's Echo Builder, and see which of its
  echoes can not be offered to you yet because you have not learned their tome. Each one names who drops the
  tome and its price; a click searches the auction house. Also beside the auction house, and with `/be echoes`.
  Every character keeps a build of its own.
- Echo Build: also shows tomes you have disabled, echoes your class can not get, and how your current run differs
  from the build: what is missing, what is too many and what you have in another quality. A common echo counts
  as much as a rare one, the difference is only noted.
- Echoes window: with a build in place, the echoes you have are marked. A green check fits the build, a red cross can
  go, and "-2" means two stacks too many. Point at one for the details.
- Echo choices: with a build in place, every card has a button above it. It takes a card the build still needs and
  says how many you have; if the build needs none of them, it redraws the choice. "Upgrade available" marks an echo
  of your build you already have, but only in a lower quality, and "Overflow" one you have enough of.
- Match run: lets Orbs of Lost Memories turn echoes the build does not want into new choices, one click for each
  Orb. It always says before which echo you are about to forget.
- Contract bar: helps to find the dungeon of your Spirit Healer's contract. A small bar has the next step on one
  button, "Search", "Enter" and "Leave", and the screen tells you when you are in the right one. Drag it where you
  like, or turn it off with `/be contract` or under Options.
- Contract bar: "Auto" searches and leaves by itself until you are in the right dungeon, you only click "Enter" for
  each invitation. It stops when you click it again, close the bar, decline an invitation, leave the queue or die.
- Spirit Healer's contracts: each one says whether the Dungeon Finder can bring its dungeon to you, for example
  "In finder", "From level 22" or "Locked". Point at it, or at the contract bar, for the reason.
- AutoHeroBoard: while you hold a Spirit Healer's contract for a dungeon, the board contracts of other dungeons are
  left alone. Want them after all? The bar has a button that accepts them for this visit. In the right dungeon they
  are accepted at once. "Contract only" in the Hero Board settings turns this off.
- AutoHeroBoard: the contracts of an instance are accepted only after you have been in it for 5 seconds, so you do
  not collect those of one you leave right away. Every loading screen starts that wait again. The question
  about unfinished ones comes as soon as you search again in the Dungeon Finder, else 10 seconds after you left,
  and never in the middle of the next instance. Set both waits between "at once" and 60 seconds in the Hero Board
  settings.
- Copy Affixes: a new page that puts your learned affixes on spare gear, so you can trade it. It says "Copy all 42 -
  requires 37 items", how many of each kind and what the engraving costs, for all of them or for what you search.
  "Engrave next" does one copy for each click and names the affix, the item and the price before. Only gear in your
  bags that is not soulbound and has no affix is used, rare items first. Also with `/be copy`.
- Skill tree: the tooltip of a class says how many Soul Ashes it still needs for level 90.

### Changed
- The BetterEbon window is a little wider.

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
