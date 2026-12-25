import fs from "node:fs";
import path from "node:path";
import { globSync } from "glob";
import { describe, expect, it } from "vitest";
import { smokeDataSource, smokeImportDirs, smokeProject } from "../../scripts/build-smoke.js";
import { SMOKE_SCENARIOS, SMOKE_BOOL_SETTINGS, SMOKE_FLOAT_SETTINGS, SMOKE_INT_SETTINGS } from "../../scripts/smoke-catalog.js";
import type { Config } from "../../scripts/config.js";

const root = process.cwd();
const runner = fs.readFileSync(path.join(root, "papyrus/smoke/LTMN2/SmokeRunner.psc"), "utf8");
const body = (name: string): string => {
 const match = new RegExp(`(?:bool )?Function ${name}\\([^\\n]*\\)\\n([\\s\\S]*?)\\nEndFunction`).exec(runner);
 expect(match, `${name} function exists`).not.toBeNull(); return match![1];
};
describe("full smoke build and source boundaries (not gameplay evidence)", () => {
 it("tests the timer reset through the setting change before the old timer can fire", () => {
  const scheduler = body("SchedulerCase");
  const change = scheduler.indexOf('SetFloat("WorkerInvokeInterval", 0.5)');
  expect(change).toBeGreaterThan(scheduler.indexOf("systemQuest.ResetLootingTimer()"));
  expect(scheduler.slice(change)).not.toContain("ResetLootingTimer()");
  expect(scheduler).toContain("elapsed < 5.0");
 });
 it("checks outdoor placement and eligibility before interpreting pickup counts", () => {
  const outdoor = body("OutdoorCase");
  expect(outdoor).toContain("SpawnPencilAt(distance)");
  expect(body("SpawnPencilAt")).toContain("spot.PlaceAtMe(output");
  const setup = outdoor.slice(0, outdoor.indexOf("ExecutePass()"));
  for (const field of ["target.Is3DLoaded()", "target.GetParentCell().IsAttached()", "player.GetDistance(target)", "6000.0"]) expect(setup).toContain(field);
 });
 it("checks the original pin transfer before removing test pins and requires a new install tape", () => {
  expect(body("CleanCase")).toContain("If (pinsStored)");
  expect(runner).toContain("pinsStored = pinStorage.GetItemCount(settings.BobbyPin) == savedPinCount");
  expect(runner).toContain("player.GetItemCount(tape) != 0");
  expect(runner).toContain("player.GetItemCount(tape) == 1");
 });
 it("compiles four smoke classes, generated imports first and current product imports before installed classes", () => {
  const dirs = smokeImportDirs({ projectRoot: root, buildDirRoot: "/smoke/build", papyrusSourceDir: "/installed" } as Config, "/overlay");
  expect(dirs).toEqual(["/smoke/build/smoke/generated", path.join(root,"papyrus/smoke"),path.join(root,"papyrus/Scripts/Source/User"),"/overlay","/installed/User","/installed/Base"]);
  const project = smokeProject("flags&.flg", "output", dirs);
  expect(project).toContain('Release="false" Final="false"'); expect(project).toContain("flags&amp;.flg");
  expect(project.match(/<Script>/g)).toHaveLength(4);
  for (const name of ["Smoke", "SmokeRunner", "SmokeData", "SmokeProducer"]) expect(project).toContain(`<Script>LTMN2:${name}</Script>`);
 });
 it("keeps smoke scripts and injection resources outside product source collection", () => {
  expect(globSync("**/*.psc", {cwd:path.join(root,"papyrus/Scripts/Source/User")} ).some(p => /smoke/i.test(p))).toBe(false);
  expect(globSync("**/*.psc", {cwd:path.join(root,"papyrus/smoke")} ).sort()).toEqual(["LTMN2/Smoke.psc","LTMN2/SmokeProducer.psc","LTMN2/SmokeRunner.psc"]);
  const injection = JSON.parse(fs.readFileSync(path.join(root,"packaging/resources/smoke/LootMan/injection-data-smoke.json"),"utf8"));
  const allIds = JSON.stringify(injection).match(/[^"\s]+\.esp\|[0-9A-Fa-f]+/g)!;
  expect(allIds.every((id:string)=>id.startsWith("LootMan-Smoke.esp|"))).toBe(true);
  expect(injection.include.activator).toEqual(["LootMan-Smoke.esp|000807"]);
  expect(injection.include["activation-block"]).toEqual(["LootMan-Smoke.esp|000807"]);
 });
 it("generates every selected case and complete facade snapshot identifiers", () => {
  const source = smokeDataSource();
  for (const entry of SMOKE_SCENARIOS) expect(source).toContain(`Return "${entry.id}"`);
  for (const name of [...SMOKE_BOOL_SETTINGS,...SMOKE_FLOAT_SETTINGS,...SMOKE_INT_SETTINGS]) expect(source).toContain(`Return "${name}"`);
  expect(source).not.toContain("expected=");
  const dispatch = body("RunCase");
  for (const kind of new Set(SMOKE_SCENARIOS.map(entry=>entry.kind))) expect(dispatch).toContain(`kind == "${kind}"`);
 });
 it("consumes snapshot ownership before cleanup mutations and rejects reuse without mutations", () => {
  const restore = body("Restore"), finish = body("Finish"), begin = body("Begin"), capture = body("CaptureAndConfigure");
  expect(restore.indexOf("If (!captured)")).toBeLessThan(restore.indexOf("captured = false"));
  expect(restore.indexOf("captured = false")).toBeLessThan(restore.indexOf("LTMN2:Config."));
  expect(restore.indexOf("captured = false")).toBeLessThan(restore.indexOf("CleanCase()"));
  expect(finish).not.toContain("CleanCase()"); expect(finish).not.toContain("LTMN2:Config.");
  expect(finish.match(/Restore\(\)/g)).toHaveLength(1);
  expect(capture.indexOf("captured = true")).toBeLessThan(capture.indexOf("LTMN2:Config.SetBool"));
  expect(runner.match(/captured = true/g)).toHaveLength(1);
  expect(begin.indexOf("If (running)")).toBeLessThan(begin.indexOf("sequence = 0"));
  expect(restore.lastIndexOf('LTMN2:Config.SetBool("EnableLootMan", savedBools[0])')).toBeGreaterThan(restore.lastIndexOf("savedSelectors[4]"));
 });
 it("restores workshop relationships by observed state and refreshes both native cache outcomes", () => {
  const restore = body("Restore"), link = body("RestoreWorkshopLink");
  expect(restore).toContain("RestoreWorkshopLink(workshopLocation, savedLink)");
  expect(restore).toContain("RestoreWorkshopLink(savedAutoLocation, savedAutoWasLinked)");
  expect(restore).not.toMatch(/ok = systemQuest\.(?:LinkWorkshop|UnlinkWorkshop)/);
  const terminalGuard = restore.slice(restore.indexOf("If (!settings.IsUninstalled)"), restore.indexOf("LTMN2:Config.SetLogLevel(savedLogLevel)"));
  expect(terminalGuard).toContain("RestoreWorkshopLink(workshopLocation, savedLink)");
  expect(terminalGuard).toContain("RestoreWorkshopLink(savedAutoLocation, savedAutoWasLinked)");
  expect(terminalGuard).toMatch(/systemQuest\.SetAutoLinkedWorkshopLocation\(savedAutoLocation\)\n    EndIf\n\s*$/);
  expect(link).toContain('If (systemQuest.IsWorkshopLinkedToLootMan(targetLocation, "smoke_restore"))');
  expect(link).toContain('LTMN2:LootMan.RememberWorkshopSupplyLink(targetLocation, settings.LootManWorkshopRef, "smoke_restore")');
  expect(link).toContain('LTMN2:LootMan.ForgetWorkshopSupplyLink(targetLocation, "smoke_restore")');
  expect(link).toContain('Return systemQuest.IsWorkshopLinkedToLootMan(targetLocation, "smoke_restore") == desiredLinked');
  expect(link).not.toMatch(/(?:Return|=) systemQuest\.(?:LinkWorkshopLocation|UnlinkWorkshopLocation)\(/);
  expect(body("LockCase")).toContain('Observe("pins_spent", pinsBefore, pinSource.GetItemCount(settings.BobbyPin), -cost, true)');
 });
 it("requires complete snapshot readback before restoring recurring collection last", () => {
  const restore = body("Restore"), verify = body("VerifySnapshot");
  expect(restore.indexOf("VerifySnapshot()")).toBeLessThan(restore.indexOf('LTMN2:Config.SetBool("EnableLootMan", savedBools[0])'));
  expect(restore).toContain("Return ok && settings.EnableLootMan == savedBools[0]");
  for (const [type, names] of [["Bool", "savedBools"], ["Float", "savedFloats"], ["Int", "savedInts"]]) {
   expect(verify).toContain(`While (i < ${names}.Length)`);
   expect(verify).toContain(`LTMN2:Config.Read${type}(settings, LTMN2:SmokeData.${type}Name(i))`);
  }
  expect(verify).toContain("int i = 0");
  expect(verify).toContain("expectedValue = false");
  for (const [field, saved] of [["MoveItemsFrom","savedSelectors[0]"],["MoveItemsTo","savedSelectors[1]"],["MoveItemsType","savedSelectors[2]"],["ScrapItemsFrom","savedSelectors[3]"],["ScrapItemsType","savedSelectors[4]"],["LogLevel","savedMcmLogLevel"],["IsBusyUtility","savedBusy"],["IsIdleUtility","savedIdle"]]) expect(verify).toContain(`mcmQuest.${field} == ${saved}`);
  for (const field of ["IsOverweight == savedOverweight","IsInSettlement == savedSettlement","LootManRef.GetItemCount() == 0","LootManWorkshopRef.GetItemCount() == 0"]) expect(verify).toContain(`settings.${field}`);
  for (const query of ["LTMN2:LootMan.GetLogLevel() == savedLogLevel","player.GetItemCount(settings.BobbyPin) == savedPinCount","player.GetBaseValue(carryAV) == savedCarryBase","player.GetEquippedWeapon() == savedWeapon","systemQuest.GetAutoLinkedWorkshopLocation() == savedAutoLocation"]) expect(verify).toContain(query);
  for (let rank=0;rank<4;rank++) expect(verify).toContain(`player.HasPerk(settings.Locksmith0${rank+1}) == savedPerks[${rank}]`);
  expect(verify).toContain("bool ok = !restorationContaminated");
  expect(verify.indexOf("If (!settings.IsUninstalled)")).toBeLessThan(verify.indexOf("systemQuest.GetAutoLinkedWorkshopLocation() == savedAutoLocation"));
  expect(restore).toContain("ElseIf (currentWeapon)\n        player.UnequipItem(currentWeapon, false, true)");
  expect(restore).toContain("Utility.GetCurrentRealTime() < equipDeadline");
 });
 it("sets disabled capacity limits below actual inventory weight before the pickup baseline", () => {
  const capacity = body("CapacityCase");
  expect(capacity).toContain('LTMN2:Config.SetBool("EnableCarryWeightLimit", variant != 5)');
  expect(capacity).toContain("If (variant == 3 || variant == 5)\n        room = -1.0");
  expect(capacity).toContain('If (variant == 3 || variant == 5)\n            settings.LootManWorkshopRef.AddItem(LTMN2:SmokeData.Item("ingredient"), 2, true)');
  expect(capacity).toContain('LTMN2:Config.SetInt("CarryWeight", 1)');
  expect(capacity).toContain("player.GetInventoryWeight() > player.GetValue(carryAV)");
  expect(capacity).toContain("settings.LootManWorkshopRef.GetInventoryWeight() > settings.CarryWeight");
  expect(capacity.indexOf("settings.LootManWorkshopRef.GetInventoryWeight() > settings.CarryWeight")).toBeLessThan(capacity.indexOf("firstBefore = receiver.GetItemCount(output)"));
 });
 it("measures real APIs, public utility timers, fresh sources and actual load/menu stages", () => {
  expect(body("Spawn")).toContain("player.PlaceAtMe(baseForm, 1, true, true)");
  expect(body("ExecutePass")).toContain("mcmQuest.ExecuteLooting()");
  expect(body("MoveCase")).toContain("mcmQuest.MoveItems()");
  expect(body("UtilityScrapCase")).toContain("mcmQuest.ScrapItems()");
  expect(body("WaitUtility")).toContain("mcmQuest.IsBusyUtility");
  expect(body("ScrapCase")).toContain("ScrapInventoryItemsWithResults(source, destination, filter)");
  expect(body("ScrapCase")).toContain("ResultCount(result, steel) == expectedSteel");
  expect(body("LifecycleCase")).toContain("verified = WaitForCheckpoint(");
  expect(body("WaitForCheckpoint")).toContain("While (running && !sawLoad");
  expect(runner).toContain("Event Actor.OnPlayerLoadGame");
  expect(body("WorkshopCraftingCase")).toContain('Observe("steel", beforeSteel, afterSteel, -2.0, true)');
  expect(body("OutdoorCase")).toContain("target.GetParentCell() != player.GetParentCell()");
  expect(runner).toContain("Event OnTimer(int aiTimerID)");
 });
 it("runs ordinary delivery and immediately invokes terminal uninstall for the same shipment stimulus", () => {
  const shipment = body("ShipmentCase"), burst = body("ShipmentBurstCase"), lifecycle = body("LifecycleCase");
  expect(shipment).toContain('shipmentSource = Spawn(LTMN2:SmokeData.Item("container"))');
  expect(shipment).toContain("shipmentSource.AddItem(shipment, count, true)");
  expect(shipment).toContain("mcmQuest.ExecuteLooting()");
  expect(burst).toContain('receipts[i] = WorldSource("shipment", 48.0 + i * 24.0)');
  expect(burst).toMatch(/If \(uninstall\)\s+systemQuest\.Looting\(true\)\s+mcmQuest\.Uninstall\(\)\s+int\[\] immediate = ReadShipmentInventories\(shipment\)/);
  expect(burst).toMatch(/Else\s+systemQuest\.Looting\(true\)\s+WaitForShipmentDelivery\(shipment, count\)/);
  expect(burst.indexOf("Utility.Wait(2.0)")).toBeLessThan(burst.indexOf("int[] delayed = ReadShipmentInventories(shipment)"));
  expect(burst).toContain('Observe("immediate_flags", 0.0, UninstallFlagsSet() As Int, 1.0)');
  expect(burst.indexOf("UninstallCompleted()")).toBeGreaterThan(burst.indexOf("Utility.Wait(2.0)"));
  expect(body("UninstallCompleted")).toContain("settings.LootManLocation.GetAllLinkedLocations(settings.WorkshopCaravan)");
  for (const quest of ["systemQuest", "settings", "mcmQuest"]) expect(body("UninstallCompleted")).toContain(quest + ".IsStopped()");
  expect(burst).not.toMatch(/CleanCase\(|SetLogLevel\(|ExecutePass\(/);
  expect(burst).toContain('"run=" + token');
  expect(body("WaitForShipmentDelivery")).toContain("Utility.GetCurrentRealTime() < until");
  expect(lifecycle).toContain('shipmentSource = WorldSource("shipment")');
  expect(lifecycle).toContain("mcmQuest.ExecuteLooting()");
  for (const suite of ["lifecycle", "shipment-control", "shipment-uninstall"]) expect(body("UsesFixtureRoom")).toContain(`suite == "${suite}"`);
 });
 it("observes real workshop overweight before repicking the same item and keeps mixed pickup timer-driven", () => {
  const capacity = body("WorkshopOverweightSwitchCase"), mixed = body("AutomaticMixedRound"), mixedCase = body("AutomaticMixedCase");
  expect(capacity.indexOf("supply.AddItem(sample, 2, true)")).toBeLessThan(capacity.indexOf("systemQuest.Update()"));
  expect(capacity.indexOf("systemQuest.Update()")).toBeLessThan(capacity.indexOf('Observe("overweight_after_update"'));
  expect(capacity.match(/systemQuest\.Looting\(true\)/g)).toHaveLength(2);
  expect(capacity.match(/Remaining\(sampleSource, "ingredient"\)/g)).toHaveLength(2);
  expect(capacity).not.toMatch(/settings\.IsOverweight\s*=(?!=)|SetBool\("EnableCarryWeightLimit", false\)/);
  expect(mixedCase).toContain('PutBool("EnableObjectLootingOfARMO", false)');
  expect(mixedCase).toContain('PutBool("EnableInventoryLootingOfARMO", false)');
  expect(mixed).toContain("chestOne.AddItem(armorItem, 1, true)");
  expect(mixed).toContain('Observe(prefix + "chest_armor_remaining", 0.0, chestOne.GetItemCount(armorItem), 1.0)');
  expect(mixedCase.match(/AutomaticMixedRound\("(?:first|second)_"\)/g)).toHaveLength(2);
  expect(mixed).toContain("systemQuest.ResetLootingTimer()");
  expect(mixed).not.toMatch(/ExecutePass\(|ExecuteLooting\(|systemQuest\.Looting\(|player\.MoveTo\(/);
 });
 it("only sends absolute boolean assignments to settings supported by Config.SetBool", () => {
  const config = fs.readFileSync("papyrus/Scripts/Source/User/LTMN2/Config.psc", "utf8");
  const writer = config.split("bool Function WriteSettableBool(")[1].split("EndFunction")[0];
  const settable = new Set([...writer.matchAll(/id == "([A-Za-z0-9_]+)"/g)].map(match => match[1]));
  for (const [, name] of runner.matchAll(/LTMN2:Config\.SetBool\("([^"]+)"/g)) {
   expect(settable.has(name), name).toBe(true);
  }
 });
});
