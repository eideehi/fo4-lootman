#pragma once

#include "papyrus_lootman.h"
#include "recent_loot.h"

#include <cassert>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <mutex>
#include <optional>
#include <string>
#include <string_view>
#include <type_traits>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <variant>
#include <vector>

#if defined(_MSC_VER)
#	include <excpt.h>
#endif

#include <RE/Fallout.h>
#include <RE/B/BSScriptUtil.h>

#include "injection_data.h"

namespace papyrus_lootman
{
	enum Generic : std::uint32_t
	{
		alch = 1 << 0,
		ammo = 1 << 1,
		armo = 1 << 2,
		book = 1 << 3,
		ingr = 1 << 4,
		keym = 1 << 5,
		misc = 1 << 6,
		weap = 1 << 7,
		all_item = alch | ammo | armo | book | ingr | keym | misc | weap,
	};

	enum ALCH : std::uint32_t
	{
		alcohol = 1 << 0,
		chemistry = 1 << 1,
		food = 1 << 2,
		nuka_cola = 1 << 3,
		stimpak = 1 << 4,
		syringe_ammo = 1 << 5,
		water = 1 << 6,
		other_alchemy = 1 << 7,
	};

	enum BOOK : std::uint32_t
	{
		perkmagazine = 1 << 0,
		other_book = 1 << 1,
	};

	enum MISC : std::uint32_t
	{
		bobblehead = 1 << 0,
		other_miscellaneous = 1 << 1,
	};

	enum WEAP : std::uint32_t
	{
		grenade = 1 << 0,
		mine = 1 << 1,
		other_weapon = 1 << 2,
	};

	struct InventoryItemInfo
	{
		bool dropped = false;
		bool featured = false;
		bool unscrappable = false;
		bool equipped = false;
		bool legendary = false;
		bool questItem = false;
		std::int32_t totalCount = 0;
	};

	struct EquipmentData
	{
		bool isLegendary = false;
		bool isFeaturedItem = false;
		bool isUnscrappable = false;
	};

	enum InventoryInfoFlags : std::uint32_t
	{
		inventory_info_basic = 0,
		inventory_info_equipment = 1 << 0,
		inventory_info_quest = 1 << 1,
		inventory_info_full = inventory_info_equipment | inventory_info_quest,
	};

	struct MatchCache
	{
		std::unordered_map<std::uint64_t, bool> results;
		recent_loot::SkipSource skipSource;
	};

	struct PropertiesSnapshot
	{
		bool notLootingFromSettlement = false;
		bool lootingLegendaryOnly = false;
		bool alwaysLootingExplosives = false;
		bool alwaysLootingClothing = false;
		int lootableAlchItemType = 0;
		int lootableBookItemType = 0;
		int lootableMiscItemType = 0;
		int lootableWeapItemType = 0;
		int lootableInventoryItemType = 0;

		static PropertiesSnapshot Capture();
	};

	using Clock = std::chrono::steady_clock;

	struct LootCapacityContext
	{
		bool enabled = false;
		bool valid = false;
		float projectedWeight = 0.0F;
		float limit = 0.0F;

		bool CanAcceptAny() const;
		bool CanAccept(float unitWeight, std::int32_t count, float& outWeight) const;
		void Accept(float weight);
	};

	inline constexpr std::size_t kMaxItemsProcessedPerThreadLimit = 10000;
	// Always-on safety net for LootPassBudget::ShouldStop()'s elapsed-time check when the
	// user has not enabled the MCM time budget. It sits comfortably above the MCM slider's
	// documented maximum (30ms, docs/user-guide.md's "Time Budget" row) so it never changes
	// behavior for anyone using that slider, and only bounds the otherwise-unbounded case
	// where a single huge inventory scan would run with no time cap at all.
	inline constexpr double kHardPassCeilingMs = 50.0;

	struct LootPassBudget
	{
		Clock::time_point startedAt = Clock::now();
		bool useTimeBudget = false;
		double timeBudgetMs = 0.0;
		std::size_t hardMaxObjects = kMaxItemsProcessedPerThreadLimit;
		std::size_t maxObjects = 32;
		std::size_t maxContainers = 4;
		std::size_t maxActors = 4;
		std::size_t maxActivationRefs = 8;
		std::size_t scannedObjects = 0;
		std::size_t processedObjects = 0;
		std::size_t processedContainers = 0;
		std::size_t processedActors = 0;
		std::size_t processedActivationRefs = 0;
		bool hitObjectLimit = false;
		bool hitTimeBudget = false;

