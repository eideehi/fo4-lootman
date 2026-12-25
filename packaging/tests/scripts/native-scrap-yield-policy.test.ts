import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

function readWorkspaceFile(file: string): string {
	return fs.readFileSync(path.resolve(file), "utf8");
}

// The checks below compare whole statements, not tokens, so an extra or reordered
// multiplication changes the compared text and fails. Comments are stripped and
// whitespace is dropped except between two word characters, so line wrapping and
// indentation do not matter while every operator and argument still does.
function stripComments(source: string): string {
	return source.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
}

function code(source: string): string {
	return stripComments(source)
		.replace(/\s+/g, " ")
		.replace(/ (?=\W)|(?<=\W) /g, "")
		.trim();
}

function between(source: string, start: string, end: string, from = 0): string {
	const startAt = source.indexOf(start, from);
	expect(startAt, `missing ${start}`).toBeGreaterThanOrEqual(0);
	const endAt = source.indexOf(end, startAt + start.length);
	expect(endAt, `missing ${end} after ${start}`).toBeGreaterThan(startAt);
	return source.slice(startAt, endAt);
}

function readScrapSource(): string {
	return readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_scrap.cpp");
}

function collectBody(source: string): string {
	return between(source, "std::vector<ScrapInventoryItem> CollectScrapInventoryItems(", "bool RollBackAwardedComponents(");
}

// Scrap yields are rounded per item, then multiplied by the number of items scrapped
// from the stack. Rounding a stack total instead makes the yield depend on how many
// identical items happen to share a stack, which the per-item scrapping before the
// native port never did.
describe("native scrap yield policy", () => {
	it("excludes loose mods and items without components before scanning junk stacks", () => {
		const misc = between(collectBody(readScrapSource()), "TESObjectMISC* miscObject", "const bool hasFavoriteStack");
		expect(code(misc)).toContain(code("if (misc && misc->componentData && !misc->IsLooseMod()) { miscObject = misc; }"));
		expect(code(misc)).toContain(code("}) || !miscObject) { continue; }"));
	});

	it("collects weapon and armor components for one item, not for the whole stack", () => {
		const collect = collectBody(readScrapSource());
		const equipment = collect.slice(collect.indexOf("baseComponentData.clear();"));
		const components = between(equipment, "componentData.clear();", "itemEntries.push_back(std::move(entry));");
		expect(code(components)).toBe(
			code(`
				componentData.clear();
				MergeComponentData(componentData, baseComponentData);

				modComponentData.clear();
				if (TryExtractModComponentsSafe(modBuffer, modComponentData))
				{
					MergeComponentData(componentData, modComponentData);
				}
				else
				{
					REX::WARN(
						"source=native component=scrap event=stack_skipped reason=mod_extract_exception item={:08X}",
						FormIDForLog(form));
					continue;
				}

				if (componentData.empty())
				{
					continue;
				}

				ScrapInventoryItem entry{
					form,
					object,
					scrapCount,
					stackIndex,
					false,
					{}
				};
				entry.componentData.swap(componentData);
			`),
		);
	});

	it("collects MISC components for one item so the stack count is applied only once", () => {
		const collect = collectBody(readScrapSource());
		const misc = between(collect, "if (formType == ENUM_FORM_ID::kMISC)", "baseComponentData.clear();");
		const components = between(misc, "componentData.clear();", "itemEntries.push_back(std::move(entry));");
		expect(code(components)).toBe(
			code(`
				componentData.clear();
				if (!TryReadEngineData([&] {
					if (!miscObject->componentData) return;
					for (auto& [componentForm, componentValue] : *miscObject->componentData)
				{
					auto* component = componentForm ? componentForm->As<BGSComponent>() : nullptr;
					if (!component || componentValue.i <= 0)
					{
						continue;
					}

					AddRawComponentCount(
						componentData,
						component,
						static_cast<std::uint64_t>(componentValue.i));
					}
				}))
				{
					continue;
				}

				if (!componentData.empty())
				{
					ScrapInventoryItem entry{
						form,
						object,
						scrapCount,
						stackIndex,
						true,
						{}
					};
					entry.componentData.swap(componentData);
			`),
		);
	});

	it("rounds each per-item component count before multiplying it by the scrapped count", () => {
		const source = readScrapSource();
		const apply = between(source, "ScrapComponentTotals ApplyScrapInventoryItems(", "std::vector<std::int32_t> FlattenScrapComponentTotals(");
		const awards = between(apply, "for (const auto& [component, rawCount] : entry.componentData)", "if (awards.empty())");
		expect(code(awards)).toBe(
			code(`
				for (const auto& [component, rawCount] : entry.componentData)
				{
					std::uint32_t adjustedCount = 0;
					TESObjectMISC* scrapItem = nullptr;
					if (!TryReadEngineData([&] {
						adjustedCount = GetAdjustedScrapComponentCount(
							component,
							rawCount,
							entry.isMisc,
							entry.componentData.size());
						scrapItem = component ? component->scrapItem : nullptr;
					}))
					{
						awards.clear();
						break;
					}
					if (scrapItem && adjustedCount > 0)
					{
						ENUM_FORM_ID type{};
						if (!TryGetFormTypeSafe(scrapItem, type) || type != ENUM_FORM_ID::kMISC)
						{
							awards.clear();
							break;
						}
					}
					AddAwardedComponent(
						awards,
						scrapItem,
						SaturatingInventoryCount(
							static_cast<std::uint64_t>(adjustedCount) * static_cast<std::uint64_t>(entry.count)));
				}
			`),
		);
		const adjust = code(between(source, "std::uint32_t GetAdjustedScrapComponentCount(", "std::vector<ScrapInventoryItem> CollectScrapInventoryItems("));
		expect(adjust).toContain(code("if (isMisc) { return rawCount; }"));
		expect(adjust).toContain(code("const auto adjustedRawCount = rawCount / 2;"));
		expect(adjust).toContain(code("if (componentCount == 1 && adjustedRawCount == 1 && scale < 1.0F) { scale = 1.0F; }"));
	});
});
