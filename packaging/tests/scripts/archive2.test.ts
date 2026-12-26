import fs from "fs-extra";
import path from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { createArchives, parseArgs } from "../../scripts/archive2.js";
import { createTestConfig } from "../helpers/config-fixture.js";
import { createTempDir, removeTempDir } from "../helpers/temp-dir.js";

describe("archive2", () => {
	const dirs: string[] = [];

	afterEach(() => {
		vi.restoreAllMocks();
		for (const dir of dirs.splice(0)) {
			removeTempDir(dir);
		}
	});

	it("parseArgs defaults to product mode", () => {
		expect(parseArgs([])).toEqual({ mode: "product" });
	});

	it("parseArgs accepts product and debug modes", () => {
		expect(parseArgs(["--mode=debug"])).toEqual({ mode: "debug" });
		expect(() => parseArgs(["--mode=invalid"])).toThrow('Invalid mode: invalid. Must be "product" or "debug".');
	});

	it("creates BA2 using provided execa implementation", async () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const filesRoot = path.join(config.buildTempDir, "files");
		const papyrusBinary = path.join(filesRoot, "papyrus", "product", "binary");
		const meshesRoot = path.join(filesRoot, "resources", "common", "Meshes");
		const execaFn = vi.fn().mockImplementation(async (_exe: string, args: string[]) => {
			fs.writeFileSync(args[2].slice(3), "archive");
			return { stdout: "ok", stderr: "", exitCode: 0 };
		});

		fs.outputFileSync(path.join(papyrusBinary, "Script.pex"), "pex");
		fs.outputFileSync(path.join(meshesRoot, "mesh.nif"), "mesh");

		await createArchives(config, { mode: "product", execaFn });

		const tmpBa2Dir = path.join(filesRoot, "ba2", "tmp");
		const ba2Path = path.join(filesRoot, "ba2", "product", "LootMan - Main.ba2");
		expect(fs.existsSync(tmpBa2Dir)).toBe(false);
		expect(fs.readFileSync(ba2Path, "utf8")).toBe("archive");
		expect(execaFn).toHaveBeenCalledWith(
			config.archive2Path,
			[
				tmpBa2Dir,
				`-r=${tmpBa2Dir}`,
				expect.stringContaining(`-c=${config.buildDirRoot}/.ba2-`),
			],
			{ reject: false },
		);
	});

	it("throws when archive2 command fails", async () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const filesRoot = path.join(config.buildTempDir, "files");
		const papyrusBinary = path.join(filesRoot, "papyrus", "product", "binary");
		const meshesRoot = path.join(filesRoot, "resources", "common", "Meshes");
		const ba2Path = path.join(filesRoot, "ba2", "product", "LootMan - Main.ba2");
		fs.outputFileSync(ba2Path, "old");
		const execaFn = vi.fn().mockImplementation(async (_exe: string, args: string[]) => {
			fs.writeFileSync(args[2].slice(3), "partial");
			return { stdout: "bad", stderr: "err", exitCode: 1 };
		});

		fs.outputFileSync(path.join(papyrusBinary, "Script.pex"), "pex");
		fs.outputFileSync(path.join(meshesRoot, "mesh.nif"), "mesh");

		await expect(createArchives(config, { mode: "product", execaFn })).rejects.toThrow(
			"Archive2 failed to create product BA2. Check output above.",
		);
		expect(fs.readFileSync(ba2Path, "utf8")).toBe("old");
		expect(fs.existsSync(path.join(filesRoot, "ba2", "tmp"))).toBe(false);
		expect(fs.readdirSync(config.buildDirRoot).filter(name => name.startsWith(".ba2-"))).toEqual([]);
	});

	it("converts archive paths for WSL execution", async () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root, { isWsl: true });
		const filesRoot = path.join(config.buildTempDir, "files");
		const papyrusBinary = path.join(filesRoot, "papyrus", "product", "binary");
		const meshesRoot = path.join(filesRoot, "resources", "common", "Meshes");
		const tmpBa2Dir = path.join(filesRoot, "ba2", "tmp");
		const ba2Path = path.join(filesRoot, "ba2", "product", "LootMan - Main.ba2");
		const runWindowsExeFn = vi.fn().mockImplementation(async (_exe: string, args: string[]) => {
			fs.writeFileSync(args[2].slice("-c=WIN:".length), "archive");
			return { stdout: "ok", stderr: "", exitCode: 0 };
		});
		const toWindowsPathFn = vi.fn((value: string) => `WIN:${value}`);

		fs.outputFileSync(path.join(papyrusBinary, "Script.pex"), "pex");
		fs.outputFileSync(path.join(meshesRoot, "mesh.nif"), "mesh");

		await createArchives(config, { mode: "product", runWindowsExeFn, toWindowsPathFn });

		expect(fs.readFileSync(ba2Path, "utf8")).toBe("archive");
		expect(runWindowsExeFn).toHaveBeenCalledWith(
			`WIN:${config.archive2Path}`,
			[
				`WIN:${tmpBa2Dir}`,
				`-r=WIN:${tmpBa2Dir}`,
				expect.stringContaining(`-c=WIN:${config.buildDirRoot}/.ba2-`),
			],
			expect.objectContaining({
				execaFn: expect.any(Function),
				windowsCwd: `WIN:${tmpBa2Dir}`,
				windowsShell: "powershell",
			}),
		);
	});
});
