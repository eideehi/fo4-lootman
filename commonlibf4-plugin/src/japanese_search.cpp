#include "japanese_search.h"
#include "log_settings.h"
#include "recent_loot.h"

#include <algorithm>
#include <bit>
#include <chrono>
#include <future>
#include <limits>
#include <memory>
#include <mutex>
#include <thread>

#ifndef NOMINMAX
#	define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#	define WIN32_LEAN_AND_MEAN
#endif
#include <Windows.h>
#include <ole2.h>
#include <initguid.h>
#include <msime.h>

namespace japanese_search
{
	namespace
	{
		using Results = std::vector<std::string>;

		// Only the worker touches COM. In particular, an MTA game thread cannot
		// reliably obtain IFELanguage, and changing its apartment is unsafe.
		struct Apartment
		{
			const HRESULT status = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
			Apartment() = default;
			Apartment(const Apartment&) = delete;
			Apartment& operator=(const Apartment&) = delete;
			~Apartment() { if (SUCCEEDED(status)) CoUninitialize(); }
		};

		struct Language
		{
			IFELanguage* api = nullptr;
			bool opened = false;
			Language() = default;
			Language(const Language&) = delete;
			Language& operator=(const Language&) = delete;
			~Language()
			{
				if (opened) api->Close();
				if (api) api->Release();
			}

			bool Open()
			{
				// Use the SDK class ID directly. Looking up an unknown ProgID
				// through CLSIDFromProgID can write to the registry.
				void* object = nullptr;
				if (CoCreateInstance(CLSID_VERSION_DEPENDENT_MSIME_JAPANESE, nullptr,
						CLSCTX_INPROC_SERVER, IID_IFELanguage, &object) != S_OK || !object)
					return false;
				api = static_cast<IFELanguage*>(object);
				opened = api->Open() == S_OK;
				return opened;
			}
		};

		// Keep automation off the plugin's import table. Resolve only documented
		// BSTR exports from the system directory, after a search was requested.
		struct Strings
		{
			std::unique_ptr<std::remove_pointer_t<HMODULE>, decltype(&FreeLibrary)> module{
				LoadLibraryExW(L"oleaut32.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32), &FreeLibrary };
			template <class T>
			T Resolve(const char* name) const
			{
				// NOTE(sota): the signature is taken from the matching SDK declaration.
				return module ? std::bit_cast<T>(GetProcAddress(module.get(), name)) : nullptr;
			}
			static constexpr int kMaxUnits = 256;
			decltype(&SysAllocStringLen) allocate = Resolve<decltype(allocate)>("SysAllocStringLen");
			decltype(&SysFreeString) release = Resolve<decltype(release)>("SysFreeString");
			decltype(&SysStringLen) length = Resolve<decltype(length)>("SysStringLen");

			std::string Convert(IFELanguage& api, const std::string& text, bool reading) const
			{
				if (text.empty() || text.size() > 4 * kMaxUnits) return {};
				wchar_t buffer[kMaxUnits];
				const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.data(),
					static_cast<int>(text.size()), buffer, kMaxUnits);
				if (size <= 0) return {};
				const std::wstring_view wide(buffer, static_cast<std::size_t>(size));
				if (reading) {
					if (!std::ranges::any_of(wide, [](wchar_t c) {
						return (c >= 0x3400 && c <= 0x9fff) || (c >= 0xf900 && c <= 0xfaff);
					})) return {};
				} else if (size > 64 || !std::ranges::all_of(wide, [](wchar_t c) {
					return (c >= 0x3041 && c <= 0x3096) || c == 0x30fc;
				})) return {};

				using String = std::unique_ptr<wchar_t, decltype(release)>;
				String input(allocate(wide.data(), static_cast<UINT>(size)), release);
				if (!input) return {};
				BSTR result = nullptr;
				const auto hr = reading ? api.GetPhonetic(input.get(), 1, -1, &result) :
					api.GetConversion(input.get(), 1, -1, &result);
				String output(result, release);
				if (hr != S_OK || !output) return {};
				const auto units = length(output.get());
				if (!units || units > (reading ? kMaxUnits : 64u)) return {};
				std::string utf8(4 * units, '\0');
				const int bytes = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, output.get(),
					static_cast<int>(units), utf8.data(), static_cast<int>(utf8.size()), nullptr, nullptr);
				if (bytes <= 0) return {};
				utf8.resize(static_cast<std::size_t>(bytes));
				if (utf8.find('\0') != std::string::npos) return {};
				// Keep the wire delimiter distinct. KanaSearch.fold maps the
				// full-width colon back to its literal ASCII equivalent.
				if (reading) {
					for (auto pos = utf8.find(':'); pos != std::string::npos; pos = utf8.find(':', pos + 3))
						utf8.replace(pos, 1, "\xef\xbc\x9a");
				}
				return utf8;
			}
		};

