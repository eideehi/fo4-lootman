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

// Body of a Papyrus function, from the line after its header (which may end in
// `global`) up to its EndFunction.
function extractPapyrusFunction(source: string, name: string): string {
	const match = new RegExp(`^Function\\s+${name}\\([^\\r\\n]*\\r?\\n([\\s\\S]*?)^EndFunction`, "im").exec(source);
	expect(match, `missing Papyrus function ${name}`).not.toBeNull();
	return match![1]!;
}

// Body of the block a header such as `if (x)` or a lambda introducer owns. Only
// whitespace may sit between the header and its `{`.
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

function extractBlockAfter(source: string, header: string): string {
	const headerStart = source.indexOf(header);
	expect(headerStart, `missing ${header}`).toBeGreaterThanOrEqual(0);
	return extractOwnedBlock(source, headerStart + header.length, header);
}

function extractCppFunction(source: string, signature: string): string {
	const start = source.indexOf(signature);
	expect(start, `missing C++ function ${signature}`).toBeGreaterThanOrEqual(0);
	const braceStart = source.indexOf("{", start);
	expect(braceStart, `missing C++ function body for ${signature}`).toBeGreaterThanOrEqual(0);
	return extractOwnedBlock(source, braceStart, signature);
}

// Papyrus statements with comments and blank lines dropped.
function papyrusStatements(body: string): string[] {
	return body
		.split(/\r?\n/)
		.map((line) => line.trim())
		.filter((line) => line !== "" && !line.startsWith(";"));
}

// C++ with comments stripped and whitespace collapsed, so a check can require an
// exact statement sequence instead of merely the presence of its tokens.
function stripComments(source: string): string {
	return source.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
}

function code(source: string): string {
	return stripComments(source).replace(/\s+/g, " ").trim();
}

function countOccurrences(haystack: string, needle: string): number {
	return haystack.split(needle).length - 1;
}

// Every name followed by an argument list, with comments and string literals removed:
// free and qualified calls as written (`std::format`, `REX::INFO`), member calls with
// their `.` or `->`, and the names of the functions the file defines.
function calledNames(source: string): Set<string> {
	const withoutStrings = stripComments(source).replace(/"(?:[^"\\\n]|\\.)*"/g, '""');
	const names = new Set<string>();
	const call = /(?:(\.|->)\s*)?\b([A-Za-z_]\w*(?:::[A-Za-z_]\w*)*)\s*(?:<(?:[^<>()]|<[^<>()]*>)*>)?\s*\(/g;
	for (const match of withoutStrings.matchAll(call)) {
		const name = `${match[1] ?? ""}${match[2]}`;
		if (!["if", "for", "while", "switch", "catch", "return"].includes(name)) {
			names.add(name);
		}
	}
	return names;
}

function expectInOrder(source: string, patterns: string[]): void {
	let last = -1;
	for (const pattern of patterns) {
		const index = source.indexOf(pattern, last + 1);
		expect(index, `missing ${pattern} after the previous pattern`).toBeGreaterThan(last);
		last = index;
	}
}

