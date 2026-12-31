#pragma once

#include "item_rules.h"
#include <cstdint>
#include <variant>
#include <vector>

namespace holotape_rules
{
	inline constexpr auto category = "/notify/category";
	inline constexpr auto legendary = "/notify/legendary-equipment";
	inline constexpr const char* categories[]{ "ALCH", "AMMO", "ARMO", "BOOK", "INGR", "KEYM", "MISC", "WEAP" };

	bool Initialize(const std::filesystem::path& file, item_rules::Rules& rules);
	std::vector<std::string> Page(std::monostate, std::string path, bool adding, std::string query, std::int32_t page);
	bool Set(std::monostate, std::string path, std::int32_t index, bool adding);
}
