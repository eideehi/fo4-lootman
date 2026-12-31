# Full-feature developer smoke harness

`LootMan-Smoke.esp` is an opt-in developer fixture for the implemented LootMan
functional families. Run it on disposable saves and a matching product build.
The host catalog is [smoke-catalog.ts](../../packaging/scripts/smoke-catalog.ts),
version `full-2`. The 13 suites cover 208 cases in total. Use the matching
verifier for archived `full-1` receipts. A build or a synthetic host receipt does not establish an
in-game PASS. Each environment suite needs its own real receipt.

## Build and install

Use the [packaging prerequisites](../../packaging/README.md), including the local
Fallout 4 master, Papyrus compiler, F4SE/MCM sources and 7-Zip. From the root:

```bash
pnpm run package:smoke
```

Outputs are `packaging/build/smoke/mod/` and
`packaging/dist/LootMan-Smoke.7z`. The archive includes the ordinary, nonlocalized
ESP, four loose PEX files (`Smoke`, `SmokeRunner`, `SmokeProducer`, generated
`SmokeData`), fixture-only `LootMan/injection-data-smoke.json`, this guide and a
manifest with source/master/fixture hashes and the exact suite/case inventory.
Generated imports and binaries stay beneath `packaging/build/smoke`; product
scripts, native builds, caches and live game files are not changed.

Install with a mod manager, after `LootMan.esp`. Keep the injection JSON with the
fixture; it allows only fixture activators/classification exceptions and excludes
fixture protection specimens. Its nested named clothing list deliberately tests
production list expansion. It neither replaces product defaults nor includes
vanilla forms. Injection JSON is resolved once per game process: restart the game
after installing/removing it. Remove the whole optional mod when done.

The ESP contains new records only, with masters `Fallout4.esm`, `LootMan.esp`.
Fixed local IDs are room `800`, persistent runner `801`, entry `802`, legacy
initially disabled pencils `803`/`804`, empty chest `805`, empty container base
`806`, deterministic activator `807`, exclusion list `808`, exclusion keyword
`809`, independent steel component `80A`, scrap recipes `80B`/`80C`, specimen
bases `820`–`841`, room geometry `900`–`914`, and stress pencils `A00`–`BFF`. Gameplay cases create fresh
references; consumed native-deduplicated references are never re-enabled.
Fixture clones retain classification keywords while omitting vanilla scripts
and random object templates. The producer grants one cap to its actual
activator only after real activation. Weapon/armor scrap recipes contain four
raw units of a fixture component with no scalar, yielding two steel per item;
pencil CVPA independently supplies one lead and one wood per pencil.

Two protection specimens intentionally use original master bases: unique
`RR201TomsHolotape` (`D3CB9`, in unique list `17C668`, script-free), and vendor
`WorkshopVendorChestBase` (`23F662`, script-free and empty). The latter is cached
through vendor faction `WorkshopVendorFactionArmor` (`10C88E`) → merchant
reference `WorkshopVendorChestBaseArmor` (`1B2C14`) → base `23F662`; cloning it
would lose vendor-cache membership. Shipments also use their real master base
`1EC132` so the product ShipmentItemList and OnItemAdded handler are exercised.

## Run and verify

For every suite except `fresh-install`, prepare a pristine, disposable save
with the matching current product installed and initialized. LootMan's pending NPC and workshop inventories must both be
empty, and MCM utilities idle. Use ordinary difficulty for the zero-weight ammo
case. Give the test player the Pip-Boy except for `fresh-install`. Close
unrelated menus and avoid combat.
Keep the pristine save unchanged and reload it before every suite or retry.

Enable Papyrus logging in the active profile's `Fallout4Custom.ini`:

```ini
[Papyrus]
bEnableLogging=1
```

Supply a **new**, never-reused token (1–80 ASCII letters, digits, `_`, `-`) and an
explicit suite. The default suite is `all`:

```text
cgf "LTMN2:Smoke.Run" "smoke-20261029-all-01" "all"
```

Close the console. During `all`, remain in the fixture room and let the sequential
cases run without moving, opening inventory or changing settings. Setup waits up
to 60 seconds for native/readiness prerequisites and 30 seconds for room
attachment. Utility waits are bounded at 20 seconds; operator stages allow up to
180 seconds, menu stages up to 90 seconds. Hundreds of real actions, including a
64-container time-budget stress case, can take several minutes. Missing
prerequisites, a timeout, incorrect measurements or cleanup failure produce
ERROR; there is no successful skip.

