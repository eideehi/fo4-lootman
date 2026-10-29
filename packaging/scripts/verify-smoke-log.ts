import fs from "node:fs";
import { isCliEntry } from "./config.js";
import { SMOKE_CASES } from "./smoke-fixture.js";

export const SMOKE_LOG_PREFIX = "LTMN_SMOKE_V1";
export function verifySmokeLog(log: string, expectedToken: string): { token: string; cases: number } {
	if (!/^[A-Za-z0-9_-]{1,80}$/.test(expectedToken)) throw new Error("Expected run token must contain 1-80 ASCII letters, digits, underscores or hyphens");
	const lines = log.split(/\r?\n/).filter(line => line.includes(SMOKE_LOG_PREFIX));
	if (lines.length === 0) throw new Error("No smoke records found");
	const rows = lines.map(line => {
		const payload = line.slice(line.indexOf(SMOKE_LOG_PREFIX) + SMOKE_LOG_PREFIX.length).trim();
		const row: Record<string, string> = {};
		for (const field of payload.split(/\s+/)) {
			const pair = /^([a-z_]+)=([A-Za-z0-9_-]+)$/.exec(field);
			if (!pair || Object.hasOwn(row, pair[1])) throw new Error("Malformed smoke record");
			row[pair[1]] = pair[2];
		}
		if (!row.run || !row.event) throw new Error("Missing smoke record identity");
		return row;
	});
	// The latest attempt owns the verdict. An old successful token cannot certify a new command.
	let start = -1;
	for (let i = 0; i < rows.length; i++) if (rows[i].event === "start") start = i;
	if (start < 0 || rows[start].run !== expectedToken) throw new Error("Latest smoke attempt does not match the expected fresh run token");
	if (rows.slice(0, start).some(row => row.run === expectedToken)) throw new Error("Run token was reused");
	const attempt = rows.slice(start);
	if (attempt.length !== 6 || attempt.some(row => row.run !== expectedToken)) throw new Error("Incomplete or interleaved smoke attempt");
	if (attempt[0].event !== "start" || attempt[0].suite !== "pickup") throw new Error("Wrong smoke start");
	for (let i = 0; i < SMOKE_CASES.length; i++) {
		const row = attempt[i + 1];
		if (row.event !== "result" || row.case !== SMOKE_CASES[i] || row.status !== "PASS") throw new Error(`Missing or failed case ${SMOKE_CASES[i]}`);
	}
	const loose = attempt[1], container = attempt[2], repeat = attempt[3];
	if (loose.pencils !== "1" || loose.consumed !== "1" || container.caps !== "3" || container.remaining !== "0" || repeat.pencils !== "2" || repeat.caps !== "3" || repeat.consumed !== "2" || repeat.remaining !== "0") throw new Error("Smoke inventory evidence does not match the required exact counts");
	function reading(row: Record<string, string>, field: string): number {
		const value = row[field];
		if (!/^(0|[1-9][0-9]*)$/.test(value ?? "") || !Number.isSafeInteger(Number(value))) throw new Error(`Missing or invalid observed inventory reading ${field}`);
		return Number(value);
	}
	function measuredDelta(row: Record<string, string>, item: string, expected: number): number {
		const before = reading(row, `${item}_before`), after = reading(row, `${item}_after`);
		if (after - before !== expected) throw new Error(`Observed ${item} before/after readings contradict the required delta`);
		return before;
	}
	const pencilBefore = measuredDelta(loose, "pencil", 1), capsBefore = measuredDelta(container, "caps", 3);
	if (measuredDelta(repeat, "pencil", 2) !== pencilBefore || measuredDelta(repeat, "caps", 3) !== capsBefore) throw new Error("Observed inventory baselines changed between cases");
	if (attempt[4].event !== "cleanup" || attempt[4].status !== "PASS" || attempt[4].restored !== "1") throw new Error("Successful settings cleanup missing");
	if (attempt[5].event !== "end" || attempt[5].status !== "PASS" || attempt[5].cases !== "3") throw new Error("Successful terminal record missing");
	return { token: expectedToken, cases: 3 };
}

if (isCliEntry("verify-smoke-log")) {
	try {
		const args = process.argv.slice(2).filter(a => a !== "--");
		if (args.length !== 2) throw new Error("Usage: pnpm run package:smoke:verify -- <log-path> <expected-fresh-run-token>");
		const result = verifySmokeLog(fs.readFileSync(args[0], "utf8"), args[1]);
		console.log(`Smoke PASS run=${result.token} cases=${result.cases}`);
	} catch (error) { console.error(error instanceof Error ? error.message : error); process.exitCode = 1; }
}
