#include "papyrus_lootman_internal.h"

#include <algorithm>
#include <cstdint>
#include <limits>
#include <mutex>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "injection_data.h"
#include "properties.h"
#include "recent_loot.h"

namespace papyrus_lootman
{
	using namespace RE;

	std::mutex lootCapacityLock;

	LootPassBudget LootPassBudget::Capture()
	{
		LootPassBudget budget;
		budget.useTimeBudget = properties::GetBool(properties::use_looting_time_budget, false);
		budget.timeBudgetMs = std::clamp(
			static_cast<double>(properties::GetFloat(properties::looting_time_budget_ms, 4.0F)),
			0.1,
			100.0);

		const auto legacyLimit = properties::GetInt(properties::max_items_processed_per_thread, 32);
		budget.maxObjects = static_cast<std::size_t>(std::clamp(
			properties::GetInt(properties::max_lootable_objects_per_pass, legacyLimit),
			1,
			static_cast<int>(kMaxItemsProcessedPerThreadLimit)));
		budget.maxContainers = static_cast<std::size_t>(std::clamp(
			properties::GetInt(properties::max_containers_per_pass, 4),
			0,
			static_cast<int>(kMaxItemsProcessedPerThreadLimit)));
		budget.maxActors = static_cast<std::size_t>(std::clamp(
			properties::GetInt(properties::max_actors_per_pass, 4),
			0,
			static_cast<int>(kMaxItemsProcessedPerThreadLimit)));
		budget.maxActivationRefs = static_cast<std::size_t>(std::clamp(
			properties::GetInt(properties::max_activation_refs_per_pass, 8),
			0,
			static_cast<int>(kMaxItemsProcessedPerThreadLimit)));
		return budget;
	}

	bool LootPassBudget::ShouldStop()
	{
		// Sticky short-circuit: once either limit has tripped, every later call in this
		// pass returns true immediately without re-deriving anything. Without this, a trip
		// mid-scan of one candidate (via the passBudget threaded into HasLootableItem) would
		// only be rechecked here on the 64-call cadence below, letting up to 64 more
		// iterations of expensive work run on remaining candidates before it trips again.
		if (hitObjectLimit || hitTimeBudget)
		{
			return true;
		}
		if (processedObjects >= hardMaxObjects ||
			(!useTimeBudget && processedObjects >= maxObjects))
		{
			hitObjectLimit = true;
			return true;
		}
		// Always enforce an elapsed-time ceiling, even when the user has not enabled the MCM
		// time budget: useTimeBudget picks which ceiling applies, but the check itself is no
		// longer conditional on it. This closes a real gap where, with the time budget off,
		// the very first candidate scanned in a pass had no cap on how long its own scan
		// could take (e.g. a single huge inventory with nothing currently lootable).
		const double ceilingMs = useTimeBudget ? timeBudgetMs : kHardPassCeilingMs;
		// Time-stop once at least one object has been looted (so a pass always
		// makes progress), or, when a dense cell keeps rejecting every
		// candidate (processedObjects stays 0), on a bounded scan cadence so
		// the elapsed-time guard cannot be starved into an unbounded
		// main-thread scan. The cadence caps the worst-case overrun at ~64
		// candidate evaluations past the budget.
		const bool timeCheckDue =
			processedObjects > 0 || (scannedObjects > 0 && (scannedObjects & 0x3F) == 0);
		if (timeCheckDue && ElapsedMilliseconds(startedAt) >= ceilingMs)
		{
			hitTimeBudget = true;
			return true;
		}
		++scannedObjects;
		return false;
	}

	bool LootPassBudget::IsPastCeiling() const
	{
		// Non-sticky read of the same elapsed-time ceiling ShouldStop() enforces: it neither sets nor
		// reads hitTimeBudget, so work that must outlive a tripped ShouldStop() can still bound itself.
		const double ceilingMs = useTimeBudget ? timeBudgetMs : kHardPassCeilingMs;
		return ElapsedMilliseconds(startedAt) >= ceilingMs;
	}

	bool LootPassBudget::CanProcessCategory(ENUM_FORM_ID formType) const
	{
		if (useTimeBudget)
		{
			return true;
		}
		if (formType == ENUM_FORM_ID::kCONT)
		{
			return processedContainers < maxContainers;
		}
		if (formType == ENUM_FORM_ID::kNPC_)
		{
			return processedActors < maxActors;
		}
		if (formType == ENUM_FORM_ID::kACTI || formType == ENUM_FORM_ID::kFLOR)
		{
			return processedActivationRefs < maxActivationRefs;
		}
		return true;
	}

	void LootPassBudget::MarkProcessed(ENUM_FORM_ID formType)
	{
		++processedObjects;
		if (formType == ENUM_FORM_ID::kCONT)
		{
			++processedContainers;
		}
		else if (formType == ENUM_FORM_ID::kNPC_)
		{
			++processedActors;
		}
		else if (formType == ENUM_FORM_ID::kACTI || formType == ENUM_FORM_ID::kFLOR)
		{
			++processedActivationRefs;
		}
	}

	struct InventoryTransferRequest
	{
		TESBoundObject* object = nullptr;
		std::uint32_t stackIndex = 0;
		std::int32_t count = 0;
		float unitWeight = 0.0F;
		BSTSmartPointer<ExtraDataList> extra;
		InventoryItemInfo info;
		std::string itemName;
	};

	struct InventoryFormTransferRequest
	{
		TESBoundObject* object = nullptr;
		std::int32_t count = 0;
		float unitWeight = 0.0F;
		std::optional<std::uint32_t> stackIndex;
		BSTSmartPointer<ExtraDataList> extra;
		InventoryItemInfo info;
		std::string itemName;
	};

