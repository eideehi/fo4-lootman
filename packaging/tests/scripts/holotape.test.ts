import fs from "node:fs";
import path from "node:path";
import { inflateSync } from "node:zlib";
import { describe, expect, it } from "vitest";
import { movieSources, tapeNames } from "../../scripts/compile-holotape.js";
import { catalog, type Group, type Item, resources } from "../../scripts/holotape-catalog.js";

const config = fs.readFileSync("papyrus/Scripts/Source/User/LTMN2/Config.psc", "utf8");
const mcm = fs.readFileSync("papyrus/Scripts/Source/User/LTMN2/MCM.psc", "utf8");
const system = fs.readFileSync("papyrus/Scripts/Source/User/LTMN2/System.psc", "utf8");
const movie = fs.readFileSync("packaging/holotape/src/LootManConfig.as", "utf8");
const bindings = JSON.parse(fs.readFileSync(path.join(resources, "common/MCM/Config/LootMan/keybinds.json"), "utf8"));

function flatten(rows: Group["entries"]): Item[] {
	return rows.flatMap(row => {
		expect(row.label).toBeTruthy();
		expect(row.help).toBeTruthy();
		if ("entries" in row) {
			expect(row.entries.length).toBeGreaterThan(0);
			return flatten(row.entries);
		}
		return "id" in row ? [row] : [];
	});
}