		static LootPassBudget Capture();
		bool ShouldStop();
		bool IsPastCeiling() const;
		bool CanProcessCategory(RE::ENUM_FORM_ID formType) const;
		void MarkProcessed(RE::ENUM_FORM_ID formType);
	};

	extern std::mutex lootCapacityLock;

	template <class T>
	struct ReadLockGuard
	{
		explicit ReadLockGuard(T& a_lock) :
			lock(a_lock)
		{
			lock.lock_read();
		}

		~ReadLockGuard()
		{
			lock.unlock_read();
		}

		T& lock;
	};

	bool PackFormSafe(
		RE::BSScript::Variable& a_var,
		RE::TESForm* form,
		std::uint32_t vmTypeID);

	inline bool PackObjectReferenceSafe(
		RE::BSScript::Variable& a_var,
		RE::TESObjectREFR* ref)
	{
		return PackFormSafe(
			a_var,
			ref,
			static_cast<std::uint32_t>(RE::TESObjectREFR::FORM_ID));
	}

	void InstallEncounterZoneResetSuppressionHooks();
	void InstallWorkbenchSharedContainerHooks();
	void InstallWorkshopMaterialProbeHooks();
	void ResetTransientState();
	// Workshop hook install results, fixed once the hooks are installed at plugin
	// load, and whether any settlement supply link is remembered right now.
	bool IsSharedWorkshopContainerAugmentationInstalled();
	bool IsWorkshopMaterialBehaviorInstalled();
	bool IsWorkshopMaterialDiagnosticsInstalled();
	bool HasRememberedWorkshopSupplyLinks();
	// Keeps the game runtime version F4SE reports at plugin load for the console checks.
	void SetRuntimeVersion(REL::Version runtimeVersion);

	using SehCall = void (*)(void*);

	double ElapsedMilliseconds(const Clock::time_point& startedAt);
	int SehFilterRecoverable(unsigned long code);
	bool ExecuteSehCallSafe(SehCall call, void* context);

	// For callers without an enclosing probe. Neither this frame nor the callback
	// may own resources that need C++ unwinding.
	template <class Probe>
	bool TryReadEngineData(const Probe& probe)
	{
#if defined(_MSC_VER)
		__try
		{
			probe();
			return true;
		}
		__except (SehFilterRecoverable(GetExceptionCode()))
		{
			return false;
		}
#else
		probe();
		return true;
#endif
	}

