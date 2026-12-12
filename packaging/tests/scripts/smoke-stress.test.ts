import fs from "node:fs";
import { describe, expect, it } from "vitest";
import { smokeDataSource } from "../../scripts/build-smoke.js";
import { getSmokeCases, SMOKE_CATALOG_VERSION } from "../../scripts/smoke-catalog.js";
import { verifySmokeLog } from "../../scripts/verify-smoke-log.js";

const suite = "inventory-stress";
const token = "inventory-stress-test";
const runner = fs.readFileSync("papyrus/smoke/LTMN2/SmokeRunner.psc", "utf8");

function runnerBody(name: string): string {
	const match = new RegExp(`Function ${name}\\([^\\n]*\\)\\n([\\s\\S]*?)\\nEndFunction`).exec(runner);
	expect(match, name).not.toBeNull();
	return match![1];
}

// Synthetic host receipts exercise predicates with a timeout on pass 1
// and a successful delivery on pass 3.
function receipt(change?: { id: string; after: number }, swapCases = false): string {
	const cases = [...getSmokeCases(suite)];
	if (swapCases) [cases[0], cases[1]] = [cases[1], cases[0]];
	return [
		`event=start suite=${suite} catalog=${SMOKE_CATALOG_VERSION} cases=${cases.length}`,
		...cases.flatMap(({ id, checks }) => [
			...checks.map(check => {
				const before = check.op === "delta" ? 7 : 0;
				let after = before + check.expected;
				if (/^pass_\d_time_hit$/.test(check.id)) after = Number(check.id.startsWith("pass_1_"));
				if (/^pass_\d_control_received$/.test(check.id)) after = Number(/^pass_[345]_/.test(check.id));
				if (/^pass_\d_interval_/.test(check.id)) after = 10.1;
				if (check.id.endsWith("elapsed_ms")) after = 12.25;
				if (check.id === change?.id) after = change.after;
				return `event=observe case=${id} check=${check.id} before=${before} after=${after}`;
			}),
			`event=result case=${id} status=PASS`,
		]),
		"event=cleanup status=PASS restored=1",
		`event=end status=PASS cases=${cases.length}`,
	].map((row, seq) => `LTMN_SMOKE_V2 run=${token} seq=${seq} ${row}`).join("\n");
}

describe("inventory stress smoke", () => {
	it("selects the three ordered cases separately from all", () => {
		const cases = getSmokeCases(suite);
		expect(cases.map(entry => entry.id)).toEqual(["stress_delivery", "stress_scrap", "stress_scan"]);
		expect(cases.map(entry => entry.checks.length)).toEqual([7, 9, 59]);
		expect(getSmokeCases("all").some(entry => entry.id.startsWith("stress_"))).toBe(false);
		expect(verifySmokeLog(receipt(), token, suite)).toEqual({ token, cases: 3 });
		expect(() => verifySmokeLog(receipt(undefined, true), token, suite)).toThrow();
	});

	it.each([
		["source_remaining", 1],
		["received_forms", 511],
		["removed_forms", 511],
		["lead", 518],
		["wood", 520],
		["control_consumed_before", 1],
		["control_received", 9],
		["near_forms_after", 511],
		["second_total_before", 511],
		["pass_2_budget_enabled", 0],
		["pass_2_budget_ms", 0],
		["pass_2_interval_seconds", 9.5],
		["pass_2_interval_seconds", 15],
		["pass_4_time_hit", 2],
		["pass_1_time_hit", 0],
		["pass_2_time_hit", -1],
		["pass_2_control_received", 0.5],
		["pass_4_control_received", 0],
		["pass_5_control_received", 0],
		["timeouts_before_control", 2],
		["pass_5_control_received", 2],
	] as const)("rejects incorrect %s evidence", (id, after) => {
		expect(() => verifySmokeLog(receipt({ id, after }), token, suite)).toThrow();
	});

	it("rejects a run that reaches the key without any timed-out pass", () => {
		const noTimeout = receipt({ id: "timeouts_before_control", after: 0 })
			.replace("check=pass_1_time_hit before=0 after=1", "check=pass_1_time_hit before=0 after=0");
		expect(() => verifySmokeLog(noTimeout, token, suite)).toThrow();
	});

	it("uses generated fixture forms and exercises the real delivery, Scrap All and timed native entry points", () => {
		const generated = smokeDataSource();
		expect(generated).toContain("int Function StressItemCount() global\n    Return 512");
		expect(generated).toContain('Game.GetFormFromFile(2560 + index, "LootMan-Smoke.esp")');
		expect(runnerBody("StressDeliveryCase")).toContain("systemQuest.DeliverLootManInventory()");
		expect(runnerBody("StressScrapCase")).toContain("mcmQuest.ScrapItemsType = mcmQuest.SCRAP_ITEM_ALL");
		expect(runnerBody("StressScrapCase")).toContain("mcmQuest.ScrapItems()\n    WaitUtility()");
		const scan = runnerBody("StressScanCase");
		expect(scan).toContain('PutBool("EnableMISCItemOther", false)');
		expect(scan).toContain('SetFloat("LootingTimeBudgetMs", 0.1)');
		expect(scan).toContain('SetBool("UseLootingTimeBudget", true)');
		expect(scan.match(/"UseLootingTimeBudget"/g)).toHaveLength(1);
		expect(scan).toContain("While (passNumber <= 5)");
		expect(scan).toContain("int[] result = NativePass()");
		expect(scan).toContain("int timeHit = result[4]");
		expect(scan).toContain("timeHit == 1 && received == 0 && !pickupConsumed");
		expect(scan.indexOf('Observe("control_received_before"')).toBeLessThan(scan.indexOf("NativePass()"));
		expect(scan.indexOf("NativePass()")).toBeLessThan(scan.indexOf('Observe("control_received"'));
		expect(runnerBody("UsesFixtureRoom")).toContain('suite == "inventory-stress"');
		expect(runner).toContain("ElseIf (UsesFixtureRoom())\n                player.MoveTo(self)");
	});
});
