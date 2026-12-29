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

describe("system message policy", () => {
	const systemScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/System.psc");
	const mcmScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/MCM.psc");
	const lootManScript = readWorkspaceFile("papyrus/Scripts/Source/User/LTMN2/LootMan.psc");
	const papyrusBinding = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman.cpp");
	const nativeNotifications = readWorkspaceFile("commonlibf4-plugin/src/papyrus_lootman_notifications.cpp");
	const messageQueue = readWorkspaceFile("commonlibf4-plugin/src/message_queue.cpp");
	const messageQueueHeader = readWorkspaceFile("commonlibf4-plugin/src/message_queue.h");
	const keybinds = JSON.parse(readWorkspaceFile("packaging/resources/lootman/common/MCM/Config/LootMan/keybinds.json")) as {
		keybinds: Array<{ id: string }>;
	};

	it("keeps duplicate suppression per system message id for repeated status reports", () => {
		const showMessage = extractPapyrusFunction(systemScript, "ShowMessage");
		const update = extractPapyrusFunction(systemScript, "Update");
		const firstOverweightBranch = /If \(!wasOverweight && overweight\)([\s\S]*?)ElseIf \(wasOverweight && overweight\)/.exec(update);

		expect(systemScript).toContain("Function ShowMessage(int messageId, float interval = 30.0, int maxDisplayCount = 0)");
		expect(showMessage).toContain("If (!properties.EnableLootMan)");
		expect(showMessage).toContain("int arrayIndex = messageId - 1");
		expect(showMessage).toContain("messageDisplayCount[arrayIndex]");
		expect(showMessage).toContain("lastMessageDisplayTime[arrayIndex]");
		expect(showMessage).toContain("If (maxDisplayCount > 0 && count >= maxDisplayCount)");
		expect(showMessage).toContain("If (count > 0 && (time - lastMessageDisplayTime[arrayIndex]) < interval)");
		expect(showMessage).toContain("messageDisplayCount[arrayIndex] = count + 1");
		expect(showMessage).toContain("lastMessageDisplayTime[arrayIndex] = time");
		expect(showMessage).toMatch(/ResetMessageThrottleIfExpired\(arrayIndex, time\)\s+int count = messageDisplayCount/);
		expect(update).not.toContain("ResetMessageThrottleIfExpired");

		expect(systemScript).toContain("ShowMessage(MESSAGE_REMIND_NOT_LOOTING_IN_SETTLEMENT)");
		expect(systemScript).toContain("ShowMessage(MESSAGE_HAS_OVERWEIGHT)");
		expect(systemScript).not.toContain("ShowMessage(MESSAGE_LINKED_TO_WORKSHOP)");
		expect(systemScript).not.toContain("ShowMessage(MESSAGE_UNLINKED_TO_WORKSHOP)");
		expect(firstOverweightBranch, "missing initial overweight branch").not.toBeNull();
		expect(firstOverweightBranch![1]!).toContain("ShowMessage(MESSAGE_HAS_OVERWEIGHT)");
	});

	it("routes state-change feedback through the immediate path", () => {
		expect(keybinds.keybinds.map((keybind) => keybind.id)).toEqual([
			"ToggleEnableLootMan",
			"OpenLootManInventory",
			"ToggleLinkToWorkshop",
			"ExecuteLooting",
			"DumpNearbyObjectDiagnostics",
		]);

		const toggleEnable = extractPapyrusFunction(mcmScript, "ToggleEnableLootManInternal");
		expect(toggleEnable).toContain("system.ShowMessageImmediate(system.MESSAGE_ENABLED)");
		expect(toggleEnable).toContain("system.ShowMessageImmediate(system.MESSAGE_DISABLED)");
		expect(toggleEnable).not.toContain("system.ShowMessage(");

		const toggleWorkshop = extractPapyrusFunction(mcmScript, "ToggleLinkToWorkshopInternal");
		expect(toggleWorkshop).toContain("system.ShowWorkshopMessageImmediate(system.MESSAGE_LINKED_TO_WORKSHOP, workshop.myLocation)");
		expect(toggleWorkshop).toContain("system.ShowWorkshopMessageImmediate(system.MESSAGE_UNLINKED_TO_WORKSHOP, workshopLocation)");
		expect(toggleWorkshop).toContain("system.ShowMessageImmediate(system.MESSAGE_WORKSHOP_NOT_FOUND)");

		const timer = extractPapyrusEvent(mcmScript, "OnTimer");
		expect(timer).toContain("FinishUtility(false, MoveItemsFrom, MoveItemsTo, MoveItemsType)");
		expect(timer).toContain("FinishUtility(true, ScrapItemsFrom, 0, ScrapItemsType)");
		const holotape = extractPapyrusFunction(mcmScript, "RunHolotapeUtility");
		expect(holotape).not.toMatch(/ShowMessage|FinishUtility/);
		const finish = extractPapyrusFunction(mcmScript, "FinishUtility");
		for (const body of [holotape, finish]) {
			expect(body).toContain("int messageId = DispatchUtility(scrap, source, destination, itemType)");
		}
		expect(finish).toMatch(/SetUtilityBusy\(false\)\s+If \(messageId > 0 && !properties.IsUninstalled\)\s+system.ShowMessageImmediate\(messageId\)/);
		expect(finish).not.toContain("system.ShowMessage(");

		const settingChange = extractPapyrusFunction(mcmScript, "ApplySettingSideEffects");
		expect(settingChange).toContain("system.ShowWorkshopMessageImmediate(system.MESSAGE_LINKED_TO_WORKSHOP, workshop.myLocation)");
		expect(settingChange).toContain("system.ShowWorkshopMessageImmediate(system.MESSAGE_UNLINKED_TO_WORKSHOP, removedWorkshopLocation)");

		expect(systemScript).toContain("ShowWorkshopMessageImmediate(MESSAGE_LINKED_TO_WORKSHOP, currentWorkshop.myLocation)");
		expect(systemScript).toContain("ShowWorkshopMessageImmediate(MESSAGE_UNLINKED_TO_WORKSHOP, autoLinkedWorkshopLocation)");
		expect(systemScript).toContain("ShowWorkshopMessageImmediate(MESSAGE_UNLINKED_TO_WORKSHOP, oldWorkshop.myLocation)");
	});

	it("reports a missing workshop and only announces completion after dispatching the utility", () => {
		const move = extractPapyrusFunction(mcmScript, "MoveItemsInternal");
		expect(move).toContain("!fromInventory && source == INVENTORY_WORKSHOP");
		expect(move).toContain("!toInventory && destination == INVENTORY_WORKSHOP");
		expect(move).toMatch(/fromInventory == toInventory\)\s+Return 0/);
		const scrap = extractPapyrusFunction(mcmScript, "ScrapItemsInternal");
		expect(scrap).toContain("!fromInventory && source == INVENTORY_WORKSHOP");
		for (const body of [move, scrap]) {
			expect(body).toMatch(/Return system.MESSAGE_WORKSHOP_NOT_FOUND[\s\S]+If \(properties.IsUninstalled\)\s+Return 0\s+EndIf\s+LTMN2:Utils\.\w+InventoryItems\(.*\)\s+Return system.MESSAGE_UTILITY_PROCESS_COMPLETE/);
		}
	});

	it("keeps immediate system messages out of duplicate throttle state", () => {
		const immediate = extractPapyrusFunction(systemScript, "ShowMessageImmediate");

		expect(immediate).toContain("CanShowSystemMessage(messageId)");
		expect(immediate).toContain("LTMN2:LootMan.ShowSystemMessage(messageId)");
		expect(immediate).not.toContain("properties.EnableLootMan");
		expect(immediate).not.toContain("messageDisplayCount");
		expect(immediate).not.toContain("lastMessageDisplayTime");
	});

	it("lets localized system messages bypass pickup pacing in native queue", () => {
		const take = /bool\s+TakeNextMessage\([^)]*\)\s*\{([\s\S]*?)\n\t\t\}/.exec(messageQueue)?.[1] ?? "";
		expect(take.match(/lock\(queueMutex\)/g)).toHaveLength(1);
		expect(take).toMatch(/queue\.empty\(\)[\s\S]*return false;[\s\S]*PendingMessageType::localizedText[\s\S]*queue\.erase\(it\);[\s\S]*return true;/);
		expect(take.slice(0, take.indexOf("return true;"))).not.toContain("lastPickupDisplayTime");
		expect(take).toMatch(/return true;[\s\S]*now - lastPickupDisplayTime < kDisplayInterval[\s\S]*return false;[\s\S]*queue\.pop_front\(\);[\s\S]*lastPickupDisplayTime = now;/);
	});

	it("routes workshop link feedback through named immediate messages", () => {
		const workshopImmediate = extractPapyrusFunction(systemScript, "ShowWorkshopMessageImmediate");

		expect(lootManScript).toContain("Function ShowSystemMessageWithName(int messageId, Form nameSource) global native");
		expect(papyrusBinding).toContain("\"ShowSystemMessageWithName\"sv");
		expect(papyrusBinding).toContain("&ShowSystemMessageWithName");

		expect(nativeNotifications).toContain("void ShowSystemMessageWithName(std::monostate, std::int32_t messageId, TESForm* nameSource)");
		expect(nativeNotifications).toContain("GetFormName(nameSource)");
		expect(nativeNotifications).toContain("$LTMN_SYSTEM_MESSAGE_LINKED_TO_WORKSHOP_NAMED");
		expect(nativeNotifications).toContain("$LTMN_SYSTEM_MESSAGE_UNLINKED_TO_WORKSHOP_NAMED");
		expect(nativeNotifications).toContain("{workshopName}");
		expect(nativeNotifications).toContain("ShowSystemMessage(std::monostate{}, messageId)");

		expect(workshopImmediate).toContain("CanShowSystemMessage(messageId)");
		expect(workshopImmediate).toContain("LTMN2:LootMan.ShowSystemMessageWithName(messageId, workshopLocation)");
		expect(workshopImmediate).not.toContain("messageDisplayCount");
		expect(workshopImmediate).not.toContain("lastMessageDisplayTime");

		expect(systemScript).toContain("Location Function GetAutoLinkedWorkshopLocation()");
		expect(systemScript).toContain("ShowWorkshopMessageImmediate(MESSAGE_UNLINKED_TO_WORKSHOP, autoLinkedWorkshopLocation)");
		expect(systemScript).toContain("ShowWorkshopMessageImmediate(MESSAGE_UNLINKED_TO_WORKSHOP, oldWorkshop.myLocation)");
		expect(systemScript).toContain("ShowWorkshopMessageImmediate(MESSAGE_LINKED_TO_WORKSHOP, currentWorkshop.myLocation)");

		expect(mcmScript).toContain("removedWorkshopLocation = system.GetAutoLinkedWorkshopLocation()");
		expect(mcmScript).toContain("system.ShowWorkshopMessageImmediate(system.MESSAGE_UNLINKED_TO_WORKSHOP, removedWorkshopLocation)");
		expect(mcmScript).toContain("system.ShowWorkshopMessageImmediate(system.MESSAGE_UNLINKED_TO_WORKSHOP, workshopLocation)");
		expect(mcmScript).toContain("system.ShowWorkshopMessageImmediate(system.MESSAGE_LINKED_TO_WORKSHOP, workshop.myLocation)");
		expect(mcmScript).not.toContain("system.ShowMessageImmediate(system.MESSAGE_LINKED_TO_WORKSHOP)");
		expect(mcmScript).not.toContain("system.ShowMessageImmediate(system.MESSAGE_UNLINKED_TO_WORKSHOP)");

		expect(messageQueueHeader).toContain("struct TextReplacement");
		expect(messageQueue).toContain("std::vector<TextReplacement> replacements");
		expect(messageQueue).toContain("std::string SubstituteTokens(std::string_view templateText, const std::vector<TextReplacement>& replacements)");
		expect(messageQueue).toContain("for (const auto& replacement : replacements)");
		expect(messageQueue).toContain("return SubstituteTokens(text, msg.replacements);");
	});

	it("drops queued utility and delivery work after uninstall and checks again before restarting timers", () => {
		const timer = extractPapyrusEvent(systemScript, "OnTimer");
		expect(timer).toMatch(/ElseIf \(properties\.IsUninstalled\)\s*Return\s*ElseIf \(aiTimerId == TIMER_LOOTING\)/);
		expect(timer).toMatch(/Update\(\)\s*If \(!properties\.IsUninstalled\)\s*StartTimer\(1, TIMER_UPDATE\)/);
		expect(extractPapyrusFunction(systemScript, "ResetLootingTimer")).toContain("!properties.IsUninstalled &&");
		const queued = extractPapyrusEvent(mcmScript, "OnTimer");
		expect(queued).toMatch(/properties\.IsUninstalled\)\s*SetUtilityBusy\(false\)\s*Return[\s\S]*FinishUtility\(false,/);
		const uninstall = extractPapyrusFunction(mcmScript, "Uninstall");
		expect(uninstall).toMatch(/CancelTimer\(TIMER_MOVE_ITEMS\)\s*CancelTimer\(TIMER_SCRAP_ITEMS\)\s*SetUtilityBusy\(false\)\s*system\.Uninstall\(\)/);
		const shipment = extractPapyrusEvent(systemScript, "ObjectReference.OnItemAdded");
		expect(shipment).toMatch(/available = akSender\.GetItemCount\(akBaseItem\)\s*If \(available <= 0 \|\| properties\.IsUninstalled\)\s*Return/);
		expect(shipment).toMatch(/If \(aiItemCount > available\)\s*aiItemCount = available[\s\S]*akSender\.RemoveItem/);
	});
});
