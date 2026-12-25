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

function extractCppFunction(source: string, signature: string): string {
	const start = source.indexOf(signature);
	expect(start, `missing C++ function ${signature}`).toBeGreaterThanOrEqual(0);

	const braceStart = source.indexOf("{", start);
	expect(braceStart, `missing C++ function body for ${signature}`).toBeGreaterThanOrEqual(0);

	let depth = 0;
	for (let index = braceStart; index < source.length; index += 1) {
		const char = source[index];
		if (char === "{") {
			depth += 1;
		} else if (char === "}") {
			depth -= 1;
			if (depth === 0) {
				return source.slice(braceStart + 1, index);
			}
		}
	}

	throw new Error(`unterminated C++ function ${signature}`);
}

function extractEnclosingBlock(source: string, anchor: string): string {
	const anchorIndex = source.indexOf(anchor);
	expect(anchorIndex, `missing block anchor ${anchor}`).toBeGreaterThanOrEqual(0);

	const braceStart = source.lastIndexOf("{", anchorIndex);
	expect(braceStart, `missing opening brace before ${anchor}`).toBeGreaterThanOrEqual(0);

	let depth = 0;
	for (let index = braceStart; index < source.length; index += 1) {
		const char = source[index];
		if (char === "{") {
			depth += 1;
		} else if (char === "}") {
			depth -= 1;
			if (depth === 0) {
				return source.slice(braceStart + 1, index);
			}
		}
	}

	throw new Error(`unterminated block around ${anchor}`);
}

// Body of the block a statement header such as `if (x)` owns. Only whitespace may sit
// between the header and its `{`, so an empty guard followed by a bare block cannot
// pass for the guard's own body.
function extractOwnedBlock(source: string, headerEnd: number, header: string): string {
	const braceStart = source.indexOf("{", headerEnd);
	expect(braceStart, `missing opening brace after ${header}`).toBeGreaterThanOrEqual(0);
	expect(source.slice(headerEnd, braceStart).trim(), `${header} must open its own block`).toBe("");

	let depth = 0;
	for (let index = braceStart; index < source.length; index += 1) {
		const char = source[index];
		if (char === "{") {
			depth += 1;
		} else if (char === "}") {
			depth -= 1;
			if (depth === 0) {
				return source.slice(braceStart + 1, index);
			}
		}
	}

	throw new Error(`unterminated block after ${header}`);
}

// Papyrus statements with comments and blank lines dropped, so a mutation cannot
// hide in a comment and "somewhere in the body" is never good enough to pass.
function papyrusStatements(body: string): string[] {
	return body
		.split(/\r?\n/)
		.map((line) => line.trim())
		.filter((line) => line !== "" && !line.startsWith(";"));
}

// C++ with comments stripped and whitespace collapsed, so a check can require that a
// body is one exact expression instead of merely containing its tokens.
function stripComments(source: string): string {
	return source.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
}

function code(source: string): string {
	return stripComments(source).replace(/\s+/g, " ").trim();
}

function orderedIndex(source: string, patterns: string[]): number[] {
	return patterns.map((pattern) => {
		const index = source.indexOf(pattern);
		expect(index, `missing ordered pattern ${pattern}`).toBeGreaterThanOrEqual(0);
		return index;
	});
}

function expectBefore(source: string, before: string, after: string): void {
	const beforeIndex = source.indexOf(before);
	const afterIndex = source.indexOf(after);
	expect(beforeIndex, `missing before pattern ${before}`).toBeGreaterThanOrEqual(0);
	expect(afterIndex, `missing after pattern ${after}`).toBeGreaterThanOrEqual(0);
	expect(beforeIndex, `${before} should appear before ${after}`).toBeLessThan(afterIndex);
}

function expectAllAfter(source: string, anchor: string, patterns: string[]): void {
	const anchorIndex = source.indexOf(anchor);
	expect(anchorIndex, `missing anchor pattern ${anchor}`).toBeGreaterThanOrEqual(0);
	for (const pattern of patterns) {
		const patternIndex = source.indexOf(pattern);
		expect(patternIndex, `missing pattern ${pattern}`).toBeGreaterThanOrEqual(0);
		expect(patternIndex, `${pattern} should appear after ${anchor}`).toBeGreaterThan(anchorIndex);
	}
}

