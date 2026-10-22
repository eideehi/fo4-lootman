#include "papyrus_lootman_internal.h"

#include <atomic>
#include <cstdint>
#include <exception>
#include <format>
#include <functional>
#include <string>
#include <string_view>
#include <vector>

#include "injection_data.h"
#include "log_settings.h"
#include "message_queue.h"
#include "properties.h"
#include "runtime_probe.h"

namespace papyrus_lootman
{
	namespace
	{
		// Packed version F4SE reported at plugin load; 0 until SetRuntimeVersion runs.
		std::atomic<std::uint32_t> runtimeVersionPacked{ 0 };

		// One output line: a topic and its key=value fields. The console shows it as
		// "[LootMan] <topic> <fields>", and the native log gets the same fields under
		// event=<topic>.
		struct ConsoleCheckLine
		{
			std::string_view topic;
			std::string fields;
		};

		// What CheckStatus hands to its queued task: form ids and plain values only. The
		// references the VM passed in are looked up again when the task runs.
		struct StatusCheckInput
		{
			RE::TESFormID playerId = 0;
			RE::TESFormID lootManRefId = 0;
			RE::TESFormID workshopId = 0;
			bool isOverweight = false;
		};

		// Text from the game settings or the file system is sanitized and quoted, so a
		// value with spaces or quotes stays one field.
		std::string QuoteDisplayText(const std::string& value)
		{
			return std::format("\"{}\"", SanitizeDiagnosticText(value));
		}

		std::string_view DescribeInstalled(bool installed)
		{
			return installed ? "installed"sv : "not_installed"sv;
		}

		// normal: the engine's own linked-workshop walk covers the LootMan workshop.
		// fallback: the behavior hooks count and consume the LootMan workshop's share
		// themselves. disabled: the behavior hooks are not installed.
		std::string_view DescribeWorkshopHookMode(bool behaviorInstalled, bool sharedContainerInstalled)
		{
			if (!behaviorInstalled)
			{
				return "disabled"sv;
			}
			return sharedContainerInstalled ? "normal"sv : "fallback"sv;
		}

		// A cached Papyrus flag, or not_resolved while the cache holds no value for it.
		std::string_view DescribeCachedBool(properties::Key key)
		{
			const auto value = properties::Get(key);
			if (value.type != properties::boolean)
			{
				return "not_resolved"sv;
			}
			return value.data.b ? "true"sv : "false"sv;
		}

		std::string DescribeWeight(const RE::TESObjectREFR* ref, bool read, float weight)
		{
			if (!ref)
			{
				return "not_resolved";
			}
			return read ? std::format("{}", weight) : "read_failed";
		}

		RE::TESObjectREFR* ResolveReference(RE::TESFormID formId)
		{
			return formId != 0 ? RE::TESForm::GetFormByID<RE::TESObjectREFR>(formId) : nullptr;
		}

		std::vector<ConsoleCheckLine> BuildEnvLines()
		{
			std::vector<ConsoleCheckLine> lines;

			const auto runtimePacked = runtimeVersionPacked.load(std::memory_order_acquire);
			const auto runtimeVersion = runtimePacked != 0
				? std::format("{}", REL::Version::unpack(runtimePacked))
				: std::string("not_found");
			lines.push_back({ "env"sv, std::format(
				"plugin_version={} runtime_version={} log_level={} runtime_probe={} probe_active={}",
				F4SE::GetPluginVersion(),
				runtimeVersion,
				log_settings::GetLogLevelName(log_settings::GetLogLevel()),
				log_settings::IsRuntimeProbeEnabled(),
				runtime_probe::IsEnabled()) });

			const auto translation = message_queue::GetTranslationLoadInfo();
			std::string languageNow = "not_found";
			if (const auto* setting = RE::GetINISetting("sLanguage:General"); setting)
			{
				languageNow = QuoteDisplayText(std::string(setting->GetString()));
			}
			lines.push_back({ "translation"sv, std::format(
				"language_at_load={} file={} loaded={} entries={} language_now={}",
				translation.languageFound ? QuoteDisplayText(translation.languageAtLoad) : std::string("not_found"),
				translation.fileName.empty() ? std::string("not_found") : QuoteDisplayText(translation.fileName),
				translation.loaded,
				translation.entryCount,
				languageNow) });

			const bool sharedContainerInstalled = IsSharedWorkshopContainerAugmentationInstalled();
			const bool behaviorInstalled = IsWorkshopMaterialBehaviorInstalled();
			const bool diagnosticsInstalled = IsWorkshopMaterialDiagnosticsInstalled();
			lines.push_back({ "hooks"sv, std::format(
				"shared_container={} workshop_material={} diagnostics_hooks={} mode={} supply_links={}",
				DescribeInstalled(sharedContainerInstalled),
				DescribeInstalled(behaviorInstalled),
				DescribeInstalled(diagnosticsInstalled),
				DescribeWorkshopHookMode(behaviorInstalled, sharedContainerInstalled),
				HasRememberedWorkshopSupplyLinks() ? "remembered"sv : "none"sv) });

			const auto injectionFiles = injection_data::GetLoadedFileNames();
			lines.push_back({ "injection"sv, std::format(
				"files={} degraded={}",
				injectionFiles.size(),
				injection_data::IsDegraded()) });
			for (std::size_t i = 0; i < injectionFiles.size(); ++i)
			{
				lines.push_back({ "injection_file"sv, std::format(
					"order={} name={}",
					i + 1,
					QuoteDisplayText(injectionFiles[i])) });
			}

			return lines;
		}