	RE::TESObjectREFR* TryFindNearestValidWorkshop(RE::TESObjectREFR* ref);
	bool GetMods(
		RE::ExtraDataList* extraDataList,
		std::vector<RE::BGSMod::Attachment::Mod*>* list);
	EquipmentData GetEquipmentData(
		RE::ExtraDataList* extraDataList,
		std::vector<RE::BGSMod::Attachment::Mod*>* buffer);
	bool TryGetEquipmentDataSafe(
		RE::ExtraDataList* extraDataList,
		std::vector<RE::BGSMod::Attachment::Mod*>* buffer,
		EquipmentData& outData);
	bool UsesWorldReferenceTransfer(RE::ENUM_FORM_ID formType);
	bool IsFormTypeMatch(RE::ENUM_FORM_ID formType, RE::ENUM_FORM_ID matchingType);
	bool IsFormTypeMatchesItemType(RE::ENUM_FORM_ID formType, std::uint32_t itemType);
	std::uint32_t FormTypeToEnabledBit(RE::ENUM_FORM_ID formType);
	std::int32_t FormTypeToBucketIndex(RE::ENUM_FORM_ID formType);
	bool IsPlayable(const RE::TESForm* form);
	bool IsFavorite(const RE::TESForm* form);
	bool HasInventoryFavoriteStack(const RE::BGSInventoryItem& item);
	std::int32_t GetPlayerProtectedStackCount(
		const RE::TESForm* form,
		const RE::BGSInventoryItem::Stack& stack,
		const InventoryItemInfo& stackInfo,
		bool ownerIsPlayer,
		bool ownerIsDead,
		bool formIsFavorite,
		bool hasFavoriteStack,
		bool& retainedFormFavorite);
	std::int32_t GetPlayerTransferProtectedStackCount(
		const RE::TESForm* form,
		const RE::BGSInventoryItem::Stack& stack,
		const InventoryItemInfo& stackInfo,
		bool ownerIsPlayer,
		bool ownerIsDead,
		bool formIsFavorite,
		bool hasFavoriteStack,
		bool& retainedFormFavorite);
	bool TryGetPlayerTransferProtectedStackCountSafe(
		const RE::TESForm* form,
		const RE::BGSInventoryItem::Stack& stack,
		const InventoryItemInfo& stackInfo,
		bool ownerIsPlayer,
		bool ownerIsDead,
		bool formIsFavorite,
		bool hasFavoriteStack,
		bool& retainedFormFavorite,
		std::int32_t& outProtectedCount);
	bool IsDeadForLooting(const RE::TESObjectREFR* ref);
	bool IsSettlement(const RE::BGSEncounterZone* zone);
	bool IsOwnerEmptyOrFriend(RE::TESForm* owner);
	bool CheckPrecondition(const RE::TESObjectREFR* ref);
	bool IsDeferredActivationAmmoCandidate(RE::TESObjectREFR* ref, RE::TESForm* baseForm = nullptr);
	bool IsQuestItem(RE::ExtraDataList* extraDataList);
	std::string GetInventoryItemDisplayNameSafe(
		const RE::BGSInventoryItem& item,
		RE::TESForm* fallbackForm,
		std::uint32_t stackIndex);
	bool IsInvisibleContainerForm(const RE::TESForm* form);
	void QueueLootItemNotification(
		RE::TESForm* form,
		const std::string& itemName,
		std::int32_t count,
		const InventoryItemInfo& info,
		MatchCache* matchCache = nullptr);
	bool ShouldNotifyLootDestination(RE::TESObjectREFR* dest);
	InventoryItemInfo BuildWorldReferenceNotificationInfo(
		RE::TESObjectREFR* ref,
		RE::TESBoundObject* object,
		std::int32_t count);
	RE::TBO_InstanceData* GetInstanceData(const RE::ExtraDataList* extraDataList);
	RE::TBO_InstanceData* GetInstanceData(const RE::TESObjectREFR* ref);
	bool HasKeyword(const RE::TESForm* form, RE::BGSKeyword* kw, RE::TBO_InstanceData* data = nullptr);
	bool HasKeyword(
		const RE::TESForm* form,
		const std::vector<RE::BGSKeyword*>& keywords,
		RE::TBO_InstanceData* data = nullptr);
	bool TryReadFormIDSafe(
		const RE::TESForm* form,
		RE::TESFormID& outFormID,
		unsigned long& outExceptionCode);
	bool TryHasKeywordSafe(
		const RE::TESForm* form,
		RE::BGSKeyword* keyword,
		RE::TBO_InstanceData* data,
		bool& outMatched,
		unsigned long& outExceptionCode);
	bool TryHasKeywordSafe(
		const RE::TESForm* form,
		const std::vector<RE::BGSKeyword*>& keywords,
		RE::TBO_InstanceData* data,
		bool& outMatched,
		unsigned long& outExceptionCode);
	bool TryHasReferenceKeywordSafe(
		const RE::TESObjectREFR* ref,
		const std::vector<RE::BGSKeyword*>& keywords,
		bool& outMatched,
		unsigned long& outExceptionCode);
	[[noreturn]] void RaiseMatchProbeException(unsigned long exceptionCode);
	bool MatchesAny(const RE::TESForm* form, const injection_data::Key& key);
	bool MatchesAnyCached(
		const RE::TESForm* form,
		const injection_data::Key& key,
		MatchCache* cache);
	bool TryMatchesAnyCachedSafe(
		const RE::TESForm* form,
		const injection_data::Key& key,
		MatchCache* cache,
		bool& outMatched);
	const char* GetFormEditorIDOrEmpty(const RE::TESForm* form);
	std::string GetFormName(RE::TESForm* form);
	std::string GetSourceIdentifier(RE::TESForm* form);
	RE::TESFormID FormIDForLog(const RE::TESForm* form);
	std::string GetFormTypeName(RE::ENUM_FORM_ID formType);
	// Collapse control/whitespace runs and neutralize quotes in attacker-influenced free text (form
	// display names, Papyrus-supplied prefixes) before it is interpolated into structured key="..."
	// logs, so a crafted value cannot inject CR/LF record splits or forged key=value tokens.
	std::string SanitizeDiagnosticText(const std::string& value);
	std::string SanitizeDiagnosticText(const char* value);
	void EnsureItemTypeCache();
	ALCH GetALCHType(const RE::TESForm* form);
	BOOK GetBOOKType(const RE::TESForm* form);
	MISC GetMISCType(const RE::TESForm* form);
	WEAP GetWEAPType(const RE::TESForm* form);
	bool TryGetInventoryItemInfoSafe(
		const RE::BGSInventoryItem& item,
		std::vector<RE::BGSMod::Attachment::Mod*>& buffer,
		std::uint32_t infoFlags,
		InventoryItemInfo& outInfo);
	bool TryGetInventoryStackInfoSafe(
		const RE::BGSInventoryItem::Stack& stack,
		std::vector<RE::BGSMod::Attachment::Mod*>& buffer,
		std::uint32_t infoFlags,
		InventoryItemInfo& outInfo);
	// SEH-guarded single-read helpers for scanning a possibly corrupt inventory while its read lock is
	// held; each converts an access violation into a false return instead of unwinding past the caller.
	bool TryGetInventoryItemCountSafe(RE::BGSInventoryList* inventoryList, std::uint32_t& outCount);
	bool TryGetInventoryEntrySafe(
		RE::BGSInventoryList* inventoryList,
		std::uint32_t index,
		RE::TESForm*& outForm,
		RE::BGSInventoryItem::Stack*& outFirstStack,
		const RE::BGSInventoryItem** outItem = nullptr);
	bool TryGetFormTypeSafe(const RE::TESForm* form, RE::ENUM_FORM_ID& outFormType);
	bool TryGetNextStackSafe(RE::BGSInventoryItem::Stack* stack, RE::BGSInventoryItem::Stack*& outNext);
	bool TryIsLootableInventoryItemSafe(
		const RE::TESForm* form,
		const InventoryItemInfo& info,
		const PropertiesSnapshot* props,
		MatchCache* matchCache,
		bool& outResult);
	bool TryGetStackExtraSafe(
		const RE::BGSInventoryItem::Stack& stack,
		RE::BSTSmartPointer<RE::ExtraDataList>& outExtra);
	bool TryGetInstanceDataSafe(const RE::ExtraDataList* extra, RE::TBO_InstanceData*& outInstanceData);
	bool EnsureContainerInventoryListForLootScan(RE::TESObjectREFR* ref, RE::TESForm* baseForm);
	bool TryGetReferenceItemCountSafe(
		RE::TESObjectREFR* ref,
		RE::TESBoundObject* object,
		std::int32_t& outCount);
	std::int32_t GetObservedMovedCount(
		std::int32_t beforeCount,
		std::int32_t afterCount,
		bool gotBefore,
		bool gotAfter,
		std::int32_t fallbackCount);
	std::int32_t GetObservedTransferCount(
		std::int32_t srcBefore,
		std::int32_t srcAfter,
		bool gotSrcBefore,
		bool gotSrcAfter,
		std::int32_t destBefore,
		std::int32_t destAfter,
		bool gotDestBefore,
		bool gotDestAfter,
		std::int32_t fallbackCount);
	bool TryGetItemUnitWeightSafe(
		RE::TESBoundObject* object,
		RE::TBO_InstanceData* instanceData,
		float& outWeight);
	bool TryGetContainerWeightSafe(RE::TESObjectREFR* ref, float& outWeight);
	float GetActorCarryWeight(RE::TESObjectREFR* actorRef);
	LootCapacityContext BuildLootCapacityContext(
		RE::TESObjectREFR* player,
		RE::TESObjectREFR* pendingContainer,
		RE::TESObjectREFR* workshop,
		bool trackCapacity);
	LootCapacityContext BuildDirectTransferCapacityContext(RE::TESObjectREFR* dest, bool trackCapacity);
	std::int32_t GetWorldReferenceItemCount(RE::TESObjectREFR* ref);
	bool TryAddWorldReferenceToContainerSafe(
		RE::TESObjectREFR* dest,
		RE::TESObjectREFR* ref,
		std::int32_t count);
	bool TryAddInventoryItemSafe(
		RE::TESObjectREFR* dest,
		RE::TESBoundObject* object,
		std::uint32_t count,
		RE::BSTSmartPointer<RE::ExtraDataList> extra);
	bool TryActivateRefSafe(
		RE::TESObjectREFR* ref,
		RE::TESObjectREFR* actionRef,
		bool defaultProcessingOnly);
	bool TryRemoveItemsSafe(
		RE::TESObjectREFR* ref,
		RE::TESBoundObject* object,
		std::int32_t count);
	bool TryMoveInventoryItemSafe(
		RE::TESObjectREFR* src,
		RE::TESObjectREFR* dest,
		RE::TESBoundObject* object,
		std::int32_t count,
		std::optional<std::uint32_t> stackIndex = std::nullopt);
	bool TryRemoveScrapSourceSafe(
		RE::TESObjectREFR* owner,
		RE::TESBoundObject* object,
		std::int32_t count,
		std::optional<std::uint32_t> stackIndex);
	std::optional<bool> ShouldPreserveStackExtraForTransfer(
		RE::TESBoundObject* object,
		RE::ExtraDataList* extra,
		std::int32_t movingCount,
		std::int32_t stackCount);
	bool TryMoveInventoryItemPreservingStackExtraSafe(
		RE::TESObjectREFR* src,
		RE::TESObjectREFR* dest,
		RE::TESBoundObject* object,
		std::int32_t count,
		std::optional<std::uint32_t> stackIndex,
		RE::BSTSmartPointer<RE::ExtraDataList> extra);
	bool IsReferenceLockedForLooting(RE::TESObjectREFR* ref);
	// True when TryUnlockContainerForLooting could open ref right now with the bobby pins the player
	// or the workshop holds. Reads only: it removes no pins and leaves the lock as it is.
	bool CanUnlockContainerForLootingNow(
		RE::TESObjectREFR* ref,
		RE::TESObjectREFR* playerRef,
		RE::TESObjectREFR* workshopRef,
		RE::TESForm* bobbyPin,
		RE::BGSPerk* locksmith01,
		RE::BGSPerk* locksmith02,
		RE::BGSPerk* locksmith03,
		RE::BGSPerk* locksmith04,
		bool unlockLockedContainer,
		recent_loot::SkipReason& reason);
	bool TryUnlockContainerForLooting(
		RE::TESObjectREFR* ref,
		RE::TESObjectREFR* playerRef,
		RE::TESObjectREFR* workshopRef,
		RE::TESForm* bobbyPin,
		RE::BGSPerk* locksmith01,
		RE::BGSPerk* locksmith02,
		RE::BGSPerk* locksmith03,
		RE::BGSPerk* locksmith04,
		bool unlockLockedContainer);
	bool TryLootWorldReference(
		RE::TESObjectREFR* ref,
		RE::TESObjectREFR* dest,
		RE::TESObjectREFR* player,
		bool playPickupSound,
		LootCapacityContext* capacity,
		std::uint64_t historyEpoch);
	bool TryLootDeferredActivationAmmoReference(
		RE::TESObjectREFR* ref,
		RE::TESObjectREFR* dest,
		RE::TESObjectREFR* player,
		bool playPickupSound,
		LootCapacityContext* capacity,
		std::uint64_t historyEpoch);
	// Which evidence an activation of a reference can leave behind, which is what
	// decides how many attempts it gets before its hold arms. The discriminator is the
	// produce item rather than the form type, because the produce probe is the only
	// yield this plugin can ever observe.
	enum class ActivationPolicy
	{
		// A TESFlora base with a produce item: the engine adds the produce inside the
		// activation call, so a miss here is genuinely observed. Several observed misses
		// are what count up to this policy's attempt limit and arm its short hold.
		kFloraProbe,
		// Everything else. A plain activator delivers from an OnActivate script the VM
		// dispatches asynchronously, so no observation made here or on any later pass
		// can tell a delivery from a dud, and it gets a single attempt.
		kPlainActivator,
	};
	ActivationPolicy GetActivationPolicy(RE::TESBoundObject* baseObject);
	// How an activation attempt ended, from the point of view of attempt accounting.
	// A plain bool cannot express it: "did not yield" and "never got as far as
	// activating" both look like failure to the caller but mean opposite things for
	// the hold.
	enum class ActivationOutcome
	{
		// A gate ahead of the activation rejected the reference (no produce item, an
		// unreadable unit weight, a destination at capacity). That says something
		// about the destination or the settings, never about the reference, so it may
		// neither count an attempt nor clear one.
		kNotAttempted,
		// The engine accepted the activation but nothing observable followed: a plain
		// activator hands its items out from an OnActivate script, which the VM
		// dispatches asynchronously. No later observation resolves it either, so the
		// caller counts the attempt instead of waiting for a verdict that never comes.
		kAttemptedUnobservable,
		// The activation was attempted and is known not to have delivered anything.
		// A refused activation lands here too: a refusal is evidence about the
		// reference itself.
		kActivatedNoYield,
		// The activation was observed to deliver, or the observation was inconclusive
		// and uncertainty is resolved in the reference's favour.
		kYielded,
	};
	bool TryLootActivationReference(
		RE::TESObjectREFR* ref,
		RE::TESObjectREFR* actionRef,
		RE::TESObjectREFR* player,
		bool playPickupSound,
		LootCapacityContext* capacity,
		std::uint64_t historyEpoch,
		ActivationOutcome* outOutcome = nullptr);
	void PlayContainerAnimation(RE::TESObjectREFR* ref, RE::TESObjectREFR* activator);
	std::int32_t TransferInventoryItemsImpl(
		RE::TESObjectREFR* src,
		RE::TESObjectREFR* dest,
		std::uint32_t itemType,
		std::int32_t subType,
		RE::BGSKeyword* looseModKeyword,
		LootCapacityContext* capacity = nullptr,
		bool notifyMovedItems = false,
		const RE::BGSListForm* excludedForms = nullptr);
	std::int32_t TransferLootableInventoryItemsImpl(
		RE::TESObjectREFR* src,
		RE::TESObjectREFR* dest,
		std::uint32_t itemType,
		std::uint64_t historyEpoch,
		const PropertiesSnapshot* props = nullptr,
		LootCapacityContext* capacity = nullptr,
		LootPassBudget* passBudget = nullptr,
		MatchCache* matchCache = nullptr);
	bool TryLockObject(RE::TESObjectREFR* obj);
	void UnlockObject(std::uint32_t formId);
	bool IsRecentlyLootedWorldRef(const RE::TESObjectREFR* ref);
	bool TryMarkRecentlyLootedWorldRef(RE::TESObjectREFR* ref);
	// A short retry hold lets later passes bypass an inventory scan interrupted by
	// the shared time ceiling. Queries never extend the hold.
	bool IsInventoryScanHeld(const RE::TESObjectREFR* ref);
	void RecordInventoryScanHold(const RE::TESObjectREFR* ref);
	RE::TESFormID TakeInterruptedInventory();
	// Bounded activation-attempt accounting for activation refs (ACTI/FLOR), keyed per
	// reference and scaled by the policy above.
	//
	// IsActivationHeld is a pure query: it reports whether the reference is inside a
	// live hold and changes nothing. A query that handed back retries is what let a
	// gate further down the same pass consume the retry without activating anything.
	// RecordActivationAttempt counts one attempt, and it is the count reaching the
	// policy limit that arms the hold; an attempt made after a hold had already expired
	// lengthens the next one. It returns true whenever the reference sits at or above
	// its limit afterwards, which is a level and not an edge, so repeated attempts keep
	// reporting true. ClearActivationAttempts drops the history outright and nothing
	// but an observed produce delivery justifies calling it.
	bool IsActivationHeld(const RE::TESObjectREFR* ref, ActivationPolicy policy);
	bool RecordActivationAttempt(RE::TESObjectREFR* ref, ActivationPolicy policy);
	void ClearActivationAttempts(RE::TESObjectREFR* ref);
	bool IsPapyrusObjectHandleAvailable(RE::TESObjectREFR* ref);
	bool IsIncludedQuestItem(const RE::TESForm* form, MatchCache* matchCache);
	InventoryItemInfo GetInventoryItemInfo(
		const RE::BGSInventoryItem& item,
		std::vector<RE::BGSMod::Attachment::Mod*>& buffer,
		std::uint32_t infoFlags);
	bool IsValidInventoryItem(
		const RE::TESForm* form,
		const InventoryItemInfo& info,
		MatchCache* matchCache);
	bool IsLootableInventoryItem(
		const RE::TESForm* form,
		const InventoryItemInfo& info,
		const PropertiesSnapshot* props,
		MatchCache* matchCache = nullptr);
	bool HasLootableItem(
		RE::BGSInventoryList* inventoryList,
		const PropertiesSnapshot* props,
		MatchCache* matchCache,
		bool sourceIsDead,
		std::vector<RE::BGSMod::Attachment::Mod*>* modBuffer = nullptr,
		LootPassBudget* passBudget = nullptr);
	bool TryIsValidFormSafe(
		RE::TESForm* form,
		const PropertiesSnapshot* props,
		MatchCache* matchCache,
		bool& outResult);
	bool TryIsLootableFormSafe(
		RE::TESForm* form,
		const PropertiesSnapshot* props,
		MatchCache* matchCache,
		bool& outResult);
	bool TryIsValidObjectSafe(
		RE::TESObjectREFR* ref,
		const PropertiesSnapshot* props,
		RE::TESForm* baseForm,
		MatchCache* matchCache,
		bool& outResult);
	bool TryIsLootableObjectSafe(
		RE::TESObjectREFR* ref,
		const PropertiesSnapshot* props,
		RE::TESForm* baseForm,
		std::vector<RE::BGSMod::Attachment::Mod*>* modBuffer,
		MatchCache* matchCache,
		bool& outResult,
		LootPassBudget* passBudget = nullptr);

