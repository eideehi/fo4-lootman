import fs from "fs-extra";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const projectRoot = path.resolve(__dirname, "..", "..", "..");

function readModuleConfig(): string {
	return fs.readFileSync(path.join(projectRoot, "packaging", "resources", "fomod", "ModuleConfig.xml"), "utf8");
}

function getFolderSources(moduleConfig: string): string[] {
	return [...moduleConfig.matchAll(/<folder\s+source="([^"]+)"/g)].map((match) => match[1]!);
}

function getPluginBlocks(moduleConfig: string): string[] {
	return [...moduleConfig.matchAll(/<plugin\b[\s\S]*?<\/plugin>/g)].map((match) => match[0]!);
}

function getGroupByFlag(moduleConfig: string, flag: string): string {
	const groups = moduleConfig.match(/<group\b[\s\S]*?<\/group>/g) ?? [];
	const group = groups.find((item) => item.includes(`<flag name="${flag}">selected</flag>`));
	expect(group, `missing installer group for ${flag}`).toBeDefined();
	return group!;
}

describe("FOMOD release policy", () => {
	const moduleConfig = readModuleConfig();

	it("includes a nonempty compatibility notice", () => {
		const notice = getGroupByFlag(moduleConfig, "compatibility_notice_read");
		expect(notice).toMatch(/<description>\s*[^\s<]/);
	});

	it("references only generated distributable folders", () => {
		expect(getFolderSources(moduleConfig)).toEqual([
			"files/resources/common",
			"files/dll/product",
			"files/ba2/product",
			"files/resources/en",
			"files/resources/ja",
			"files/papyrus/product/source",
		]);
		expect(moduleConfig).not.toContain("files/dll/product/1_10_163");
		expect(moduleConfig).not.toContain("files/dll/debug");
		expect(moduleConfig).not.toContain("files/ba2/debug");
		expect(moduleConfig).not.toContain("files/papyrus/debug/source");
		expect(moduleConfig).not.toContain("install_debug");
	});

	it("always installs the shared holotape and selects its language through the ESP", () => {
		const languageGroup = getGroupByFlag(moduleConfig, "language_en");

		const required = moduleConfig.match(/<requiredInstallFiles>([\s\S]*?)<\/requiredInstallFiles>/)?.[1];
		expect(required).toContain('<folder source="files/resources/common" destination="."/>');
		expect(languageGroup).toContain('type="SelectExactlyOne"');
		const languages = getPluginBlocks(languageGroup);
		expect(languages).toHaveLength(2);
		for (const code of ["en", "ja"]) {
			const plugin = languages.find((item) => item.includes(`<flag name="language_${code}">selected</flag>`));
			expect(plugin, `missing language option ${code}`).toBeDefined();
			expect(getFolderSources(plugin!)).toEqual([`files/resources/${code}`]);
			const description = plugin!.match(/<description>([\s\S]*?)<\/description>/)?.[1] ?? "";
			expect(description).toContain("LootMan.esp");
			expect(description).toContain(code === "ja" ? "設定用ホロテープ" : "configuration holotape");
			if (code === "ja") {
				expect(description).toMatch(/[^\x00-\x7F]/);
			}
		}
	});

	it("does not use conditional flag dependencies that MO2 logs as non-matches", () => {
		expect(moduleConfig).not.toContain("<conditionalFileInstalls>");
		expect(moduleConfig).not.toContain("<flagDependency");
	});

	it("uses SelectAny for single required plugins", () => {
		for (const flag of ["compatibility_notice_read", "mcm_translations_included", "runtime_1_11_240"]) {
			const group = getGroupByFlag(moduleConfig, flag);
			expect(getPluginBlocks(group)).toHaveLength(1);
			expect(group).toContain('type="SelectAny"');
			expect(group).toContain('<type name="Required"/>');
		}
	});

	it("keeps every installer plugin actionable for FOMOD parsers", () => {
		const plugins = getPluginBlocks(moduleConfig);

		expect(plugins.length).toBeGreaterThan(0);
		for (const plugin of plugins) {
			expect(plugin).toContain("<typeDescriptor>");
			expect(plugin.includes("<files>") || plugin.includes("<conditionFlags>")).toBe(true);
		}
	});

	it("targets the supported Fallout 4 runtime", () => {
		const runtime = getGroupByFlag(moduleConfig, "runtime_1_11_240");
		expect(runtime).toContain('<plugin name="1.11.240">');
		expect(runtime).toContain("version-1-11-240-0.bin");
		expect(moduleConfig).not.toContain('<plugin name="1.11.221">');
		expect(moduleConfig).not.toContain("runtime_1_11_221");
		expect(moduleConfig).not.toContain('<plugin name="1.10.163">');
		expect(moduleConfig).not.toContain("runtime_1_10_163");
	});
});