The user log is normally
`Documents/My Games/Fallout4/Logs/Script/User/LootManSmoke.0.log`. Verify the same
token and suite from the repository root:

```bash
pnpm run package:smoke:verify -- /path/to/LootManSmoke.0.log smoke-20261029-all-01 all
```

V2 rows carry `run`, contiguous zero-based `seq`, suite, catalog version, ordered
case/check IDs and measured `before`/`after` readings. The host owns expected
values and predicates; log text cannot choose them. Verification requires the
complete requested case set, every ordered observation and result, successful
snapshot cleanup, and a matching terminal count. Missing/duplicate/unknown
checks, stale or reused tokens, failed arithmetic, partial suites and errors are
rejected. For count and debit observations, the host independently recomputes
`after - before`. Aggregate checks such as `verified`, `bounded` and
`oracle_matches` are evaluated in Papyrus from engine queries; the host requires
the reported value to be one and does not reconstruct each intermediate state.
Legacy three-case V1 pickup logs remain readable; they do not certify the full
catalog.

## Executable coverage

| Suite | Cases | Prerequisites and exercised behavior |
| --- | ---: | --- |
| `all` | 172 | Initialized disposable profile; empty LootMan inventories. Twelve world category off/on pairs; eight inventory category off/on pairs; fifteen subtype off/on pairs; two-pass duplication accounting; ownership, blocked activation, form/keyword exclusions, featured/unique/nonplayable/nameless/vendor/workshop protections, living/dead actors; weapon and armor legendary gates, grenade/mine/clothing exceptions; real enabled/disabled/manual-off/reset scheduler; range; mixed automatic pickup with armor disabled, player/workshop delivery, overweight destination changes and loose/container shipments in both modes; locks, missing pins/perks, exact pin debits, workshop pin fallback and Locksmith04; both capacity destinations including whole stacks, pending weight, exact fit, weightless-overweight and ACTI restriction; object/container/actor/activation/time budgets; nine public MCM move categories with busy/timer/idle; transfer safeguards, explicit exclusion lists, exact-count/equipped/favorite protection; four independent native scrap oracles and four public MCM scrap routes; all configuration types, mask idempotence, clamps, log levels, holotape idempotence, diagnostics and the real enable hotkey wrapper. |
| `workshop` | 16 | Stand at a real player-owned workshop with a valid Location. Tests manual/automatic links, actual location-change unlink/relink, settlement gate off/on, six distinct inventory routes, delivery/shipments, manual-link persistence across travel and a checkpoint load, and real crafting consumption. |
| `workshop-timing-linked` | 1 | At a real owned workshop, time the actual WorkshopMenu opening with the LootMan supply linked. |
| `workshop-timing-unlinked` | 1 | Repeat from the same save with the LootMan supply unlinked. |
| `menu` | 4 | Stand at an owned workshop. Tests actual LootMan ContainerMenu opening/closing, automatic pause in WorkshopMenu, forced manual pickup while it remains open, and a real config-holotape setting change. |
| `lifecycle` | 2 | Two real checkpoint saves and reloads in the fixture room verify reinitialization, shipment delivery after both loads and automatic pickup before a manual pass. |
| `fresh-install` | 1 | Use a separate pre-install save without a Pip-Boy or config holotape and with RadioInstitute stopped to prevent automatic installation. IsNotInstalled must be true and IsInstalled/IsUninstalled false. The real Install action must initialize and grant exactly one holotape. This save is intentionally changed to installed. |
| `uninstall` | 1 | A separate initialized disposable save with empty LootMan inventories. To exercise link removal, create a manual link to an owned workshop before saving. The real public uninstall action must return two pencils and a config holotape stored in the trunk, set all six lifecycle flags correctly, empty both sources, leave no manual or automatic caravan links to the dedicated location and stop all three product quests. This is a terminal operation. |
| `outdoor` | 4 | Real exterior, quiet and free of nonfixture loot. Tests near pickup, an attached different-cell reference 4600 units away within the real 60×100-unit scan range, two-pass repeat accounting, and a far reference placed at 7000 units with a successful near control. The pencil must load in an attached cell on the expected side of the 6000-unit boundary. The neighbor must be in a different cell. |
| `protected-world` | 1 | Select an actual nearby loose quest-item reference in the console before calling Run. Requires IsQuestItem true, same cell, within 500 units, and an inventory-object base (not actor/container/activator/flora). Measures retention and zero delivery while a fresh nearby positive control is collected. The selected reference is never disabled/deleted by harness cleanup. |
| `shipment-control` | 1 | Collect six loose shipments together and check the workshop, player and pending inventory twice. |
| `shipment-uninstall` | 1 | Repeat from a fresh disposable save, uninstall immediately after pickup, then check returned shipments and quest shutdown. This ends product operation on that save. |
| `inventory-stress` | 3 | Exercise delivery and Scrap All with 512 distinct items, then scan two large containers under a time budget. |

