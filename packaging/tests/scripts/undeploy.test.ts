import fs from "fs-extra";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { undeploy } from "../../scripts/undeploy.js";
import { createTestConfig } from "../helpers/config-fixture.js";
import { createTempDir, removeTempDir } from "../helpers/temp-dir.js";

const translationLanguageCodes = ["en", "fr", "it", "de", "es", "pl", "ptbr", "ru", "cn", "ja"];

describe("undeploy", () => {
	const dirs: string[] = [];

	afterEach(() => {
		for (const dir of dirs.splice(0)) {
			removeTempDir(dir);
		}
	});

	it("removes existing targets and matched papyrus pex files", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const dataDir = path.join(config.fallout4Dir, "Data");

		fs.mkdirsSync(path.join(dataDir, "LootMan"));
		fs.outputFileSync(path.join(dataDir, "F4SE", "Plugins", "lootman.dll"), "dll");
		fs.outputFileSync(path.join(dataDir, "F4SE", "Plugins", "lootman.ini"), "ini");
		fs.outputFileSync(path.join(dataDir, "Programs", "LootManConfig.swf"), "lootman program");
		fs.outputFileSync(path.join(dataDir, "Programs", "OtherMod.swf"), "other program");
		fs.outputFileSync(path.join(dataDir, "Scripts", "LTMN", "Nested", "A.pex"), "pex");
		for (const lang of translationLanguageCodes) {
			fs.outputFileSync(path.join(dataDir, "Interface", "Translations", `LootMan_${lang}.txt`), lang);
		}

		const result = undeploy(config);

		expect(result.removed).toContain("LootMan");
		expect(result.removed).toContain("F4SE/Plugins/lootman.dll");
		expect(result.removed).toContain("F4SE/Plugins/lootman.ini");
		expect(result.removed).toContain("Programs/LootManConfig.swf");
		expect(result.removed).toContain("Scripts/LTMN");
		expect(result.skipped).toContain("Scripts/LTMN/**/*.pex");
		for (const lang of translationLanguageCodes) {
			expect(result.removed).toContain(`Interface/Translations/LootMan_${lang}.txt`);
			expect(fs.existsSync(path.join(dataDir, "Interface", "Translations", `LootMan_${lang}.txt`))).toBe(false);
		}
		expect(fs.existsSync(path.join(dataDir, "LootMan"))).toBe(false);
		expect(fs.existsSync(path.join(dataDir, "F4SE", "Plugins", "lootman.dll"))).toBe(false);
		expect(fs.existsSync(path.join(dataDir, "F4SE", "Plugins", "lootman.ini"))).toBe(false);
		expect(fs.existsSync(path.join(dataDir, "Programs", "LootManConfig.swf"))).toBe(false);
		expect(fs.readFileSync(path.join(dataDir, "Programs", "OtherMod.swf"), "utf8")).toBe("other program");
		expect(fs.existsSync(path.join(dataDir, "Scripts", "LTMN", "Nested", "A.pex"))).toBe(false);
	});

	it("removes the shipped defaults but keeps holotape rules and custom injection files", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);
		const dir = path.join(config.fallout4Dir, "Data", "LootMan");
		const rules = path.join(dir, "Holotape", "rules.json");
		const patch = path.join(dir, "custom.json");
		const defaults = path.join(dir, "injection-data-default.json");
		fs.outputFileSync(rules, '{"version":1,"add":{},"remove":{}}');
		fs.outputFileSync(patch, '{"exclude":{}}');
		fs.outputFileSync(defaults, "{}");

		undeploy(config);

		expect(fs.existsSync(defaults)).toBe(false);
		expect(fs.readFileSync(rules, "utf8")).toBe('{"version":1,"add":{},"remove":{}}');
		expect(fs.readFileSync(patch, "utf8")).toBe('{"exclude":{}}');
	});

	it("marks non-existent targets and patterns as skipped", () => {
		const root = createTempDir();
		dirs.push(root);
		const config = createTestConfig(root);

		const result = undeploy(config);

		expect(result.removed).toEqual([]);
		expect(result.skipped).toContain("LootMan");
		expect(result.skipped).toContain("Scripts/LTMN/**/*.pex");
		expect(result.skipped).toContain("Scripts/LTMN2/**/*.pex");
	});
});
