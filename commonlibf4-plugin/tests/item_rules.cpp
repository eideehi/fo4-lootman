// Run in an empty temporary directory with C++23 and the plugin's nlohmann/json headers.
#include "../src/item_rules.h"
#include "../src/item_type_cache.h"
#include <cassert>
#include <memory>

namespace
{
	void CheckClassificationCache()
	{
		using injection_data::ItemClass;
		injection_data::ItemTypeCache<int> before;
		int book{}, weapon{}, dynamic{}, other{};
		before.Register(ItemClass::book, 1, &book);
		before.Register(ItemClass::weapon, 2, &weapon);
		before.Register(ItemClass::weapon, 0xFF000001, &dynamic);
		assert(!before.Find(ItemClass::weapon, 0xFF000001, &dynamic).generation);
		assert(!before.Find(ItemClass::book, 3, &other).generation);
		assert(!before.Find(ItemClass::book, 1, &other).generation);
		assert(!before.Find(ItemClass::weapon, 1, &book).generation);

		const auto first = before.Find(ItemClass::book, 1, &book);
		const auto second = before.Find(ItemClass::weapon, 2, &weapon);
		assert(first.generation && !first.type && second.generation && !second.type);
		before.Store(1, first.generation, 1);
		before.Store(2, second.generation, 2);
		auto edited = before;
		edited.Invalidate("/exclude/form");
		assert(edited.Find(ItemClass::book, 1, &book).type == 1);
		edited.Invalidate("/book-type/perk-magazine");
		const auto pending = edited.Find(ItemClass::book, 1, &book);
		assert(pending.generation != first.generation && !pending.type);
		assert(before.Find(ItemClass::book, 1, &book).type == 1);
		assert(edited.Find(ItemClass::weapon, 2, &weapon).type == 2);

		// A reader started before publication completes after the new reader.
		edited.Store(1, first.generation, 1);
		assert(!edited.Find(ItemClass::book, 1, &book).type);
		edited.Store(1, pending.generation, 2);
		before.Store(1, first.generation, 1);
		edited.Store(1, pending.generation, 1);
		assert(edited.Find(ItemClass::book, 1, &book).type == 2);
		edited.Invalidate("/weap-type/grenade");
		assert(!edited.Find(ItemClass::weapon, 2, &weapon).type);
		assert(edited.Find(ItemClass::book, 1, &book).type == 2);
	}

	template<class Operation>
	bool Rejected(Operation op)
	{
		try {
			op();
		} catch (const std::exception&) {
			return true;
		}
		return false;
	}
}

int main()
{
	CheckClassificationCache();
	using namespace item_rules;
	const auto file = std::filesystem::path("Holotape") / "rules.json";
	assert(!std::filesystem::exists(file.parent_path()));
	const std::string id = Identity("Fallout4.esm|000abc");
	assert(id == Identity("FALLOUT4.ESM|ABC"));
	const std::string book = Path("/book-type/park-magazine");
	assert(book == "/book-type/perk-magazine");
	const Rules base{ { book, { id, Identity("Fallout4.esm|ABC") } },
		{ "/exclude/form", { id } }, { "/notify/category", { "ALCH", "BOOK" } },
		{ "/notify/legendary-equipment", {} } };
	assert(base.at(book).size() == 1);
	const auto original = Changes::Read(file);

	// Drive the same prepare/save/publish transaction as the VM. A reader may
	// still be using the old book filter after the new one becomes active.
	EditState editor{ file, base, base, original };
	auto active = std::make_shared<const Members>(base.at(book));
	const auto prepare = [](const Members& ids) { return std::make_shared<const Members>(ids); };
	const auto publish = [&](std::shared_ptr<const Members> next) noexcept { active = std::move(next); };
	const auto initial = active;
	editor.Set(book, id, false, prepare, publish);
	assert(active->empty() && initial->contains(id));
	assert(editor.saved.at(book) == *active && editor.saved.at("/exclude/form").contains(id));
	assert(Changes::Read(file) == editor.changes);

	const auto removed = active;
	std::ofstream("Holotape/rules.json.tmp") << "in use";
	assert(Rejected([&] { editor.Set(book, id, true, prepare, publish); }));
	assert(active == removed && editor.saved.at(book).empty());
	assert(Changes::Read(file) == editor.changes);
	std::filesystem::remove("Holotape/rules.json.tmp");
	editor.Set(book, id, true, prepare, publish);
	assert(active->contains(id) && removed->empty());
	assert(editor.saved == base && Changes::Read(file) == original);
	std::filesystem::remove(file);

	auto edit = original;
	edit.Set(base, book, id, false);
	edit.Set(base, book, id, false);
	edit.Set(base, "/exclude/form", "light.esl|000123", true);
	edit.Set(base, "/notify/category", "BOOK", false);
	edit.Set(base, "/notify/legendary-equipment", "true", true);
	assert(!std::filesystem::exists(file));
	edit.Save(file, original);
	auto loaded = Changes::Read(file);
	auto rules = base;
	loaded.Apply(rules);
	assert(rules.at(book).empty());
	assert((rules.at("/exclude/form") == Members{ id, "light.esl|000123" }));
	assert((rules.at("/notify/category") == Members{ "ALCH" }));
	assert(rules.at("/notify/legendary-equipment").contains("true"));

	// Stale writer and failed temporary creation must preserve the previous contents.
	assert(Rejected([&] { original.Save(file, original); }));
	assert(Changes::Read(file) == edit);
	std::ofstream("Holotape/rules.json.tmp") << "in use";
	assert(Rejected([&] { original.Save(file, edit); }));
	assert(Changes::Read(file) == edit);
	std::filesystem::remove("Holotape/rules.json.tmp");
	loaded.Set(base, book, id, true);
	loaded.Set(base, "/exclude/form", "light.esl|000123", false);
	loaded.Set(base, "/notify/category", "BOOK", true);
	loaded.Set(base, "/notify/legendary-equipment", "true", false);
	loaded.Save(file, edit);
	assert(Changes::Read(file) == original);
	rules = base;
	Changes::Read(file).Apply(rules);
	assert(rules == base);

	// Undoing an addition leaves the same form on other paths intact.
	auto opposite = original;
	opposite.Set(base, book, id, false);
	opposite.Set(base, book, "light.esl|000123", true);
	opposite.Set(base, "/exclude/form", "light.esl|000123", true);
	opposite.Set(base, "/exclude/form", "light.esl|000123", false);
	opposite.Save(file, original);
	Changes::Read(file).Apply(rules);
	assert(rules.at(book) == Members{ "light.esl|000123" });
	assert(rules.at("/exclude/form") == Members{ id });

	for (const auto* invalid : { "{", R"({"version":2,"add":{},"remove":{}})", R"({"version":1,"add":{},"remove":{},"extra":1})",
		R"({"version":1,"add":{"/exclude/form":["a"]},"remove":{"/exclude/form":["a"]}})" }) {
		std::ofstream(file) << invalid;
		assert(Rejected([&] { edit.Save(file, original); }));
		assert(Rejected([&] { (void)Changes::Read(file); }));
		assert(std::filesystem::file_size(file) == std::string_view(invalid).size());
	}
	std::filesystem::remove(file);
	std::filesystem::remove(file.parent_path());
}
