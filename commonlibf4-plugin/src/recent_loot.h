#pragma once

#include <cstdint>
#include <string>
#include <string_view>
#include <variant>
#include <vector>

namespace RE
{
	class TESForm;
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
	std::vector<std::string> SnapshotNames();
}