Local negative filter tests collect a distinct enabled source as a positive
control. Global gate tests measure a blocked window and release the gate for a
separate successful phase. Flora has no Papyrus harvested getter: its remaining
yield is measured by a second enabled production pass, not by a made-up state
flag. Whole-stack capacity logs the exact remaining count of two. The repeat
case keeps the first consumed reference and emptied three-cap chest untouched
through a second real manual pass, enabling a fresh second pencil; cumulative
pencils must be exactly two and caps exactly three.

## Choosing a run for a finding

| Finding | Run and evidence to keep |
| --- | --- |
| DF-0035 | Compare `shipment-control` and `shipment-uninstall` with their native event order. Use separate disposable saves. |
| DF-0030 | Run `all`, `workshop`, `lifecycle`, `fresh-install` and `uninstall`. Keep the load checkpoints, product version and matching native logs. |
| DF-0032 | In `all`, compare both rounds of `automatic_mixed_sources` in the same cell. Each round should deliver three loose pencils, four waters from two chests and two ingredients from a corpse, leaving armor on the floor and in the first chest. Keep the first failed readings before changing cells. |
| DF-0002, DF-0003, DF-0011, DF-0014 | Run `inventory-stress` and compare delivery, scrap and per-pass timings. Internal lock duration and hold state require separate instrumentation. |
| DF-0018 | Run `workshop` and match the first shelf build after reload to the fallback hook trace. |
| DF-0021, DF-0031 | Run `all` after a non-English startup and match the translation and bobblehead diagnostic rows to the run token. |
| DF-0034 | Compare both `workshop-timing` variants. Record save-load duration separately from menu opening time. |

DF-0012, DF-0023 and DF-0033 need the external observations below. Archive the
last partial log on any interruption. A passing receipt covers only the listed
measurements. It cannot by itself identify the cause of an earlier report.

## Workshop and menu operator stages

Use a disposable, isolated owned settlement without other supply lines. Empty
steel and steel-containing junk from the player and real workshop; keep the
LootMan inventories empty. The six utility route cases require **no nonfixture
keys** in the player or real workshop, so public category movement cannot move
unrelated keys. Every route seeds only the fixture key and measures the real
selected source/destination. Do not move inventory manually while a suite runs.

`workshop_location_transition` prompts you to leave the initial settlement into
a different Location with **no workshop**, then return to the same settlement.
Do not visit another settlement. After each completed move, open the console and
call:

```text
cgf "LTMN2:Smoke.ContinueRun"
```

Close the console. The harness checks the actual current workshop/location,
automatic-link location and saved supply relationship after the real events.
Visiting an unexpected workshop invalidates restoration and prevents cleanup
PASS; reload the pristine save.

The final workshop case creates a manual link with automatic linking disabled.
On prompt, make another real trip to a different Location with no workshop and
return to the starting Location. Use ContinueRun after each move and close the
console. The harness checks the saved link at both stops. It then places 20 steel
in the LootMan supply inventory and prompts for a **new checkpoint save**.
Save and load that exact checkpoint in the same game process, then stay at the
workshop. Preserve the user-log segments across the load as in the lifecycle
procedure below. Travel happens before saving so that the product has to restore
the native link on load at the workshop. From the manual link onward, leave the
link and its configuration to the harness and the product's own load and travel
handlers.

When prompted after reinitialization, open Workshop mode and build **one metal
wall shelf** (Furniture → Shelves, either variant in
`workshopRecipe_WallShelfMetal`, master FormList `23AE17`), then exit Workshop
mode. Make that the first placement of this recipe after the checkpoint load.
Master recipe `23AE1A` requires exactly two steel in FVPA. The harness checks the
real WorkshopMenu opening and closing, the manual link, LootMan steel going
from 20 to 18, and steel in the player and base workshop staying at 0. Keep
other material inventories empty of steel and steel-containing junk and perform
no other build or scrap actions. The placed shelf belongs to the disposable save
and is removed by reloading the pristine save.

