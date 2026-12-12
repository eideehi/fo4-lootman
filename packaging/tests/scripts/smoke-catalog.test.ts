import fs from "node:fs";
import { describe, expect, it } from "vitest";
import { getSmokeCases, SMOKE_BOOL_SETTINGS, SMOKE_CATALOG_VERSION, SMOKE_FLOAT_SETTINGS, SMOKE_INT_SETTINGS, SMOKE_SCENARIOS, SMOKE_SUITE_NAMES } from "../../scripts/smoke-catalog.js";
import { smokeDataSource } from "../../scripts/build-smoke.js";

describe("full-feature smoke catalog", () => {
 it("pins the current inventory, distinct environment suites and unknown-suite failure", () => {
  expect(SMOKE_CATALOG_VERSION).toBe("full-2");
  expect(Object.fromEntries(SMOKE_SUITE_NAMES.map(suite=>[suite,getSmokeCases(suite).length]))).toEqual({all:172,workshop:16,menu:4,lifecycle:2,"fresh-install":1,uninstall:1,outdoor:4,"protected-world":1,"shipment-control":1,"shipment-uninstall":1,"inventory-stress":3,"workshop-timing-linked":1,"workshop-timing-unlinked":1});
  expect(()=>getSmokeCases("pickup")).toThrow(/Unknown/);
  expect(new Set(SMOKE_SCENARIOS.map(test=>test.id)).size).toBe(SMOKE_SCENARIOS.length);
 });
 it("requires negative and positive evidence for twelve world categories, eight inventory types and fifteen subtypes", () => {
  const tests = getSmokeCases("all"), byId = (id:string)=>tests.find(test=>test.id===id);
  for (const type of ["acti","alch","ammo","armo","book","cont","flor","ingr","keym","misc","npc_","weap"]) {
   for (const enabled of [false,true]) {
    const test = byId(`world_${type}_${enabled?"on":"off"}`)!;
    expect(test).toBeDefined(); expect(test.checks.find(check=>check.id==="received")?.expected).toBe(Number(enabled));
    expect(test.checks.find(check=>check.id==="control")?.expected).toBe(1);
   }
  }
  expect(SMOKE_SCENARIOS.filter(test=>test.kind==="inventory")).toHaveLength(16);
  expect(SMOKE_SCENARIOS.filter(test=>test.kind==="subtype")).toHaveLength(30);
  for (const prefix of ["world_","inventory_","subtype_"]) for (const off of tests.filter(test=>test.id.startsWith(prefix)&&test.id.endsWith("_off"))) expect(byId(off.id.replace(/_off$/,"_on"))).toBeDefined();
 });
 it("keeps every feature family executable and host-owned predicates distinct from log data", () => {
  const ids = new Set(SMOKE_SCENARIOS.map(test=>test.id));
  for (const id of ["repeat_no_duplicate","legendary_armor_legendary_allow","legendary_mine_exception","delivery_shipment_player","delivery_shipment_workshop","lock_workshop_pins","lock_locksmith04_free","capacity_player_pending","capacity_workshop_exact_fit","budget_time","utility_scrap_armor","transfer_player_favorite","workshop_location_transition","workshop_crafting_consumption","lifecycle_load_reinitialize","lifecycle_uninstall","lifecycle_install","outdoor_neighbor_cell"]) expect(ids.has(id),id).toBe(true);
  for (const test of SMOKE_SCENARIOS) {
   expect(test.checks.length).toBeGreaterThan(0); expect(new Set(test.checks.map(check=>check.id)).size).toBe(test.checks.length);
   for (const check of test.checks) {expect(Number.isFinite(check.expected)).toBe(true);expect(["eq","delta","gte","lte"]).toContain(check.op);}
  }
  expect(SMOKE_SCENARIOS.filter(test=>test.kind==="move")).toHaveLength(9);
  expect(SMOKE_SCENARIOS.filter(test=>test.kind==="scrap_utility")).toHaveLength(4);
  expect(SMOKE_SCENARIOS.filter(test=>test.kind==="workshop_route")).toHaveLength(6);
 });
 it("checks chronological pin inventory deltas against independent lock costs", () => {
  const expected = {
   lock_unlock_disabled: 0, lock_no_pin: 0, lock_novice_pin: -1,
   lock_advanced_no_perk: 0, lock_advanced_perk: -2, lock_master_perk: -4,
   lock_expert_perk: -3, lock_workshop_pins: -1, lock_locksmith04_free: 0,
   lock_key_required: 0,
  };
  const locks = SMOKE_SCENARIOS.filter(test=>test.kind === "lock");
  expect(locks).toHaveLength(10);
  for (const [id, delta] of Object.entries(expected)) {
   const check = locks.find(test=>test.id === id)!.checks.find(check=>check.id === "pins_spent");
   expect(check).toEqual({ id: "pins_spent", op: "delta", expected: delta });
  }
 });
 it("requires an extra weighted item in both already-overweight disabled-limit cases", () => {
  for (const [id, mode] of [["capacity_player_disabled_limit",5],["capacity_workshop_disabled_limit",11]] as const) {
   const test = SMOKE_SCENARIOS.find(test=>test.id === id)!;
   expect(test.value).toBe(mode);
   expect(test.specimen).toBe("ingredient");
   expect(test.checks.find(check=>check.id === "received")).toEqual({id:"received",op:"delta",expected:1});
   expect(test.checks.find(check=>check.id === "source_remaining")?.expected).toBe(0);
  }
 });
 it("pins floor and container shipment counts in both selected delivery modes", () => {
  for (const [suffix, count, mode] of [["workshop", 1, 0], ["player", 1, 1], ["container_workshop", 3, 2], ["container_player", 3, 3]] as const) {
   const entry = SMOKE_SCENARIOS.find(test => test.id === `delivery_shipment_${suffix}`)!;
   expect(entry).toMatchObject({suite: "all", kind: "shipment", specimen: "shipment", value: mode});
   expect(entry.checks).toEqual([
    {id: "ready", op: "eq", expected: 1},
    {id: "source_seeded", op: "eq", expected: count},
    {id: "player", op: "delta", expected: 0},
    {id: "pending", op: "eq", expected: 0},
    {id: "received", op: "delta", expected: count},
    {id: "total", op: "delta", expected: count},
    {id: "source_remaining", op: "eq", expected: 0},
    {id: "delayed_player", op: "delta", expected: 0},
    {id: "delayed_pending", op: "eq", expected: 0},
    {id: "delayed_workshop", op: "delta", expected: count},
    {id: "delayed_total", op: "delta", expected: count},
   ]);
  }
 });
 it("preserves post-load scheduler evidence and tests exact shipment delivery after both loads", () => {
  for (const entry of getSmokeCases("lifecycle")) {
   const expected = Object.fromEntries(entry.checks.map(check => [check.id, check.expected]));
   expect(expected).toMatchObject({load_ready: 1, source_ready: 1, shipment_remaining: 0, shipment_workshop: 1, shipment_player: 0, shipment_pending: 0, delayed_workshop: 1, delayed_total: 1});
   if (entry.id === "lifecycle_load_scheduler") expect(expected).toMatchObject({pencil_received: 1, pencil_remaining: 0, shipment_auto_remaining: 0});
  }
 });
 it("snapshots exactly all readable configuration settings and generates contiguous suite ranges", () => {
  const config=fs.readFileSync("papyrus/Scripts/Source/User/LTMN2/Config.psc","utf8");
  for (const [type,names] of [["bool",SMOKE_BOOL_SETTINGS],["float",SMOKE_FLOAT_SETTINGS],["int",SMOKE_INT_SETTINGS]] as const) {
   const read=config.slice(config.indexOf(`${type} Function Read${type[0].toUpperCase()+type.slice(1)}`)).split("EndFunction")[0];
   const reads=[...read.matchAll(/Return properties\.([A-Za-z0-9_]+)/g)].map(match=>match[1]);
   expect([...names].sort()).toEqual(reads.sort());
  }
  expect(SMOKE_BOOL_SETTINGS[0]).toBe("EnableLootMan");
  const source=smokeDataSource();let offset=0;
  for(const suite of SMOKE_SUITE_NAMES){const cases=getSmokeCases(suite);expect(SMOKE_SCENARIOS.slice(offset,offset+cases.length).map(test=>test.id)).toEqual(cases.map(test=>test.id));expect(source).toContain(`Return ${offset}`);offset+=cases.length;}
 });
});
