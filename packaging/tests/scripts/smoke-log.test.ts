import { afterEach, describe, expect, it, vi } from "vitest";
import { verifySmokeLog } from "../../scripts/verify-smoke-log.js";
import * as catalog from "../../scripts/smoke-catalog.js";

const token = "smoke-new-42";
function trace(t = token, pencilBefore = 0, capsBefore = 0): string {
	return ["event=start suite=pickup", `event=result case=loose_pickup status=PASS pencils=1 consumed=1 pencil_before=${pencilBefore} pencil_after=${pencilBefore + 1}`, `event=result case=container_pickup status=PASS caps=3 remaining=0 caps_before=${capsBefore} caps_after=${capsBefore + 3}`, `event=result case=repeat_no_duplicate status=PASS pencils=2 caps=3 consumed=2 remaining=0 pencil_before=${pencilBefore} pencil_after=${pencilBefore + 2} caps_before=${capsBefore} caps_after=${capsBefore + 3}`, "event=cleanup status=PASS restored=1", "event=end status=PASS cases=3"].map(s => `[timestamp] LTMN_SMOKE_V1 run=${t} ${s}`).join("\n");
}
describe("smoke log verifier", () => {
	it("allows the marker prefix inside a valid run token but rejects a second record", () => {
		const run = "LTMN_SMOKE_trial";
		expect(verifySmokeLog(trace(run), run).cases).toBe(3);
		expect(verifySmokeLog(syntheticTrace(undefined, run), run).cases).toBe(172);
		expect(() => verifySmokeLog(trace(run).replace("event=end", "LTMN_SMOKE_V1 event=end"), run)).toThrow();
	});
	it("accepts exact successful latest run and inventory evidence", () => { expect(verifySmokeLog(`noise\n${trace("old")}\n${trace()}`, token)).toEqual({ token, cases: 3 }); });
	it("accepts measured deltas from nonzero preexisting player inventory", () => { expect(verifySmokeLog(trace(token, 17, 250), token)).toEqual({ token, cases: 3 }); });
	it("rejects stale complete log even if a new attempt wrote no records", () => { expect(() => verifySmokeLog(trace("old"), token)).toThrow(/fresh run token/); });
	it("rejects a newer incomplete run after a complete old run", () => { expect(() => verifySmokeLog(`${trace("old")}\nLTMN_SMOKE_V1 run=${token} event=start suite=pickup`, token)).toThrow(/Incomplete/); });
	it("rejects a reused caller token", () => { expect(() => verifySmokeLog(`${trace()}\n${trace()}`, token)).toThrow(/reused/); });
	it.each(["loose_pickup", "container_pickup", "repeat_no_duplicate"])("rejects failed case %s", name => { expect(() => verifySmokeLog(trace().replace(`case=${name} status=PASS`, `case=${name} status=FAIL`), token)).toThrow(); });
	it("rejects a duplicate case in place of a required case", () => { expect(() => verifySmokeLog(trace().replace("case=container_pickup", "case=loose_pickup"), token)).toThrow(); });
	it("rejects missing cleanup or terminal", () => { for (const marker of ["event=cleanup", "event=end"]) expect(() => verifySmokeLog(trace().split("\n").filter(l => !l.includes(marker)).join("\n"), token)).toThrow(); });
	it("rejects truncation, malformed and duplicate fields", () => { for (const changed of [trace().slice(0, -6), trace().replace("cases=3", "cases=3 cases=3"), trace().replace("pencils=2", "pencils=?")]) expect(() => verifySmokeLog(changed, token)).toThrow(); });
	it("rejects reordered records and interleaved attempts", () => { const lines = trace().split("\n"); [lines[1], lines[2]] = [lines[2], lines[1]]; expect(() => verifySmokeLog(lines.join("\n"), token)).toThrow(); expect(() => verifySmokeLog(trace().replace("event=cleanup", "run=other event=cleanup"), token)).toThrow(); });
	it("requires positive repeat pickup evidence and no extra caps", () => { for (const changed of [trace().replace("pencils=2", "pencils=1"), trace().replace("consumed=2", "consumed=1"), trace().replace("pencils=2 caps=3", "pencils=2 caps=6")]) expect(() => verifySmokeLog(changed, token)).toThrow(/evidence/); });
	it("rejects cleanup and terminal mutations", () => { expect(() => verifySmokeLog(trace().replace("restored=1", "restored=0"), token)).toThrow(); expect(() => verifySmokeLog(trace().replace("event=end status=PASS", "event=end status=ERROR"), token)).toThrow(); });
	it("requires valid expected token and smoke records", () => { expect(() => verifySmokeLog(trace(), "")).toThrow(); expect(() => verifySmokeLog("", token)).toThrow(); });
	it("rejects missing raw readings even when old literal evidence says PASS", () => {
		for (const field of ["pencil_before", "pencil_after", "caps_before", "caps_after"]) {
			expect(() => verifySmokeLog(trace().replace(new RegExp(` ${field}=[0-9]+`, "g"), ""), token)).toThrow(/reading/);
		}
	});
	it("rejects inconsistent before/after evidence for each case", () => {
		for (const changed of [trace().replace("pencil_after=1", "pencil_after=2"), trace().replace("caps_after=3", "caps_after=4"), trace().replace("pencil_after=2", "pencil_after=1"), trace().replace(/caps_after=3(?=\n[^\n]*event=cleanup)/, "caps_after=6")]) expect(() => verifySmokeLog(changed, token)).toThrow(/contradict/);
	});
	it("rejects negative or unsafe raw inventory readings", () => {
		for (const invalid of ["-1", "9007199254740992", "Infinity", "1e3"]) expect(() => verifySmokeLog(trace().replace("pencil_before=0", `pencil_before=${invalid}`), token)).toThrow(/reading/);
	});
	it("rejects a repeat case with a different baseline despite individually correct deltas", () => {
		const lines = trace(token, 17, 250).split("\n");
		lines[3] = lines[3].replace("pencil_before=17 pencil_after=19", "pencil_before=18 pencil_after=20");
		expect(() => verifySmokeLog(lines.join("\n"), token)).toThrow(/baselines/);
	});
});

