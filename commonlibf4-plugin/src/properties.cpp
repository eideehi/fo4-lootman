#include "properties.h"
#include "utility.h"
#include "terminal_labels.h"
#include "papyrus_lootman_internal.h"

#include <atomic>
#include <shared_mutex>

namespace properties
{
	// Resolved on the main thread in Initialize() (kGameLoaded) but read from VM worker threads via
	// GetPapyrusProperty(); kept atomic so a reload cannot tear the pointer out from under a reader.
	std::atomic<RE::TESForm*> propertiesQuest = nullptr;
	RE::TESFormID lootManWorkshopID = 0;
	std::uint32_t propertyEpoch = 0;
	// Read-mostly (written only by Initialize()/Update() on MCM/load events) but read per-container from
	// concurrent VM worker threads; a shared_mutex lets those reads run in parallel instead of
	// serializing on an exclusive lock, matching the vendor_chest cache.
	std::shared_mutex lock;
	std::unordered_map<Key, Value> papyrusProperties;

	// Whether the last full update actually reached the Papyrus property object.
	// Read without `lock` because callers only need the outcome of the last full
	// update, not a value snapshot consistent with it.
	std::atomic<bool> valuesResolved{ false };

	// The key the resolution check reads. It has to be a property that is copied
	// straight out of the script object, so the witness reports the one read it
	// stands for: an aggregate such as `enabled_looting_form_type_mask` folds
	// twelve reads into a single value and would report those reads instead.
	constexpr Key kResolutionWitness = enable_lootman;

	bool GetPapyrusProperty(const char* propertyName, RE::BSScript::Variable& outValue)
	{
		const auto scriptName = "LTMN2:Properties"sv;
		auto* quest = propertiesQuest.load(std::memory_order_acquire);
		if (!quest || !propertyName)
		{
			return false;
		}

		auto* gameVM = RE::GameVM::GetSingleton();
		if (!gameVM)
		{
			return false;
		}

		auto vm = gameVM->GetVM().get();
		if (!vm)
		{
			return false;
		}

		// Resolve the bound script instance on the quest object, then read its property slot.
		auto& handles = vm->GetObjectHandlePolicy();
		auto handle = handles.GetHandleForObject(
			static_cast<std::uint32_t>(quest->GetFormType()),
			quest);

		RE::BSTSmartPointer<RE::BSScript::ObjectTypeInfo> typeInfo;
		if (!vm->GetScriptObjectType(scriptName, typeInfo) || !typeInfo)
		{
			return false;
		}

		RE::BSTSmartPointer<RE::BSScript::Object> object;
		if (!vm->FindBoundObject(handle, typeInfo->name.c_str(), false, object, false) || !object)
		{
			return false;
		}

		auto propName = RE::BSFixedString(propertyName);
		auto prop = object->GetProperty(propName);
		if (!prop)
		{
			REX::WARN(
				"source=native component=properties event=property_lookup_failed script=\"{}\" property=\"{}\"",
				scriptName,
				propertyName);
			return false;
		}

		outValue = *prop;
		return true;
	}

	Value GetBoolProperty(const char* propertyName)
	{
		Value result;
		RE::BSScript::Variable value;
		if (GetPapyrusProperty(propertyName, value))
		{
			result.type = boolean;
			result.data.b = RE::BSScript::get<bool>(value);
		}
		return result;
	}

	Value GetIntProperty(const char* propertyName)
	{
		Value result;
		RE::BSScript::Variable value;
		if (GetPapyrusProperty(propertyName, value))
		{
			result.type = integer;
			result.data.i = RE::BSScript::get<std::int32_t>(value);
		}
		return result;
	}

	Value GetFloatProperty(const char* propertyName)
	{
		Value result;
		RE::BSScript::Variable value;
		if (GetPapyrusProperty(propertyName, value))
		{
			result.type = decimal;
			result.data.f = RE::BSScript::get<float>(value);
		}
		return result;
	}

