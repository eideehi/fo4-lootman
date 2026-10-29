# Full-feature developer smoke harness

`LootMan-Smoke.esp` is an opt-in developer fixture for the implemented LootMan
functional families. Run it on disposable saves and a matching product build.
The host catalog is [smoke-catalog.ts](../../packaging/scripts/smoke-catalog.ts),
version `full-1`. A build or a synthetic host receipt does not establish an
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
bases `820`–`840`, and room geometry `900`–`914`. Gameplay cases create fresh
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

Prepare a pristine, disposable save with the matching current product installed
and initialized. LootMan's pending NPC and workshop inventories must both be
empty, and MCM utilities idle. Use ordinary difficulty for the zero-weight ammo
case. Give the test player the Pip-Boy; close unrelated menus and avoid combat.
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
| `all` | 168 | Initialized disposable profile; empty LootMan inventories. Twelve world category off/on pairs; eight inventory category off/on pairs; fifteen subtype off/on pairs; two-pass duplication accounting; ownership, blocked activation, form/keyword exclusions, featured/unique/nonplayable/nameless/vendor/workshop protections, living/dead actors; weapon and armor legendary gates, grenade/mine/clothing exceptions; real enabled/disabled/manual-off/reset scheduler; range; player/workshop delivery and shipments in both modes; locks, missing pins/perks, exact pin debits, workshop pin fallback and Locksmith04; both capacity destinations including whole stacks, pending weight, exact fit, weightless-overweight and ACTI restriction; object/container/actor/activation/time budgets; nine public MCM move categories with busy/timer/idle; transfer safeguards, explicit exclusion lists, exact-count/equipped/favorite protection; four independent native scrap oracles and four public MCM scrap routes; all configuration types, mask idempotence, clamps, log levels, holotape idempotence, diagnostics and the real enable hotkey wrapper. |
| `workshop` | 16 | Stand at a real player-owned workshop with a valid Location. Tests manual/automatic links, actual location-change unlink/relink, settlement gate off/on, six distinct inventory routes, delivery/shipments and real crafting consumption. Details below. |
| `menu` | 4 | Stand at an owned workshop. Tests actual LootMan ContainerMenu opening/closing, automatic pause in WorkshopMenu, forced manual pickup while it remains open, and a real config-holotape setting change. |
| `lifecycle` | 2 | Initialized profile. Two real checkpoint save/load stages verify reinitialization/native status and post-load scheduler behavior. |
| `fresh-install` | 1 | A separate pre-install save: IsNotInstalled true, IsInstalled/IsUninstalled false. Initialized-only readiness is deliberately bypassed; the real Install action must initialize and grant the holotape. This save is intentionally changed to installed. |
| `uninstall` | 1 | A separate initialized disposable save with empty LootMan inventories. The real public uninstall action must return two seeded items, set all six lifecycle flags correctly, empty both sources and stop all three product quests. This is a terminal operation. |
| `outdoor` | 4 | Real exterior, quiet and free of nonfixture loot. Tests near pickup, an attached different-cell reference 4600 units away within the real 60×100-unit scan range, two-pass repeat accounting, and a far reference with a successful near control. Unattached/unchanged neighbor cell is ERROR. |
| `protected-world` | 1 | Select an actual nearby loose quest-item reference in the console before calling Run. Requires IsQuestItem true, same cell, within 500 units, and an inventory-object base (not actor/container/activator/flora). Measures retention and zero delivery while a fresh nearby positive control is collected. The selected reference is never disabled/deleted by harness cleanup. |

Local negative filter tests collect a distinct enabled source as a positive
control. Global gate tests measure a blocked window and release the gate for a
separate successful phase. Flora has no Papyrus harvested getter: its remaining
yield is measured by a second enabled production pass, not by a made-up state
flag. Whole-stack capacity logs the exact remaining count of two. The repeat
case keeps the first consumed reference and emptied three-cap chest untouched
through a second real manual pass, enabling a fresh second pencil; cumulative
pencils must be exactly two and caps exactly three.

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

At the crafting prompt, open Workshop mode and build **one metal wall shelf**
(Furniture → Shelves, either variant in `workshopRecipe_WallShelfMetal`, master
FormList `23AE17`), then exit Workshop mode. Master recipe `23AE1A` has exactly
two steel in FVPA. The harness seeds 20 steel only in the linked LootMan supply
inventory; the independently checked debit must be exactly two. Do not build or
scrap anything else. The placed shelf belongs to the disposable save and is
removed by reloading it. If base/linked inventories supply the material instead,
the observed LootMan debit fails; that cannot become a PASS.

The `menu` suite prompts you to close the actual LootMan inventory, enter/stay in
Workshop mode for the pause and forced tests, and exit when prompted. For its
terminal stage, use the **real LootMan config holotape**, toggle pickup messages
once, close the holotape/Pip-Boy, then call ContinueRun. The harness measures the
changed backing setting and restores it; calling ContinueRun without performing
the change fails.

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
