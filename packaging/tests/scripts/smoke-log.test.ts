import { describe, expect, it } from "vitest";
import { verifySmokeLog } from "../../scripts/verify-smoke-log.js";

const token = "smoke-new-42";
function trace(t = token, pencilBefore = 0, capsBefore = 0): string {
	return ["event=start suite=pickup", `event=result case=loose_pickup status=PASS pencils=1 consumed=1 pencil_before=${pencilBefore} pencil_after=${pencilBefore + 1}`, `event=result case=container_pickup status=PASS caps=3 remaining=0 caps_before=${capsBefore} caps_after=${capsBefore + 3}`, `event=result case=repeat_no_duplicate status=PASS pencils=2 caps=3 consumed=2 remaining=0 pencil_before=${pencilBefore} pencil_after=${pencilBefore + 2} caps_before=${capsBefore} caps_after=${capsBefore + 3}`, "event=cleanup status=PASS restored=1", "event=end status=PASS cases=3"].map(s => `[timestamp] LTMN_SMOKE_V1 run=${t} ${s}`).join("\n");
}
describe("smoke log verifier", () => {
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