// These are synthetic parser receipts, never evidence of an in-game smoke PASS.
function syntheticRows(suite = "all"): string[] {
	const cases = catalog.getSmokeCases(suite);
	return [
		`event=start suite=${suite} catalog=${catalog.SMOKE_CATALOG_VERSION} cases=${cases.length}`,
		...cases.flatMap(entry => [
			...entry.checks.map(check => {
				const before = 17;
				const after = check.op === "delta" ? before + check.expected : check.expected;
				return `event=observe case=${entry.id} check=${check.id} before=${before} after=${after}`;
			}),
			`event=result case=${entry.id} status=PASS`,
		]),
		"event=cleanup status=PASS restored=1",
		`event=end status=PASS cases=${cases.length}`,
	];
}
function syntheticTrace(rows = syntheticRows(), t = token): string {
	return rows.map((row, seq) => `[synthetic] LTMN_SMOKE_V2 run=${t} seq=${seq} ${row}`).join("\n");
}
function mutateObservation(change: (row: string) => string): string {
	const rows = syntheticRows();
	const index = rows.findIndex(row => row.startsWith("event=observe"));
	rows[index] = change(rows[index]);
	return syntheticTrace(rows);
}

describe("V2 smoke log verifier with synthetic evidence", () => {
	afterEach(() => vi.restoreAllMocks());
	it("accepts all required catalog cases/checks from nonzero baselines", () => {
		expect(verifySmokeLog(syntheticTrace(), token)).toEqual({ token, cases: catalog.getSmokeCases("all").length });
		expect(verifySmokeLog(syntheticTrace(), token, "all")).toEqual({ token, cases: catalog.getSmokeCases("all").length });
	});
	it.each(["workshop", "menu", "lifecycle", "shipment-control", "shipment-uninstall", "workshop-timing-linked", "workshop-timing-unlinked"])("requires explicit selection of the real %s suite", suite => {
		expect(verifySmokeLog(syntheticTrace(syntheticRows(suite)), token, suite)).toEqual({ token, cases: catalog.getSmokeCases(suite).length });
		expect(() => verifySmokeLog(syntheticTrace(syntheticRows(suite)), token)).toThrow();
		expect(() => verifySmokeLog(syntheticTrace(), token, suite)).toThrow();
	});
	it("accepts names in the spelling that the game's case-insensitive strings produce", () => {
		const names = catalog.SMOKE_SCENARIOS.flatMap(entry => [entry.id, ...entry.checks.map(check => check.id)]);
		expect(names.filter(name => name !== name.toLowerCase())).toEqual([]);
		const spelled = syntheticTrace().replace("suite=all", "suite=All").replace(/check=([a-z])/g, (_, first: string) => `check=${first.toUpperCase()}`);
		expect(spelled).not.toBe(syntheticTrace());
		expect(verifySmokeLog(spelled, token, "all")).toEqual(verifySmokeLog(syntheticTrace(), token, "all"));
		expect(() => verifySmokeLog(spelled.replace("status=PASS", "status=pass"), token, "all")).toThrow();
	});
	it("requires the stored holotape to reach the player and both inventories to be empty", () => {
		const log = syntheticTrace(syntheticRows("uninstall"));
		expect(verifySmokeLog(log, token, "uninstall")).toEqual({ token, cases: 1 });
		for (const [check, expected] of [["tape_seeded", 1], ["pencils_returned", 19], ["tape_returned", 18], ["pending_remaining", 0], ["workshop_remaining", 0]]) {
			const wrong = log.replace(`check=${check} before=17 after=${expected}`, `check=${check} before=17 after=17`);
			expect(() => verifySmokeLog(wrong, token, "uninstall")).toThrow(String(check));
		}
	});
	it.each([-0.1, 90.01])("rejects invalid menu opening times (%s seconds)", seconds => {
		const suite = "workshop-timing-linked";
		const log = syntheticTrace(syntheticRows(suite)).replace("check=menu_open_seconds before=17 after=90", `check=menu_open_seconds before=17 after=${seconds}`);
		expect(() => verifySmokeLog(log, token, suite)).toThrow(/menu_open_seconds/);
	});
	it("rejects wrong catalog, requested suite, unknown suite, and case counts", () => {
		for (const changed of [syntheticTrace().replace("catalog=full-2", "catalog=full-1"), syntheticTrace().replace("suite=all", "suite=pickup"), syntheticTrace().replace(/cases=[0-9]+/, "cases=0"), syntheticTrace().replace(/cases=[0-9]+$/, "cases=0")]) expect(() => verifySmokeLog(changed, token)).toThrow();
		expect(() => verifySmokeLog(syntheticTrace(), token, "unknown_suite")).toThrow();
		expect(() => verifySmokeLog(trace(), token, "all")).toThrow(/suite/);
		expect(verifySmokeLog(trace(), token, "pickup")).toEqual({ token, cases: 3 });
	});
	it("requires fresh tokens across both protocol versions in either order", () => {
		for (const old of [trace("old"), syntheticTrace(undefined, "old")]) {
			expect(() => verifySmokeLog(old, token)).toThrow(/fresh run token/);
			expect(() => verifySmokeLog(`${syntheticTrace()}\n${old}`, token)).toThrow(/fresh run token/);
		}
		expect(verifySmokeLog(`${trace("old")}\n${syntheticTrace()}`, token)).toEqual({ token, cases: catalog.getSmokeCases("all").length });
		expect(verifySmokeLog(`${syntheticTrace(undefined, "old")}\n${trace()}`, token)).toEqual({ token, cases: 3 });
		for (const old of [trace(), syntheticTrace()]) expect(() => verifySmokeLog(`${old}\n${syntheticTrace()}`, token)).toThrow(/reused/);
	});
	it("rejects a latest incomplete attempt of either version", () => {
		for (const prefix of ["LTMN_SMOKE_V1", "LTMN_SMOKE_V2"]) expect(() => verifySmokeLog(`${syntheticTrace(undefined, "old")}\n${prefix} run=${token} seq=0 event=start suite=all`, token)).toThrow();
	});
	it("rejects omitted, duplicated, unknown and reordered cases", () => {
		const rows = syntheticRows(), cases = catalog.getSmokeCases("all");
		const first = cases[0], firstStart = 1, firstLength = first.checks.length + 1;
		const missing = [...rows.slice(0, firstStart), ...rows.slice(firstStart + firstLength)];
		const duplicate = [...rows.slice(0, firstStart), ...rows.slice(firstStart, firstStart + firstLength), ...rows.slice(firstStart)];
		for (const changed of [missing, duplicate, rows.map(row => row.replace(`case=${first.id} `, "case=unknown_case "))]) expect(() => verifySmokeLog(syntheticTrace(changed), token)).toThrow();
		if (cases.length < 2) throw new Error("The full catalog must contain multiple cases");
		const secondLength = cases[1].checks.length + 1;
		const reordered = [rows[0], ...rows.slice(firstStart + firstLength, firstStart + firstLength + secondLength), ...rows.slice(firstStart, firstStart + firstLength), ...rows.slice(firstStart + firstLength + secondLength)];
		expect(() => verifySmokeLog(syntheticTrace(reordered), token)).toThrow();
	});
	it("rejects omitted, duplicated, unknown or reordered checks despite PASS results", () => {
		const rows = syntheticRows(), index = rows.findIndex(row => row.startsWith("event=observe"));
		const omitted = rows.filter((_, i) => i !== index), duplicated = [...rows.slice(0, index), rows[index], ...rows.slice(index)];
		const reordered = [...rows]; [reordered[index], reordered[index + 1]] = [reordered[index + 1], reordered[index]];
		for (const changed of [omitted, duplicated, reordered]) expect(() => verifySmokeLog(syntheticTrace(changed), token)).toThrow();
		expect(() => verifySmokeLog(mutateObservation(row => row.replace(/check=[^ ]+/, "check=unknown_check")), token)).toThrow();
	});
	it("rejects runtime expected values, predicates and tolerance spoofing", () => {
		for (const field of ["expected=0", "tolerance=99999", "op=eq", "status=PASS", "__proto__=spoof"]) expect(() => verifySmokeLog(mutateObservation(row => `${row} ${field}`), token)).toThrow();
	});
	it("rejects nondecimal, missing, nonfinite and unsafe observations", () => {
		for (const value of ["NaN", "Infinity", "-Infinity", "1e3", "0x10", "9007199254740992", "-9007199254740992", "9007199254740992.5", "9007199254740991.1", "1.00000000000000000001", "--1", "1.2.3"]) expect(() => verifySmokeLog(mutateObservation(row => row.replace(/before=[^ ]+/, `before=${value}`)), token)).toThrow();
		for (const field of ["before", "after"]) expect(() => verifySmokeLog(mutateObservation(row => row.replace(new RegExp(` ${field}=[^ ]+`), "")), token)).toThrow();
	});
	it("rejects malformed fields, duplicate fields and unsupported markers", () => {
		for (const changed of [syntheticTrace().replace("seq=0", "seq=0 seq=0"), syntheticTrace().replace("event=start", "event=start broken"), syntheticTrace().replace("LTMN_SMOKE_V2", "LTMN_SMOKE_V3"), syntheticTrace().replace("LTMN_SMOKE_V2", "LTMN_SMOKE_V20")]) expect(() => verifySmokeLog(changed, token)).toThrow();
	});
	it("rejects noncontiguous sequence, interleaved tokens and versions", () => {
		for (const changed of [syntheticTrace().replace("seq=0", "seq=1"), syntheticTrace().replace("seq=1 ", "seq=0 "), syntheticTrace().replace("seq=1 ", "seq=01 "), syntheticTrace().replace("seq=1 ", "seq=2 "), syntheticTrace().replace(`run=${token} seq=1`, "run=other seq=1"), syntheticTrace().replace(/LTMN_SMOKE_V2(?=[^\n]*seq=1 )/, "LTMN_SMOKE_V1")]) expect(() => verifySmokeLog(changed, token)).toThrow();
	});
	it("rejects ERROR, failed results, failed cleanup and extra terminal records", () => {
		const rows = syntheticRows();
		for (const changed of [rows.map(row => row.startsWith("event=result") ? row.replace("status=PASS", "status=FAIL") : row), rows.map(row => row.startsWith("event=observe") ? row.replace("event=observe", "event=error") : row), rows.map(row => row.replace("restored=1", "restored=0")), rows.map(row => row.startsWith("event=cleanup") ? row.replace("status=PASS", "status=ERROR") : row), rows.map(row => row.startsWith("event=end") ? row.replace("status=PASS", "status=ERROR") : row), rows.slice(0, -1), rows.filter(row => !row.startsWith("event=cleanup")), [...rows, "event=end status=PASS cases=0"]]) expect(() => verifySmokeLog(syntheticTrace(changed), token)).toThrow();
	});
	it("independently pins delta, eq, gte, lte and host tolerance semantics", () => {
		const original = catalog.getSmokeCases;
		vi.spyOn(catalog, "getSmokeCases").mockImplementation(suite => suite === "oracle" ? [{ id: "arithmetic", checks: [
			{ id: "difference", op: "delta", expected: 3 },
			{ id: "exact", op: "eq", expected: -2.5, tolerance: 0.125 },
			{ id: "minimum", op: "gte", expected: 1, tolerance: 0.125 },
			{ id: "maximum", op: "lte", expected: -1, tolerance: 0.125 },
		] }] : original(suite));
		// Deliberately handwritten observations: independent of syntheticRows/oracle generation.
		const rows = ["event=start suite=oracle catalog=full-2 cases=1", "event=observe case=arithmetic check=difference before=-7 after=-4", "event=observe case=arithmetic check=exact before=100 after=-2.375", "event=observe case=arithmetic check=minimum before=100 after=0.875", "event=observe case=arithmetic check=maximum before=100 after=-0.875", "event=result case=arithmetic status=PASS", "event=cleanup status=PASS restored=1", "event=end status=PASS cases=1"];
		expect(verifySmokeLog(syntheticTrace(rows), token, "oracle")).toEqual({ token, cases: 1 });
		for (const [needle, replacement] of [["before=-7 after=-4", "before=0 after=-4"], ["after=-2.375", "after=-2.25"], ["after=0.875", "after=0.75"], ["after=-0.875", "after=-0.75"]]) expect(() => verifySmokeLog(syntheticTrace(rows).replace(needle, replacement), token, "oracle")).toThrow(/contradict/);
		const zeroTolerance = [...rows]; zeroTolerance[1] = zeroTolerance[1].replace("after=-4", "after=-3.999");
		expect(() => verifySmokeLog(syntheticTrace(zeroTolerance), token, "oracle")).toThrow(/contradict/);
		expect(() => verifySmokeLog(syntheticTrace(rows), token)).toThrow();
	});
});

