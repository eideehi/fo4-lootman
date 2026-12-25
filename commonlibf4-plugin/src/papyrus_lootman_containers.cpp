#include "papyrus_lootman_internal.h"

#include <algorithm>
#include <cstdint>
#include <string>
#include <string_view>

namespace papyrus_lootman
{
	using namespace RE;

	struct InventoryItemDisplayNameCallContext
	{
		const BGSInventoryItem* item = nullptr;
		std::uint32_t stackIndex = 0;
		std::string name;
	};

	void InvokeInventoryItemDisplayNameCall(void* opaque)
	{
		auto* context = static_cast<InventoryItemDisplayNameCallContext*>(opaque);
		auto* name = context->item->GetDisplayFullName(context->stackIndex);
		if (name && name[0] != '\0')
		{
			context->name = name;
		}
	}

	std::string GetInventoryItemDisplayNameSafe(
		const BGSInventoryItem& item,
		TESForm* fallbackForm,
		std::uint32_t stackIndex)
	{
		InventoryItemDisplayNameCallContext context{
			&item,
			stackIndex,
			{}
		};
		if (!ExecuteSehCallSafe(&InvokeInventoryItemDisplayNameCall, &context))
		{
			return {};
		}
		if (!context.name.empty())
		{
			return std::move(context.name);
		}

		return GetFormName(fallbackForm);
	}

	static bool IsSamePath(std::string_view lhs, std::string_view rhs)
	{
		const auto normalize = [](char ch) {
			if (ch == '/') return '\\';
			return ch >= 'A' && ch <= 'Z' ? static_cast<char>(ch - 'A' + 'a') : ch;
		};
		return std::ranges::equal(lhs, rhs, {}, normalize, normalize);
	}

	// Containers built on the editor marker are never visible to the player: the game keeps
	// vendor stock and quest items in them, often under the floor. Their 3D still counts as
	// loaded, so only the model tells them apart from an ordinary container.
	bool IsInvisibleContainerForm(const TESForm* form)
	{
		const auto* container = form ? form->As<TESObjectCONT>() : nullptr;
		const auto* model = container ? container->GetModel() : nullptr;
		if (!model)
		{
			return false;
		}

		constexpr std::string_view root = "Meshes\\";
		std::string_view path = model;
		if (IsSamePath(path.substr(0, root.size()), root))
		{
			path.remove_prefix(root.size());
		}
		return IsSamePath(path, "Markers\\EditorMarkers\\ContainerMarker.nif");
	}
}