For hook evidence, keep `lootman.log` from that same process next to the user
receipt. At Info or a more verbose level, find the rows with the run token
`source=papyrus component=smoke event=workshop_crafting_begin` and
`event=workshop_crafting_end`. They identify recipe `0023AE1A`, the real
workshop, its Location and the LootMan supply reference. The harness queues the
product's CheckEnv and CheckStatus between these markers. Read the native
`component=console_check` rows in that interval, including `event=env`,
`event=hooks` and `event=status`. Record the installed hook families, `mode`,
`supply_links` and the initialized state. The console tasks are asynchronous.
Keep other console checks out of this interval, and record evidence as
incomplete when their matching rows are missing.

Only a run whose hook row reports `mode=fallback` exercises the fallback
deduction path. This requires `workshop_material=installed` and
`shared_container=not_installed`. The smoke harness cannot force this mode.
The runtime probe only records evidence. For its call-level evidence, start the game with
`diagnostics.runtimeProbe=true` in `Data/F4SE/Plugins/LootMan/config.json` and
keep the native log level at Trace during the build. The harness leaves those
settings as configured. Confirm that CheckEnv shows `runtime_probe=true`,
`probe_active=true` and `diagnostics_hooks=installed`. Keep the first build
after the checkpoint because workshop probe rows are deduplicated between
loads. In the marked interval, find the `kind=build_resource_check` row with
the `workshop-material.build-resource-check.confirm` source and
`recipe_form=0023AE1A`. The confirm hook can emit its
`kind=build_deficit_consume` row before the resource-check row. Look for both
and then examine any `kind=component_consume` rows from
`workshop-material.consume-component.source-f3` or `source-f4`. Match the
workshop and LootMan reference IDs and the steel component `0001FABD` or loose
steel `000731A4`. Inspect which consume calls report `applied=true` and their
`total_consume_from_lootman`, `consume_from_lootman` and component-removal
fields. Compare with the single two-steel drop and the unchanged player and
base inventories. The inventory receipt covers those deltas and the saved
link. A normal-mode run or missing hook rows leave the fallback ordering
unverified.

The `menu` suite prompts you to close the actual LootMan inventory, enter/stay in
Workshop mode for the pause and forced tests, and exit when prompted. For its
holotape stage, play **LootMan Configuration**, open **General**, toggle
**Pickup messages** once, close the holotape and Pip-Boy, then call ContinueRun. The harness measures the
changed backing setting and restores it; calling ContinueRun without performing
the change fails.

## Workshop menu timing

Run `workshop-timing-linked` and `workshop-timing-unlinked` with fresh tokens on
separate loads of the same pristine save. Stand at the same player-owned
workshop, in the same spot, with its menu closed and no other supply lines.
Use the same game, mod build, inventory, background conditions and wait after
loading for both runs. The linked trial uses this command.

```text
cgf "LTMN2:Smoke.Run" "smoke-timing-linked-01" "workshop-timing-linked"
```

Close the console and let the harness open Workshop mode through the owned
workshop reference's `StartWorkshop` API. While you wait, keep the player still.
Exit Workshop mode when prompted without building or scrapping. Each receipt
records the real link before and after, 20 steel in the LootMan supply for both
runs, the real workshop item count and the real WorkshopMenu opening and closure.
Verify each token with its matching suite and compare the
`menu_open_seconds` observations.

The harness measures from immediately before `StartWorkshop` to the first
observed open menu using `Utility.GetCurrentRealTime`. It checks immediately
after the call and waits 0.25 seconds between polls if needed, subject to game
and VM scheduling. The 90-second limit bounds a stalled stage. Each receipt
contains one measurement. Compare trials with the same real-workshop item count
and record the order and whether each is the first opening after load. Use more
trials with the order reversed to compare the effect of warm-up. The measurement
ends when the engine reports the menu open. Rendering completion and the cause
of a delay remain separate observations.

## Native diagnostics and localization

The `all` suite's `config_diagnostic_return` case enables Debug, checks the
effective native level and MCM mirror, and spawns a script-free bobblehead
(`LootMan-Smoke.esp|000841`) with the donor's featured-item keyword. Use the
shipped product and smoke injection files so the specimen stays outside the
featured-item exception list. The case measures one item received in a real
manual loot pass and zero left at the source, then restores and reads back
the previous log level and MCM mirror. The nearby diagnostics return value is
the number of emitted rows across the scan.

