#include "papyrus_lootman_internal.h"

#include <cstdint>
#include <mutex>
#include <unordered_map>

#include "injection_data.h"

namespace papyrus_lootman
{
	using namespace RE;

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

	void BuildItemTypeCache(injection_data::ItemTypeCache& cache)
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

		auto& itemTypeCache = cache.types;
		itemTypeCache.clear();
		itemTypeCache.reserve(alchemyForms.size() + bookForms.size() + miscForms.size() + weaponForms.size());

		// Catch a bad form ID or a re-raised keyword fault before it can escape
		// std::call_once. A failed probe stays uncached for the usual per-item check.
		const auto cacheForms = [&itemTypeCache](const auto& forms, ENUM_FORM_ID type)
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
		cache.ready.store(true);
	}

	void EnsureItemTypeCache()
	{
		const auto cache = injection_data::CurrentItemTypeCache();
		std::call_once(cache->init, &BuildItemTypeCache, std::ref(*cache));
	}

	// An edit can replace the cache after EnsureItemTypeCache. Use the live
	// rules until the next pass has finished building that generation.
	static std::optional<std::uint32_t> CachedType(TESFormID id)
	{
		const auto cache = injection_data::CurrentItemTypeCache();
		if (!cache->ready.load()) return std::nullopt;
		const auto it = cache->types.find(id);
		if (it == cache->types.end()) return std::nullopt;
		return it->second;
	}

	ALCH GetALCHType(const TESForm* form)
	{
		if (form)
		{
			if (const auto type = CachedType(form->formID)) return static_cast<ALCH>(*type);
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
			if (const auto type = CachedType(form->formID)) return static_cast<BOOK>(*type);
		}

		if (MatchesAny(form, injection_data::book_type_perk_magazine)) return perkmagazine;
		return other_book;
	}

	MISC GetMISCType(const TESForm* form)
	{
		if (form)
		{
			if (const auto type = CachedType(form->formID)) return static_cast<MISC>(*type);
		}

		if (MatchesAny(form, injection_data::misc_type_bobblehead)) return bobblehead;
		return other_miscellaneous;
	}

	WEAP GetWEAPType(const TESForm* form)
	{
		if (form)
		{
			if (const auto type = CachedType(form->formID)) return static_cast<WEAP>(*type);
		}

		if (MatchesAny(form, injection_data::weap_type_grenade)) return grenade;
		if (MatchesAny(form, injection_data::weap_type_mine)) return mine;
		return other_weapon;
	}
}