type InventoryReading = readonly [check: string, before: number, after: number];

function shipmentTrace(control: boolean, edit: (observations: InventoryReading[]) => InventoryReading[] = observations => observations): string {
	const suite = control ? "shipment-control" : "shipment-uninstall";
	const id = control ? "shipment_burst_control" : "shipment_burst_uninstall";
	const observations: InventoryReading[] = [["ready", 0, 1], ["source_seeded", 0, 6]];
	if (control) {
		observations.push(
			["settled_source_remaining", 6, 0], ["settled_player", 9, 9], ["settled_pending", 0, 0], ["settled_workshop", 0, 6], ["settled_total", 9, 15],
			["delayed_source_remaining", 6, 0], ["delayed_player", 9, 9], ["delayed_pending", 0, 0], ["delayed_workshop", 0, 6], ["delayed_total", 9, 15],
		);
	} else {
		observations.push(
			["immediate_source_remaining", 6, 0], ["immediate_player", 9, 15], ["immediate_pending", 0, 0], ["immediate_workshop", 0, 0], ["immediate_total", 9, 15], ["immediate_flags", 0, 1],
			["delayed_source_remaining", 6, 0], ["delayed_player", 9, 15], ["delayed_pending", 0, 0], ["delayed_workshop", 0, 0], ["delayed_total", 9, 15], ["delayed_stopped", 0, 1],
		);
	}
	observations.push(["elapsed", 0, 2.5]);
	return syntheticTrace([
		`event=start suite=${suite} catalog=full-2 cases=1`,
		...edit(observations).map(([check, before, after]) => `event=observe case=${id} check=${check} before=${before} after=${after}`),
		`event=result case=${id} status=PASS`,
		"event=cleanup status=PASS restored=1",
		"event=end status=PASS cases=1",
	]);
}