	// Packs the twelve per-form-type looting toggles into one integer. The
	// aggregate is only worth as much as the reads behind it: a toggle that cannot
	// be read carries no value, and folding it in as `false` would publish a
	// resolved-looking mask whose bits are partly guesses. One failed read
	// therefore leaves the whole mask unresolved, so every reader sees that the
	// setting is unknown instead of reading a bit that was never actually read.
	Value BuildEnabledLootingFormTypeMask()
	{
		bool allResolved = true;
		int mask = 0;

		const auto applyToggle = [&](const char* propertyName, const int bit) {
			const auto toggle = GetBoolProperty(propertyName);
			if (toggle.type != boolean)
			{
				allResolved = false;
				return;
			}
			if (toggle.data.b)
			{
				mask |= bit;
			}
		};

		applyToggle("EnableObjectLootingOfACTI", kEnableFormTypeACTI);
		applyToggle("EnableObjectLootingOfALCH", kEnableFormTypeALCH);
		applyToggle("EnableObjectLootingOfAMMO", kEnableFormTypeAMMO);
		applyToggle("EnableObjectLootingOfARMO", kEnableFormTypeARMO);
		applyToggle("EnableObjectLootingOfBOOK", kEnableFormTypeBOOK);
		applyToggle("EnableObjectLootingOfCONT", kEnableFormTypeCONT);
		applyToggle("EnableObjectLootingOfFLOR", kEnableFormTypeFLOR);
		applyToggle("EnableObjectLootingOfINGR", kEnableFormTypeINGR);
		applyToggle("EnableObjectLootingOfKEYM", kEnableFormTypeKEYM);
		applyToggle("EnableObjectLootingOfMISC", kEnableFormTypeMISC);
		applyToggle("EnableObjectLootingOfNPC_", kEnableFormTypeNPC_);
		applyToggle("EnableObjectLootingOfWEAP", kEnableFormTypeWEAP);

		Value result;
		if (!allResolved)
		{
			// Left null on purpose. Readers that ask for the type see an unresolved
			// value; readers that ask for a number get their own default, which is the
			// same answer they already get before the first update publishes anything.
			return result;
		}

		result.type = integer;
		result.data.i = mask;
		return result;
	}

	RE::TESFormID GetObjectReferenceID(const char* propertyName)
	{
		RE::BSScript::Variable value;
		if (!GetPapyrusProperty(propertyName, value))
		{
			return 0;
		}

		// Read the ID while the VM variable still owns the reference.
		auto* ref = RE::BSScript::UnpackVariable<RE::TESObjectREFR>(value);
		RE::TESFormID id = 0;
		unsigned long fault = 0;
		return ref && papyrus_lootman::TryReadFormIDSafe(ref, id, fault) ? id : 0;
	}

	Value Get(const Key key)
	{
		std::shared_lock<std::shared_mutex> guard(lock);
		const auto it = papyrusProperties.find(key);
		return it != papyrusProperties.end() ? it->second : Value();
	}

	bool IsResolved()
	{
		return valuesResolved.load(std::memory_order_acquire);
	}

	bool GetBool(const Key key, const bool defaultValue)
	{
		const auto value = Get(key);
		return value.type == boolean ? value.data.b : defaultValue;
	}

	int GetInt(const Key key, const int defaultValue)
	{
		const auto value = Get(key);
		return value.type == integer ? value.data.i : defaultValue;
	}

	float GetFloat(const Key key, const float defaultValue)
	{
		const auto value = Get(key);
		return value.type == decimal ? value.data.f : defaultValue;
	}

	RE::TESObjectREFR* GetLootManWorkshopRef()
	{
		RE::TESFormID id = 0;
		{
			std::shared_lock<std::shared_mutex> guard(lock);
			id = lootManWorkshopID;
		}
		return id ? RE::TESForm::GetFormByID<RE::TESObjectREFR>(id) : nullptr;
	}

	void ResetForLoad(std::uint32_t epoch)
	{
		std::unique_lock<std::shared_mutex> guard(lock);
		propertyEpoch = epoch;
		valuesResolved.store(false, std::memory_order_release);
		papyrusProperties.clear();
		lootManWorkshopID = 0;
	}

