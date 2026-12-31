#include "holotape_rules.h"
#include "papyrus_lootman_internal.h"
#include "utility.h"

namespace holotape_rules
{
	namespace
	{
		using Type = RE::ENUM_FORM_ID;
		using namespace item_rules;

		struct Entry
		{
			std::string id;
			std::string label;
			std::wstring search;
			Type type;
			injection_data::RuleTarget target;
		};

		struct Editor : EditState
		{
			std::vector<Entry> entries;

			injection_data::RuleTarget Lookup(const std::string& id) const
			{
				const auto key = Identity(id);
				const auto it = std::ranges::lower_bound(entries, key, {}, &Entry::id);
				return it != entries.end() && it->id == key ? it->target : injection_data::RuleTarget{};
			}
		};

		// VM edits copy the catalog's resolved pointers without dereferencing them.
		std::mutex editMutex;
		std::unique_ptr<Editor> editor;

		std::wstring Fold(const std::string& text)
		{
			std::wstring result;
			if (!REX::UTF8_TO_UTF16(text, result)) return {};
			for (auto& ch : result) {
				if (ch >= 0xFF01 && ch <= 0xFF5E) ch -= 0xFEE0;
				if (ch == 0x3000) ch = L' ';
				if (ch >= 0x3041 && ch <= 0x3096) ch += 0x60;
				if (ch >= L'A' && ch <= L'Z') ch += L'a' - L'A';
			}
			return result;
		}

		bool Accepts(const std::string& path, const Entry& entry)
		{
			if (entry.type == Type::kNONE) return false;
			if (path == category) return entry.type == Type::kTotal && entry.id != "true";
			if (path == legendary) return entry.id == "true";
			if (entry.type == Type::kTotal) return false;
			if (entry.type == Type::kKYWD) return path != "/exclude/form";
			if (path == "/exclude/keyword") return false;
			if (path == "/include/activator") return entry.type == Type::kACTI;
			if (path == "/include/legendary-only-exception") return entry.type == Type::kARMO;
			if (path.starts_with("/alch-type/")) return entry.type == Type::kALCH;
			if (path.starts_with("/book-type/")) return entry.type == Type::kBOOK;
			if (path.starts_with("/misc-type/")) return entry.type == Type::kMISC;
			if (path.starts_with("/weap-type/")) return entry.type == Type::kWEAP;
			return true;
		}

		bool Visible(const Editor& state, const std::string& path, const Entry& entry, bool adding)
		{
			const bool present = state.saved.at(path).contains(entry.id);
			if (!adding) return present;
			// An inherited record may belong to an absent plugin or an unusual type.
			return !present && (state.base.at(path).contains(entry.id) || Accepts(path, entry));
		}

		void BuildCatalog(Editor& state)
		{
			auto* data = RE::TESDataHandler::GetSingleton();
			if (!data) throw std::runtime_error("No game data");
			std::set<std::string> known;
			const auto append = [&](std::string source, std::string name, Type type, injection_data::RuleTarget target = {}) {
				auto id = Identity(source);
				if (!known.insert(id).second) return;
				std::ranges::replace(name, '\n', ' ');
				if (name.empty()) name = source;
				auto label = source + "\n" + name;
				state.entries.push_back({ std::move(id), label, Fold(label), type, target });
			};
			for (const auto token : categories) append(token, token, Type::kTotal);
			append("true", "Legendary", Type::kTotal);
			for (const auto type : { Type::kALCH, Type::kAMMO, Type::kARMO, Type::kBOOK, Type::kINGR,
					Type::kKEYM, Type::kMISC, Type::kWEAP, Type::kACTI, Type::kCONT, Type::kFLOR,
					Type::kNPC_, Type::kKYWD }) {
				for (auto* form : data->formArrays[std::to_underlying(type)]) {
					std::string source;
					injection_data::RuleTarget target;
					if (!form || !papyrus_lootman::TryReadEngineData([&] {
						if (form->formID && (form->formID >> 24) != 0xFF) {
							source = papyrus_lootman::GetSourceIdentifier(form);
							target = type == Type::kKYWD ? injection_data::ResolveTarget(form) :
								injection_data::RuleTarget{ form->formID, form };
						}
					}) || source.empty() || source == "None") continue;
					append(source, papyrus_lootman::GetFormName(form), type, target);
				}
			}
			for (const auto* lists : { &state.base, &state.saved }) {
				for (const auto& [path, ids] : *lists) {
					for (const auto& id : ids) {
						const auto key = Identity(id);
						if (!id.contains('|') || known.contains(key)) continue;
						const auto target = injection_data::ResolveTarget(utility::LookupForm(id));
						append(id, id, Type::kNONE, target);
					}
				}
			}
			std::ranges::sort(state.entries, {}, &Entry::id);
		}
	}

	bool Initialize(const std::filesystem::path& file, Rules& rules) try
	{
		auto next = std::make_unique<Editor>();
		next->file = file;
		next->base = rules;
		next->changes = Changes::Read(file);
		next->saved = rules;
		next->changes.Apply(next->saved);
		BuildCatalog(*next);
		rules = next->saved;
		const std::lock_guard guard(editMutex);
		editor = std::move(next);
		return true;
	}
	catch (const std::exception&) {
		REX::WARN("source=native component=holotape_rules event=unavailable");
		return false;
	}

	std::vector<std::string> Page(std::monostate, std::string path, bool adding, std::string query, std::int32_t page) try
	{
		// Stay below the movie's 100-record bridge budget, including the header.
		constexpr std::size_t pageSize = 24;
		const auto term = Fold(query);
		const std::lock_guard guard(editMutex);
		if (!editor || !editor->base.contains(path) || page < 0 || (!query.empty() && term.empty())) return {};
		const auto start = static_cast<std::size_t>(page) * pageSize;
		std::vector<std::string> rows(1);
		std::size_t count = 0;
		for (std::size_t i = 0; i < editor->entries.size(); ++i) {
			const auto& entry = editor->entries[i];
			if (!entry.search.contains(term) || !Visible(*editor, path, entry, adding)) continue;
			if (count >= start && count - start < pageSize)
				rows.push_back(std::to_string(i) + "\n" + entry.label);
			++count;
		}
		rows.front() = std::format("{}:{}", count, (count + pageSize - 1) / pageSize);
		return rows;
	}
	catch (const std::exception&) {
		return {};
	}

	bool Set(std::monostate, std::string path, std::int32_t index, bool adding) try
	{
		const std::lock_guard guard(editMutex);
		if (!editor || !editor->base.contains(path) || index < 0 ||
			static_cast<std::size_t>(index) >= editor->entries.size()) return false;
		const auto& entry = editor->entries[static_cast<std::size_t>(index)];
		if (!Visible(*editor, path, entry, adding)) return false;
		editor->Set(path, entry.id, adding, [&](const Members& ids) {
			return injection_data::PrepareEdit(path, ids, [](const std::string& id) { return editor->Lookup(id); });
		}, injection_data::Publish);
		return true;
	}
	catch (const std::exception&) {
		return false;
	}
}
