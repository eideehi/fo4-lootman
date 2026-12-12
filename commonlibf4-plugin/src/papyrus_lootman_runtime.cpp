#include "papyrus_lootman_internal.h"
#include "papyrus_lootman_extra_data.h"

#include <chrono>
#include <excpt.h>

namespace papyrus_lootman
{
	using namespace RE;

	double ElapsedMilliseconds(const Clock::time_point& startedAt)
	{
		return std::chrono::duration<double, std::milli>(Clock::now() - startedAt).count();
	}

	int SehFilterRecoverable(unsigned long code)
	{
		constexpr unsigned long kAccessViolation = 0xC0000005UL;
		constexpr unsigned long kDatatypeMisalignment = 0x80000002UL;
		switch (code)
		{
		case kAccessViolation:
		case kDatatypeMisalignment:
			return 1;
		default:
			return 0;
		}
	}

	bool ExecuteSehCallSafe(SehCall call, void* context)
	{
#if defined(_MSC_VER)
		__try
		{
			call(context);
			return true;
		}
		__except (SehFilterRecoverable(GetExceptionCode()))
		{
			return false;
		}
#else
		call(context);
		return true;
#endif
	}

	struct FindNearestWorkshopCallContext
	{
		TESObjectREFR* ref = nullptr;
		TESObjectREFR* workshop = nullptr;
	};

	void InvokeFindNearestValidWorkshopCall(void* opaque)
	{
		auto* context = static_cast<FindNearestWorkshopCallContext*>(opaque);
		auto* workshop = Workshop::FindNearestValidWorkshop(*context->ref);
		if (workshop && workshop->extraList && HasExtra(*workshop->extraList, EXTRA_DATA_TYPE::kWorkshop))
		{
			context->workshop = workshop;
		}
	}

	TESObjectREFR* TryFindNearestValidWorkshop(TESObjectREFR* ref)
	{
		if (!ref)
		{
			return nullptr;
		}

		FindNearestWorkshopCallContext context{ ref };
		if (!ExecuteSehCallSafe(&InvokeFindNearestValidWorkshopCall, &context))
		{
			REX::WARN("source=native component=runtime event=nearest_workshop_lookup_failed");
			return nullptr;
		}

		return context.workshop;
	}
}