		Results Run(const std::string& kana, const Results& names)
		{
			Apartment apartment;
			if (FAILED(apartment.status)) return {};
			Strings strings;
			if (!strings.allocate || !strings.release || !strings.length) return {};
			Language language;
			if (!language.Open()) return {};
			if (!kana.empty()) return { strings.Convert(*language.api, kana, false) };

			// On some Windows builds the first IFELanguage instance must
			// exercise both directions before Close. Otherwise later instances
			// return S_FALSE for the unused direction. Probe with the UTF-8
			// spellings of "kana" in hiragana and kanji, respectively,
			// even if the first history has no kanji. Never save these results.
			const auto sample = strings.Convert(*language.api, "\xe3\x81\x8b\xe3\x81\xaa", false);
			const auto readingSample = strings.Convert(*language.api, "\xe4\xbb\xae\xe5\x90\x8d", true);
			if (sample.empty() && readingSample.empty()) return {};
			Results readings{ sample.empty() ? "0" : "1" };
			for (const auto& name : names)
			{
				const auto reading = strings.Convert(*language.api, name, true);
				if (!reading.empty() && reading != name)
					readings.push_back(reading + ":" + name);
			}
			return readings;
		}

		// At most one outstanding request. A stalled provider cannot create a
		// backlog or block the VM. A packaged_task future never joins at DLL exit.
		std::mutex jobMutex;
		std::future<Results> pending;
		std::int32_t serial = 0;
		bool unavailable = false;

		bool Ready()
		{
			return pending.wait_for(std::chrono::seconds(0)) == std::future_status::ready;
		}
	}

	std::int32_t Start(std::monostate, std::string kana, bool skipped) try
	{
		if (!log_settings::IsJapaneseSearchEnabled() || kana.size() > 64 * 3) return 0;
		const std::lock_guard guard(jobMutex);
		if (unavailable) return 0;
		if (pending.valid() && !Ready()) return -1;
		auto names = kana.empty() ? recent_loot::SnapshotNames(skipped) : Results{};
		std::packaged_task<Results()> task([input = std::move(kana), items = std::move(names)] {
			return Run(input, items);
		});
		auto future = task.get_future();
		// NOTE(sota): the short-lived STA owns its inputs and future state.
		// It never calls game code, references globals or waits on the VM.
		std::thread(std::move(task)).detach();
		pending = std::move(future);
		serial = serial == std::numeric_limits<std::int32_t>::max() ? 1 : serial + 1;
		return serial;
	}
	catch (const std::exception&)
	{
		return 0;
	}

	Results Poll(std::monostate, std::int32_t id) try
	{
		const std::lock_guard guard(jobMutex);
		if (unavailable || id != serial || !pending.valid()) return { "" };
		if (!Ready()) return {}; // Empty array means retry on a later VM tick.
		auto result = pending.get();
		if (!result.empty()) return result;
		unavailable = true; // Provider missing. Leave literal and kana search active.
		return { "" };
	}
	catch (const std::exception&)
	{
		return { "" };
	}
}
