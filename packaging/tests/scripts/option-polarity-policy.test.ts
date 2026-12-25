import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

function readWorkspaceFile(file: string): string {
	return fs.readFileSync(path.resolve(file), "utf8");
}

function extractPapyrusFunction(source: string, name: string): string {
	const match = new RegExp(`Function\\s+${name}\\([^\\n]*\\)([\\s\\S]*?)EndFunction`, "i").exec(source);
	expect(match, `missing Papyrus function ${name}`).not.toBeNull();
	return match![1]!;
}

function extractPapyrusEvent(source: string, name: string): string {
	const match = new RegExp(`Event\\s+${name}\\([^\\n]*\\)([\\s\\S]*?)EndEvent`, "i").exec(source);
	expect(match, `missing Papyrus event ${name}`).not.toBeNull();
	return match![1]!;
}

const FRAGMENT_DIR = "papyrus/Scripts/Source/User/LTMN2/Fragments/Terminals";

// The three renamed options plus the new workshop-mode pause switch.
const OPTION_LABELS = {
	EnableCarryWeightLimit: "$PAGE_GENERAL_SETTINGS_ENABLE_CARRY_WEIGHT_LIMIT",
	DisplayPickupMessage: "$PAGE_GENERAL_SETTINGS_DISPLAY_PICKUP_MESSAGE",
	EnableLootingInSettlement: "$PAGE_GENERAL_SETTINGS_ENABLE_LOOTING_IN_SETTLEMENT",
	PauseLootingInWorkshopMode: "$PAGE_GENERAL_SETTINGS_PAUSE_LOOTING_IN_WORKSHOP_MODE",
};

const OLD_PAPYRUS_NAMES = ["IgnoreOverweight", "LootingWithoutLogs", "NotLootingFromSettlement"];

// The native enum keys terminal-label-table-policy derives from the fragment ids.
const NEW_NATIVE_KEYS = ["enable_carry_weight_limit", "display_pickup_message", "enable_looting_in_settlement"];

const OLD_NATIVE_TOKENS = [
	"ignore_overweight",
	"looting_without_logs",
	"not_looting_from_settlement",
	'"IgnoreOverweight"',
	'"LootingWithoutLogs"',
	'"NotLootingFromSettlement"',
];

const PAUSE_GATE = 'If (!force && properties.PauseLootingInWorkshopMode && UI.IsMenuOpen("WorkshopMenu"))';

