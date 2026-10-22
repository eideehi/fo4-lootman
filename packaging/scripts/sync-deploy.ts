import fs from "fs-extra";
import path from "node:path";
import { globSync } from "glob";
import type { BuildMode } from "./build-mode.js";
import { hashFile } from "./content-hash.js";
import type { Config } from "./config.js";
import { createFileProgress } from "./progress.js";
import { ensureOwnedBuildRoot, resolveOwnedPath } from "./owned-path.js";

export type DeployMode = BuildMode;
export type DeployLang = "en" | "ja";
const deployLangs: DeployLang[] = ["en", "ja"];
const deployModes: DeployMode[] = ["product", "debug"];

export interface SyncDeployOpts {
	mode: DeployMode;
	lang: DeployLang;
	withPapyrus?: boolean;
	fullSync?: boolean;
}

export interface SyncDeployResult {
	copied: number;
	removed: number;
	skipped: number;
	total: number;
}

interface DeployEntry {
	src: string;
	destRelative: string;
	hash: string;
	localeOverride: boolean;
}

interface DeployManifestFile {
	destRelative: string;
	srcHash: string;
}

interface DeployManifest {
	version: number;
	mode: DeployMode;
	lang: DeployLang;
	generatedAt: string;
	files: DeployManifestFile[];
}

interface DeployTargetDirectory {
	type: "directory";
	src: string;
	destPrefix: string;
}

interface DeployTargetFile {
	type: "file";
	src: string;
	destRelative: string;
	required?: boolean;
}

type DeployTarget = DeployTargetDirectory | DeployTargetFile;

function normalizeRelativePath(relativePath: string): string {
	return path.normalize(relativePath).replace(/\\/g, "/");
}

function computeHash(filePath: string): string {
	return hashFile(filePath);
}

function readManifest(filePath: string): DeployManifest | null {
	if (!fs.existsSync(filePath)) {
		return null;
	}

	try {
		const parsed = fs.readJsonSync(filePath) as Partial<DeployManifest>;
		if (!Array.isArray(parsed.files)) {
			return null;
		}
		const files: DeployManifestFile[] = [];
		for (const file of parsed.files) {
			if (typeof file?.destRelative !== "string" || typeof file?.srcHash !== "string") {
				return null;
			}
			files.push({
				destRelative: normalizeRelativePath(file.destRelative),
				srcHash: file.srcHash,
			});
		}

		if (parsed.mode !== "product" && parsed.mode !== "debug") {
			return null;
		}
		if (parsed.lang !== "en" && parsed.lang !== "ja") {
			return null;
		}

		return {
			version: typeof parsed.version === "number" ? parsed.version : 1,
			mode: parsed.mode,
			lang: parsed.lang,
			generatedAt: typeof parsed.generatedAt === "string" ? parsed.generatedAt : "",
			files,
		};
	} catch {
		return null;
	}
}

function readPreviousEntries(config: Config): Map<string, Set<string>> {
	const previous = new Map<string, Set<string>>();

	// Switching locale or product/debug mode must retire managed artifacts from
	// the previous deployment. In particular, stale loose debug PEX files must
	// not override the product BA2 after a product deploy.
	for (const mode of deployModes) {
		for (const lang of deployLangs) {
			const manifest = readManifest(resolveDeployManifestPath(config, mode, lang));
			for (const item of manifest?.files ?? []) {
				const hashes = previous.get(item.destRelative);
				if (hashes === undefined) {
					previous.set(item.destRelative, new Set([item.srcHash]));
				} else {
					hashes.add(item.srcHash);
				}
			}
		}
	}

	return previous;
}

// A path carried forward from another manifest keeps one hash: the recorded
// hash matching the bytes actually deployed, else the last one recorded.
function selectCarriedHash(dataDir: string, destRelative: string, recordedHashes: Set<string>): string {
	// Carry-forward only reads and the old behavior carried such paths without
	// inspection, so an unsafe path falls back to the last hash instead of throwing.
	let destPath: string | undefined;
	try {
		destPath = resolveOwnedPath(dataDir, destRelative);
	} catch {
		destPath = undefined;
	}
	if (destPath !== undefined && fs.existsSync(destPath) && fs.lstatSync(destPath).isFile() && !fs.lstatSync(destPath).isSymbolicLink()) {
		const currentHash = computeHash(destPath);
		if (recordedHashes.has(currentHash)) {
			return currentHash;
		}
	}
	return [...recordedHashes].at(-1)!;
}

