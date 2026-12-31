#pragma once

#include <algorithm>
#include <charconv>
#include <filesystem>
#include <format>
#include <fstream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <string_view>

#include <nlohmann/json.hpp>

namespace item_rules
{
	using Members = std::set<std::string>;
	using Rules = std::map<std::string, Members>;

	inline std::string Path(std::string path)
	{
		return path == "/book-type/park-magazine" ? "/book-type/perk-magazine" : path;
	}

	// Case and leading zeroes in third-party identifiers must not defeat removals.
	inline std::string Identity(std::string id)
	{
		const auto bar = id.find('|');
		if (bar == std::string::npos || !bar) return id;
		const auto digits = std::string_view(id).substr(bar + 1);
		unsigned value{};
		const auto parsed = std::from_chars(digits.data(), digits.data() + digits.size(), value, 16);
		if (parsed.ec != std::errc{} || parsed.ptr != digits.data() + digits.size()) return id;
		id.resize(bar);
		for (auto& ch : id) {
			if (ch >= 'A' && ch <= 'Z') ch = static_cast<char>(ch + ('a' - 'A'));
		}
		return std::format("{}|{:06X}", id, value);
	}

	struct Changes
	{
		Rules add;
		Rules remove;

		bool operator==(const Changes&) const = default;

		void Apply(Rules& rules) const
		{
			for (const auto& [path, ids] : add) rules.at(path).insert(ids.begin(), ids.end());
			for (const auto& [path, ids] : remove) {
				for (const auto& id : ids) rules.at(path).erase(id);
			}
		}

		void Set(const Rules& base, const std::string& path, const std::string& id, bool present)
		{
			for (auto* entries : { &add, &remove }) {
				auto it = entries->find(path);
				if (it == entries->end()) continue;
				it->second.erase(id);
				if (it->second.empty()) entries->erase(it);
			}
			if (base.at(path).contains(id) != present) {
				(present ? add : remove)[path].insert(id);
			}
		}

		static Changes Read(const std::filesystem::path& file)
		{
			if (!std::filesystem::exists(file)) return {};
			std::ifstream input(file, std::ios::binary);
			if (!input) throw std::runtime_error("Cannot read holotape settings");
			const auto doc = nlohmann::json::parse(input);
			if (doc.size() != 3 || doc.at("version") != 1 || input.bad())
				throw std::runtime_error("Invalid holotape settings");
			Changes changes{ doc.at("add").get<Rules>(), doc.at("remove").get<Rules>() };
			for (const auto& [path, ids] : changes.add) {
				const auto removed = changes.remove.find(path);
				if (removed == changes.remove.end()) continue;
				for (const auto& id : ids) {
					if (removed->second.contains(id)) throw std::runtime_error("Conflicting holotape settings");
				}
			}
			return changes;
		}

		// Only replace our own file, and refuse to clobber changes made outside this session.
		void Save(const std::filesystem::path& file, const Changes& expected) const
		{
			const auto data = nlohmann::json{ {"version", 1}, {"add", add}, {"remove", remove} }.dump(2);
			std::filesystem::create_directories(file.parent_path());
			auto temp = file;
			temp += ".tmp";
			std::ofstream output(temp, std::ios::binary | std::ios::noreplace);
			if (!output) throw std::runtime_error("Cannot create temporary holotape settings");
			try {
				output << data << '\n';
				output.close();
				if (!output || Read(file) != expected) throw std::runtime_error("Holotape settings changed");
				std::filesystem::rename(temp, file);
			} catch (...) {
				std::error_code ignored;
				std::filesystem::remove(temp, ignored);
				throw;
			}
		}
	};
}
