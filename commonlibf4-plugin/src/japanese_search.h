#pragma once

#include <cstdint>
#include <string>
#include <variant>
#include <vector>

namespace japanese_search
{
	// Empty input requests readings for the current history. A positive id
	// identifies a single job. Zero means unavailable, -1 means busy.
	std::int32_t Start(std::monostate, std::string kana, bool skipped);
	std::vector<std::string> Poll(std::monostate, std::int32_t id);
}
