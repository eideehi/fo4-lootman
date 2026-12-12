#pragma once

#include "papyrus_lootman_internal.h"

namespace papyrus_lootman
{
	// Match ExtraDataList's read lock, but release it even if a damaged flag table or
	// node faults under /EHsc. Keep the callback to plain BaseExtraList reads. The
	// caller's SEH boundary decides how to handle failure, separately from absence.
	template <class Read>
	auto ReadExtraData(const RE::ExtraDataList& list, const Read& read)
	{
		using Result = decltype(read(list.extraData));
		static_assert(std::is_trivially_copyable_v<Result>);
#if defined(_MSC_VER)
		Result result{};
		list.extraRWLock.lock_read();
		__try
		{
			result = read(list.extraData);
		}
		__finally
		{
			list.extraRWLock.unlock_read();
		}
		return result;
#else
		const RE::BSAutoReadLock guard{ list.extraRWLock };
		return read(list.extraData);
#endif
	}

	template <class T>
	T* GetExtra(const RE::ExtraDataList& list)
	{
		return ReadExtraData(list, [](const RE::BaseExtraList& data) {
			return static_cast<T*>(data.GetByType(T::TYPE));
		});
	}

	inline bool HasExtra(const RE::ExtraDataList& list, RE::EXTRA_DATA_TYPE type)
	{
		return ReadExtraData(list, [type](const RE::BaseExtraList& data) {
			return data.HasType(type);
		});
	}
}
