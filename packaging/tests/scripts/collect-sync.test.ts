import fs from "fs-extra";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { resolveCollectManifestPath, syncCollectedFiles } from "../../scripts/collect-sync.js";
import { createTestConfig } from "../helpers/config-fixture.js";
import { createTempDir, removeTempDir } from "../helpers/temp-dir.js";

describe("collect-sync", () => {
	const dirs: string[] = [];

	afterEach(() => {
		for (const dir of dirs.splice(0)) {
			removeTempDir(dir);
		}
	});

	it("re-copies files when the destination is missing even if the manifest matches", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const destRoot = path.join(config.buildTempDir, "files", "custom");
		const entries = [
			{
				relativePath: "nested/file.txt",
				readContent: () => "payload",
			},
		];

		expect(syncCollectedFiles(config, { manifestName: "collect-sync-test", destRoot, entries })).toEqual({
			copied: 1,
			removed: 0,
			skipped: 0,
			total: 1,
		});

		fs.removeSync(path.join(destRoot, "nested", "file.txt"));

		expect(syncCollectedFiles(config, { manifestName: "collect-sync-test", destRoot, entries })).toEqual({
			copied: 1,
			removed: 0,
			skipped: 0,
			total: 1,
		});
	});

	it("repairs same-size output drift and skips intact files with a matching manifest", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const destRoot = path.join(config.buildTempDir, "files", "custom");
		const options = {
			manifestName: "collect-sync-test",
			destRoot,
			entries: [
				{ relativePath: "a.txt", readContent: () => "日本語" },
				{ relativePath: "b.bin", readContent: () => Buffer.from([0, 255]) },
			],
		};
		syncCollectedFiles(config, options);
		fs.writeFileSync(path.join(destRoot, "b.bin"), Buffer.from([255, 0]));
		expect(syncCollectedFiles(config, options)).toEqual({ copied: 1, removed: 0, skipped: 1, total: 2 });
		expect(fs.readFileSync(path.join(destRoot, "b.bin"))).toEqual(Buffer.from([0, 255]));
	});

	it("preserves a directory blocking a collected file before writing other outputs", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const destRoot = path.join(config.buildTempDir, "files", "custom");
		const nested = path.join(destRoot, "b", "notes.txt");
		fs.outputFileSync(nested, "keep");
		expect(() => syncCollectedFiles(config, {
			manifestName: "collect-sync-test", destRoot,
			entries: ["a", "b"].map(relativePath => ({ relativePath, readContent: () => "data" })),
		})).toThrow(/not a file/);
		expect(fs.readFileSync(nested, "utf8")).toBe("keep");
		expect(fs.existsSync(path.join(destRoot, "a"))).toBe(false);
	});

	it("ignores an invalid manifest and recopies files", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const destRoot = path.join(config.buildTempDir, "files", "custom");
		const manifestPath = resolveCollectManifestPath(config, "collect-sync-test");

		fs.outputFileSync(manifestPath, "{not-json");

		expect(syncCollectedFiles(config, {
			manifestName: "collect-sync-test",
			destRoot,
			entries: [
				{
					relativePath: "a.txt",
					readContent: () => "hello",
				},
			],
		})).toEqual({
			copied: 1,
			removed: 0,
			skipped: 0,
			total: 1,
		});

		expect(fs.readFileSync(path.join(destRoot, "a.txt"), "utf8")).toBe("hello");
	});

	it("removes stale files and prunes empty directories", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const destRoot = path.join(config.buildTempDir, "files", "custom");

		expect(syncCollectedFiles(config, {
			manifestName: "collect-sync-test",
			destRoot,
			entries: [
				{
					relativePath: "nested/file.txt",
					readContent: () => "hello",
				},
			],
		})).toEqual({
			copied: 1,
			removed: 0,
			skipped: 0,
			total: 1,
		});

		expect(syncCollectedFiles(config, {
			manifestName: "collect-sync-test",
			destRoot,
			entries: [],
		})).toEqual({
			copied: 0,
			removed: 1,
			skipped: 0,
			total: 0,
		});

		expect(fs.existsSync(destRoot)).toBe(false);
	});

	it("retains modified stale files", () => {
		const root = createTempDir(); dirs.push(root);
		const config = createTestConfig(root);
		const destRoot = path.join(config.buildTempDir, "files", "custom");
		syncCollectedFiles(config, { manifestName: "collect-sync-test", destRoot, entries: [{ relativePath: "file.txt", readContent: () => "owned" }] });
		fs.writeFileSync(path.join(destRoot, "file.txt"), "user-modified");

		const result = syncCollectedFiles(config, { manifestName: "collect-sync-test", destRoot, entries: [] });
		expect(result.removed).toBe(0);
		expect(fs.readFileSync(path.join(destRoot, "file.txt"), "utf8")).toBe("user-modified");
	});

	it("rejects traversal before writing any collected output", () => {
		const root = createTempDir(); dirs.push(root);
		const config = createTestConfig(root);
		const destRoot = path.join(config.buildTempDir, "files", "custom");
		expect(() => syncCollectedFiles(config, {
			manifestName: "collect-sync-test", destRoot,
			entries: [{ relativePath: "../escape.txt", readContent: () => "unsafe" }],
		})).toThrow(/Unsafe packaging path/);
		expect(fs.existsSync(path.join(config.buildTempDir, "files", "escape.txt"))).toBe(false);
	});
});
