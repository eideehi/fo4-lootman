# LootMan User Guide

LootMan is a Fallout 4 mod that automates nearby item collection. It can loot
loose objects, corpses, and containers, then deliver matching items to LootMan,
the player inventory, or a nearby workshop depending on your settings.

## At a Glance

- Automatic looting for nearby world objects, corpses, and containers.
- Filters for object types, inventory item types, and selected advanced item
  categories.
- Optional delivery to the player inventory or workshop-linked workflows.
- MCM pages for setup, looting filters, utilities, system actions, and hotkeys.
- A craftable settings holotape with keyboard, mouse and gamepad controls.
- In-game uninstall support for clean removal and broken-install recovery.

This guide is for players. Build steps, release packaging, and contributor
workflows are documented elsewhere in this repository.

## Requirements

LootMan ships a native F4SE plugin, Papyrus scripts, MCM configuration,
localized assets, and a FOMOD installer.

Before installing, make sure your setup supports the mod's current packaged
requirements:

- Fallout 4 with the runtime option exposed by the installer: `1.11.240`.
- MCM 1.43 or later if you want to use the optional Mod Configuration Menu.
- F4SE and a load order setup capable of loading native F4SE plugins.
- Address Library for F4SE Plugins with support for Fallout 4 `1.11.240`
  (`version-1-11-240-0.bin`).

This repository does not pin current third-party download links or exact
external dependency versions. Prefer the current instructions from each
dependency's own release page when setting up F4SE or MCM.

## Install and Update

### Installer Choices

The current FOMOD installer presents the following groups in order:

1. **About Compatibility** — a required acknowledgement of the 3.6.0 update
   compatibility notice. You cannot deselect it.
2. **Select the plugin and holotape language.** Choose English or Japanese for
   `LootMan.esp` and the holotape menu.
3. **MCM translation files** — required shared MCM text for supported Fallout 4
   language codes. German and Japanese include localized text; other
   non-English languages use English fallback text.
4. **Select your game version.** — `1.11.240` is the only supported runtime and
   is required. The packaged native plugin will not load on `1.11.221`,
   `1.10.163`, or other runtimes.
5. **Do you want to install the papyrus source code?** — choose `No`
   (recommended) or `Yes`. Papyrus source files are not needed for normal play.

### Updating From Older Versions

LootMan 3.6.0 supports overwrite updates from LootMan 2.x and earlier 3.x
releases.

LootMan 3.6.0 does not support overwrite updates from LootMan 1.x. If you are
upgrading from 1.x, uninstall 1.x and make a clean save before installing
3.6.0.

When a save from 3.2.0 or earlier is loaded under 3.3.0, the settlement-looting,
carry-weight-limit, and pickup-message settings are renamed and their On/Off
meaning is flipped automatically, so your effective behavior does not change —
for example, a save that previously kept looting past the carry-weight limit
will show `Enable Carry Weight Limit` as Off after the update. If you later
downgrade to 3.2.0, the old settings still hold your pre-3.3.0 values; if you
then upgrade again, the three new settings are recomputed from those old
values, so any changes you made on 3.3.0 in between are lost.

When a save from 2.x is loaded under 3.6.0, the v3.0.0 save migration can
change two MCM settings:

- If your 2.x save was using manual-only looting (`Looting Interval` set to
  `0`), `Enable LootMan` is turned off and `Looting Interval` is reset to
  `1.0` seconds. Open `General Settings` and turn `Enable LootMan` back on if
  you want recurring looting to resume.
- `Display Pickup Messages` may be re-derived from your prior configuration.
  If pickup messages are now hidden or shown when you did not expect, adjust
  it in `General Settings`.

If you are removing LootMan completely or troubleshooting a broken install, use
LootMan's in-game uninstall flow before reinstalling or removing files.

## What LootMan Does

### Nearby Looting

When enabled, LootMan runs recurring looting passes around the player. It can
inspect nearby loose objects, corpses, and containers, then take items that pass
your configured filters. Anything the game would count as stealing is skipped,
except plants.

The Execute Looting hotkey runs one manual looting pass each time it is pressed.
This is useful when you want direct control instead of waiting for the recurring
interval.

### LootMan Inventory and Delivery

LootMan can hold collected items, move items to the player inventory, or work
with a nearby workshop link. General settings control range, the carry-weight
limit, pickup sounds, pickup-message display, settlement looting, and
locked-container handling.

### Workshop Linking

LootMan can link or unlink with a nearby workshop. Workshop linking is used by
delivery and utility workflows that move items between the player, LootMan, and
the workshop.

If linking fails, move closer to the intended workshop and try again.

When `Automatically Link / Unlink To Workshop` is on, the link is updated as
you travel: the previously auto-linked workshop is unlinked and a new
player-owned workshop at your current location is linked. The link and unlink
notifications include the workshop's location name.

### Utility Actions

LootMan includes MCM utility actions for item movement and scrapping:

- Move Items moves all items or a selected item type between the player,
  LootMan, and nearby workshop inventories.
- Scrap Items scraps all items or selected weapon, apparel, or junk categories
  from the selected player, LootMan, or nearby workshop inventory.

Move Items and Scrap Items leave quest items in your inventory even when
you list them under **Allow quest items**. That setting still lets LootMan
collect and deliver eligible quest items.

For favorite or equipped weapons and apparel, both utilities keep the
marked copy. Spare copies can move or be scrapped, even with identical mods.
Move Items keeps the entire favorite or equipped stack of consumables,
ammunition, grenades, Molotovs and mines. The game determines which weapons
are thrown. Changing the grenade or mine loot filters won't change how many
you keep.

After loading a save, give LootMan a few seconds to initialize before
starting a utility. Choose different inventories for the source and destination
of a move. Close MCM to let the utility run. With `Display System Message` on,
LootMan reports when processing finishes, even if no items matched. If it
cannot find the selected workshop, it reports that and skips the action.
Utilities cannot start during initialization, after uninstall, or while
another utility is running.

### The LootMan Trunk

LootMan ships a world object called **LootMan Trunk**. Activating it opens the
LootMan workshop inventory, the same container that workshop-linked delivery
and utility workflows use.

The trunk's in-world placement is defined by `LootMan.esp`. Look for it in
your in-game workshop build menu in settlements where you intend to use
workshop-linked workflows.

