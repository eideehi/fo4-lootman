#include "constructible_object.h"
#include "form_cache.h"
#include "injection_data.h"
#include "log_settings.h"
#include "message_queue.h"
#include "papyrus_lootman.h"
#include "papyrus_lootman_internal.h"
#include "properties.h"
#include "terminal_labels.h"
#include "vendor_chest.h"

void OnMessage(F4SE::MessagingInterface::Message* a_msg)
{
	if (a_msg->type == F4SE::MessagingInterface::kGameLoaded)
	{
		// These systems depend on resolved game/plugin forms, so initialize them only after load.
		form_cache::Initialize();
		properties::Initialize();
		// Resolves the config holotape pages, captures their shipped item text and
		// registers the menu sink that refreshes the value shown in each label.
		terminal_labels::Initialize();
		injection_data::LoadInjectionData();
		vendor_chest::Initialize();
		constructible_object::Initialize();
	}
	else if (a_msg->type == F4SE::MessagingInterface::kPreLoadGame ||
		a_msg->type == F4SE::MessagingInterface::kNewGame)
	{
		// Clear transient handles from the previous runtime before another save is loaded.
		papyrus_lootman::OnPreLoadGame();
		// Drops the config holotape label state that belongs to the outgoing session:
		// queued refreshes, the cached page pointers and the property-cache readiness
		// flag. The captured original item text is per-process and is kept.
		terminal_labels::OnPreLoadGame();
		properties::ResetForLoad(terminal_labels::CurrentLoadEpoch());
		// Drop any queued HUD messages so a backlog from the previous session
		// cannot surface in the newly loaded game.
		message_queue::Reset();
	}
	if (a_msg->type == F4SE::MessagingInterface::kPostLoadGame ||
		a_msg->type == F4SE::MessagingInterface::kNewGame)
	{
		// Re-resolves the config holotape pages that OnPreLoadGame() cleared. Needed
		// because kGameLoaded fires once per process, not once per save load, so
		// nothing else would resolve those pages again.
		terminal_labels::OnPostLoadGame();
	}
}

bool RegisterPapyrus(RE::BSScript::IVirtualMachine* a_vm)
{
	return papyrus_lootman::Register(a_vm);
}

F4SE_PLUGIN_LOAD(const F4SE::LoadInterface* a_f4se)
{
	F4SE::InitInfo initInfo;
	initInfo.trampoline = true;
	initInfo.trampolineSize = 1024;
	F4SE::Init(a_f4se, initInfo);
	papyrus_lootman::SetRuntimeVersion(a_f4se->RuntimeVersion());

	log_settings::Initialize();
	REX::INFO("source=native component=plugin event=loading_started");

	if (!injection_data::Initialize())
	{
		REX::ERROR("source=native component=plugin event=load_failed reason=injection_data_initialization_failed");
		return false;
	}

	auto messaging = F4SE::GetMessagingInterface();
	auto papyrus = F4SE::GetPapyrusInterface();
	if (!papyrus)
	{
		REX::ERROR("source=native component=plugin event=load_failed reason=papyrus_interface_missing");
		return false;
	}
	if (!messaging || !messaging->RegisterListener(OnMessage))
	{
		REX::ERROR("source=native component=plugin event=load_failed reason=messaging_listener_registration_failed");
		return false;
	}

	if (!papyrus->Register(RegisterPapyrus))
	{
		REX::ERROR("source=native component=plugin event=load_failed reason=papyrus_registration_failed");
		return false;
	}

	// Both the permanent HUD task and the hooks retain callbacks into this DLL.
	message_queue::Initialize();

	// Install hooks last so a failed load never leaves engine call sites patched into a DLL that F4SE may unload.
	papyrus_lootman::InstallInventoryRebuildHooks();

	REX::INFO("source=native component=plugin event=loaded");
	return true;
}