function isInPapyrusDeployScope(relativePath: string): boolean {
	return relativePath === "Scripts" || relativePath.startsWith("Scripts/") || relativePath === "LootMan - Main.ba2";
}

function isInCurrentDeployScope(relativePath: string, withPapyrus: boolean): boolean {
	return withPapyrus || !isInPapyrusDeployScope(relativePath);
}

function buildTargets(config: Config, mode: DeployMode, lang: DeployLang, withPapyrus: boolean): DeployTarget[] {
	const filesRoot = path.join(config.buildTempDir, "files");
	const targets: DeployTarget[] = [
		{
			type: "directory",
			src: path.join(filesRoot, "resources", "common"),
			destPrefix: "",
		},
		{
			type: "directory",
			src: path.join(filesRoot, "resources", lang),
			destPrefix: "",
		},
		{
			type: "file",
			src: path.join(filesRoot, "dll", mode, "lootman.dll"),
			destRelative: normalizeRelativePath(path.join("F4SE", "Plugins", "lootman.dll")),
			required: true,
		},
	];

	if (withPapyrus) {
		if (mode === "product") {
			targets.push({
				type: "file",
				src: path.join(filesRoot, "ba2", mode, "LootMan - Main.ba2"),
				destRelative: "LootMan - Main.ba2",
				required: true,
			});
		} else {
			targets.push({
				type: "directory",
				src: path.join(filesRoot, "papyrus", mode, "binary"),
				destPrefix: "Scripts",
			});
		}
	}

	return targets;
}

function collectEntries(targets: DeployTarget[], lang: DeployLang): {
	entries: DeployEntry[];
	skippedTargets: number;
	requiredMissing: string[];
} {
	const entries: DeployEntry[] = [];
	let skippedTargets = 0;
	const requiredMissing: string[] = [];

	for (const [targetIndex, target] of targets.entries()) {
		if (target.type === "file") {
			if (!fs.existsSync(target.src) || !fs.statSync(target.src).isFile()) {
				if (target.required) {
					requiredMissing.push(target.src);
				}
				skippedTargets++;
				continue;
			}

			entries.push({
				src: target.src,
				destRelative: target.destRelative,
				hash: computeHash(target.src),
				localeOverride: false,
			});
			continue;
		}

		if (!fs.existsSync(target.src) || !fs.statSync(target.src).isDirectory()) {
			skippedTargets++;
			continue;
		}

		const files = globSync("**/*", { cwd: target.src, nodir: true });
		if (files.length === 0) {
			continue;
		}

		for (const relativePath of files) {
			const srcPath = path.join(target.src, relativePath);
			const destRelative = normalizeRelativePath(path.join(target.destPrefix, relativePath));
			entries.push({
				src: srcPath,
				destRelative,
				hash: computeHash(srcPath),
				localeOverride: lang === "ja" && targetIndex === 1,
			});
		}
	}

	const authoritative = new Map<string, DeployEntry>();
	for (const entry of entries) {
		const existing = authoritative.get(entry.destRelative);
		if (existing === undefined || existing.hash === entry.hash) {
			authoritative.set(entry.destRelative, existing ?? entry);
			continue;
		}
		if (entry.localeOverride && !existing.localeOverride) {
			authoritative.set(entry.destRelative, entry);
			continue;
		}
		throw new Error(`Conflicting deploy output path: ${entry.destRelative}`);
	}

	return { entries: [...authoritative.values()], skippedTargets, requiredMissing };
}

export function resolveDeployManifestPath(config: Config, mode: DeployMode, lang: DeployLang): string {
	return path.join(config.buildDirRoot, "cache", "deploy", `deployed-${mode}-${lang}.json`);
}

