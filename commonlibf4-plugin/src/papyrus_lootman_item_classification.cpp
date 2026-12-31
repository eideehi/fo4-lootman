#include "papyrus_lootman_internal.h"

#include <cstdint>

#include "injection_data.h"

namespace injection_data
{
	void IndexItemTypes(ItemTypeCache<RE::TESForm>& cache)
	{
		auto* data = RE::TESDataHandler::GetSingleton();
		if (!data) return;
		const auto index = [&cache](const auto& forms, ItemClass group)
		{
			for (const auto* form : forms)
			{
				RE::TESFormID id{};
				unsigned long fault{};
				if (form && papyrus_lootman::TryReadFormIDSafe(form, id, fault))
					cache.Register(group, id, form);
			}
		};
		index(data->GetFormArray<RE::AlchemyItem>(), ItemClass::alchemy);
		index(data->GetFormArray<RE::TESObjectBOOK>(), ItemClass::book);
		index(data->GetFormArray<RE::TESObjectMISC>(), ItemClass::misc);
		index(data->GetFormArray<RE::TESObjectWEAP>(), ItemClass::weapon);
	}
}

namespace papyrus_lootman
{
	using namespace RE;
	using injection_data::ItemClass;

	template<class Compute>
	static auto Classify(const TESForm* form, ItemClass group, Compute compute)
	{
		if (!form) return compute();
		TESFormID id{};
		unsigned long fault{};
		if (!TryReadFormIDSafe(form, id, fault)) RaiseMatchProbeException(fault);

		// Only plain values cross compute(): MatchesAny may re-raise a keyword
		// fault under /EHsc. Fetch the live generation again before caching.
		const auto cached = injection_data::CurrentItemTypes()->Find(group, id, form);
		if (cached.type) return static_cast<decltype(compute())>(cached.type);
		const auto type = compute();
		if (cached.generation) injection_data::CurrentItemTypes()->Store(id, cached.generation, type);
		return type;
	}

	ALCH GetALCHType(const TESForm* form)
	{
		return Classify(form, ItemClass::alchemy, [form] {
			if (MatchesAny(form, injection_data::alch_type_alcohol)) return alcohol;
			if (MatchesAny(form, injection_data::alch_type_chemistry)) return chemistry;
			if (MatchesAny(form, injection_data::alch_type_food)) return food;
			if (MatchesAny(form, injection_data::alch_type_nuka_cola)) return nuka_cola;
			if (MatchesAny(form, injection_data::alch_type_stimpak)) return stimpak;
			if (MatchesAny(form, injection_data::alch_type_syringe_ammo)) return syringe_ammo;
			if (MatchesAny(form, injection_data::alch_type_water)) return water;
			return other_alchemy;
		});
	}

	BOOK GetBOOKType(const TESForm* form)
	{
		return Classify(form, ItemClass::book, [form] {
			if (MatchesAny(form, injection_data::book_type_perk_magazine)) return perkmagazine;
			return other_book;
		});
	}

	MISC GetMISCType(const TESForm* form)
	{
		return Classify(form, ItemClass::misc, [form] {
			if (MatchesAny(form, injection_data::misc_type_bobblehead)) return bobblehead;
			return other_miscellaneous;
		});
	}

	WEAP GetWEAPType(const TESForm* form)
	{
		return Classify(form, ItemClass::weapon, [form] {
			if (MatchesAny(form, injection_data::weap_type_grenade)) return grenade;
			if (MatchesAny(form, injection_data::weap_type_mine)) return mine;
			return other_weapon;
		});
	}
}