describe("workshop runtime state policy", () => {
	const systemScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/System.psc");
	const lootManScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/LootMan.psc");
	const propertiesHeader = readWorkspaceFile("commonlibf4-plugin/src/properties.h");
	const propertiesSource = readWorkspaceFile("commonlibf4-plugin/src/properties.cpp");
	const papyrusBinding = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman.cpp");
	const papyrusInternal = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_internal.h");
	const hooksSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_hooks.cpp");
	const stateSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_state.cpp");
	const userGuide = readWorkspaceFile("docs/user-guide.md");

	it("mirrors lifecycle properties into native cached state and clears stale cache on initialize", () => {
		expect(propertiesHeader).toContain("is_installed");
		expect(propertiesHeader).toContain("is_initialized");
		expect(propertiesHeader).toContain("is_uninstalled");

		expect(propertiesSource).toContain('propertyName = "IsInstalled"');
		expect(propertiesSource).toContain("updates[is_installed] = GetBoolProperty(propertyName)");
		expect(propertiesSource).toContain('propertyName = "IsInitialized"');
		expect(propertiesSource).toContain("updates[is_initialized] = GetBoolProperty(propertyName)");
		expect(propertiesSource).toContain('propertyName = "IsUninstalled"');
		expect(propertiesSource).toContain("updates[is_uninstalled] = GetBoolProperty(propertyName)");

		const initialize = extractCppFunction(propertiesSource, "void Initialize()");
		expect(initialize).toContain("ResetForLoad(terminal_labels::CurrentLoadEpoch())");
		const reset = extractCppFunction(propertiesSource, "void ResetForLoad(");
		expect(reset).toContain("papyrusProperties.clear()");
		expect(reset).toContain("lootManWorkshopID = 0");
		expect(reset).toContain("propertyEpoch = epoch");
		const update = extractCppFunction(propertiesSource, "void Update(");
		expectBefore(update, "guard(lock)", "if (epoch != propertyEpoch)");
		expectBefore(update, "if (epoch != propertyEpoch)", "lootManWorkshopID = updatedLootManWorkshopID");
		expectBefore(update, "if (epoch != propertyEpoch)", "valuesResolved.store(");
	});

	it("publishes initialized and uninstalled lifecycle state before native hooks need it", () => {
		const initialize = extractPapyrusFunction(systemScript, "Initialize");
		const initializeOrder = orderedIndex(initialize, [
			"properties.IsInitialized = true",
			"properties.IsNotInitialized = false",
			'LTMN2:LootMan.OnUpdateLootManProperty("")',
			"LogSystemEvent(\"initialize_completed\"",
		]);
		expect(initializeOrder).toEqual([...initializeOrder].sort((a, b) => a - b));

		const uninstall = extractPapyrusFunction(systemScript, "Uninstall");
		const uninstallOrder = orderedIndex(uninstall, [
			"properties.IsUninstalled = true",
			"properties.IsNotUninstalled = false",
			"properties.IsInstalled = false",
			"properties.IsInitialized = false",
			'LTMN2:LootMan.OnUpdateLootManProperty("")',
			'LTMN2:LootMan.ResetWorkshopRuntimeState("uninstall")',
			"properties.Stop()",
			"self.Stop()",
		]);
		expect(uninstallOrder).toEqual([...uninstallOrder].sort((a, b) => a - b));
	});

	it("detaches only the dedicated caravan endpoint even when the plugin is absent", () => {
		const uninstall = extractPapyrusFunction(systemScript, "Uninstall");
		expectBefore(uninstall, "StopLegacyWorkerManagers()", "RemoveLootManSupplyLinks()");
		expectBefore(uninstall, "RemoveLootManSupplyLinks()", 'If (F4SE.GetPluginVersion("lootman")');
		const cleanup = extractPapyrusFunction(systemScript, "RemoveLootManSupplyLinks");
		const detach = extractPapyrusFunction(systemScript, "RemoveLootManSupplyLink");
		expect(cleanup).toContain("Location endpoint = properties.LootManLocation");
		expectBefore(cleanup, "If (!endpoint || !properties.WorkshopCaravan)", "endpoint.GetAllLinkedLocations(properties.WorkshopCaravan)");
		expect(cleanup).toContain("RemoveLootManSupplyLink(autoLinkedWorkshopLocation, endpoint)");
		expect(cleanup).toContain("autoLinkedWorkshopLocation = none");
		expect(cleanup).toContain("properties.WorkshopParent.WorkshopLocations");
		expect(papyrusStatements(detach)).toEqual([
			"If (origin && origin != endpoint && origin.IsLinkedLocation(endpoint, properties.WorkshopCaravan))",
			"origin.RemoveLinkedLocation(endpoint, properties.WorkshopCaravan)",
			"EndIf",
		]);
		expect(cleanup + detach).not.toMatch(/LTMN2:|LogSystemEvent|GetCurrentLocation|\.Add\(|\.Remove\(|\]\s*=/);
		expect(extractPapyrusFunction(systemScript, "LinkWorkshopLocation")).toContain("properties.IsUninstalled");
	});

	it("re-tells the native plugin about an already linked workshop after load and on every location change", () => {
		// The whole body, statement by statement: an unconditional native call, an
		// inverted guard, a write-back to myLocation, or any added link, message or log
		// statement changes this list.
		expect(papyrusStatements(extractPapyrusFunction(systemScript, "RememberLinkedWorkshop"))).toEqual([
			"If (!workshop)",
			"Return",
			"EndIf",
			"Location workshopLocation = workshop.myLocation",
			"If (!workshopLocation)",
			"workshopLocation = workshop.GetCurrentLocation()",
			"EndIf",
			"If (IsWorkshopLinkedToLootMan(workshopLocation, prefix))",
			"LTMN2:LootMan.RememberWorkshopSupplyLink(workshopLocation, properties.LootManWorkshopRef, prefix)",
			"EndIf",
		]);

		const initialize = extractPapyrusFunction(systemScript, "Initialize");
		expectBefore(initialize, "WorkshopScript currentWorkshop = LTMN2:Utils.GetCurrentWorkshop(player)", "RememberLinkedWorkshop(currentWorkshop,");
		expectBefore(initialize, "StopLegacyWorkerManagers()", "RememberLinkedWorkshop(");
		expectBefore(initialize, "RememberLinkedWorkshop(", "properties.IsInitialized = true");

		const eventStart = systemScript.indexOf("Event Actor.OnLocationChange(");
		expect(eventStart, "missing Actor.OnLocationChange event").toBeGreaterThanOrEqual(0);
		const eventEnd = systemScript.indexOf("EndEvent", eventStart);
		expect(eventEnd, "unterminated Actor.OnLocationChange event").toBeGreaterThan(eventStart);
		const locationChange = systemScript.slice(eventStart, eventEnd);

		const autoLinkBlockStart = locationChange.indexOf("If (properties.AutomaticallyLinkAndUnlinkToWorkshop)");
		expect(autoLinkBlockStart, "missing automatic link block").toBeGreaterThanOrEqual(0);
		const rememberCall = locationChange.indexOf("RememberLinkedWorkshop(currentWorkshop, prefix)");
		expect(rememberCall, "missing RememberLinkedWorkshop call in OnLocationChange").toBeGreaterThan(autoLinkBlockStart);

		// The call must sit after the automatic-link block has closed, so manual links
		// are restored with automatic linking turned off.
		const throughAutoLinkBlock = locationChange.slice(autoLinkBlockStart, rememberCall);
		const openedBlocks = throughAutoLinkBlock.match(/^\s*If\s*\(/gim) ?? [];
		const closedBlocks = throughAutoLinkBlock.match(/^\s*EndIf\b/gim) ?? [];
		expect(closedBlocks.length, "RememberLinkedWorkshop must be outside the automatic-link If block").toBe(
			openedBlocks.length,
		);
	});

	it("exposes an explicit native workshop runtime reset to Papyrus", () => {
		expect(lootManScript).toContain(
			'Function ResetWorkshopRuntimeState(string context = "") global native',
		);
		expect(papyrusInternal).toMatch(/void ResetWorkshopRuntimeState\(\s*std::monostate,\s*RE::BSFixedString context\);/);
		expect(papyrusBinding).toContain('"ResetWorkshopRuntimeState"sv');
		expect(papyrusBinding).toContain("&ResetWorkshopRuntimeState");
		expect(hooksSource).toContain("void ResetWorkshopRuntimeState(std::monostate, BSFixedString context)");
		expect(hooksSource).toContain("ClearWorkshopRuntimeState(context.c_str())");
	});

	it("keeps workshop material hooks inert until lifecycle state and remembered links are active", () => {
		expect(hooksSource).toContain("std::atomic_bool hasRememberedWorkshopSupplyLinks");
		expect(hooksSource).toContain("bool HasRememberedWorkshopSupplyLinks()");

		const activeGate = extractCppFunction(hooksSource, "bool CanUseWorkshopMaterialAugmentation()");
		expect(activeGate).toContain("if (!HasRememberedWorkshopSupplyLinks())");
		expect(activeGate).toContain("properties::GetBool(properties::is_installed, false)");
		expect(activeGate).toContain("properties::GetBool(properties::is_initialized, false)");
		expect(activeGate).toContain("properties::GetBool(properties::is_uninstalled, false)");
		expectBefore(activeGate, "if (!HasRememberedWorkshopSupplyLinks())", "properties::GetBool(properties::is_installed, false)");

		const rememberLink = extractCppFunction(hooksSource, "void RememberWorkshopSupplyLink(");
		const rememberMutation = extractEnclosingBlock(
			rememberLink,
			"rememberedWorkshopSupplyLinks[targetLocation->formID] = lootManWorkshop->formID",
		);
		expect(rememberMutation).toContain("std::lock_guard<std::mutex> guard(rememberedWorkshopSupplyLinkLock)");
		expect(rememberMutation).toContain("hasRememberedWorkshopSupplyLinks.store(true");
		expectBefore(
			rememberLink,
			"rememberedWorkshopSupplyLinks[targetLocation->formID] = lootManWorkshop->formID",
			"hasRememberedWorkshopSupplyLinks.store(true",
		);

		const forgetLink = extractCppFunction(hooksSource, "void ForgetWorkshopSupplyLink(");
		const forgetMutation = extractEnclosingBlock(
			forgetLink,
			"removed = rememberedWorkshopSupplyLinks.erase(targetLocation->formID) > 0",
		);
		expect(forgetMutation).toContain("std::lock_guard<std::mutex> guard(rememberedWorkshopSupplyLinkLock)");
		expect(forgetLink).toContain("hasLinks = !rememberedWorkshopSupplyLinks.empty()");
		expect(forgetMutation).toContain("hasRememberedWorkshopSupplyLinks.store(hasLinks");
		expectBefore(
			forgetLink,
			"hasLinks = !rememberedWorkshopSupplyLinks.empty()",
			"hasRememberedWorkshopSupplyLinks.store(hasLinks",
		);

		const populateContainers = extractCppFunction(hooksSource, "void HookedPopulateLinkedWorkshopContainers(");
		expect(populateContainers).toContain("if (!originalPopulateLinkedWorkshopContainers)");
		expectBefore(populateContainers, "originalPopulateLinkedWorkshopContainers", "if (!IsSharedWorkshopContainerAugmentationInstalled() || !CanUseWorkshopMaterialAugmentation())");
		expectAllAfter(populateContainers, "if (!IsSharedWorkshopContainerAugmentationInstalled() || !CanUseWorkshopMaterialAugmentation())", [
			"LogSharedWorkshopContainerHookProbe",
			"AddRememberedLootManWorkshopSharedContainer",
		]);

		const componentCount = extractCppFunction(hooksSource, "bool HookedComponentCountHelper(");
		expectBefore(componentCount, "originalComponentCountHelper(", "ApplyRememberedWorkshopMaterialCount(");
		const material = code(extractCppFunction(hooksSource, "WorkshopMaterialCountAdjustment ApplyRememberedWorkshopMaterialCount("));
		expect(material).toContain(
			"if (sourceId != 0xB2 || !originalResult || !originalComponentCountHelper || !owner || !outCount || !form || " +
			"LinkedCountCoversRememberedLootManWorkshop(includeLinked) || !CanUseWorkshopMaterialAugmentation() ||",
		);
		expectBefore(material, "!CanUseWorkshopMaterialAugmentation()", "*outCount");
		expectBefore(material, "!CanUseWorkshopMaterialAugmentation()", "ResolveActiveRememberedWorkshopForOwner(owner)");

		const directCount = extractCppFunction(hooksSource, "std::int32_t HookedDirectComponentCount(");
		expectBefore(directCount, "originalDirectComponentCount(", "ApplyRememberedWorkshopDirectComponentCount(");
		const direct = code(extractCppFunction(hooksSource, "WorkshopMaterialCountAdjustment ApplyRememberedWorkshopDirectComponentCount("));
		expect(direct).toContain(
			"if (LinkedCountCoversRememberedLootManWorkshop(includeLinked)) { return adjustment; } if (!CanUseWorkshopMaterialAugmentation() ||",
		);
		expectBefore(direct, "!CanUseWorkshopMaterialAugmentation()", "ResolveActiveRememberedWorkshopForOwner(owner)");
		for (const hook of [componentCount, directCount]) {
			expect(hook).not.toContain("CanUseWorkshopMaterialAugmentation()");
		}

		const buildResourceCheck = extractCppFunction(hooksSource, "bool HookedWorkshopBuildResourceCheck(");
		expect(buildResourceCheck).toContain("if (!originalWorkshopBuildResourceCheck)");
		expectBefore(buildResourceCheck, "originalWorkshopBuildResourceCheck(", "!CanUseWorkshopMaterialAugmentation()");
		expectAllAfter(buildResourceCheck, "!CanUseWorkshopMaterialAugmentation()", [
			"CaptureWorkshopRecipePointerProbe(recipe)",
			"EvaluateWorkshopResourceStatus(recipeProbe, owner)",
			"UpdatePendingWorkshopBuildConsumption",
		]);

		const consumeComponent = extractCppFunction(hooksSource, "void HookedWorkshopConsumeComponent(");
		expect(consumeComponent).toContain("if (!originalWorkshopConsumeComponent)");
		expectBefore(consumeComponent, "!CanUseWorkshopMaterialAugmentation()", "ResolveActiveRememberedWorkshop()");
		expectBefore(consumeComponent, "!CanUseWorkshopMaterialAugmentation()", "BuildRememberedWorkshopMaterialConsumptionPlan");

		const removeComponents = extractCppFunction(hooksSource, "void HookedRemoveComponents(");
		expectBefore(removeComponents, "!CanUseWorkshopMaterialAugmentation()", "BuildRememberedWorkshopMaterialConsumptionPlan");
	});

	it("defers recipe capture and resource evaluation until original menu results can be changed", () => {
		const resourceStatus = extractCppFunction(hooksSource, "std::uint32_t HookedWorkshopResourceStatus(");
		expect(resourceStatus).toContain("originalWorkshopResourceStatus");
		expect(resourceStatus).toContain("if (!CanUseWorkshopMaterialAugmentation())");
		expect(resourceStatus).toContain("if (originalStatus != kWorkshopResourceStatusMissingResources)");
		expect(resourceStatus).toContain("CaptureSelectedWorkshopRecipeProbe()");
		expect(resourceStatus).toContain("EvaluateWorkshopResourceStatus(selectedRecipe)");
		expect(resourceStatus.indexOf("originalWorkshopResourceStatus")).toBeLessThan(
			resourceStatus.indexOf("CaptureSelectedWorkshopRecipeProbe()"),
		);
		expect(resourceStatus.indexOf("if (!CanUseWorkshopMaterialAugmentation())")).toBeLessThan(
			resourceStatus.indexOf("CaptureSelectedWorkshopRecipeProbe()"),
		);
		expect(resourceStatus.indexOf("originalStatus != kWorkshopResourceStatusMissingResources")).toBeLessThan(
			resourceStatus.indexOf("EvaluateWorkshopResourceStatus(selectedRecipe)"),
		);

		expectBefore(resourceStatus, "LinkedCountCoversRememberedLootManWorkshop(true)", "CanUseWorkshopMaterialAugmentation()");

		const availability = code(extractCppFunction(hooksSource, "bool HookedWorkshopMenuAvailability("));
		const original = "originalWorkshopMenuAvailability(outValue, row, menuResult)";
		expect(availability.split(original)).toHaveLength(2);
		expect(availability.slice(0, availability.indexOf(original))).not.toContain("*outValue");
		expect(availability).not.toContain("beforeOut");
		expect(availability).toContain(
			"if (!result || !outValue || LinkedCountCoversRememberedLootManWorkshop(true)) { return result; } const auto originalOut = *outValue; " +
			"if (originalOut != 0 || !CanUseWorkshopMaterialAugmentation()) { return result; }",
		);
		expectAllAfter(availability, "!CanUseWorkshopMaterialAugmentation()", [
			"CaptureWorkshopMenuRecipeProbe(row, menuResult)",
			"EvaluateWorkshopResourceStatus(selectedRecipe)",
			"if (IsWorkshopMaterialProbeActive()) { LogWorkshopMenuAvailability(",
		]);
	});

	it("preserves active linked-workshop augmentation paths after the cheap gates pass", () => {
		const populateContainers = extractCppFunction(hooksSource, "void HookedPopulateLinkedWorkshopContainers(");
		expectAllAfter(populateContainers, "if (!IsSharedWorkshopContainerAugmentationInstalled() || !CanUseWorkshopMaterialAugmentation())", [
			"AddRememberedLootManWorkshopSharedContainer(containers, currentLocation)",
		]);

		const componentCount = extractCppFunction(hooksSource, "WorkshopMaterialCountAdjustment ApplyRememberedWorkshopMaterialCount(");
		expectAllAfter(componentCount, "!CanUseWorkshopMaterialAugmentation()", [
			"originalComponentCountHelper(",
			"*outCount = adjustment.totalCount",
		]);

		const directCount = extractCppFunction(hooksSource, "WorkshopMaterialCountAdjustment ApplyRememberedWorkshopDirectComponentCount(");
		expectAllAfter(directCount, "!CanUseWorkshopMaterialAugmentation()", [
			"adjustment = ComposeRememberedWorkshopComponentCount(",
		]);

		const resourceStatus = extractCppFunction(hooksSource, "std::uint32_t HookedWorkshopResourceStatus(");
		expectAllAfter(resourceStatus, "if (originalStatus != kWorkshopResourceStatusMissingResources)", [
			"adjustedStatus = 0",
			"evaluation.applied = true",
		]);

		const availability = extractCppFunction(hooksSource, "bool HookedWorkshopMenuAvailability(");
		expectAllAfter(availability, "if (originalOut != 0 || !CanUseWorkshopMaterialAugmentation())", [
			"*outValue = 1",
			"evaluation.applied = true",
		]);

		const buildResourceCheck = extractCppFunction(hooksSource, "bool HookedWorkshopBuildResourceCheck(");
		expectAllAfter(buildResourceCheck, "if (originalResult)", [
			"adjustedResult = true",
			"UpdatePendingWorkshopBuildConsumption",
		]);

		const consumeComponent = extractCppFunction(hooksSource, "void HookedWorkshopConsumeComponent(");
		expectAllAfter(consumeComponent, "!CanUseWorkshopMaterialAugmentation()", [
			"BuildRememberedWorkshopMaterialConsumptionPlan",
			"originalRemoveComponents",
			"NotePendingWorkshopBuildConsumptionCall",
		]);

		const removeComponents = extractCppFunction(hooksSource, "void HookedRemoveComponents(");
		expectAllAfter(removeComponents, "!CanUseWorkshopMaterialAugmentation()", [
			"BuildRememberedWorkshopMaterialConsumptionPlan",
			"originalRemoveComponents",
			"plan.consumeFromLootMan > 0",
		]);
	});

	it("clears remembered links and diagnostics at preload and explicit reset boundaries", () => {
		expect(hooksSource).toContain("void ClearWorkshopRuntimeState(const char* context)");
		expect(hooksSource).toContain("std::atomic<std::uint64_t> workshopRuntimeStateGeneration");
		expect(hooksSource).toContain("std::uint64_t generation = 0");

		const clearRuntimeState = extractCppFunction(hooksSource, "void ClearWorkshopRuntimeState(const char* context)");
		const generationResetBumps = clearRuntimeState.match(/workshopRuntimeStateGeneration\.fetch_add/g) ?? [];
		expect(generationResetBumps.length).toBeGreaterThanOrEqual(2);
		const clearRememberedLinks = extractEnclosingBlock(clearRuntimeState, "rememberedWorkshopSupplyLinks.clear()");
		expect(clearRememberedLinks).toContain("std::lock_guard<std::mutex> guard(rememberedWorkshopSupplyLinkLock)");
		expect(clearRememberedLinks).toContain("hasRememberedWorkshopSupplyLinks.store(false");
		expect(clearRuntimeState).toContain("pendingWorkshopBuildConsumption = {}");
		expect(hooksSource).toContain("loggedWorkshopResourceStatusKeys.clear()");
		expect(hooksSource).toContain("loggedWorkshopMenuAvailabilityKeys.clear()");

		const currentPending = extractCppFunction(hooksSource, "bool HasCurrentPendingWorkshopBuildConsumption()");
		expect(currentPending).toContain("pendingWorkshopBuildConsumption.generation");
		expect(currentPending).toContain("pendingWorkshopBuildConsumption = {}");

		const updatePending = extractCppFunction(hooksSource, "void UpdatePendingWorkshopBuildConsumption(");
		expect(hooksSource).toContain("std::uint64_t runtimeStateGeneration,");
		expect(updatePending).toContain("pendingWorkshopBuildConsumption.generation = runtimeStateGeneration");

		const hasPending = extractCppFunction(hooksSource, "bool HasPendingWorkshopBuildConsumption(");
		expect(hasPending).toContain("HasCurrentPendingWorkshopBuildConsumption()");

		const notePending = extractCppFunction(hooksSource, "void NotePendingWorkshopBuildConsumptionCall(");
		expect(notePending).toContain("HasCurrentPendingWorkshopBuildConsumption()");

		const resetTransientState = extractCppFunction(stateSource, "void ResetTransientState()");
		expect(resetTransientState).toContain("ClearWorkshopRuntimeState(\"preload\")");
	});

	it("runs workshop diagnostics only while the startup-requested runtime probe is active and patches their hooks only on request", () => {
		expect(hooksSource).not.toContain("kVerboseWorkshopMaterialDiagnostics");

		// The gate is the startup request AND the live probe check, nothing else, so a
		// constant or a dropped half cannot pass.
		const probeActive = extractCppFunction(hooksSource, "bool IsWorkshopMaterialProbeActive()");
		expect(code(probeActive)).toBe(
			"return workshopMaterialProbeRequested.load(std::memory_order_relaxed) && runtime_probe::IsEnabled();",
		);

		const rebuildSupply = extractCppFunction(hooksSource, "void HookedRebuildWorkshopSupply(");
		expectBefore(rebuildSupply, "if (IsWorkshopMaterialProbeActive())", "LogRebuildWorkshopSupplyProbe");

		const checkPlacement = extractCppFunction(hooksSource, "void HookedWorkshopCheckAndSetPlacement(");
		expectBefore(checkPlacement, "if (!IsWorkshopMaterialProbeActive())", "CaptureSelectedWorkshopRecipeProbe()");
		expectBefore(checkPlacement, "if (!IsWorkshopMaterialProbeActive())", "EvaluateWorkshopResourceStatus(beforeRecipe)");
		expectBefore(checkPlacement, "if (!IsWorkshopMaterialProbeActive())", "CapturePlacementItemProbe()");

		const menuSelect = extractCppFunction(hooksSource, "bool HookedWorkshopMenuSelect(");
		expectBefore(menuSelect, "if (!IsWorkshopMaterialProbeActive())", "CaptureSelectedWorkshopRecipeProbe()");
		expectBefore(menuSelect, "if (!IsWorkshopMaterialProbeActive())", "EvaluateWorkshopResourceStatus(after)");

		const startPlacement = extractCppFunction(hooksSource, "void HookedWorkshopStartPlacement(");
		expectBefore(startPlacement, "if (!IsWorkshopMaterialProbeActive())", "CaptureSelectedWorkshopRecipeProbe()");
		expectBefore(startPlacement, "if (!IsWorkshopMaterialProbeActive())", "EvaluateWorkshopResourceStatus(selectedRecipe)");
		expectBefore(startPlacement, "if (!IsWorkshopMaterialProbeActive())", "CapturePlacementItemProbe()");

		const countProbe = extractCppFunction(hooksSource, "void LogWorkshopObjectCountProbe(");
		expect(countProbe).toContain("result && outValue ? *outValue : 0.0f");
		const objectCount = extractCppFunction(hooksSource, "bool HookedWorkshopObjectCount(");
		expectBefore(objectCount, "if (IsWorkshopMaterialProbeActive())", "LogWorkshopObjectCountProbe");

		const currentObjectCount = extractCppFunction(hooksSource, "std::uint32_t HookedCurrentWorkshopObjectCount(");
		expectBefore(currentObjectCount, "if (IsWorkshopMaterialProbeActive())", "LogCurrentWorkshopObjectCountProbe");

		// Read the gate once. Direct counts now share a single trace path for
		// the unchanged vanilla count and a supplemental adjustment.
		for (const signature of ["std::int32_t HookedDirectComponentCount(", "bool HookedWorkshopBuildResourceCheck("]) {
			const body = extractCppFunction(hooksSource, signature);
			expect(code(body).startsWith("const bool probeActive = IsWorkshopMaterialProbeActive();"), signature).toBe(true);
			expect(body.split("IsWorkshopMaterialProbeActive()"), signature).toHaveLength(2);
		}
		const direct = code(extractCppFunction(hooksSource, "std::int32_t HookedDirectComponentCount("));
		expect(direct).toContain("if (probeActive) { LogDirectComponentCountProbe(");
		expect(direct.split("LogDirectComponentCountProbe(")).toHaveLength(2);
		expect(direct).toContain("return adjustment.applied ? adjustment.totalCount : baseCount;");
		const build = extractCppFunction(hooksSource, "bool HookedWorkshopBuildResourceCheck(");
		expect(build.split("if (probeActive)")).toHaveLength(3);

		// The startup request is captured inside the once-only install path, before any
		// hook is patched, and that captured value alone decides whether the six
		// diagnostics-only installers run.
		const install = extractCppFunction(hooksSource, "void InstallWorkshopMaterialProbeHooks()");
		const requestCapture = "const bool probeRequested = log_settings::IsRuntimeProbeEnabled();";
		const requestStore = "workshopMaterialProbeRequested.store(probeRequested, std::memory_order_release);";
		expect(install.split(requestCapture)).toHaveLength(2);
		expect(install.split(requestStore)).toHaveLength(2);
		expectBefore(install, "std::call_once(installOnce", requestCapture);
		expectBefore(install, requestCapture, requestStore);
		expectBefore(install, requestStore, "InstallDirectCallHookFamily(");

		const guards = [...install.matchAll(/^[ \t]*if \(probeRequested\)\r?$/gm)];
		expect(guards, "the diagnostics installers need exactly one requested-only guard").toHaveLength(1);
		const guard = guards[0]!;
		const guardBody = extractOwnedBlock(install, guard.index + guard[0].length, "if (probeRequested)");
		const diagnosticsSites = [
			"kRebuildWorkshopSupplyCallSites,",
			"kWorkshopMenuSelectCallSites,",
			"kWorkshopCheckAndSetPlacementCallSites,",
			"kWorkshopStartPlacementCallSites,",
			"kWorkshopObjectCountPapyrusCallSite,",
			"kCurrentWorkshopObjectCountCallSite,",
		];
		for (const site of diagnosticsSites) {
			expect(install.split(site), `${site} must be installed exactly once`).toHaveLength(2);
			expect(guardBody, `${site} must be installed inside the requested-only guard`).toContain(site);
		}
		const guardInstallerCalls = guardBody.match(/InstallDirectCallHook(?:Family|Site)\(/g) ?? [];
		expect(guardInstallerCalls).toHaveLength(diagnosticsSites.length);
		expect(guardBody).not.toContain("IsWorkshopMaterialProbeActive");
		expect(guardBody).not.toContain("kWorkshopMaterialBehaviorPolicy");

		// Not requesting the probe is the normal case, so with the behavior hooks in place
		// it is reported at INFO and is never mistaken for the skipped-diagnostics warning.
		expect(code(install)).toContain(
			'if (!probeRequested && behaviorInstalled) { REX::INFO("source=native component=native_hook event=installed feature_group=workshop_material behavior=installed diagnostics=not_requested"); }',
		);
		expectBefore(install, "diagnostics=not_requested", "diagnostics=skipped");
	});

	it("keeps covered consumption on the original path unless a probe or pending action needs the workshop", () => {
		const consume = code(extractCppFunction(hooksSource, "void HookedWorkshopConsumeComponent("));
		expect(consume).toContain(
			"if ((!probeActive && !pendingWorkshopBuildConsumption.active && LinkedCountCoversRememberedLootManWorkshop(true)) || " +
			"!CanUseWorkshopMaterialAugmentation()) { originalWorkshopConsumeComponent(form, count); pendingWorkshopBuildConsumption = {}; return; }",
		);
		expect(consume.split("originalWorkshopConsumeComponent(form, count);")).toHaveLength(3);
		expectBefore(consume, "ResolveActiveRememberedWorkshop()", "HasPendingWorkshopBuildConsumption(");
		expectBefore(consume, "HasPendingWorkshopBuildConsumption(", "BuildRememberedWorkshopMaterialConsumptionPlan(");
		expectBefore(consume, "BuildRememberedWorkshopMaterialConsumptionPlan(", "originalRemoveComponents(");
		expectBefore(consume, "originalRemoveComponents(", "NotePendingWorkshopBuildConsumptionCall(");

		const remove = code(extractCppFunction(hooksSource, "void HookedRemoveComponents("));
		expect(remove).toContain(
			"if ((!probeActive && LinkedCountCoversRememberedLootManWorkshop(includeLinked)) || !CanUseWorkshopMaterialAugmentation()) " +
			"{ if (originalRemoveComponents) { originalRemoveComponents( owner, form, count, includeLinked, extraData, allowFallback, uiMessageId, uiMessageContext); } return; }",
		);
		for (const body of [consume, remove]) {
			expect(body.split("const bool probeActive = IsWorkshopMaterialProbeActive();")).toHaveLength(2);
			expect(body).toContain("if (probeActive) { LogWorkshopMaterialConsumption(");
		}
	});

	it("charges confirmed build deficits even with tracing off and skips only the trace work", () => {
		const build = code(extractCppFunction(hooksSource, "bool HookedWorkshopBuildResourceCheck("));
		expect(build).toContain(
			"const bool covered = LinkedCountCoversRememberedLootManWorkshop(true); " +
			"if ((!probeActive && (originalResult || (covered && !pendingWorkshopBuildConsumption.active))) || " +
			"!CanUseWorkshopMaterialAugmentation()) { pendingWorkshopBuildConsumption = {}; return originalResult; }",
		);
		expect(build).toContain(
			"if (ShouldConsumeWorkshopBuildDeficitsImmediately(sourceId) && evaluation.applied) " +
			"{ ConsumeWorkshopBuildDeficits(sourceName, recipeProbe, evaluation, probeActive); pendingWorkshopBuildConsumption = {}; }",
		);
		const deficits = code(extractCppFunction(hooksSource, "void ConsumeWorkshopBuildDeficits("));
		const total = "if (probeActive)";
		expect(deficits).toContain(total);
		const tally = extractOwnedBlock(deficits, deficits.indexOf(total) + total.length, total);
		expect(tally).toContain("totalConsumeFromLootMan = ");
		expect(tally).not.toContain("originalRemoveComponents(");
		expect(deficits.split("originalRemoveComponents(")).toHaveLength(2);
		expectBefore(deficits, "if (canRemove) { originalRemoveComponents(", "if (!probeActive) { return; }");
		expectBefore(deficits, "if (!probeActive) { return; }", "REX::TRACE(");
		expect(deficits).toContain("kind=build_deficit_consume");
	});

	it("documents the static ESP workshop menu removal limit", () => {
		expect(userGuide).toContain("static ESP workshop menu records");
		expect(userGuide).toContain("MCM uninstall clears LootMan runtime state");
		expect(userGuide).toMatch(/cannot remove those already-loaded\s+static workshop menu records/);
	});

	it("skips the per-material workshop resource walk once the shared-container hook already covers it", () => {
		const evaluateStatus = extractCppFunction(
			hooksSource,
			"WorkshopResourceStatusEvaluation EvaluateWorkshopResourceStatus(",
		);
		expectBefore(evaluateStatus, "LinkedCountCoversRememberedLootManWorkshop(true)", "if (!CanUseWorkshopMaterialAugmentation())");
		expectBefore(
			evaluateStatus,
			"if (!CanUseWorkshopMaterialAugmentation())",
			"ExecuteSehCallSafe(&EvaluateWorkshopResourceStatusCall, &context)",
		);

		const consumptionPlan = extractCppFunction(
			hooksSource,
			"WorkshopMaterialConsumptionPlan BuildRememberedWorkshopMaterialConsumptionPlan(",
		);
		expect(consumptionPlan).toContain("LinkedCountCoversRememberedLootManWorkshop(includeLinked)");
		expect(consumptionPlan).not.toMatch(/LinkedCountCoversRememberedLootManWorkshop\(true\)/);
		expectAllAfter(consumptionPlan, "requestedCount == 0", [
			"LinkedCountCoversRememberedLootManWorkshop(includeLinked)",
		]);
		expectBefore(consumptionPlan, "LinkedCountCoversRememberedLootManWorkshop(includeLinked)", "IsReadableFormType(");
		expectBefore(
			consumptionPlan,
			"LinkedCountCoversRememberedLootManWorkshop(includeLinked)",
			"ResolveActiveRememberedWorkshopForOwner(owner)",
		);
		expectBefore(
			consumptionPlan,
			"LinkedCountCoversRememberedLootManWorkshop(includeLinked)",
			"addComponentRemoval = [&]",
		);
	});

	it("skips workshop menu probes and form checks once the shared-container hook covers the linked count", () => {
		const directCount = extractCppFunction(
			hooksSource,
			"WorkshopMaterialCountAdjustment ApplyRememberedWorkshopDirectComponentCount(",
		);
		expectBefore(
			directCount,
			"LinkedCountCoversRememberedLootManWorkshop(includeLinked)",
			"IsReadableFormType(",
		);
		expectBefore(
			directCount,
			"LinkedCountCoversRememberedLootManWorkshop(includeLinked)",
			"ResolveActiveRememberedWorkshopForOwner(owner)",
		);

		const materialCount = extractCppFunction(
			hooksSource,
			"WorkshopMaterialCountAdjustment ApplyRememberedWorkshopMaterialCount(",
		);
		expectBefore(
			materialCount,
			"LinkedCountCoversRememberedLootManWorkshop(includeLinked)",
			"IsReadableFormType(",
		);

		const availability = extractCppFunction(hooksSource, "bool HookedWorkshopMenuAvailability(");
		expectBefore(availability, "if (!result || !outValue || LinkedCountCoversRememberedLootManWorkshop(true))", "CanUseWorkshopMaterialAugmentation()");
		expectBefore(
			availability,
			"LinkedCountCoversRememberedLootManWorkshop(true)",
			"CaptureWorkshopMenuRecipeProbe(row, menuResult)",
		);

		const resourceStatus = extractCppFunction(hooksSource, "std::uint32_t HookedWorkshopResourceStatus(");
		expectAllAfter(resourceStatus, "if (originalStatus != kWorkshopResourceStatusMissingResources)", [
			"LinkedCountCoversRememberedLootManWorkshop(true)",
		]);
		expectBefore(
			resourceStatus,
			"LinkedCountCoversRememberedLootManWorkshop(true)",
			"CaptureSelectedWorkshopRecipeProbe()",
		);

		const buildResourceCheck = extractCppFunction(hooksSource, "bool HookedWorkshopBuildResourceCheck(");
		expectBefore(buildResourceCheck, "LinkedCountCoversRememberedLootManWorkshop(true)", "if (originalResult)");

		// The originalResult==true branch keeps its own diagnostics-only probe capture,
		// so the deferred-capture order is pinned on the adjustment path that follows it.
		const adjustmentStart = buildResourceCheck.indexOf(
			"const auto runtimeStateGeneration = GetWorkshopRuntimeStateGeneration()",
		);
		expect(adjustmentStart, "missing workshop build adjustment path anchor").toBeGreaterThanOrEqual(0);
		const adjustmentPath = buildResourceCheck.slice(adjustmentStart);
		expectBefore(
			adjustmentPath,
			"if (!covered)",
			"CaptureWorkshopRecipePointerProbe(recipe)",
		);
		expectBefore(
			adjustmentPath,
			"EvaluateWorkshopResourceStatus(recipeProbe, owner)",
			"UpdatePendingWorkshopBuildConsumption",
		);
	});
});