export function syncDeploy(config: Config, opts: SyncDeployOpts): SyncDeployResult {
	ensureOwnedBuildRoot(config.buildDirRoot);
	const withPapyrus = opts.withPapyrus ?? false;
	const fullSync = opts.fullSync ?? false;
	const targets = buildTargets(config, opts.mode, opts.lang, withPapyrus);
	const { entries, skippedTargets, requiredMissing } = collectEntries(targets, opts.lang);

	if (entries.length === 0) {
		const filesRoot = path.join(config.buildTempDir, "files");
		throw new Error([
			`No deployable artifacts found under ${filesRoot}.`,
			"Run `pnpm run deploy -- --build` or `pnpm run build` first, then retry deploy.",
			"If you want to deploy Papyrus scripts, pass --with-papyrus.",
		].join(" "));
	}
	if (requiredMissing.length > 0) {
		throw new Error(`Required deploy artifact not found: ${requiredMissing[0]}`);
	}
	if (withPapyrus && opts.mode === "debug") {
		const papyrusEntries = entries.filter((entry) => entry.destRelative.startsWith("Scripts/"));
		if (papyrusEntries.length === 0) {
			const papyrusDir = path.join(config.buildTempDir, "files", "papyrus", opts.mode, "binary");
			throw new Error(`Papyrus artifacts not found under ${papyrusDir}.`);
		}
	}

	const manifestPath = resolveDeployManifestPath(config, opts.mode, opts.lang);
	const previous = readPreviousEntries(config);

	const current = new Map<string, string>();
	for (const entry of entries) {
		current.set(entry.destRelative, entry.hash);
	}

	const dataDir = path.join(config.fallout4Dir, "Data");
	let copied = 0;
	let removed = 0;
	let unchanged = 0;
	const staleEntries = [...previous.keys()].filter((relativePath) =>
		isInCurrentDeployScope(relativePath, withPapyrus) && !current.has(relativePath)
	);
	const destinationPaths = new Map(entries.map((entry) => [entry.destRelative, resolveOwnedPath(dataDir, entry.destRelative)]));
	const staleDestinationPaths = new Map(staleEntries.map((relativePath) => [relativePath, resolveOwnedPath(dataDir, relativePath)]));
	const progress = createFileProgress(entries.length + staleEntries.length, "Deploying files");

	try {
		for (const entry of entries) {
			const destPath = destinationPaths.get(entry.destRelative)!;
			if (!fullSync) {
				const previousHashes = previous.get(entry.destRelative);
				if (previousHashes?.has(entry.hash) === true && fs.existsSync(destPath) && fs.lstatSync(destPath).isFile() && computeHash(destPath) === entry.hash) {
					unchanged++;
					progress.advance();
					continue;
				}
			}

			fs.copySync(entry.src, destPath);
			copied++;
			progress.advance();
		}

		for (const relativePath of staleEntries) {
			const destPath = staleDestinationPaths.get(relativePath)!;
			if (fs.existsSync(destPath)) {
				const expectedHashes = previous.get(relativePath);
				if (!fs.lstatSync(destPath).isFile() || fs.lstatSync(destPath).isSymbolicLink() || expectedHashes === undefined || !expectedHashes.has(computeHash(destPath))) {
					console.warn(`Retaining modified or unsafe deployed path: ${relativePath}`);
					progress.advance();
					continue;
				}
				fs.removeSync(destPath);
				removed++;
			}
			progress.advance();
		}
	} finally {
		progress.finish();
	}

	const manifest: DeployManifest = {
		version: 1,
		mode: opts.mode,
		lang: opts.lang,
		generatedAt: new Date().toISOString(),
		files: [
			...entries.map((entry) => ({
				destRelative: entry.destRelative,
				srcHash: entry.hash,
			})),
			...[...previous.entries()]
				.filter(([relativePath]) => !isInCurrentDeployScope(relativePath, withPapyrus) && !current.has(relativePath))
				.map(([destRelative, srcHashes]) => ({
					destRelative,
					srcHash: selectCarriedHash(dataDir, destRelative, srcHashes),
				})),
		],
	};

	fs.mkdirsSync(path.dirname(manifestPath));
	fs.writeJsonSync(manifestPath, manifest, { spaces: 2 });

	return {
		copied,
		removed,
		skipped: unchanged + skippedTargets,
		total: entries.length,
	};
}