Keep the same process's `lootman.log` (normally in
`Documents/My Games/Fallout4/F4SE/`). Find the
`source=papyrus component=smoke event=diagnostic_begin` and
`event=diagnostic_end` rows for the receipt token. The markers record the
specimen's actual `ref` and `base` as eight-digit hex IDs. Match both IDs and
`context="smoke-<token>"` in the native `component=nearby_object_diagnostics
event=reference` row. Record `reason`, `candidate`, `row_probe_failed` and
`got_valid_form`/`valid_form`, and compare with the receipt's `received` and
`source_remaining` measurements. A row with
`reason=requires_include_featured_item`, `candidate=false`,
`row_probe_failed=false` and `got_valid_form=true valid_form=true`, alongside a
successful pickup, shows a disagreement between the diagnostic reason and
collection. A matching `looting_candidate` row and successful pickup show
agreement for this specimen.

The same bracket contains the product's queued CheckEnv and CheckStatus output
when both tasks complete. Keep other console checks out of the bracket. Check
`event=env` with `log_level=debug`, the ready `event=status`, and
`event=translation` with its `language_at_load`, `language_now`, `file`,
`loaded` and `entries` fields. For startup-language coverage, start the process
in a non-English game with a distinct shipped native catalog, such as German
with `LootMan_de.txt` installed. Compare both reported languages and the
selected file with that locale. An absent or different language at startup
shows that the value used at load differs from the current game setting.
Matching non-English values and the corresponding loaded catalog show that
startup found the expected locale for that process. English-only runs leave
this timing question open. The case changes the log level after startup, so
enable Debug before starting the process if you also need the original
`translations_loaded` line. Missing console or specimen rows leave that
part of the native evidence incomplete.

## Lifecycle stages and recovery

For each `lifecycle` prompt, make a **new checkpoint save while the harness is
waiting**, then reload that exact checkpoint. Do not reload the pristine save
until the whole suite is finished. The reference script registers for the real
OnPlayerLoadGame event; calling Initialize directly cannot satisfy the test.
The pending Papyrus stack and actual logging across save/load remain engine
acceptance checks. Preserve the raw user-log segment before each load. If the
engine rotates the user log, retain and concatenate the real segments in
sequence order exactly once for host verification; never invent missing rows.
A partial receipt cannot pass.

`fresh-install` and `uninstall` use separate saves because System.Install
explicitly rejects IsUninstalled and uninstall stops the quests. The harness
never fabricates lifecycle flags to simulate reinstall. Their deliberate terminal
lifecycle change is the behavior under test; cleanup restores the configuration,
selectors, actor values/perks and other harness-owned state, not that selected
install/uninstall transition. After uninstall, cleanup skips workshop relationship
and native supply-state restoration. Reload the appropriate pristine save afterward.

Every mutating suite snapshots all 50 facade booleans, three floats, five ints,
MCM selectors/busy state/log mirror, native log level, player carry-value base,
four Locksmith perks, relevant status and workshop relationships. Existing pins
are held in a disabled private inventory and returned. Recurring collection is
disabled during setup and restored last. Snapshot ownership is consumed once;
rejected reused/invalid attempts cannot run cleanup against an older snapshot.
Workshop cleanup checks the saved linked/unlinked postcondition and refreshes or
forgets the transient native supply mapping, including already-correct links.
Lock pin readings follow time order, so a consumed pin is a negative inventory
delta, as with the crafting steel debit. Cleanup reads back every captured
configuration/state member with recurring collection disabled, restores the saved
weapon (or no weapon), then restores and separately checks EnableLootMan last.
The native supply mapping APIs expose no cache readback; cleanup verifies saved
Papyrus link relationships and invokes the native refresh/forget operations,
without claiming to inspect native cache internals.
Fixture-created sources and temporary output inventories are isolated; collected
fixture output may remain on the player until reload. Do not save over the
pristine save. Native log-level changes also persist to the native config file;
the original level is restored on reachable terminal paths. After any game/VM
crash, reload the pristine profile/save; crash recovery is not promised.

## Human observations and external-save checks

These observations cannot be established from inventory arithmetic or a fabricated
Papyrus flag. Record the build/manifest, language, save provenance and observed
result separately from automated receipts:

- Room geometry: COC `LTMN_SmokeCell`, check floor/wall collision, entry marker and
  lighting, then reload. Automated suites use MoveTo and do not certify COC.
- Presentation: on a disposable initialized save enable pickup sound/container
  animation/messages, collect one loose object and one container, and confirm the
  actual sound, animation, ordinary/system/legendary notifications and localized
  names. Toggle each off and confirm suppression. Repeat English/Japanese and
  check the MCM and config-holotape labels, numeric text and hotkey UI bindings.
- Workshop display: with the linked supply inventory holding a known component
  amount, inspect real build/crafting availability and displayed material counts;
  unlink and confirm the extra availability disappears. The automated shelf case
  verifies the actual debit, not every native crafting-hook UI readout.