describe("native console check policy", () => {
	const lootManScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/LootMan.psc");
	const utilsScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/Utils.psc");
	const internalHeader = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_internal.h");
	const binding = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman.cpp");
	const consoleSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_console.cpp");
	const consoleCode = stripComments(consoleSource);
	const messageQueueHeader = readWorkspaceFile("commonlibf4-plugin/src/message_queue.h");
	const messageQueueSource = readWorkspaceFile("commonlibf4-plugin/src/message_queue.cpp");
	const injectionHeader = readWorkspaceFile("commonlibf4-plugin/src/injection_data.h");
	const injectionSource = readWorkspaceFile("commonlibf4-plugin/src/injection_data.cpp");
	const hooksSource = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_hooks.cpp");
	const inventoryAccess = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_inventory_access.cpp");
	const logSettingsHeader = readWorkspaceFile("commonlibf4-plugin/src/log_settings.h");
	const mainSource = readWorkspaceFile("commonlibf4-plugin/src/main.cpp");
	const userGuide = readWorkspaceFile("docs/user-guide.md");
	const buildEnvLines = extractCppFunction(consoleSource, "std::vector<ConsoleCheckLine> BuildEnvLines()");
	const buildStatusLines = extractCppFunction(
		consoleSource,
		"std::vector<ConsoleCheckLine> BuildStatusLines(const StatusCheckInput& input)",
	);

	it("declares both checks as commented void natives in LTMN2:LootMan", () => {
		expect(lootManScript).toMatch(/^;[^\r\n]*\r?\nFunction CheckEnv\(\) global native\r?$/m);
		expect(lootManScript).toMatch(
			/^;[^\r\n]*\r?\nFunction CheckStatus\(ObjectReference player, ObjectReference lootManRef, ObjectReference workshop, bool isOverweight\) global native\r?$/m,
		);
		expect(countOccurrences(lootManScript, "Function CheckEnv(")).toBe(1);
		expect(countOccurrences(lootManScript, "Function CheckStatus(")).toBe(1);

		const header = code(internalHeader);
		expect(header).toContain("void CheckEnv(std::monostate);");
		expect(header).toContain(
			"void CheckStatus( std::monostate, RE::TESObjectREFR* player, RE::TESObjectREFR* lootManRef, RE::TESObjectREFR* workshop, bool isOverweight);",
		);
	});

	it("binds both checks once, with the same flags as their sibling natives", () => {
		const bindings = code(binding);
		expect(bindings).toContain('vm->BindNativeMethod("LTMN2:LootMan"sv, "CheckEnv"sv, &CheckEnv, false, false);');
		expect(bindings).toContain(
			'vm->BindNativeMethod("LTMN2:LootMan"sv, "CheckStatus"sv, &CheckStatus, false, false);',
		);
		expect(countOccurrences(bindings, '"CheckEnv"sv')).toBe(1);
		expect(countOccurrences(bindings, '"CheckStatus"sv')).toBe(1);
		expect(bindings.indexOf('"CheckStatus"sv')).toBeLessThan(bindings.indexOf("event=binding_completed"));
	});

	it("exposes the documented console commands as read-only Utils wrappers", () => {
		expect(utilsScript).toMatch(/^;[^\r\n]*\r?\nFunction CheckEnv\(\) global\r?$/m);
		expect(utilsScript).toMatch(/^;[^\r\n]*\r?\n(?:;[^\r\n]*\r?\n)*Function CheckStatus\(\) global\r?$/m);

		// Statement by statement, so a property write, an event registration or a
		// second native call in either wrapper changes the list.
		expect(papyrusStatements(extractPapyrusFunction(utilsScript, "CheckEnv"))).toEqual([
			"LTMN2:LootMan.CheckEnv()",
		]);
		expect(papyrusStatements(extractPapyrusFunction(utilsScript, "CheckStatus"))).toEqual([
			"LTMN2:Properties properties = LTMN2:Properties.GetInstance()",
			"If (properties)",
			"LTMN2:LootMan.CheckStatus(Game.GetPlayer(), properties.LootManRef, properties.LootManWorkshopRef, properties.IsOverweight)",
			"Else",
			"LTMN2:LootMan.CheckStatus(Game.GetPlayer(), none, none, false)",
			"EndIf",
		]);

		const troubleshooting = sliceBetween(userGuide, "## Troubleshooting", "## Uninstalling");
		expect(troubleshooting).toContain('cgf "LTMN2:Utils.CheckEnv"');
		expect(troubleshooting).toContain('cgf "LTMN2:Utils.CheckStatus"');
		expect(troubleshooting).toContain("`[LootMan]`");
		expect(troubleshooting).toContain("`lootman.dll` loaded");
	});

	it("queues each check as one task and only captures form ids and plain values in the VM call", () => {
		expect(code(extractCppFunction(consoleSource, "void CheckEnv(std::monostate)"))).toBe(
			'QueueConsoleCheck("env"sv, []() { return BuildEnvLines(); });',
		);
		expect(code(extractCppFunction(consoleSource, "void CheckStatus("))).toBe(
			"const StatusCheckInput input{ player ? player->GetFormID() : 0, lootManRef ? lootManRef->GetFormID() : 0, workshop ? workshop->GetFormID() : 0, isOverweight, }; " +
				'QueueConsoleCheck("status"sv, [input]() { return BuildStatusLines(input); });',
		);
		expect(code(extractCppFunction(consoleSource, "struct StatusCheckInput"))).toBe(
			"RE::TESFormID playerId = 0; RE::TESFormID lootManRefId = 0; RE::TESFormID workshopId = 0; bool isOverweight = false;",
		);

		// The builders run only from those queued lambdas: one definition and one call each.
		expect(countOccurrences(consoleCode, "BuildEnvLines(")).toBe(2);
		expect(countOccurrences(consoleCode, "BuildStatusLines(")).toBe(2);

		// The whole queueing body, so nothing can run the builder, or touch the engine,
		// in the VM call ahead of the hand-over.
		const queue = extractCppFunction(consoleSource, "void QueueConsoleCheck(");
		expect(code(queue)).toBe(
			"auto* taskInterface = F4SE::GetTaskInterface(); if (!taskInterface) { REX::ERROR( " +
				'"source=native component=console_check event=check_skipped check={} reason=task_interface_missing", check); return; } ' +
				"try { taskInterface->AddTask([check, buildLines]() { try { WriteConsoleCheckLines(buildLines()); } " +
				'catch (const std::exception& e) { LogConsoleCheckFailure(check, "check_failed"sv, e.what()); } ' +
				'catch (...) { LogConsoleCheckFailure(check, "check_failed"sv, "unknown"); } }); } ' +
				'catch (const std::exception& e) { LogConsoleCheckFailure(check, "check_not_queued"sv, e.what()); } ' +
				'catch (...) { LogConsoleCheckFailure(check, "check_not_queued"sv, "unknown"); }',
		);
		// The builder is named three times in the whole module: the parameter, the
		// capture and the one call inside the task.
		expect(consoleCode.match(/\bbuildLines\b/g)).toHaveLength(3);
		expect(countOccurrences(consoleCode, "AddTask(")).toBe(1);
		expect(consoleCode).not.toMatch(/\bAddUITask\b|\bAddTaskPermanent\b/);

		// Everything that touches the engine or the console happens inside the task,
		// and a failure there is caught and logged before it can reach the task queue.
		const task = code(extractBlockAfter(queue, "taskInterface->AddTask([check, buildLines]()"));
		expect(task).toBe(
			"try { WriteConsoleCheckLines(buildLines()); } " +
				'catch (const std::exception& e) { LogConsoleCheckFailure(check, "check_failed"sv, e.what()); } ' +
				'catch (...) { LogConsoleCheckFailure(check, "check_failed"sv, "unknown"); }',
		);
		expect(countOccurrences(consoleCode, "WriteConsoleCheckLines(")).toBe(2);
		expect(countOccurrences(consoleCode, "buildLines()")).toBe(1);

		// Handing the task over can fail too; that is logged instead of reaching the VM.
		expect(code(queue)).toContain(
			'catch (const std::exception& e) { LogConsoleCheckFailure(check, "check_not_queued"sv, e.what()); } ' +
				'catch (...) { LogConsoleCheckFailure(check, "check_not_queued"sv, "unknown"); }',
		);
	});

	it("prints each line through the null-checked console singleton's format path and mirrors it to the log", () => {
		expect(code(extractCppFunction(consoleSource, "void WriteConsoleCheckLines("))).toBe(
			"auto* console = RE::ConsoleLog::GetSingleton(); for (const auto& line : lines) { " +
				'const auto text = std::format("[LootMan] {} {}", line.topic, line.fields); ' +
				'if (console) { console->Log("{}", text); } ' +
				'REX::INFO("source=native component=console_check event={} {}", line.topic, line.fields); }',
		);
		expect(countOccurrences(consoleCode, "ConsoleLog::GetSingleton()")).toBe(1);
		expect(countOccurrences(consoleCode, "->Log(")).toBe(1);
		expect(consoleCode).not.toMatch(/\b(?:Print|PrintLine|AddString)\s*\(/);
	});

	it("keeps the console module free of state changes and locks", () => {
		for (const mutator of [
			"RemoveItem",
			"AddItem",
			"AddInventoryItem",
			"SetLogLevel",
			"SaveLogLevel",
			"RegisterFor",
			"properties::Update",
			"properties::Initialize",
			"OnUpdateLootManProperty",
			"RememberWorkshopSupplyLink",
			"ForgetWorkshopSupplyLink",
			"ClearWorkshopRuntimeState",
			"MoveInventoryItem",
			"TransferInventoryItems",
			"SetPropertyValue",
		]) {
			expect(consoleCode, `console checks must not call ${mutator}`).not.toContain(mutator);
		}
		for (const lock of ["lock_guard", "unique_lock", "scoped_lock", "shared_lock", "std::mutex", "lootCapacityLock"]) {
			expect(consoleCode, `console checks must not hold ${lock}`).not.toContain(lock);
		}
		expect(consoleCode).not.toMatch(/\.(?:generic_)?(?:u8)?string\(\)/);
	});

	it("calls nothing beyond the read-only functions the checks were reviewed with", () => {
		// A new call, engine or plugin, has to be added here on purpose. The module's
		// own function names appear because their definitions match too.
		const allowed = new Set([
			"->AddTask",
			"->GetFormID",
			"->GetString",
			"->Log",
			".empty",
			".load",
			".pack",
			".push_back",
			".size",
			".store",
			".what",
			"BuildEnvLines",
			"BuildStatusLines",
			"CheckEnv",
			"CheckStatus",
			"DescribeCachedBool",
			"DescribeInstalled",
			"DescribeWeight",
			"DescribeWorkshopHookMode",
			"F4SE::GetPluginVersion",
			"F4SE::GetTaskInterface",
			"GetActorCarryWeight",
			"HasRememberedWorkshopSupplyLinks",
			"IsSharedWorkshopContainerAugmentationInstalled",
			"IsWorkshopMaterialBehaviorInstalled",
			"IsWorkshopMaterialDiagnosticsInstalled",
			"LogConsoleCheckFailure",
			"QueueConsoleCheck",
			"QuoteDisplayText",
			"RE::ConsoleLog::GetSingleton",
			"RE::GetINISetting",
			"RE::TESForm::GetFormByID",
			"REL::Version::unpack",
			"REX::ERROR",
			"REX::INFO",
			"ResolveReference",
			"SanitizeDiagnosticText",
			"SetRuntimeVersion",
			"TryGetContainerWeightSafe",
			"WriteConsoleCheckLines",
			"buildLines",
			"injection_data::GetLoadedFileNames",
			"injection_data::IsDegraded",
			"log_settings::GetLogLevel",
			"log_settings::GetLogLevelName",
			"log_settings::IsRuntimeProbeEnabled",
			"message_queue::GetTranslationLoadInfo",
			"properties::Get",
			"properties::GetBool",
			"properties::GetInt",
			"properties::IsResolved",
			"runtime_probe::IsEnabled",
			"static_cast",
			"std::format",
			"std::string",
			"std::vector",
		]);
		for (const name of calledNames(consoleSource)) {
			expect(allowed.has(name), `console checks call ${name}, which is not on the reviewed list`).toBe(true);
		}

		// The module's own entry points are on the list only for their definitions, so
		// each is named exactly as often as the reviewed design uses it: the natives and
		// the version setter only where they are defined, the queue helper there and in
		// the two natives, the builders and the writer there and in their one call.
		for (const [name, count] of [
			["CheckEnv(", 1],
			["CheckStatus(", 1],
			["SetRuntimeVersion(", 1],
			["QueueConsoleCheck(", 3],
			["BuildEnvLines(", 2],
			["BuildStatusLines(", 2],
			["WriteConsoleCheckLines(", 2],
		] as const) {
			expect(consoleCode.match(new RegExp(`\\b${name.replace("(", "\\(")}`, "g")), name).toHaveLength(count);
		}
	});

	it("reads the carry weight inputs with the loot pass rules even while the limit is off", () => {
		expect(code(extractCppFunction(consoleSource, "RE::TESObjectREFR* ResolveReference("))).toBe(
			"return formId != 0 ? RE::TESForm::GetFormByID<RE::TESObjectREFR>(formId) : nullptr;",
		);
		expectInOrder(code(buildStatusLines), [
			"auto* player = ResolveReference(input.playerId);",
			"auto* lootManRef = ResolveReference(input.lootManRefId);",
			"auto* workshop = ResolveReference(input.workshopId);",
			"const bool deliverToPlayer = properties::GetBool(properties::loot_is_deliver_to_player, false);",
			"RE::TESObjectREFR* target = deliverToPlayer ? player : workshop;",
			'if (!deliverToPlayer) { limit = std::format("{}", static_cast<float>(properties::GetInt(properties::carry_weight, 1000))); } ' +
				'else if (player) { limit = std::format("{}", GetActorCarryWeight(player)); }',
			"const bool targetRead = target && TryGetContainerWeightSafe(target, targetWeight);",
			"const bool pendingRead = lootManRef && TryGetContainerWeightSafe(lootManRef, pendingWeight);",
			"DescribeCachedBool(properties::enable_carry_weight_limit)",
			'targetRead && pendingRead ? std::format("{}", targetWeight + pendingWeight) : std::string("not_resolved")',
			"input.isOverweight) });",
		]);
		// The capacity builder hands back an empty context while the limit is off.
		expect(consoleCode).not.toContain("BuildLootCapacityContext");

		expect(code(internalHeader)).toContain("bool TryGetContainerWeightSafe(RE::TESObjectREFR* ref, float& outWeight);");
		expect(code(internalHeader)).toContain("float GetActorCarryWeight(RE::TESObjectREFR* actorRef);");
		expect(inventoryAccess).toContain("bool TryGetContainerWeightSafe(TESObjectREFR* ref, float& outWeight)");
		expect(inventoryAccess).toContain("float GetActorCarryWeight(TESObjectREFR* actorRef)");
	});

	it("derives the workshop hook mode from the stored install results", () => {
		expect(code(extractCppFunction(consoleSource, "std::string_view DescribeWorkshopHookMode("))).toBe(
			'if (!behaviorInstalled) { return "disabled"sv; } return sharedContainerInstalled ? "normal"sv : "fallback"sv;',
		);
		const env = code(buildEnvLines);
		expectInOrder(env, [
			"const bool sharedContainerInstalled = IsSharedWorkshopContainerAugmentationInstalled();",
			"const bool behaviorInstalled = IsWorkshopMaterialBehaviorInstalled();",
			"const bool diagnosticsInstalled = IsWorkshopMaterialDiagnosticsInstalled();",
			"DescribeInstalled(sharedContainerInstalled), DescribeInstalled(behaviorInstalled), DescribeInstalled(diagnosticsInstalled), " +
				"DescribeWorkshopHookMode(behaviorInstalled, sharedContainerInstalled), " +
				'HasRememberedWorkshopSupplyLinks() ? "remembered"sv : "none"sv',
		]);

		const header = code(internalHeader);
		for (const accessor of [
			"bool IsSharedWorkshopContainerAugmentationInstalled();",
			"bool IsWorkshopMaterialBehaviorInstalled();",
			"bool IsWorkshopMaterialDiagnosticsInstalled();",
			"bool HasRememberedWorkshopSupplyLinks();",
		]) {
			expect(header).toContain(accessor);
		}

		// The accessors read atomics the install path stores from its own results.
		expect(code(extractCppFunction(hooksSource, "bool IsWorkshopMaterialBehaviorInstalled()"))).toBe(
			"return workshopMaterialBehaviorInstalled.load(std::memory_order_acquire);",
		);
		expect(code(extractCppFunction(hooksSource, "bool IsWorkshopMaterialDiagnosticsInstalled()"))).toBe(
			"return workshopMaterialDiagnosticsInstalled.load(std::memory_order_acquire);",
		);
		expect(code(extractCppFunction(hooksSource, "bool IsSharedWorkshopContainerAugmentationInstalled()"))).toBe(
			"return sharedWorkshopContainerAugmentationInstalled.load(std::memory_order_acquire);",
		);
		const materialInstall = extractCppFunction(hooksSource, "void InstallWorkshopMaterialProbeHooks()");
		expect(countOccurrences(hooksSource, "workshopMaterialBehaviorInstalled.store(")).toBe(1);
		expect(materialInstall).toContain(
			"workshopMaterialBehaviorInstalled.store(behaviorInstalled, std::memory_order_release);",
		);
		expect(countOccurrences(hooksSource, "workshopMaterialDiagnosticsInstalled.store(")).toBe(1);
		expect(materialInstall).toContain(
			"workshopMaterialDiagnosticsInstalled.store(optionalDiagnosticsInstalled, std::memory_order_release);",
		);
	});

	it("records the translation load once, with loaded taken from whether the chosen file opened", () => {
		const loadFile = extractCppFunction(
			messageQueueSource,
			"bool LoadTranslationsFile(const std::filesystem::path& file)",
		);
		const loadFileCode = code(loadFile);
		expect(loadFileCode.startsWith(
			"std::ifstream in(file, std::ios::binary); if (!in.is_open()) { return false; }",
		)).toBe(true);
		expect(loadFileCode.endsWith("return true;")).toBe(true);
		expect(countOccurrences(loadFileCode, "return ")).toBe(2);

		const load = extractCppFunction(messageQueueSource, "void LoadTranslations()");
		const languageRead = code(extractBlockAfter(load, 'if (const auto* setting = RE::GetINISetting("sLanguage:General"); setting)'));
		// The raw value is kept before it is lowercased in place.
		expectInOrder(languageRead, [
			"language = setting->GetString();",
			"loadInfo.languageFound = true;",
			"loadInfo.languageAtLoad = language;",
			"std::transform(",
		]);

		const loadCode = code(load);
		expect(countOccurrences(loadCode, "LoadTranslationsFile(")).toBe(1);
		expectInOrder(loadCode, [
			"TranslationLoadInfo loadInfo;",
			"if (!std::filesystem::exists(file, ec) || ec) { file = dir / \"LootMan_en.txt\"; }",
			"loadInfo.loaded = LoadTranslationsFile(file);",
			"loadInfo.entryCount = translations.size();",
			"(void)REX::UTF16_TO_UTF8(file.filename().native(), loadInfo.fileName);",
			"translationLoadInfo = std::move(loadInfo);",
		]);
		for (const line of stripComments(load).split(/\r?\n/).filter((text) => text.includes("loadInfo"))) {
			expect(line, "the snapshot must not go through path::string()").not.toMatch(
				/\.(?:generic_)?(?:u8)?string\(\)/,
			);
		}

		// Each field is written once, by the statement placed above, and the local is
		// otherwise only declared and moved out, so no later write can overwrite what
		// the load saw.
		for (const field of ["languageFound", "languageAtLoad", "loaded", "entryCount", "fileName"]) {
			expect(loadCode.match(new RegExp(`\\bloadInfo\\.${field}\\b`, "g")), `loadInfo.${field}`).toHaveLength(1);
		}
		expect(loadCode.match(/\bloadInfo\b/g), "loadInfo is declared, written field by field and moved once").toHaveLength(7);
		const queueCode = stripComments(messageQueueSource);
		expect(queueCode.match(/\btranslationLoadInfo\b/g), "declared, published once and returned").toHaveLength(3);
		expect(queueCode).not.toMatch(/\btranslationLoadInfo\s*\./);
		expect(queueCode.match(/\btranslationLoadInfo\s*=/g)).toHaveLength(1);
		expect(code(extractCppFunction(messageQueueHeader, "struct TranslationLoadInfo"))).toBe(
			"bool languageFound = false; std::string languageAtLoad; std::string fileName; bool loaded = false; std::size_t entryCount = 0;",
		);
		expect(code(extractCppFunction(messageQueueSource, "TranslationLoadInfo GetTranslationLoadInfo()"))).toBe(
			"return translationLoadInfo;",
		);
		expect(code(messageQueueHeader)).toContain("TranslationLoadInfo GetTranslationLoadInfo();");

		// The language is read again when the check runs, next to the snapshot.
		expectInOrder(code(buildEnvLines), [
			"const auto translation = message_queue::GetTranslationLoadInfo();",
			'if (const auto* setting = RE::GetINISetting("sLanguage:General"); setting)',
			"translation.loaded,",
			"translation.entryCount,",
		]);
	});

	it("lists only the injection-data files that parsed, in load order, outside the sorted-file slice", () => {
		const initialize = extractCppFunction(injectionSource, "bool Initialize()");
		expectInOrder(initialize, ["degradedMode = false;", "loadedFileNames.clear();", "std::vector<std::filesystem::path> files;"]);

		const sortedFiles = sliceBetween(
			initialize,
			"std::vector<std::filesystem::path> files;",
			"for (const auto& file : files)",
		);
		expect(sortedFiles).not.toContain("loadedFileNames");
		expect(sortedFiles).not.toContain("UTF16_TO_UTF8");

		const loopStart = initialize.indexOf("for (const auto& file : files)");
		const parseCatchHeader = "catch (const nlohmann::json::exception& e)";
		const parseCatch = initialize.indexOf(parseCatchHeader, loopStart);
		expect(parseCatch, "missing the parse failure branch").toBeGreaterThan(loopStart);
		const parseCatchBody = extractOwnedBlock(initialize, parseCatch + parseCatchHeader.length, parseCatchHeader);
		expect(parseCatchBody).toContain("continue;");
		expect(parseCatchBody).not.toContain("loadedFileNames");
		const parseCatchEnd = initialize.indexOf(parseCatchBody, parseCatch) + parseCatchBody.length;

		const append = "loadedFileNames.push_back(std::move(loadedFileName));";
		expect(countOccurrences(injectionSource, "loadedFileNames.push_back(")).toBe(1);
		const appendIndex = initialize.indexOf(append);
		expect(appendIndex, "the name is recorded after the parse succeeded").toBeGreaterThan(parseCatchEnd);
		expect(appendIndex, "the name is recorded before the file's entries are read").toBeLessThan(
			initialize.indexOf("for (const auto& info : info_list)"),
		);
		expect(code(initialize.slice(parseCatchEnd, appendIndex + append.length))).toBe(
			"} std::string loadedFileName; (void)REX::UTF16_TO_UTF8(file.filename().native(), loadedFileName); " + append,
		);

		expect(code(extractCppFunction(injectionSource, "bool IsDegraded()"))).toBe("return degradedMode;");
		expect(code(extractCppFunction(injectionSource, "std::vector<std::string> GetLoadedFileNames()"))).toBe(
			"return loadedFileNames;",
		);
		expect(code(injectionHeader)).toContain("bool IsDegraded(); std::vector<std::string> GetLoadedFileNames();");
		expect(code(buildEnvLines)).toContain("const auto injectionFiles = injection_data::GetLoadedFileNames();");
		expect(code(buildEnvLines)).toContain("injection_data::IsDegraded()");
	});

	it("reports the runtime version captured at plugin load, the log level name and both probe states", () => {
		expectInOrder(mainSource, [
			"F4SE::Init(a_f4se, initInfo);",
			"papyrus_lootman::SetRuntimeVersion(a_f4se->RuntimeVersion());",
			"papyrus->Register(RegisterPapyrus)",
		]);
		expect(code(extractCppFunction(consoleSource, "void SetRuntimeVersion(REL::Version runtimeVersion)"))).toBe(
			"runtimeVersionPacked.store(runtimeVersion.pack(), std::memory_order_release);",
		);
		expect(code(logSettingsHeader)).toContain("std::string_view GetLogLevelName(std::int32_t logLevel);");
		expect(code(buildEnvLines)).toContain(
			"F4SE::GetPluginVersion(), runtimeVersion, log_settings::GetLogLevelName(log_settings::GetLogLevel()), " +
				"log_settings::IsRuntimeProbeEnabled(), runtime_probe::IsEnabled())",
		);
	});

	it("reads settings once at startup and contains JSON numeric overflow without rewriting the file", () => {
		const settings = readWorkspaceFile("commonlibf4-plugin/src/log_settings.cpp");
		const read = sliceBetween(settings, "void ReadSettings(", "bool SaveLogLevel(");
		expect(read.match(/json::parse\(ifs\)/g)).toHaveLength(1);
		expect(read).toMatch(/enableRuntimeProbe = probeIt->get<bool>\(\);[\s\S]*src\.find\("log"\)/);
		expect(read).toMatch(/\*levelIt >= kMinLogLevel && \*levelIt <= kMaxLogLevel[\s\S]*levelIt->get<std::int32_t>/);
		const save = sliceBetween(settings, "bool SaveLogLevel(", "std::int32_t GetLogLevel(");
		for (const body of [read, save]) {
			expect(body).toContain("catch (const nlohmann::json::exception& e)");
		}
		expect(save).toMatch(/reason=parse_failed[\s\S]*return false;[\s\S]*std::ios::trunc/);
		for (const file of ["log_settings", "injection_data", "message_queue"]) {
			const src = readWorkspaceFile("commonlibf4-plugin/src/" + file + ".cpp");
			expect(src).not.toMatch(/\.string\(\)/);
			expect(src).toContain("utility::PathForLog(");
		}
	});

	it("registers the permanent task only after plugin callbacks and drops prior session data on new games", () => {
		const main = readWorkspaceFile("commonlibf4-plugin/src/main.cpp");
		expect(main).toMatch(/RegisterListener\(OnMessage\)[\s\S]*papyrus->Register\(RegisterPapyrus\)[\s\S]*message_queue::Initialize\(\);/);
		expect(main).toMatch(/kPreLoadGame \|\|\s*a_msg->type == F4SE::MessagingInterface::kNewGame[\s\S]*papyrus_lootman::OnPreLoadGame\(\);[\s\S]*properties::ResetForLoad\(terminal_labels::CurrentLoadEpoch\(\)\);[\s\S]*message_queue::Reset\(\);/);
		expect(main).toMatch(/kPostLoadGame \|\|\s*a_msg->type == F4SE::MessagingInterface::kNewGame[\s\S]*terminal_labels::OnPostLoadGame\(\);/);
	});
});
