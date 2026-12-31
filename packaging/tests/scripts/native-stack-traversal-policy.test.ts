import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

function readWorkspaceFile(file: string): string {
	return fs.readFileSync(path.resolve(file), "utf8");
}

function nativeSource(name: string): string {
	return readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_" + name + ".cpp")
		.replace(/\/\*[\s\S]*?\*\//g, "")
		.replace(/\/\/[^\n]*/g, "")
		.replace(/\s+/g, " ");
}

function between(source: string, start: string, end: string): string {
	const from = source.indexOf(start);
	const to = source.indexOf(end, from + start.length);
	if (from < 0 || to <= from) {
		throw new Error(`Missing source boundaries for ${start} and ${end}`);
	}
	return source.slice(from, to);
}

describe("native inventory stack traversal policy", () => {
	const transfer = nativeSource("inventory_transfer");
	const validation = nativeSource("validation");
	const player = nativeSource("player_items");
	const scrap = nativeSource("scrap");
	const access = nativeSource("inventory_access");
	const direct = between(transfer, "std::int32_t TransferInventoryItemsImpl(", "std::int32_t TransferLootableInventoryItemsImpl(");
	const lootable = between(transfer, "std::int32_t TransferLootableInventoryItemsImpl(", "std::int32_t TransferLootableInventoryItems(");

	it("guards favorite and scrap stack-chain advancement", () => {
		const favoriteSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_player_items.cpp");
		const scrapSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_scrap.cpp");
		const favoriteBody = favoriteSource.slice(
			favoriteSource.indexOf("bool HasInventoryFavoriteStack("),
			favoriteSource.indexOf("std::int32_t GetPlayerProtectedStackCount(", favoriteSource.indexOf("bool HasInventoryFavoriteStack(")),
		);
		expect(favoriteBody).not.toContain("stack->nextStack.get()");
		expect(favoriteBody).toContain("TryGetNextStackSafe(stack, nextStack)");
		expect(scrapSource).toContain("TryGetNextStackSafe(stack, nextStack)");
		expect(scrapSource.match(/stack = advanceStackSafe\(stack\)/g)).toHaveLength(2);
		expect(scrapSource).not.toContain("stack = stack->nextStack.get()");
	});

	it("guards the first favorite read and protects unreadable stacks even without a form favorite", () => {
		const probe = between(player, "bool TryIsInventoryStackFavoriteSafe(", "bool HasInventoryFavoriteStack(");
		expect(probe).toMatch(/__try \{ (?:#endif )?auto\* extra = stack\.extra\.get\(\);/);
		expect(probe.match(/stack\.extra\.get\(\)/g)).toHaveLength(1);
		expect(probe).toContain("__except (SehFilterRecoverable(GetExceptionCode())) { return false; }");

		const protect = between(player, "std::int32_t GetPlayerProtectedStackCount(", "bool ShouldProtectFull");
		expect(protect).toContain("if (!TryIsInventoryStackFavoriteSafe(stack, stackFavorite)) { return stackInfo.totalCount; } if (stackFavorite)");
		expect(protect.indexOf("TryIsInventoryStackFavoriteSafe(")).toBeLessThan(protect.indexOf("if (formIsFavorite"));
		for (const source of [transfer, scrap]) {
			expect(source.match(/const bool hasFavoriteStack = formIsFavorite && HasInventoryFavoriteStack\(/g)).toHaveLength(2);
		}
	});

	it("keeps whole favorite or equipped stacks of used-up items, and one copy of anything else", () => {
		const oneCopy = between(player, "std::int32_t GetPlayerProtectedStackCount(", "bool ShouldProtectFull");
		expect(oneCopy).toContain("if (stackFavorite) { protectedCount = std::max(protectedCount, 1); }");
		expect(oneCopy).toContain("protectedCount = form->GetFormType() == ENUM_FORM_ID::kAMMO ? stackInfo.totalCount : 1;");

		const usedUp = between(player, "bool ShouldProtectFull", "std::int32_t GetPlayerTransferProtectedStackCount(");
		expect(usedUp).toContain("if (formType == ENUM_FORM_ID::kALCH || formType == ENUM_FORM_ID::kAMMO) { return true; }");
		expect(usedUp).toContain("if (formType != ENUM_FORM_ID::kWEAP) { return false; }");
		expect(usedUp).toContain("const auto type = weapon->weaponData.type.get(); return type == WEAPON_TYPE::kGrenade || type == WEAPON_TYPE::kMine;");
		expect(usedUp).not.toMatch(/IsThrownWeapon\(|\.any\(/);
		expect(player).not.toContain("GetWEAPType(");

		const wholeStack = between(player, "std::int32_t GetPlayerTransferProtectedStackCount(", "bool TryGetPlayerTransferProtectedStackCountSafe(");
		expect(wholeStack).toContain("const bool favoriteStackUnknown = formIsFavorite && !hasFavoriteStack;");
		expect(wholeStack).toContain("if (ownerIsPlayer && (protectedCount > 0 || favoriteStackUnknown) && ShouldProtectFullTransferStack(form)) { protectedCount = stackInfo.totalCount; }");
	});

	it("leaves quest stacks with the player even when the same form is allowed for looting", () => {
		const bulk = between(direct, "if (sourceIsPlayer) {", "itemRequests.push_back(");
		const single = between(transfer, "if (src->IsPlayerRef()) {", "requests.push_back(");
		expect(bulk).toContain("TryGetInventoryStackInfoSafe(*currentStack, modBuffer, requestInfoFlags, stackInfo)");
		expect(single).toContain("TryGetInventoryStackInfoSafe(*currentStack, modBuffer, inventory_info_quest, stackInfo)");
		for (const move of [bulk, single]) {
			expect(move).toMatch(/if \(stackInfo\.questItem \|\| (?:stackInfo\.dropped \|\| )?stackInfo\.totalCount <= 0\) \{ continue; \}/);
			expect(move).not.toContain("include_quest_item");
		}
		expect(direct.slice(direct.indexOf("itemRequests.push_back("))).toContain("injection_data::include_quest_item");
		expect(validation).toContain("info.questItem && !MatchesAnyCached(form, injection_data::include_quest_item, matchCache)");
		expect(scrap.match(/stackInfo\.questItem\) \{ continue; \}/g)).toHaveLength(2);
	});

	it("requires complete protection flags in both inventory scans", () => {
		const precheck = between(validation, "bool HasLootableItem(", "bool IsLinkedToWorkshop(");
		expect(precheck).toContain("if (TryGetInventoryStackInfoSafe(*stack, modBufferRef, inventory_info_full, stackInfo)) {");
		expect(precheck).toContain("stackInfo.totalCount > 0 || stackInfo.equipped || (sourceIsDead && formType == ENUM_FORM_ID::kWEAP)");
		expect(lootable).toMatch(/if \(!TryGetInventoryStackInfoSafe\(\*currentStack, modBuffer, inventory_info_full, stackInfo\)\) \{ [^;]*; continue; \}/);
		for (const source of [validation, transfer, scrap]) {
			expect(source).not.toContain("FallbackStackInfo");
		}
	});

	it("publishes stack extras only after a successful acquisition, and skips failed probes", () => {
		// BSTSmartPointer copy assignment stores the pointer before incrementing
		// refCount. A fault then leaves the caller holding an unacquired pointer.
		const copy = between(validation, "static void CopyStackExtra(", "bool TryGetStackExtraSafe(");
		expect(copy).toContain("{ auto acquired = stack.extra; outExtra = std::move(acquired); }");
		const probe = between(validation, "bool TryGetStackExtraSafe(", "bool TryGetInstanceDataSafe(");
		expect(probe).toContain("__try { CopyStackExtra(stack, outExtra); return true; } __except (SehFilterRecoverable(GetExceptionCode())) { return false; }");
		expect(probe).not.toContain("outExtra = stack.extra");

		const prepare = between(transfer, "static bool TryPrepareStackTransfer(", "bool IsExcludedByMiscSubtype(");
		expect(prepare).toContain("if (!TryGetStackExtraSafe(stack, extra)) { return false; }");
		expect(prepare).toContain("if (!preserve.has_value()) { return false; } if (*preserve) { preservedExtra = std::move(extra); }");
		expect(transfer).not.toContain("currentStack->extra");
		expect(transfer.match(/if \(!TryPrepareStackTransfer\([^;]+?\)\) \{ continue; \}/g)).toHaveLength(5);
		expect(transfer.match(/std::move\(preservedExtra\)/g)).toHaveLength(5);
		expect(transfer.match(/if \(request\.extra\) \{ if \(!TryMoveInventoryItemPreservingStackExtraSafe\(/g)).toHaveLength(3);
		expect(transfer.match(/while \(remaining > 0 && !request\.extra\)/g)).toHaveLength(3);
	});

	it("avoids impossible scans but leaves room for zero-weight items at the exact limit", () => {
		const capacity = between(access, "bool LootCapacityContext::CanAcceptAny()", "bool LootCapacityContext::CanAccept(");
		expect(capacity).toContain("return !enabled || (valid && projectedWeight <= limit);");
		expect(direct).toContain("if (capacity && !capacity->CanAcceptAny()) { return 0; }");
		expect(direct.indexOf("!capacity->CanAcceptAny()")).toBeLessThan(direct.indexOf("auto inventoryList = src->inventoryList;"));
		expect(validation).toContain("if (lootableInventoryItemType == 0) return false;");
		for (const source of [direct, lootable]) {
			expect(source).toContain("itemType == 0 || itemType > all_item) { return 0; }");
			expect(source).not.toContain("inventoryList->data.size()");
			const lock = source.indexOf("ReadLockGuard guard(inventoryList->rwLock);");
			const count = source.indexOf("TryGetInventoryItemCountSafe(inventoryList, inventoryItemCount)");
			expect(lock).toBeGreaterThanOrEqual(0);
			expect(count).toBeGreaterThan(lock);
			expect(source.indexOf("requests.reserve(inventoryItemCount);")).toBeGreaterThan(count);
			expect(source).not.toContain("requests.push_back(*it)");
		}
		expect(transfer).toContain("!suppressPlayerMessages && injection_data::HasNotifyFilters()");
		expect(direct).toContain("notifyMovedItems ? inventory_info_full : inventory_info_quest");
		expect(transfer).toContain("for (auto it = requests.rbegin(); it != requests.rend(); ++it)");
	});

	it("keeps source verification for uncertain moves and charges only the observed partial count", () => {
		for (const source of [direct, lootable]) {
			expect(source).toContain("const bool observedDestIncrease = gotDestBefore && gotDestAfter && destAfter > destBefore;");
			expect(source).toContain("const bool gotSrcAfter = (movedCount <= 0 || !observedDestIncrease) && TryGetReferenceItemCountSafe(src, request.object, srcAfter);");
			expect(source).toContain("if (movedCount > 0 && (observedSourceReduction || observedDestIncrease || countUnavailable))");
			expect(source).toContain("const float chargedWeight = (capacity->enabled && observedMovedCount < request.count) ? request.unitWeight * static_cast<float>(observedMovedCount) : acceptedWeight; capacity->Accept(chargedWeight);");
		}
		const count = between(access, "std::int32_t GetObservedTransferCount(", "struct ContainerWeightCallContext");
		expect(count).toContain("if (gotDestBefore && gotDestAfter && destAfter > destBefore) { return destAfter - destBefore; } if (gotSrcBefore && gotSrcAfter && srcAfter < srcBefore) { return srcBefore - srcAfter; }");
	});

	it("only builds sorted component results for the Papyrus method that returns them", () => {
		expect(scrap).not.toContain("EnsureItemTypeCache();");
		expect(scrap).toContain("return FlattenScrapComponentTotals(ScrapInventoryItemsImpl(inventoryOwner, componentReceiver, itemType));");
		const plain = scrap.slice(scrap.indexOf("void ScrapInventoryItems("));
		expect(plain).toContain("(void)ScrapInventoryItemsImpl(inventoryOwner, componentReceiver, itemType);");
		expect(plain).not.toContain("FlattenScrapComponentTotals");
	});
});