	// Called under the inventory read lock. Only whole instance-bearing stacks
	// need to keep their extra list alive beyond the scan. A failed lookup must
	// skip the stack before it can enter the ordinary removal path.
	static bool TryPrepareStackTransfer(
		const BGSInventoryItem::Stack& stack,
		TESBoundObject* form,
		std::int32_t movingCount,
		std::int32_t stackCount,
		BSTSmartPointer<ExtraDataList>& preservedExtra,
		const LootCapacityContext* capacity = nullptr,
		float* unitWeight = nullptr)
	{
		BSTSmartPointer<ExtraDataList> extra;
		if (!TryGetStackExtraSafe(stack, extra))
		{
			return false;
		}

		if (capacity && capacity->enabled)
		{
			TBO_InstanceData* instanceData = nullptr;
			if (!unitWeight || !TryGetInstanceDataSafe(extra.get(), instanceData) ||
				!TryGetItemUnitWeightSafe(form, instanceData, *unitWeight))
			{
				return false;
			}
		}

		const auto preserve = ShouldPreserveStackExtraForTransfer(form, extra.get(), movingCount, stackCount);
		if (!preserve.has_value())
		{
			return false;
		}
		if (*preserve)
		{
			preservedExtra = std::move(extra);
		}
		return true;
	}

	bool IsExcludedByMiscSubtype(TESForm* form, std::int32_t subType, BGSKeyword* looseModKeyword)
	{
		if (!form || subType < 0 || form->GetFormType() != ENUM_FORM_ID::kMISC)
		{
			return false;
		}

		const auto* miscForm = form->As<TESObjectMISC>();
		const bool isLooseModItem = looseModKeyword ?
			HasKeyword(form, looseModKeyword) :
			(miscForm && miscForm->IsLooseMod());
		return (subType == 0 && isLooseModItem) || (subType == 1 && !isLooseModItem);
	}