- Native-missing diagnostics: use a **separate disposable profile**, remove/disable
  only lootman.dll before starting the game, load an installed save and observe
  the missing-plugin warning/status. Restore the DLL, restart and verify recovery.
  A harness that calls LootMan natives cannot certify behavior with that DLL absent.
- For DF-0012, record the reference ID of a respawning, plugin-placed loose
  item before automatic pickup. Leave the cell until it resets naturally in
  the same process without loading another save. Confirm that the same ID has
  returned. Compare automatic pickup with a fresh nearby control, then try
  ordinary player activation if the original remains. A new reference ID
  leaves this check inconclusive.
- For DF-0023, note the original MCM uninstall confirmation switch. Enable it
  on disposable save A, close MCM, then load installed save B in the same
  profile and inspect the switch. **Never select Yes.** Restore the original
  setting before leaving the profile.
- For DF-0033, keep the exact game and mod versions, load order, save, crash
  log, last timestamp and last completed action. Repeat from the same save.
  A single successful run cannot rule out an intermittent crash.
- Historical migration: preserve independently obtained pristine 2.x and earlier
  3.x saves, overwrite with the candidate and verify initialization, stored
  inventory, links, effective settlement/capacity/message settings and holotape
  availability. For the 3.2→3.3 rename/inversion and downgrade/re-upgrade behavior,
  record values on both historical builds before installing the candidate. Current
  scripts and newly created flags cannot reconstruct historical serialized state.
  The supported upgrade policy excludes 1.x; verify the documented clean-save
  procedure separately when testing that path.

Host tests establish binary structure/donor rejection, catalog completeness,
source/import isolation and adversarial log handling. Real compilation establishes
syntax and import compatibility. Neither establishes script attachment, collision,
real timers/events, collection, menus, crafting hooks, save/load persistence or
cleanup in Fallout 4. Report each suite as runtime-unverified until its real,
fresh-token log passes the host verifier.

## Shipment delivery and immediate uninstall

Use separate initialized disposable saves for `shipment-control` and
`shipment-uninstall`, with empty LootMan inventories and idle utilities. Set
Native Log Level to Info, Debug, or Trace before running. The suites use the
existing level. Both move the player to the fixture room and collect six loose
copies of the same vanilla shipment in one forced pass with player delivery
selected. Start each run with a fresh token.

```text
cgf "LTMN2:Smoke.Run" "shipment-control-01" "shipment-control"
cgf "LTMN2:Smoke.Run" "shipment-uninstall-01" "shipment-uninstall"
```

Run these commands separately and close the console after each. Verify each
Papyrus log with its own token and suite. The control gives delivery up to six
seconds to settle. It expects six shipments in the LootMan workshop, none in
the NPC, and no player gain. The uninstall suite calls the public uninstall
function immediately after the forced pass returns. It checks the uninstall
flags, a player gain of six and empty NPC and workshop inventories on return.
The delayed sample also requires all three product quests to have stopped.
Each suite measures all six sources, the three
inventories and their sum before cleanup, then samples them again after a
two-second delay. Reload the pristine save after the terminal uninstall run.

Preserve `Documents/My Games/Fallout4/F4SE/lootman.log` for each run. Use the
matching `run` and shipment `item` fields in the `shipment_pass_begin`,
`shipment_control_settled` or `shipment_uninstall_returned`, and
`shipment_delayed_sample` events to locate the interval. Compare the matching
product `shipment_delivered` counts and the `uninstall_started` and
`uninstall_completed` events. The host receipt checks inventory and quest
outcomes. Raw native event order places observed events in the run window and
cannot resolve VM interleaving between operations inside an event handler.

The `all` suite also routes one loose shipment and a chest stack of three
through the normal handoff in each delivery mode. Both cases measure a zero
player gain and the exact workshop gain. Each real `lifecycle` checkpoint
load is followed by a new loose shipment, with separate count, source, and
late-delivery checks. The second checkpoint also exercises automatic pickup
before the manual delivery path.

## Large-inventory stress suite

Run `inventory-stress` on a pristine disposable save with the initialized
product and both LootMan inventories empty. The harness takes the player to
the fixture room. Close the console and keep menus closed, the player still
and the game unpaused throughout the run. Use a fresh token.

```text
cgf "LTMN2:Smoke.Run" "inventory-stress-01" "inventory-stress"
```

```bash
pnpm run package:smoke:verify -- /path/to/LootManSmoke.0.log inventory-stress-01 inventory-stress
```

