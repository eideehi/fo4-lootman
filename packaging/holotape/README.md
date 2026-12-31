# LootMan configuration holotape

The game loads `Programs/LootManConfig.swf` from the FOMOD’s common resources.
Both copies of `LootMan.esp` use the existing NOTE
`LTMN_ConfigHolotape` (local form ID `000FB6`) with DNAM Program and PNAM
`LootManConfig.swf`. The old terminal records remain in the plugins for save
compatibility. No new quest or VMAD property is required.

## Rebuild the shared movie

Normal package builds use the checked-in SWF. To change the menu, use Java,
the Flex 4.6 compiler and the Flash Player 10.2 API library. Run from the
repository root after installing the project dependencies.

```sh
export FLEX_HOME=/path/to/flex_sdk
export PLAYERGLOBAL_SWC=/path/to/10.2/playerglobal.swc
pnpm run package:holotape
pnpm run test packaging/tests/scripts/holotape.test.ts
```

The compiler expects `$FLEX_HOME/lib/mxmlc.jar`. The verified local toolchain
used the SDK in `flex-sdk@4.6.0-0` and the 10.2 library in
`playerglobal@0.1.9`. Keep the SDK and player API outside this repository.
The script writes generated ActionScript and temporary output to
`packaging/build/holotape/common`. After a successful build, include
`packaging/resources/lootman/common/Programs/LootManConfig.swf` with changes
to its inputs. Both languages must use the same file.

## Data and lifecycle

- `packaging/scripts/holotape-catalog.ts` builds the groups and short labels.
  Slider steps, options and localized text come from the packaged MCM
  configuration and translation files at build time. The builder reads
  numeric and boolean defaults from the corresponding Properties and MCM
  Papyrus declarations. Holotape hotkeys default to zero (unassigned).
- `src/LootManConfig.as` owns the movie, input and pending edits. It stays open
  while switching categories. The root has six rows and a Close button.
  A long category shows six consecutive rows. Scroll offsets and selection
  slots are local to the view. Writes always use the stable setting ID.
- `src/ItemRules.as` keeps the selected JSON path, list mode, query and
  page separate from the settings snapshot and pickup history. The movie
  authorizes one confirmed catalog index per session and request via
  `ltAuthorizeRule`. `LTMN2:System.HolotapeRules` returns the match and page
  counts plus up to 24 records. Each record carries an index, plugin-local
  identifier and display label separated by newlines.
- `holotape_rules.cpp` builds the catalog from loaded records at game
  startup. It applies `Data/LootMan/Holotape/rules.json` after named lists
  expand and before the native filters cache their results. The version 1
  file stores additions and removals by canonical setting path. A successful
  save updates the editor and publishes the new filters together. Classification
  edits also invalidate the item type cache. Until the next pass rebuilds it,
  the plugin checks the updated rules directly.
- `LTMN2:System` registers the F4SE listeners on quest startup and save load.
  Each movie receives one snapshot. The first four arguments are session,
  controller mode, install status and utility busy state. The rest are the
  64 values in `LTMN2:Config.HolotapeSettingNames` order followed by the five
  save-specific bindings. The last argument is the configuration NOTE's
  displayed name. The movie selects a catalog using the names from
  `translation/Lootman_en_ja.xml`. The original title can have a sorting
  tag before or after it. A missing or unknown name selects English.
  Keep the numeric positions stable when moving UI rows.
  Bindings store a physical key code plus 512 times the modifier mask
  (Shift 1, Ctrl 2, Alt 4). Zero means unbound. Single modifiers and gamepad
  buttons use the physical code alone. Esc and B cancel capture.
- A change carries a session and request number. The movie sends one change
  at a time and coalesces later input by setting. Hotkey edits are sent
  in order so clearing a binding precedes reusing it in another slot.
  LootMan's own quest script `LTMN2:MCM` handles the shared side effects.
  R and gamepad Y
  restore one row. Reset category confirms the changed direct settings
  across the entire list. It uses the normal setting channel and waits for
  each acknowledgement before sending the next change. Rejection or timeout
  stops the remaining changes.
- Move, scrap, install and uninstall use the action confirmation and
  `LTMN_ConfigAction` event. The movie refuses late authorization after
  an action timeout. After the movie acknowledges a new request,
  the quest queues install and uninstall until the tape closes.
  Move and scrap run immediately using the accepted source, destination
  (for moves) and item type. The quest returns
  `root1.ltUtilityResult(token, request, outcome)` to the same movie.
  Outcome `1` means the operation returned, `2` means no workshop was
  found and `0` means the action was unavailable. The bar is animated.
  The last segment requires a completion response. The in-game cleanup
  procedure still applies to uninstall.