	std::int32_t TransferInventoryItemsImpl(
		TESObjectREFR* src,
		TESObjectREFR* dest,
		std::uint32_t itemType,
		std::int32_t subType,
		BGSKeyword* looseModKeyword,
		LootCapacityContext* capacity,
		bool notifyMovedItems,
		const BGSListForm* excludedForms)
	{
		if (!src || !dest || src == dest || itemType == 0 || itemType > all_item)
		{
			return 0;
		}
		if (capacity && !capacity->CanAcceptAny())
		{
			return 0;
		}
		EnsureItemTypeCache();

		auto inventoryList = src->inventoryList;
		if (!inventoryList)
		{
			return 0;
		}

		// Snapshot the direct members of excludedForms the way FormList.HasForm
		// matches them: listed forms plus script-added form IDs, without expanding
		// nested lists. Read it before taking the inventory read lock so the locked
		// scan below never touches the FormList.
		std::vector<TESFormID> excludedFormIds;
		if (excludedForms && !TryReadEngineData([&] {
			excludedFormIds.reserve(excludedForms->arrayOfForms.size());
			for (const auto* listedForm : excludedForms->arrayOfForms)
			{
				if (listedForm)
				{
					excludedFormIds.push_back(listedForm->formID);
				}
			}
			if (const auto* scriptAddedFormIds = excludedForms->scriptAddedTempForms)
			{
				excludedFormIds.insert(
					excludedFormIds.end(),
					scriptAddedFormIds->begin(),
					scriptAddedFormIds->end());
			}
		}))
		{
			// An incomplete exclusion list could send shipments down the regular transfer path.
			return 0;
		}

		const bool sourceIsPlayer = src->IsPlayerRef();
		const bool sourceIsDead = IsDeadForLooting(src);
		MatchCache matchCache;
		std::vector<BGSMod::Attachment::Mod*> modBuffer;
		std::vector<InventoryFormTransferRequest> requests;
		const auto requestInfoFlags = notifyMovedItems ? inventory_info_full : inventory_info_quest;

		{
			ReadLockGuard guard(inventoryList->rwLock);
			std::uint32_t inventoryItemCount = 0;
			if (!TryGetInventoryItemCountSafe(inventoryList, inventoryItemCount))
			{
				return 0;
			}
			matchCache.results.reserve(inventoryItemCount);
			requests.reserve(inventoryItemCount);
			std::vector<InventoryFormTransferRequest> itemRequests;
			for (auto& item : inventoryList->data)
			{
				TESBoundObject* form = nullptr;
				bool eligible = false;
				bool formIsFavorite = false;
				if (!TryReadEngineData([&] {
					form = item.object;
					if (!form || !IsPlayable(form) ||
						!IsFormTypeMatchesItemType(form->GetFormType(), itemType) ||
						IsExcludedByMiscSubtype(form, subType, looseModKeyword) ||
						std::ranges::find(excludedFormIds, form->formID) != excludedFormIds.end() ||
						(sourceIsPlayer && form->formID == 0x0F))
					{
						return;
					}
					formIsFavorite = sourceIsPlayer && IsFavorite(form);
					eligible = true;
				}) || !eligible)
				{
					continue;
				}

				if (sourceIsPlayer)
				{
					const bool hasFavoriteStack = formIsFavorite && HasInventoryFavoriteStack(item);
					bool retainedFormFavorite = false;
					itemRequests.clear();

					std::uint32_t stackIndex = 0;
					for (auto stack = item.stackData.get(); stack;)
					{
						auto* currentStack = stack;
						const auto currentStackIndex = stackIndex;
						// Advance eagerly through the SEH guard so the skip paths below never re-read
						// a suspect link raw; a faulting link ends the chain after the current stack.
						BGSInventoryItem::Stack* nextStack = nullptr;
						stack = TryGetNextStackSafe(currentStack, nextStack) ? nextStack : nullptr;
						++stackIndex;

						InventoryItemInfo stackInfo{};
						if (!TryGetInventoryStackInfoSafe(*currentStack, modBuffer, requestInfoFlags, stackInfo))
						{
							REX::WARN(
								"source=native component=inventory_transfer event=stack_skipped reason=stack_info_exception operation=transfer_inventory_items item={:08X}",
								FormIDForLog(form));
							continue;
						}

						bool includedQuestItem = false;
						if ((stackInfo.questItem &&
							 (!TryMatchesAnyCachedSafe(
								  form,
								  injection_data::include_quest_item,
								  &matchCache,
								  includedQuestItem) ||
							  !includedQuestItem)) ||
							stackInfo.dropped ||
							stackInfo.totalCount <= 0)
						{
							continue;
						}

						// Transfer protection classifies the WEAP subtype, which can re-raise a
						// recoverable match-probe fault. Catch it inside the helper's own SEH frame
						// so the fault cannot unwind past this scope's ReadLockGuard, and fail closed
						// by skipping the suspect stack instead of moving it unprotected.
						std::int32_t protectedCount = 0;
						if (!TryGetPlayerTransferProtectedStackCountSafe(
								form,
								*currentStack,
								stackInfo,
								sourceIsPlayer,
								sourceIsDead,
								formIsFavorite,
								hasFavoriteStack,
								retainedFormFavorite,
								protectedCount))
						{
							REX::WARN(
								"source=native component=inventory_transfer event=stack_skipped reason=protected_count_exception operation=transfer_inventory_items item={:08X}",
								FormIDForLog(form));
							continue;
						}
						const auto movableCount = stackInfo.totalCount - protectedCount;
						if (movableCount <= 0)
						{
							continue;
						}

						float unitWeight = 0.0F;
						BSTSmartPointer<ExtraDataList> preservedExtra;
						if (!TryPrepareStackTransfer(
								*currentStack, form, movableCount, stackInfo.totalCount, preservedExtra, capacity, &unitWeight))
						{
							continue;
						}

						itemRequests.push_back(InventoryFormTransferRequest{
							form,
							movableCount,
							unitWeight,
							currentStackIndex,
							std::move(preservedExtra),
							stackInfo,
							notifyMovedItems ? GetInventoryItemDisplayNameSafe(item, form, currentStackIndex) : std::string{}
						});
					}

					for (auto it = itemRequests.rbegin(); it != itemRequests.rend(); ++it)
					{
						requests.push_back(std::move(*it));
					}
					continue;
				}

				itemRequests.clear();
				std::uint32_t stackIndex = 0;
				for (auto stack = item.stackData.get(); stack;)
				{
					auto* currentStack = stack;
					const auto currentStackIndex = stackIndex;
					// Advance eagerly through the SEH guard so the skip paths below never re-read
					// a suspect link raw; a faulting link ends the chain after the current stack.
					BGSInventoryItem::Stack* nextStack = nullptr;
					stack = TryGetNextStackSafe(currentStack, nextStack) ? nextStack : nullptr;
					++stackIndex;

					InventoryItemInfo stackInfo{};
					if (!TryGetInventoryStackInfoSafe(*currentStack, modBuffer, requestInfoFlags, stackInfo))
					{
						REX::WARN(
							"source=native component=inventory_transfer event=stack_skipped reason=stack_info_exception operation=transfer_inventory_items item={:08X}",
							FormIDForLog(form));
						continue;
					}
					bool includedQuestItem = false;
					if ((stackInfo.questItem &&
						 (!TryMatchesAnyCachedSafe(
							  form,
							  injection_data::include_quest_item,
							  &matchCache,
							  includedQuestItem) ||
						  !includedQuestItem)) ||
						stackInfo.dropped ||
						(stackInfo.equipped && !sourceIsDead) ||
						stackInfo.totalCount <= 0)
					{
						continue;
					}

					float unitWeight = 0.0F;
					BSTSmartPointer<ExtraDataList> preservedExtra;
					if (!TryPrepareStackTransfer(
							*currentStack, form, stackInfo.totalCount, stackInfo.totalCount, preservedExtra, capacity, &unitWeight))
					{
						continue;
					}

					itemRequests.push_back(InventoryFormTransferRequest{
						form,
						stackInfo.totalCount,
						unitWeight,
						currentStackIndex,
						std::move(preservedExtra),
						stackInfo,
						notifyMovedItems ? GetInventoryItemDisplayNameSafe(item, form, currentStackIndex) : std::string{}
					});
				}

				for (auto it = itemRequests.rbegin(); it != itemRequests.rend(); ++it)
				{
					requests.push_back(std::move(*it));
				}
			}
		}

		std::int32_t movedItems = 0;
		for (const auto& request : requests)
		{
			if (!request.object || request.count <= 0)
			{
				continue;
			}

			float acceptedWeight = 0.0F;
			if (capacity && !capacity->CanAccept(request.unitWeight, request.count, acceptedWeight))
			{
				continue;
			}

			std::int32_t srcBefore = 0;
			std::int32_t destBefore = 0;
			const bool gotSrcBefore = TryGetReferenceItemCountSafe(src, request.object, srcBefore);
			const bool gotDestBefore = TryGetReferenceItemCountSafe(dest, request.object, destBefore);

			auto remaining = request.count;
			bool transferFailed = false;
			if (request.extra)
			{
				if (!TryMoveInventoryItemPreservingStackExtraSafe(
						src,
						dest,
						request.object,
						request.count,
						request.stackIndex,
						request.extra))
				{
					REX::WARN(
						"source=native component=inventory_transfer event=transfer_failed reason=instance_preserving_transfer_failed operation=transfer_inventory_items src={:08X} dest={:08X} item={:08X} count={} stack={}",
						FormIDForLog(src),
						FormIDForLog(dest),
						FormIDForLog(request.object),
						request.count,
						request.stackIndex ? static_cast<std::int32_t>(*request.stackIndex) : -1);
					transferFailed = true;
				}
				else
				{
					remaining = 0;
				}
			}
			while (remaining > 0 && !request.extra)
			{
				const auto chunk = std::min<std::int32_t>(remaining, 65535);
				if (!TryMoveInventoryItemSafe(
						src,
						dest,
						request.object,
						chunk,
						request.stackIndex))
				{
					REX::WARN(
						"source=native component=inventory_transfer event=transfer_failed reason=move_failed operation=transfer_inventory_items src={:08X} dest={:08X} item={:08X} remaining={} stack={}",
						FormIDForLog(src),
						FormIDForLog(dest),
						FormIDForLog(request.object),
						remaining,
						request.stackIndex ? static_cast<std::int32_t>(*request.stackIndex) : -1);
					break;
				}
				remaining -= chunk;
			}
			if (transferFailed)
			{
				continue;
			}
			const auto movedCount = request.count - remaining;

			std::int32_t srcAfter = 0;
			std::int32_t destAfter = 0;
			const bool gotDestAfter = TryGetReferenceItemCountSafe(dest, request.object, destAfter);
			const bool observedDestIncrease =
				gotDestBefore && gotDestAfter && destAfter > destBefore;
			// A confirmed destination increase already determines the observed count.
			// Keep source verification for fallback and failure diagnostics.
			const bool gotSrcAfter = (movedCount <= 0 || !observedDestIncrease) &&
				TryGetReferenceItemCountSafe(src, request.object, srcAfter);
			const bool observedSourceReduction =
				gotSrcBefore && gotSrcAfter && srcAfter < srcBefore;
			const bool countUnavailable =
				!gotSrcBefore && !gotSrcAfter && !gotDestBefore && !gotDestAfter;

			if (movedCount > 0 && (observedSourceReduction || observedDestIncrease || countUnavailable))
			{
				++movedItems;
				const auto observedMovedCount = GetObservedTransferCount(
					srcBefore,
					srcAfter,
					gotSrcBefore,
					gotSrcAfter,
					destBefore,
					destAfter,
					gotDestBefore,
					gotDestAfter,
					movedCount);
				if (capacity)
				{
					const float chargedWeight = (capacity->enabled && observedMovedCount < request.count) ?
						request.unitWeight * static_cast<float>(observedMovedCount) :
						acceptedWeight;
					capacity->Accept(chargedWeight);
				}
				if (notifyMovedItems)
				{
					auto notificationInfo = request.info;
					notificationInfo.totalCount = observedMovedCount;
					QueueLootItemNotification(
						request.object,
						request.itemName,
						observedMovedCount,
						notificationInfo,
						&matchCache);
				}
			}
			else
			{
				REX::WARN(
					"source=native component=inventory_transfer event=transfer_verification_failed reason=no_observed_transfer operation=transfer_inventory_items item={:08X} requested_count={} src_before={} src_after={} dest_before={} dest_after={} got_src_before={} got_src_after={} got_dest_before={} got_dest_after={}",
					FormIDForLog(request.object),
					request.count,
					srcBefore,
					srcAfter,
					destBefore,
					destAfter,
					gotSrcBefore,
					gotSrcAfter,
					gotDestBefore,
					gotDestAfter);
			}
		}

		return movedItems;
	}

