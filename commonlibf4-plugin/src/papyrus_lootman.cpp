#include "holotape_rules.h"
#include "papyrus_lootman_internal.h"
#include "recent_loot.h"
#include "japanese_search.h"

using namespace std::literals;

namespace papyrus_lootman
{
	void InstallInventoryRebuildHooks()
	{
		InstallEncounterZoneResetSuppressionHooks();
		InstallWorkbenchSharedContainerHooks();
		InstallWorkshopMaterialProbeHooks();
	}

	bool Register(RE::BSScript::IVirtualMachine* vm)
	{
		REX::DEBUG("source=native component=papyrus event=binding_started script=LTMN2:LootMan");

		vm->BindNativeMethod("LTMN2:LootMan"sv, "FindNearestValidWorkshopId"sv,
			&FindNearestValidWorkshopId, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "LogEvent"sv,
			&LogEvent, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ShowSystemMessage"sv,
			&ShowSystemMessage, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ShowSystemMessageWithName"sv,
			&ShowSystemMessageWithName, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "GetLogLevel"sv,
			&GetLogLevel, true, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "SetLogLevel"sv,
			&SetLogLevel, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "GetHexID"sv,
			&GetHexID, true, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "DumpNearbyObjectDiagnostics"sv,
			&DumpNearbyObjectDiagnostics, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "RememberWorkshopSupplyLink"sv,
			&RememberWorkshopSupplyLink, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ForgetWorkshopSupplyLink"sv,
			&ForgetWorkshopSupplyLink, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ResetWorkshopRuntimeState"sv,
			&ResetWorkshopRuntimeState, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "TransferLootableInventoryItems"sv,
			&TransferLootableInventoryItems, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "TransferInventoryItems"sv,
			&TransferInventoryItems, false, false);
		// UI::menuMode and VATS::mode are non-atomic engine state. Keep the query off tasklets.
		vm->BindNativeMethod("LTMN2:LootMan"sv, "IsLootingSafe"sv,
			&IsLootingSafe, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "MoveInventoryItem"sv,
			&MoveInventoryItem, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "MoveInventoryItems"sv,
			&MoveInventoryItems, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "LootNearbyReferences"sv,
			&LootNearbyReferences, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "LootNearbyEnabledReferences"sv,
			&LootNearbyEnabledReferences, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "GetItemRulePage"sv,
			&holotape_rules::Page, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "SetItemRule"sv,
			&holotape_rules::Set, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "GetRecentLootItems"sv,
			&recent_loot::GetRecentLootItems, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "GetRecentSkippedItems"sv,
			&recent_loot::GetRecentSkippedItems, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "StartJapaneseSearch"sv,
			&japanese_search::Start, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "PollJapaneseSearch"sv,
			&japanese_search::Poll, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ScrapInventoryItems"sv,
			&ScrapInventoryItems, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ScrapInventoryItemsWithResults"sv,
			&ScrapInventoryItemsWithResults, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "PlayPickUpSound"sv,
			&PlayPickUpSound, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "FinalizeWorldPickup"sv,
			&FinalizeWorldPickup, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "OnUpdateLootManProperty"sv,
			&OnUpdateLootManProperty, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ShowConfigBool"sv,
			&ShowConfigBool, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ShowConfigInt"sv,
			&ShowConfigInt, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ShowConfigFloat"sv,
			&ShowConfigFloat, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "ShowConfigText"sv,
			&ShowConfigText, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "CheckEnv"sv,
			&CheckEnv, false, false);
		vm->BindNativeMethod("LTMN2:LootMan"sv, "CheckStatus"sv,
			&CheckStatus, false, false);

		REX::DEBUG("source=native component=papyrus event=binding_completed script=LTMN2:LootMan");
		return true;
	}

	void OnPreLoadGame()
	{
		recent_loot::Reset();
		ResetTransientState();
	}
}