describe("V2 shipment conservation evidence", () => {
	it("accepts the exact distinct destinations in independently constructed receipts", () => {
		expect(verifySmokeLog(shipmentTrace(true), token, "shipment-control")).toEqual({ token, cases: 1 });
		expect(verifySmokeLog(shipmentTrace(false), token, "shipment-uninstall")).toEqual({ token, cases: 1 });
	});
	it("rejects delivery to the wrong inventory even when the three-inventory total is conserved", () => {
		const normal = shipmentTrace(true, rows => rows.map(row => row[0] === "settled_player" ? [row[0], 9, 10] : row[0] === "settled_workshop" ? [row[0], 0, 5] : row));
		const uninstall = shipmentTrace(false, rows => rows.map(row => row[0] === "immediate_player" ? [row[0], 9, 14] : row[0] === "immediate_workshop" ? [row[0], 0, 1] : row));
		expect(() => verifySmokeLog(normal, token, "shipment-control")).toThrow(/contradict/);
		expect(() => verifySmokeLog(uninstall, token, "shipment-uninstall")).toThrow(/contradict/);
	});
	it("rejects delayed duplication despite the exact immediate uninstall return", () => {
		const duplicated = shipmentTrace(false, rows => rows.map(row => row[0] === "delayed_workshop" || row[0] === "delayed_total" ? [row[0], row[1], row[2] + 1] : row));
		expect(() => verifySmokeLog(duplicated, token, "shipment-uninstall")).toThrow(/contradict/);
	});
	it.each(["source_seeded", "immediate_source_remaining", "immediate_flags", "delayed_pending", "delayed_total", "delayed_stopped"])("rejects absent %s evidence with contiguous sequence and successful terminal rows", missing => {
		const insufficient = shipmentTrace(false, rows => rows.filter(([check]) => check !== missing));
		expect(() => verifySmokeLog(insufficient, token, "shipment-uninstall")).toThrow();
	});
	it("checks exact post-load shipment counts from both real-load case IDs", () => {
		const rows = syntheticRows("lifecycle");
		for (const id of ["lifecycle_load_reinitialize", "lifecycle_load_scheduler"]) {
			const movedToPlayer = rows.map(row => row.includes(`case=${id} check=shipment_player`) ? row.replace("after=17", "after=18") : row);
			expect(() => verifySmokeLog(syntheticTrace(movedToPlayer), token, "lifecycle")).toThrow(/contradict/);
		}
	});
});