The workshop menu entry is stored as static ESP workshop menu records.
In-game uninstall clears LootMan runtime state. It cannot remove those already-loaded
static workshop menu records from an existing save after `LootMan.esp` has been
loaded.

## How to Use LootMan

For setup without MCM, play **LootMan Configuration** in the Pip-Boy.
See [Config Holotape](#config-holotape) for controls and the menu layout.

If you use MCM instead, follow these steps.

1. Install LootMan with the normal product DLL.
2. Load the game, open MCM, and go to `LootMan`.
3. Check `System`. The status should show that LootMan is installed.
4. If LootMan is not installed after exiting Vault 111, use
   `System -> Force Install`.
5. Open `General Settings` and turn on `Enable LootMan`.
6. Set your looting range, carry-weight behavior, delivery preference, and
   workshop behavior.
7. Open `Looting` and choose which object, inventory, and item categories
   LootMan may take.
8. Assign optional hotkeys from `Hotkeys`.
9. Close MCM and play normally.

If an MCM page says a feature is unavailable, LootMan is not ready to use or has
already been uninstalled.

## Configuration

LootMan configuration is organized by MCM page. Numeric ranges below are the
limits enforced by the MCM sliders.

If LootMan's F4SE plugin is not loaded, none of these settings can do anything,
so MCM does not offer them: the main page opens on the `Native Plugin` warning,
and `General Settings`, `Looting`, `Utility` and `Hotkeys` show that same
warning in place of their controls. Only `System` stays complete, because
`Force Install` and `Uninstall` are what you may still need. LootMan also shows
a `LootMan Is Not Working` message box a few seconds into each session, so the
failure is visible without opening MCM at all. Everything returns by itself on
the first save load after the plugin loads.

### General Settings

| Control | Type | Range / Step | Purpose |
| --- | --- | --- | --- |
| `Enable LootMan` | switch | on / off | Master switch for recurring looting and most throttled system messages. When off, recurring looting stops. The `Execute Looting` hotkey still runs a manual pass each press because it forces the looting call; the other hotkeys (toggle enable, open inventory, toggle workshop link, dump diagnostics) also keep working. |
| `Display System Message` | switch | on / off | Suppresses LootMan's throttled HUD messages and the immediate workshop link/unlink and utility-complete messages. Install and uninstall completion messages bypass this toggle when the native plugin is loaded. |
| `Native Log Level` | dropdown | Trace, Debug, Info, Warn, Error, Critical, Off | Controls the native DLL log level. Changes are saved to `Data/F4SE/Plugins/LootMan/config.json`. |
| `Play Pickup Sound` | switch | on / off | Plays sound effects when items are looted. |
| `Play Container Animation` | switch | on / off | Plays the open animation on containers LootMan loots from, if they are in your view. |
| `Looting Range` | slider | 1.0 – 256, step 0.5 (meters) | Distance from the player searched on each looting pass. The native plugin clamps the effective range at 200 meters, so slider values above 200 do not enlarge the search beyond 200 meters in 3.6.0. |
| `Carry Weight` | slider | 100 – 10000, step 100 (pounds) | LootMan's maximum carry weight. |
| `Enable Carry Weight Limit` | switch | on / off | When on, LootMan loots an item stack only if the whole stack still fits under the limit: the `Carry Weight` setting with workshop delivery, or the player's own carry capacity with delivery to player. While that limit is already exceeded, nothing is looted, not even weightless items. With workshop delivery LootMan also stops looting and shows the overweight HUD message while the workshop container is already above `Carry Weight`. Activator objects are not looted while this is on. |
| `Loot Is Deliver To Player` | switch | on / off | When on, looted items are added to the player inventory instead of LootMan's inventory. Shipments still go to the LootMan workshop container; see `Shipment Interception` below. |
| `Display Pickup Messages` | switch | on / off | When on, Fallout 4's native pickup messages are shown while LootMan loots items or delivers them to the player. |
| `Enable Looting In Settlements` | switch | on / off | When on, LootMan also loots objects in settlements and near workshops. Containers you built there are left alone. |
| `Automatically Link / Unlink To Workshop` | switch | on / off | When on, LootMan links and unlinks with the workshop at your current location automatically as you travel. |
| `Pause Looting In Workshop Mode` | switch | on / off | When on, automatic looting pauses while the workshop build menu is open. The `Execute Looting` hotkey still runs a manual pass. Turn this on if the settlement build menu feels slow. |
| `Unlock Locked Container` | switch | on / off | When on, LootMan consumes Bobby pins to unlock containers that you have the Locksmith perks to pick. Pins are taken from the player inventory first; if the player has none, LootMan falls back to pins stored in the LootMan workshop container. |

### Looting

The Looting page has four sections.

**Looting Interval**

| Control | Type | Range / Step | Purpose |
| --- | --- | --- | --- |
| `Looting Interval` | slider | 0.1 – 10, step 0.1 (seconds) | Interval between recurring looting passes. Recurring looting stops when `Enable LootMan` is off; hotkey looting still works. |

**Native Looting Budget**

These controls cap how much work the native looting pass may do each interval.

| Control | Type | Range / Step | Purpose |
| --- | --- | --- | --- |
| `Use Time Budget` | switch | on / off | When on, the count limits below are ignored and each pass stops after the time budget. |
| `Time Budget` | slider | 0.5 – 30, step 0.5 (milliseconds) | Maximum native processing time per pass. Used only while `Use Time Budget` is on. |
| `Max Objects Per Pass` | slider | 1 – 256, step 1 | Maximum number of nearby objects the native pass may process per interval. |
| `Max Containers Per Pass` | slider | 0 – 64, step 1 | Maximum number of containers processed per pass. Set to 0 to skip containers. |
| `Max Corpses Per Pass` | slider | 0 – 64, step 1 | Maximum number of dead actors processed per pass. Set to 0 to skip corpses. |
| `Max Activators / Flora Per Pass` | slider | 0 – 128, step 1 | Maximum number of activators and flora processed per pass. Set to 0 to skip both. |

Even with `Use Time Budget` off, an internal safety ceiling can still stop a pass early on an unusually large container or corpse, so a `hit_time_budget` indicator may appear in logs regardless of that setting.

If a pass runs out of time while scanning or transferring an inventory, LootMan
holds that inventory for 15 seconds. If it is still nearby and on hold, the next
pass starts just beyond it and wraps back to closer objects. This lets LootMan
reach items behind several large inventories.

**Object Filter**

Enables or disables looting for each type of object placed in the world.

- `Allow Looting Of Activator Object`
- `Allow Looting Of Chemistry / Food Object`
- `Allow Looting Of Ammo Object`
- `Allow Looting Of Apparel Object`
- `Allow Looting Of Book Object`
- `Allow Looting Of Container Object`
- `Allow Looting Of Flora Object`
- `Allow Looting Of Ingredient Object`
- `Allow Looting Of Key Object`
- `Allow Looting Of Junk / Mod Object`
- `Allow Looting Of Corpse Object`
- `Allow Looting Of Weapon Object`

**Inventory Filter**

Enables or disables looting per item type when LootMan reads inventories of
corpses and containers. The inventory filter does not include Activator,
Container, Flora, or Corpse, because those categories only apply to objects in
the world, not items inside an inventory.

- `Allow Looting Of Chemistry / Food Item`
- `Allow Looting Of Ammo Item`
- `Allow Looting Of Apparel Item`
- `Allow Looting Of Book Item`
- `Allow Looting Of Ingredient Item`
- `Allow Looting Of Key Item`
- `Allow Looting Of Junk / Mod Item`
- `Allow Looting Of Weapon Item`

**Advanced Filter**

Item-level toggles applied on top of the inventory and object filters.

- Equipment:
  - `Legendary Only` — when on, only legendary armor and weapons are looted.
  - `Always Looting Explosives` — when on, explosives are looted even while
    `Legendary Only` is on.
  - `Always Looting Clothing` — when on, configured clothing is looted even
    while `Legendary Only` is on. Off by default.
- Chemistry / Food: `Alcohol`, `Chemistry`, `Food`, `Nuka-Cola`, `Stimpak`,
  `Syringer Ammo`, `Water`, `Other`.
- Book: `Perk Magazine`, `Other`.
- Junk / Mod: `Bobblehead`, `Other`.
- Weapon: `Grenade`, `Mine`, `Other`.

### Utility

The Utility page exposes two actions. Each action displays a busy notice while
running, and shows a completion message when it finishes.

**Move Items**

| Control | Choices |
| --- | --- |
| `Source Inventory` | Player, LootMan, Workshop |
| `Destination Inventory` | Player, LootMan, Workshop |
| `Item Type To Move` | All, Weapon, Apparel, Chemistry / Food, Junk, Mod, Ammo, Book, Key |
| `Execute Move Items` | Button. Close MCM after starting. |

**Scrap Items**

| Control | Choices |
| --- | --- |
| `Target Inventory` | Player, LootMan, Workshop |
| `Item Type To Scrap` | All, Weapon, Apparel, Junk |
| `Execute Scrap Items` | Button. Close MCM after starting. |

Scrap intentionally omits Chemistry / Food, Mods, Ammo, Book, and Key.

### System

The System page shows installation status and exposes install and uninstall
actions:

- Status reads `[ LootMan Is Not Installed ]`, `[ LootMan Is Installed ]`, or
  `[ LootMan Is Uninstalled ]`.
- A `Native Plugin` section appears only when LootMan's F4SE plugin is not
  loaded. It warns that settings still respond while nothing is ever looted,
  and points at the runtime, `lootman.dll`, and Address Library requirements.
  LootMan re-checks this on every save load, so the section disappears by
  itself once the plugin loads. The System page keeps every control while the
  warning is up: this is the page `Force Install` and `Uninstall` live on.
- The `Force Install` section exposes an `Execute Force Install` button.
  Use it if LootMan is not installed after exiting Vault 111.
- The `Uninstall` section exposes an `Execute Uninstall` switch. Turning it on
  reveals a warning and a `[ Yes ]` button that starts LootMan's in-game
  uninstall process, clears LootMan runtime state, and disables runtime LootMan
  behavior.

Use the in-game uninstall process before removing the mod or before
reinstalling to troubleshoot a broken setup.

### Hotkeys

All hotkeys ship unbound and accept modifier keys. Assign them from the Hotkeys
page.

| Hotkey | Behavior |
| --- | --- |
| `Toggle Enable LootMan` | Toggles `Enable LootMan` on and off. |
| `Open LootMan's Inventory` | Opens LootMan's inventory. |
| `Toggle Link To Workshop` | Switches the link status between LootMan and a nearby workshop. |
| `Toggle Execute Looting` | Runs one looting pass per key press. |
| `Dump Nearby Object Diagnostics` | Writes detailed nearby object diagnostics to the LootMan log. Use this only when troubleshooting. |

Hotkey actions do nothing when LootMan is not installed, not initialized, or
already uninstalled.

### Config Holotape

Play **LootMan Configuration** from the Pip-Boy. The holotape uses the language
selected in the installer and works independently of MCM. Both interfaces
change the same LootMan settings. Reopen the menu to see changes made elsewhere.
The native log level applies across saves.

LootMan gives you a tape on installation. Existing tapes also open the new
menu. If you need a replacement, craft one for free at a Chemistry Station
under **Utility**.

| Menu | Available options |
| --- | --- |
| General | Automatic looting, messages, sound, container animation and log level |
| Looting | Search radius, interval, delivery, weight, locks, settlement behavior and processing limits |
| Loot filters | World objects, inventory items, filters for individual item types and JSON item rules |
| Utilities | Move or scrap items by inventory and category |
| Hotkeys | Bind the five actions listed above for this save |
| System | View recently collected and skipped items, check status, force installation or uninstall |

Use the arrow keys, left stick or D-pad to move and adjust values. Select a
group with Enter, A or a click. Long lists scroll as you move past the top
or bottom row. The mouse wheel scrolls one row at a time and Page Up or
Page Down moves up to six rows. The wheel no longer changes values.
Tab or B goes back one level and closes the tape at the top level.
Changes apply as you make them. If a write times out, the menu pauses further
changes. Close and reopen the tape to check the saved values before continuing.

Press **R** on the keyboard or **Y** on the controller to restore the
selected setting to its default. During hotkey capture these buttons can
still be assigned. To restore a whole category, click **Reset category** or
move down past the last row to **Back**, then move left. The confirmation
shows how many settings will change, including those outside the visible
list. Other categories keep their settings. Resetting Hotkeys clears the
holotape bindings. Resetting General also restores the shared log level to
Info. If a reset stops partway through, reopen the tape to check which
settings were saved.

Drag a slider or hold left or right to accelerate. Hold Shift or LB for ten
steps at a time, or Ctrl or RB for a hundred. For example, at the default
0.5 meter step, Shift and Right add 5 meters. Hold **Alt** or **LB + RB**
together for one tenth of a step. This gives 0.05 meters for range, 0.01
seconds for interval, 0.05 milliseconds for time budget and 10 pounds for
carry weight. Object counts always change by at least one.

Select a hotkey and release the button that opened the prompt. Press the
desired key, combination such as Shift+P, or gamepad button. To bind a
modifier by itself, press and release it alone. In gameplay, tap that
modifier for at most 0.45 seconds to trigger the action.
Esc or B cancels capture. Outside capture, use Clear, Delete or X to remove
the binding. Holotape bindings start empty and are saved separately from
MCM bindings. Assign each action in just one menu. If both menus trigger
the same action within 0.2 seconds, LootMan can treat them as a single press.

Move, scrap, force install and uninstall open a confirmation screen with
Cancel selected. Review the inventory and category before confirming.
Moving and scrapping keep the holotape open. The bar animates while the
operation runs and fills when it finishes. Scrapping destroys the original
items. If the menu says the action did not respond, a late acknowledgment
cannot start it. **Result unknown** means the menu authorized the operation
but received no result. Check your items before trying again.
For force install and uninstall, exit the Pip-Boy or terminal after
confirming to let the action finish. Follow [Uninstalling](#uninstalling) before removing the mod
files.

#### Edit item rules on the holotape

Open **Loot filters → JSON item rules** and choose a setting. For example,
to leave pencils in the world, select **Exclude items**.

1. Set **List** to **Available**. You can find items from loaded plugins
   even if neither you nor LootMan has one.
2. Choose **Search by name or ID**. Enter part of a name, plugin filename
   or local hex ID. Search covers every page. Check the plugin and ID in
   the selected row's details to distinguish items with the same name.
3. Select the item and confirm **Add**. To undo the change, switch to
   **Listed**, select the entry and confirm **Remove**.

Saved changes apply immediately to looting, item classification and
notifications across all saves. LootMan stores changes for each setting in
`Data/LootMan/Holotape/rules.json`. Removing a default or a shared list
member affects only that setting. Adding it back restores its original
membership. The original JSON files and shared lists stay intact.

If saving fails, the previous rules stay active. Check that the folder
is writable. After editing a file outside the game, restart Fallout 4
before making more changes. Back up `rules.json` before moving it out of
the folder to restore all original rules.

#### Recently collected items

Open **System → Recently collected items** to see up to 100 different item
entries picked up by LootMan since loading, newest first. Pickups of the same
game form (Form ID) with the same displayed name add to one total and move
that entry to the top. When the list drops an older entry, the next pickup
of that item starts a new total with the quantity picked up. The list excludes
deliveries, manual transfers and asynchronous activations whose contents
LootMan cannot identify.

#### Recently skipped

Open **System → Recently skipped** to review up to 100 items and containers
that LootMan skipped since loading. Select a row to see the source reference
ID and, for inventory items, the source name. The list uses base item names.
The same item in two containers has two rows. Seeing the same item at the
same source again only updates the row when the reason changes. Picking it
up later leaves the record in the history.

Use left or right on **Reason** to filter the list.

| Reason | What happened |
| --- | --- |
| Excluded | An exclusion matched the form or a keyword. Open sealed Vault 111, 114, 118 and 88 suit packages by hand to receive the wearable suits. |
| Short on pins | Neither the player nor the available workshop could cover the full cost on its own. |
| Locked | Automatic unlocking was off or the lock could not be opened, for example because a key or a higher Locksmith rank was required. |
| Quest item | LootMan left an item protected by a quest flag in place. |
| Weight limit | Adding the item or stack would have exceeded the carry limit. |

Only candidates checked during a scan can appear. Disabled categories,
unexamined contents of locked containers and passes skipped entirely because
of the carry limit do not generate individual entries.

#### Searching either history

Use **Category** in the collection history or **Reason** in the skipped
history to narrow the list. Open **Search by name**
and start typing part of a name in the field at the top. The count updates as
you type. Press **Backspace** to erase a character or **Delete** to clear the
field. **Show results** and **Cancel** stay at the bottom as you scroll.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Apply the search from any row | Enter | X |
| Cancel and keep the previous results | Tab or Esc | B |
| Choose a letter or activate the selected control | Shift+Enter | A |
| Switch between Kana and ABC | F2 | Left or right on Input mode |
| Convert trailing hiragana to kanji or restore the original reading when available | Space | Use the character grid |

Japanese starts in **Kana** mode and English starts in **ABC** mode. With
your Windows IME off, type `enpitsu` in Kana mode to enter `えんぴつ`. This
also matches `エンピツ`. Use ABC mode to enter Latin letters literally.

In the Japanese interface, opening the search field also asks the local
Microsoft Japanese IME for readings. For example, `じらい` can find
`対人地雷` without conversion. When the Space hint appears in Kana mode,
type `jirai` and press **Space** for the first conversion (usually `地雷`).
Press **Space** again before editing to return to `じらい`, or **Enter** to
search. A third **Space** inserts a literal space. ABC mode always inserts
spaces directly. Readings and conversions depend
on the installed dictionary and can be inaccurate for proper names.

If the service is unavailable, literal and kana searches still work.
Select kanji directly from the grid using the mouse, keyboard or gamepad.
The grid offers characters from the displayed names. It always uses the
original spelling, even when a reading matches.

## Behavior Reference

This section documents player-visible behaviors that are not captured by the
MCM controls alone.

### Install Gate

After a fresh game, the LootMan install process waits until either the player
is holding the Pip-Boy or the Institute Radio quest is running. The system
re-checks roughly every ten seconds until one of those conditions is met, then
runs the install and posts the installation HUD message. This is why a brand
new save can show `LootMan Is Not Installed` for a short time after exiting
Vault 111. If the wait is unusually long, use `System -> Force Install`.

### Locked Containers and Locksmith Perks

When `Unlock Locked Container` is on, LootMan only opens a locked container if
the player meets the corresponding Locksmith perk requirement and Bobby pins
are available. Pin availability is checked first against the player inventory
and then against the LootMan workshop container; the first source that holds
enough pins is debited:

| Lock level | Required perk | Bobby pins consumed |
| --- | --- | --- |
| Unlocked | none | 0 |
| Easy | none | 1 |
| Average | Locksmith 1 | 2 |
| Hard | Locksmith 2 | 3 |
| Very Hard | Locksmith 3 | 4 |

If the player has Locksmith 4 (Master), no Bobby pins are consumed regardless
of lock level. Containers that fail the perk or pin check are silently skipped;
LootMan does not post a HUD message for them.

### Automatic Workshop Link / Unlink

When `Automatically Link / Unlink To Workshop` is on, LootMan reacts to player
location changes:

- The previously auto-linked workshop is unlinked when you leave it.
- If the new location has a workshop you own, LootMan links to it.
- Link and unlink HUD messages include the workshop's location name (for
  example, `[LootMan] Workshop linked: Sanctuary.`).

If LootMan does not auto-link, use `Toggle Link To Workshop` near the intended
workshop.

### Shipment Interception

When a shipment listed in Fallout 4's `ShipmentItemList` form list reaches
LootMan's NPC reference, LootMan removes it there and adds a new one to the
LootMan workshop container. This happens in both delivery modes, so with
`Loot Is Deliver To Player` on, shipments still go to the workshop container
and not to the player. The regular delivery from LootMan's NPC leaves
shipments to this step.

This keeps looted shipments as shipments, so you decide when to turn them into
components. If an older installation missed the pickup event, the shipment
may still be on LootMan's NPC. Updating restores event registration for new
pickups. A manual pass does not retry old shipment events.

### Settlement Exclusion

Unless `Enable Looting In Settlements` is on, LootMan pauses looting when the
player enters a settlement location, a workshop-settlement location, or comes
near a workshop. The check reads location keywords and workshop proximity; it
does not test settlement ownership. A throttled reminder HUD message can appear
when entering such a location. Looting resumes when you leave the settlement, or
immediately if `Enable Looting In Settlements` is on.

### Carry-Weight Behavior

LootMan enforces carry weight differently depending on the delivery mode, and
only while `Enable Carry Weight Limit` is on:

- **Workshop delivery** (`Loot Is Deliver To Player` off, the default mode).
  LootMan adds the LootMan workshop container's inventory weight and the
  weight already waiting in LootMan's own inventory, and loots an item stack
  only when the whole stack still fits under the `Carry Weight` slider. A
  stack that does not fit is left where it is, while lighter items that still
  fit keep being looted. If the workshop container is already above the limit
  (for example after you stored items in it or lowered the slider), LootMan
  stops looting, including the `Execute Looting` hotkey pass, and a throttled
  overweight HUD message can appear. LootMan rechecks the workshop container
  about once a second while `Enable LootMan` is on, and looting resumes once
  its weight is no longer above the limit. The `Execute Looting` hotkey
  checks current capacity on every press, even while `Enable LootMan` is off.
  After freeing space, you can run a manual pass immediately.
- **Delivery to player** (`Loot Is Deliver To Player` on). Looted items pass
  through LootMan's own inventory and are handed to the player about once a
  second while `Enable LootMan` is on (shipments go to the LootMan workshop
  container instead; see `Shipment Interception` above), so the `Carry Weight`
  slider does not gate looting. Instead, the native plugin uses the player
  character's current carry capacity (the vanilla `CarryWeight` actor value,
  including any perks, equipment, or mods that change it). It adds the
  player's inventory weight and the weight waiting in LootMan's own inventory,
  and loots an item stack only when the whole stack still fits under that
  capacity, so heavy items are left where they are while lighter items keep
  being looted. Once the player is already over their carry capacity (for
  example after picking up items yourself or when a carry-weight effect wears
  off), nothing fits, so delivery-to-player looting stops entirely, even for
  weightless items, until you drop enough weight. This happens silently — the
  throttled `[LootMan] Maximum carry-weight has been exceeded.` message
  described above only tracks the workshop container, not the player, so it
  will not appear in this mode.

