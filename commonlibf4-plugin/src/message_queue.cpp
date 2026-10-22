#include "message_queue.h"

#include <cctype>
#include <cstdint>
#include <cstdio>
#include <deque>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <limits>
#include <unordered_map>
#include <vector>

namespace message_queue
{
	namespace
	{
		using SteadyClock = std::chrono::steady_clock;

		constexpr auto kDisplayInterval = std::chrono::milliseconds(1500);

		// Pickups drain at most one per kDisplayInterval, so an unbounded backlog
		// from a single large loot pass would trail HUD messages for minutes.
		constexpr std::size_t kMaxPickupBacklog = 32;

		enum class PendingMessageType
		{
			pickup,
			localizedText,
		};

		struct PendingMessage
		{
			PendingMessageType type = PendingMessageType::pickup;
			std::uint32_t formId = 0;
			std::string itemName;
			std::int32_t count = 0;
			std::string translationKey;
			std::string fallbackText;
			std::vector<TextReplacement> replacements;
		};

		std::deque<PendingMessage> queue;
		std::mutex queueMutex;
		SteadyClock::time_point lastPickupDisplayTime{};
		bool initialized = false;
		std::unordered_map<std::string, std::string> translations;
		// Written once by LoadTranslations next to translations, and like it never
		// mutated afterwards.
		TranslationLoadInfo translationLoadInfo;

