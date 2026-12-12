import fs from "fs-extra";
import path from "node:path";
import { createHash } from "node:crypto";
import { glob } from "glob";
import { execa } from "execa";
import { type Config, createConfig, isCliEntry } from "./config.js";
import { prepareF4SEOverlay } from "./compile-papyrus.js";
import { runWindowsExe } from "./windows-exec.js";
import { toWindowsPath } from "./windows-path.js";
import { writeVerifiedPlugin } from "./plugin-bytes.js";
import { buildSmokeFixture, verifySmokeFixture, SMOKE_IDS, SMOKE_PLUGIN, SMOKE_SPECIMENS, SMOKE_STRESS_ITEM_COUNT } from "./smoke-fixture.js";

import { SMOKE_CATALOG_VERSION, SMOKE_SCENARIOS, SMOKE_SUITE_NAMES, SMOKE_BOOL_SETTINGS, SMOKE_FLOAT_SETTINGS, SMOKE_INT_SETTINGS } from "./smoke-catalog.js";

export function smokeImportDirs(config: Config, overlay: string): string[] {
	return [path.join(config.buildDirRoot ?? path.join(config.projectRoot, "packaging", "build"), "smoke", "generated"), path.join(config.projectRoot, "papyrus", "smoke"), path.join(config.projectRoot, "papyrus", "Scripts", "Source", "User"), overlay, path.join(config.papyrusSourceDir, "User"), path.join(config.papyrusSourceDir, "Base")];
}
function xml(value: string): string { return value.replaceAll("&", "&amp;").replaceAll('"', "&quot;").replaceAll("<", "&lt;").replaceAll(">", "&gt;"); }
export function smokeProject(flags: string, output: string, imports: string[]): string {
	return `<?xml version="1.0"?>\n<PapyrusProject xmlns="PapyrusProject.xsd" Flags="${xml(flags)}" Output="${xml(output)}" Asm="Discard" Optimize="false" Release="false" Final="false">\n<Imports>\n${imports.map(dir => `<Import>${xml(dir)}</Import>`).join("\n")}\n</Imports>\n<Scripts><Script>LTMN2:Smoke</Script><Script>LTMN2:SmokeRunner</Script><Script>LTMN2:SmokeProducer</Script><Script>LTMN2:SmokeData</Script></Scripts>\n</PapyrusProject>\n`;
}

/** Generated only beneath build/smoke; no product sources or compiled imports are overwritten. */
export function smokeDataSource(): string {
 const dispatch = (name: string, type: string, values: readonly (string | number)[], fallback: string): string => `${type} Function ${name}(int index) global\n${values.map((value, i) => `    ${i ? "ElseIf" : "If"} (index == ${i})\n        Return ${typeof value === "string" ? JSON.stringify(value) : value}`).join("\n")}\n    EndIf\n    Return ${fallback}\nEndFunction\n`;
 const chunks = ["Scriptname LTMN2:SmokeData native hidden\n; Generated from the host catalog. Do not edit generated build output.\n"];
 chunks.push(`int Function StressItemCount() global\n    Return ${SMOKE_STRESS_ITEM_COUNT}\nEndFunction\n`);
 chunks.push(`Form Function StressItem(int index) global\n    Return Game.GetFormFromFile(${SMOKE_IDS.stressPencil} + index, "${SMOKE_PLUGIN}")\nEndFunction\n`);
 for (const [name, key] of [["CaseId", "id"], ["Kind", "kind"], ["Specimen", "specimen"], ["Setting", "setting"]] as const) chunks.push(dispatch(name, "string", SMOKE_SCENARIOS.map(test => test[key]), '""'));
 chunks.push(dispatch("SpecimenName", "string", Object.keys(SMOKE_SPECIMENS), '""'));
 chunks.push(dispatch("Value", "int", SMOKE_SCENARIOS.map(test => test.value), "-1"));
 chunks.push(dispatch("CheckCount", "int", SMOKE_SCENARIOS.map(test => test.checks.length), "0"));
 chunks.push(`int Function First(string suite) global\n${SMOKE_SUITE_NAMES.map((suite, i) => `    ${i ? "ElseIf" : "If"} (suite == "${suite}")\n        Return ${SMOKE_SCENARIOS.findIndex(test => test.suite === suite)}`).join("\n")}\n    EndIf\n    Return -1\nEndFunction\n`);
 chunks.push(`int Function Count(string suite) global\n${SMOKE_SUITE_NAMES.map((suite, i) => `    ${i ? "ElseIf" : "If"} (suite == "${suite}")\n        Return ${SMOKE_SCENARIOS.filter(test => test.suite === suite).length}`).join("\n")}\n    EndIf\n    Return 0\nEndFunction\n`);
 chunks.push(`Form Function Item(string name) global\n${Object.entries(SMOKE_SPECIMENS).map(([name, [id]], i) => `    ${i ? "ElseIf" : "If"} (name == "${name}")\n        Return Game.GetFormFromFile(${id}, "LootMan-Smoke.esp")`).join("\n")}\n    ElseIf (name == "activator")\n        Return Game.GetFormFromFile(0x807, "LootMan-Smoke.esp")\n    ElseIf (name == "container")\n        Return Game.GetFormFromFile(0x806, "LootMan-Smoke.esp")\n    ElseIf (name == "vendor")\n        Return Game.GetFormFromFile(0x23F662, "Fallout4.esm")\n    ElseIf (name == "unique")\n        Return Game.GetFormFromFile(0xD3CB9, "Fallout4.esm")\n    ElseIf (name == "shipment")\n        Return Game.GetFormFromFile(0x1EC132, "Fallout4.esm")\n    EndIf\n    Return none\nEndFunction\n`);
 for (const [name, names] of [["Bool", SMOKE_BOOL_SETTINGS], ["Float", SMOKE_FLOAT_SETTINGS], ["Int", SMOKE_INT_SETTINGS]] as const) {
  chunks.push(dispatch(`${name}Name`, "string", names, '""'));
  chunks.push(`int Function ${name}Count() global\n    Return ${names.length}\nEndFunction\n`);
 }
 return chunks.join("\n");
}