	std::int32_t TransferLootableInventoryItemsImpl(
		TESObjectREFR* src,
		TESObjectREFR* dest,
		std::uint32_t itemType,
		std::uint64_t historyEpoch,
		const PropertiesSnapshot* props,
		LootCapacityContext* capacity,
		LootPassBudget* passBudget,
		MatchCache* sharedMatchCache)
	{
		if (!src || !dest || src == dest || itemType == 0 || itemType > all_item)
		{
			return 0;
		}
		if (capacity && !capacity->CanAcceptAny())
		{
			return 0;
		}
		EnsureItemTypeCache();

		auto inventoryList = src->inventoryList;
		if (!inventoryList)
		{
			return 0;
		}
		if (passBudget && passBudget->ShouldStop())
		{
			return 0;
		}
		// Reuse the caller's pass-invariant snapshot when provided (mirrors HasLootableItem) so a nearby-loot
		// pass does not re-capture the properties snapshot for every container/corpse it transfers from.
		PropertiesSnapshot localProps;
		if (!props)
		{
			localProps = PropertiesSnapshot::Capture();
			props = &localProps;
		}
		auto* sourceBase = src->GetObjectReference();
		const bool sourceIsNpc = sourceBase && sourceBase->GetFormType() == ENUM_FORM_ID::kNPC_;
		const bool sourceIsDead = IsDeadForLooting(src);
		if (sourceIsNpc && !sourceIsDead)
		{
			return 0;
		}

		// A nearby-loot pass passes its own cache, which already holds the results HasLootableItem
		// computed for this container. Cache keys are (rule, formID), so they do not depend on the
		// container and sharing them across containers is safe.
		MatchCache localMatchCache;
		MatchCache& matchCache = sharedMatchCache ? *sharedMatchCache : localMatchCache;
		std::vector<BGSMod::Attachment::Mod*> modBuffer;
		modBuffer.reserve(8);
		std::vector<InventoryTransferRequest> requests;
		const bool notifyMovedItems = ShouldNotifyLootDestination(dest);

		{
			// Hold the inventory read lock for the whole scan, mirroring HasLootableItem: every engine-memory
			// access below is routed through an SEH-guarded Try...Safe helper so a corrupt entry becomes a
			// skipped stack instead of an unwind past this frame. Under /EHsc an SEH unwind skips C++
			// destructors, so an unguarded fault here would leak the read lock and deadlock the next writer.
			ReadLockGuard guard(inventoryList->rwLock);

			std::uint32_t inventoryItemCount = 0;
			if (!TryGetInventoryItemCountSafe(inventoryList, inventoryItemCount))
			{
				return 0;
			}
			if (!sharedMatchCache)
			{
				localMatchCache.results.reserve(static_cast<std::size_t>(inventoryItemCount) * 2);
			}
			requests.reserve(inventoryItemCount);
			std::vector<InventoryTransferRequest> itemRequests;
			for (std::uint32_t itemIndex = 0; itemIndex < inventoryItemCount; ++itemIndex)
			{
				if (passBudget && passBudget->ShouldStop())
				{
					break;
				}

				TESForm* entryForm = nullptr;
				BGSInventoryItem::Stack* firstStack = nullptr;
				const BGSInventoryItem* item = nullptr;
				if (!TryGetInventoryEntrySafe(inventoryList, itemIndex, entryForm, firstStack, &item) || !entryForm)
				{
					continue;
				}
				// BGSInventoryItem::object is declared TESBoundObject*, so this static downcast
				// only restores the pointer's original type.
				auto* form = static_cast<TESBoundObject*>(entryForm);

				ENUM_FORM_ID formType{};
				if (!TryGetFormTypeSafe(form, formType))
				{
					continue;
				}
				if (!IsFormTypeMatchesItemType(formType, itemType))
				{
					continue;
				}

				bool validForm = false;
				const bool gotValidForm = TryIsValidFormSafe(
					form,
					props,
					&matchCache,
					validForm);
				if (!gotValidForm || !validForm)
				{
					continue;
				}

				bool lootableForm = false;
				const bool gotLootableForm = TryIsLootableFormSafe(
					form,
					props,
					&matchCache,
					lootableForm);
				if (!gotLootableForm || !lootableForm)
				{
					continue;
				}

				itemRequests.clear();
				std::uint32_t stackIndex = 0;
				for (auto stack = firstStack; stack;)
				{
					if (passBudget && passBudget->ShouldStop())
					{
						break;
					}

					auto* currentStack = stack;
					const auto currentStackIndex = stackIndex;
					// Advance eagerly through the SEH guard so the skip paths below never re-read a
					// suspect link raw; a faulting link ends the chain after the current stack.
					BGSInventoryItem::Stack* nextStack = nullptr;
					stack = TryGetNextStackSafe(currentStack, nextStack) ? nextStack : nullptr;
					++stackIndex;

					InventoryItemInfo stackInfo{};
					if (!TryGetInventoryStackInfoSafe(*currentStack, modBuffer, inventory_info_full, stackInfo))
					{
						REX::WARN(
							"source=native component=inventory_transfer event=stack_skipped reason=stack_info_exception operation=transfer_lootable_inventory_items item={:08X}",
							FormIDForLog(form));
						continue;
					}

					auto resolvedCount = stackInfo.totalCount;
					if (resolvedCount <= 0 && stackInfo.equipped)
					{
						resolvedCount = 1;
					}
					if (resolvedCount <= 0 && sourceIsDead && formType == ENUM_FORM_ID::kWEAP)
					{
						resolvedCount = 1;
					}
					if (resolvedCount <= 0)
					{
						continue;
					}
					bool lootableStack = false;
					if (!TryIsLootableInventoryItemSafe(form, stackInfo, props, &matchCache, lootableStack) ||
					    !lootableStack)
					{
						continue;
					}

					float unitWeight = 0.0F;
					BSTSmartPointer<ExtraDataList> preservedExtra;
					const auto preservationStackCount = stackInfo.totalCount > 0 ?
						stackInfo.totalCount :
						resolvedCount;
					if (!TryPrepareStackTransfer(
							*currentStack, form, resolvedCount, preservationStackCount, preservedExtra, capacity, &unitWeight))
					{
						continue;
					}

					itemRequests.push_back(InventoryTransferRequest{
						form,
						currentStackIndex,
						resolvedCount,
						unitWeight,
						std::move(preservedExtra),
						stackInfo,
						GetInventoryItemDisplayNameSafe(*item, form, currentStackIndex)
					});
				}

				for (auto it = itemRequests.rbegin(); it != itemRequests.rend(); ++it)
				{
					requests.push_back(std::move(*it));
				}
			}
		}

		std::int32_t movedStacks = 0;
		// Never consult the sticky ShouldStop() here: the scan above often trips it, and re-checking it
		// would discard an already-collected, already-eligible request list, leaving the container
		// permanently unlooted across repeated passes. Each applied request still costs multiple item-count
		// reads and a move, so a container with hundreds of eligible stacks could overrun the pass
		// ceiling by far. Keep applying until kMinApplyStacks stacks have actually moved, so every pass
		// makes progress on this container, then stop once the non-sticky IsPastCeiling() reports the
		// pass ceiling exceeded. Only successful moves count toward that minimum: a prefix of requests
		// that capacity rejects or that fail to move must not use it up, or the same prefix would block
		// every later stack on every pass. Whatever is left is found again by the next pass's scan.
		// Stopping between requests leaves no stale stack index behind: an item's stacks are queued
		// highest index first, so a move that empties a stack only shifts stacks after it, which were
		// already applied, and a request that is not applied is simply dropped rather than replayed later.
		constexpr std::int32_t kMinApplyStacks = 16;
		for (const auto& request : requests)
		{
			if (!request.object || request.count <= 0)
			{
				continue;
			}
			if (passBudget && movedStacks >= kMinApplyStacks && passBudget->IsPastCeiling())
			{
				// The scan finished, but applying its requests ran out of time.
				// Give the next inventory the same chance as after a scan timeout.
				passBudget->hitTimeBudget = true;
				break;
			}

			float acceptedWeight = 0.0F;
			if (capacity && !capacity->CanAccept(request.unitWeight, request.count, acceptedWeight))
			{
				matchCache.skipSource.Record(request.object, recent_loot::SkipReason::weight);
				continue;
			}

			std::int32_t srcBefore = 0;
			std::int32_t destBefore = 0;
			const bool gotSrcBefore = TryGetReferenceItemCountSafe(src, request.object, srcBefore);
			const bool gotDestBefore = TryGetReferenceItemCountSafe(dest, request.object, destBefore);

			auto remaining = request.count;
			bool transferFailed = false;
			auto moveRequest = [&]()
			{
				if (request.extra)
				{
					if (!TryMoveInventoryItemPreservingStackExtraSafe(
							src,
							dest,
							request.object,
							request.count,
							request.stackIndex,
							request.extra))
					{
						REX::WARN(
							"source=native component=inventory_transfer event=transfer_failed reason=instance_preserving_transfer_failed operation=transfer_lootable_inventory_items src={:08X} dest={:08X} item={:08X} count={} stack={}",
							FormIDForLog(src),
							FormIDForLog(dest),
							FormIDForLog(request.object),
							request.count,
							request.stackIndex);
						transferFailed = true;
					}
					else
					{
						remaining = 0;
					}
				}
				// Likewise no pass-budget check inside the chunk loop: abandoning a stack midway through its
				// own chunked move only splits one already-approved transfer, and the loop is bounded by
				// `remaining` (each iteration moves up to 65535 or breaks on failure).
				while (remaining > 0 && !request.extra)
				{
					const auto chunk = std::min<std::int32_t>(remaining, 65535);
					if (!TryMoveInventoryItemSafe(
							src,
							dest,
							request.object,
							chunk,
							request.stackIndex))
					{
						REX::WARN(
							"source=native component=inventory_transfer event=transfer_failed reason=move_failed operation=transfer_lootable_inventory_items src={:08X} dest={:08X} item={:08X} remaining={} stack={}",
							FormIDForLog(src),
							FormIDForLog(dest),
							FormIDForLog(request.object),
							remaining,
							request.stackIndex);
						break;
					}
					remaining -= chunk;
				}
			};
			if (dest->IsPlayerRef())
			{
				PlayerCharacter::ScopedInventoryChangeMessageContext context(true, false);
				moveRequest();
			}
			else
			{
				moveRequest();
			}
			if (transferFailed)
			{
				continue;
			}
			const auto movedCount = request.count - remaining;

			std::int32_t srcAfter = 0;
			std::int32_t destAfter = 0;
			const bool gotDestAfter = TryGetReferenceItemCountSafe(dest, request.object, destAfter);
			const bool observedDestIncrease =
				gotDestBefore && gotDestAfter && destAfter > destBefore;
			// A confirmed destination increase already determines the observed count.
			// Keep source verification for fallback and failure diagnostics.
			const bool gotSrcAfter = (movedCount <= 0 || !observedDestIncrease) &&
				TryGetReferenceItemCountSafe(src, request.object, srcAfter);
			const bool observedSourceReduction =
				gotSrcBefore && gotSrcAfter && srcAfter < srcBefore;
			const bool countUnavailable =
				!gotSrcBefore && !gotSrcAfter && !gotDestBefore && !gotDestAfter;

			if (movedCount > 0 && (observedSourceReduction || observedDestIncrease || countUnavailable))
			{
				++movedStacks;
				const auto observedMovedCount = GetObservedTransferCount(
					srcBefore,
					srcAfter,
					gotSrcBefore,
					gotSrcAfter,
					destBefore,
					destAfter,
					gotDestBefore,
					gotDestAfter,
					movedCount);
				if (capacity)
				{
					// Charge the capacity budget for what actually moved, not the full requested
					// count: a chunked move that failed partway through moves less than
					// request.count, and charging acceptedWeight (unitWeight * request.count)
					// would over-debit the shared pass budget and wrongly reject later items.
					const float chargedWeight = (capacity->enabled && observedMovedCount < request.count) ?
						request.unitWeight * static_cast<float>(observedMovedCount) :
						acceptedWeight;
					capacity->Accept(chargedWeight);
				}
				if (notifyMovedItems)
				{
					auto notificationInfo = request.info;
					notificationInfo.totalCount = observedMovedCount;
					QueueLootItemNotification(
						request.object,
						request.itemName,
						observedMovedCount,
						notificationInfo,
						&matchCache);
				}
				if (observedSourceReduction || observedDestIncrease)
				{
					recent_loot::Record(historyEpoch, request.object, request.itemName,
						std::min(observedMovedCount, movedCount));
				}
			}
			else
			{
				REX::WARN(
					"source=native component=inventory_transfer event=transfer_verification_failed reason=no_observed_transfer operation=transfer_lootable_inventory_items item={:08X} requested_count={} src_before={} src_after={} dest_before={} dest_after={} got_src_before={} got_src_after={} got_dest_before={} got_dest_after={}",
					FormIDForLog(request.object),
					request.count,
					srcBefore,
					srcAfter,
					destBefore,
					destAfter,
					gotSrcBefore,
					gotSrcAfter,
					gotDestBefore,
					gotDestAfter);
			}
		}

		return movedStacks;
	}

