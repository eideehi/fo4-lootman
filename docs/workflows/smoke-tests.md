# Developer smoke fixture

`LootMan-Smoke.esp` is an optional developer mod for one pickup suite on a
disposable, already initialized LootMan save. It provides its own interior room,
two initially disabled loose pencils, an empty footlocker, and a persistent
script marker. It depends on `Fallout4.esm` and `LootMan.esp` and contains no
overrides. Product builds do not collect its source or PEX files.

## Build

Use the normal [packaging prerequisites](../../packaging/README.md), including
the locally installed master, Papyrus compiler, F4SE/MCM sources, and 7-Zip.
Run from the repository root:

```bash
pnpm run package:smoke
```

Outputs are `packaging/build/smoke/mod/` and
`packaging/dist/LootMan-Smoke.7z`. The mod contains the ESP, exactly
`Scripts/LTMN2/Smoke.pex` and `Scripts/LTMN2/SmokeRunner.pex`, this readme, and a
manifest recording source/master hashes and fixed local IDs. The build compiles
only these two scripts, retaining `Debug.TraceUser` with Release/Final disabled.
Imports prioritize smoke sources, current repository product sources, the F4SE
overlay, then installed User/Base dependencies. Product output/cache and live
game files are untouched. No native DLL is built.

The small ESP is regenerated from explicit new records and selected lighting,
model, and sound subrecords of the local game master. No original cell children,
scripts, quests, inventory, ownership, encounter zone, or workshop links are
copied. Its deterministic file-local IDs are CELL `800`, runner `801`, entry
`802`, first pencil `803`, second pencil `804`, chest `805`, chest base `806`,
and geometry `900`–`914`. It is an ordinary ESP, with self file index 2 on disk.

## Run in game

1. Prepare a pristine, disposable save with the matching current LootMan build
   already installed and initialized. Empty LootMan's pending inventory through
   normal use before saving. Retain this save for every rerun.
2. Install the generated mod using a mod manager and enable `LootMan-Smoke.esp`
   after `LootMan.esp`. Ensure loose PEX loading and F4SE work as for developer
   builds. This build command does not install or deploy the fixture.
3. Enable Papyrus logging in the active game profile's `Fallout4Custom.ini`
   (`[Papyrus]`, `bEnableLogging=1`). The runner checks both `OpenUserLog` and
   every `TraceUser` return; inability to write means no PASS is available.
4. Load the pristine save. In the console, choose a **new token for this attempt**
   (1–80 ASCII letters, digits, `_` or `-`) and invoke:

   ```text
   cgf "LTMN2:Smoke.Run" "smoke-20261029-01"
   ```

   The game-side runner checks only that the token is nonempty; the host
   verifier enforces the character and length limits. An invalid token can
   consume the one run without producing a verifiable result. If this happens,
   reload the pristine save and use a new valid token.

5. Close the console and menus. Do not move, change settings, open inventory, or
   invoke other LootMan utilities during the suite. The runner waits for native
   availability, initialization, menu readiness and cell attachment, disables
   recurring collection before teleporting, then runs the actual
   `MCM.ExecuteLooting()` action twice. Normal completion usually needs several
   seconds after loading; readiness has a 60-second deadline and each collection
   pass a 20-second deadline. Deadlines and engine timing still need game testing.
6. Find the newly written `LootManSmoke` user log under the active Documents
   `My Games/Fallout4/Logs/Script/User/` directory (typically
   `LootManSmoke.0.log`). Copy or reference that file from the host and verify the
   **same token**:

   ```bash
   pnpm run package:smoke:verify -- /path/to/LootManSmoke.0.log smoke-20261029-01
   ```

The verifier exits zero only for a complete, successful latest attempt with
that token, all three cases in order, successful settings restoration, and a
successful terminal record. It rejects stale earlier successes, including an
old complete log when the new attempt wrote nothing. **Never reuse tokens**:
the caller supplies freshness, and a log by itself cannot prove that an
unrecorded command happened.

## Cases and recovery

- `loose_pickup`: first source pencil is disabled/deleted by collection and the
  player's pencil count rises by exactly one.
- `container_pickup`: the chest loses its three caps and the player's caps rise
  by exactly three. Fixture setup adds caps only to the chest.
- `repeat_no_duplicate`: enable a second fresh pencil and invoke the actual
  manual action again. Both source pencils must now be disabled/deleted,
  player pencils must rise by exactly two in total, and caps must remain at
  exactly three. A skipped second action cannot satisfy this positive control.

The runner rejects overlap and reused fixture state. It requires empty pending
LootMan inventory before recording player baselines; previous pending loot must
not impersonate fixture delivery. It snapshots every setting it changes and
restores them on reachable normal/error terminal paths, keeping recurring
collection disabled until restoration finishes. Failed setup, readiness,
counts, logging, or restoration cannot produce a successful suite terminal.
The runner does not reset world references or remove collected items from the
player. After either result, reload the pristine save; do not save over it.
After a game/VM crash, reload that save because cleanup cannot be guaranteed.
Custom exclusions or injection rules that exclude fixture forms can cause an
honest failure; this suite does not override those rules.

## Verification boundary

Node tests check binary structure, fixed IDs, initial disabled flags, VMAD,
donor rejection, isolation, and the log protocol. Real compilation checks
Papyrus syntax/import compatibility. Source-policy checks do not prove game
behavior. A successful build or xEdit load does not establish working collision,
COC/teleport, script attachment, timer scheduling, logging, pickup, delivery, or
cleanup in the engine. A verified fresh-token runtime log establishes only the
implemented pickup, delivery, repeat-pass and settings-restoration assertions.
Room geometry and collision require separate in-game observation; the suite
uses `MoveTo`, so COC entry must also be checked separately. This first suite
covers loose/container pickup and repeat-pass
duplication; automatic scheduling, corpses, filters/weight limits, scrapping,
workshops/shipments, outdoor grids and save migration remain outside its scope.