The fixture provides 512 script-free MISC forms at local IDs `A00`–`BFF`.
Each has the pencil's one-lead, one-wood component list. The suite runs three
cases in order.

1. Delivery seeds one of every form in the real pending LootMan inventory. It
   times `System.DeliverLootManInventory` and verifies zero pending items and
   one of each form in the LootMan workshop inventory.
2. Scrap All seeds a fresh 512 forms in the LootMan workshop inventory, then
   invokes the public MCM utility. It verifies the utility's busy-to-idle
   transition, removal of every pencil and exactly 512 lead and 512 wood.
   The elapsed reading includes the utility's timer and the harness's wait.
3. Nearby scanning places two unlocked boxes closer to the player than a
   loose fixture key. Both boxes contain one of every stress pencil. The MISC
   inventory category remains enabled while its Other subtype is disabled.
   Five native passes use a 0.1 ms budget, starting at 10-second intervals
   with dispatch variation allowed before 15 seconds. Each pass records the
   actual interval after the first pass, the elapsed call time, the native
   time-limit flag, cumulative key delivery and both box totals. To pass,
   at least one time-limited pass must leave the key uncollected, a later
   pass must deliver exactly one key while the budget is still enabled, and
   both boxes must retain one of every pencil.

The elapsed readings measure the calls as observed by Papyrus. They carry no
performance threshold. They cannot identify the container responsible for a
time-limit hit or measure native retry state and inventory lock duration.
Keep the raw log from failed runs, including runs in which the key is never
reached or no time-limit hit precedes delivery. Reload the pristine save before
a retry and compare readings using the same game build, save and mod configuration.

## Automated holotape smoke

This standalone quest runs from a fresh disposable game. It uses the normal
inventory list and selects the installed configuration tape. The product SWF,
ESP, DLL and BA2 stay unchanged. It runs independently of the 13 suites above.

1. Set up the Papyrus build prerequisites and the [Flex SDK and playerglobal
   library](../../packaging/holotape/README.md). Run `pnpm run package:smoke:holotape`
   from the repository root.
2. Use an isolated game copy with F4SE, an empty test save directory and default
   LootMan logging (`info`). Use Japanese game text so the pencil's name is
   `えんぴつ`. Stage the Japanese product files as installed by the FOMOD,
   without MCM or any loose product PEX overrides. Overlay only
   `packaging/build/holotape-smoke/mod/`. The starter quest in
   `LootMan-Freeze.esp` uses its own `LTMN2:FreezeTest` script. Do not combine
   it with another suite starter or deploy it to your normal game.
3. Load `LootMan.esp,LootMan-Freeze.esp` in that order and start a new game
   with `coc ArcjetSystemsExt` from the main menu. Use a background smoke
   driver that restores settings and stops the game on completion or timeout.
   Never save. Use `F4SE\lootman.log` for the heartbeat. Keep one fresh log
   per run. A run starts with `event=mark BOOT holotape` and ends with
   `event=mark PASS holotape` or `event=mark ERROR reason=… final=1`.
4. Inspect the `component=holotape_smoke` records. Check the selected item,
   menu type, session IDs, screen text, individual checks and return to the
   inventory. A legacy terminal tape should report a selected item and
   `tape=False terminal=True` and fail at playback. A failed probe load,
   missing log rows, or an interrupted run is inconclusive.

The first three plays check normal startup, footer navigation and close,
changes across all six groups, keyboard and controller hints, and readback
after leaving the Pip-Boy. In the second play, a raw Enter followed about one
frame later by the Accept menu event must open General without changing
automatic looting. Outside the Pip-Boy, two consecutive calls to the MCM
toggle less than 0.2 seconds apart must each flip the setting, restoring the
original state. The probe measures the interval between calls. To rule out
a delay in the second call, also verify that the two MCM log entries for
`event=setting_changed id=EnableLootMan` between `world_toggle_1` and
`world_rapid_mcm_toggle` are less than 200 ms apart.

The fourth play deliberately postpones the
`LTMN_ConfigReady` subscription until after one stick movement. The game
must still show session zero at that point. The quest restores the subscription
and waits for the movie's normal retry. Plays five and six test a mouse click,
immediate exit and replay. Plays seven and eight use inventory filters to
check scrolling in both directions, the wheel, R and Y, and category reset.
The probe changes the first and last rows, cancels once, confirms, tries to
edit during the reset, then checks the saved flags and mask. It edits another
row and reopens the tape to verify that input resumed.

