#pragma once

#include <array>
#include <atomic>
#include <cstdint>
#include <memory>
#include <string_view>
#include <unordered_map>
#include <utility>

namespace injection_data
{
	enum class ItemClass { alchemy, book, misc, weapon };

	// A snapshot owns the four generations. Its copies share an index of
	// static forms built once at game load. Only the tagged results change.
	template<class Form>
	class ItemTypeCache
	{
	public:
		struct Result
		{
			std::uint32_t generation{};
			std::uint32_t type{};
		};

		void Register(ItemClass group, std::uint32_t id, const Form* form)
		{
			if (id && (id >> 24) != 0xFF) entries->try_emplace(id, group, form);
		}

		void Invalidate(std::string_view path)
		{
			if (path.starts_with("/alch-type/")) ++generations[std::to_underlying(ItemClass::alchemy)];
			else if (path.starts_with("/book-type/")) ++generations[std::to_underlying(ItemClass::book)];
			else if (path.starts_with("/misc-type/")) ++generations[std::to_underlying(ItemClass::misc)];
			else if (path.starts_with("/weap-type/")) ++generations[std::to_underlying(ItemClass::weapon)];
		}

		Result Find(ItemClass group, std::uint32_t id, const Form* form) const
		{
			const auto it = entries->find(id);
			if (it == entries->end() || it->second.group != group || it->second.form != form) return {};
			const auto generation = generations[std::to_underlying(group)];
			const auto result = it->second.result.load();
			return result.generation == generation ? result : Result{ generation, 0 };
		}

		void Store(std::uint32_t id, std::uint32_t generation, std::uint32_t type) const
		{
			auto& slot = entries->at(id);
			if (generations[std::to_underlying(slot.group)] != generation) return;
			auto observed = slot.result.load();
			// A concurrent miss may already have filled this slot for a newer edit.
			if (observed.generation < generation)
				slot.result.compare_exchange_strong(observed, Result{ generation, type });
		}

	private:
		struct Slot
		{
			Slot(ItemClass group, const Form* form) : group(group), form(form) {}
			ItemClass group;
			const Form* form;
			std::atomic<Result> result{};
		};

		std::shared_ptr<std::unordered_map<std::uint32_t, Slot>> entries =
			std::make_shared<std::unordered_map<std::uint32_t, Slot>>();
		std::array<std::uint32_t, 4> generations{ 1, 1, 1, 1 };
	};
}