In both modes the handover from LootMan's own inventory uses the same limit: a
stack that no longer fits when it is handed over (for example because you
picked up or stored items in the meantime) stays in LootMan's inventory, still
counts against the limit, and is handed over once there is room. The automatic
handover runs only while `Enable LootMan` is on; the `Execute Looting` hotkey
also attempts the handover right after its manual pass, even while LootMan is
off.

LootMan's own looting never takes the workshop container (or, with delivery to
player, the player) over the limit. While `Use Time Budget` is off (the
default), every nearby object LootMan tries counts against the per-pass limits
even when nothing on it fits: a container or corpse whose eligible items are
all too heavy still uses a `Max Containers Per Pass` or `Max Corpses Per Pass`
slot, and a loose item that is too heavy still counts toward `Max Objects Per
Pass`. Because LootMan works from the nearest object outward, such nearby
objects can keep farther containers and corpses whose items would fit from
being looted until you free capacity or move closer to them.

While `Enable Carry Weight Limit` is on, LootMan does not activate activator
objects (`Allow Looting Of Activator Object`, including `/include/activator`
entries), because their loot cannot be weighed in advance. Flora is still
harvested when one unit of its produce fits. Skipped activators leave the
`Max Activators / Flora Per Pass` slots available for flora.

When `Enable Carry Weight Limit` is off (the default), neither check applies:
LootMan keeps looting regardless of either limit and shows no overweight
message.

