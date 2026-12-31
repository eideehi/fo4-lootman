#include "papyrus_lootman_internal.h"
#include "papyrus_lootman_extra_data.h"

#include <algorithm>
#include <cstdint>
#include <excpt.h>

namespace papyrus_lootman
{
	using namespace RE;

	bool IsPlayable(const TESForm* form)
	{
		if (!form) return false;
		return (form->formFlags & (1 << 2)) == 0;
	}

	bool IsFavorite(const TESForm* form)
	{
		if (!form) return false;
		auto favMgr = FavoritesManager::GetSingleton();
		if (!favMgr) return false;
		for (int i = 0; i < 12; ++i)
		{
			TESBoundObject* fav = favMgr->storedFavTypes[i];
			if (fav && fav->formID == form->formID)
			{
				return true;
			}
		}
		return false;
	}

	bool TryIsInventoryStackFavoriteSafe(const BGSInventoryItem::Stack& stack, bool& outFavorite)
	{
		outFavorite = false;
#if defined(_MSC_VER)
		__try
		{
#endif
			// The predecessor's next pointer can itself point at an unreadable stack.
			auto* extra = stack.extra.get();
			outFavorite = extra && HasExtra(*extra, EXTRA_DATA_TYPE::kFavorite);
			return true;
#if defined(_MSC_VER)
		}
		__except (SehFilterRecoverable(GetExceptionCode()))
		{
			return false;
		}
#endif
	}

	bool HasInventoryFavoriteStack(const BGSInventoryItem& item)
	{
		for (auto stack = item.stackData.get(); stack;)
		{
			bool stackFavorite = false;
			if (TryIsInventoryStackFavoriteSafe(*stack, stackFavorite) && stackFavorite)
			{
				return true;
			}
			BGSInventoryItem::Stack* nextStack = nullptr;
			stack = TryGetNextStackSafe(stack, nextStack) ? nextStack : nullptr;
		}
		return false;
	}

	std::int32_t GetPlayerProtectedStackCount(
		const TESForm* form,
		const BGSInventoryItem::Stack& stack,
		const InventoryItemInfo& stackInfo,
		bool ownerIsPlayer,
		bool ownerIsDead,
		bool formIsFavorite,
		bool hasFavoriteStack,
		bool& retainedFormFavorite)
	{
		if (!ownerIsPlayer || !form || stackInfo.totalCount <= 0)
		{
			return 0;
		}

		std::int32_t protectedCount = 0;
		if (!ownerIsDead && stackInfo.equipped)
		{
			protectedCount = form->GetFormType() == ENUM_FORM_ID::kAMMO ? stackInfo.totalCount : 1;
		}

		bool stackFavorite = false;
		if (!TryIsInventoryStackFavoriteSafe(stack, stackFavorite))
		{
			// A failed favorite lookup cannot authorize moving or scrapping this stack.
			return stackInfo.totalCount;
		}
		if (stackFavorite)
		{
			protectedCount = std::max(protectedCount, 1);
		}
		if (formIsFavorite && !hasFavoriteStack && !retainedFormFavorite)
		{
			protectedCount = std::max(protectedCount, 1);
			retainedFormFavorite = true;
		}

		return std::min(protectedCount, stackInfo.totalCount);
	}

	// Items that are used up need their whole stack; of anything else one copy is enough.
	bool ShouldProtectFullTransferStack(const TESForm* form)
	{
		if (!form)
		{
			return false;
		}

		const auto formType = form->GetFormType();
		if (formType == ENUM_FORM_ID::kALCH || formType == ENUM_FORM_ID::kAMMO)
		{
			return true;
		}
		if (formType != ENUM_FORM_ID::kWEAP)
		{
			return false;
		}

		// WEAPON_TYPE is an enum, not a bitmask. IsThrownWeapon() uses any(),
		// so even kGun (9) matches the bits of kGrenade (10) | kMine (11).
		const auto* weapon = form->As<TESObjectWEAP>();
		if (!weapon) return true;
		const auto type = weapon->weaponData.type.get();
		return type == WEAPON_TYPE::kGrenade || type == WEAPON_TYPE::kMine;
	}

	// Transfer keeps the whole favorite or equipped stack of consumables, throwables and ammo.
	// Scrap needs only the one-copy rule of GetPlayerProtectedStackCount: it never takes
	// consumables or ammo, and the game marks its throwables as unscrappable.
	std::int32_t GetPlayerTransferProtectedStackCount(
		const TESForm* form,
		const BGSInventoryItem::Stack& stack,
		const InventoryItemInfo& stackInfo,
		bool ownerIsPlayer,
		bool ownerIsDead,
		bool formIsFavorite,
		bool hasFavoriteStack,
		bool& retainedFormFavorite)
	{
		auto protectedCount = GetPlayerProtectedStackCount(
			form,
			stack,
			stackInfo,
			ownerIsPlayer,
			ownerIsDead,
			formIsFavorite,
			hasFavoriteStack,
			retainedFormFavorite);

		// Without a marked stack, the favorite could be any stack of the form.
		const bool favoriteStackUnknown = formIsFavorite && !hasFavoriteStack;
		if (ownerIsPlayer &&
			(protectedCount > 0 || favoriteStackUnknown) &&
			ShouldProtectFullTransferStack(form))
		{
			protectedCount = stackInfo.totalCount;
		}

		return std::min(protectedCount, stackInfo.totalCount);
	}

	// Both callers hold an inventory read lock. Catch faults reading weapon data
	// here so SEH cannot bypass the caller's lock destructor under /EHsc.
	bool TryGetPlayerTransferProtectedStackCountSafe(
		const TESForm* form,
		const BGSInventoryItem::Stack& stack,
		const InventoryItemInfo& stackInfo,
		bool ownerIsPlayer,
		bool ownerIsDead,
		bool formIsFavorite,
		bool hasFavoriteStack,
		bool& retainedFormFavorite,
		std::int32_t& outProtectedCount)
	{
#if defined(_MSC_VER)
		__try
		{
			outProtectedCount = GetPlayerTransferProtectedStackCount(
				form,
				stack,
				stackInfo,
				ownerIsPlayer,
				ownerIsDead,
				formIsFavorite,
				hasFavoriteStack,
				retainedFormFavorite);
			return true;
		}
		__except (SehFilterRecoverable(GetExceptionCode()))
		{
			return false;
		}
#else
		outProtectedCount = GetPlayerTransferProtectedStackCount(
			form,
			stack,
			stackInfo,
			ownerIsPlayer,
			ownerIsDead,
			formIsFavorite,
			hasFavoriteStack,
			retainedFormFavorite);
		return true;
#endif
	}
}
