import fs from "node:fs";
import { describe, expect, it } from "vitest";
import { SMOKE_SCENARIOS } from "../../scripts/smoke-catalog.js";
import { SMOKE_SPECIMENS } from "../../scripts/smoke-fixture.js";

const runner = fs.readFileSync("papyrus/smoke/LTMN2/SmokeRunner.psc", "utf8");

function functionBody(name: string): string {
 const body = new RegExp(`(?:bool )?Function ${name}\\([^\\n]*\\)\\n([\\s\\S]*?)\\nEndFunction`).exec(runner)?.[1];
 if (body === undefined) throw new Error(`Missing SmokeRunner function ${name}`);
 return body;
}

function checkIds(body: string): string[] {
 return [...body.matchAll(/Observe\("([a-z_]+)"/g)].map(match => match[1]);
}

function expectInOrder(body: string, ...steps: string[]): void {
 let previous = -1;
 for (const step of steps) {
  const position = body.indexOf(step, previous + 1);
  expect(position, step).toBeGreaterThan(previous);
  previous = position;
 }
}

describe("smoke diagnostics and workshop procedures", () => {
 it("uses the featured bobblehead donor outside the shipped featured-item exceptions", () => {
  const [, donor, type, editorId] = SMOKE_SPECIMENS.bobblehead;
  expect(SMOKE_SPECIMENS.featured_bobblehead).toEqual([0x841, donor, type, editorId]);
  for (const injectionPath of [
   "packaging/resources/lootman/common/LootMan/injection-data-default.json",
   "packaging/resources/smoke/LootMan/injection-data-smoke.json",
  ]) {
   const injection = JSON.parse(fs.readFileSync(injectionPath, "utf8"));
   const featuredExceptions = JSON.stringify([injection.include["featured-item"], injection.lists]);
   expect(featuredExceptions).not.toMatch(/LootMan-Smoke\.esp\|0*841\b|Fallout4\.esm\|0*1B3FAC\b/i);
  }
 });

 it("verifies effective debug, tags the actual specimen, picks it up, then restores both log levels", () => {
  const diagnostic = functionBody("DiagnosticCase");
  const scenario = SMOKE_SCENARIOS.find(entry => entry.id === "config_diagnostic_return");
  expect(scenario).toMatchObject({ suite: "all", specimen: "featured_bobblehead" });
  expect(scenario?.checks.map(check => check.id)).toEqual(checkIds(diagnostic));
  expectInOrder(diagnostic,
   "WorldSource(specimen, 24.0)",
   'Observe("specimen_present"',
   "LTMN2:Config.SetLogLevel(1)",
   'Observe("debug_level", previousLevel, LTMN2:LootMan.GetLogLevel(), 1.0)',
   'Observe("debug_mcm_level", previousMcmLevel, mcmQuest.LogLevel, 1.0)',
   'string context = "smoke-" + token',
   'LTMN2:LootMan.GetHexID(specimenRef) + " base=" + LTMN2:LootMan.GetHexID(baseForm)',
   'LogEvent("smoke", "diagnostic_begin", identity)',
   "LTMN2:Utils.CheckEnv()",
   "LTMN2:Utils.CheckStatus()",
   "DumpNearbyObjectDiagnostics(player, context)",
   "ExecutePass()",
   'Observe("received", before, after, 1.0, true)',
   'Observe("source_remaining", 0.0, remaining, 0.0)',
   'LogEvent("smoke", "diagnostic_end"',
   "LTMN2:Config.SetLogLevel(previousLevel)",
   "mcmQuest.LogLevel = previousMcmLevel",
   'Observe("native_log_level_restored"',
   'Observe("mcm_log_level_restored"',
  );
 });

 it("travels on a real manual link, loads in place, and measures the shelf without relinking", () => {
  const travel = functionBody("PrepareManualWorkshopLink");
  const checkpoint = functionBody("WaitForCheckpoint");
  const crafting = functionBody("WorkshopCraftingCase");
  const scenario = SMOKE_SCENARIOS.find(entry => entry.id === "workshop_crafting_consumption");
  expect(scenario?.checks.map(check => check.id)).toEqual([...checkIds(travel), ...checkIds(crafting)]);
  expectInOrder(travel,
   'LTMN2:Config.SetBool("AutomaticallyLinkAndUnlinkToWorkshop", false)',
   "mcmQuest.ToggleLinkToWorkshop()",
   'Observe("manual_link"',
   'OperatorStage("Leave this settlement',
   'Observe("linked_away"',
   'OperatorStage("Return to the SAME starting Location',
   'Observe("linked_on_return"',
  );
  const link = functionBody("ManualWorkshopLinkIntact");
  expect(link).toContain("!settings.AutomaticallyLinkAndUnlinkToWorkshop");
  expect(link).toContain("systemQuest.IsWorkshopLinkedToLootMan(workshopLocation");
  expect(checkpoint).toContain('RegisterForRemoteEvent(player, "OnPlayerLoadGame")');
  expect(checkpoint).toContain("!sawLoad");
  expect(checkpoint).toContain("Ready() && settings.IsNativePluginPresent");
  expectInOrder(crafting,
   "PrepareManualWorkshopLink()",
   "AddItem(steel, 20, true)",
   "WaitForCheckpoint(",
   'Observe("linked_after_load"',
   'Observe("steel_seeded", 0.0, beforeSteel, 20.0)',
   'LogEvent("smoke", "workshop_crafting_begin", identity)',
   "LTMN2:Utils.CheckEnv()",
   "LTMN2:Utils.CheckStatus()",
   'WaitForMenu("WorkshopMenu", true)',
   'WaitForMenu("WorkshopMenu", false)',
   'LogEvent("smoke", "workshop_crafting_end"',
   'Observe("steel", beforeSteel, afterSteel, -2.0, true)',
   'Observe("player_steel", playerBefore, playerAfter, 0.0, true)',
   'Observe("workshop_steel", workshopBefore, workshopAfter, 0.0, true)',
   'Observe("linked_after_build"',
  );
  expect(crafting).toContain('recipe=0023AE1A');
  expect(crafting).not.toMatch(/\.(?:LinkWorkshop(?:Location)?|RememberLinkedWorkshop|RememberWorkshopSupplyLink|ToggleLinkToWorkshop)\(|RestoreWorkshopLink\(/);
  expect(crafting).not.toContain("SetLogLevel");
 });

 it("pins real linked and unlinked menu-opening measurements in separate suites", () => {
  const timing = functionBody("WorkshopTimingCase");
  for (const [state, mode] of [["linked", 1], ["unlinked", 0]] as const) {
   const scenarios = SMOKE_SCENARIOS.filter(test => test.suite === `workshop-timing-${state}`);
   expect(scenarios).toHaveLength(1);
   expect(scenarios[0].value).toBe(mode);
   expect(scenarios[0].checks.map(check => check.id)).toEqual(checkIds(timing));
   expect(scenarios[0].checks).toContainEqual({ id: "linked", op: "eq", expected: mode });
   expect(scenarios[0].checks).toContainEqual({ id: "linked_after", op: "eq", expected: mode });
   expect(scenarios[0].checks).toContainEqual({ id: "menu_open_seconds", op: "lte", minimum: 0, expected: 90 });
  }
  expectInOrder(timing,
   "AddItem(steel, 20, true)",
   'Observe("workshop_items", 0.0, workshop.GetItemCount()',
   'Observe("menu_closed_before", 0.0, (!UI.IsMenuOpen("WorkshopMenu"))',
   "float started = Utility.GetCurrentRealTime()",
   "workshop.StartWorkshop()",
   'bool opened = UI.IsMenuOpen("WorkshopMenu")',
   "float elapsed = Utility.GetCurrentRealTime() - started",
   "Utility.WaitMenuMode(0.25)",
   'Observe("menu_open_seconds"',
   'WaitForMenu("WorkshopMenu", false)',
  );
  expect(timing).not.toContain("OperatorStage");
 });
});