### Uninstall Returns Items

Running `System -> Uninstall` attempts to move every item held by LootMan and
by the LootMan workshop container back into the player's inventory before
stopping LootMan's quest. After the native transfer, LootMan uses the game's
bulk transfer for remaining items such as holotapes. The native log records
the remaining counts in `uninstall_completed`. If `lootman.dll` did not load,
LootMan uses the game's bulk transfer for both inventories. In that case
there is no native completion message or log entry. Check your inventory
before removing the mod files.

### System Message Throttling

Each LootMan HUD message has its own throttle. By default the same message
cannot repeat within 30 seconds; after 600 seconds of silence the throttle
counter resets. If a HUD message you expected does not appear, it is most
likely throttled.

These messages bypass the throttle when `Display System Message` is on.

- Workshop link, unlink, and workshop not found messages.
- Utility processing complete.

Turning off `Display System Message` suppresses every throttled message and the
immediate workshop and utility messages above. Installation and uninstallation
completion messages bypass the toggle and require the native plugin.

### Native Plugin Config (`Data/F4SE/Plugins/LootMan/config.json`)

The native DLL reads and writes a JSON config relative to the Fallout 4
executable at `Data/F4SE/Plugins/LootMan/config.json`. The file is created with
default values the first time LootMan starts, and the MCM `Native Log Level`
dropdown writes to it.

