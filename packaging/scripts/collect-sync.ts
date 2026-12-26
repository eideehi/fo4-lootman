import fs from "fs-extra";
import { globSync } from "glob";
import path from "node:path";
import { hashContent as computeContentHash } from "./content-hash.js";
import type { Config } from "./config.js";
import { createFileProgress } from "./progress.js";
import { ensureOwnedBuildRoot, resolveOwnedPath } from "./owned-path.js";

export interface CollectSyncEntry {
	relativePath: string;
	readContent: () => Buffer | string;
}

export interface CollectSyncResult {
	copied: number;
	removed: number;
	skipped: number;
	total: number;
}

interface CollectManifestFile {
	relativePath: string;
	contentHash: string;
}

interface CollectManifest {
	version: number;
	generatedAt: string;
	files: CollectManifestFile[];
}

function normalizeRelativePath(relativePath: string): string {
	return path.normalize(relativePath).replace(/\\/g, "/");
}

function readManifest(filePath: string): CollectManifest | null {
	if (!fs.existsSync(filePath)) {
		return null;
	}

	try {
		const parsed = fs.readJsonSync(filePath) as Partial<CollectManifest>;
		if (!Array.isArray(parsed.files)) {
			return null;
		}

		const files: CollectManifestFile[] = [];
		for (const file of parsed.files) {
			if (typeof file?.relativePath !== "string" || typeof file?.contentHash !== "string") {
				return null;
			}

			files.push({
				relativePath: normalizeRelativePath(file.relativePath),
				contentHash: file.contentHash,
			});
		}

		return {
			version: typeof parsed.version === "number" ? parsed.version : 1,
			generatedAt: typeof parsed.generatedAt === "string" ? parsed.generatedAt : "",
			files,
		};
	} catch {
		return null;
	}
}

function removeEmptyDirectories(startDir: string, stopDir: string): void {
	const root = path.resolve(stopDir);
	let current = path.resolve(startDir);

	while (current !== root && current.startsWith(`${root}${path.sep}`)) {
		if (!fs.existsSync(current) || !fs.statSync(current).isDirectory()) {
			current = path.dirname(current);
			continue;
		}

		if (fs.readdirSync(current).length > 0) {
			return;
		}

		fs.removeSync(current);
		current = path.dirname(current);
	}

	if (fs.existsSync(root) && fs.statSync(root).isDirectory() && fs.readdirSync(root).length === 0) {
		fs.removeSync(root);
	}
}

export function resolveCollectManifestPath(config: Config, manifestName: string): string {
	return path.join(config.buildDirRoot, "cache", "collect", `${manifestName}.json`);
}

export function syncCollectedFiles(
	config: Config,
	opts: {
		manifestName: string;
		destRoot: string;
		entries: CollectSyncEntry[];
		mirrorRoot?: boolean;
		progressLabel?: string;
	},
): CollectSyncResult {
	ensureOwnedBuildRoot(config.buildDirRoot);
	const manifestPath = resolveCollectManifestPath(config, opts.manifestName);
	const previousManifest = readManifest(manifestPath);
	const previous = new Map<string, string>();
	for (const item of previousManifest?.files ?? []) {
		previous.set(item.relativePath, item.contentHash);
	}

	const currentEntries = new Map<string, { content: Buffer; contentHash: string }>();
	for (const entry of opts.entries) {
		const relativePath = normalizeRelativePath(entry.relativePath);
		if (currentEntries.has(relativePath)) {
			throw new Error(`Duplicate collect output path: ${relativePath}`);
		}

		const input = entry.readContent();
		const content = typeof input === "string" ? Buffer.from(input) : input;
		currentEntries.set(relativePath, {
			content,
			contentHash: computeContentHash(content),
		});
	}

	let copied = 0;
	let removed = 0;
	let skipped = 0;

	const sortedEntries = [...currentEntries.entries()].sort(([left], [right]) => left.localeCompare(right));
	const stalePaths = new Set<string>(previous.keys());
	if (opts.mirrorRoot && fs.existsSync(opts.destRoot) && fs.statSync(opts.destRoot).isDirectory()) {
		for (const relativePath of globSync("**/*", { cwd: opts.destRoot, nodir: true })) {
			stalePaths.add(normalizeRelativePath(relativePath));
		}
	}

	const staleCandidates = [...stalePaths].filter((relativePath) => !currentEntries.has(relativePath)).sort();
	const destinationPaths = new Map<string, string>();
	for (const [relativePath] of sortedEntries) {
		const destPath = resolveOwnedPath(opts.destRoot, relativePath);
		if (fs.existsSync(destPath) && !fs.lstatSync(destPath).isFile()) {
			throw new Error(`Collect destination is not a file: ${relativePath}`);
		}
		destinationPaths.set(relativePath, destPath);
	}
	const staleDestinationPaths = new Map(staleCandidates.map((relativePath) => [relativePath, resolveOwnedPath(opts.destRoot, relativePath)]));
	const progress = createFileProgress(sortedEntries.length + staleCandidates.length, opts.progressLabel ?? "Syncing files");

	try {
		for (const [relativePath, entry] of sortedEntries) {
			const destPath = destinationPaths.get(relativePath)!;
			const previousHash = previous.get(relativePath);
			if (previousHash === entry.contentHash && fs.existsSync(destPath) && fs.readFileSync(destPath).equals(entry.content)) {
				skipped++;
				progress.advance();
				continue;
			}

			fs.outputFileSync(destPath, entry.content);
			copied++;
			progress.advance();
		}

		for (const relativePath of staleCandidates) {
			const destPath = staleDestinationPaths.get(relativePath)!;
			if (fs.existsSync(destPath)) {
				const expectedHash = previous.get(relativePath);
				if (!fs.lstatSync(destPath).isFile() || fs.lstatSync(destPath).isSymbolicLink() || expectedHash === undefined || computeContentHash(fs.readFileSync(destPath)) !== expectedHash) {
					console.warn(`Retaining modified or unsafe collected path: ${relativePath}`);
					progress.advance();
					continue;
				}
				fs.removeSync(destPath);
				removeEmptyDirectories(path.dirname(destPath), opts.destRoot);
				removed++;
			}
			progress.advance();
		}
	} finally {
		progress.finish();
	}

	removeEmptyDirectories(opts.destRoot, opts.destRoot);

	const manifest: CollectManifest = {
		version: 1,
		generatedAt: new Date().toISOString(),
		files: sortedEntries.map(([relativePath, entry]) => ({
			relativePath,
			contentHash: entry.contentHash,
		})),
	};

	fs.mkdirsSync(path.dirname(manifestPath));
	fs.writeJsonSync(manifestPath, manifest, { spaces: 2 });

	return {
		copied,
		removed,
		skipped,
		total: sortedEntries.length,
	};
}