	void Initialize()
	{
		// LTMN_Properties is a fixed quest record in LootMan.esp; native code reads its script properties directly.
		auto* quest = utility::LookupForm("LootMan.esp|000F9A");
		propertiesQuest.store(quest, std::memory_order_release);
		ResetForLoad(terminal_labels::CurrentLoadEpoch());
		if (!quest)
		{
			REX::WARN("source=native component=properties event=properties_quest_resolution_failed form=LootMan.esp|000F9A");
		}
	}

	void Update(const char* key, std::uint32_t epoch)
	{
		const auto updateProperty = std::string(key ? key : "");
		const bool updateAll = updateProperty.empty();
		// Collect first, then publish under lock so readers never observe partially refreshed settings.
		std::unordered_map<Key, Value> updates;
		RE::TESFormID updatedLootManWorkshopID = 0;
		bool updateLootManWorkshopRef = false;

		auto propertyName = "IsInstalled";
		if (updateAll || propertyName == updateProperty)
		{
			updates[is_installed] = GetBoolProperty(propertyName);
		}

		propertyName = "IsInitialized";
		if (updateAll || propertyName == updateProperty)
		{
			updates[is_initialized] = GetBoolProperty(propertyName);
		}

		propertyName = "IsUninstalled";
		if (updateAll || propertyName == updateProperty)
		{
			updates[is_uninstalled] = GetBoolProperty(propertyName);
		}

		propertyName = "MaxItemsProcessedPerThread";
		if (updateAll || propertyName == updateProperty)
		{
			updates[max_items_processed_per_thread] = GetIntProperty(propertyName);
		}

		propertyName = "MaxLootableObjectsPerPass";
		if (updateAll || propertyName == updateProperty)
		{
			updates[max_lootable_objects_per_pass] = GetIntProperty(propertyName);
		}

		propertyName = "MaxContainersPerPass";
		if (updateAll || propertyName == updateProperty)
		{
			updates[max_containers_per_pass] = GetIntProperty(propertyName);
		}

		propertyName = "MaxActorsPerPass";
		if (updateAll || propertyName == updateProperty)
		{
			updates[max_actors_per_pass] = GetIntProperty(propertyName);
		}

		propertyName = "MaxActivationRefsPerPass";
		if (updateAll || propertyName == updateProperty)
		{
			updates[max_activation_refs_per_pass] = GetIntProperty(propertyName);
		}

		propertyName = "UseLootingTimeBudget";
		if (updateAll || propertyName == updateProperty)
		{
			updates[use_looting_time_budget] = GetBoolProperty(propertyName);
		}

		propertyName = "LootingTimeBudgetMs";
		if (updateAll || propertyName == updateProperty)
		{
			updates[looting_time_budget_ms] = GetFloatProperty(propertyName);
		}

		if (updateAll || updateProperty.rfind("EnableObjectLootingOf", 0) == 0)
		{
			updates[enabled_looting_form_type_mask] = BuildEnabledLootingFormTypeMask();
		}

		propertyName = "LootingRange";
		if (updateAll || propertyName == updateProperty)
		{
			updates[looting_range] = GetFloatProperty(propertyName);
		}

		propertyName = "EnableLootingInSettlement";
		if (updateAll || propertyName == updateProperty)
		{
			updates[enable_looting_in_settlement] = GetBoolProperty(propertyName);
		}

		propertyName = "LootableInventoryItemType";
		if (updateAll || updateProperty.rfind("EnableInventoryLootingOf", 0) == 0)
		{
			// Papyrus stores UI-facing booleans, then recomputes this aggregate bitmask before notifying native code.
			updates[lootable_inventory_item_type] = GetIntProperty(propertyName);
		}

		propertyName = "LootingLegendaryOnly";
		if (updateAll || propertyName == updateProperty)
		{
			updates[looting_legendary_only] = GetBoolProperty(propertyName);
		}

		propertyName = "AlwaysLootingExplosives";
		if (updateAll || propertyName == updateProperty)
		{
			updates[always_looting_explosives] = GetBoolProperty(propertyName);
		}

		propertyName = "AlwaysLootingClothing";
		if (updateAll || propertyName == updateProperty)
		{
			updates[always_looting_clothing] = GetBoolProperty(propertyName);
		}

		propertyName = "CarryWeight";
		if (updateAll || propertyName == updateProperty)
		{
			updates[carry_weight] = GetIntProperty(propertyName);
		}

		propertyName = "EnableCarryWeightLimit";
		if (updateAll || propertyName == updateProperty)
		{
			updates[enable_carry_weight_limit] = GetBoolProperty(propertyName);
		}

		propertyName = "LootIsDeliverToPlayer";
		if (updateAll || propertyName == updateProperty)
		{
			updates[loot_is_deliver_to_player] = GetBoolProperty(propertyName);
		}

		propertyName = "DisplayPickupMessage";
		if (updateAll || propertyName == updateProperty)
		{
			updates[display_pickup_message] = GetBoolProperty(propertyName);
		}

		propertyName = "LootableALCHItemType";
		if (updateAll || updateProperty.rfind("EnableALCHItem", 0) == 0)
		{
			updates[lootable_alch_item_type] = GetIntProperty(propertyName);
		}

		propertyName = "LootableBOOKItemType";
		if (updateAll || updateProperty.rfind("EnableBOOKItem", 0) == 0)
		{
			updates[lootable_book_item_type] = GetIntProperty(propertyName);
		}

		propertyName = "LootableMISCItemType";
		if (updateAll || updateProperty.rfind("EnableMISCItem", 0) == 0)
		{
			updates[lootable_misc_item_type] = GetIntProperty(propertyName);
		}

		propertyName = "LootableWEAPItemType";
		if (updateAll || updateProperty.rfind("EnableWEAPItem", 0) == 0)
		{
			updates[lootable_weap_item_type] = GetIntProperty(propertyName);
		}

		propertyName = "EnableLootMan";
		if (updateAll || propertyName == updateProperty)
		{
			updates[enable_lootman] = GetBoolProperty(propertyName);
		}

		propertyName = "DisplaySystemMessage";
		if (updateAll || propertyName == updateProperty)
		{
			updates[display_system_message] = GetBoolProperty(propertyName);
		}

		propertyName = "PlayPickupSound";
		if (updateAll || propertyName == updateProperty)
		{
			updates[play_pickup_sound] = GetBoolProperty(propertyName);
		}

		propertyName = "PlayContainerAnimation";
		if (updateAll || propertyName == updateProperty)
		{
			updates[play_container_animation] = GetBoolProperty(propertyName);
		}

		propertyName = "AutomaticallyLinkAndUnlinkToWorkshop";
		if (updateAll || propertyName == updateProperty)
		{
			updates[automatically_link_and_unlink_to_workshop] = GetBoolProperty(propertyName);
		}

		propertyName = "UnlockLockedContainer";
		if (updateAll || propertyName == updateProperty)
		{
			updates[unlock_locked_container] = GetBoolProperty(propertyName);
		}

		propertyName = "LootManWorkshopRef";
		if (updateAll || propertyName == updateProperty)
		{
			updateLootManWorkshopRef = true;
			updatedLootManWorkshopID = GetObjectReferenceID(propertyName);
			if (!updatedLootManWorkshopID)
			{
				REX::WARN(
					"source=native component=properties event=native_property_resolution_failed script=LTMN2:Properties property=\"{}\"",
					propertyName);
			}
		}

		if (updates.empty() && !updateLootManWorkshopRef)
		{
			// Unknown property names are ignored so Papyrus can call the hook for every MCM setting safely.
			return;
		}

		std::unique_lock<std::shared_mutex> guard(lock);
		// A VM read that straddles a load must not overwrite the incoming session.
		if (epoch != propertyEpoch)
		{
			return;
		}
		for (auto& [propertyKey, value] : updates)
		{
			papyrusProperties[propertyKey] = value;
		}
		if (updateLootManWorkshopRef)
		{
			lootManWorkshopID = updatedLootManWorkshopID;
		}
		if (updateAll)
		{
			// A full update that could not reach the property object leaves every value
			// null, and the typed accessors then return their caller's defaults. Record
			// which of the two happened so readers can tell a real setting from a
			// fallback.
			const auto witness = updates.find(kResolutionWitness);
			valuesResolved.store(
				witness != updates.end() && witness->second.type != null,
				std::memory_order_release);
		}
	}
}