Current schema:

```json
{
    "japaneseSearch": true,
    "log": {
        "level": "info"
    },
    "diagnostics": {
        "runtimeProbe": false
    }
}
```

Set `japaneseSearch` to `false` and restart Fallout 4 to skip all Microsoft
IME calls. Existing configurations without this key default to `true`.
This only affects reading lookup and Space conversion in Japanese search.

Accepted `log.level` values:

- String: `trace`, `debug`, `info`, `warn` (also `warning`), `error` (also
  `err`), `critical`, `off`.
- Integer: `0` through `6`, mapping in the same order as the string list.

The default is `info`. If the file is missing, the native plugin creates it
with default values the next time LootMan starts, at level `info`, without a
warning. If the file is malformed or contains an unknown value, the native
plugin logs a warning and starts the next session at `info`; the previous
level is not preserved across a bad hand-edit. If the file is missing or has
an unknown value, the MCM `Native Log Level` dropdown writes the level you
choose back to the file. If the file cannot be parsed as JSON, or its top
level is not a JSON object, the dropdown changes the level only for the
current session, and the next start is back at `info` until you fix or
delete the file by hand. Deleting the file is safe: it is recreated with
defaults the next time LootMan starts.

`diagnostics.runtimeProbe` is an investigation-only boolean and defaults to
`false`. LootMan reads it once at startup. When it is `true` at startup,
LootMan adds extra workshop diagnostics hooks, and while `log.level` is also
`trace` it writes trace records about workshop builds, such as resource checks
and component consumption, to the LootMan log. You can switch the log level to
`trace` later in a session, but the extra hooks are added only if the flag was
`true` when the game started. While these records are being written, the
workshop build menu can respond more slowly; the probe does not change looting
or building. Leave the flag `false` during normal play.