	std::int32_t FindNearestValidWorkshopId(std::monostate, RE::TESObjectREFR* ref);
	void LogEvent(
		std::monostate,
		RE::BSFixedString component,
		RE::BSFixedString eventName,
		RE::BSFixedString fields,
		std::int32_t logLevel);
	void ShowSystemMessage(std::monostate, std::int32_t messageId);
	void ShowSystemMessageWithName(std::monostate, std::int32_t messageId, RE::TESForm* nameSource);
	// Config-terminal change notifications: "[LootMan] <label>: <value>", localized.
	// labelKey reuses the existing $PAGE_* MCM label keys; valueKey reuses value label
	// keys (e.g. log-level names). Visible while a terminal is open (native HUD path).
	void ShowConfigBool(std::monostate, RE::BSFixedString labelKey, bool value);
	void ShowConfigInt(std::monostate, RE::BSFixedString labelKey, std::int32_t value);
	void ShowConfigFloat(std::monostate, RE::BSFixedString labelKey, float value);
	void ShowConfigText(std::monostate, RE::BSFixedString labelKey, RE::BSFixedString valueKey);
	std::int32_t GetLogLevel(std::monostate);
	void SetLogLevel(std::monostate, std::int32_t logLevel);
	std::string GetHexID(std::monostate, RE::TESForm* form);
	std::int32_t DumpNearbyObjectDiagnostics(
		std::monostate, RE::TESObjectREFR* player, RE::BSFixedString context);
	void RememberWorkshopSupplyLink(
		std::monostate,
		RE::TESForm* targetLocationForm,
		RE::TESObjectREFR* lootManWorkshop,
		RE::BSFixedString prefix);
	void ForgetWorkshopSupplyLink(
		std::monostate, RE::TESForm* targetLocationForm, RE::BSFixedString prefix);
	void ResetWorkshopRuntimeState(std::monostate, RE::BSFixedString context);
	void ClearWorkshopRuntimeState(const char* context);
	std::int32_t TransferLootableInventoryItems(
		std::monostate, RE::TESObjectREFR* src, RE::TESObjectREFR* dest, std::uint32_t itemType);
	std::int32_t TransferInventoryItems(
		std::monostate,
		RE::TESObjectREFR* src,
		RE::TESObjectREFR* dest,
		std::uint32_t itemType,
		std::int32_t subType,
		RE::BGSKeyword* looseModKeyword,
		bool suppressPlayerMessages,
		RE::BGSListForm* excludedForms);
	bool IsLootingSafe(std::monostate);
	void MoveInventoryItem(
		std::monostate,
		RE::TESObjectREFR* src,
		RE::TESObjectREFR* dest,
		RE::TESForm* item,
		std::int32_t count,
		bool silent);
	void MoveInventoryItems(
		std::monostate,
		RE::TESObjectREFR* src,
		RE::TESObjectREFR* dest,
		std::uint32_t itemType,
		std::int32_t subType,
		bool silent);
	std::int32_t LootNearbyReferences(
		std::monostate,
		RE::TESObjectREFR* player,
		RE::TESObjectREFR* dest,
		RE::TESObjectREFR* activator,
		RE::TESObjectREFR* workshop,
		std::uint32_t formType,
		std::uint32_t itemType,
		bool playPickupSound,
		bool playContainerAnimation,
		bool unlockLockedContainer,
		RE::TESForm* bobbyPin,
		RE::BGSPerk* locksmith01,
		RE::BGSPerk* locksmith02,
		RE::BGSPerk* locksmith03,
		RE::BGSPerk* locksmith04);
	std::vector<std::int32_t> LootNearbyEnabledReferences(
		std::monostate,
		RE::TESObjectREFR* player,
		RE::TESObjectREFR* dest,
		RE::TESObjectREFR* activator,
		RE::TESObjectREFR* workshop,
		std::uint32_t enabledFormTypeMask,
		std::uint32_t itemType,
		bool playPickupSound,
		bool playContainerAnimation,
		bool unlockLockedContainer,
		RE::TESForm* bobbyPin,
		RE::BGSPerk* locksmith01,
		RE::BGSPerk* locksmith02,
		RE::BGSPerk* locksmith03,
		RE::BGSPerk* locksmith04);
	void ScrapInventoryItems(
		std::monostate,
		RE::TESObjectREFR* inventoryOwner,
		RE::TESObjectREFR* componentReceiver,
		std::uint32_t itemType);
	std::vector<std::int32_t> ScrapInventoryItemsWithResults(
		std::monostate,
		RE::TESObjectREFR* inventoryOwner,
		RE::TESObjectREFR* componentReceiver,
		std::uint32_t itemType);
	void PlayPickUpSound(
		std::monostate, RE::TESObjectREFR* player, RE::TESObjectREFR* obj);
	void FinalizeWorldPickup(std::monostate, RE::TESObjectREFR* ref);
	void OnUpdateLootManProperty(std::monostate, RE::BSFixedString propertyName);
	// Console checks. Each queues one task that prints "[LootMan] ..." lines to the
	// console and mirrors them to the native log. They only read state.
	void CheckEnv(std::monostate);
	void CheckStatus(
		std::monostate,
		RE::TESObjectREFR* player,
		RE::TESObjectREFR* lootManRef,
		RE::TESObjectREFR* workshop,
		bool isOverweight);
}