describe("holotape configuration", () => {
	it("matches the Papyrus snapshot order and MCM bindings", () => {
		const { items } = catalog("en");
		const expectedNames = [...config.matchAll(/names\[(\d+)\] = "(\w+)"/g)].map(([, index, name], i) => {
			expect(Number(index)).toBe(i);
			return name;
		});
		expect(expectedNames).toHaveLength(64);
		expect(items.slice(0, 64).map(row => row.name)).toEqual(expectedNames);
		expect(items.filter(row => row.type === "hotkey").map(row => row.name))
			.toEqual(bindings.keybinds.map((binding: { id: string }) => binding.id));
		expect(items.slice(69).map(row => row.name)).toEqual(["MoveItems", "ScrapItems", "Install", "Uninstall"]);
	});

	it("keeps the movie and F4SE message sizes and binding slots aligned", () => {
		const { items } = catalog("en");
		const values = items.filter(item => item.type !== "button");
		expect(movie).toContain(`VALUE_COUNT:int = ${values.length}`);
		const snapshot = system.split("Function SendHolotapeSnapshot(")[1].split("EndFunction")[0];
		const titleSlot = 4 + values.length;
		expect(snapshot).toContain(`Var[] args = new Var[${titleSlot + 1}]`);
		expect(snapshot).toContain("args[4 + index + slot] = holotapeBindings[slot]");
		expect(snapshot).toContain('Form configTape = Game.GetFormFromFile(0x000FB6, "LootMan.esp")');
		expect(snapshot).toContain(`args[${titleSlot}] = configTape.GetName()`);
		expect(movie).toContain("HoloCatalog.select(");
		for (const method of ["ltUpdate", "ltAck", "ltUtilityResult", "ltSessionButton", "ltHistory", "ltJapanese"]) {
			expect(system).toContain(`"root1.${method}"`);
			expect(movie).toContain(`public function ${method}(`);
		}
		const dispatch = system.split("Function RunHolotapeHotkey(")[1].split("EndFunction")[0];
		for (const [slot, item] of items.filter(item => item.type === "hotkey").entries()) {
			expect(dispatch).toMatch(new RegExp("If \\(slot == " + slot + "\\)\\s+mcmQuest\\." + item.name + "Internal\\(true\\)"));
			const callback = mcm.split("Function " + item.name + "()")[1].split("EndFunction")[0];
			expect(callback.trim()).toBe(item.name + "Internal(false)");
			const handler = mcm.split("Function " + item.name + "Internal(bool fromHolotape)")[1].split("EndFunction")[0];
			expect(handler).toContain("If (!AcceptHotkey(" + slot + ", fromHolotape))");
		}
	});

	it("keeps recent loot read-only and maps the native item masks to the inventory categories", () => {
		const properties = fs.readFileSync("papyrus/Scripts/Source/User/LTMN2/Properties.psc", "utf8");
		const masks = [...properties.matchAll(/int property ITEM_TYPE_(\w+) = (\d+)/g)]
			.filter(([, name]) => name !== "ALL");
		expect(masks).toHaveLength(8);
		for (const lang of ["ja", "en"] as const) {
			const { groups } = catalog(lang);
			const history = groups[5].entries.find(row => row.type === "history");
			expect(history).not.toHaveProperty("id");
			const inventory = (groups[2].entries[1] as Group).entries as Item[];
			for (const [, name, mask] of masks) {
				const filter = inventory.find(item => item.name === "EnableInventoryLootingOf" + name);
				expect(history?.categories?.[1 + Math.log2(Number(mask))]).toBe(filter?.label);
			}
		}
		const read = system.split("Function HolotapeHistory(")[1].split("EndFunction")[0];
		expect(read).toContain("LTMN2:LootMan.GetRecentLootItems()");
		expect(read).toContain("LTMN2:LootMan.GetRecentSkippedItems()");
		expect(read).not.toMatch(/holotapeLastRequest|ApplyHolotapeRequest|WriteHolotapeSetting/);
		expect(movie).toContain("view != historyView");
	});

	it("maps skipped item reasons in both languages and keeps the two searches separate", () => {
		const reasons = {
			ja: ["すべて", "除外対象", "ロックピック不足", "施錠中", "クエスト用", "重量制限"],
			en: ["All", "Excluded", "Short on pins", "Locked", "Quest item", "Weight limit"],
		};
		for (const lang of ["ja", "en"] as const) {
			const histories = catalog(lang).groups[5].entries.filter(row => row.type === "history");
			expect(histories).toHaveLength(2);
			expect(histories[1]).toMatchObject({ skipped: true, categories: reasons[lang] });
			expect(histories[1]).not.toHaveProperty("id");
		}
		expect(movie).toContain('"LTMN_ConfigHistory", ltSession, ++historyView, int(history.skipped)');
		expect(movie).toContain('"LTMN_ConfigJapanese", ltSession, historyView, 0, "", int(history.skipped)');
		expect(system).toContain("StartJapaneseSearch(kana, skipped == 1)");
	});

	it("keeps Japanese conversion optional and scoped to the active search", () => {
		const native = fs.readFileSync("commonlibf4-plugin/src/papyrus_lootman.cpp", "utf8");
		const script = fs.readFileSync("papyrus/Scripts/Source/User/LTMN2/LootMan.psc", "utf8");
		const handler = system.split("Function HolotapeJapanese(")[1].split("EndFunction")[0];
		const current = system.split("Function JapaneseSearchCurrent(")[1].split("EndFunction")[0];
		for (const method of ["StartJapaneseSearch", "PollJapaneseSearch"]) {
			expect(native).toContain(`"LTMN2:LootMan"sv, "${method}"sv`);
			expect(script).toContain(`Function ${method}(`);
			expect(handler).toContain(`LTMN2:LootMan.${method}(`);
		}
		for (const field of ["ltJapaneseView", "ltJapaneseRequest"]) {
			expect(current).toContain(`"root1.${field}"`);
			expect(movie).toContain(`public function get ${field}()`);
		}
		expect(handler).toMatch(/Utility.GetCurrentRealTime\(\) < deadline[\s\S]*Utility.WaitMenuMode/);
		expect(handler).toMatch(/If \(JapaneseSearchCurrent\(.+\)\)\s+UI.Invoke\(menuName, "root1.ltJapanese"/);
		expect(handler).not.toMatch(/holotapeLastRequest|ApplyHolotapeRequest|WriteHolotapeSetting/);
		expect(system).toContain('UnregisterForExternalEvent("LTMN_ConfigJapanese")');
	});

	it("claims the session before yielding to a menu lookup or a movie request", () => {
		for (const name of ["HolotapeReady", "ApplyHolotapeRequest"]) {
			const body = system.split("Function " + name + "(")[1].split("EndFunction")[0];
			const firstLookup = body.search(/OpenHolotapeMenu\(|UI\./);
			expect(firstLookup).toBeGreaterThan(0);
			expect(body.slice(0, firstLookup)).toMatch(/holotapeBusy[^\n]*\)\s+Return\s+EndIf[\s\S]+holotapeBusy = true/);
		}
	});

	it("dispatches an acknowledged action once using the accepted utility selection", () => {
		const request = system.split("Function ApplyHolotapeRequest(")[1].split("EndFunction")[0];
		expect(request).toContain('UI.Get(menuName, "root1.ltSession")');
		expect(request).toMatch(/utilityFrom = mcmQuest\.MoveItemsFrom\s+utilityTo = mcmQuest\.MoveItemsTo\s+utilityType = mcmQuest\.MoveItemsType\s+accepted = utilityFrom != utilityTo/);
		expect(request).toMatch(/utilityFrom = mcmQuest\.ScrapItemsFrom\s+utilityType = mcmQuest\.ScrapItemsType/);
		expect(request).toContain('delivered = UI.Invoke(menuName, "root1.ltAck", ack) as bool');
		const dispatch = request.split("If (newRequest && index < 0 && holotapeLastAccepted)")[1];
		expect(dispatch).toMatch(/^\s+If \(!delivered\)[\s\S]+holotapeLastAccepted = false\s+ElseIf \(actionName == "MoveItems" \|\| actionName == "ScrapItems"\)/);
		expect(dispatch).toContain('int messageId = mcmQuest.RunHolotapeUtility(actionName == "ScrapItems", utilityFrom, utilityTo, utilityType)');
		expect(dispatch).toMatch(/SendHolotapeUtilityResult\(menuName, token, request, messageId\)\s+ElseIf \(actionName == "Install" \|\| actionName == "Uninstall"\)\s+holotapeActionPending = actionName/);
		const run = system.split("Function RunHolotapeAction(")[1].split("EndFunction")[0];
		expect(run).toContain('OpenHolotapeMenu() != ""');
		expect(run).toMatch(/holotapeActionPending = ""[\s\S]+mcmQuest\.Install\(\)[\s\S]+mcmQuest\.Uninstall\(\)/);
		expect(run).not.toMatch(/MoveItems|ScrapItems|RunHolotapeUtility/);
	});

	it("finishes both holotape utilities in menu mode and scopes the result to its request", () => {
		const utility = mcm.split("Function RunHolotapeUtility(")[1].split("EndFunction")[0];
		expect(utility).toMatch(/IsBusyUtility\)\s+Return 0\s+EndIf\s+SetUtilityBusy\(true\)\s+int messageId = DispatchUtility\(scrap, source, destination, itemType\)\s+SetUtilityBusy\(false\)\s+Return messageId/);
		const dispatch = mcm.split("Function DispatchUtility(")[1].split("EndFunction")[0];
		expect(dispatch).toMatch(/If \(scrap\)\s+Return ScrapItemsInternal\(source, itemType\)\s+EndIf\s+Return MoveItemsInternal\(source, destination, itemType\)/);
		expect(utility + dispatch).not.toMatch(/Utility\.Wait|StartTimer|FinishUtility|ShowMessage/);
		const result = system.split("Function SendHolotapeUtilityResult(")[1].split("EndFunction")[0];
		expect(result).toMatch(/holotapeSession != token \|\| holotapeMenu != menuName \|\| !UI\.IsMenuOpen\(menuName\)\)\s+Return/);
		expect(result).toMatch(/MESSAGE_UTILITY_PROCESS_COMPLETE\)\s+outcome = HOLOTAPE_UTILITY_COMPLETE/);
		expect(result).toMatch(/MESSAGE_WORKSHOP_NOT_FOUND\)\s+outcome = HOLOTAPE_UTILITY_NO_WORKSHOP/);
		expect(result).toMatch(/args\[0\] = token\s+args\[1\] = request\s+args\[2\] = outcome\s+UI\.Invoke\(menuName, "root1\.ltUtilityResult", args\)/);
	});

	it("keeps slider limits in sync with the Papyrus validator", () => {
		const { items } = catalog("en");
		const limits = new Map<string, number[]>();
		for (const [, condition, args] of config.matchAll(/If \((id == [^\n]+)\)\s+Return IsHolotapeStep\(value, ([\d., ]+)\)/g)) {
			for (const [, id] of condition.matchAll(/id == "(\w+)"/g)) limits.set(id, args.split(",").map(Number));
		}
		const fine = new Map([["LootingRange", 0.05], ["LootingTimeBudgetMs", 0.05], ["WorkerInvokeInterval", 0.01], ["CarryWeight", 10]]);
		for (const item of items.filter(row => row.type === "slider")) {
			expect(item.fineStep).toBe(fine.get(item.name) ?? 1);
			expect(limits.get(item.name), item.name).toEqual([item.min, item.max, item.fineStep]);
			expect(item.step).toBe(fine.has(item.name) ? item.fineStep! * 10 : 1);
		}
	});

	it("corrects late slider modifiers from either input path without shrinking a completed tap", () => {
		const raw = movie.split("function updateRawModifiers(")[1].split("function onKey(")[0];
		const physical = movie.split("function physicalButton(")[1].split("function ProcessUserEvent(")[0];
		const correct = movie.split("function correctFirstStep(")[1].split("function adjust(")[0];
		// Raw arrow keys carry modifier flags even if no modifier event arrived.
		expect(raw).toMatch(/rawModifierKeys\[vk\] = pressed;\s*}\s*(?:\/\/[^\n]+\s*)?correctFirstStep\(\);/);
		expect(physical).toContain("if (pressed) correctFirstStep();");
		expect(correct).toContain("getTimer() - firstStepAt > 110");
		expect(correct).toContain("if (fine && !usingPad() && directionHeld == 0) return;");
		expect(correct).toContain("if (fine) firstStepDirection = 0;");
		expect(movie).toContain("firstStepDirection = fineHeld() ? 0 : direction;");
	});

	it("ships all 69 reset defaults in both languages", () => {
		const disabledSwitches = new Set([
			"EnableCarryWeightLimit", "LootIsDeliverToPlayer", "DisplayPickupMessage",
			"EnableLootingInSettlement", "AutomaticallyLinkAndUnlinkToWorkshop", "PauseLootingInWorkshopMode",
			"UseLootingTimeBudget", "LootingLegendaryOnly", "AlwaysLootingExplosives", "AlwaysLootingClothing",
			"EnableMISCItemBobblehead",
		]);
		const numericDefaults: Record<string, number> = {
			LogLevel: 2, LootingRange: 6, CarryWeight: 1000, WorkerInvokeInterval: 1, LootingTimeBudgetMs: 4,
			MaxLootableObjectsPerPass: 32, MaxContainersPerPass: 4, MaxActorsPerPass: 4, MaxActivationRefsPerPass: 8,
			MoveItemsFrom: 0, MoveItemsTo: 1, MoveItemsType: 0, ScrapItemsFrom: 0, ScrapItemsType: 0,
		};

		for (const lang of ["en", "ja"] as const) {
			const rows = flatten(catalog(lang).groups);
			expect(rows.filter(row => row.type !== "button")).toHaveLength(69);
			for (const row of rows) {
				const label = `${lang} ${row.name}`;
				if (row.type === "button") {
					expect(row, label).not.toHaveProperty("defaultValue");
				} else if (row.type === "hotkey") {
					expect(row.defaultValue, label).toBe(0);
				} else if (row.type === "switcher") {
					expect(row.defaultValue, label).toBe(Number(!disabledSwitches.has(row.name)));
				} else {
					expect(row.defaultValue, label).toBe(numericDefaults[row.name]);
				}
			}
		}
	});

	it("offers every canonical item rule once in both languages and authorizes writes in the active movie", () => {
		const loader = fs.readFileSync("commonlibf4-plugin/src/injection_data.cpp", "utf8");
		const table = loader.split("const DataInfo info_list[] = {")[1].split("};")[0];
		const paths = [...table.matchAll(/\{"([^"]+)"/g)].map(([, name]) => name)
			.filter(name => name !== "/book-type/park-magazine");
		paths.push("/notify/category", "/notify/legendary-equipment");
		expect(paths).toHaveLength(22);
		for (const lang of ["en", "ja"] as const) {
			const filters = catalog(lang).groups[2].entries as Group[];
			const rules = filters.find(group => group.entries.some(row => row.type === "rulePath"))!;
			expect(rules.entries.map(row => row.path).sort()).toEqual(paths.sort());
		}
		expect(system).toContain('RegisterForExternalEvent("LTMN_ConfigRules", "HolotapeRules")');
		expect(system).toContain('UnregisterForExternalEvent("LTMN_ConfigRules")');
		const handler = system.split("Function HolotapeRules(")[1].split("EndFunction")[0];
		expect(handler).toMatch(/ltAuthorizeRule[\s\S]*Return[\s\S]*SetItemRule[\s\S]*GetItemRulePage/);
		expect(movie).toContain("index != rules.pending");
		expect(movie).toContain("request != rules.request");
	});

	for (const lang of ["en", "ja"] as const) {
		it(`exposes every ${lang} setting and action once, with separate world and inventory filters`, () => {
			const { groups, items } = catalog(lang);
			const rows = flatten(groups).sort((a, b) => a.id - b.id);
			expect(rows.map(r => r.name)).toEqual(items.map(r => r.name));
			expect(rows.map(r => r.id)).toEqual(items.map(r => r.id));
			const filters = groups[2].entries as Group[];
			const labels = filters.slice(0, 2).map(g => (g.entries as Item[]).find(r => r.name.endsWith("OfALCH"))?.label);
			expect(labels[0]).toBe(lang === "ja" ? "薬品・食料" : "Chems and food");
			expect(labels[1]).toBe(labels[0]);
			for (const row of rows.filter(r => r.type === "dropdown")) expect(row.options?.length).toBeGreaterThan(1);
		});

		it(`selects the ${lang} catalog from the installed Program NOTE name`, () => {
			const esp = fs.readFileSync(path.join(resources, lang, "LootMan.esp"));
			const name = esp.indexOf("LTMN_ConfigHolotape\0");
			const note = name - 30; // record header + EDID header
			expect(esp.toString("ascii", note, note + 4)).toBe("NOTE");
			expect(esp.readUInt32LE(note + 12)).toBe(0x01000FB6);
			const record = esp.subarray(note + 24, note + 24 + esp.readUInt32LE(note + 4));
			expect(record.includes("DNAM\x01\x00\x02PNAM\x12\x00LootManConfig.swf\0")).toBe(true);
			expect(record.includes("SNAM")).toBe(false);
			const full = record.indexOf("FULL");
			expect(full).toBeGreaterThan(0);
			const size = record.readUInt16LE(full + 4);
			expect(record.toString("utf8", full + 6, full + 6 + size)).toBe(tapeNames()[lang] + "\0");
			expect(fs.existsSync(path.join(resources, lang, "Programs/LootManConfig.swf"))).toBe(false);
		});
	}

	it("ships one current movie with both catalogs and their NOTE names", () => {
		const swf = fs.readFileSync(path.join(resources, "common/Programs/LootManConfig.swf"));
		expect(swf.toString("ascii", 0, 3)).toBe("CWS");
		expect(swf[3]).toBe(11);
		const body = inflateSync(swf.subarray(8));
		expect(body.length + 8).toBe(swf.readUInt32LE(4));
		expect(body.includes(movieSources().digest), "Rebuild with pnpm run package:holotape").toBe(true);
		const names = tapeNames();
		for (const lang of ["en", "ja"] as const) {
			expect(body.includes(names[lang])).toBe(true);
			expect(body.includes(catalog(lang).groups[0].label)).toBe(true);
		}
		for (const event of ["LTMN_ConfigReady", "LTMN_ConfigChange", "LTMN_ConfigAction", "LTMN_ConfigHistory", "LTMN_ConfigJapanese"]) expect(body.includes(event)).toBe(true);
	});
});