### Injection Data (`Data/LootMan/*.json`)

Injection data is separate from the native plugin config above. It is advanced
configuration for players and modlist maintainers who need to tune special
looting rules, exclusions, advanced item classification, or native pickup item
notification filters.

LootMan ships the default data as
`Data/LootMan/injection-data-default.json`. The native plugin loads regular
`.json` files from `Data/LootMan` on startup, in file-name order that ignores
letter case. Make edits while Fallout 4 is closed, then restart before testing.
Prefer a separate custom file, such as
`Data/LootMan/zzz-custom-injection-data.json`, instead of editing the packaged
default file directly; back up local edits before updating.

Name a custom file so that it sorts after `injection-data-default.json`, for
example with a `zzz-` prefix. A file whose name sorts before it, such as
`custom.json` or `injection-data-custom.json`, loads earlier, and the default
file's replace-style settings, such as `/notify/category`, then replace that
file's values.

Injection data refines special cases. It does not globally override disabled
MCM object or inventory categories, native preconditions, settlement exclusion,
locked-container checks, carry-weight checks, or advanced subtype toggles. For
example, adding a form to a subtype list helps LootMan classify it, but the
matching MCM subtype still needs to be enabled before LootMan takes it.

Use identifiers in this format:

```text
PluginFilename|localHexFormID
```

The filename can be an `.esm`, `.esp`, or another loaded plugin filename. The
form ID is hexadecimal and belongs to that source plugin's local record, not
the current load-order-prefixed runtime ID. For example,
`Fallout4.esm|03000C` refers to the `03000C` record from `Fallout4.esm`.

Custom files should use arrays of strings:

```json
{
    "include": {
        "activator": [
            "Fallout4.esm|03000C"
        ]
    },
    "exclude": {
        "form": [
            "Fallout4.esm|1A62D4"
        ]
    },
    "notify": {
        "item": [
            "Fallout4.esm|03000C"
        ],
        "category": [
            "ALCH",
            "AMMO",
            "MISC"
        ],
        "legendary-equipment": true
    }
}
```

List paths add array values across sorted files. Do not use scalar strings in
custom files unless you intentionally want to replace that path. The
recommended player format is arrays.

`/notify/category` replaces the previous category mask whenever a later sorted
file contains it. Use the full final category list in that file. Supported
tokens are `ALCH`, `AMMO`, `ARMO`, `BOOK`, `INGR`, `KEYM`, `MISC`, and `WEAP`.
`/notify/legendary-equipment` replaces the previous boolean whenever a later
sorted file contains it. Use the final `true` or `false` value in that file.

Supported paths:

| JSON pointer | Values | Behavior |
| --- | --- | --- |
| `/include/activation-block` | Forms or keywords | Allows listed activation-blocked or activation-ignored objects through that special protection. |
| `/include/activator` | Forms or keywords | Allows listed activator objects to be considered for looting. |
| `/include/featured-item` | Forms or keywords | Allows listed featured items through the featured-item protection. |
| `/include/quest-item` | Forms or keywords | Allows matching quest items and quest-flagged world objects through the quest check for collection and delivery. Quest items in the player's inventory remain protected from moving and scrapping. |
| `/include/unique-item` | Forms or keywords | Allows listed unique items through the unique-item protection. |
| `/include/legendary-only-exception` | Forms or keywords | When the `Always Looting Clothing` option is on and `Legendary Only` is on, allows matching `ARMO` (clothing-like apparel) to be looted even though it is not legendary. Applies to `ARMO` only; weapons keep the `Always Looting Explosives` exception. Every other filter still applies. Accepts `"$list:<name>"` references. |
| `/exclude/form` | Forms | Prevents listed forms from being looted. |
| `/exclude/keyword` | Keywords | Prevents forms or objects with listed keywords from being looted. |
| `/notify/item` | Forms or keywords | Shows native pickup item notifications when a looted item matches one of these entries. |
| `/notify/category` | Category tokens | Replaces the native pickup item notification category mask. |
| `/notify/legendary-equipment` | Boolean | Shows native pickup item notifications for legendary armor and weapons when `true`. |
| `/alch-type/alcohol` | Forms or keywords | Classifies matching chemistry / food items as Alcohol for the Advanced Filter. |
| `/alch-type/chemistry` | Forms or keywords | Classifies matching chemistry / food items as Chemistry. |
| `/alch-type/food` | Forms or keywords | Classifies matching chemistry / food items as Food. |
| `/alch-type/nuka-cola` | Forms or keywords | Classifies matching chemistry / food items as Nuka-Cola. |
| `/alch-type/stimpak` | Forms or keywords | Classifies matching chemistry / food items as Stimpak. |
| `/alch-type/syringe-ammo` | Forms or keywords | Classifies matching chemistry / food items as Syringer Ammo. |
| `/alch-type/water` | Forms or keywords | Classifies matching chemistry / food items as Water. |
| `/book-type/perk-magazine` | Forms or keywords | Classifies matching books as Perk Magazine. Prefer this spelling in new custom files. |
| `/book-type/park-magazine` | Forms or keywords | Compatibility spelling accepted by LootMan and used by the shipped default file; it maps to Perk Magazine. |
| `/misc-type/bobblehead` | Forms or keywords | Classifies matching junk / mod items as Bobblehead. |
| `/weap-type/grenade` | Forms or keywords | Classifies matching weapons as Grenade. |
| `/weap-type/mine` | Forms or keywords | Classifies matching weapons as Mine. |

