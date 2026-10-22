#pragma once

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace message_queue
{
	struct TextReplacement
	{
		std::string token;
		std::string value;
	};

	// What the translation load saw and picked during Initialize, kept for the
	// console environment check. Written once at plugin load, never changed after.
	struct TranslationLoadInfo
	{
		// Whether sLanguage:General was found, and its raw value before lowercasing.
		bool languageFound = false;
		std::string languageAtLoad;
		// File name only, in UTF-8, of the translation table that was chosen.
		std::string fileName;
		// Whether that file opened; a file that did not open leaves the table empty.
		bool loaded = false;
		std::size_t entryCount = 0;
	};

	// Asynchronous HUD message queue used by native looting and system notification code.
	// Pickup messages are throttled on a permanent F4SE task so loot workers can enqueue without blocking.
	void Initialize();
	// Drop every pending queued message. Called when a save is about to load so a
	// backlog from the previous session cannot bleed into the next one.
	void Reset();
	void Enqueue(std::uint32_t formId, std::string itemName, std::int32_t count);
	void EnqueueLocalizedText(
		std::string translationKey,
		std::string fallbackText,
		std::vector<TextReplacement> replacements = {});

	// Look up a translation key in the loaded language map; returns fallbackText if absent.
	// Used to resolve reusable UI label keys (e.g. $PAGE_*) for composed messages.
	std::string ResolveText(const std::string& translationKey, const std::string& fallbackText);

	// Resolve a translation key the same way ResolveText does, then substitute every
	// {token} in the resolved template in a single left-to-right pass. Used to compose
	// localized text that is rendered somewhere other than the HUD queue.
	std::string FormatLocalizedText(
		const std::string& translationKey,
		const std::string& fallbackText,
		const std::vector<TextReplacement>& replacements);

	TranslationLoadInfo GetTranslationLoadInfo();
}
