#include "papyrus_lootman_internal.h"

#include <cstdint>
#include <mutex>
#include <unordered_map>

#include "injection_data.h"

namespace papyrus_lootman
{
	using namespace RE;

	std::unordered_map<std::uint32_t, std::uint32_t> itemTypeCache;
	std::once_flag itemTypeCacheInitFlag;

	struct ItemTypeProbe
	{
		const TESForm* form;
		ENUM_FORM_ID type;
		TESFormID formID = 0;
		std::uint32_t itemType = 0;
	};

	static void ClassifyItemTypeCall(void* opaque)
	{
		const auto classify = [](const TESForm* form, ENUM_FORM_ID type) -> std::uint32_t
		{
			if (type == ENUM_FORM_ID::kALCH)
			{
				if (MatchesAny(form, injection_data::alch_type_alcohol)) return alcohol;
				if (MatchesAny(form, injection_data::alch_type_chemistry)) return chemistry;
				if (MatchesAny(form, injection_data::alch_type_food)) return food;
				if (MatchesAny(form, injection_data::alch_type_nuka_cola)) return nuka_cola;
				if (MatchesAny(form, injection_data::alch_type_stimpak)) return stimpak;
				if (MatchesAny(form, injection_data::alch_type_syringe_ammo)) return syringe_ammo;
				if (MatchesAny(form, injection_data::alch_type_water)) return water;
				return other_alchemy;
			}
			if (type == ENUM_FORM_ID::kBOOK)
			{
				if (MatchesAny(form, injection_data::book_type_perk_magazine)) return perkmagazine;
				return other_book;
			}
			if (type == ENUM_FORM_ID::kMISC)
			{
				if (MatchesAny(form, injection_data::misc_type_bobblehead)) return bobblehead;
				return other_miscellaneous;
			}
			if (type == ENUM_FORM_ID::kWEAP)
			{
				if (MatchesAny(form, injection_data::weap_type_grenade)) return grenade;
				if (MatchesAny(form, injection_data::weap_type_mine)) return mine;
				return other_weapon;
			}
			return 0;
		};

		auto& probe = *static_cast<ItemTypeProbe*>(opaque);
		probe.formID = probe.form->formID;
		probe.itemType = classify(probe.form, probe.type);
	}

	void BuildItemTypeCache()
	{
		auto* dataHandler = TESDataHandler::GetSingleton();
		if (!dataHandler)
		{
			return;
		}

		const auto& alchemyForms = dataHandler->GetFormArray<AlchemyItem>();
		const auto& bookForms = dataHandler->GetFormArray<TESObjectBOOK>();
		const auto& miscForms = dataHandler->GetFormArray<TESObjectMISC>();
		const auto& weaponForms = dataHandler->GetFormArray<TESObjectWEAP>();

		itemTypeCache.clear();
		itemTypeCache.reserve(alchemyForms.size() + bookForms.size() + miscForms.size() + weaponForms.size());

		// Catch a bad form ID or a re-raised keyword fault before it can escape
		// std::call_once. A failed probe stays uncached for the usual per-item check.
		const auto cacheForms = [](const auto& forms, ENUM_FORM_ID type)
		{
			for (auto* form : forms)
			{
				ItemTypeProbe probe{ form, type };
				if (form && ExecuteSehCallSafe(&ClassifyItemTypeCall, &probe))
				{
					itemTypeCache.insert_or_assign(probe.formID, probe.itemType);
				}
			}
		};
		cacheForms(alchemyForms, ENUM_FORM_ID::kALCH);
		cacheForms(bookForms, ENUM_FORM_ID::kBOOK);
		cacheForms(miscForms, ENUM_FORM_ID::kMISC);
		cacheForms(weaponForms, ENUM_FORM_ID::kWEAP);
	}

	void EnsureItemTypeCache()
	{
		std::call_once(itemTypeCacheInitFlag, &BuildItemTypeCache);
	}

	ALCH GetALCHType(const TESForm* form)
	{
		if (form)
		{
			const auto it = itemTypeCache.find(form->formID);
			if (it != itemTypeCache.end())
			{
				return static_cast<ALCH>(it->second);
			}
		}

		if (MatchesAny(form, injection_data::alch_type_alcohol)) return alcohol;
		if (MatchesAny(form, injection_data::alch_type_chemistry)) return chemistry;
		if (MatchesAny(form, injection_data::alch_type_food)) return food;
		if (MatchesAny(form, injection_data::alch_type_nuka_cola)) return nuka_cola;
		if (MatchesAny(form, injection_data::alch_type_stimpak)) return stimpak;
		if (MatchesAny(form, injection_data::alch_type_syringe_ammo)) return syringe_ammo;
		if (MatchesAny(form, injection_data::alch_type_water)) return water;
		return other_alchemy;
	}

	BOOK GetBOOKType(const TESForm* form)
	{
		if (form)
		{
			const auto it = itemTypeCache.find(form->formID);
			if (it != itemTypeCache.end())
			{
				return static_cast<BOOK>(it->second);
			}
		}

		if (MatchesAny(form, injection_data::book_type_perk_magazine)) return perkmagazine;
		return other_book;
	}

	MISC GetMISCType(const TESForm* form)
	{
		if (form)
		{
			const auto it = itemTypeCache.find(form->formID);
			if (it != itemTypeCache.end())
			{
				return static_cast<MISC>(it->second);
			}
		}

		if (MatchesAny(form, injection_data::misc_type_bobblehead)) return bobblehead;
		return other_miscellaneous;
	}

	WEAP GetWEAPType(const TESForm* form)
	{
		if (form)
		{
			const auto it = itemTypeCache.find(form->formID);
			if (it != itemTypeCache.end())
			{
				return static_cast<WEAP>(it->second);
			}
		}

		if (MatchesAny(form, injection_data::weap_type_grenade)) return grenade;
		if (MatchesAny(form, injection_data::weap_type_mine)) return mine;
		return other_weapon;
	}
}