The `notify` paths control native pickup item notifications only. They do not
change the system HUD message table or the `Display System Message` behavior
described later in this guide.

#### Reusable Lists and the Legendary Only Exception

Define reusable named lists in a top-level `"lists"` object, then reference them
from any include or exclude array with a `"$list:<name>"` token. List names may
contain letters, digits, `_`, and `-`. References are expanded after all sorted
files load and before form resolution, so a list can be defined in one file and
referenced from another.

```json
{
    "lists": {
        "my-clothing": [
            "Fallout4.esm|0010E9"
        ]
    },
    "include": {
        "legendary-only-exception": [
            "$list:my-clothing",
            "Fallout4.esm|0010E9"
        ]
    }
}
```

Like other paths, list arrays merge across sorted files and a scalar string
replaces that list. Lists may reference other lists. A missing reference, a
cyclic reference, a malformed list name, or a non-string entry is logged and
skipped (degraded mode) without stopping the rest of the load.

`/include/legendary-only-exception` is the path this is wired to by default. It
takes effect only when the `Always Looting Clothing` MCM option (Equipment) is
enabled; that option is off by default, so upgrading LootMan does not start
looting clothing until you turn it on. When it is on and `Legendary Only` is
enabled, any `ARMO` record matching this path is looted even though LootMan
otherwise skips non-legendary armor and weapons (grenades and mines still follow
`Always Looting Explosives`), so configured clothing comes through while ordinary
armor stays excluded. This is a Legendary Only exception only: it does not bypass
exclusions, protections, disabled MCM categories, settlement exclusion,
locked-container checks, or carry-weight checks, and it never affects weapons.

The shipped default file defines two lists for this path, `vanilla-clothing` and
`vanilla-dog-apparel`, covering base-game and DLC apparel. To adjust coverage,
define your own list (or extend one) and reference it. There is no single
reliable clothing keyword in Fallout 4 — `ApparelTypeClothing` is not applied to
all clothing — so identify apparel by form ID or by a keyword you have verified.

LootMan logs a JSON parse error and skips the malformed injection file.
Other valid files can still load. Invalid entries and unresolved form
identifiers are logged and skipped where possible. A missing `Data/LootMan`
directory can prevent the plugin from loading. Restore the packaged directory
and `injection-data-default.json` to recover the default rules.

## Troubleshooting

Check MCM first:

- If LootMan is not installed after exiting Vault 111, use
  `System -> Force Install`. The install gate above explains why this can
  happen on new saves.
- After updating from LootMan 2.x, check that `Enable LootMan` is on. The
  v3.0.0 save migration can disable it when your 2.x save was using
  manual-only looting.
- If LootMan says a feature is unavailable, confirm LootMan is installed and
  not already uninstalled.
- If a `LootMan Is Not Working` message box appears a few seconds after a load,
  or MCM shows the `Native Plugin` warning — on the main page, and in place of
  the controls on every page but `System` — LootMan's F4SE plugin is not loaded
  in this session: the ESP, the Papyrus scripts, and MCM itself still work, but
  all looting is native, so nothing is ever picked
  up and `Documents/My Games/Fallout4/F4SE/lootman.log` gets no new entries this
  session. A log file left over from an earlier session that did work can still
  be on disk, so finding one there does not mean the plugin loaded now. Check
  that Fallout 4 is runtime `1.11.240`, that `Data/F4SE/Plugins/lootman.dll` is
  present, and that Address Library for F4SE Plugins ships
  `version-1-11-240-0.bin`. Reinstalling LootMan does repair a missing or
  corrupted `lootman.dll`, but it changes nothing while the game runtime or the
  Address Library version is the mismatch. Fix whichever is wrong and restart
  Fallout 4.
- If no items are looted, check `Enable LootMan`, `Looting Range`,
  `Carry Weight`, `Enable Carry Weight Limit`, `Enable Looting In Settlements`,
  and the Object, Inventory, and Advanced filters on the Looting page.
- If heavy items are left behind, or nothing is looted at all, while
  `Loot Is Deliver To Player` is on and `Enable Carry Weight Limit` is on,
  check the player character's own carry capacity — delivery-to-player uses the
  vanilla `CarryWeight` actor value (perks, equipment, mods included),
  silently leaves behind any item stack that would not fit under it, and loots
  nothing, not even weightless items, while the player is already over it,
  regardless of the `Carry Weight` slider value. Turn off
  `Enable Carry Weight Limit` to bypass both the workshop-mode and player-mode
  carry-weight limits.
- If settlement objects are not looted, check `Enable Looting In Settlements`.
- If locked containers are skipped, confirm you have the matching Locksmith
  perk for the lock level, that pins are available in the player inventory
  or in the LootMan workshop container, and that `Unlock Locked Container` is
  on. LootMan skips containers silently when these checks fail.
- If workshop linking fails, move near the intended workshop and try
  `Toggle Link To Workshop` again.
- If a utility does not run, wait for any existing utility to finish, then try
  again after LootMan is installed and initialized.
- If an expected HUD message does not appear, it may be throttled (see the
  throttle rules above) or `Display System Message` may be off.