		std::vector<ConsoleCheckLine> BuildStatusLines(const StatusCheckInput& input)
		{
			std::vector<ConsoleCheckLine> lines;

			lines.push_back({ "status"sv, std::format(
				"installed={} initialized={} uninstalled={} enabled={} deliver_to_player={} properties={}",
				DescribeCachedBool(properties::is_installed),
				DescribeCachedBool(properties::is_initialized),
				DescribeCachedBool(properties::is_uninstalled),
				DescribeCachedBool(properties::enable_lootman),
				DescribeCachedBool(properties::loot_is_deliver_to_player),
				properties::IsResolved() ? "resolved"sv : "not_resolved"sv) });

			auto* player = ResolveReference(input.playerId);
			auto* lootManRef = ResolveReference(input.lootManRefId);
			auto* workshop = ResolveReference(input.workshopId);

			// The target and limit follow the same rules as BuildLootCapacityContext. That
			// builder returns an empty context while the limit is off, so the two weights
			// are read here directly, and without lootCapacityLock, since nothing here
			// changes what a loot pass reads.
			const bool deliverToPlayer = properties::GetBool(properties::loot_is_deliver_to_player, false);
			RE::TESObjectREFR* target = deliverToPlayer ? player : workshop;
			std::string limit = "not_resolved";
			if (!deliverToPlayer)
			{
				limit = std::format("{}", static_cast<float>(properties::GetInt(properties::carry_weight, 1000)));
			}
			else if (player)
			{
				limit = std::format("{}", GetActorCarryWeight(player));
			}

			float targetWeight = 0.0F;
			float pendingWeight = 0.0F;
			const bool targetRead = target && TryGetContainerWeightSafe(target, targetWeight);
			const bool pendingRead = lootManRef && TryGetContainerWeightSafe(lootManRef, pendingWeight);
			lines.push_back({ "capacity"sv, std::format(
				"enabled={} target={} limit={} target_weight={} pending_weight={} projected={} overweight_flag={}",
				DescribeCachedBool(properties::enable_carry_weight_limit),
				deliverToPlayer ? "player"sv : "workshop"sv,
				limit,
				DescribeWeight(target, targetRead, targetWeight),
				DescribeWeight(lootManRef, pendingRead, pendingWeight),
				targetRead && pendingRead
					? std::format("{}", targetWeight + pendingWeight)
					: std::string("not_resolved"),
				input.isOverweight) });

			return lines;
		}

		void WriteConsoleCheckLines(const std::vector<ConsoleCheckLine>& lines)
		{
			auto* console = RE::ConsoleLog::GetSingleton();
			for (const auto& line : lines)
			{
				const auto text = std::format("[LootMan] {} {}", line.topic, line.fields);
				// Runtime text goes through the "{}" format only; the printf-style
				// console calls would read it as a format string.
				if (console)
				{
					console->Log("{}", text);
				}
				REX::INFO("source=native component=console_check event={} {}", line.topic, line.fields);
			}
		}

		void LogConsoleCheckFailure(std::string_view check, std::string_view eventName, const char* reason)
		{
			REX::ERROR(
				"source=native component=console_check event={} check={} reason=\"{}\"",
				eventName,
				check,
				SanitizeDiagnosticText(reason));
		}

		// Called directly by the Papyrus VM, so nothing thrown may leave it. Every engine
		// read and console write happens later in the queued task, not inside the VM call.
		void QueueConsoleCheck(std::string_view check, std::function<std::vector<ConsoleCheckLine>()> buildLines)
		{
			auto* taskInterface = F4SE::GetTaskInterface();
			if (!taskInterface)
			{
				REX::ERROR(
					"source=native component=console_check event=check_skipped check={} reason=task_interface_missing",
					check);
				return;
			}

			try
			{
				taskInterface->AddTask([check, buildLines]() {
					try
					{
						WriteConsoleCheckLines(buildLines());
					}
					catch (const std::exception& e)
					{
						LogConsoleCheckFailure(check, "check_failed"sv, e.what());
					}
					catch (...)
					{
						LogConsoleCheckFailure(check, "check_failed"sv, "unknown");
					}
				});
			}
			catch (const std::exception& e)
			{
				// Handing the work over allocates a delegate and can therefore fail.
				LogConsoleCheckFailure(check, "check_not_queued"sv, e.what());
			}
			catch (...)
			{
				LogConsoleCheckFailure(check, "check_not_queued"sv, "unknown");
			}
		}
	}

	void SetRuntimeVersion(REL::Version runtimeVersion)
	{
		runtimeVersionPacked.store(runtimeVersion.pack(), std::memory_order_release);
	}

	void CheckEnv(std::monostate)
	{
		QueueConsoleCheck("env"sv, []() { return BuildEnvLines(); });
	}

	void CheckStatus(
		std::monostate,
		RE::TESObjectREFR* player,
		RE::TESObjectREFR* lootManRef,
		RE::TESObjectREFR* workshop,
		bool isOverweight)
	{
		const StatusCheckInput input{
			player ? player->GetFormID() : 0,
			lootManRef ? lootManRef->GetFormID() : 0,
			workshop ? workshop->GetFormID() : 0,
			isOverweight,
		};
		QueueConsoleCheck("status"sv, [input]() { return BuildStatusLines(input); });
	}
}
