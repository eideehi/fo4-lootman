import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

function readWorkspaceFile(file: string): string {
	return fs.readFileSync(path.resolve(file), "utf8");
}

// An assertion that pins one spelling of a mutation only rules out that spelling, so
// the checks below that have to rule out a whole shape compare code with its comments
// stripped and its whitespace collapsed. That turns "these tokens appear somewhere in
// the function" into "the function is this expression", which is what a mutation has
// to break rather than route around.
function stripComments(source: string): string {
	return source.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
}

function code(source: string): string {
	return stripComments(source).replace(/\s+/g, " ").trim();
}

describe("native transfer safety policy", () => {
	it("uses the actual delivery destination for capacity even if the setting has changed", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_inventory_access.cpp");
		const direct = code(source.slice(source.indexOf("LootCapacityContext BuildDirectTransferCapacityContext(")));
		expect(direct).not.toContain("properties::loot_is_deliver_to_player");
		expect(direct).toContain("if (!trackCapacity) { return context; }");
		expect(direct).toContain("const bool deliverToPlayer = dest && dest->IsPlayerRef(); context.enabled = true;");
		expect(direct).toContain("deliverToPlayer ? GetActorCarryWeight(dest) : static_cast<float>(properties::GetInt(properties::carry_weight,");
		expect(direct).toContain("TryGetContainerWeightSafe(dest, targetWeight)");
	});

	it("bypasses held inventories before gates and records time trips on precheck and transfer", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
		const body = source.slice(source.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences("));
		const inventoryTypes = "(actualFormType == ENUM_FORM_ID::kCONT || actualFormType == ENUM_FORM_ID::kNPC_)";
		expect(code(body)).toContain(`if (${inventoryTypes} && IsInventoryScanHeld(ref)) { continue; }`);
		expect(body.indexOf("IsInventoryScanHeld(ref)")).toBeLessThan(body.indexOf("TryIsValidFormSafe("));
		const precheck = body.slice(body.indexOf("if (!gotLootableObject || !lootableObject)"), body.indexOf("if (!TryLockObject(ref))"));
		expect(code(precheck)).toContain(
			`if (!gotLootableObject || !lootableObject) { if (${inventoryTypes} && budget.hitTimeBudget) { RecordInventoryScanHold(ref); } continue; }`,
		);
		const transferHold = body.slice(body.lastIndexOf(`if (${inventoryTypes}`), body.lastIndexOf("markProcessed();"));
		expect(code(transferHold)).toBe(`if (${inventoryTypes} && budget.hitTimeBudget) { RecordInventoryScanHold(ref); }`);
		expect(body.lastIndexOf("RecordInventoryScanHold(ref)")).toBeGreaterThan(body.lastIndexOf("TransferLootableInventoryItemsImpl("));
		expect(body.match(/RecordInventoryScanHold\(ref\)/g)).toHaveLength(2);
		expect(code(body)).not.toMatch(/budget\.hit(?:TimeBudget|ObjectLimit)\s*=\s*false/);
	});

	it("keeps inventory scan hold queries pure, identity-aware, and finite", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
		const query = code(source.slice(source.indexOf("bool IsInventoryScanHeld("), source.indexOf("void RecordInventoryScanHold(")));
		expect(query).toContain("const auto& holds = inventoryScanHolds;");
		expect(query).toContain("return it != holds.end() && it->second.formID == formId && now < it->second.expiresAt;");
		expect(query.match(/inventoryScanHolds/g)).toHaveLength(1);
		expect(query).not.toMatch(/(?:\.|->)[A-Za-z_][A-Za-z0-9_]*\s*=[^=]/);
		const record = code(source.slice(source.indexOf("void RecordInventoryScanHold("), source.indexOf("std::size_t CleanupStaleLockedObjectsLocked(")));
		for (const method of [query, record]) {
			expect(method.indexOf("GetRecentlyLootedWorldRefKey(ref)")).toBeLessThan(method.indexOf("std::lock_guard"));
			expect(method.indexOf("const auto formId = ref->formID;")).toBeLessThan(method.indexOf("std::lock_guard"));
		}
		expect(source).toContain("kInventoryScanHold = std::chrono::seconds(15);");
		expect(record).toContain("inventoryScanHolds.insert_or_assign(key, InventoryScanHoldEntry{ formId, now + kInventoryScanHold });");
	});

	it("bounds inventory scan hold storage and clears it with transient state", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
		const record = code(source.slice(source.indexOf("void RecordInventoryScanHold("), source.indexOf("std::size_t CleanupStaleLockedObjectsLocked(")));
		expect(record).toContain("if (now >= it->second.expiresAt) { it = inventoryScanHolds.erase(it); }");
		expect(record).toContain("if (inventoryScanHolds.find(key) == inventoryScanHolds.end() && inventoryScanHolds.size() >= kInventoryScanHoldMaxEntries)");
		expect(record).toContain("if (it->second.expiresAt < oldest->second.expiresAt) { oldest = it; }");
		expect(record.indexOf("inventoryScanHolds.erase(oldest);")).toBeLessThan(record.indexOf("inventoryScanHolds.insert_or_assign("));
		expect(source).toContain("kInventoryScanHoldMaxEntries = 512;");
		const entry = code(source.slice(source.indexOf("struct InventoryScanHoldEntry"), source.indexOf("std::unordered_map<std::uint32_t, LockedObjectEntry>")));
		expect(entry).toBe("struct InventoryScanHoldEntry { TESFormID formID = 0; Clock::time_point expiresAt{}; };");
		const reset = code(source.slice(source.indexOf("void ResetTransientState()")));
		expect(reset).toContain("std::lock_guard<std::mutex> guard(inventoryScanHoldLock); inventoryScanHolds.clear();");
	});

	it("resumes once behind a still-held inventory and wraps without retaining engine references", () => {
		const state = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp"));
		expect(state).toContain("inventoryScanHolds.insert_or_assign(key, InventoryScanHoldEntry{ formId, now + kInventoryScanHold }); interruptedInventory = formId;");
		expect(state).toContain("TESFormID TakeInterruptedInventory() { std::lock_guard<std::mutex> guard(inventoryScanHoldLock); return std::exchange(interruptedInventory, 0); }");
		expect(state).toContain("inventoryScanHolds.clear(); interruptedInventory = 0;");
		const nearby = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp"));
		expect(nearby).toContain("const auto formId = TakeInterruptedInventory(); if (!formId) { return; }");
		expect(nearby).toContain("entry.obj && entry.obj->formID == formId && IsInventoryScanHeld(entry.obj.get())");
		expect(nearby).toContain("if (interrupted != buffer.end()) { std::rotate(buffer.begin(), interrupted + 1, buffer.end()); }");
		const pass = nearby.slice(nearby.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences("));
		expect(pass.indexOf("ResumeAfterInterruptedInventory(buffer);")).toBeGreaterThan(pass.indexOf("std::sort("));
		expect(pass.indexOf("ResumeAfterInterruptedInventory(buffer);")).toBeLessThan(pass.indexOf("for (const auto& entry : buffer)"));
	});

	it("preserves sticky pass ceilings and productive partial-transfer application", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_inventory_transfer.cpp");
		const stop = code(source.slice(source.indexOf("bool LootPassBudget::ShouldStop()"), source.indexOf("bool LootPassBudget::IsPastCeiling()")));
		expect(stop).toContain("if (hitObjectLimit || hitTimeBudget) { return true; }");
		expect(stop).toContain("processedObjects >= hardMaxObjects || (!useTimeBudget && processedObjects >= maxObjects)");
		expect(stop).toContain("useTimeBudget ? timeBudgetMs : kHardPassCeilingMs");
		expect(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_internal.h")).toContain("kHardPassCeilingMs = 50.0;");
		const transfer = source.slice(source.indexOf("std::int32_t TransferLootableInventoryItemsImpl("));
		const apply = code(transfer.slice(transfer.indexOf("std::int32_t movedStacks = 0;")));
		expect(apply).toContain("constexpr std::int32_t kMinApplyStacks = 16;");
		expect(apply).toContain("if (passBudget && movedStacks >= kMinApplyStacks && passBudget->IsPastCeiling()) { passBudget->hitTimeBudget = true; break; }");
		expect(apply).not.toContain("ShouldStop()");
		expect(transfer).toContain("for (auto it = itemRequests.rbegin(); it != itemRequests.rend(); ++it)");
	});

	it("keeps the reusable runtime probe facility gated off by default", () => {
		const probeSource = readWorkspaceFile("commonlibf4-plugin/src/runtime_probe.cpp");
		const logSettingsSource = readWorkspaceFile("commonlibf4-plugin/src/log_settings.cpp");

		// The gate is a conjunction: the config flag alone must not enable
		// emission without the trace log level, and vice versa.
		expect(probeSource).toContain("log_settings::IsRuntimeProbeEnabled() &&");
		expect(probeSource).toContain("spdlog::level::trace");
		expect(logSettingsSource).toContain('find("runtimeProbe")');
		expect(logSettingsSource).toContain("std::atomic<bool> runtimeProbeEnabled = false");
		// Initialize() must start from the false default and publish the parsed
		// value through the atomic, not bypass it.
		expect(logSettingsSource).toContain("bool enableRuntimeProbe = false");
		expect(logSettingsSource).toContain("runtimeProbeEnabled.store(enableRuntimeProbe");
	});

	it("keeps world-reference suppression until transient state resets", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
		expect(source).toContain("std::unordered_map<std::uint64_t, RecentlyLootedWorldRefEntry> recentlyLootedWorldRefs");
		expect(source).not.toContain("kRecentLootStaleTimeout");
		expect(source).toContain("if (it->second.formID != ref->formID)");
		expect(source).toContain("if (!ref->IsCreated())");
		expect(source).toContain("it->second.ref = ref;");
		expect(source).toContain("it->second.ref == ref");
		expect(source).toContain("recentlyLootedWorldRefs.erase(it);");
		expect(source).toContain("recentlyLootedWorldRefs.clear();");
	});

	it("restores the source only after verifying the destination add did not commit", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_transfer_ops.cpp");
		const start = source.indexOf("bool TryMoveInventoryItemPreservingStackExtraSafe(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start);
		expect(body).toContain("reason=dest_add_outcome_unknown");
		expect(body).toContain("event=instance_preserving_move_rolled_back");
		expect(body).toContain("reason=dest_add_and_source_restore_failed");
		// The source restore must be gated on a verified-unchanged destination count;
		// an unconditional restore after an indeterminate add can duplicate the extra.
		expect(body).toContain("gotDestBefore && gotDestAfter && destAfter == destBefore");
		const restoreAt = body.indexOf("TryAddInventoryItemSafe(src");
		expect(restoreAt).toBeGreaterThan(body.indexOf("destAfter == destBefore"));
	});

	it("keeps a world reference when the available post-add count proves the destination is empty", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_loot_actions.cpp");
		const start = source.indexOf("bool TryLootWorldReference(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start, source.indexOf("bool TryLootDeferredActivationAmmoReference(", start));
		expect(body).toContain("const bool observedDestIncrease = gotBefore && gotAfter && afterCount > beforeCount;");
		expect(body).toContain("!gotAfter || (!gotBefore && afterCount > 0)");
		const successBranch = body.slice(
			body.indexOf("if (observedDestIncrease || verificationInconclusive)"),
			body.indexOf('REX::WARN(\n\t\t\t"source=native component=loot_nearby event=world_transfer_verification_failed'),
		);
		expect(successBranch).toContain("if (observedDestIncrease || verificationInconclusive)");
		expect(successBranch).toContain("FinalizeWorldPickup(std::monostate{}, ref);");
		expect(successBranch).toContain("return true;");
		expect(body).toContain("got_before={}");
		expect(body).toContain("got_after={}");
	});

	it("keeps UI and VATS reads off tasklets and rechecks safety before collection", () => {
		const bindings = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman.cpp"));
		expect(bindings).toContain('"IsLootingSafe"sv, &IsLootingSafe, false, false);');
		const nearby = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
		const body = code(nearby.slice(nearby.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences(")));
		const check = body.indexOf("if (!IsLootingSafe({})) { return result; }");
		expect(check).toBeGreaterThanOrEqual(0);
		expect(body.indexOf("CollectFromCells(")).toBeGreaterThan(check);
	});

	it("indexes static forms once and caches only completed per-item classifications", () => {
		const source = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_item_classification.cpp"));
		const data = code(readWorkspaceFile("commonlibf4-plugin/src/injection_data.cpp"));
		const classify = source.slice(source.indexOf("static auto Classify("), source.indexOf("ALCH GetALCHType("));
		expect(source).toContain("if (form && papyrus_lootman::TryReadFormIDSafe(form, id, fault)) cache.Register(group, id, form);");
		expect(source.match(/index\(data->GetFormArray</g)).toHaveLength(4);
		expect(data.match(/IndexItemTypes\(/g)).toHaveLength(1);
		expect(data.slice(data.indexOf("void LoadInjectionData("))).toContain("IndexItemTypes(next->itemTypes);");
		expect(data).toContain("next->itemTypes.Invalidate(path);");
		expect(classify).toContain("if (!TryReadFormIDSafe(form, id, fault)) RaiseMatchProbeException(fault);");
		expect(classify).toContain("const auto cached = injection_data::CurrentItemTypes()->Find(group, id, form);");
		expect(classify).toContain("const auto type = compute(); if (cached.generation) injection_data::CurrentItemTypes()->Store(id, cached.generation, type);");
		expect(classify).not.toContain("GetFormArray");
	});

	it("suppresses a failed notification match and avoids preparing names without filters", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_notifications.cpp");
		const item = code(source.slice(source.indexOf("bool ShouldNotifyLootItem("), source.indexOf("void QueueLootItemNotification(")));
		expect(item).toContain("if (!TryGetFormTypeSafe(form, formType)) { return false; }");
		expect(item).toContain("return TryMatchesAnyCachedSafe(form, injection_data::notify_item, matchCache, matched) && matched;");
		expect(item).not.toMatch(/\bMatchesAnyCached\(/);
		const destination = code(source.slice(source.indexOf("bool ShouldNotifyLootDestination(")));
		expect(destination).toContain("|| !injection_data::HasNotifyFilters()) { return false; } if (dest->IsPlayerRef())");
	});

	it("copies cell references under lock, moving only from the reusable snapshot after release", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
		const collect = code(source.slice(source.indexOf("void CollectFromCells("), source.indexOf("auto parentCell =")));
		expect(collect).toContain("std::vector<NiPointer<TESObjectREFR>> snapshot; auto collect =");
		expect(collect).toContain(
			"{ BSAutoLock guard(cell->spinLock); snapshot.reserve(cell->references.size()); for (const auto& objPtr : cell->references) { snapshot.push_back(objPtr); } } for (auto& objPtr : snapshot)",
		);
		expect(collect).toContain("buffer.push_back({ std::move(objPtr), distSq }); } } snapshot.clear();");
	});

	it("skips capacity work on an empty pass and guards debug formatting independently of hold accounting", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
		const body = code(source.slice(source.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences(")));
		const empty = body.indexOf("if (buffer.empty()) { if (debugLogging) { logSummary(0.0); } return result; }");
		expect(body.indexOf("CollectFromCells(")).toBeGreaterThanOrEqual(0);
		expect(empty).toBeGreaterThan(body.indexOf("CollectFromCells("));
		expect(body.indexOf("BuildLootCapacityContext(")).toBeGreaterThan(empty);
		const full = body.indexOf("if (!capacity.CanAcceptAny()) { if (debugLogging) { logSummary(0.0); } return result; }");
		expect(full).toBeGreaterThan(body.indexOf("result[kLootPassResultCandidateObjects] ="));
		expect(full).toBeGreaterThan(body.indexOf("BuildLootCapacityContext("));
		expect(full).toBeLessThan(body.indexOf("std::sort("));
		expect(full).toBeLessThan(body.indexOf("TryIsLootableObjectSafe("));
		expect(body).toContain("const bool debugLogging = log_settings::ShouldLog(static_cast<std::int32_t>(spdlog::level::debug));");
		expect(body).toContain("if (RecordActivationAttempt(ref, activationPolicy)) { if (debugLogging) { REX::DEBUG(");
		expect(body).toContain("if (debugLogging) { logSummary(ElapsedMilliseconds(budget.startedAt)); }");
	});

	it("excludes unordered distances from the diagnostic sort", () => {
		const source = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_diagnostics.cpp"));
		expect(source).toContain("if (!(distanceSquared > 0.0F && distanceSquared <= context->maxDistanceSquared)) { return; }");
		expect(source.indexOf("context->include = true;")).toBeGreaterThan(source.indexOf("distanceSquared <= context->maxDistanceSquared"));
	});

	it("leaves all five sealed Vault suit packages for manual activation by default", () => {
		const defaults = JSON.parse(readWorkspaceFile("packaging/resources/lootman/common/LootMan/injection-data-default.json"));
		expect(defaults.exclude.form).toEqual(expect.arrayContaining([
			"Fallout4.esm|098E9D", "Fallout4.esm|08C1AE", "Fallout4.esm|195385",
			"DLCCoast.esm|043B0A", "DLCworkshop03.esm|005065",
		]));
		expect(defaults.exclude.form).not.toContain("Fallout4.esm|0976B7");
	});

	it("checks capacity before spending pins and charges both locked-container exits to the budgets", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
		const start = source.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences(");
		expect(start).toBeGreaterThanOrEqual(0);
		const legacy = code(source.slice(source.indexOf("std::int32_t LootNearbyReferences("), start));
		expect(legacy).toContain(
			"if (IsReferenceLockedForLooting(ref)) { if (!capacity.CanAcceptAny()) { continue; } if (!TryUnlockContainerForLooting(",
		);
		const body = code(source.slice(start));
		expect(body).toContain(
			"if (IsReferenceLockedForLooting(ref)) { if (!capacity.CanAcceptAny()) { markProcessed(); continue; } if (!TryUnlockContainerForLooting(",
		);
		const unlockFailure = body.slice(
			body.indexOf("if (!TryUnlockContainerForLooting("),
			body.indexOf("movedStacks = TransferLootableInventoryItemsImpl("),
		);
		expect(unlockFailure).toContain(")) { markProcessed(); continue; }");
	});

	it("skips a locked container nobody can pay to unlock before the gates without charging the budgets", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
		const start = source.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start);
		const activationBranch = body.indexOf("IsActivationHeld(ref, activationPolicy)");
		expect(activationBranch).toBeGreaterThanOrEqual(0);
		const gateStart = body.indexOf("if (IsReferenceLockedForLooting(ref)", activationBranch);
		const gateEnd = body.indexOf("bool validForm = false;", gateStart);
		expect(gateStart).toBeGreaterThan(activationBranch);
		expect(gateEnd).toBeGreaterThan(gateStart);
		expect(gateEnd).toBeLessThan(body.indexOf("TryIsValidFormSafe("));
		const gate = code(body.slice(gateStart, gateEnd));
		expect(gate).toContain(
			"if (IsReferenceLockedForLooting(ref) && !CanUnlockContainerForLootingNow( ref, player, workshop, bobbyPin, locksmith01, locksmith02, locksmith03, locksmith04, unlockLockedContainer, reason)) { matchCache.skipSource.Record(baseForm, reason); continue; }",
		);
		expect(gate).not.toContain("markProcessed");
	});

	it("checks the unlock's bobby pins on the player and the workshop without spending them or unlocking", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_unlocking.cpp");
		const start = source.indexOf("bool CanUnlockContainerForLootingNow(");
		expect(start).toBeGreaterThanOrEqual(0);
		const end = source.indexOf("bool TryUnlockContainerForLooting(", start);
		expect(end).toBeGreaterThan(start);
		const predicate = code(source.slice(start, end));
		expect(predicate).not.toContain("TryRemoveItemsSafe");
		expect(predicate).not.toContain("TrySetReferenceUnlockedSafe");
		// The gate skips a container without charging the budgets, so the predicate has to be
		// exactly the unlock path's rule: a pin total the unlock would reject (pins pooled across
		// the player and the workshop) or a free unlock reported as unpayable must not get past.
		expect(predicate).toBe(
			[
				"bool CanUnlockContainerForLootingNow( TESObjectREFR* ref, TESObjectREFR* playerRef, TESObjectREFR* workshopRef, TESForm* bobbyPinForm,",
				"BGSPerk* locksmith01, BGSPerk* locksmith02, BGSPerk* locksmith03, BGSPerk* locksmith04, bool unlockLockedContainer, recent_loot::SkipReason& reason) {",
				"reason = recent_loot::SkipReason::locked;",
				"auto* player = playerRef ? playerRef->As<Actor>() : nullptr;",
				"REFR_LOCK* lock = nullptr;",
				"const auto consumeCount = GetUnlockBobbyPinCost( ref, player, locksmith01, locksmith02, locksmith03, locksmith04, unlockLockedContainer, lock);",
				"if (consumeCount < 0) { return false; }",
				"if (consumeCount == 0) { return true; }",
				"auto* bobbyPin = bobbyPinForm ? bobbyPinForm->As<TESBoundObject>() : nullptr;",
				"bool countsKnown = false;",
				"if (FindBobbyPinSource(playerRef, workshopRef, bobbyPin, consumeCount, &countsKnown)) return true;",
				"if (countsKnown) reason = recent_loot::SkipReason::pins;",
				"return false;",
				"}",
			].join(" "),
		);
		const selection = code(source.slice(source.indexOf("TESObjectREFR* FindBobbyPinSource("), start));
		expect(selection).toContain(
			"if (!bobbyPin) { return nullptr; } if (countsKnown) *countsKnown = playerRef != nullptr; for (auto* source : { playerRef, workshopRef }) { std::int32_t count = 0; if (!source) continue; if (!TryGetReferenceItemCountSafe(source, bobbyPin, count)) { if (countsKnown) *countsKnown = false; continue; } if (count >= consumeCount) { return source; } } return nullptr;",
		);
		expect(selection).not.toMatch(/TryRemoveItemsSafe|TrySetReferenceUnlockedSafe/);
		const unlock = code(source.slice(end));
		expect(unlock).toContain(
			"auto* source = FindBobbyPinSource(playerRef, workshopRef, pin, consumeCount); if (!source || !TryRemoveItemsSafe(source, pin, consumeCount)) { return false; } } return TrySetReferenceUnlockedSafe(ref, lock);",
		);
		expect(unlock.match(/TryRemoveItemsSafe/g)).toHaveLength(1);
		expect(unlock.match(/TrySetReferenceUnlockedSafe/g)).toHaveLength(1);
	});

	it("applies the quest-item test to fusion cores and trigger-linked ammo, then still loots eligible ones by activation", () => {
		const validation = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_validation.cpp"));
		const validObject = validation.slice(validation.indexOf("bool IsValidObject("), validation.indexOf("bool IsAllowedUniqueItem("));
		expect(validObject).toContain(
			"if (IsQuestItem(ref->extraList.get()) && !MatchesAnyCached(form, injection_data::include_quest_item, matchCache)) { if (matchCache) matchCache->skipSource.Record(form, recent_loot::SkipReason::quest); return false; }",
		);
		const diagnostics = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_diagnostics.cpp"));
		expect(diagnostics).toContain(
			"if (ref->extraList && formType != ENUM_FORM_ID::kCONT && formType != ENUM_FORM_ID::kNPC_ && IsQuestItem(ref->extraList.get()) && !MatchesAnyCached(baseForm, injection_data::include_quest_item, &matchCache)) { return \"requires_include_quest_item\"; }",
		);
		for (const source of [validObject, diagnostics]) {
			expect(source).not.toContain("IsDeferredActivationAmmoCandidate(");
		}

		const looting = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp"));
		expect(
			looting.match(/deferred \? TryLootDeferredActivationAmmoReference\(ref, dest, player, playPickupSound, &capacity, historyEpoch\) : TryLootWorldReference\(ref, dest, player, playPickupSound, &capacity, historyEpoch\)/g),
		).toHaveLength(2);
	});

	it("recognizes built containers by the workshop item link, not by the keyword of the workbench itself", () => {
		const cache = code(readWorkspaceFile("commonlibf4-plugin/src/form_cache.cpp"));
		expect(cache).toContain('keyword::workshopItem = dh->LookupForm<RE::BGSKeyword>(0x54BA6, "Fallout4.esm"sv);');
		expect(cache).toContain('keyword::workshop = dh->LookupForm<RE::BGSKeyword>(0x54BA7, "Fallout4.esm"sv);');
		const validation = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_validation.cpp"));
		const linked = validation.slice(validation.indexOf("bool IsLinkedToWorkshop("), validation.indexOf("bool IsLootableObject("));
		expect(linked).toContain("BGSKeyword* workshopKw = keyword::workshopItem;");
		expect(linked).toContain("ref->GetLinkedRef(workshopKw)");
		expect(validation).toContain("if (HasKeyword(form, keyword::workshop)) { return false; }");
		expect(validation).toContain("if (IsLinkedToWorkshop(ref)) { return false; }");
	});

	it("never loots containers that use the invisible editor marker model", () => {
		const containers = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_containers.cpp"));
		const helpers = containers.slice(containers.indexOf("static bool IsSamePath("));
		// Case and slash direction are folded on both sides, and a leading Meshes folder is optional.
		expect(helpers).toContain("if (ch == '/') return '\\\\'; return ch >= 'A' && ch <= 'Z' ? static_cast<char>(ch - 'A' + 'a') : ch;");
		expect(helpers).toContain("return std::ranges::equal(lhs, rhs, {}, normalize, normalize);");
		expect(helpers).toContain('constexpr std::string_view root = "Meshes\\\\";');
		expect(helpers).toContain("if (IsSamePath(path.substr(0, root.size()), root)) { path.remove_prefix(root.size()); }");
		expect(helpers).toContain('return IsSamePath(path, "Markers\\\\EditorMarkers\\\\ContainerMarker.nif");');

		const validation = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_validation.cpp"));
		const lootableForm = validation.slice(validation.indexOf("bool IsLootableForm("), validation.indexOf("bool TryIsLootableFormSafe("));
		expect(lootableForm).toContain("if (IsInvisibleContainerForm(form)) { return false; }");
		const looting = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp"));
		expect(looting.match(/TryIsLootableFormSafe\(/g)).toHaveLength(2);
		// Container editor IDs are not kept at runtime, so a rule based on them never matches.
		expect(containers + validation).not.toMatch(/EditorID/);
	});

	it("skips references without 3D, except actors, before any costlier reference check", () => {
		const validation = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_validation.cpp"));
		const validObject = validation.slice(validation.indexOf("bool IsValidObject("), validation.indexOf("bool IsAllowedUniqueItem("));
		const loaded = validObject.indexOf("if (formType != ENUM_FORM_ID::kNPC_ && !ref->Get3D()) { return false; }");
		expect(loaded).toBeGreaterThanOrEqual(0);
		for (const later of ["Workshop::GetPlacementItem()", "TryHasReferenceKeywordSafe(", "if (!ref->extraList)", "return true;"]) {
			expect(validObject.indexOf(later), later).toBeGreaterThan(loaded);
		}
		const looting = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp"));
		expect(looting.match(/TryIsValidObjectSafe\(/g)).toHaveLength(2);
	});

	it("skips everything but plants that the player would steal, before scanning, unlocking or spending pins", () => {
		const validation = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_validation.cpp"));
		const lootable = validation.slice(validation.indexOf("bool IsLootableObject("), validation.indexOf("bool TryIsValidObjectSafe("));
		const living = lootable.indexOf("if (formType == ENUM_FORM_ID::kNPC_ && !IsDeadForLooting(ref)) { return false; }");
		const stealing = lootable.indexOf(
			"if (formType != ENUM_FORM_ID::kFLOR) { auto* player = PlayerCharacter::GetSingleton(); if (!player || !ref->IsAnOwner(player, true, false)) { return false; } }",
		);
		expect(living).toBeGreaterThanOrEqual(0);
		expect(stealing).toBeGreaterThan(living);
		for (const later of ["HasLootableItem(", "TryGetEquipmentDataSafe(", "return true;"]) {
			expect(lootable.indexOf(later), later).toBeGreaterThan(stealing);
		}

		const looting = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp"));
		const find = looting.indexOf("FindNearbyReferencesWithFormTypeImpl(");
		const legacy = looting.indexOf("std::int32_t LootNearbyReferences(");
		const enabled = looting.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences(");
		// The legacy pass unlocks only references that the shared search already admitted.
		expect(looting.slice(find, legacy)).toContain("TryIsLootableObjectSafe(");
		expect(looting.slice(legacy, enabled)).toContain("auto refs = FindNearbyReferencesWithFormTypeImpl(player, formType, false);");
		const pass = looting.slice(enabled);
		expect(pass.indexOf("TryIsLootableObjectSafe(")).toBeGreaterThanOrEqual(0);
		expect(pass.indexOf("TryUnlockContainerForLooting(")).toBeGreaterThan(pass.indexOf("TryIsLootableObjectSafe("));
	});

	it("does not account unverified deferred ammo as delivered to a non-player destination", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_loot_actions.cpp");
		const start = source.indexOf("bool TryLootDeferredActivationAmmoReference(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start, source.indexOf("bool TryLootActivationReference(", start));
		const skippedRelay = body.slice(
			body.indexOf("if (movedCount > 0 && dest != player && !observedPlayerDelta)"),
			body.indexOf("if (movedCount > 0 && dest != player && observedPlayerDelta)"),
		);
		expect(skippedRelay).toContain("movedCount = 0;");
		expect(body.indexOf("movedCount = 0;", body.indexOf("deferred_activation_relay_skipped"))).toBeLessThan(
			body.indexOf("if (movedCount > 0 && capacity)"),
		);
	});

	it("plays the deferred ammo cue only after the player-side delta probe", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_loot_actions.cpp");
		const start = source.indexOf("bool TryLootDeferredActivationAmmoReference(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start, source.indexOf("bool TryLootActivationReference(", start));
		// The cue must sit behind the verification, not behind the bare `activated`
		// check: an activation the engine accepts without depositing anything would
		// otherwise sound like a pickup.
		expect(body).toContain("if (playPickupSound && (observedPlayerDelta || !gotPlayerBefore || !gotPlayerAfter))");
		expect(body.indexOf("PlayPickUpSound")).toBeGreaterThan(
			body.indexOf("const bool gotPlayerAfter = TryGetReferenceItemCountSafe(player, object, playerAfter);"),
		);
	});

	it("joins the owning faction and never moves the lid of a container that would still be stealing", () => {
		// Activating a container its owner does not share with the helper NPC faults inside the
		// game while it holds its global activation lock, which freezes the game for good.
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_loot_actions.cpp");
		const body = code(source.slice(source.indexOf("void PlayContainerAnimation(")));
		const ownerCheck = "if (!ref->IsAnOwner(activatorActor, true, false))";
		const joined = body.indexOf("AddToFaction(activatorActor, faction);");
		const rechecked = body.lastIndexOf(ownerCheck);
		const activated = body.indexOf("(void)TryActivateRefSafe(ref, activator, true);");
		expect(body.split(ownerCheck)).toHaveLength(3);
		expect(body.indexOf(ownerCheck)).toBeLessThan(joined);
		expect(joined).toBeLessThan(rechecked);
		expect(rechecked).toBeLessThan(activated);
		expect(body.slice(rechecked, activated)).toContain("return;");

		// The lid is the only activation with default processing, so no caller may bypass the check.
		const looting = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp"));
		expect(looting).not.toContain("TryActivateRefSafe(");
		expect(code(source).match(/TryActivateRefSafe\([^)]*, true\)/g)).toHaveLength(1);
	});

	it("moves a container lid only in the player's sight, without making the looting depend on it", () => {
		const source = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_loot_actions.cpp"));
		const sight = source.slice(source.indexOf("bool CanPlayerSee("), source.indexOf("void PlayContainerAnimation("));
		expect(sight).toContain("using HasLOSToTargetFn = bool (*)(PlayerCharacter*, TESObjectREFR*, bool*);");
		expect(sight).toContain("hasLOSToTarget{ REL::ID(2233004) };");
		// The engine call holds the physics lock, so a recovered fault would never release it.
		expect(sight).toContain("return player && hasLOSToTarget(player, ref, &inView);");
		expect(sight).not.toMatch(/TryReadEngineData|ExecuteSehCallSafe|__try/);

		const body = source.slice(source.indexOf("void PlayContainerAnimation("));
		const candidate = body.indexOf("!IsContainerAnimationCandidate(ref)");
		const seen = body.search(/if \(!CanPlayerSee\(ref\)\) \{ (?:(?!return;).)*return; \}/);
		expect(candidate).toBeGreaterThanOrEqual(0);
		expect(seen).toBeGreaterThan(candidate);
		expect(body.indexOf("IsAnOwner(")).toBeGreaterThan(seen);
		expect(body.indexOf("AddToFaction(")).toBeGreaterThan(seen);
		expect(source.match(/CanPlayerSee\(/g)).toHaveLength(2);

		const looting = code(readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp"));
		expect(looting).not.toContain("CanPlayerSee(");
		// Both passes have already moved the items when the lid is considered.
		expect(looting).toContain("if (moved > 0) { ++successfulObjects; movedStacks += moved; if (playContainerAnimation) { PlayContainerAnimation(ref, activator); } }");
		expect(looting).toContain("successful = movedStacks > 0; if (successful && playContainerAnimation) { PlayContainerAnimation(ref, activator); }");
	});

	it("gates the flora activation cue on the produce probe and keeps the plain-activator yield assumed", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_loot_actions.cpp");
		const start = source.indexOf("bool TryLootActivationReference(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start, source.indexOf("inline constexpr float kNearbyContainerTrapProbeRadius", start));
		// The produce probe must not be gated on a caller wanting capacity or
		// notification data; it is the only evidence a flora activation yielded.
		expect(body).toContain("expectedItem && TryGetReferenceItemCountSafe(actionRef, expectedItem, afterCount);");
		expect(body).not.toContain("(capacity || notifyMovedItems) &&");
		// FLOR is the only synchronously verifiable case (the engine adds
		// TESFlora::produceItem inside the activation call), so only the produce
		// branch may decide a yield.
		expect(body).toContain(
			"activationYielded ? ActivationOutcome::kYielded : ActivationOutcome::kActivatedNoYield);",
		);
		// A plain activator delivers from an OnActivate script the VM dispatches
		// asynchronously, so it must reach the cue and the return with the yield still
		// assumed. Flipping this default silences every legitimate activator pickup
		// (harvestable eggs, caps stashes, noodle cups) and undercounts successes. No
		// later pass resolves it either, which is why the caller counts the attempt
		// instead of waiting for evidence that cannot arrive.
		expect(body).toContain("bool activationYielded = true;");
		expect(body).toContain("reportOutcome(ActivationOutcome::kAttemptedUnobservable);");
		// Re-introducing a synchronous probe for plain activators is the exact defect
		// this design replaced: nothing readable here can observe an asynchronous
		// delivery, so any such probe classifies real pickups as no-yield.
		expect(body).not.toContain("TryGetDestinationInventoryEntryCountSafe");
		expect(body).not.toContain("TryIsActivationReferenceConsumedSafe");
		expect(body).toContain("if (playPickupSound && activationYielded)");
		expect(body.indexOf("PlayPickUpSound")).toBeGreaterThan(body.indexOf("bool activationYielded = true;"));
		// The function must report the yield, not an unconditional success, so a flora
		// activation the engine accepted without producing stops counting as a looted
		// object.
		expect(body).toContain("return activationYielded;");
		expect(body).not.toContain("return true;");
		// Every gate ahead of the activation has to report "not attempted", so a
		// destination or settings failure never reaches attempt accounting.
		expect(body).toContain("reportOutcome(ActivationOutcome::kNotAttempted);");
		expect(body.indexOf("reportOutcome(ActivationOutcome::kNotAttempted);")).toBeLessThan(
			body.indexOf("reason=no_produce_item"),
		);
	});

	it("classifies the activation policy by the produce item rather than the form type", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_loot_actions.cpp");
		const start = source.indexOf("ActivationPolicy GetActivationPolicy(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start, source.indexOf("bool TryLootActivationReference(", start));
		// The produce probe is the only observable yield, so a FLOR base without a
		// produce item is exactly as unobservable as a plain activator and has to be
		// classified with it. Keying the policy on the form type instead would hand such
		// a reference three activations it can never justify.
		expect(body).toContain("flora && flora->produceItem");
		expect(body).toContain("? ActivationPolicy::kFloraProbe");
		expect(body).toContain(": ActivationPolicy::kPlainActivator;");
		expect(code(body)).toContain(
			"return flora && flora->produceItem ? ActivationPolicy::kFloraProbe : ActivationPolicy::kPlainActivator;",
		);

		// The classifier and the activation have to resolve the produce item the same
		// way, and the failure worth catching is the disagreement itself rather than
		// either site in isolation. If TryLootActivationReference stops deriving
		// expectedItem from the base form, every assertion about the classifier still
		// passes while the collection loop grants a plant three flora attempts and then
		// runs the unobservable plain path against it. So pin the shared resolution in
		// both bodies and the derivation that has to follow it.
		const floraResolution = "auto* flora = baseObject ? baseObject->As<TESFlora>() : nullptr;";
		expect(body).toContain(floraResolution);
		const activationStart = source.indexOf("bool TryLootActivationReference(");
		expect(activationStart).toBeGreaterThanOrEqual(0);
		const activationBody = source.slice(
			activationStart,
			source.indexOf("inline constexpr float kNearbyContainerTrapProbeRadius", activationStart),
		);
		expect(activationBody).toContain(floraResolution);
		expect(activationBody).toContain("expectedItem = flora ? flora->produceItem : nullptr;");
	});

	it("keeps activation attempt accounting bounded, identity-checked and free of settle machinery", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
		const header = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_internal.h");
		expect(source).toContain("std::unordered_map<std::uint64_t, ActivationAttemptEntry> activationAttempts");
		// Unlike the world-reference marker this one must expire, so a plant that
		// legitimately respawns mid-session is looted again.
		expect(source).toContain("CleanupStaleActivationAttemptsLocked");
		expect(source).toContain("kActivationAttemptCleanupMaxPerPass");
		expect(header).toContain("bool IsActivationHeld(const RE::TESObjectREFR* ref, ActivationPolicy policy);");
		expect(header).toContain("bool RecordActivationAttempt(RE::TESObjectREFR* ref, ActivationPolicy policy);");
		expect(header).toContain("void ClearActivationAttempts(RE::TESObjectREFR* ref);");

		// The cross-pass settle machinery is gone on purpose. ActivationOutcome::kYielded
		// is unreachable without a TESFlora produce item, so for a plain activator
		// "the collector handed the reference back" was never evidence of a missing
		// delivery and the entry could only ever ratchet upwards.
		for (const removed of [
			"awaitingEvidencePassId",
			"BeginActivationYieldPass",
			"MarkActivationAwaitingYieldEvidence",
			"SettleActivationYieldEvidence",
			// A retry token is what let a gate rejection later in the same pass consume
			// the retry the query had just granted, without activating anything.
			"retryGranted",
		]) {
			expect(source).not.toContain(removed);
			expect(header).not.toContain(removed);
		}

		const holdStart = source.indexOf("bool IsActivationHeld(");
		expect(holdStart).toBeGreaterThanOrEqual(0);
		const hold = source.slice(holdStart, source.indexOf("bool RecordActivationAttempt(", holdStart));
		// The hold query must stay a pure read. A query that mutated the entry is the
		// defect this replaced: it handed back a retry, moved updatedAt and dropped the
		// count, all before any of the validity gates or the capacity gate had had their
		// say, so a pass that never activated anything could still burn the retry.
		// Binding the map through a const reference is what makes the compiler agree.
		expect(hold).toContain("const auto& attempts = activationAttempts;");
		expect(hold).toContain("const auto it = attempts.find(key);");
		expect(hold).not.toMatch(/it->second\.[A-Za-z]+\s*=[^=]/);
		expect(hold).not.toContain("= now;");
		expect(hold).not.toContain("activationAttempts.erase");
		expect(hold).not.toContain("attempts.erase");
		// Recycled handles must not inherit another reference's history.
		expect(hold).toContain("if (it->second.formID != formId)");
		// The hold is a level and not an edge: at or above the policy limit, and still
		// inside the interval the recorded backoff level asks for.
		expect(hold).toContain("if (it->second.attempts < GetActivationAttemptLimit(policy))");
		expect(hold).toContain(
			"return (now - it->second.updatedAt) < GetActivationHold(policy, it->second.backoffLevel);",
		);
		// The pins above name `it->second` and `= now;`, and a write through any other
		// accessor sidesteps both of them: `activationAttempts.at(key).updatedAt =
		// Clock::now();` satisfies every one of them and still moves the entry forward on
		// a read. Pin the shape instead. The mutable map may be named exactly once in the
		// whole body, on the const binding, and nothing in the body may assign to a member
		// of anything at all.
		const holdCode = code(hold);
		expect(holdCode.split("activationAttempts").length - 1).toBe(1);
		expect(holdCode).toContain("const auto& attempts = activationAttempts;");
		expect(holdCode).not.toMatch(/\.[A-Za-z_][A-Za-z0-9_]*\s*=[^=]/);
		expect(holdCode).not.toMatch(/->[A-Za-z_][A-Za-z0-9_]*\s*=[^=]/);

		const resetStart = source.indexOf("void ResetTransientState()");
		expect(resetStart).toBeGreaterThanOrEqual(0);
		const reset = source.slice(resetStart);
		expect(reset).toContain("activationAttempts.clear();");
		expect(reset).toContain("lastActivationAttemptCleanupAt = {};");
	});

	it("gives a plain activator exactly one attempt and a bounded, escalating hold", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
		// One attempt, not a strike count. Every base form on the shipped
		// /include/activator list delivers its whole payload inside the first accepted
		// OnActivate, so a second activation can only add nothing or, for the one
		// unguarded entry, duplicate the item. Restoring a multi-attempt plain-activator
		// path also restores the regression this replaced, where an egg that really did
		// deliver was re-activated until it collected enough strikes to go silent.
		expect(source).toContain("inline constexpr std::uint32_t kPlainActivationAttemptLimit = 1;");
		expect(source).toContain("inline constexpr std::uint32_t kFloraActivationAttemptLimit = 3;");
		const limitStart = source.indexOf("std::uint32_t GetActivationAttemptLimit(");
		expect(limitStart).toBeGreaterThanOrEqual(0);
		const limit = source.slice(limitStart, source.indexOf("std::chrono::seconds GetActivationHold(", limitStart));
		expect(limit).toContain("policy == ActivationPolicy::kFloraProbe");
		expect(limit).toContain("? kFloraActivationAttemptLimit");
		expect(limit).toContain(": kPlainActivationAttemptLimit;");
		// The selector has to stay a single discriminator. Widening it to
		// `policy == kFloraProbe || policy == kPlainActivator` hands every plain activator
		// the flora limit of three while kPlainActivationAttemptLimit still reads 1 and
		// both branch arms still appear, so pinning the constant and the arms separately
		// proves nothing about what the function returns. Pin the whole function: it is
		// one expression and every token of it is load-bearing.
		expect(code(limit)).toBe(
			"std::uint32_t GetActivationAttemptLimit(ActivationPolicy policy) { return policy == ActivationPolicy::kFloraProbe ? kFloraActivationAttemptLimit : kPlainActivationAttemptLimit; }",
		);

		// The plain-activator base has to sit far above the 10s maximum pass interval and
		// far above any plausible Papyrus dispatch latency, and the ceiling has to stay a
		// ceiling: an unbounded doubling would strand a reference that becomes lootable
		// again for the rest of the session, while dropping the clamp altogether lets the
		// wait grow without limit.
		expect(source).toContain("inline constexpr auto kPlainActivationHold = std::chrono::seconds(300);");
		expect(source).toContain("inline constexpr auto kPlainActivationHoldMax = std::chrono::minutes(30);");
		// FLOR is unchanged: its produce probe is real evidence, so it keeps the shorter
		// three-strike policy.
		expect(source).toContain("inline constexpr auto kFloraActivationHold = std::chrono::seconds(45);");
		expect(source).toContain("inline constexpr auto kFloraActivationHoldMax = std::chrono::minutes(10);");
		const holdFnStart = source.indexOf("std::chrono::seconds GetActivationHold(");
		expect(holdFnStart).toBeGreaterThanOrEqual(0);
		const holdFn = source.slice(
			holdFnStart,
			source.indexOf("std::uint64_t GetRecentlyLootedWorldRefKey(", holdFnStart),
		);
		expect(holdFn).toContain("(std::int64_t{ 1 } << level)");
		expect(holdFn).toContain("floraProbe ? kFloraActivationHoldMax : kPlainActivationHoldMax");
		expect(holdFn).toContain("return scaled < ceiling ? scaled : ceiling;");
		expect(holdFn).toContain("kActivationBackoffLevelMax");
		// Every constant and the clamp itself can stay exactly as pinned above while the
		// ceiling is scaled after the duration cast (`... : kPlainActivationHoldMax) * 48`),
		// which restores the effectively unbounded hold this design replaced. The
		// function is the whole computation, so pin the whole computation.
		expect(code(holdFn)).toBe(
			"std::chrono::seconds GetActivationHold(ActivationPolicy policy, std::uint32_t backoffLevel) { const auto level = backoffLevel < kActivationBackoffLevelMax ? backoffLevel : kActivationBackoffLevelMax; const bool floraProbe = policy == ActivationPolicy::kFloraProbe; const auto scaled = (floraProbe ? kFloraActivationHold : kPlainActivationHold) * (std::int64_t{ 1 } << level); const auto ceiling = std::chrono::duration_cast<std::chrono::seconds>( floraProbe ? kFloraActivationHoldMax : kPlainActivationHoldMax); return scaled < ceiling ? scaled : ceiling; }",
		);
		// The stale timeout must outlast the longest hold of either policy, or an entry
		// sitting out its maximum backoff is culled mid-hold and handed back the full
		// per-pass activation rate, which defeats the backoff entirely.
		expect(source).toContain("inline constexpr auto kActivationAttemptStaleTimeout = std::chrono::minutes(60);");
	});

	it("counts one attempt, re-arms after an expired hold, and clears only on an observed yield", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
		const recordStart = source.indexOf("bool RecordActivationAttempt(");
		expect(recordStart).toBeGreaterThanOrEqual(0);
		const record = source.slice(recordStart, source.indexOf("void ClearActivationAttempts(", recordStart));
		// A recycled key must not inherit another reference's attempts; GetOrCreate
		// resets the entry when the formID no longer matches.
		expect(record).toContain("auto& entry = GetOrCreateActivationAttemptEntryLocked(key, formId);");
		// The counter must actually advance and saturate at the limit, or the hold can
		// never arm and the whole gate is dead code.
		expect(record).toContain("if (entry.attempts < limit)");
		expect(record).toContain("++entry.attempts;");
		expect(record).toContain("entry.updatedAt = now;");
		expect(record).toContain("held = entry.attempts >= limit;");
		// Re-arm only for an attempt made after the previous hold had actually expired.
		// Without the elapsed check every recorded attempt would escalate, and without
		// the escalation a dead reference keeps costing one activation per base hold
		// forever, which with nearest-first ordering starves the loot behind it.
		expect(record).toContain("(now - entry.updatedAt) >= GetActivationHold(policy, entry.backoffLevel))");
		expect(record).toContain("? entry.backoffLevel + 1");
		expect(record).toContain("event=activation_attempt_recorded");
		// Both conjuncts, in one expression. Dropping `entry.attempts >= limit` leaves the
		// elapsed check pinned above intact while every single recorded attempt escalates
		// the backoff, so a flora entry is sitting out the ten-minute ceiling before it
		// has even spent its three attempts.
		expect(code(record)).toContain(
			"if (entry.attempts >= limit && (now - entry.updatedAt) >= GetActivationHold(policy, entry.backoffLevel))",
		);

		const clearStart = source.indexOf("void ClearActivationAttempts(");
		expect(clearStart).toBeGreaterThan(recordStart);
		const clear = source.slice(clearStart, source.indexOf("bool IsPapyrusObjectHandleAvailable(", clearStart));
		// An observed yield drops the entry outright, backoff level included. Without the
		// erase a reference that starts producing again stays held until the stale sweep.
		// The erase is identity-checked like every other operation on this map: handle
		// keys are recycled, so erasing by key alone lets one reference's yield hand a
		// different reference's entry back the full per-pass activation rate.
		expect(code(clear)).toContain(
			"const auto it = activationAttempts.find(key); if (it != activationAttempts.end() && it->second.formID == formId) { activationAttempts.erase(it); }",
		);
		// ...and the identity has to be read off the reference before the lock is taken. A
		// fault inside the guard's scope never runs the guard's destructor under /EHsc,
		// which leaves the activation map locked for the rest of the session.
		expect(clear).toContain("const auto formId = ref->formID;");
		expect(clear.indexOf("const auto formId = ref->formID;")).toBeLessThan(
			clear.indexOf("std::lock_guard<std::mutex> guard(activationAttemptLock);"),
		);
	});

	it("bounds the activation attempt map by examined entries and a hard ceiling", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
		const cleanupStart = source.indexOf("std::size_t CleanupStaleActivationAttemptsLocked(");
		expect(cleanupStart).toBeGreaterThanOrEqual(0);
		const cleanup = source.slice(
			cleanupStart,
			source.indexOf("void EvictOldestActivationAttemptsLocked(", cleanupStart),
		);
		// The per-pass bound must count entries EXAMINED, not only entries removed: a
		// map full of young entries would otherwise be walked in full under the lock on
		// every pass and never shrink.
		expect(cleanup).toContain("++examinedCount;");
		expect(cleanup).toContain("examinedCount < kActivationAttemptCleanupMaxPerPassExamined");
		expect(cleanup).toContain("visitedBuckets < kActivationAttemptCleanupMaxPerPassBuckets");
		// ...and the walk must resume where the previous pass stopped, or everything
		// past the first bounded slice is never examined at all.
		expect(cleanup).toContain("activationAttemptCleanupBucket = (bucket + 1) % bucketCount;");

		// An age-based expiry cannot bound the map on its own, so back it with a hard
		// entry ceiling that evicts the least recently updated entry.
		expect(source).toContain("inline constexpr std::size_t kActivationAttemptMaxEntries = 512;");
		const evictStart = source.indexOf("void EvictOldestActivationAttemptsLocked(");
		const evict = source.slice(
			evictStart,
			source.indexOf("ActivationAttemptEntry& GetOrCreateActivationAttemptEntryLocked(", evictStart),
		);
		expect(evict).toContain("while (activationAttempts.size() >= kActivationAttemptMaxEntries)");
		expect(evict).toContain("it->second.updatedAt < oldest->second.updatedAt");
		expect(evict).toContain("activationAttempts.erase(oldest);");
	});

	it("holds only activation refs and counts an attempt only when one was actually made", () => {
		const source = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_nearby_looting.cpp");
		const start = source.indexOf("std::vector<std::int32_t> LootNearbyEnabledReferences(");
		expect(start).toBeGreaterThanOrEqual(0);
		const body = source.slice(start);
		// The world-reference suppression stays type-gated as before; the activation
		// hold is a separate gate for ACTI/FLOR only.
		expect(body).toContain("UsesWorldReferenceTransfer(actualFormType) && IsRecentlyLootedWorldRef(ref)");
		expect(body).toContain("auto activationPolicy = ActivationPolicy::kPlainActivator;");
		expect(body).toContain("IsActivationHeld(ref, activationPolicy)");
		// Arming the hold is not the same event as skipping a held reference, and a plain
		// activator arms on its first attempt, so this line rides along with ordinary
		// successful pickups. It must not read as a suppression.
		expect(body).toContain("event=activation_hold_armed reason=attempt_limit");
		expect(body).not.toContain("event=activation_held ");
		// The pure hold query has to stay ahead of the activation and ahead of
		// markProcessed, so a held reference pays neither the gate cost nor a slot of the
		// object and category budget.
		expect(body.indexOf("IsActivationHeld(ref, activationPolicy)")).toBeLessThan(
			body.indexOf("successful = TryLootActivationReference("),
		);
		expect(body.indexOf("IsActivationHeld(ref, activationPolicy)")).toBeLessThan(
			body.indexOf("auto markProcessed = [&]()"),
		);

		// The hold gate must carry the form-type conjunct itself. Without it the gate
		// leaks onto containers, actors and world refs.
		const holdGate = body.slice(
			body.indexOf("if (actualFormType == ENUM_FORM_ID::kACTI || actualFormType == ENUM_FORM_ID::kFLOR)"),
			body.indexOf("bool validForm = false;"),
		);
		expect(holdGate).toContain(
			"if (actualFormType == ENUM_FORM_ID::kACTI || actualFormType == ENUM_FORM_ID::kFLOR)",
		);
		expect(code(holdGate)).toContain("if (capacity.enabled && activationPolicy == ActivationPolicy::kPlainActivator) { continue; }");
		expect(holdGate).toContain("activationPolicy = GetActivationPolicy(baseForm);");
		expect(holdGate).toContain("IsActivationHeld(ref, activationPolicy)");
		// The gate has to skip the reference, not merely ask about it. Deleting the
		// `continue` leaves every string and every ordering above true and activates held
		// references anyway, so pin the query together with the branch it controls.
		expect(code(holdGate)).toContain(
			"activationPolicy = GetActivationPolicy(baseForm); if (IsActivationHeld(ref, activationPolicy)) { continue; }",
		);

		// The admission check is not enough on its own. The MCM's forced call and the
		// timer-driven pass are not serialised, so a second pass can read the hold as
		// clear, stall, and activate after the first pass has already activated and armed
		// it - and TrapFloraThistle has no script-side guard at all, so a second
		// activation that lands before its destroyed flag does duplicates the item. The
		// per-object lock is what orders the two passes, so the hold is read again inside
		// it, immediately before the activation.
		const lockedBranch = body.slice(
			body.indexOf("if (!TryLockObject(ref))"),
			body.indexOf("else if (UsesWorldReferenceTransfer(actualFormType))"),
		);
		expect(code(lockedBranch)).toContain(
			"else if (actualFormType == ENUM_FORM_ID::kACTI || actualFormType == ENUM_FORM_ID::kFLOR) { if (IsActivationHeld(ref, activationPolicy)) { continue; } auto activationOutcome = ActivationOutcome::kNotAttempted;",
		);
		// ...and that re-read only orders anything if the other pass records its attempt
		// while it still holds the same object lock, so the record has to sit inside the
		// release guard's scope.
		const releaseGuardAt = body.indexOf("} releaseGuard{ ref->formID };");
		expect(releaseGuardAt).toBeGreaterThan(body.indexOf("if (!TryLockObject(ref))"));
		expect(body.indexOf("RecordActivationAttempt(ref, activationPolicy)")).toBeGreaterThan(releaseGuardAt);
		// Nothing here may settle, mark or stamp a pass any more: the collector handing a
		// plain activator back was never evidence about that reference.
		for (const removed of [
			"BeginActivationYieldPass",
			"MarkActivationAwaitingYieldEvidence",
			"SettleActivationYieldEvidence",
			"RecordActivationYieldOutcome",
			"IsSuppressedNoYieldActivationRef",
		]) {
			expect(source).not.toContain(removed);
		}

		const activationBranch = body.slice(
			body.indexOf("auto activationOutcome = ActivationOutcome::kNotAttempted;"),
			body.indexOf("else if (UsesWorldReferenceTransfer(actualFormType))"),
		);
		// An observed produce delivery is the only thing that clears the history.
		expect(activationBranch).toContain("if (activationOutcome == ActivationOutcome::kYielded)");
		expect(activationBranch).toContain("ClearActivationAttempts(ref);");
		// Attempt accounting must skip the pre-activation gate rejections. Dropping this
		// guard arms the hold on a capacity-rejected plant, and with a one-attempt policy
		// that silences the reference for the whole hold even though nothing was ever
		// activated.
		expect(activationBranch).toContain("else if (activationOutcome != ActivationOutcome::kNotAttempted)");
		expect(activationBranch).toContain("if (RecordActivationAttempt(ref, activationPolicy))");
		expect(activationBranch.indexOf("RecordActivationAttempt(ref, activationPolicy)")).toBeGreaterThan(
			activationBranch.indexOf("else if (activationOutcome != ActivationOutcome::kNotAttempted)"),
		);
		// The condition has to still govern the block. A stray semicolon after it
		// (`...kNotAttempted);`) keeps every string and every ordering above true while
		// making the recording unconditional, which is exactly the case the guard exists
		// to exclude. Pin the condition and the block it opens as one expression.
		expect(code(activationBranch)).toContain(
			"else if (activationOutcome != ActivationOutcome::kNotAttempted) { if (RecordActivationAttempt(ref, activationPolicy)) {",
		);
	});
});