describe("option polarity policy", () => {
	const propertiesScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/Properties.psc");
	const patchScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/Patch.psc");
	const systemScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/System.psc");
	const mcmScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/MCM.psc");
	const configScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/Config.psc");
	const lootManScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/LootMan.psc");
	const utilsScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/Utils.psc");
	const generalFragment = readWorkspaceFile(`${FRAGMENT_DIR}/TERM_ConfigGeneral_FB8.psc`);

	const propertiesHeader = readWorkspaceFile("commonlibf4-plugin/src/properties.h");
	const propertiesSource = readWorkspaceFile("commonlibf4-plugin/src/properties.cpp");
	const nearbyLooting = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
	const inventoryTransfer = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_inventory_transfer.cpp");
	const validationSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_validation.cpp");
	const notificationsSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_notifications.cpp");
	const terminalLabels = readWorkspaceFile("commonlibf4-plugin/src/terminal_labels.cpp");

	const mcmConfig = JSON.parse(
		readWorkspaceFile("packaging/resources/lootman/common/MCM/Config/LootMan/config.json"),
	) as {
		pages: Array<{
			content?: Array<{
				id?: string;
				text?: string;
				type?: string;
				help?: string;
				valueOptions?: Record<string, unknown>;
			}>;
		}>;
	};

	it("declares the four positively named options and keeps the legacy declarations", () => {
		for (const name of Object.keys(OPTION_LABELS)) {
			expect(propertiesScript, `missing declaration for ${name}`).toContain(
				`bool property ${name} = false auto hidden`,
			);
		}

		// The legacy booleans stay declared (and stay true-by-default) so a migrated
		// save can be read back after a downgrade.
		for (const legacy of OLD_PAPYRUS_NAMES) {
			expect(propertiesScript, `missing legacy declaration for ${legacy}`).toContain(
				`bool property ${legacy} = true auto hidden`,
			);
		}
	});

	it("migrates stored values into the new properties behind a 3.3.0 version gate", () => {
		const patch = extractPapyrusFunction(systemScript, "Patch");
		expect(patch).toMatch(/If \(CurrentModVersion < 30300\)\s*\r?\n\s*LTMN2:Patch\.v3_3_0\(\)/);

		// Cumulative order: the new gate runs after the historical 3.1.0 gate.
		const gate3100 = patch.indexOf("If (CurrentModVersion < 30100)");
		const gate3300 = patch.indexOf("If (CurrentModVersion < 30300)");
		expect(gate3100, "missing the historical < 30100 gate").toBeGreaterThanOrEqual(0);
		expect(gate3300).toBeGreaterThan(gate3100);

		const migration = extractPapyrusFunction(patchScript, "v3_3_0");
		expect(migration).toContain("properties.EnableCarryWeightLimit = !properties.IgnoreOverweight");
		expect(migration).toContain("properties.DisplayPickupMessage = !properties.LootingWithoutLogs");
		expect(migration).toContain("properties.EnableLootingInSettlement = !properties.NotLootingFromSettlement");

		// The legacy values are read, never reset, so the step is idempotent and a
		// downgrade still sees the player's pre-3.3.0 choice.
		expect(migration).not.toContain("properties.IgnoreOverweight =");
		expect(migration).not.toContain("properties.LootingWithoutLogs =");
		expect(migration).not.toContain("properties.NotLootingFromSettlement =");
	});

	it("pauses only the unforced looting pass while the workshop menu is open", () => {
		const looting = extractPapyrusFunction(systemScript, "Looting");

		const gateIndex = looting.indexOf(PAUSE_GATE);
		expect(gateIndex, "missing the workshop-mode pause gate").toBeGreaterThanOrEqual(0);

		const blockEnd = looting.indexOf("EndIf", gateIndex);
		expect(blockEnd, "pause gate has no EndIf").toBeGreaterThan(gateIndex);
		expect(looting.slice(gateIndex, blockEnd)).toContain("Return");

		const enableIndex = looting.indexOf("If (!force && !properties.EnableLootMan)");
		const nativeIndex = looting.indexOf("LTMN2:LootMan.LootNearbyEnabledReferences");
		expect(enableIndex, "missing the EnableLootMan gate").toBeGreaterThanOrEqual(0);
		expect(nativeIndex, "missing the native loot pass call").toBeGreaterThanOrEqual(0);
		expect(gateIndex, "pause gate must follow the EnableLootMan gate").toBeGreaterThan(enableIndex);
		expect(gateIndex, "pause gate must precede the native loot pass").toBeLessThan(nativeIndex);
		const overweightIndex = looting.indexOf(
			"If (!force && properties.IsOverweight && properties.EnableCarryWeightLimit && !properties.LootIsDeliverToPlayer)",
		);
		expect(overweightIndex, "missing the overweight gate").toBeGreaterThanOrEqual(0);
		expect(gateIndex, "pause gate must sit directly after the EnableLootMan gate, before the overweight gate").toBeLessThan(overweightIndex);

		// The timer pass stays unforced; the hotkey path (Looting(true)) skips the gate.
		const timer = extractPapyrusEvent(systemScript, "OnTimer");
		expect(timer).toContain("Looting()");
		expect(timer).not.toContain("Looting(true)");
	});

	it("reads the positively named options at every Papyrus gate", () => {
		const looting = extractPapyrusFunction(systemScript, "Looting");
		expect(looting).toContain(
			"If (!force && properties.IsOverweight && properties.EnableCarryWeightLimit && !properties.LootIsDeliverToPlayer)",
		);
		expect(looting).toContain("If (properties.IsInSettlement && !properties.EnableLootingInSettlement)");

		const update = extractPapyrusFunction(systemScript, "Update");
		expect(update).toContain("If (properties.EnableCarryWeightLimit && !properties.LootIsDeliverToPlayer)");
		// The clearing branch must survive the flip or IsOverweight can stick true.
		expect(update).toContain("ElseIf (properties.IsOverweight)");

		const locationChange = extractPapyrusEvent(systemScript, "Actor\\.OnLocationChange");
		expect(locationChange).toContain("If (!properties.EnableLootingInSettlement)");

		const deliver = extractPapyrusFunction(systemScript, "DeliverLootManInventory");
		expect(deliver).toContain("!properties.DisplayPickupMessage");
	});

	it("leaves no old Papyrus option name outside Properties.psc and Patch.psc", () => {
		const surfaces: Array<[string, string]> = [
			["System.psc", systemScript],
			["MCM.psc", mcmScript],
			["Config.psc", configScript],
			["LootMan.psc", lootManScript],
			["Utils.psc", utilsScript],
			["TERM_ConfigGeneral_FB8.psc", generalFragment],
			["TERM_ConfigObjectFilter_FB9.psc", readWorkspaceFile(`${FRAGMENT_DIR}/TERM_ConfigObjectFilter_FB9.psc`)],
			["TERM_ConfigLogLevel_FBA.psc", readWorkspaceFile(`${FRAGMENT_DIR}/TERM_ConfigLogLevel_FBA.psc`)],
			["TERM_ConfigUtility_FBB.psc", readWorkspaceFile(`${FRAGMENT_DIR}/TERM_ConfigUtility_FBB.psc`)],
		];

		for (const [name, source] of surfaces) {
			const code = source.replace(/;[^\n]*/g, "");
			for (const old of OLD_PAPYRUS_NAMES) {
				expect(code, `${name} still references ${old}`).not.toContain(old);
			}
		}
	});

	it("flips the native readers onto the positively named keys", () => {
		for (const key of NEW_NATIVE_KEYS) {
			expect(propertiesHeader, `properties.h is missing ${key}`).toContain(key);
		}

		expect(propertiesSource).toContain('propertyName = "EnableCarryWeightLimit";');
		expect(propertiesSource).toContain("updates[enable_carry_weight_limit] = GetBoolProperty(propertyName);");
		expect(propertiesSource).toContain('propertyName = "DisplayPickupMessage";');
		expect(propertiesSource).toContain("updates[display_pickup_message] = GetBoolProperty(propertyName);");
		expect(propertiesSource).toContain('propertyName = "EnableLootingInSettlement";');
		expect(propertiesSource).toContain("updates[enable_looting_in_settlement] = GetBoolProperty(propertyName);");

		// Unresolved-cache defaults keep today's behavior: loot proceeds, no capacity
		// tracking, pickup messages stay silent.
		expect(nearbyLooting).toContain(
			"s.notLootingFromSettlement = !properties::GetBool(properties::enable_looting_in_settlement, true);",
		);
		const trackCapacity = "const bool trackCapacity = properties::GetBool(properties::enable_carry_weight_limit, false);";
		expect(nearbyLooting.split(trackCapacity).length - 1, "nearby looting should read trackCapacity twice").toBe(2);
		expect(inventoryTransfer).toContain(trackCapacity);
		expect(validationSource).toContain(": !properties::GetBool(properties::enable_looting_in_settlement, true);");
		expect(notificationsSource).toContain("if (!properties::GetBool(properties::display_pickup_message, false) || !injection_data::HasNotifyFilters())");

		expect(terminalLabels).toContain(
			"{ LabelPage::kPrimary, 5, LabelKind::kBoolProperty, properties::enable_carry_weight_limit },",
		);
		expect(terminalLabels).toContain(
			"{ LabelPage::kPrimary, 7, LabelKind::kBoolProperty, properties::display_pickup_message },",
		);
		expect(terminalLabels).toContain(
			"{ LabelPage::kPrimary, 8, LabelKind::kBoolProperty, properties::enable_looting_in_settlement },",
		);
	});

	it("does not use legacy option names in native code", () => {
		const dir = path.resolve("commonlibf4-plugin/src");
		const files = fs.readdirSync(dir).filter((name) => name.endsWith(".h") || name.endsWith(".cpp"));
		for (const name of files) {
			const source = fs.readFileSync(path.join(dir, name), "utf8").replace(/\/\/[^\n]*|\/\*[\s\S]*?\*\//g, "");
			for (const token of OLD_NATIVE_TOKENS) {
				expect(source, `${name} still references ${token}`).not.toContain(token);
			}
		}
	});

	it("binds the four options across the MCM config, the holotape facade, and the fragments", () => {
		const controls = mcmConfig.pages.flatMap((page) => page.content ?? []);
		for (const [name, key] of Object.entries(OPTION_LABELS)) {
			const control = controls.find((item) => item.id === name);
			expect(control, `MCM config has no switcher for ${name}`).toBeDefined();
			expect(control).toMatchObject({
				type: "switcher",
				text: key,
				help: `${key}_HELP`,
				valueOptions: {
					sourceType: "PropertyValueBool",
					sourceForm: "LootMan.esp|F9A",
					propertyName: name,
				},
			});
		}

		// The pause switch sits directly after the auto-link switch in the same page.
		const generalPage = mcmConfig.pages.find((page) =>
			(page.content ?? []).some((item) => item.id === "AutomaticallyLinkAndUnlinkToWorkshop"),
		);
		expect(generalPage, "no page declares the auto-link switcher").toBeDefined();
		const generalContent = generalPage!.content ?? [];
		const autoLinkIndex = generalContent.findIndex((item) => item.id === "AutomaticallyLinkAndUnlinkToWorkshop");
		const pauseIndex = generalContent.findIndex((item) => item.id === "PauseLootingInWorkshopMode");
		expect(pauseIndex).toBe(autoLinkIndex + 1);

		// Every bound property name must exist as a declared Papyrus property.
		const bound = controls
			.map((item) => item.valueOptions as Record<string, unknown> | undefined)
			.filter(
				(opts): opts is Record<string, unknown> =>
					!!opts && opts.sourceType === "PropertyValueBool" && opts.sourceForm === "LootMan.esp|F9A",
			)
			.map((opts) => String(opts.propertyName));
		for (const name of bound) {
			expect(propertiesScript, `config.json binds undeclared property ${name}`).toMatch(
				new RegExp(`property ${name}\\b`),
			);
		}

		expect(extractPapyrusFunction(generalFragment, "Fragment_Terminal_05")).toContain(
			'Toggle("EnableCarryWeightLimit")',
		);
		expect(extractPapyrusFunction(generalFragment, "Fragment_Terminal_07")).toContain(
			'Toggle("DisplayPickupMessage")',
		);
		expect(extractPapyrusFunction(generalFragment, "Fragment_Terminal_08")).toContain(
			'Toggle("EnableLootingInSettlement")',
		);

		// GetLabelKey tolerates only comment lines between the ElseIf and the Return.
		const getLabelKey = extractPapyrusFunction(configScript, "GetLabelKey");
		for (const [id, key] of Object.entries(OPTION_LABELS)) {
			if (id === "PauseLootingInWorkshopMode") continue;
			expect(getLabelKey, `GetLabelKey does not map ${id}`).toMatch(
				new RegExp(`\\(id == "${id}"\\)\\s*\\r?\\n(?:\\s*;[^\\n]*\\r?\\n)*\\s*Return "\\${key}"`),
			);
		}

		const readBool = extractPapyrusFunction(configScript, "ReadBool");
		const writeSettableBool = extractPapyrusFunction(configScript, "WriteSettableBool");
		for (const name of Object.keys(OPTION_LABELS)) {
			expect(readBool, `ReadBool has no ${name} branch`).toMatch(
				new RegExp(`\\(id == "${name}"\\)\\s*\\r?\\n\\s*Return properties\\.${name}`),
			);
			expect(writeSettableBool, `WriteSettableBool has no ${name} branch`).toMatch(
				new RegExp(`\\(id == "${name}"\\)\\s*\\r?\\n\\s*properties\\.${name} = value`),
			);
		}

		expect(mcmScript).toContain('ElseIf (id == "EnableLootingInSettlement")');
	});

	it("keeps the native plugin version in sync with package.json", () => {
		const pkg = JSON.parse(readWorkspaceFile("package.json")) as { version: string };
		const xmake = readWorkspaceFile("commonlibf4-plugin/xmake.lua");
		expect(xmake, "xmake.lua version must match package.json").toContain(`set_version("${pkg.version}")`);
	});
});
