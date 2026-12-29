#include "recent_loot.h"

#include <algorithm>
#include <atomic>
#include <exception>
#include <format>
#include <initializer_list>
#include <limits>
#include <mutex>
#include <utility>

#include "papyrus_lootman_internal.h"

namespace recent_loot
{
	namespace
	{
		constexpr std::size_t kMaxEntries = 100;
		constexpr std::uint32_t kOtherCategory = 256;

		struct Entry
		{
			RE::TESFormID formId;
			std::uint32_t category;
			std::int32_t count;
			std::string name;
		};

		std::atomic<std::uint64_t> loadEpoch = 0;
		std::mutex historyMutex;
		std::vector<Entry> history;

		std::uint32_t GetCategory(RE::ENUM_FORM_ID formType)
		{
			using namespace papyrus_lootman;
			for (const std::uint32_t category : { alch, ammo, armo, book, ingr, keym, misc, weap })
			{
				if (IsFormTypeMatchesItemType(formType, category))
				{
					return category;
				}
			}
			return kOtherCategory;
		}
	}

	std::uint64_t CurrentEpoch()
	{
		return loadEpoch.load();
	}

	void Reset()
	{
		const std::lock_guard guard(historyMutex);
		++loadEpoch;
		history.clear();
	}

	void Record(
		std::uint64_t epoch, RE::TESForm* form, std::string_view displayName, std::int32_t count,
		RE::TESForm* nameSource) noexcept try
	{
		if (!form || count <= 0 || epoch != CurrentEpoch())
		{
			return;
		}

		const auto formId = papyrus_lootman::FormIDForLog(form);
		if (formId == 0)
		{
			return;
		}
		RE::ENUM_FORM_ID formType{};
		const auto category = papyrus_lootman::TryGetFormTypeSafe(form, formType) ?
			GetCategory(formType) : kOtherCategory;
		std::string fallbackName;
		if (displayName.empty() && nameSource)
		{
			fallbackName = papyrus_lootman::GetFormName(nameSource);
			displayName = fallbackName;
		}
		if (displayName.empty())
		{
			fallbackName = papyrus_lootman::GetFormName(form);
			displayName = fallbackName;
		}
		if (displayName.empty())
		{
			fallbackName = std::format("{:08X}", formId);
			displayName = fallbackName;
		}

		const std::lock_guard guard(historyMutex);
		if (epoch != CurrentEpoch())
		{
			return;
		}
		const auto found = std::ranges::find_if(history, [&](const Entry& entry) {
			return entry.formId == formId && entry.name == displayName;
		});
		if (found != history.end())
		{
			const auto total = static_cast<std::int64_t>(found->count) + count;
			found->count = static_cast<std::int32_t>(
				std::min<std::int64_t>(total, std::numeric_limits<std::int32_t>::max()));
			std::rotate(history.begin(), found, found + 1);
			return;
		}

		Entry entry{ formId, category, count, std::string(displayName) };
		history.reserve(kMaxEntries);
		if (history.size() == kMaxEntries)
		{
			history.pop_back();
		}
		history.insert(history.begin(), std::move(entry));
	}
	catch (const std::exception&)
	{
		// History must not interrupt a pickup that has already committed.
	}

	std::vector<std::string> SnapshotNames()
	{
		std::vector<std::string> names;
		const std::lock_guard guard(historyMutex);
		names.reserve(history.size());
		for (const auto& entry : history)
		{
			if (entry.name.size() <= 1024) names.push_back(entry.name);
		}
		return names;
	}

	std::vector<std::string> GetRecentLootItems(std::monostate) try
	{
		std::vector<Entry> entries;
		{
			const std::lock_guard guard(historyMutex);
			entries = history;
		}

		std::vector<std::string> rows;
		rows.reserve(entries.size());
		for (const auto& entry : entries)
		{
			rows.push_back(std::format("{}:{}:{}", entry.category, entry.count, entry.name));
		}
		return rows;
	}
	catch (const std::exception&)
	{
		return {};
	}
}
