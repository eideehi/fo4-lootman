#pragma once

#include <cstdint>
#include <string>
#include <string_view>
#include <variant>
#include <vector>

namespace RE
{
	class TESForm;
	class TESObjectREFR;
}

namespace recent_loot
{
	// Capture before starting a loot pass so an outgoing pass cannot write to a new save's history.
	std::uint64_t CurrentEpoch();
	void Reset();
	void Record(
		std::uint64_t epoch, RE::TESForm* form, std::string_view displayName, std::int32_t count,
		RE::TESForm* nameSource = nullptr) noexcept;
	std::vector<std::string> GetRecentLootItems(std::monostate);
	// Values index the reason list in the holotape catalog (zero means all).
	enum class SkipReason { excluded = 1, pins, locked, quest, weight };

	// Borrowed only during the current candidate's checks. History keeps IDs only.
	struct SkipSource
	{
		std::uint64_t epoch = 0;
		RE::TESObjectREFR* ref = nullptr;
		RE::TESForm* base = nullptr;

		void Record(const RE::TESForm* item, SkipReason reason) const noexcept;
	};

	std::vector<std::string> GetRecentSkippedItems(std::monostate);
	std::vector<std::string> SnapshotNames(bool skipped);
}