Before opening the Pip-Boy for the first time, the quest allows five seconds
for the first area scan to pick up nearby items. It then records the starting
inventory and places two pencils and one purified water nearby.
It starts the product's automatic looting timer twice and checks each
delivery to the LootMan inventory. It also scans two sealed Vault 111
packages (one loose and one inside a safe) and a locked safe without pins.
The ninth play checks the reason filter and searches for `新品` to verify
that the two packages appear once each after repeated scans. It switches
to collected items and checks the increase of two
pencils on one row and one purified water on another. It filters by category
and searches for a character in the pencil's name. It reopens the search,
checks focus and both fixed buttons, types `enpitsu` to produce `えんぴつ`
in Kana mode, submits from the erase row with Enter, and submits another
query with controller X. It uses F2 for literal input and models a Japanese
text edit by changing the field and dispatching `CHANGE`. The quest checks
deletion, WASD, E and Space
with their menu events, numbers and punctuation, switching from the stick
to P, and cancelling the draft. It types `enpitsu` using key events alone,
confirms that the pencils match and the water does not, then clears the
search and checks that the water returns.

When the empty input has focus, `TEXT_PROBE_READY` begins a four-second
observation window before the simulated edits. `TEXT_PROBE_RESULT` reports
the length and whether the text matched `えんぴつ` for `enpitsu` or
`えんぴつこんにちはぽけっと` for `enpitsukonnichihapoketto` in Kana mode.
It reports lost focus if the field is no longer selected.
The quest clears the field and continues. The probe sends no characters
during this interval. An empty result is expected in an unattended run and
does not affect the checks.

The focused editor's text alone cannot prove that the player can read it.
For the three `SHOT` markers (`kana`, `kanji`, `undo`), capture the isolated
game window during the 1.5 second pause. Check the header for `じらい`,
`地雷`, then `じらい` again. Compare the `FORMAT` entries for the editor,
the query display and the title if the text disappears. The six
`history_display_*` checks cover these three states, a long query's tail,
clearing the editor and cancelling back to the previous filter.

The quest then selects the LootMan inventory and Junk, confirms a scrap
operation, and checks the running and completion states beneath the item
rows. The pencils are gone, lead and wood are added, and the water remains.
Next it selects Move items, sets LootMan as the source, Player as the
destination and Chems and food as the category. It checks the confirmation
details before authorizing the move. All the purified water must reach the
player while the lead and wood stay in LootMan's inventory. For both
utilities, the progress bar must show a partially filled running state and
five filled segments on completion. The same holotape session must return
to Utilities after each operation.

During capture, check that Cancel replaces Back and Reset category is hidden.
In search, a native E followed by a fallback P in one frame must produce
`ep`. The first physical D-pad Down after keyboard editing must move once
even when its menu alias arrived earlier. After the real move, the test
quest intercepts a second move request and sends a positive acknowledgment
after the timeout. The movie must refuse it and stop showing progress.

Require nine distinct positive session IDs, nine successful returns to the
inventory, all 94 checks and a single PASS on a Japanese Windows host with
Microsoft Japanese IME available. The three `history_kanji_*` cases cover
`じらい` to `地雷` on Space, restoring the reading on the second Space, and
finding purified water by `みず`. Without Japanese conversion the kanji
and undo display checks also depend on unavailable functionality. Check
the remaining 84 cases separately, including the subsequent utilities.
To compare with the previous
product, run the same overlay in a new disposable game for each build and
keep both logs. A movie that closes after confirming Move items should
fail the move checks even if it completes the transfer later in gameplay.
A movie with just the character grid and basic alphanumeric
input should pass the grid search but fail the focused input and romaji checks.
A movie that still queues moves until the menu closes should pass the
scrap checks and close during the move checks. The quest records those
failures and verifies the return to the Pip-Boy inventory.
A product that predates the history screen should still deliver the pickups but
fail the recent-loot and in-tape scrap checks. Its accepted scrap request
closes the holotape. An older paginated movie also fails the scroll and reset
checks.

The auxiliary movie loads relative to each host movie, so the same probe
appears under both `Interface` and `Programs`. It reads visible text fields
and sends synthetic events to the Stage or the focused input. For a click it
temporarily aligns the movie with the cursor, dispatches the event and
restores the transform before the next frame. The quest also drives menu
direction and stick callbacks and calls the product's Papyrus key handlers.
The suite sends no OS input. These checks cover event handling, settings
and in-session persistence. Physical device routing, F4SE registration,
character delivery from the OS, IME
composition, rendered pixels and save/load persistence still need separate
validation.
