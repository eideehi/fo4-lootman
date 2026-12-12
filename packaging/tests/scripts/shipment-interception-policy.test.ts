import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

function readWorkspaceFile(file: string): string {
	return fs.readFileSync(path.resolve(file), "utf8");
}

function sliceBetween(source: string, startMarker: string, endMarker: string): string {
	const start = source.indexOf(startMarker);
	expect(start, `missing ${startMarker}`).toBeGreaterThanOrEqual(0);
	const end = source.indexOf(endMarker, start + startMarker.length);
	expect(end, `missing ${endMarker}`).toBeGreaterThan(start);
	return source.slice(start, end);
}

function escapeRegExp(text: string): string {
	return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function extractPapyrusBlock(source: string, keyword: "Function" | "Event", name: string): string {
	const match = new RegExp(`^${keyword}\\s+${escapeRegExp(name)}\\([^\\r\\n]*\\r?\\n([\\s\\S]*?)^End${keyword}`, "im").exec(source);
	expect(match, `missing Papyrus ${keyword} ${name}`).not.toBeNull();
	return match![1]!;
}

// Papyrus statements with comments and blank lines dropped, so a mutation cannot
// hide inside a comment.
function papyrusStatements(body: string): string[] {
	return body
		.split(/\r?\n/)
		.map((line) => line.trim())
		.filter((line) => line !== "" && !line.startsWith(";"));
}

// C++ with comments and string literals stripped. Whitespace is dropped except
// between two word characters, so line wrapping and indentation do not matter
// while every operator and argument still does.
function code(source: string): string {
	return source
		.replace(/\/\*[\s\S]*?\*\//g, "")
		.replace(/\/\/[^\n]*/g, "")
		.replace(/"(?:[^"\\\n]|\\.)*"/g, '""')
		.replace(/\s+/g, " ")
		.replace(/ (?=\W)|(?<=\W) /g, "")
		.trim();
}

// Body of the function whose signature starts with `signature`, found by brace
// matching on comment- and string-free code.
function extractCppFunction(source: string, signature: string): string {
	const normalized = code(source);
	const start = normalized.indexOf(code(signature));
	expect(start, `missing C++ function ${signature}`).toBeGreaterThanOrEqual(0);
	const braceStart = normalized.indexOf("{", start);
	let depth = 0;
	for (let index = braceStart; index < normalized.length; index += 1) {
		const char = normalized[index];
		if (char === "{") {
			depth += 1;
		} else if (char === "}") {
			depth -= 1;
			if (depth === 0) {
				return normalized.slice(braceStart + 1, index);
			}
		}
	}
	throw new Error(`unterminated C++ function ${signature}`);
}

// Top-level argument lists of every `callee(...)` in `source`, in source order.
function callArguments(source: string, callee: string): string[][] {
	const calls: string[][] = [];
	let from = source.indexOf(`${callee}(`);
	while (from >= 0) {
		const args: string[] = [];
		let current = "";
		let depth = 0;
		let index = from + callee.length;
		for (; index < source.length; index += 1) {
			const char = source[index]!;
			if (char === "(" && ++depth === 1) {
				continue;
			}
			if (char === ")" && --depth === 0) {
				break;
			}
			if (char === "," && depth === 1) {
				args.push(current.trim());
				current = "";
				continue;
			}
			current += char;
		}
		expect(depth, `unterminated ${callee} call`).toBe(0);
		args.push(current.trim());
		calls.push(args);
		from = source.indexOf(`${callee}(`, index);
	}
	return calls;
}

// LootMan delivers looted items out of its hidden NPC, LootManRef, but shipments must
// stay shipments until the player chooses to turn them into components. The
// ObjectReference.OnItemAdded handler deletes each shipment from LootManRef and adds
// a fresh one to the LootMan workshop. The regular delivery must leave shipments to
// that handler: when both move the same shipment, the handler re-adds a count that
// the delivery already moved, which duplicates it.
describe("shipment interception policy", () => {
	const lootManScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/LootMan.psc");
	const systemScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/System.psc");
	const internalHeader = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_internal.h");
	const inventoryTransfer = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_inventory_transfer.cpp");

	it("declares the trailing exclusion FormList to match the native wrapper", () => {
		const declarations = callArguments(lootManScript, "int Function TransferInventoryItems");
		expect(declarations).toHaveLength(1);
		const papyrusParams = declarations[0]!;
		expect(papyrusParams.at(-1)).toBe("FormList excludedForms");

		const nativeParams = callArguments(code(inventoryTransfer), "std::int32_t TransferInventoryItems");
		expect(nativeParams).toHaveLength(1);
		expect(nativeParams[0]![0]).toBe("std::monostate");
		expect(nativeParams[0]!.at(-1)).toBe("BGSListForm*excludedForms");
		expect(nativeParams[0]!.length - 1, "Papyrus and native parameter counts differ").toBe(papyrusParams.length);
	});

	it("excludes ShipmentItemList forms from both LootManRef deliveries", () => {
		const deliver = papyrusStatements(extractPapyrusBlock(systemScript, "Function", "DeliverLootManInventory")).join("\n");
		const calls = callArguments(deliver, "LTMN2:LootMan.TransferInventoryItems");
		expect(calls).toHaveLength(2);
		for (const args of calls) {
			expect(args[0]).toBe("properties.LootManRef");
			expect(args.at(-1)).toBe("properties.ShipmentItemList");
		}
	});

	it("deletes the shipment from LootManRef before adding a fresh one to the workshop", () => {
		const statements = papyrusStatements(extractPapyrusBlock(systemScript, "Event", "ObjectReference.OnItemAdded"));
		const start = statements.indexOf("If (properties.ShipmentItemList.HasForm(akBaseItem))");
		expect(start, "the handler lost its ShipmentItemList check").toBeGreaterThanOrEqual(0);

		let depth = 0;
		let end = start;
		for (; end < statements.length; end += 1) {
			if (/^If\b/i.test(statements[end]!)) {
				depth += 1;
			} else if (/^EndIf\b/i.test(statements[end]!) && --depth === 0) {
				break;
			}
		}
		const shipmentBlock = statements.slice(start + 1, end);
		const remove = shipmentBlock.indexOf("akSender.RemoveItem(akBaseItem, aiItemCount, true)");
		const add = shipmentBlock.indexOf("properties.LootManWorkshopRef.AddItem(akBaseItem, aiItemCount, true)");
		expect(remove, "the handler no longer deletes the shipment from LootManRef").toBeGreaterThanOrEqual(0);
		expect(add, "the handler no longer adds the shipment to the workshop").toBeGreaterThan(remove);
	});

	it("forwards the exclusion FormList to both native transfer paths", () => {
		const wrapper = extractCppFunction(inventoryTransfer, "std::int32_t TransferInventoryItems(");
		const calls = callArguments(wrapper, "TransferInventoryItemsImpl");
		expect(calls).toHaveLength(2);
		for (const args of calls) {
			expect(args.at(-1)).toBe("excludedForms");
		}
	});

	it("snapshots the FormList before the inventory read lock and skips listed forms in the shared item filter", () => {
		const impl = code(sliceBetween(
			inventoryTransfer,
			"std::int32_t TransferInventoryItemsImpl(",
			"std::int32_t TransferLootableInventoryItemsImpl(",
		));
		const lock = impl.indexOf(code("ReadLockGuard guard(inventoryList->rwLock);"));
		expect(lock, "missing inventory read lock").toBeGreaterThanOrEqual(0);

		// The snapshot matches FormList.HasForm for direct members: non-null listed
		// forms plus script-added form IDs, with no nested-list expansion and no
		// engine lookups.
		const snapshot = impl.indexOf(code(`
			std::vector<TESFormID> excludedFormIds;
			if (excludedForms && !TryReadEngineData([&] {
				excludedFormIds.reserve(excludedForms->arrayOfForms.size());
				for (const auto* listedForm : excludedForms->arrayOfForms)
				{
					if (listedForm)
					{
						excludedFormIds.push_back(listedForm->formID);
					}
				}
				if (const auto* scriptAddedFormIds = excludedForms->scriptAddedTempForms)
				{
					excludedFormIds.insert(
						excludedFormIds.end(),
						scriptAddedFormIds->begin(),
						scriptAddedFormIds->end());
				}
			}))
			{
				return 0;
			}
		`));
		expect(snapshot, "missing FormList snapshot").toBeGreaterThanOrEqual(0);
		expect(snapshot, "the FormList snapshot must be built before the read lock").toBeLessThan(lock);
		expect(impl.slice(lock), "the locked scan must not read the FormList").not.toMatch(/\bexcludedForms\b/);

		const sourceIsPlayer = impl.indexOf(code("if (sourceIsPlayer)"), lock);
		expect(sourceIsPlayer, "missing player-source branch").toBeGreaterThan(lock);
		const filter = impl.indexOf(code(`
			if (!form || !IsPlayable(form) ||
				!IsFormTypeMatchesItemType(form->GetFormType(), itemType) ||
				IsExcludedByMiscSubtype(form, subType, looseModKeyword) ||
				std::ranges::find(excludedFormIds, form->formID) != excludedFormIds.end() ||
				(sourceIsPlayer && form->formID == 0x0F))
			{
				return;
			}
			formIsFavorite = sourceIsPlayer && IsFavorite(form);
			eligible = true;
			}) || !eligible)
			{
				continue;
			}
		`), lock);
		expect(filter, "listed forms must be skipped in the shared item filter").toBeGreaterThan(lock);
		expect(filter, "the skip must come before the player-source branch").toBeLessThan(sourceIsPlayer);
	});

	it("keeps MoveInventoryItems excluding nothing", () => {
		expect(code(internalHeader)).toContain(code(`
			bool notifyMovedItems = false,
			const RE::BGSListForm* excludedForms = nullptr);
		`));

		const move = extractCppFunction(inventoryTransfer, "void MoveInventoryItems(");
		const calls = callArguments(move, "TransferInventoryItemsImpl");
		expect(calls).toHaveLength(2);
		for (const args of calls) {
			expect(args).toEqual(["src", "dest", "itemType", "subType", "nullptr"]);
		}
	});
});