	std::int32_t TransferLootableInventoryItems(
		std::monostate, TESObjectREFR* src, TESObjectREFR* dest, std::uint32_t itemType)
	{
		return TransferLootableInventoryItemsImpl(src, dest, itemType, recent_loot::CurrentEpoch());
	}

	std::int32_t TransferInventoryItems(
		std::monostate,
		TESObjectREFR* src,
		TESObjectREFR* dest,
		std::uint32_t itemType,
		std::int32_t subType,
		BGSKeyword* looseModKeyword,
		bool suppressPlayerMessages,
		BGSListForm* excludedForms)
	{
		if (itemType == 0)
		{
			return 0;
		}

		// Read enable_carry_weight_limit once so the lock decision and the capacity
		// context's enabled state cannot disagree when the MCM flips the property
		// between the two reads mid-transfer.
		const bool trackCapacity = properties::GetBool(properties::enable_carry_weight_limit, false);
		std::unique_lock<std::mutex> capacityGuard;
		if (trackCapacity)
		{
			capacityGuard = std::unique_lock<std::mutex>(lootCapacityLock);
		}
		auto capacity = BuildDirectTransferCapacityContext(dest, trackCapacity);
		const bool destinationIsPlayer = dest && dest->IsPlayerRef();
		const bool notifyMovedItems = destinationIsPlayer &&
			!suppressPlayerMessages && injection_data::HasNotifyFilters();
		if (destinationIsPlayer)
		{
			PlayerCharacter::ScopedInventoryChangeMessageContext context(true, false);
			return TransferInventoryItemsImpl(
				src,
				dest,
				itemType,
				subType,
				looseModKeyword,
				&capacity,
				notifyMovedItems,
				excludedForms);
		}

		return TransferInventoryItemsImpl(
			src,
			dest,
			itemType,
			subType,
			looseModKeyword,
			&capacity,
			notifyMovedItems,
			excludedForms);
	}

