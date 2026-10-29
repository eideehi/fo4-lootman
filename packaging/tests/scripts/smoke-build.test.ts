import fs from "node:fs";
import path from "node:path";
import { globSync } from "glob";
import { describe, expect, it } from "vitest";
import { smokeImportDirs, smokeProject } from "../../scripts/build-smoke.js";
import type { Config } from "../../scripts/config.js";

const root = process.cwd();
describe("smoke build isolation and Papyrus source policy (not gameplay evidence)", () => {
	it("prioritizes current repository product imports over installed classes", () => {
		const dirs = smokeImportDirs({ projectRoot: root, papyrusSourceDir: "/installed" } as Config, "/smoke/overlay");
		expect(dirs).toEqual([path.join(root, "papyrus/smoke"), path.join(root, "papyrus/Scripts/Source/User"), "/smoke/overlay", "/installed/User", "/installed/Base"]);
		const xml = smokeProject("flags&.flg", "output", dirs);
		expect(xml).toContain('Release="false" Final="false"'); expect(xml).toContain("flags&amp;.flg");
		expect(xml.match(/<Script>/g)).toHaveLength(2); expect(xml).toContain("<Script>LTMN2:SmokeRunner</Script>");
	});
	it("excludes both smoke PSC files from the product collector glob", () => {
		const collected = globSync("**/*.psc", { cwd: path.join(root, "papyrus/Scripts/Source/User") });
		expect(collected.some(p => /smoke/i.test(p))).toBe(false);
		expect(globSync("**/*.psc", { cwd: path.join(root, "papyrus/smoke") }).sort()).toEqual(["LTMN2/Smoke.psc", "LTMN2/SmokeRunner.psc"]);
	});
	it("pins script identity and source IDs independently of builder constants", () => {
		const entry = fs.readFileSync(path.join(root, "papyrus/smoke/LTMN2/Smoke.psc"), "utf8"), runner = fs.readFileSync(path.join(root, "papyrus/smoke/LTMN2/SmokeRunner.psc"), "utf8");
		expect(entry).toContain('GetFormFromFile(0x801, "LootMan-Smoke.esp")');
		for (const id of ["800", "803", "804", "805"]) expect(runner).toContain(`GetFormFromFile(0x${id}, "LootMan-Smoke.esp")`);
		expect(runner).toContain("Scriptname LTMN2:SmokeRunner extends ObjectReference");
		expect(runner.match(/mcmQuest.ExecuteLooting\(\)/g)).toHaveLength(2);
		expect(runner.indexOf("CaptureAndConfigure()", runner.indexOf("Event OnTimer"))).toBeLessThan(runner.indexOf("player.MoveTo(self)"));
		expect(runner.indexOf("secondPencil.EnableNoWait()")).toBeGreaterThan(runner.indexOf("event=result case=container_pickup"));
		expect(runner).toContain('LTMN2:Config.SetBool("EnableLootMan", false)');
		expect(runner).toContain("settings.LootManRef.GetItemCount() != 0");
		expect(runner).toContain("target.IsDeleted() || target.IsDisabled()");
		expect(runner).not.toContain("player.AddItem");
	});
	it("consumes restoration ownership once and clears evidence before a rejected later attempt", () => {
		// Papyrus cannot execute in this host test: pin the ownership boundaries explicitly.
		const runner = fs.readFileSync(path.join(root, "papyrus/smoke/LTMN2/SmokeRunner.psc"), "utf8");
		const body = (name: string): string => {
			const match = new RegExp(`(?:bool )?Function ${name}\\([^\\n]*\\)\\n([\\s\\S]*?)\\nEndFunction`).exec(runner);
			expect(match, `${name} function exists`).not.toBeNull();
			return match![1];
		};
		const begin = body("Begin"), restore = body("Restore"), finish = body("Finish"), capture = body("CaptureAndConfigure");
		const ownershipGuard = restore.indexOf("If (!captured)\n        Return false\n    EndIf");
		const consume = restore.indexOf("captured = false");
		expect(ownershipGuard).toBeGreaterThanOrEqual(0);
		expect(consume).toBeGreaterThan(ownershipGuard);
		expect(consume).toBeLessThan(restore.indexOf("LTMN2:Config."));
		expect(runner.match(/captured = true/g)).toHaveLength(1);
		expect(capture.indexOf("captured = true")).toBeLessThan(capture.indexOf("LTMN2:Config."));
		const overlapReturn = begin.indexOf("Return\n    EndIf");
		const resetEvidence = begin.indexOf("baselinesCaptured = false");
		expect(resetEvidence).toBeGreaterThan(overlapReturn);
		expect(resetEvidence).toBeLessThan(begin.indexOf("Debug.OpenUserLog"));
		expect(begin.indexOf("phase = 0")).toBeLessThan(begin.indexOf('Finish(false, "log_write")'));
		expect(finish.match(/Restore\(\)/g)).toHaveLength(1);
		expect(finish).toContain("bool restored = Restore()");
		expect(finish).toContain("If (success && restored && logHealthy)");
		expect(finish.indexOf("baselinesCaptured = false")).toBeLessThan(finish.indexOf("running = false"));
	});
	it("binds success evidence to measured inventories and consumed references", () => {
		// This checks source wiring only; host protocol tests separately check the arithmetic.
		const runner = fs.readFileSync(path.join(root, "papyrus/smoke/LTMN2/SmokeRunner.psc"), "utf8");
		for (const pass of ["first", "repeat"]) {
			expect(runner).toContain(`int ${pass}PencilAfter = player.GetItemCount(pencil)`);
			expect(runner).toContain(`int ${pass}CapsAfter = player.GetItemCount(caps)`);
			expect(runner).toContain(`int ${pass}PencilDelta = ${pass}PencilAfter - pencilBaseline`);
			expect(runner).toContain(`int ${pass}CapsDelta = ${pass}CapsAfter - capsBaseline`);
			expect(runner).toContain(`int ${pass}Remaining = chest.GetItemCount()`);
			expect(runner).toContain(`If (Consumed(firstPencil))\n            ${pass}Consumed += 1`);
		}
		expect(runner).toContain("If (Consumed(secondPencil))\n            repeatConsumed += 1");
		const rows = runner.split("\n").filter(line => line.includes("event=result"));
		expect(rows).toHaveLength(2);
		expect(rows[0]).toContain('pencils=" + firstPencilDelta + " consumed=" + firstConsumed');
		expect(rows[0]).toContain('caps=" + firstCapsDelta + " remaining=" + firstRemaining');
		expect(rows[1]).toContain('pencils=" + repeatPencilDelta + " caps=" + repeatCapsDelta + " consumed=" + repeatConsumed + " remaining=" + repeatRemaining');
		for (const row of rows) { expect(row).toContain('pencil_before=" + pencilBaseline'); expect(row).toContain('caps_before=" + capsBaseline'); }
	});
});
