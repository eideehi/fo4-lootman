import fs from "fs-extra";
import path from "node:path";
import { execa } from "execa";
import { type Config, createConfig, isCliEntry } from "./config.js";
import { assertNoForbiddenPapyrusDistributionSources } from "./distribution-source-guard.js";
import { runWhile } from "./progress.js";
import { runWindowsExe } from "./windows-exec.js";
import { toWindowsPath } from "./windows-path.js";


export interface MakeFomodOpts {
	execaFn?: typeof execa;
	runWindowsExeFn?: typeof runWindowsExe;
	toWindowsPathFn?: typeof toWindowsPath;
}

const staleLooseFomodFiles = ["ModuleConfig.xml", "info.xml"];

export function appendWindowsWildcard(dir: string): string {
	return dir.endsWith("\\") ? `${dir}*` : `${dir}\\*`;
}

export function removeStaleLooseFomodFiles(outDir: string): void {
	for (const file of staleLooseFomodFiles) {
		fs.removeSync(path.join(outDir, file));
	}
}

export async function makeFomod(config: Config, opts?: MakeFomodOpts): Promise<void> {
	assertNoForbiddenPapyrusDistributionSources(config);
	const outDir = path.join(config.packagingRoot, "dist");
	const outFile = path.join(outDir, `${config.archiveName}.7z`);
	fs.mkdirsSync(outDir);
	// Give 7-Zip a fresh path so it cannot update the previous archive in place.
	const stagingDir = fs.mkdtempSync(path.join(outDir, ".fomod-"));
	try {
		const staged = path.join(stagingDir, path.basename(outFile));
		await writeArchive(config, staged, opts);
		fs.renameSync(staged, outFile);
	} finally {
		fs.removeSync(stagingDir);
	}
	removeStaleLooseFomodFiles(outDir);
	console.log(`FOMOD archive created: ${outFile}`);
}

async function writeArchive(config: Config, outFile: string, opts?: MakeFomodOpts): Promise<void> {
	const execaImpl = opts?.execaFn ?? execa;
	const runWindowsExeFn = opts?.runWindowsExeFn ?? runWindowsExe;
	const toWindowsPathFn = opts?.toWindowsPathFn ?? toWindowsPath;

	console.log("Creating FOMOD archive...");
	const sevenzipPath = config.isWsl ? toWindowsPathFn(config.sevenzipPath, { isWsl: true }) : config.sevenzipPath;
	const windowsOutFile = config.isWsl ? toWindowsPathFn(outFile, { isWsl: true }) : outFile;
	const windowsBuildTempDir = config.isWsl ? toWindowsPathFn(config.buildTempDir, { isWsl: true }) : config.buildTempDir;
	const args = config.isWsl
		? ["a", windowsOutFile, appendWindowsWildcard(windowsBuildTempDir)]
		: ["a", outFile, `${config.buildTempDir}/*`];
	const result = await runWhile("Running 7-Zip for FOMOD archive", () => config.isWsl
		? runWindowsExeFn(sevenzipPath, args, {
				execaFn: execaImpl,
				windowsCwd: toWindowsPathFn(config.buildTempDir, { isWsl: true }),
				windowsShell: "powershell",
		  })
		: execaImpl(config.sevenzipPath, args, { reject: false }));
	if (result.stdout) console.log(result.stdout);
	if (result.stderr) console.error(result.stderr);
	if (result.exitCode !== 0) {
		throw new Error([
			"7-Zip failed to create FOMOD archive. Check output above.",
			`7-Zip: ${config.sevenzipPath}`,
			`Input: ${config.buildTempDir}`,
			`Output: ${outFile}`,
			`Working directory: ${config.buildTempDir}`,
			`Args: ${args.join(" ")}`,
			`Exit code: ${result.exitCode ?? (result.failed ? 1 : 0)}`,
		].join("\n"));
	}
}

if (isCliEntry("make-fomod")) {
	try {
		const config = createConfig();
		await makeFomod(config);
	} catch (e) {
		console.error(e instanceof Error ? e.message : e);
		process.exit(1);
	}
}