namespace RE::BSScript::detail
{
	// These detail:: specializations only intercept packing that routes through detail::PackVariable:
	// std::vector<T*> return elements, struct field inserts, and nullable wrappers. That is why native
	// methods returning std::vector<TESForm*>/std::vector<TESObjectREFR*> marshal safely.
	//
	// They do NOT cover a native method that returns a *bare* scalar TESForm-derived pointer: that path
	// is NativeFunction::MarshallAndDispatch's unqualified PackVariable(retVal, ...), which resolves to
	// RE::BSScript::PackVariable (not detail::) and hits the default object-pointer overload whose
	// CreateObject call is the broken-vtable hazard (#3) crash. So: never bind a native method that
	// returns a scalar TESForm*/TESObjectREFR*/TESForm-derived pointer. Return std::vector<T*> (even a
	// single element) or pack manually via PackFormSafe/PackObjectReferenceSafe.
	//
	// Keep these specializations visible to the Register() translation unit so they are in scope before
	// BindNativeMethod instantiates the return-packing path there.
	template <>
	inline void PackVariable<TESObjectREFR*>(Variable& a_var, TESObjectREFR*&& a_val)
	{
		(void)papyrus_lootman::PackObjectReferenceSafe(a_var, a_val);
	}

	template <>
	inline void PackVariable<TESForm*>(Variable& a_var, TESForm*&& a_val)
	{
		const auto vmTypeID = a_val
			? static_cast<std::uint32_t>(a_val->GetFormType())
			: static_cast<std::uint32_t>(TESForm::FORM_ID);
		(void)papyrus_lootman::PackFormSafe(a_var, a_val, vmTypeID);
	}
}