		void AppendUtf8(std::string& out, std::uint32_t codePoint)
		{
			if (codePoint <= 0x7F)
			{
				out.push_back(static_cast<char>(codePoint));
			}
			else if (codePoint <= 0x7FF)
			{
				out.push_back(static_cast<char>(0xC0 | (codePoint >> 6)));
				out.push_back(static_cast<char>(0x80 | (codePoint & 0x3F)));
			}
			else if (codePoint <= 0xFFFF)
			{
				out.push_back(static_cast<char>(0xE0 | (codePoint >> 12)));
				out.push_back(static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F)));
				out.push_back(static_cast<char>(0x80 | (codePoint & 0x3F)));
			}
			else
			{
				out.push_back(static_cast<char>(0xF0 | (codePoint >> 18)));
				out.push_back(static_cast<char>(0x80 | ((codePoint >> 12) & 0x3F)));
				out.push_back(static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F)));
				out.push_back(static_cast<char>(0x80 | (codePoint & 0x3F)));
			}
		}

		std::string DecodeUtf16Le(const std::vector<std::uint8_t>& bytes)
		{
			std::string out;
			std::size_t offset = bytes.size() >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE ? 2 : 0;
			while (offset + 1 < bytes.size())
			{
				const auto unit = static_cast<std::uint16_t>(bytes[offset] | (bytes[offset + 1] << 8));
				offset += 2;

				if (unit >= 0xD800 && unit <= 0xDBFF && offset + 1 < bytes.size())
				{
					const auto low = static_cast<std::uint16_t>(bytes[offset] | (bytes[offset + 1] << 8));
					if (low >= 0xDC00 && low <= 0xDFFF)
					{
						offset += 2;
						const auto codePoint =
							0x10000u +
							((static_cast<std::uint32_t>(unit) - 0xD800u) << 10) +
							(static_cast<std::uint32_t>(low) - 0xDC00u);
						AppendUtf8(out, codePoint);
						continue;
					}
				}

				AppendUtf8(out, unit);
			}
			return out;
		}

		// Substitute every {token} in the template in a single left-to-right pass, emitting each match's
		// replacement verbatim. Unlike chained whole-string replacement, a value substituted for one token is
		// never rescanned for a later token, so an item display name that literally contains another token
		// (for example "{count}") cannot corrupt the formatted line.
		std::string SubstituteTokens(std::string_view templateText, const std::vector<TextReplacement>& replacements)
		{
			std::string out;
			out.reserve(templateText.size());
			for (std::size_t i = 0; i < templateText.size();)
			{
				bool matched = false;
				for (const auto& replacement : replacements)
				{
					const std::string_view token = replacement.token;
					if (!token.empty() && templateText.substr(i, token.size()) == token)
					{
						out.append(replacement.value);
						i += token.size();
						matched = true;
						break;
					}
				}
				if (!matched)
				{
					out.push_back(templateText[i]);
					++i;
				}
			}
			return out;
		}

		// Returns whether the file opened. A file that opens but holds no entries still
		// returns true, so the entry count tells those two cases apart.
		bool LoadTranslationsFile(const std::filesystem::path& file)
		{
			std::ifstream in(file, std::ios::binary);
			if (!in.is_open())
			{
				return false;
			}

			std::vector<std::uint8_t> bytes(
				(std::istreambuf_iterator<char>(in)),
				std::istreambuf_iterator<char>());
			const auto text = DecodeUtf16Le(bytes);

			std::size_t lineStart = 0;
			while (lineStart < text.size())
			{
				auto lineEnd = text.find('\n', lineStart);
				if (lineEnd == std::string::npos)
				{
					lineEnd = text.size();
				}

				auto line = text.substr(lineStart, lineEnd - lineStart);
				if (!line.empty() && line.back() == '\r')
				{
					line.pop_back();
				}

				const auto tab = line.find('\t');
				if (tab != std::string::npos && tab > 0)
				{
					translations[line.substr(0, tab)] = line.substr(tab + 1);
				}

				lineStart = lineEnd + 1;
			}

			return true;
		}

		void LoadTranslations()
		{
			wchar_t modulePath[REX::W32::MAX_PATH]{};
			REX::W32::GetModuleFileNameW(nullptr, modulePath, REX::W32::MAX_PATH);
			const auto dir = std::filesystem::path(modulePath).parent_path() / "DATA" / "Interface" / "Translations";

			TranslationLoadInfo loadInfo;
			std::string language = "en";
			if (const auto* setting = RE::GetINISetting("sLanguage:General"); setting)
			{
				language = setting->GetString();
				loadInfo.languageFound = true;
				loadInfo.languageAtLoad = language;
				std::transform(language.begin(), language.end(), language.begin(), [](unsigned char c) {
					return static_cast<char>(std::tolower(c));
				});
			}

			auto file = dir / ("LootMan_" + language + ".txt");
			// LoadTranslations runs inside F4SE_PLUGIN_LOAD, whose C entry point has no catch, and the
			// path is partly built from the untrusted sLanguage INI value. The non-throwing exists()
			// overload keeps a pathological/too-long path from throwing out of plugin load (startup CTD);
			// any error falls back to the bundled English table.
			std::error_code ec;
			if (!std::filesystem::exists(file, ec) || ec)
			{
				file = dir / "LootMan_en.txt";
			}

			loadInfo.loaded = LoadTranslationsFile(file);
			loadInfo.entryCount = translations.size();
			// The file name only, converted from the native wide name, because
			// path::string() can throw for characters outside the ANSI code page.
			(void)REX::UTF16_TO_UTF8(file.filename().native(), loadInfo.fileName);
			translationLoadInfo = std::move(loadInfo);
			REX::DEBUG(
				"source=native component=message_queue event=translations_loaded count={} path=\"{}\"",
				translations.size(),
				file.string());
		}

		std::int32_t SaturatingAdd(std::int32_t left, std::int32_t right)
		{
			const auto total = static_cast<std::int64_t>(left) + static_cast<std::int64_t>(right);
			return total > std::numeric_limits<std::int32_t>::max()
				? std::numeric_limits<std::int32_t>::max()
				: static_cast<std::int32_t>(total);
		}

		std::string FormatFallbackName(std::uint32_t formId)
		{
			char buffer[9]{};
			std::snprintf(buffer, sizeof(buffer), "%08X", formId);
			return buffer;
		}

		std::string FormatPickupMessage(const PendingMessage& msg)
		{
			auto itemName = msg.itemName.empty() ? FormatFallbackName(msg.formId) : msg.itemName;
			const auto* translationKey = msg.count == 1
				? "$LTMN_NATIVE_PICKUP_ITEM_ADDED_SINGLE"
				: "$LTMN_NATIVE_PICKUP_ITEM_ADDED";
			auto it = translations.find(translationKey);
			auto text = it == translations.end()
				? (msg.count == 1 ? "{itemName} Added." : "{itemName} ({count}) Added.")
				: it->second;
			const std::vector<TextReplacement> replacements{
				{"{itemName}", std::move(itemName)},
				{"{count}", std::to_string(msg.count)},
			};
			return SubstituteTokens(text, replacements);
		}

		std::string FormatLocalizedTextMessage(const PendingMessage& msg)
		{
			const auto it = translations.find(msg.translationKey);
			auto text = it == translations.end() ? msg.fallbackText : it->second;
			return SubstituteTokens(text, msg.replacements);
		}

		std::string FormatMessage(const PendingMessage& msg)
		{
			switch (msg.type)
			{
			case PendingMessageType::pickup:
				return FormatPickupMessage(msg);
			case PendingMessageType::localizedText:
				return FormatLocalizedTextMessage(msg);
			default:
				return {};
			}
		}

		void ClearQueue()
		{
			std::lock_guard lock(queueMutex);
			queue.clear();
			lastPickupDisplayTime = {};
		}

		bool TakeNextLocalizedTextMessage(PendingMessage& out)
		{
			std::lock_guard lock(queueMutex);
			for (auto it = queue.begin(); it != queue.end(); ++it)
			{
				if (it->type == PendingMessageType::localizedText)
				{
					out = std::move(*it);
					queue.erase(it);
					return true;
				}
			}

			return false;
		}

		bool TakeNextPickupMessage(PendingMessage& out)
		{
			std::lock_guard lock(queueMutex);
			const auto now = SteadyClock::now();
			if (now - lastPickupDisplayTime < kDisplayInterval)
			{
				return false;
			}

			for (auto it = queue.begin(); it != queue.end(); ++it)
			{
				if (it->type == PendingMessageType::pickup)
				{
					out = std::move(*it);
					queue.erase(it);
					lastPickupDisplayTime = now;
					return true;
				}
			}

			return false;
		}

		bool TakeNextMessage(PendingMessage& out)
		{
			if (TakeNextLocalizedTextMessage(out))
			{
				return true;
			}

			return TakeNextPickupMessage(out);
		}

		void Tick()
		{
			PendingMessage msg;
			if (!TakeNextMessage(msg))
			{
				return;
			}

			const auto text = FormatMessage(msg);
			if (!text.empty())
			{
				RE::SendHUDMessage::ShowHUDMessage(text.c_str(), nullptr, false, false);
			}
		}
	}

	void Initialize()
	{
		{
			std::lock_guard lock(queueMutex);
			if (initialized)
			{
				return;
			}
			initialized = true;
		}

		auto* taskInterface = F4SE::GetTaskInterface();
		if (!taskInterface)
		{
			std::lock_guard lock(queueMutex);
			initialized = false;
			REX::ERROR("source=native component=message_queue event=task_interface_missing outcome=failed");
			return;
		}

		ClearQueue();
		LoadTranslations();
		taskInterface->AddTaskPermanent([]() { Tick(); });
		REX::DEBUG("source=native component=message_queue event=initialized");
	}

	void Reset()
	{
		ClearQueue();
	}

	void Enqueue(std::uint32_t formId, std::string itemName, std::int32_t count)
	{
		if (count <= 0)
		{
			return;
		}

		std::lock_guard lock(queueMutex);
		for (auto it = queue.begin(); it != queue.end(); ++it)
		{
			if (it->type == PendingMessageType::pickup && it->formId == formId && it->itemName == itemName)
			{
				count = SaturatingAdd(it->count, count);
				queue.erase(it);
				break;
			}
		}

		PendingMessage msg;
		msg.type = PendingMessageType::pickup;
		msg.formId = formId;
		msg.itemName = std::move(itemName);
		msg.count = count;
		queue.push_back(std::move(msg));

		// Bound the pickup backlog so a single diverse loot pass cannot produce
		// minutes of trailing notifications. Drop the oldest pickup(s) past the
		// cap; localized-text messages are untouched.
		std::size_t pickupCount = 0;
		for (const auto& pending : queue)
		{
			if (pending.type == PendingMessageType::pickup)
			{
				++pickupCount;
			}
		}
		while (pickupCount > kMaxPickupBacklog)
		{
			for (auto it = queue.begin(); it != queue.end(); ++it)
			{
				if (it->type == PendingMessageType::pickup)
				{
					queue.erase(it);
					--pickupCount;
					break;
				}
			}
		}
	}

	void EnqueueLocalizedText(
		std::string translationKey,
		std::string fallbackText,
		std::vector<TextReplacement> replacements)
	{
		if (translationKey.empty() && fallbackText.empty())
		{
			return;
		}

		PendingMessage msg;
		msg.type = PendingMessageType::localizedText;
		msg.translationKey = std::move(translationKey);
		msg.fallbackText = std::move(fallbackText);
		msg.replacements = std::move(replacements);

		std::lock_guard lock(queueMutex);
		queue.push_back(std::move(msg));
	}

	std::string ResolveText(const std::string& translationKey, const std::string& fallbackText)
	{
		// translations is loaded once during Initialize and never mutated afterwards,
		// so this read needs no lock (same as the Tick formatter).
		const auto it = translations.find(translationKey);
		return it == translations.end() ? fallbackText : it->second;
	}

	std::string FormatLocalizedText(
		const std::string& translationKey,
		const std::string& fallbackText,
		const std::vector<TextReplacement>& replacements)
	{
		const auto templateText = ResolveText(translationKey, fallbackText);
		return SubstituteTokens(templateText, replacements);
	}

	TranslationLoadInfo GetTranslationLoadInfo()
	{
		// Written once during Initialize and never mutated afterwards, like translations,
		// so this read needs no lock.
		return translationLoadInfo;
	}
}