- **Recently collected items** and **Recently skipped** under **System** send
  `LTMN_ConfigHistory(token, view, skipped)` (0 for pickups, 1 for skips)
  when opened. The quest checks the movie session and returns
  `root1.ltHistory(token, view, ...records)` with up to 100 records formatted
  as `categoryMask:count:name` for pickups or `reason:sourceRefID:name` for
  skips. A skipped inventory item appends a newline and its source name.
  Split only the first two colons. Use left or right on **Category** or
  **Reason** to narrow the list.
  **Search by name** opens a single-line field in the header. Editing changes
  the draft and match count locally. **Show results** applies the draft and
  **Cancel** discards it. Enter and gamepad X submit from any row. The
  buttons stay visible while the letter grid scrolls. F2 or the input
  selector toggles kana conversion. Kana input is on by default for the
  Japanese plugin. The editor converts inserted romaji locally and keeps
  pending consonants separate from the rest of the query.
- `SearchInput` owns the movie's editable field and pairs F4SE's
  `AllowTextInput` calls across editing, pause and teardown. A field change
  takes precedence over the key-code fallback during a 70 ms grace period.
  Confirming flushes outstanding keys immediately. When only
  key codes arrive, punctuation follows US keyboard positions. Keep the field
  outside the reusable text labels so a redraw preserves the selection.
  The focused input stays transparent because the holotape can accept
  edits without showing its text. `drawSearch` displays the current draft
  using a normal menu label and draws the caret or selection underneath.
  Small marks beside the brackets indicate text beyond the visible area.
  `RecentLoot` limits the draft to 64 UTF-16 units. `KanaSearch` normalizes
  width, letter case and kana for matching while preserving the displayed
  query.
- The first Japanese search per history view requests readings with
  `LTMN_ConfigJapanese(token, view, 0, "", skipped)`. The response to
  `ltJapanese` carries a success marker and up to 100 `reading:name` strings.
  Split on the first colon only and join by full name, since the native list
  can change after the displayed snapshot. Readings add matches without
  changing grid offsets. Positive request numbers convert trailing hiragana
  on Space. Another Space restores the original text. A newer edit, a view
  change or a closed session invalidates the response.
  The plugin uses the installed Windows Japanese IME on a dedicated STA
  thread. Papyrus polls for at most three seconds. Missing responses, an
  unavailable provider or `japaneseSearch: false` leave local search usable.
  No dictionary, IME binaries or generated reading tables ship with the mod.
- Skipped history is independent and resets on load. It keeps the latest
  100 source reference and item form pairs. A change of reason moves a
  row to the top. Unchanged observations leave its position alone.
- The collection history resets on load and holds up to 100 entries in most recently
  collected order. Pickups with the same Form ID and display name add to the
  same total. After an entry drops out, the next pickup starts a new total at
  that pickup's quantity. The recorder excludes deliveries, manual transfers
  and asynchronous activations with unknown contents.

## In-game checks

Use a disposable save. With and without MCM, verify an existing tape and a
newly crafted tape, in both the Pip-Boy and a terminal. Reopen immediately
after changing values and after loading a save. Compare world and inventory
filters for the same item type and check that they remain independent.

Hold Alt and step right from 6 m. Reopen the tape at 6.05 m, then hold
both bumpers and step left to get back to 6 m. Try a whole-number object
limit and check that its smallest step remains one.

Use a disposable game directory for JSON edits because these apply to
every save. Under Loot filters, open JSON item rules and Exclude items.
Search Available for a pencil, cancel once, then add it. Without restarting,
check that a nearby pencil stays put while water is collected. Remove the
pencil from Listed and check that the next pass picks it up. Repeat with
a named list shared by two settings and verify that only the selected path
changes and both source files stay intact.

Try a keyboard chord, a modifier by itself and a gamepad button. Check the
same action mapped in MCM, an unbound action, input during initialization,
and holding A over Close. Verify that cancelling each utility leaves the
inventory unchanged before confirming a small transfer. Test scrapping and
uninstall only on a separate disposable save.

Open history in ABC mode and type a name containing spaces and punctuation. Check that
W, A, S, D, E and Space insert text once each and leave the search open.
In Kana mode with conversion available, type `jirai` and press Space twice.
Check that the header shows `じらい`, then `地雷`, then `じらい` again.
With a query wider than the header, move to each end and select a word in
the middle. Verify that the caret, mouse position and highlight agree.
Test Backspace, Delete, applying, cancelling, switching to the gamepad and
closing the tape during editing. Check movement and hotkeys after closing.
Verify IME composition and confirmation separately with a physical keyboard.
Simulated field changes in the smoke quest only cover the movie's handling
of text it has received.
