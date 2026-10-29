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
import { buildSmokeFixture, verifySmokeFixture, SMOKE_IDS, SMOKE_PLUGIN } from "./smoke-fixture.js";

export function smokeImportDirs(config: Config, overlay: string): string[] {
	return [path.join(config.projectRoot, "papyrus", "smoke"), path.join(config.projectRoot, "papyrus", "Scripts", "Source", "User"), overlay, path.join(config.papyrusSourceDir, "User"), path.join(config.papyrusSourceDir, "Base")];
}
function xml(value: string): string { return value.replaceAll("&", "&amp;").replaceAll('"', "&quot;").replaceAll("<", "&lt;").replaceAll(">", "&gt;"); }
export function smokeProject(flags: string, output: string, imports: string[]): string {
	return `<?xml version="1.0"?>\n<PapyrusProject xmlns="PapyrusProject.xsd" Flags="${xml(flags)}" Output="${xml(output)}" Asm="Discard" Optimize="false" Release="false" Final="false">\n<Imports>\n${imports.map(dir => `<Import>${xml(dir)}</Import>`).join("\n")}\n</Imports>\n<Scripts><Script>LTMN2:Smoke</Script><Script>LTMN2:SmokeRunner</Script></Scripts>\n</PapyrusProject>\n`;
}

export async function buildSmoke(config: Config): Promise<void> {
	const root = path.join(config.buildDirRoot, "smoke"), mod = path.join(root, "mod"), binary = path.join(root, "binary"), overlay = path.join(root, "overlay", "f4se");
	const archive = path.join(config.packagingRoot, "dist", "LootMan-Smoke.7z");
	// Only these smoke-owned outputs are replaced; product artifacts/caches are untouched.
	fs.ensureDirSync(root); fs.removeSync(mod); fs.removeSync(binary); fs.ensureDirSync(mod); fs.ensureDirSync(binary);
	const masterPath = path.join(config.fallout4Dir, "Data", "Fallout4.esm");
	const fixture = buildSmokeFixture(fs.readFileSync(masterPath));
	writeVerifiedPlugin(path.join(mod, SMOKE_PLUGIN), fixture, verifySmokeFixture);
	await prepareF4SEOverlay(path.join(config.papyrusSourceDir, "F4SE"), overlay);
	const win = (p: string): string => config.isWsl ? toWindowsPath(p, { isWsl: true }) : p;
	const project = path.join(root, "smoke.ppj");
	fs.writeFileSync(project, smokeProject(win(config.papyrusFlagsPath), win(binary), smokeImportDirs(config, overlay).map(win)));
	console.log("Compiling only LTMN2:Smoke and LTMN2:SmokeRunner (Debug.TraceUser retained)...");
	const compiled = config.isWsl
		? await runWindowsExe(win(config.papyrusCompilerPath), [win(project)], { windowsCwd: win(root), windowsShell: "powershell", stdio: "pipe" })
		: await execa(config.papyrusCompilerPath, [project], { cwd: root, reject: false });
	if (compiled.stdout) console.log(compiled.stdout);
	if (compiled.stderr) console.error(compiled.stderr);
	if (compiled.exitCode !== 0 || /\b[1-9][0-9]* failed\b/i.test(compiled.stdout)) throw new Error(`Smoke Papyrus compiler failed (exit ${compiled.exitCode ?? "unknown"})`);
	const pex = (await glob("**/*.pex", { cwd: binary })).sort();
	if (pex.length !== 2 || pex.map(p => p.replaceAll("\\", "/").toLowerCase()).join("|") !== "ltmn2/smoke.pex|ltmn2/smokerunner.pex") throw new Error(`Expected exactly the two smoke PEX scripts, found ${pex.join(", ")}`);
	for (const file of pex) fs.copySync(path.join(binary, file), path.join(mod, "Scripts", file));
	fs.copyFileSync(path.join(config.projectRoot, "docs", "workflows", "smoke-tests.md"), path.join(mod, "README.md"));
	const sha256 = (b: Buffer): string => createHash("sha256").update(b).digest("hex");
	fs.writeJsonSync(path.join(mod, "smoke-manifest.json"), { schema: 1, plugin: SMOKE_PLUGIN, ids: SMOKE_IDS, masterSha256: sha256(fs.readFileSync(masterPath)), fixtureSha256: sha256(fixture), sources: Object.fromEntries(["Smoke", "SmokeRunner"].map(name => [name, sha256(fs.readFileSync(path.join(config.projectRoot, "papyrus", "smoke", "LTMN2", `${name}.psc`)))])) }, { spaces: 2 });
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
