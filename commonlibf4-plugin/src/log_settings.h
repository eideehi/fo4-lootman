#pragma once

#include <cstdint>
#include <string_view>

namespace log_settings
{
	// Values match spdlog::level::level_enum: trace=0 through off=6.
	std::int32_t GetLogLevel();
	// The config-file name of a level, trace through off; out-of-range values name
	// the default level.
	std::string_view GetLogLevelName(std::int32_t logLevel);
	bool ShouldLog(std::int32_t logLevel);
	bool IsRuntimeProbeEnabled();
	bool IsJapaneseSearchEnabled();
	void SetLogLevel(std::int32_t logLevel);
	void Initialize();
}
