import fs from "fs-extra";
import path from "node:path";
import { execa } from "execa";
import { glob } from "glob";
import { buildPapyrusImportSearchDirs, prepareF4SEOverlay } from "./compile-papyrus.js";
import { checkDir, checkFile, createConfig, isCliEntry, requireEnv, type Config } from "./config.js";
import { runWindowsExe } from "./windows-exec.js";
import { toWindowsPath } from "./windows-path.js";

const questScript = "LTMN2:FreezeTest";
const questPex = "LTMN2/FreezeTest.pex";
const starterPlugin = "LootMan-Freeze.esp";
const movieName = "HolotapeSmoke.swf";

function xml(value: string): string {
	return value.replaceAll("&", "&amp;").replaceAll('"', "&quot;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");
}

async function compileQuest(config: Config, source: string, work: string, mod: string): Promise<void> {
	const win = (file: string): string => config.isWsl ? toWindowsPath(file, { isWsl: true }) : file;
	const overlay = path.join(work, "f4se");
	await prepareF4SEOverlay(checkDir(path.join(config.papyrusSourceDir, "F4SE")), overlay);
	const productSources = path.join(config.projectRoot, "papyrus", "Scripts", "Source", "User");
	const imports = [source, ...buildPapyrusImportSearchDirs(productSources, overlay, config.papyrusImportDirs)];
	const binary = path.join(work, "binary");
	fs.ensureDirSync(binary);
	const project = path.join(work, "holotape-smoke.ppj");
	fs.writeFileSync(project, [
		'<?xml version="1.0"?>',
		`<PapyrusProject xmlns="PapyrusProject.xsd" Flags="${xml(win(config.papyrusFlagsPath))}" Output="${xml(win(binary))}" Asm="Discard" Optimize="false" Release="false" Final="false">`,
		"<Imports>",
		...imports.map(dir => `<Import>${xml(win(dir))}</Import>`),
		"</Imports>",
		`<Scripts><Script>${questScript}</Script></Scripts>`,
		"</PapyrusProject>",
		"",
	].join("\n"));

	const result = config.isWsl
		? await runWindowsExe(win(config.papyrusCompilerPath), [win(project)], {
			windowsCwd: win(work),
			windowsShell: "powershell",
		})
		: await execa(config.papyrusCompilerPath, [project], { cwd: work, reject: false });
	if (result.stdout) console.log(result.stdout);
	if (result.stderr) console.error(result.stderr);
	if (result.exitCode !== 0 || /\b[1-9][0-9]* failed\b/i.test(result.stdout)) {
		throw new Error(`Holotape smoke Papyrus compiler failed (exit ${result.exitCode ?? "unknown"})`);
	}

	const files = await glob("**/*.pex", { cwd: binary, nodir: true });
	if (files.length !== 1 || files[0].replaceAll("\\", "/").toLowerCase() !== questPex.toLowerCase()) {
		throw new Error(`Expected only ${questPex}, found ${files.join(", ") || "no PEX files"}`);
	}
	fs.copySync(path.join(binary, files[0]), path.join(mod, "Scripts", questPex));
}

async function compileNavigator(source: string, compiler: string, player: string, mod: string): Promise<void> {
	const output = path.join(mod, "Interface", movieName);
	fs.ensureDirSync(path.dirname(output));
	await execa("java", [
		"-jar", compiler, "-load-config=", "-theme=", "-compiler.fonts.local-fonts-snapshot=",
		"-compiler.library-path=", "-compiler.source-path=", "-compiler.external-library-path=" + player,
		"-target-player=10.2", "-swf-version=11", "-static-link-runtime-shared-libraries=true",
		"-default-size=876,700", "-default-frame-rate=30", "-debug=false",
		"-output=" + output, path.basename(source),
	], { cwd: path.dirname(source), stdio: "inherit" });
	checkFile(output);
	// Scaleform resolves Loader paths relative to the menu's own SWF.
	fs.copySync(output, path.join(mod, "Programs", movieName));
}

async function buildHolotapeSmoke(config: Config): Promise<void> {
	const source = path.join(config.projectRoot, "papyrus", "holotape-smoke");
	checkFile(path.join(source, "LTMN2", "FreezeTest.psc"));
	const fixture = path.join(config.packagingRoot, "holotape", "smoke");
	const nav = checkFile(path.join(fixture, "HolotapeSmoke.as"));
	const starter = checkFile(path.join(fixture, starterPlugin));
	const compiler = checkFile(path.resolve(requireEnv("FLEX_HOME"), "lib/mxmlc.jar"));
	const player = checkFile(path.resolve(requireEnv("PLAYERGLOBAL_SWC")));
	const root = path.join(config.buildDirRoot, "holotape-smoke");
	fs.ensureDirSync(root);
	const work = fs.mkdtempSync(path.join(root, "work-"));
	const stagedMod = path.join(work, "mod");
	const mod = path.join(root, "mod");
	try {
		await compileQuest(config, source, work, stagedMod);
		await compileNavigator(nav, compiler, player, stagedMod);
		fs.copyFileSync(starter, path.join(stagedMod, starterPlugin));
		fs.moveSync(stagedMod, mod, { overwrite: true });
	} finally {
		fs.removeSync(work);
	}
	console.log(`Holotape smoke payload ready: ${mod}`);
}

if (isCliEntry("build-holotape-smoke")) {
	try {
		if (process.argv.slice(2).some(arg => arg !== "--")) {
			throw new Error("Usage: pnpm run package:smoke:holotape");
		}
		await buildHolotapeSmoke(createConfig());
	} catch (error) {
		console.error(error instanceof Error ? error.message : error);
		process.exitCode = 1;
	}
}