- If rules stop working after you edit injection data, check the LootMan log
  for JSON parse errors. Fix or remove the malformed custom file and restart
  Fallout 4. If `Data/LootMan` or the packaged default JSON file is
  missing, restore it from the installer or reinstall LootMan.
- If a custom injection-data entry does not work, check the plugin filename and
  source-local hexadecimal form ID. Unresolved identifiers are logged and
  skipped.
- If you need detailed object information for a bug report, use
  `Dump Nearby Object Diagnostics` and inspect the LootMan log. Injection-data
  reasons include `excluded_by_injection_data` and `requires_include_*` values
  such as `requires_include_activator` or `requires_include_quest_item`.
- If you want to see what LootMan is running with, open the console with the
  `~` key in a loaded save and type `cgf "LTMN2:Utils.CheckEnv"` or
  `cgf "LTMN2:Utils.CheckStatus"`. Both commands only read state: they change
  no setting and move no item. Each prints a few lines that start with
  `[LootMan]`. `CheckEnv` prints the plugin and game runtime versions, the
  native log level and whether the runtime probe is on; the translation file
  LootMan chose at startup, where `loaded=false` means that file did not open
  and HUD messages fall back to their built-in English text, next to the game
  language at startup and now; which workshop hooks are installed, where
  `mode=normal` is what a working install shows and `fallback` or `disabled`
  means some of them did not install on this game runtime; and the
  injection-data files that loaded, in load order, where `degraded=true` means
  a file or an entry was skipped. `CheckStatus` prints whether LootMan is
  installed, initialized and enabled, and the carry-weight inputs of a loot
  pass: `limit`, the weight already in the delivery target (`target_weight`),
  the weight LootMan still holds before delivery (`pending_weight`), and
  `projected`, the two added together. While `Enable Carry Weight Limit` is
  on, a loot pass leaves behind any item that would take `projected` past
  `limit`. A value of `not_resolved` means LootMan could not read it in this
  session. Unless the native log level is set above `info`, the same lines are
  also written to `Documents/My Games/Fallout4/F4SE/lootman.log`. The commands
  need `lootman.dll` loaded; without it they print no `[LootMan]` lines.

To raise or lower the native log verbosity without opening MCM, edit
`Data/F4SE/Plugins/LootMan/config.json` while the game is closed and restart
Fallout 4.

## Uninstalling

Use **System → Uninstall** on the holotape or in MCM before removing the mod. LootMan detaches
supply links to its dedicated workshop location and attempts to return both
inventories. With the native plugin loaded, wait for the completion message.
If the holotape or MCM reports a missing native plugin, no completion
message will appear. Exit the Pip-Boy or terminal and verify that your
items returned before deleting the mod files. If you use MCM, also check
the uninstall status there. Once LootMan stops, it can no longer answer
the holotape. A silent tape alone does not confirm a successful uninstall.

In-game uninstall cannot remove static ESP workshop menu records that are already
loaded into an existing save. After uninstalling, make a cleanup save before
removing files. If you hard-remove `LootMan.esp` or its assets from a save that
still references those static records, another workshop-menu mod may still warn
about the missing LootMan Trunk entry.

For LootMan 1.x to 3.6.0 upgrades, uninstall 1.x and make a clean save before
installing 3.6.0. For LootMan 2.x or earlier 3.x releases to 3.6.0,
overwrite updates are supported.

## Source, Credits, and Licensing

The repository contains LootMan's native plugin, Papyrus scripts, translations,
and packaging assets.

Repository content is MIT by default. The `commonlibf4-plugin/` area is licensed
separately under GPL-3.0 because the native plugin build is based on the
CommonLibF4 template. See the repository README and license files for the exact
terms.

The repository contributor list includes Al12rs.

## Appendix: System Messages

LootMan's HUD messages and their triggers. The throttled column indicates
whether the 30-second / 600-second throttle described above applies, and the
`Display System Message` column indicates whether the `Display System Message`
toggle suppresses the row.

| English text | Trigger | Throttled | `Display System Message` |
| --- | --- | --- | --- |
| `[LootMan] Installation is complete.` | LootMan finishes its install process. | No | Bypassed (requires native plugin) |
| `[LootMan] Uninstallation is complete.` | LootMan finishes its uninstall process. | No | Bypassed (requires native plugin) |
| `[LootMan] LootMan is enabled.` | The `Toggle Enable LootMan` hotkey turned LootMan on. The MCM `Enable LootMan` switcher does not post this message. | No | Suppressed when off |
| `[LootMan] LootMan is disabled.` | The `Toggle Enable LootMan` hotkey turned LootMan off. The MCM `Enable LootMan` switcher does not post this message. | No | Suppressed when off |
| `[LootMan] Maximum carry-weight has been exceeded.` | Workshop container weight is already above `Carry Weight` (for example after you stored items in it or lowered the slider) with workshop delivery while `Enable Carry Weight Limit` is on. | Yes | Suppressed when off |
| `[LootMan] Looting from settlements has been disabled.` | Player enters a settlement location or comes near a workshop while `Enable Looting In Settlements` is off. | Yes | Suppressed when off |
| `[LootMan] Could not find the workshop.` | `Toggle Link To Workshop`, `Move Items`, or `Scrap Items` could not find a workshop nearby. | No | Suppressed when off |
| `[LootMan] Linked to the workshop.` | LootMan linked to a workshop whose location has no name. | No | Suppressed when off |
| `[LootMan] Workshop linked: {workshopName}.` | LootMan linked to a workshop whose location has a name. The name is substituted into `{workshopName}`. | No | Suppressed when off |
| `[LootMan] Unlinked to the workshop.` | LootMan unlinked from a workshop whose location has no name. | No | Suppressed when off |
| `[LootMan] Workshop unlinked: {workshopName}.` | LootMan unlinked from a workshop whose location has a name. The name is substituted into `{workshopName}`. | No | Suppressed when off |
| `[LootMan] Utility processing is complete.` | A Move Items or Scrap Items utility finishes. | No | Suppressed when off |

Turning off `Display System Message` suppresses every row except the two
install / uninstall completion messages, which are routed directly through the
native plugin and appear only when it has loaded.

One additional localized string ships with LootMan but is not displayed by
the current 3.6.0 code paths:

- `[LootMan] Locked container ignored because there is no Bobby pin.`

Failed unlock attempts are skipped silently in this version; if you see this
string at runtime, it has been triggered by a future change or by another mod.
