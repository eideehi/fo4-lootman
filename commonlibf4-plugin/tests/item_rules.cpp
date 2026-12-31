// Run in an empty temporary directory with C++23 and the plugin's nlohmann/json headers.
#include "../src/item_rules.h"
#include <cassert>

namespace
{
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
