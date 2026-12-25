import fs from "node:fs";
import { isCliEntry } from "./config.js";
import { SMOKE_CASES } from "./smoke-fixture.js";
import { getSmokeCases, SMOKE_CATALOG_VERSION, type SmokeCheck } from "./smoke-catalog.js";

export const SMOKE_LOG_PREFIX = "LTMN_SMOKE_V1";
export const SMOKE_LOG_V2_PREFIX = "LTMN_SMOKE_V2";
type Row = Record<string, string>;

export function verifySmokeLog(log: string, expectedToken: string, expectedSuite?: string): { token: string; cases: number } {
	if (!/^[A-Za-z0-9_-]{1,80}$/.test(expectedToken)) throw new Error("Expected run token must contain 1-80 ASCII letters, digits, underscores or hyphens");
	const lines = log.split(/\r?\n/).filter(line => line.includes("LTMN_SMOKE_"));
	if (lines.length === 0) throw new Error("No smoke records found");
	const rows = lines.map(line => {
		const marker = /LTMN_SMOKE_V[12](?=\s)/.exec(line);
		if (!marker || marker.index !== line.indexOf("LTMN_SMOKE_") || line.indexOf("LTMN_SMOKE_", marker.index + 1) !== -1) throw new Error("Malformed or unsupported smoke marker");
		const payload = line.slice(marker.index + marker[0].length).trim();
		const row: Row = Object.create(null);
		for (const field of payload.split(/\s+/)) {
			const pair = (marker[0] === SMOKE_LOG_PREFIX ? /^([a-z_]+)=([A-Za-z0-9_-]+)$/ : /^([a-z_]+)=([A-Za-z0-9_.-]+)$/).exec(field);
			if (!pair || Object.hasOwn(row, pair[1])) throw new Error("Malformed smoke record");
			row[pair[1]] = pair[2];
		}
		if (!row.run || !row.event) throw new Error("Missing smoke record identity");
		return { version: marker[0], fields: row };
	});
	// The latest attempt owns the verdict. An old successful token cannot certify a new command.
	let start = -1;
	for (let i = 0; i < rows.length; i++) if (rows[i].fields.event === "start") start = i;
	if (start < 0 || rows[start].fields.run !== expectedToken) throw new Error("Latest smoke attempt does not match the expected fresh run token");
	if (rows.slice(0, start).some(row => row.fields.run === expectedToken)) throw new Error("Run token was reused");
	const version = rows[start].version;
	if (rows.slice(start).some(row => row.version !== version)) throw new Error("Interleaved smoke protocol versions");
	const attempt = rows.slice(start).map(row => row.fields);
	// Papyrus strings ignore case, so the game can write a name in another spelling, such as "check=Player".
	for (const row of attempt) for (const key of ["suite", "case", "check"]) if (row[key]) row[key] = row[key].toLowerCase();
	if (version === SMOKE_LOG_V2_PREFIX) return verifyV2(attempt, expectedToken, expectedSuite ?? "all");
	if (expectedSuite !== undefined && expectedSuite !== "pickup") throw new Error("Wrong smoke suite: V1 only supports pickup");
	return verifyV1(attempt, expectedToken);
}

function verifyV1(attempt: Row[], expectedToken: string): { token: string; cases: number } {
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

function verifyV2(attempt: Row[], expectedToken: string, expectedSuite: string): { token: string; cases: number } {
	const cases = getSmokeCases(expectedSuite);
	const requiredRows = 3 + cases.reduce((total, entry) => total + entry.checks.length + 1, 0);
	if (attempt.length !== requiredRows || attempt.some(row => row.run !== expectedToken)) throw new Error("Incomplete or interleaved smoke attempt");
	for (let i = 0; i < attempt.length; i++) if (attempt[i].seq !== String(i)) throw new Error("Smoke sequence must be zero-based and contiguous");
	function requireRow(index: number, expected: Row, fields: string[] = []): Row {
		const row = attempt[index];
		const keys = ["run", "seq", ...Object.keys(expected), ...fields];
		if (Object.keys(row).length !== keys.length || keys.some(key => !Object.hasOwn(row, key)) || Object.entries(expected).some(([key, value]) => row[key] !== value)) throw new Error(`Wrong smoke record at seq=${index}`);
		return row;
	}
	requireRow(0, { event: "start", suite: expectedSuite, catalog: SMOKE_CATALOG_VERSION, cases: String(cases.length) });
	let index = 1;
	for (const entry of cases) {
		const readings = entry.consistent ? new Map<string, number>() : undefined;
		for (const check of entry.checks) {
			const row = requireRow(index++, { event: "observe", case: entry.id, check: check.id }, ["before", "after"]);
			const before = decimalReading(row.before), after = decimalReading(row.after);
			if (!matchesCheck(check, before, after)) throw new Error(`Observed evidence contradicts ${entry.id}/${check.id}`);
			readings?.set(check.id, after);
		}
		if (readings && !entry.consistent?.(readings)) throw new Error(`Inconsistent observations for ${entry.id}`);
		requireRow(index++, { event: "result", case: entry.id, status: "PASS" });
	}
	requireRow(index++, { event: "cleanup", status: "PASS", restored: "1" });
	requireRow(index, { event: "end", status: "PASS", cases: String(cases.length) });
	return { token: expectedToken, cases: cases.length };
}

function decimalReading(value: string): number {
	const number = Number(value);
	// A nonzero fraction rounded to an integer could falsely certify an exact count.
	const roundedFraction = Number.isInteger(number) && /\.[0-9]*[1-9]/.test(value);
	if (!/^-?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$/.test(value) || !Number.isFinite(number) || Math.abs(number) > Number.MAX_SAFE_INTEGER || roundedFraction) throw new Error("Missing or invalid finite decimal smoke reading");
	return number;
}

function matchesCheck(check: SmokeCheck, before: number, after: number): boolean {
	const tolerance = check.tolerance ?? 0;
	if (!Number.isFinite(check.expected) || !Number.isFinite(tolerance) || tolerance < 0) throw new Error("Invalid host smoke oracle");
	const value = check.op === "delta" ? after - before : after;
	if (!Number.isFinite(value) || Math.abs(value) > Number.MAX_SAFE_INTEGER) return false;
	switch (check.op) {
		case "eq": case "delta": return Math.abs(value - check.expected) <= tolerance;
		case "gte": return value >= check.expected - tolerance;
		case "lte": return value <= check.expected + tolerance && (check.minimum === undefined || value >= check.minimum - tolerance);
		default: throw new Error("Unknown host smoke predicate");
	}
}

if (isCliEntry("verify-smoke-log")) {
	try {
		const args = process.argv.slice(2).filter(a => a !== "--");
		if (args.length !== 2 && args.length !== 3) throw new Error("Usage: pnpm run package:smoke:verify -- <log-path> <expected-fresh-run-token> [suite]");
		const result = verifySmokeLog(fs.readFileSync(args[0], "utf8"), args[1], args[2]);
		console.log(`Smoke PASS run=${result.token} cases=${result.cases}`);
	} catch (error) { console.error(error instanceof Error ? error.message : error); process.exitCode = 1; }
}