	bool IsLootingSafe(std::monostate)
	{
		auto* ui = UI::GetSingleton();
		if (ui && ui->menuMode > 0)
		{
			return false;
		}

		auto* vats = VATS::GetSingleton();
		if (vats && vats->mode == VATS::VATS_MODE_ENUM::kPlayback)
		{
			return false;
		}

		return true;
	}

	void MoveInventoryItem(
		std::monostate,
		TESObjectREFR* src,
		TESObjectREFR* dest,
		TESForm* item,
		std::int32_t count,
		bool silent)
	{
		if (!src || !dest || src == dest || !item)
		{
			return;
		}

		auto* object = item->As<TESBoundObject>();
		if (!object)
		{
			return;
		}

		std::int32_t resolvedCount = count;
		if (resolvedCount < 0 && !TryGetReferenceItemCountSafe(src, object, resolvedCount))
		{
			return;
		}
		if (resolvedCount <= 0)
		{
			return;
		}
		// Single-item moves still need WEAP subtype classification for transfer
		// protection.
		EnsureItemTypeCache();

		std::vector<InventoryFormTransferRequest> requests;
		if (src->IsPlayerRef())
		{
			auto inventoryList = src->inventoryList;
			if (!inventoryList)
			{
				return;
			}

			std::vector<BGSMod::Attachment::Mod*> modBuffer;
			std::int32_t remainingRequested = resolvedCount;
			{
				ReadLockGuard guard(inventoryList->rwLock);
				for (auto& inventoryItem : inventoryList->data)
				{
					bool matches = false;
					if (!TryReadEngineData([&] {
						matches = inventoryItem.object && inventoryItem.object->formID == object->formID;
					}) || !matches)
					{
						continue;
					}

					bool formIsFavorite = false;
					if (!TryReadEngineData([&] { formIsFavorite = IsFavorite(object); }))
					{
						return;
					}
					const bool hasFavoriteStack = formIsFavorite && HasInventoryFavoriteStack(inventoryItem);
					bool retainedFormFavorite = false;

					std::uint32_t stackIndex = 0;
					for (auto stack = inventoryItem.stackData.get(); stack && remainingRequested > 0;)
					{
						auto* currentStack = stack;
						const auto currentStackIndex = stackIndex;
						// Advance eagerly through the SEH guard so the skip paths below never re-read
						// a suspect link raw; a faulting link ends the chain after the current stack.
						BGSInventoryItem::Stack* nextStack = nullptr;
						stack = TryGetNextStackSafe(currentStack, nextStack) ? nextStack : nullptr;
						++stackIndex;

						InventoryItemInfo stackInfo{};
						if (!TryGetInventoryStackInfoSafe(*currentStack, modBuffer, inventory_info_basic, stackInfo))
						{
							REX::WARN(
								"source=native component=inventory_transfer event=stack_skipped reason=stack_info_exception operation=move_inventory_item item={:08X}",
								FormIDForLog(object));
							continue;
						}
						if (stackInfo.totalCount <= 0)
						{
							continue;
						}

						// Transfer protection classifies the WEAP subtype, which can re-raise a
						// recoverable match-probe fault. Catch it inside the helper's own SEH frame
						// so the fault cannot unwind past this scope's ReadLockGuard, and fail closed
						// by skipping the suspect stack instead of moving it unprotected.
						std::int32_t protectedCount = 0;
						if (!TryGetPlayerTransferProtectedStackCountSafe(
								object,
								*currentStack,
								stackInfo,
								true,
								false,
								formIsFavorite,
								hasFavoriteStack,
								retainedFormFavorite,
								protectedCount))
						{
							REX::WARN(
								"source=native component=inventory_transfer event=stack_skipped reason=protected_count_exception operation=move_inventory_item item={:08X}",
								FormIDForLog(object));
							continue;
						}
						const auto movableCount = stackInfo.totalCount - protectedCount;
						if (movableCount <= 0)
						{
							continue;
						}

						const auto requestCount = std::min(movableCount, remainingRequested);
						BSTSmartPointer<ExtraDataList> preservedExtra;
						if (!TryPrepareStackTransfer(*currentStack, object, requestCount, stackInfo.totalCount, preservedExtra))
						{
							continue;
						}
						requests.push_back(InventoryFormTransferRequest{
							object,
							requestCount,
							0.0F,
							currentStackIndex,
							std::move(preservedExtra)
						});
						remainingRequested -= requestCount;
					}

					break;
				}
			}
		}
		else
		{
			auto inventoryList = src->inventoryList;
			if (!inventoryList)
			{
				return;
			}

			std::vector<BGSMod::Attachment::Mod*> modBuffer;
			std::int32_t remainingRequested = resolvedCount;
			{
				ReadLockGuard guard(inventoryList->rwLock);
				for (auto& inventoryItem : inventoryList->data)
				{
					bool matches = false;
					if (!TryReadEngineData([&] {
						matches = inventoryItem.object && inventoryItem.object->formID == object->formID;
					}) || !matches)
					{
						continue;
					}

					std::uint32_t stackIndex = 0;
					for (auto stack = inventoryItem.stackData.get(); stack && remainingRequested > 0;)
					{
						auto* currentStack = stack;
						const auto currentStackIndex = stackIndex;
						// Advance eagerly through the SEH guard so the skip paths below never re-read
						// a suspect link raw; a faulting link ends the chain after the current stack.
						BGSInventoryItem::Stack* nextStack = nullptr;
						stack = TryGetNextStackSafe(currentStack, nextStack) ? nextStack : nullptr;
						++stackIndex;

						InventoryItemInfo stackInfo{};
						if (!TryGetInventoryStackInfoSafe(*currentStack, modBuffer, inventory_info_basic, stackInfo))
						{
							REX::WARN(
								"source=native component=inventory_transfer event=stack_skipped reason=stack_info_exception operation=move_inventory_item item={:08X}",
								FormIDForLog(object));
							continue;
						}
						if (stackInfo.totalCount <= 0)
						{
							continue;
						}

						const auto requestCount = std::min(stackInfo.totalCount, remainingRequested);
						BSTSmartPointer<ExtraDataList> preservedExtra;
						if (!TryPrepareStackTransfer(*currentStack, object, requestCount, stackInfo.totalCount, preservedExtra))
						{
							continue;
						}
						requests.push_back(InventoryFormTransferRequest{
							object,
							requestCount,
							0.0F,
							currentStackIndex,
							std::move(preservedExtra)
						});
						remainingRequested -= requestCount;
					}

					break;
				}
			}
		}

		if (requests.empty())
		{
			return;
		}

		auto move = [&]()
		{
			// Removing a stack shifts only higher indices, which are already processed.
			for (auto it = requests.rbegin(); it != requests.rend(); ++it)
			{
				const auto& request = *it;
				auto remaining = request.count;
				if (request.extra)
				{
					if (!TryMoveInventoryItemPreservingStackExtraSafe(
							src,
							dest,
							request.object,
							request.count,
							request.stackIndex,
							request.extra))
					{
						REX::WARN(
							"source=native component=inventory_transfer event=transfer_failed reason=instance_preserving_transfer_failed operation=move_inventory_item src={:08X} dest={:08X} item={:08X} count={} stack={}",
							FormIDForLog(src),
							FormIDForLog(dest),
							FormIDForLog(request.object),
							request.count,
							request.stackIndex ? static_cast<std::int32_t>(*request.stackIndex) : -1);
						remaining = request.count;
					}
					else
					{
						remaining = 0;
					}
				}
				while (remaining > 0 && !request.extra)
				{
					const auto chunk = std::min<std::int32_t>(remaining, 65535);
					if (!TryMoveInventoryItemSafe(
							src,
							dest,
							request.object,
							chunk,
							request.stackIndex))
					{
						REX::WARN(
							"source=native component=inventory_transfer event=transfer_failed reason=move_failed operation=move_inventory_item src={:08X} dest={:08X} item={:08X} remaining={} stack={}",
							FormIDForLog(src),
							FormIDForLog(dest),
							FormIDForLog(item),
							remaining,
							request.stackIndex ? static_cast<std::int32_t>(*request.stackIndex) : -1);
						return;
					}
					remaining -= chunk;
				}
			}
		};

		if ((src->IsPlayerRef() || dest->IsPlayerRef()) && silent)
		{
			PlayerCharacter::ScopedInventoryChangeMessageContext context(true, false);
			move();
			return;
		}

		move();
	}

	void MoveInventoryItems(
		std::monostate,
		TESObjectREFR* src,
		TESObjectREFR* dest,
		std::uint32_t itemType,
		std::int32_t subType,
		bool silent)
	{
		const auto startedAt = Clock::now();
		if (!src || !dest || src == dest || itemType == 0 || itemType > all_item)
		{
			return;
		}

		std::int32_t movedItems = 0;
		if ((src->IsPlayerRef() || dest->IsPlayerRef()) && silent)
		{
			PlayerCharacter::ScopedInventoryChangeMessageContext context(true, false);
			movedItems = TransferInventoryItemsImpl(src, dest, itemType, subType, nullptr);
		}
		else
		{
			movedItems = TransferInventoryItemsImpl(src, dest, itemType, subType, nullptr);
		}

		if (movedItems > 0)
		{
			REX::DEBUG(
				"source=native component=inventory_transfer event=move_inventory_items_summary src={:08X} dest={:08X} item_type={} sub_type={} moved={} elapsed_ms={:.3f}",
				FormIDForLog(src),
				FormIDForLog(dest),
				itemType,
				subType,
				movedItems,
				ElapsedMilliseconds(startedAt));
		}
	}
}
