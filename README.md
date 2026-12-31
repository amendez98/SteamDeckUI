<p align="center"><img src="logo.png" alt="Pixel art Steam Deck" width="480"></p>

# Steam Deck UI

A small addon for WoW Forever (Interface 16001) that cleans up the gamepad UI for playing on a Steam Deck. Almost all of it only changes how things look (the exceptions are X at the bank and the auction house, the Clean Up Bags icon and the radials), and hidden controller buttons still work.

## What it does

**Controller action bar** (`ActionBar.lua`)
- Hides the LB / RB targeting buttons at the top left and top right.
- Hides the round class buttons at the bottom left and bottom right, and the button combos under them. Hovering over where they were shows no tooltip.
- No macro names on the buttons, on the mouse and keyboard bars too.
- Keeps the bar at the big size of Blizzard's "Scaling" option all the time. Turn Scaling off in Edit Mode so it no longer shrinks when you open bags, chat or menus.

**Chat window** (`Chat.lua`)
- No background, border or scroll bar.
- The Combat Log tab is gone (no tooltip, no clicks), and each other tab shows only while the mouse is over that tab.
- No LB / RB tab hints and no controller button legend.
- The window can be dragged past the screen edge in Edit Mode.
- Short channel names: [Gen] for General, and initials for the rest, such as [T] for Trade and [LFG] for LookingForGroup. Guild is [G] in the guild color, party [P] and party leader [PL]. The typing box shows them the same way.
- No "Changed Channel" lines when you move to another zone. Messages about joining or leaving a channel still show.
- Each message fades out after 30 seconds. They all come back while chat is selected with the controller or the mouse is over it.

**Typing box** (also `Chat.lua`)
- Shows only its text, in the same font and size as the chat.
- Opens in the top left corner of the screen, as close to the edges as chat in the bottom left corner, so the Steam keyboard doesn't cover it. It shows only while you type, and the chat messages stay where they are. Works from the keyboard and from the controller's radial menu. For that it sets the game's Chat Style to IM Style.
- Enter opens it, and Enter closes it again, sending what you typed first. In combat the game doesn't let an addon close it, so use Escape or B there.
- The gamepad's yellow arrow is hidden while it points at the typing box.

**Objective tracker** (`ObjectiveTracker.lua`)
- Hides the "All Objectives" title and each section title ("Quests", ...), with their art and collapse buttons. The quests themselves stay.
- The list slides right until its longest line is a small margin from the tracker's right edge. Quest item buttons keep the same margin.
- In Edit Mode, the tracker's box starts at the first quest and leaves out the empty space above it.

**Quest order** (also `ObjectiveTracker.lua`)
- Lists tracked quests in the same order as the quest list next to the map, also after a `/reload` and when you pick up a new quest. It re-tracks the quests to get that order, only out of combat and only when the order is wrong.

**Quest options menu** (`QuestMenu.lua`)
- Fixes the menu you get by pressing Y on a quest in the Quest Log: its background was squeezed to a thin strip, so its text overlapped the quest list.

**Tooltips** (`Tooltip.lua`)
- No health bar under a unit's name.
- No "<Right click for Frame Settings>" line when hovering the player or target frame.
- Players' names are in their class color.
- A key turns item tooltips off and on (bags, gear, vendors, loot, items on the action bar, and the "Equipped" comparison next to them). Spell, player and NPC tooltips stay. Set the key in Options > Keybindings > Steam Deck UI > Item Tooltip Toggle (`Bindings.xml`). A short message at the top of the screen says whether they're on or off. Your choice is remembered.

**Bags** (`Bags.lua`)
- The controller's combined bag shows only your items: no backpack button, bag slots or key ring button, and the window shrinks to fit.
- While you hold a bag on the cursor, the bag slots come back so you can drop it on one.
- Opening the bag or pressing LB / RB puts the cursor on items, never on a hidden button.
- A Clean Up Bags icon next to the search box, the same as the bank's. Tap it, or press up from the top right item and then A. In combat only tapping works.

**Bank** (`Bank.lua`)
- While the bank is open, X moves the selected item from your bags to the bank, or back. Blizzard's X skips most items, such as crafting materials, and does nothing in the bank. In combat, X does what Blizzard set it to. The button hints under the bag don't change.

**Auction house** (`Auction.lua`)
- While the auction house is open, X on an item in your bags puts it in the sell window, also from the Buy tab. Blizzard's X skips most items, such as crafting materials. On items you can't sell there, and in combat, X does what Blizzard set it to. The button hints under the bag don't change.

**Consumables radial** (`Consumables.lua`)
- A radial with 8 items, opened by a macro called Consumables that the addon makes for you.
- To put an item on it, press Y on the item in your bag and pick "Add to Consumables", at the top of the menu (`ConsumablesMenu.lua`). The same option takes it off again. It shows for items you can use, but not for gear, and not in combat.
- Press the macro's button twice, without aiming, to use the item you picked last. The button on the bar shows that item's icon, so you know what you'll get.
- Saved for each character. When it's full, a new item takes the place of one you've run out of.

**Quick chat radial** (`QuickChat.lua`)
- A radial with 8 things to say, opened by a macro called Quick Chat that the addon makes for you. They go to party chat in a group, and to say otherwise.
- The message you aim at shows above the radial before you let go. The messages are at the top of `QuickChat.lua`.

**Both radials** (`Radial.lua`)
- They look and work like Blizzard's aura and blessing one. Aim with the right stick and let go. A also uses the spot you aim at; B or pressing the stick closes it, and so does the quick chat button again.
- While one is open, the game's `GamePadStickAxisButtons` setting is on. Your own setting comes back when it closes.

**Player frame** (`PlayerFrame.lua`)
- Hidden unless the mouse is over it, you're in combat, have a target, are casting, or your health or power isn't at rest (mana, energy or focus below full, rage above empty). Works for every class and druid form. The game keeps your health number secret from addons, so the game itself works out that part of the transparency.

**Nameplates** (`Nameplates.lua`)
- In a group, an enemy that's fighting but isn't on you has a purple health bar. That includes enemies on a party member that you haven't hit yet. It goes back to its normal color once it's on you.

**Info window** (`InfoWindow.lua`)
- The AddOns button by the minimap lists the addon, with its logo (`icon.tga`), and so does the AddOns list. Choosing it opens a small window with the logo (`logo.tga`), a summary of the addon, its version and a Reload UI button, the same as typing `/reload`. B, Escape or the X closes it. It can't be opened in combat. For a new version, change `Version` in `SteamDeckUI.toc`.

`Core.lua` holds the shared helpers and starts everything at login.

## Install

On a Steam Deck with WoWDeck: Get Addons > Manual Install > From a link, and enter `amendez98/SteamDeckUI`. Updates then show up in WoWDeck.

By hand: copy the `SteamDeckUI` folder to `World of Warcraft/_forever_/Interface/AddOns/`, then restart the game (a `/reload` is enough when you only update files that were already there).

Set these yourself in Edit Mode (Esc > Edit Mode):
- Gamepad action bar > Scaling: off. The addon keeps the bar big; with Scaling on, Blizzard's shrinking comes back. (Edit Mode settings are left to you: changing them from an addon can get it blocked.)
- Put the chat in the corner.

## Why it hides instead of changing things

Blizzard's gamepad and chat code blocks addons that change its values or move its protected frames. So the addon mostly sets transparency to 0 and reacts after Blizzard acts, using `hooksecurefunc`. The few places that do move or resize things (the bag grid, the quest list, the quest options menu, the typing box, the action bar size) only touch frames the game allows, and leave them alone during combat where needed. The part names it uses come from Blizzard's own Forever UI source.