export async function buildSmoke(config: Config): Promise<void> {
	const root = path.join(config.buildDirRoot, "smoke"), mod = path.join(root, "mod"), binary = path.join(root, "binary"), overlay = path.join(root, "overlay", "f4se");
	const archive = path.join(config.packagingRoot, "dist", "LootMan-Smoke.7z");
	// Only these smoke-owned outputs are replaced; product artifacts/caches are untouched.
	fs.ensureDirSync(root); fs.ensureDirSync(path.join(root, "generated", "LTMN2")); fs.writeFileSync(path.join(root, "generated", "LTMN2", "SmokeData.psc"), smokeDataSource()); fs.removeSync(mod); fs.removeSync(binary); fs.ensureDirSync(mod); fs.ensureDirSync(binary);
	const masterPath = path.join(config.fallout4Dir, "Data", "Fallout4.esm");
	const fixture = buildSmokeFixture(fs.readFileSync(masterPath));
	writeVerifiedPlugin(path.join(mod, SMOKE_PLUGIN), fixture, verifySmokeFixture);
	await prepareF4SEOverlay(path.join(config.papyrusSourceDir, "F4SE"), overlay);
	const win = (p: string): string => config.isWsl ? toWindowsPath(p, { isWsl: true }) : p;
	const project = path.join(root, "smoke.ppj");
	fs.writeFileSync(project, smokeProject(win(config.papyrusFlagsPath), win(binary), smokeImportDirs(config, overlay).map(win)));
	console.log("Compiling all smoke-only classes (entry, runner, producer, generated catalog) (Debug.TraceUser retained)...");
	const compiled = config.isWsl
		? await runWindowsExe(win(config.papyrusCompilerPath), [win(project)], { windowsCwd: win(root), windowsShell: "powershell", stdio: "pipe" })
		: await execa(config.papyrusCompilerPath, [project], { cwd: root, reject: false });
	if (compiled.stdout) console.log(compiled.stdout);
	if (compiled.stderr) console.error(compiled.stderr);
	if (compiled.exitCode !== 0 || /\b[1-9][0-9]* failed\b/i.test(compiled.stdout)) throw new Error(`Smoke Papyrus compiler failed (exit ${compiled.exitCode ?? "unknown"})`);
	const pex = (await glob("**/*.pex", { cwd: binary })).sort();
	if (pex.length !== 4 || pex.map(p => p.replaceAll("\\", "/").toLowerCase()).join("|") !== "ltmn2/smoke.pex|ltmn2/smokedata.pex|ltmn2/smokeproducer.pex|ltmn2/smokerunner.pex") throw new Error(`Expected exactly the four smoke PEX scripts, found ${pex.join(", ")}`);
	for (const file of pex) fs.copySync(path.join(binary, file), path.join(mod, "Scripts", file));
	fs.copySync(path.join(config.resourcesRoot, "smoke"), mod);
	fs.copyFileSync(path.join(config.projectRoot, "docs", "workflows", "smoke-tests.md"), path.join(mod, "README.md"));
	const sha256 = (b: Buffer): string => createHash("sha256").update(b).digest("hex");
	fs.writeJsonSync(path.join(mod, "smoke-manifest.json"), { schema: 2, catalog: SMOKE_CATALOG_VERSION, suites: Object.fromEntries(SMOKE_SUITE_NAMES.map(suite => [suite, SMOKE_SCENARIOS.filter(test => test.suite === suite).map(test => test.id)])), plugin: SMOKE_PLUGIN, ids: SMOKE_IDS, masterSha256: sha256(fs.readFileSync(masterPath)), fixtureSha256: sha256(fixture), sources: Object.fromEntries(["Smoke", "SmokeRunner", "SmokeProducer"].map(name => [name, sha256(fs.readFileSync(path.join(config.projectRoot, "papyrus", "smoke", "LTMN2", `${name}.psc`)))])) }, { spaces: 2 });
	fs.ensureDirSync(path.dirname(archive)); fs.removeSync(archive);
	const archived = config.isWsl
		? await runWindowsExe(win(config.sevenzipPath), ["a", win(archive), `${win(mod)}\\*`], { windowsCwd: win(mod), windowsShell: "powershell", stdio: "pipe" })
		: await execa(config.sevenzipPath, ["a", archive, `${mod}/*`], { cwd: mod, reject: false });
	if (archived.stdout) console.log(archived.stdout);
	if (archived.stderr) console.error(archived.stderr);
	if (archived.exitCode !== 0) throw new Error(`Smoke archive failed (exit ${archived.exitCode ?? "unknown"})`);
	console.log(`Smoke build ready: ${mod}\nArchive: ${archive}\nGame acceptance has not been run by this build.`);
}

if (isCliEntry("build-smoke")) {
	try {
		if (process.argv.slice(2).some(arg => arg !== "--")) throw new Error("Usage: pnpm run package:smoke");
		await buildSmoke(createConfig());
	} catch (error) { console.error(error instanceof Error ? error.message : error); process.exitCode = 1; }
}
