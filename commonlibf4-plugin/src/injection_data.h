#pragma once

#include <atomic>
#include <functional>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <unordered_map>
#include <vector>

namespace injection_data
{
	// Keys map 1:1 to JSON pointer paths defined in injection_data.cpp.
	enum Key
	{
		include_activation_block,
		include_activator,
		include_featured_item,
		include_quest_item,
		include_unique_item,
		include_legendary_only_exception,
		exclude_form,
		exclude_keyword,
		notify_item,
		alch_type_alcohol,
		alch_type_chemistry,
		alch_type_food,
		alch_type_nuka_cola,
		alch_type_stimpak,
		alch_type_syringe_ammo,
		alch_type_water,
		book_type_perk_magazine,
		misc_type_bobblehead,
		weap_type_grenade,
		weap_type_mine,
	};

	enum Type : std::uint32_t
	{
		kForm = 1 << 0,
		kKeyword = 1 << 1,
		kLocationRefType = 1 << 2,
	};

	enum NotifyCategory : std::uint32_t
	{
		notify_alch = 1 << 0,
		notify_ammo = 1 << 1,
		notify_armo = 1 << 2,
		notify_book = 1 << 3,
		notify_ingr = 1 << 4,
		notify_keym = 1 << 5,
		notify_misc = 1 << 6,
		notify_weap = 1 << 7,
	};

	struct Value
	{
		// Type is treated as a small tag/bitmask describing the active union field.
		Type type;
		RE::TESFormID formID{};

		union Data
		{
			RE::TESForm* form;
			RE::BGSKeyword* keyword;
			RE::BGSLocationRefType* location_ref_type;

			Data() : form(nullptr) {}
		} data;

		Value() : type(kForm) {}

		bool operator==(const Value& other) const
		{
			return type == other.type && formID == other.formID;
		}

		bool IsForm() const { return (type & kForm) != 0 && (type & kKeyword) == 0 && (type & kLocationRefType) == 0; }
		bool IsKeyword() const { return (type & kKeyword) != 0; }
		bool IsLocationRefType() const { return (type & kLocationRefType) != 0; }
	};

	Value Get(Key key);
	RE::TESForm* GetAsForm(Key key);
	RE::BGSKeyword* GetAsKeyword(Key key);
	RE::BGSLocationRefType* GetAsLocationRefType(Key key);

	// Copy-returning helpers for call sites that do not need stable references.
	std::vector<Value> GetList(Key key);
	std::vector<RE::TESForm*> GetAsFormList(Key key);
	std::vector<RE::BGSKeyword*> GetAsKeywordList(Key key);
	std::vector<RE::BGSLocationRefType*> GetAsLocationRefTypeList(Key key);
	// Ref-returning helpers avoid repeated allocations in hot paths.
	// Ref-returning helpers hand out a snapshot-co-owning shared_ptr (not a bare reference) so a
	// holotape edit cannot free the container a worker thread is still reading.
	std::shared_ptr<const std::vector<RE::TESForm*>> GetAsFormListRef(Key key);
	std::shared_ptr<const std::vector<RE::BGSKeyword*>> GetAsKeywordListRef(Key key);
	std::shared_ptr<const std::vector<RE::BGSLocationRefType*>> GetAsLocationRefTypeListRef(Key key);
	std::shared_ptr<const std::unordered_set<RE::TESFormID>> GetFormIDSet(Key key);
	std::shared_ptr<const std::vector<RE::BGSKeyword*>> GetKeywordListRef(Key key);
	std::uint32_t GetNotifyCategoryMask();
	bool GetNotifyLegendaryEquipment();
	bool HasNotifyFilters();

	// Capture engine data at game load. VM edits only copy these values, even
	// when rehashing a set of Value objects or restoring an inherited rule.
	struct RuleTarget
	{
		RE::TESFormID formID{};
		RE::TESForm* form{};
		RE::BGSKeyword* keyword{};
		RE::BGSLocationRefType* locationRefType{};
	};
	RuleTarget ResolveTarget(RE::TESForm* form);
	struct ResolvedData;
	std::shared_ptr<const ResolvedData> PrepareEdit(const std::string& path,
		const std::set<std::string>& ids, const std::function<RuleTarget(const std::string&)>& lookup);
	void Publish(std::shared_ptr<const ResolvedData> next) noexcept;

	struct ItemTypeCache
	{
		std::once_flag init;
		std::atomic<bool> ready{ false };
		std::unordered_map<RE::TESFormID, std::uint32_t> types;
	};
	std::shared_ptr<ItemTypeCache> CurrentItemTypeCache();

	// Initialize reads and normalizes JSON values; LoadInjectionData resolves forms.
	bool Initialize();
	void LoadInjectionData();

	// Both are written only during Initialize. Degraded means some file failed to
	// open or parse, or an entry was invalid; LootMan still runs on the rest. The
	// names, in UTF-8, are those of the files that parsed, in load order.
	bool IsDegraded();
	std::vector<std::string> GetLoadedFileNames();
}

template <>
struct std::hash<injection_data::Value>
{
	std::size_t operator()(const injection_data::Value& value) const
	{
		return value.formID;
	}
};
