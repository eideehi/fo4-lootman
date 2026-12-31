Scriptname LTMN2:System extends Quest

; Quest singleton form fixed by LootMan.esp.
LTMN2:System Function GetInstance() global
    Return Game.GetFormFromFile(0x000F99, "LootMan.esp") As LTMN2:System
EndFunction

; Format MOD_VERSION-style integers as major.minor.patch.
string Function GetVersionString(int version) global
    Return (version / 10000) + "." + (version / 100 % 100) + "." + (version % 100)
EndFunction

; Version encoding: Major{1}.Minor{2}.Patch{2}; 10234 is 1.2.34.
int MOD_VERSION = 30500 const

; Timer IDs consumed by OnTimer.
int TIMER_INSTALL = 1 const
int TIMER_INITIALIZE = 2 const
int TIMER_UPDATE = 3 const
int TIMER_LOOTING = 4 const
int TIMER_NATIVE_PROBE = 5 const
int TIMER_HOLOTAPE_ACTION = 6 const

string PIPBOY_HOLOTAPE_MENU = "PipboyHolotapeMenu" const
string TERMINAL_HOLOTAPE_MENU = "TerminalHolotapeMenu" const

; Result codes sent to the holotape movie. Zero indicates an unavailable action.
int HOLOTAPE_UTILITY_COMPLETE = 1 const
int HOLOTAPE_UTILITY_NO_WORKSHOP = 2 const

; Number of registered system messages.
int MESSAGE_COUNT = 11 const

; Enabled native looting form-type bits. Keep synchronized with papyrus_lootman.cpp.
int ENABLE_FORM_TYPE_ACTI = 1 const
int ENABLE_FORM_TYPE_ALCH = 2 const
int ENABLE_FORM_TYPE_AMMO = 4 const
int ENABLE_FORM_TYPE_ARMO = 8 const
int ENABLE_FORM_TYPE_BOOK = 16 const
int ENABLE_FORM_TYPE_CONT = 32 const
int ENABLE_FORM_TYPE_FLOR = 64 const
int ENABLE_FORM_TYPE_INGR = 128 const
int ENABLE_FORM_TYPE_KEYM = 256 const
int ENABLE_FORM_TYPE_MISC = 512 const
int ENABLE_FORM_TYPE_NPC_ = 1024 const
int ENABLE_FORM_TYPE_WEAP = 2048 const

int LOG_LEVEL_DEBUG = 1 const
int LOG_LEVEL_INFO = 2 const

Group MessageId
    ; System message IDs.
    int property MESSAGE_INSTALLED = 1 autoreadonly hidden
    int property MESSAGE_UNINSTALLED = 2 autoreadonly hidden
    int property MESSAGE_ENABLED = 3 autoreadonly hidden
    int property MESSAGE_DISABLED = 4 autoreadonly hidden
    int property MESSAGE_HAS_OVERWEIGHT = 5 autoreadonly hidden
    int property MESSAGE_REMIND_NOT_LOOTING_IN_SETTLEMENT = 6 autoreadonly hidden
    int property MESSAGE_WORKSHOP_NOT_FOUND = 7 autoreadonly hidden
    int property MESSAGE_LINKED_TO_WORKSHOP = 8 autoreadonly hidden
    int property MESSAGE_UNLINKED_TO_WORKSHOP = 9 autoreadonly hidden
    int property MESSAGE_NOT_HAVE_BOBBY_PIN = 10 autoreadonly hidden
    int property MESSAGE_UTILITY_PROCESS_COMPLETE = 11 autoreadonly hidden
EndGroup

Group WorkerManager
    ; Legacy workers are stopped during load, initialize, and uninstall.
    Quest property WorkerManagerACTI auto const mandatory
    Quest property WorkerManagerALCH auto const mandatory
    Quest property WorkerManagerAMMO auto const mandatory
    Quest property WorkerManagerARMO auto const mandatory
    Quest property WorkerManagerBOOK auto const mandatory
    Quest property WorkerManagerCONT auto const mandatory
    Quest property WorkerManagerFLOR auto const mandatory
    Quest property WorkerManagerINGR auto const mandatory
    Quest property WorkerManagerKEYM auto const mandatory
    Quest property WorkerManagerMISC auto const mandatory
    Quest property WorkerManagerNPC_ auto const mandatory
    Quest property WorkerManagerWEAP auto const mandatory
EndGroup

Group Status
    ; Save-version marker for migrations.
    int property CurrentModVersion = 0 auto hidden
EndGroup

Actor player
LTMN2:Properties properties
int[] messageDisplayCount
float[] lastMessageDisplayTime
Location autoLinkedWorkshopLocation

string[] holotapeSettingNames
int[] holotapeBindings
bool holotapeHasBindings
bool[] holotapeModifierHeld
int holotapeSoloKey
int holotapeInputGeneration
string holotapeMenu
int holotapeSession
bool holotapeBusy
int holotapeLastRequest
Var holotapeLastActual
bool holotapeLastAccepted
string holotapeActionPending

Function LogSystemEvent(string eventName, string fields = "", int logLevel = 2)
    LTMN2:LootMan.LogEvent("system", eventName, fields, logLevel)
EndFunction

string Function FormField(string name, Form target)
    Return name + "=" + LTMN2:LootMan.GetHexID(target)
EndFunction

; Keep registration diagnostics as stable key=value fields for log search.
Function LogWorkshopRegistrationEvent(string role, WorkshopScript workshop, Location workshopLocation, string outcome, string reason, string workshopAction = "none", string locationAction = "none", int workshopIndexBefore = -1, int locationIndexBefore = -1, int workshopIndexAfter = -1, int locationIndexAfter = -1)
    LogSystemEvent("workshop_registration", "workflow=workshop_supply_link operation=ensure_workshop_registered role=" + role + " outcome=" + outcome + " reason=" + reason + " workshop_action=" + workshopAction + " location_action=" + locationAction + " " + FormField("workshop", workshop) + " " + FormField("location", workshopLocation) + " workshop_index_before=" + workshopIndexBefore + " location_index_before=" + locationIndexBefore + " workshop_index_after=" + workshopIndexAfter + " location_index_after=" + locationIndexAfter, LOG_LEVEL_DEBUG)
EndFunction

; First quest init sets the save marker and schedules install.
Event OnInit()
    ; Resolve properties and arm the native-plugin probe before the first LootMan
    ; native call. When lootman.dll never loaded, LogSystemEvent below aborts this
    ; frame, and the probe timer is the only thing left to report why.
    properties = LTMN2:Properties.GetInstance()
    CancelTimer(TIMER_NATIVE_PROBE)
    StartTimer(5, TIMER_NATIVE_PROBE)

    ; This ordering is load-bearing, not cosmetic. OnPlayerLoadGame is the only
    ; place that re-probes, and the one-shot probe timer armed above expires with
    ; this session. If the subscription were created after LogSystemEvent, a
    ; first run without lootman.dll would abort the frame here and leave the save
    ; with no load hook at all - so a later repair of the DLL could never clear
    ; IsNativePluginMissing and the MCM warning would stick on a healthy install.
    player = Game.GetPlayer()
    RegisterForRemoteEvent(player, "OnPlayerLoadGame")

    ; Reconcile the packed subtype masks against their backing bools once per load.
    ; OnInit and OnPlayerLoadGame are mutually exclusive - a new game runs one, a
    ; loaded save the other - so between them this happens exactly once, and never
    ; twice. It has to sit above LogSystemEvent for the same reason the probe does:
    ; it calls no LTMN2:LootMan native, so it survives a missing lootman.dll and
    ; still runs on the install where the masks drift in the first place - the one
    ; where that log call aborts the frame. (It does call Math.LogicalOr, which is
    ; an F4SE native, but F4SE is a hard prerequisite and is loaded in exactly that
    ; failure mode; only lootman.dll is absent.)
    ;
    ; Unguarded here, unlike the OnPlayerLoadGame copy. This is the fresh-quest
    ; path: CurrentModVersion is still 0, every packed property still holds its
    ; compile-time default, and Patch never runs from here - so no migration can be
    ; pending and the reconcile has nothing of the player's to overwrite.
    properties.RecomputePackedMasks()
    SetupHolotape()

    LogSystemEvent("first_run", "version=" + GetVersionString(MOD_VERSION))

    messageDisplayCount = new int[MESSAGE_COUNT]
    lastMessageDisplayTime = new float[MESSAGE_COUNT]

    CurrentModVersion = MOD_VERSION

    StartTimer(5, TIMER_INSTALL)
EndEvent

; Reload transient state after a save load.
Event Actor.OnPlayerLoadGame(Actor akSender)
    ; Re-probe on every load before anything else runs: a value saved as "present"
    ; is not a per-session reset, and this frame can still be aborted by an unbound
    ; native at the log call below.
    CancelTimer(TIMER_NATIVE_PROBE)
    StartTimer(5, TIMER_NATIVE_PROBE)

    ; Reconcile the packed subtype masks against their backing bools, the same way
    ; and for the same reason as OnInit. This is the repair path for saves that are
    ; already carrying a mask which disagrees with its MCM switch, so it must run
    ; before LogSystemEvent below can abort the frame on a missing lootman.dll.
    ;
    ; Skipped while a migration is pending, and that condition is load-bearing.
    ; This reconcile derives masks from bools; Patch.v2_0_1 derives bools from
    ; masks, the opposite direction. Running it first on a pre-2.0.1 save would
    ; hand v2_0_1 a mask this very frame had just rebuilt from the compile-time
    ; bool defaults, and the player's stored subtype choices would be read back as
    ; those defaults. A migrating save is still reconciled - Patch() ends with its
    ; own RecomputePackedMasks, once the chain has read the masks it needs.
    If (CurrentModVersion == MOD_VERSION)
        properties.RecomputePackedMasks()
    EndIf

    ; Force runtime setup to run again after load.
    properties.IsInitialized = false
    properties.IsNotInitialized = true
    SetupHolotape()

    LogSystemEvent("load", "version=" + GetVersionString(MOD_VERSION) + " current_version=" + GetVersionString(CurrentModVersion))

    CancelTimer(TIMER_INSTALL)
    CancelTimer(TIMER_INITIALIZE)
    CancelTimer(TIMER_UPDATE)
    CancelTimer(TIMER_LOOTING)

    messageDisplayCount = new int[MESSAGE_COUNT]
    lastMessageDisplayTime = new float[MESSAGE_COUNT]

    ; Run migrations when the saved script version differs from the ESP version.
    If (CurrentModVersion != MOD_VERSION)
        Patch()
    EndIf

    If (properties.IsNotInstalled)
        StartTimer(5, TIMER_INSTALL)
    Else
        StartTimer(3, TIMER_INITIALIZE)
    EndIf
EndEvent

; Workshop proximity still applies in cells with no Location.
bool Function IsSettlementLocation(Location currentLocation, WorkshopScript currentWorkshop)
    If (currentWorkshop)
        Return true
    EndIf
    If (!currentLocation)
        Return false
    EndIf
    Return currentLocation.HasKeyword(Game.GetCommonProperties().LocTypeSettlement) || currentLocation.HasKeyword(Game.GetCommonProperties().LocTypeWorkshopSettlement)
EndFunction

; Refresh settlement state and optional workshop links after player travel.
Event Actor.OnLocationChange(Actor akSender, Location akOldLoc, Location akNewLoc)
    If (properties.IsUninstalled)
        Return
    EndIf
    string prefix = "source=papyrus component=system event=location_change"

    WorkshopScript currentWorkshop = LTMN2:Utils.GetCurrentWorkshop(player)
    Location currentWorkshopLocation = none
    If (currentWorkshop)
        currentWorkshopLocation = currentWorkshop.myLocation
    EndIf

    If (!properties.EnableLootingInSettlement)
        bool nowInSettlement = IsSettlementLocation(akNewLoc, currentWorkshop)

        If (nowInSettlement && !properties.IsInSettlement)
            properties.IsInSettlement = true
            ShowMessage(MESSAGE_REMIND_NOT_LOOTING_IN_SETTLEMENT)
            LogSystemEvent("settlement_state_changed", FormField("old_location", akOldLoc) + " " + FormField("new_location", akNewLoc) + " in_settlement=true workshop_nearby=" + (currentWorkshop != None))
        ElseIf (!nowInSettlement && properties.IsInSettlement)
            properties.IsInSettlement = false
            LogSystemEvent("settlement_state_changed", FormField("old_location", akOldLoc) + " " + FormField("new_location", akNewLoc) + " in_settlement=false workshop_nearby=" + (currentWorkshop != None))
        EndIf
    EndIf

    If (properties.AutomaticallyLinkAndUnlinkToWorkshop)
        If (autoLinkedWorkshopLocation != None && autoLinkedWorkshopLocation != currentWorkshopLocation)
            If (UnlinkWorkshopLocation(autoLinkedWorkshopLocation, prefix))
                ShowWorkshopMessageImmediate(MESSAGE_UNLINKED_TO_WORKSHOP, autoLinkedWorkshopLocation)
                LogSystemEvent("workshop_unlinked", FormField("location", autoLinkedWorkshopLocation) + " reason=location_change")
            EndIf
            autoLinkedWorkshopLocation = none
        EndIf

        If (autoLinkedWorkshopLocation == None && akOldLoc != None)
            WorkshopScript oldWorkshop = properties.WorkshopParent.GetWorkshopFromLocation(akOldLoc)
            If (oldWorkshop && oldWorkshop.myLocation && oldWorkshop.myLocation != currentWorkshopLocation)
                If (UnlinkWorkshopLocation(oldWorkshop.myLocation, prefix))
                    ShowWorkshopMessageImmediate(MESSAGE_UNLINKED_TO_WORKSHOP, oldWorkshop.myLocation)
                    LogSystemEvent("workshop_unlinked", FormField("location", oldWorkshop.myLocation) + " reason=old_location")
                EndIf
            EndIf
        EndIf

        If (currentWorkshop && currentWorkshop.OwnedByPlayer)
            If (LinkWorkshop(currentWorkshop, prefix))
                ShowWorkshopMessageImmediate(MESSAGE_LINKED_TO_WORKSHOP, currentWorkshop.myLocation)
                LogSystemEvent("workshop_linked", FormField("workshop", currentWorkshop) + " " + FormField("location", currentWorkshop.myLocation) + " reason=location_change")
            EndIf
            currentWorkshopLocation = currentWorkshop.myLocation
            autoLinkedWorkshopLocation = currentWorkshopLocation
        EndIf
    EndIf

    ; Outside the automatic-link block on purpose: a link the player made by hand
    ; has to be restored with automatic linking turned off as well.
    RememberLinkedWorkshop(currentWorkshop, prefix)
EndEvent

; The native plugin's remembered supply links are per-session and cleared on every
; load, while the caravan link they mirror is saved with the game. Without telling
; the plugin again, workshop material augmentation stays off until the player
; re-links. Only re-tells an existing link: never creates one and never shows or
; logs anything.
Function RememberLinkedWorkshop(WorkshopScript workshop, string prefix)
    If (!workshop)
        Return
    EndIf

    Location workshopLocation = workshop.myLocation
    If (!workshopLocation)
        workshopLocation = workshop.GetCurrentLocation()
    EndIf

    If (IsWorkshopLinkedToLootMan(workshopLocation, prefix))
        LTMN2:LootMan.RememberWorkshopSupplyLink(workshopLocation, properties.LootManWorkshopRef, prefix)
    EndIf
EndFunction

bool Function LinkWorkshop(WorkshopScript workshop, string prefix)
    If (!workshop)
        Return false
    EndIf

    bool lootManRegistered = EnsureWorkshopRegistered(properties.LootManWorkshopRef, prefix, "LootMan")
    bool targetRegistered = EnsureWorkshopRegistered(workshop, prefix, "Target")
    If (!lootManRegistered || !targetRegistered)
        LogSystemEvent("workshop_supply_link_registration_incomplete", "workflow=workshop_supply_link operation=link_workshop outcome=degraded reason=registration_incomplete lootman_registered=" + lootManRegistered + " target_registered=" + targetRegistered + " " + FormField("lootman_workshop", properties.LootManWorkshopRef) + " " + FormField("target_workshop", workshop), LOG_LEVEL_INFO)
    EndIf

    Location workshopLocation = workshop.myLocation
    If (!workshopLocation)
        workshopLocation = workshop.GetCurrentLocation()
        workshop.myLocation = workshopLocation
    EndIf

    bool linked = LinkWorkshopLocation(workshopLocation, prefix)
    LTMN2:LootMan.RememberWorkshopSupplyLink(workshopLocation, properties.LootManWorkshopRef, prefix)
    Return linked
EndFunction

bool Function EnsureWorkshopRegistered(WorkshopScript workshop, string prefix, string label)
    If (!workshop)
        LogWorkshopRegistrationEvent(label, None, None, "failed", "missing_workshop")
        Return false
    EndIf

    If (!workshop.myLocation)
        workshop.myLocation = workshop.GetCurrentLocation()
    EndIf
    Location workshopLocation = workshop.myLocation
    If (!workshopLocation)
        LogWorkshopRegistrationEvent(label, workshop, None, "failed", "missing_location")
        Return false
    EndIf

    int workshopIndex = properties.WorkshopParent.Workshops.Find(workshop)
    int locationIndex = properties.WorkshopParent.WorkshopLocations.Find(workshopLocation)
    int workshopIndexBefore = workshopIndex
    int locationIndexBefore = locationIndex

    If (workshopIndex >= 0 && locationIndex >= 0)
        LogWorkshopRegistrationEvent(label, workshop, workshopLocation, "ready", "already_registered", "existing", "existing", workshopIndexBefore, locationIndexBefore, workshopIndex, locationIndex)
        Return true
    EndIf

    string workshopAction = "existing"
    string locationAction = "existing"

    If (workshopIndex < 0)
        properties.WorkshopParent.Workshops.Add(workshop)
        workshopIndex = properties.WorkshopParent.Workshops.Length - 1
        workshop.InitWorkshopID(workshopIndex)
        workshopAction = "added"
    EndIf

    If (locationIndex < 0 && workshopIndex >= 0)
        While (properties.WorkshopParent.WorkshopLocations.Length < workshopIndex)
            properties.WorkshopParent.WorkshopLocations.Add(None)
        EndWhile

        If (properties.WorkshopParent.WorkshopLocations.Length == workshopIndex)
            properties.WorkshopParent.WorkshopLocations.Add(workshopLocation)
            locationAction = "added"
        Else
            properties.WorkshopParent.WorkshopLocations[workshopIndex] = workshopLocation
            locationAction = "updated"
        EndIf

        locationIndex = properties.WorkshopParent.WorkshopLocations.Find(workshopLocation)
    EndIf

    If (workshopIndex < 0 || locationIndex < 0)
        LogWorkshopRegistrationEvent(label, workshop, workshopLocation, "failed", "index_missing_after_registration", workshopAction, locationAction, workshopIndexBefore, locationIndexBefore, workshopIndex, locationIndex)
        Return false
    EndIf

    LogWorkshopRegistrationEvent(label, workshop, workshopLocation, "ready", "registered", workshopAction, locationAction, workshopIndexBefore, locationIndexBefore, workshopIndex, locationIndex)
    Return true
EndFunction

Location Function GetLootManWorkshopLocation(string prefix)
    WorkshopScript lootManWorkshop = properties.LootManWorkshopRef
    If (!lootManWorkshop)
        Return none
    EndIf

    If (!lootManWorkshop.myLocation)
        lootManWorkshop.myLocation = lootManWorkshop.GetCurrentLocation()
    EndIf

    Location workshopLocation = lootManWorkshop.myLocation

    If (workshopLocation)
        Return workshopLocation
    EndIf

    Return properties.LootManLocation
EndFunction

bool Function IsWorkshopLinkedToLootMan(Location workshopLocation, string prefix)
    If (!workshopLocation)
        Return false
    EndIf

    Location lootManWorkshopLocation = GetLootManWorkshopLocation(prefix)
    If (lootManWorkshopLocation && workshopLocation.IsLinkedLocation(lootManWorkshopLocation, properties.WorkshopCaravan))
        Return true
    EndIf

    Return false
EndFunction

bool Function LinkWorkshopLocation(Location workshopLocation, string prefix)
    If (!workshopLocation)
        Return false
    EndIf

    Location lootManWorkshopLocation = GetLootManWorkshopLocation(prefix)
    If (!lootManWorkshopLocation)
        Return false
    EndIf

    bool linkedToRegisteredLocation = workshopLocation.IsLinkedLocation(lootManWorkshopLocation, properties.WorkshopCaravan)
    bool linkedToConfiguredLocation = properties.LootManLocation != None && workshopLocation.IsLinkedLocation(properties.LootManLocation, properties.WorkshopCaravan)

    If (!linkedToRegisteredLocation && !properties.IsUninstalled)
        workshopLocation.AddLinkedLocation(lootManWorkshopLocation, properties.WorkshopCaravan)
        If (linkedToConfiguredLocation && properties.LootManLocation != lootManWorkshopLocation)
            workshopLocation.RemoveLinkedLocation(properties.LootManLocation, properties.WorkshopCaravan)
        EndIf
        Return true
    EndIf

    Return false
EndFunction

bool Function UnlinkWorkshopLocation(Location workshopLocation, string prefix)
    If (!workshopLocation)
        Return false
    EndIf

    bool removed = false
    Location lootManWorkshopLocation = GetLootManWorkshopLocation(prefix)
    If (lootManWorkshopLocation && workshopLocation.IsLinkedLocation(lootManWorkshopLocation, properties.WorkshopCaravan))
        workshopLocation.RemoveLinkedLocation(lootManWorkshopLocation, properties.WorkshopCaravan)
        removed = true
    EndIf

    If (properties.LootManLocation != None && properties.LootManLocation != lootManWorkshopLocation && workshopLocation.IsLinkedLocation(properties.LootManLocation, properties.WorkshopCaravan))
        workshopLocation.RemoveLinkedLocation(properties.LootManLocation, properties.WorkshopCaravan)
        removed = true
    EndIf

    If (removed)
        LTMN2:LootMan.ForgetWorkshopSupplyLink(workshopLocation, prefix)
        Return true
    EndIf

    Return false
EndFunction

Function SetAutoLinkedWorkshopLocation(Location workshopLocation)
    autoLinkedWorkshopLocation = workshopLocation
EndFunction

Location Function GetAutoLinkedWorkshopLocation()
    Return autoLinkedWorkshopLocation
EndFunction

bool Function UnlinkAutoLinkedWorkshopLocation(string prefix)
    If (autoLinkedWorkshopLocation && UnlinkWorkshopLocation(autoLinkedWorkshopLocation, prefix))
        autoLinkedWorkshopLocation = none
        Return true
    EndIf

    autoLinkedWorkshopLocation = none
    Return false
EndFunction

Event ObjectReference.OnItemAdded(ObjectReference akSender, Form akBaseItem, int aiItemCount, ObjectReference akItemReference, ObjectReference akSourceContainer)
    ; Unregistering does not protect a delivery already queued when the stash was returned.
    If (properties.IsUninstalled || aiItemCount <= 0)
        Return
    EndIf

    ; Looted shipments must stay shipments until the player chooses to turn them
    ; into components. Moving one into the LootMan workshop container by the
    ; regular route can turn it into components on its own, so this handler
    ; deletes the shipment from LootMan's NPC and adds a fresh one to the
    ; workshop container with AddItem instead. DeliverLootManInventory leaves
    ; shipments to this handler.
    If (properties.ShipmentItemList.HasForm(akBaseItem))
        int available = akSender.GetItemCount(akBaseItem)
        If (available <= 0 || properties.IsUninstalled)
            Return
        EndIf
        If (aiItemCount > available)
            aiItemCount = available
        EndIf
        akSender.RemoveItem(akBaseItem, aiItemCount, true)
        properties.LootManWorkshopRef.AddItem(akBaseItem, aiItemCount, true)
        LogSystemEvent("shipment_delivered", FormField("item", akBaseItem) + " count=" + aiItemCount)
    EndIf
EndEvent

; Diagnose a missing lootman.dll without calling a single LootMan native. F4SE is
; loaded in this failure mode - only lootman.dll is not - so F4SE.GetPluginVersion
; is bound and safe. Its return value is a packed REL::Version, never 30300, so
; only the sign is meaningful. Assume missing first: only a successful probe may
; clear the flag, which keeps the answer honest whichever way the VM behaves.
Function ProbeNativePlugin()
    If (!properties)
        ; An earlier frame aborted by an unbound native can leave this unresolved.
        properties = LTMN2:Properties.GetInstance()
    EndIf
    If (!properties)
        Return
    EndIf
    If (properties.IsUninstalled)
        ; A probe event can already be queued when Uninstall clears the flag. Let
        ; it expire silently instead of writing "missing" back over that clear.
        Return
    EndIf
    ; Both flags move together: MCM cannot negate a group, so the pages read the
    ; positive one to decide whether a setting may be shown at all. Write the
    ; pessimistic pair before the probe and the optimistic pair only after it
    ; returns, so no reader can ever see "not missing and not present".
    properties.IsNativePluginMissing = true
    properties.IsNativePluginPresent = false
    If (F4SE.GetPluginVersion("lootman") >= 0)
        properties.IsNativePluginMissing = false
        properties.IsNativePluginPresent = true
    EndIf
EndFunction

; Say it outside MCM as well. The MCM warning only reaches a player who opens MCM
; and reads the page it is on; this one interrupts, which is what the three Nexus
; reports behind this feature needed. Everything here survives a missing
; lootman.dll: Game.GetFormFromFile and Message.Show are vanilla natives, and the
; wording is plugin data, so the en and ja plugins each carry their own. The probe
; timer is one-shot per session, so this shows once per load, not once per pass.
Function WarnNativePluginMissing()
    If (!properties || !properties.IsNativePluginMissing)
        Return
    EndIf

    ; LTMN_MSG_NativePluginMissing. A cast that fails leaves none behind rather
    ; than throwing, so an older plugin without the record simply stays quiet.
    Message warning = Game.GetFormFromFile(0x000FBD, "LootMan.esp") As Message
    If (warning)
        warning.Show()
    EndIf
EndFunction

Event OnTimer(int aiTimerId)
    If (aiTimerId == TIMER_NATIVE_PROBE)
        ProbeNativePlugin()
        WarnNativePluginMissing()
    ElseIf (properties.IsUninstalled)
        Return
    ElseIf (aiTimerId == TIMER_LOOTING)
        Looting()
        ResetLootingTimer()
    ElseIf (aiTimerId == TIMER_HOLOTAPE_ACTION)
        RunHolotapeAction()
    ElseIf (aiTimerId == TIMER_UPDATE)
        Update()
        If (!properties.IsUninstalled)
            StartTimer(1, TIMER_UPDATE)
        EndIf
    ElseIf (aiTimerId == TIMER_INITIALIZE)
        Initialize()
    ElseIf (aiTimerId == TIMER_INSTALL)
        If (CanInstall())
            Install()
        ElseIf (properties.IsNotInstalled && !properties.IsUninstalled)
            StartTimer(10, TIMER_INSTALL)
        EndIf
    EndIf
EndEvent

; Install waits for either the Pip-Boy or Institute Radio state.
bool Function CanInstall()
    bool hasPipboy = player.GetItemCount(properties.Pipboy) > 0
    bool radioRunning = properties.RadioInstitute.IsRunning()

    If (hasPipboy || radioRunning)
        LogSystemEvent("install_check_passed", "has_pipboy=" + hasPipboy + " radio_running=" + radioRunning, LOG_LEVEL_DEBUG)
        Return true
    Else
        LogSystemEvent("install_check_pending", "has_pipboy=false radio_running=false", LOG_LEVEL_DEBUG)
        Return false
    EndIf
EndFunction

; Grant the MCM-fallback config holotape once. Count-checked so it is safe to call
; on every install and from the save-migration patch. Returns true when a tape was
; added. Resolves by FormID so no filled quest property is required.
bool Function GrantConfigHolotape(Actor target) global
    Form configTape = Game.GetFormFromFile(0x000FB6, "LootMan.esp")
    If (configTape && target.GetItemCount(configTape) == 0)
        target.AddItem(configTape, 1, true)
        Return true
    EndIf
    Return false
EndFunction

; The movie runs in either of the game's two holotape menus. The root session
; token ensures that late F4SE callbacks from a closed movie cannot change settings.
Function SetupHolotape()
    holotapeSession += 1
    holotapeMenu = ""
    holotapeBusy = false
    holotapeActionPending = ""
    CancelTimer(TIMER_HOLOTAPE_ACTION)
    ResetHolotapeKeys()
    If (!holotapeBindings)
        holotapeBindings = new int[5]
    EndIf
    UpdateHolotapeHasBindings()
    holotapeSettingNames = LTMN2:Config.HolotapeSettingNames()
    If (properties.IsUninstalled)
        Return
    EndIf

    ; Repeating F4SE registrations is idempotent and repairs a missing co-save.
    ; The key registration lanes run in the background, outside the open/close path.
    RegisterForExternalEvent("LTMN_ConfigReady", "HolotapeReady")
    RegisterForExternalEvent("LTMN_ConfigChange", "HolotapeChange")
    RegisterForExternalEvent("LTMN_ConfigAction", "HolotapeAction")
    RegisterForExternalEvent("LTMN_ConfigRules", "HolotapeRules")
    RegisterForExternalEvent("LTMN_ConfigHistory", "HolotapeHistory")
    RegisterForExternalEvent("LTMN_ConfigJapanese", "HolotapeJapanese")
    RegisterForMenuOpenCloseEvent(PIPBOY_HOLOTAPE_MENU)
    RegisterForMenuOpenCloseEvent(TERMINAL_HOLOTAPE_MENU)
    StartHolotapeKeyRegistration(true)
EndFunction

Function RetireHolotape()
    holotapeMenu = ""
    holotapeActionPending = ""
    CancelTimer(TIMER_HOLOTAPE_ACTION)
    ResetHolotapeKeys()
    UnregisterForExternalEvent("LTMN_ConfigReady")
    UnregisterForExternalEvent("LTMN_ConfigChange")
    UnregisterForExternalEvent("LTMN_ConfigAction")
    UnregisterForExternalEvent("LTMN_ConfigRules")
    UnregisterForExternalEvent("LTMN_ConfigHistory")
    UnregisterForExternalEvent("LTMN_ConfigJapanese")
    UnregisterForMenuOpenCloseEvent(PIPBOY_HOLOTAPE_MENU)
    UnregisterForMenuOpenCloseEvent(TERMINAL_HOLOTAPE_MENU)
    StartHolotapeKeyRegistration(false)
EndFunction

; Authorize one exact change in the current movie. A page request is read-only.
Function HolotapeRules(int token, int request, string path, int mode, string query, int page, int entryIndex)
    string menuName = holotapeMenu
    If (menuName == "" || token != holotapeSession || request <= 0 || !UI.IsMenuOpen(menuName) || HolotapeStatus() != 0)
        Return
    EndIf
    If (token != holotapeSession || (UI.Get(menuName, "root1.ltSession") as int) != token)
        Return
    EndIf
    int outcome = 0
    If (entryIndex >= 0)
        Var[] check = new Var[5]
        check[0] = token
        check[1] = request
        check[2] = path
        check[3] = mode
        check[4] = entryIndex
        If (!(UI.Invoke(menuName, "root1.ltAuthorizeRule", check) as bool) || token != holotapeSession || menuName != holotapeMenu)
            Return
        EndIf
        If (LTMN2:LootMan.SetItemRule(path, entryIndex, mode == 1))
            outcome = 1
        Else
            outcome = -1
        EndIf
    EndIf
    string[] items = LTMN2:LootMan.GetItemRulePage(path, mode == 1, query, page)
    Var[] args = new Var[3]
    args[0] = token
    args[1] = request
    args[2] = outcome
    int i = 0
    While (i < items.Length && i < 100)
        args.Add(items[i])
        i += 1
    EndWhile
    If (token == holotapeSession && menuName == holotapeMenu && UI.IsMenuOpen(menuName))
        UI.Invoke(menuName, "root1.ltRules", args)
    EndIf
EndFunction

; Read-only and on demand. Do not advance the settings write sequence.
Function HolotapeHistory(int token, int view, int skipped = 0)
    string menuName = holotapeMenu
    If (menuName == "" || token != holotapeSession || !UI.IsMenuOpen(menuName) || HolotapeStatus() != 0)
        Return
    EndIf
    string[] items
    If (skipped == 1)
        items = LTMN2:LootMan.GetRecentSkippedItems()
    Else
        items = LTMN2:LootMan.GetRecentLootItems()
    EndIf
    int count = items.Length
    If (count > 100)
        count = 100
    EndIf
    Var[] args = new Var[2]
    args[0] = token
    args[1] = view
    int i = 0
    While (i < count)
        args.Add(items[i])
        i += 1
    EndWhile
    If (token == holotapeSession && holotapeMenu == menuName && UI.IsMenuOpen(menuName))
        UI.Invoke(menuName, "root1.ltHistory", args)
    EndIf
EndFunction

; Request zero belongs to the history view. A conversion also belongs to a
; particular edit, which may be cancelled while the native job is running.
bool Function JapaneseSearchCurrent(string menuName, int token, int view, int request)
    If (token != holotapeSession || menuName != holotapeMenu || !UI.IsMenuOpen(menuName))
        Return false
    EndIf
    If ((UI.Get(menuName, "root1.ltJapaneseView") as int) != view)
        Return false
    EndIf
    If (request > 0 && (UI.Get(menuName, "root1.ltJapaneseRequest") as int) != request)
        Return false
    EndIf
    Return (UI.Get(menuName, "root1.ltSession") as int) == token && token == holotapeSession && menuName == holotapeMenu
EndFunction

; Keep native lookups independent of settings writes and their acknowledgments.
Function HolotapeJapanese(int token, int view, int request, string kana, int skipped = 0)
    string menuName = holotapeMenu
    If (menuName == "" || token <= 0 || view <= 0 || request < 0)
        Return
    EndIf
    If ((request == 0 && kana != "") || (request > 0 && kana == ""))
        Return
    EndIf
    If (!JapaneseSearchCurrent(menuName, token, view, request))
        Return
    EndIf

    float deadline = Utility.GetCurrentRealTime() + 3.0
    int polls = 0
    string[] results
    int job = 0
    If (HolotapeStatus() == 0)
        job = -1
    EndIf
    While (job != 0 && polls < 30 && Utility.GetCurrentRealTime() < deadline)
        ; A cancelled edit may still be finishing on the single IME thread.
        If (job < 0)
            job = LTMN2:LootMan.StartJapaneseSearch(kana, skipped == 1)
        EndIf
        If (job > 0)
            results = LTMN2:LootMan.PollJapaneseSearch(job)
            If (results && results.Length > 0)
                job = 0
            EndIf
        EndIf
        If (job != 0)
            polls += 1
            Utility.WaitMenuMode(0.1)
            If (!JapaneseSearchCurrent(menuName, token, view, request))
                Return
            EndIf
        EndIf
    EndWhile

    ; With no payload the movie keeps the original text and literal search.
    Var[] args = new Var[3]
    args[0] = token
    args[1] = view
    args[2] = request
    If (results && results.Length > 0 && results[0] != "")
        int i = 0
        While (i < results.Length)
            args.Add(results[i])
            i += 1
        EndWhile
    EndIf
    If (JapaneseSearchCurrent(menuName, token, view, request))
        UI.Invoke(menuName, "root1.ltJapanese", args)
    EndIf
EndFunction

string Function OpenHolotapeMenu()
    If (UI.IsMenuOpen(PIPBOY_HOLOTAPE_MENU))
        Return PIPBOY_HOLOTAPE_MENU
    ElseIf (UI.IsMenuOpen(TERMINAL_HOLOTAPE_MENU))
        Return TERMINAL_HOLOTAPE_MENU
    EndIf
    Return ""
EndFunction

Event OnMenuOpenCloseEvent(string menuName, bool opening)
    If (menuName != PIPBOY_HOLOTAPE_MENU && menuName != TERMINAL_HOLOTAPE_MENU)
        Return
    EndIf

    ResetHolotapeKeys()
    If (!opening && !UI.IsMenuOpen(menuName))
        If (holotapeMenu == menuName)
            holotapeMenu = ""
        EndIf
        ScheduleHolotapeAction()
    EndIf
EndEvent

int Function HolotapeStatus()
    If (properties.IsUninstalled)
        Return 3
    ElseIf (F4SE.GetPluginVersion("lootman") < 0)
        If (properties.IsInstalled)
            Return 4
        EndIf
        Return 5
    ElseIf (!properties.IsInstalled)
        Return 1
    ElseIf (!properties.IsInitialized)
        Return 2
    EndIf
    Return 0
EndFunction

Function HolotapeReady(string version)
    If (version != "v1" || holotapeBusy)
        Return
    EndIf
    ; Claim this session before the first UI call can suspend a Ready retry.
    holotapeBusy = true
    int sessionBefore = holotapeSession
    string menuName = OpenHolotapeMenu()
    If (menuName == "")
        holotapeBusy = false
        Return
    EndIf
    int movieSession = UI.Get(menuName, "root1.ltSession") as int
    If (holotapeSession != sessionBefore)
        Return
    EndIf
    If (movieSession == 0 && UI.IsMenuOpen(menuName))
        holotapeSession += 1
        If (holotapeSession <= 0)
            holotapeSession = 1
        EndIf
        holotapeMenu = menuName
        holotapeLastRequest = 0
        holotapeLastAccepted = true
        holotapeLastActual = 0
        ResetHolotapeKeys()
        sessionBefore = holotapeSession
        SendHolotapeSnapshot(menuName)
    EndIf
    If (holotapeSession == sessionBefore)
        holotapeBusy = false
    EndIf
EndFunction

Function SendHolotapeSnapshot(string menuName)
    LTMN2:MCM mcmQuest = LTMN2:MCM.GetInstance()
    Var[] args = new Var[74]
    args[0] = holotapeSession
    args[1] = Game.UsingGamepad()
    args[2] = HolotapeStatus()
    args[3] = mcmQuest.IsBusyUtility || holotapeActionPending != ""
    ; Gameplay timers can still be paused if the tape is replayed from the Pip-Boy.
    If (holotapeActionPending != "")
        args[2] = 6
    EndIf
    int index = 0
    While (index < holotapeSettingNames.Length)
        args[4 + index] = LTMN2:Config.ReadHolotapeSetting(properties, mcmQuest, holotapeSettingNames[index])
        index += 1
    EndWhile
    int slot = 0
    While (slot < holotapeBindings.Length)
        args[4 + index + slot] = holotapeBindings[slot]
        slot += 1
    EndWhile
    ; The installed NOTE follows the player's installer choice, independent of the game's language.
    Form configTape = Game.GetFormFromFile(0x000FB6, "LootMan.esp")
    args[73] = ""
    If (configTape)
        args[73] = configTape.GetName()
    EndIf
    If (holotapeMenu == menuName && UI.IsMenuOpen(menuName))
        UI.Invoke(menuName, "root1.ltUpdate", args)
    EndIf
EndFunction

Function HolotapeChange(int index, float value, int token, int request)
    If (index >= 0 && index < 69)
        ApplyHolotapeRequest(index, value, "", token, request)
    EndIf
EndFunction

Function HolotapeAction(string actionName, int token, int request)
    ApplyHolotapeRequest(-1, 0.0, actionName, token, request)
EndFunction

Function ApplyHolotapeRequest(int index, float value, string actionName, int token, int request)
    string menuName = holotapeMenu
    If (holotapeBusy || menuName == "" || token != holotapeSession || request < 1 || request < holotapeLastRequest || request > holotapeLastRequest + 1)
        Return
    EndIf

    holotapeBusy = true
    If (!UI.IsMenuOpen(menuName))
        holotapeBusy = false
        Return
    EndIf
    int movieSession = UI.Get(menuName, "root1.ltSession") as int
    If (holotapeSession != token)
        Return
    EndIf
    If (movieSession != token || holotapeMenu != menuName)
        holotapeBusy = false
        Return
    EndIf

    bool newRequest = request > holotapeLastRequest
    int utilityFrom
    int utilityTo
    int utilityType
    LTMN2:MCM mcmQuest
    If (newRequest)
        mcmQuest = LTMN2:MCM.GetInstance()
        int status = HolotapeStatus()
        bool accepted = false
        Var actual = 0
        bool allowEdits = status == 0 && holotapeActionPending == ""
        If (index < 0)
            accepted = holotapeActionPending == "" && CanRunHolotapeAction(actionName, status, mcmQuest)
            If (accepted && actionName == "MoveItems")
                utilityFrom = mcmQuest.MoveItemsFrom
                utilityTo = mcmQuest.MoveItemsTo
                utilityType = mcmQuest.MoveItemsType
                accepted = utilityFrom != utilityTo
            ElseIf (accepted && actionName == "ScrapItems")
                utilityFrom = mcmQuest.ScrapItemsFrom
                utilityType = mcmQuest.ScrapItemsType
            EndIf
        ElseIf (index < holotapeSettingNames.Length)
            If (allowEdits)
                accepted = LTMN2:Config.WriteHolotapeSetting(properties, mcmQuest, holotapeSettingNames[index], value)
            EndIf
            actual = LTMN2:Config.ReadHolotapeSetting(properties, mcmQuest, holotapeSettingNames[index])
        Else
            int slot = index - holotapeSettingNames.Length
            If (allowEdits)
                accepted = SetHolotapeBinding(slot, value)
            EndIf
            actual = holotapeBindings[slot]
        EndIf
        If (holotapeSession != token)
            Return
        EndIf
        holotapeLastRequest = request
        holotapeLastActual = actual
        holotapeLastAccepted = accepted
    EndIf

    Var[] ack = new Var[4]
    ack[0] = token
    ack[1] = request
    ack[2] = holotapeLastActual
    ack[3] = holotapeLastAccepted
    bool delivered = false
    If (holotapeMenu == menuName && UI.IsMenuOpen(menuName))
        delivered = UI.Invoke(menuName, "root1.ltAck", ack) as bool
    EndIf

    If (holotapeSession != token)
        Return
    EndIf
    If (newRequest && index < 0 && holotapeLastAccepted)
        If (!delivered)
            ; A retry after an interrupted acknowledgment must never run an action
            ; which the previous movie did not confirm.
            holotapeLastAccepted = false
        ElseIf (actionName == "MoveItems" || actionName == "ScrapItems")
            ; Finish the accepted operation even if the tape closes during the
            ; native call. Only its original movie may receive the result.
            int messageId = mcmQuest.RunHolotapeUtility(actionName == "ScrapItems", utilityFrom, utilityTo, utilityType)
            SendHolotapeUtilityResult(menuName, token, request, messageId)
        ElseIf (actionName == "Install" || actionName == "Uninstall")
            holotapeActionPending = actionName
            ScheduleHolotapeAction()
        EndIf
    EndIf
    If (holotapeSession == token)
        holotapeBusy = false
    EndIf
EndFunction

Function SendHolotapeUtilityResult(string menuName, int token, int request, int messageId)
    If (holotapeSession != token || holotapeMenu != menuName || !UI.IsMenuOpen(menuName))
        Return
    EndIf

    int outcome = 0
    If (messageId == MESSAGE_UTILITY_PROCESS_COMPLETE)
        outcome = HOLOTAPE_UTILITY_COMPLETE
    ElseIf (messageId == MESSAGE_WORKSHOP_NOT_FOUND)
        outcome = HOLOTAPE_UTILITY_NO_WORKSHOP
    EndIf

    Var[] args = new Var[3]
    args[0] = token
    args[1] = request
    args[2] = outcome
    UI.Invoke(menuName, "root1.ltUtilityResult", args)
EndFunction

bool Function CanRunHolotapeAction(string actionName, int status, LTMN2:MCM mcmQuest)
    If (actionName == "MoveItems" || actionName == "ScrapItems")
        Return status == 0 && !mcmQuest.IsBusyUtility
    ElseIf (actionName == "Install")
        Return status == 1
    ElseIf (actionName == "Uninstall")
        Return status == 0 || status == 4
    EndIf
    Return false
EndFunction

Function ScheduleHolotapeAction()
    If (holotapeActionPending != "")
        StartTimer(0.1, TIMER_HOLOTAPE_ACTION)
    EndIf
EndFunction

Function RunHolotapeAction()
    If (holotapeActionPending == "")
        Return
    ElseIf (OpenHolotapeMenu() != "")
        ScheduleHolotapeAction()
        Return
    EndIf

    string actionName = holotapeActionPending
    holotapeActionPending = ""
    LTMN2:MCM mcmQuest = LTMN2:MCM.GetInstance()
    If (!CanRunHolotapeAction(actionName, HolotapeStatus(), mcmQuest))
        Return
    EndIf
    If (actionName == "Install")
        mcmQuest.Install()
    ElseIf (actionName == "Uninstall")
        mcmQuest.Uninstall()
    EndIf
EndFunction

bool Function SetHolotapeBinding(int slot, float value)
    If (!(value >= 0.0 && value <= 4095.0) || value != value as int)
        Return false
    EndIf
    int binding = value as int
    If (binding != 0)
        int keyCode = binding % 512
        int mask = binding / 512
        If (keyCode == 27 || keyCode == 277)
            Return false
        EndIf
        If (IsHolotapePad(keyCode) || IsHolotapeModifier(keyCode))
            If (mask != 0)
                Return false
            EndIf
        ElseIf (!IsHolotapeKeyboardKey(keyCode))
            Return false
        EndIf

        int previousSlot = holotapeBindings.Find(binding)
        If (previousSlot >= 0 && previousSlot != slot)
            Return false
        EndIf
    EndIf
    holotapeBindings[slot] = binding
    UpdateHolotapeHasBindings()
    Return true
EndFunction

; Keep the usual path for an unconfigured set of hotkeys cheap.
Function UpdateHolotapeHasBindings()
    holotapeHasBindings = holotapeBindings[0] != 0 || holotapeBindings[1] != 0 || holotapeBindings[2] != 0 || holotapeBindings[3] != 0 || holotapeBindings[4] != 0
EndFunction

bool Function IsHolotapePad(int keyCode)
    Return keyCode >= 266 && keyCode <= 281
EndFunction

bool Function IsHolotapeModifier(int keyCode)
    Return keyCode >= 160 && keyCode <= 165
EndFunction

; Use the physical Fallout 4/F4SE key codes that the movie's capture accepts.
bool Function IsHolotapeKeyboardKey(int keyCode)
    Return keyCode == 8 || keyCode == 9 || keyCode == 13 || keyCode == 19 || keyCode == 20 || keyCode == 27 || (keyCode >= 32 && keyCode <= 40) || (keyCode >= 44 && keyCode <= 46) || (keyCode >= 48 && keyCode <= 57) || (keyCode >= 65 && keyCode <= 90) || keyCode == 93 || (keyCode >= 96 && keyCode <= 107) || (keyCode >= 109 && keyCode <= 123) || keyCode == 144 || keyCode == 145 || IsHolotapeModifier(keyCode) || (keyCode >= 186 && keyCode <= 191) || (keyCode >= 219 && keyCode <= 222)
EndFunction

Function StartHolotapeKeyRegistration(bool subscribe)
    holotapeInputGeneration += 1
    Var[] args = new Var[2]
    args[0] = holotapeInputGeneration
    args[1] = subscribe
    CallFunctionNoWait("RegisterHolotapeKeyLanes", args)
EndFunction

Function RegisterHolotapeKeyLanes(int generation, bool subscribe)
    RegisterHolotapeKey(276, generation, subscribe)
    RegisterHolotapeKey(277, generation, subscribe)
    int lane = 0
    While (lane < 16 && generation == holotapeInputGeneration)
        Var[] args = new Var[3]
        args[0] = lane
        args[1] = generation
        args[2] = subscribe
        CallFunctionNoWait("RegisterHolotapeKeyLane", args)
        lane += 1
    EndWhile
EndFunction

Function RegisterHolotapeKeyLane(int lane, int generation, bool subscribe)
    int pad = 266 + lane
    If (pad != 276 && pad != 277)
        RegisterHolotapeKey(pad, generation, subscribe)
    EndIf
    int keyCode = 8 + lane
    While (keyCode <= 222 && generation == holotapeInputGeneration)
        If (IsHolotapeKeyboardKey(keyCode))
            RegisterHolotapeKey(keyCode, generation, subscribe)
        EndIf
        keyCode += 16
    EndWhile
EndFunction

Function RegisterHolotapeKey(int keyCode, int generation, bool subscribe)
    If (generation != holotapeInputGeneration)
        Return
    EndIf
    If (subscribe)
        RegisterForKey(keyCode)
        ; Cleanup can start while a native registration call is queued.
        If (generation != holotapeInputGeneration && properties.IsUninstalled)
            UnregisterForKey(keyCode)
        EndIf
    Else
        UnregisterForKey(keyCode)
    EndIf
EndFunction

Function ResetHolotapeKeys()
    holotapeModifierHeld = new bool[6]
    holotapeSoloKey = 0
EndFunction

int Function HolotapeModifierMask()
    int mask = 0
    If (holotapeModifierHeld[0] || holotapeModifierHeld[1])
        mask += 1
    EndIf
    If (holotapeModifierHeld[2] || holotapeModifierHeld[3])
        mask += 2
    EndIf
    If (holotapeModifierHeld[4] || holotapeModifierHeld[5])
        mask += 4
    EndIf
    Return mask
EndFunction

Event OnKeyDown(int keyCode)
    HandleHolotapeKey(keyCode, true)
EndEvent

Event OnKeyUp(int keyCode, float duration)
    HandleHolotapeKey(keyCode, false, duration)
EndEvent

Function HandleHolotapeKey(int keyCode, bool pressed, float duration = 0.0)
    string menuName = holotapeMenu
    If (menuName == "" && (keyCode == 276 || keyCode == 277))
        menuName = OpenHolotapeMenu()
    EndIf
    If (menuName != "" && UI.IsMenuOpen(menuName))
        ForwardHolotapeKey(menuName, keyCode, pressed)
        Return
    EndIf

    If (!holotapeHasBindings)
        Return
    EndIf

    ; Record edges before calling into other scripts. A rapid Shift+P must
    ; see Shift even when the menu-mode checks for that press have not returned.
    int slot = -1
    If (pressed && keyCode != holotapeSoloKey)
        holotapeSoloKey = 0
    EndIf
    If (keyCode >= 160 && keyCode <= 165)
        If (pressed)
            bool solo = HolotapeModifierMask() == 0
            holotapeModifierHeld[keyCode - 160] = true
            If (solo && holotapeBindings.Find(keyCode) >= 0)
                holotapeSoloKey = keyCode
                If (Utility.IsInMenuMode() && holotapeSoloKey == keyCode)
                    holotapeSoloKey = 0
                EndIf
            EndIf
            Return
        EndIf
        holotapeModifierHeld[keyCode - 160] = false
        If (holotapeSoloKey != keyCode)
            Return
        EndIf
        holotapeSoloKey = 0
        If (duration >= 0.0 && duration <= 0.45)
            slot = holotapeBindings.Find(keyCode)
        EndIf
    ElseIf (pressed)
        int mask = 0
        If (!IsHolotapePad(keyCode))
            mask = HolotapeModifierMask()
        EndIf
        slot = holotapeBindings.Find(keyCode + 512 * mask)
    EndIf
    If (slot < 0 || !properties.IsInitialized || properties.IsUninstalled)
        Return
    EndIf
    If (!Utility.IsInMenuMode() && !UI.IsMenuOpen("PipboyMenu") && OpenHolotapeMenu() == "")
        RunHolotapeHotkey(slot)
    EndIf
EndFunction

Function ForwardHolotapeKey(string menuName, int keyCode, bool pressed)
    int token = holotapeSession
    If (!IsHolotapePad(keyCode))
        If (!IsHolotapeModifier(keyCode) && !(UI.Get(menuName, "root1.ltKeyboardInput") as bool))
            Return
        EndIf
        If (menuName != holotapeMenu || token != holotapeSession)
            Return
        EndIf
    EndIf
    Var[] args = new Var[3]
    args[0] = token
    args[1] = keyCode
    args[2] = pressed
    UI.Invoke(menuName, "root1.ltSessionButton", args)
EndFunction

Function RunHolotapeHotkey(int slot)
    LTMN2:MCM mcmQuest = LTMN2:MCM.GetInstance()
    If (slot == 0)
        mcmQuest.ToggleEnableLootManInternal(true)
    ElseIf (slot == 1)
        mcmQuest.OpenLootManInventoryInternal(true)
    ElseIf (slot == 2)
        mcmQuest.ToggleLinkToWorkshopInternal(true)
    ElseIf (slot == 3)
        mcmQuest.ExecuteLootingInternal(true)
    ElseIf (slot == 4)
        mcmQuest.DumpNearbyObjectDiagnosticsInternal(true)
    EndIf
EndFunction

; Register events and start initialization after the install gate passes.
Function Install()
    If (properties.IsInstalled)
        LogSystemEvent("install_skipped", "reason=already_installed", LOG_LEVEL_DEBUG)
        Return
    EndIf

    If (properties.IsUninstalled)
        LogSystemEvent("install_skipped", "reason=already_uninstalled", LOG_LEVEL_DEBUG)
        Return
    EndIf

    properties.IsInstalled = true
    properties.IsNotInstalled = false

    ; Register, schedule and grant before the first LootMan native call below.
    ; Without lootman.dll that call aborts this frame, and Install never runs
    ; again once IsInstalled is set. Initialize restores these registrations
    ; on later loads, but nothing else grants the holotape on a fresh save.
    ; Everything in this block is vanilla.
    AddInventoryEventFilter(properties.ShipmentItemList)
    RegisterForRemoteEvent(player, "OnLocationChange")
    RegisterForRemoteEvent(properties.LootManRef, "OnItemAdded")

    StartTimer(1, TIMER_INITIALIZE)

    bool holotapeGranted = GrantConfigHolotape(player)

    LTMN2:LootMan.OnUpdateLootManProperty("")

    LogSystemEvent("install_started", "version=" + GetVersionString(MOD_VERSION))

    LTMN2:LootMan.ShowSystemMessage(MESSAGE_INSTALLED)

    If (holotapeGranted)
        LogSystemEvent("config_holotape_granted", "reason=install")
    EndIf

    LogSystemEvent("install_completed", "native_looting_scheduler=true")
EndFunction

; Return stored items and stop quest-owned runtime state.
Function Uninstall()
    If (properties.IsNotInstalled)
        LogSystemEvent("uninstall_skipped", "reason=not_installed", LOG_LEVEL_DEBUG)
        Return
    EndIf

    If (properties.IsUninstalled)
        LogSystemEvent("uninstall_skipped", "reason=already_uninstalled", LOG_LEVEL_DEBUG)
        Return
    EndIf

    ; Retire the native-plugin diagnostic before the first LootMan native call
    ; below. Uninstalling is exactly what a player does when the DLL is missing,
    ; and that frame aborts at the first native - leaving the probe timer armed
    ; and the flag frozen at "missing", so MCM would report "Uninstalled" and the
    ; missing-plugin warning at the same time.
    CancelTimer(TIMER_NATIVE_PROBE)
    properties.IsNativePluginMissing = false
    properties.IsNativePluginPresent = true

    properties.IsUninstalled = true
    properties.IsNotUninstalled = false
    properties.IsInstalled = false
    properties.IsNotInstalled = true
    properties.IsInitialized = false
    properties.IsNotInitialized = true

    ; Release every timer, filter, remote event and legacy worker quest before
    ; the first LootMan native call, for the same reason. Left below it, they
    ; would outlive a frame aborted by a missing lootman.dll on a save that
    ; already reads "Uninstalled". Everything in this block is vanilla.
    CancelTimer(TIMER_INSTALL)
    CancelTimer(TIMER_INITIALIZE)
    CancelTimer(TIMER_UPDATE)
    CancelTimer(TIMER_LOOTING)

    RemoveAllInventoryEventFilters()
    UnregisterForRemoteEvent(player, "OnPlayerLoadGame")
    UnregisterForRemoteEvent(player, "OnLocationChange")
    UnregisterForRemoteEvent(properties.LootManRef, "OnItemAdded")

    RetireHolotape()
    StopLegacyWorkerManagers()
    RemoveLootManSupplyLinks()

    ; Same sign-only F4SE check as ProbeNativePlugin, read here rather than from
    ; the saved flag, which this function has just overwritten.
    If (F4SE.GetPluginVersion("lootman") >= 0)
        LTMN2:LootMan.OnUpdateLootManProperty("")
        LTMN2:LootMan.ResetWorkshopRuntimeState("uninstall")

        LogSystemEvent("uninstall_started")

        LTMN2:Utils.MoveInventoryItems(properties.LootManRef, player, properties.ITEM_TYPE_ALL)
        LTMN2:Utils.MoveInventoryItems(properties.LootManWorkshopRef, player, properties.ITEM_TYPE_ALL)

        ; The native mover preserves instance data but its type mask omits
        ; holotapes and other items the player can store in the trunk.
        If (properties.LootManRef.GetItemCount() > 0)
            properties.LootManRef.RemoveAllItems(player)
        EndIf
        If (properties.LootManWorkshopRef.GetItemCount() > 0)
            properties.LootManWorkshopRef.RemoveAllItems(player)
        EndIf
        int pendingRemaining = properties.LootManRef.GetItemCount()
        int workshopRemaining = properties.LootManWorkshopRef.GetItemCount()
        LTMN2:LootMan.ShowSystemMessage(MESSAGE_UNINSTALLED)
        LogSystemEvent("uninstall_completed", "pending_remaining=" + pendingRemaining + " workshop_remaining=" + workshopRemaining)
    Else
        ; The native item mover is unbound without lootman.dll, and any LootMan
        ; native here - the logger included - would abort the frame with the
        ; stash still stranded and both quests still running. Return it through
        ; the vanilla RemoveAllItems instead.
        properties.LootManRef.RemoveAllItems(player)
        properties.LootManWorkshopRef.RemoveAllItems(player)
    EndIf

    properties.Stop()
    self.Stop()
EndFunction

; The native reset clears runtime mappings only. Detach the saved caravan
; links without calling the DLL or changing WorkshopParent's parallel arrays.
Function RemoveLootManSupplyLinks()
    Location endpoint = properties.LootManLocation
    If (!endpoint || !properties.WorkshopCaravan)
        Return
    EndIf

    RemoveLootManSupplyLink(autoLinkedWorkshopLocation, endpoint)
    autoLinkedWorkshopLocation = none

    ; Include manual links even if workshop registration was incomplete.
    Location[] neighbors = endpoint.GetAllLinkedLocations(properties.WorkshopCaravan)
    int i = neighbors.Length
    While (i > 0)
        i -= 1
        RemoveLootManSupplyLink(neighbors[i], endpoint)
    EndWhile

    ; Check the original direction too, including older saved links.
    Location[] registered = properties.WorkshopParent.WorkshopLocations
    i = registered.Length
    While (i > 0)
        i -= 1
        RemoveLootManSupplyLink(registered[i], endpoint)
    EndWhile
EndFunction

Function RemoveLootManSupplyLink(Location origin, Location endpoint)
    If (origin && origin != endpoint && origin.IsLinkedLocation(endpoint, properties.WorkshopCaravan))
        origin.RemoveLinkedLocation(endpoint, properties.WorkshopCaravan)
    EndIf
EndFunction

; Old saves may still have worker quests running after native looting took over.
Function StopLegacyWorkerManagers()
    If (WorkerManagerACTI)
        WorkerManagerACTI.Stop()
    EndIf
    If (WorkerManagerALCH)
        WorkerManagerALCH.Stop()
    EndIf
    If (WorkerManagerAMMO)
        WorkerManagerAMMO.Stop()
    EndIf
    If (WorkerManagerARMO)
        WorkerManagerARMO.Stop()
    EndIf
    If (WorkerManagerBOOK)
        WorkerManagerBOOK.Stop()
    EndIf
    If (WorkerManagerCONT)
        WorkerManagerCONT.Stop()
    EndIf
    If (WorkerManagerFLOR)
        WorkerManagerFLOR.Stop()
    EndIf
    If (WorkerManagerINGR)
        WorkerManagerINGR.Stop()
    EndIf
    If (WorkerManagerKEYM)
        WorkerManagerKEYM.Stop()
    EndIf
    If (WorkerManagerMISC)
        WorkerManagerMISC.Stop()
    EndIf
    If (WorkerManagerNPC_)
        WorkerManagerNPC_.Stop()
    EndIf
    If (WorkerManagerWEAP)
        WorkerManagerWEAP.Stop()
    EndIf
EndFunction

; Initialize runtime hooks after install or save load.
Function Initialize()
    If (properties.IsNotInstalled)
        LogSystemEvent("initialize_skipped", "reason=not_installed", LOG_LEVEL_DEBUG)
        Return
    EndIf

    If (properties.IsInitialized)
        LogSystemEvent("initialize_skipped", "reason=already_initialized", LOG_LEVEL_DEBUG)
        Return
    EndIf

    If (!properties.IsNotUninstalled)
        LogSystemEvent("initialize_skipped", "reason=already_uninstalled", LOG_LEVEL_DEBUG)
        Return
    EndIf

    ; Old saves can have IsInstalled set by an install interrupted before these
    ; registrations. Repeating the vanilla filter and subscriptions is safe.
    AddInventoryEventFilter(properties.ShipmentItemList)
    RegisterForRemoteEvent(player, "OnLocationChange")
    RegisterForRemoteEvent(properties.LootManRef, "OnItemAdded")

    LogSystemEvent("initialize_started")

    LTMN2:MCM.GetInstance().Initialize()

    StopLegacyWorkerManagers()

    ; Installing or loading in place does not trigger OnLocationChange.
    WorkshopScript currentWorkshop = LTMN2:Utils.GetCurrentWorkshop(player)
    properties.IsInSettlement = IsSettlementLocation(player.GetCurrentLocation(), currentWorkshop)
    RememberLinkedWorkshop(currentWorkshop, "source=papyrus component=system event=initialize")

    If (properties.IsUninstalled)
        Return
    EndIf
    StartTimer(1, TIMER_UPDATE)
    If (properties.WorkerInvokeInterval > 0)
        StartTimer(3, TIMER_LOOTING)
    EndIf

    properties.IsInitialized = true
    properties.IsNotInitialized = false
    LTMN2:LootMan.OnUpdateLootManProperty("")
    LogSystemEvent("initialize_completed", "worker_interval=" + properties.WorkerInvokeInterval)
EndFunction

; Apply save migrations up to MOD_VERSION.
Function Patch()
    int fromVersion = CurrentModVersion
    LogSystemEvent("patch_started", "from_version=" + GetVersionString(fromVersion) + " to_version=" + GetVersionString(MOD_VERSION))

    ; Patch order is cumulative.
    If (CurrentModVersion < 20001)
        LTMN2:Patch.v2_0_1()
    EndIf
    If (CurrentModVersion < 30000)
        LTMN2:Patch.v3_0_0()
    EndIf
    If (CurrentModVersion < 30100)
        LTMN2:Patch.v3_1_0()
    EndIf
    If (CurrentModVersion < 30300)
        LTMN2:Patch.v3_3_0()
    EndIf

    CurrentModVersion = MOD_VERSION

    ; Re-establish the bool/mask invariant that the early load reconcile skipped for
    ; this save. Every step above has finished reading the stored masks by now, so
    ; deriving them back from the bools is either a no-op (v2_0_1 just set those
    ; bools from these masks) or exactly the repair a stranded save came here for.
    ; Above the patch_completed log for the usual reason: that log is an
    ; LTMN2:LootMan native and can abort the frame before this line would run.
    properties.RecomputePackedMasks()

    LogSystemEvent("patch_completed", "from_version=" + GetVersionString(fromVersion) + " current_version=" + GetVersionString(CurrentModVersion))
EndFunction

Function DeliverLootManInventory()
    If (properties.LootManRef.GetItemCount() > 0)
        int movedItems = 0
        string destination = "workshop"
        ; Shipments are left to the ObjectReference.OnItemAdded handler.
        If (properties.LootIsDeliverToPlayer)
            destination = "player"
            movedItems = LTMN2:LootMan.TransferInventoryItems(properties.LootManRef, player, properties.ITEM_TYPE_ALL, -1, properties.ObjectTypeLooseMod, !properties.DisplayPickupMessage, properties.ShipmentItemList)
        Else
            movedItems = LTMN2:LootMan.TransferInventoryItems(properties.LootManRef, properties.LootManWorkshopRef, properties.ITEM_TYPE_ALL, -1, properties.ObjectTypeLooseMod, !properties.DisplayPickupMessage, properties.ShipmentItemList)
        EndIf
        If (movedItems > 0)
            LogSystemEvent("lootman_inventory_delivered", "destination=" + destination + " moved_forms=" + movedItems + " remaining_count=" + properties.LootManRef.GetItemCount() + " suppress_messages=" + (!properties.DisplayPickupMessage))
        EndIf
    EndIf
EndFunction

; Deliver queued loot and refresh carry state.
Function Update()
    If (properties.IsNotInstalled)
        Return
    EndIf

    If (properties.IsNotInitialized)
        Return
    EndIf

    If (properties.IsUninstalled)
        Return
    EndIf

    If (!properties.EnableLootMan)
        Return
    EndIf

    DeliverLootManInventory()

    If (properties.EnableCarryWeightLimit && !properties.LootIsDeliverToPlayer)
        bool wasOverweight = properties.IsOverweight
        float workshopWeight = properties.LootManWorkshopRef.GetInventoryWeight()
        bool overweight = workshopWeight > properties.CarryWeight
        If (!wasOverweight && overweight)
            properties.IsOverweight = true
            ShowMessage(MESSAGE_HAS_OVERWEIGHT)
            LogSystemEvent("overweight_changed", "overweight=true workshop_weight=" + workshopWeight + " carry_weight=" + properties.CarryWeight)
        ElseIf (wasOverweight && overweight)
            ShowMessage(MESSAGE_HAS_OVERWEIGHT)
        ElseIf (wasOverweight && !overweight)
            properties.IsOverweight = false
            LogSystemEvent("overweight_changed", "overweight=false workshop_weight=" + workshopWeight + " carry_weight=" + properties.CarryWeight)
        EndIf
    ElseIf (properties.IsOverweight)
        properties.IsOverweight = false
        LogSystemEvent("overweight_changed", "overweight=false reason=ignored")
    EndIf
EndFunction

int Function GetEnabledLootingFormTypeMask()
    int mask = 0
    If (properties.EnableObjectLootingOfACTI)
        mask += ENABLE_FORM_TYPE_ACTI
    EndIf
    If (properties.EnableObjectLootingOfALCH)
        mask += ENABLE_FORM_TYPE_ALCH
    EndIf
    If (properties.EnableObjectLootingOfAMMO)
        mask += ENABLE_FORM_TYPE_AMMO
    EndIf
    If (properties.EnableObjectLootingOfARMO)
        mask += ENABLE_FORM_TYPE_ARMO
    EndIf
    If (properties.EnableObjectLootingOfBOOK)
        mask += ENABLE_FORM_TYPE_BOOK
    EndIf
    If (properties.EnableObjectLootingOfCONT)
        mask += ENABLE_FORM_TYPE_CONT
    EndIf
    If (properties.EnableObjectLootingOfFLOR)
        mask += ENABLE_FORM_TYPE_FLOR
    EndIf
    If (properties.EnableObjectLootingOfINGR)
        mask += ENABLE_FORM_TYPE_INGR
    EndIf
    If (properties.EnableObjectLootingOfKEYM)
        mask += ENABLE_FORM_TYPE_KEYM
    EndIf
    If (properties.EnableObjectLootingOfMISC)
        mask += ENABLE_FORM_TYPE_MISC
    EndIf
    If (properties.EnableObjectLootingOfNPC_)
        mask += ENABLE_FORM_TYPE_NPC_
    EndIf
    If (properties.EnableObjectLootingOfWEAP)
        mask += ENABLE_FORM_TYPE_WEAP
    EndIf
    Return mask
EndFunction

Function Looting(bool force = false)
    If (properties.IsNotInstalled || properties.IsNotInitialized || properties.IsUninstalled)
        Return
    EndIf
    If (!force && !properties.EnableLootMan)
        Return
    EndIf
    ; Opt-in relief for the workshop build menu: skip the timer-driven pass while
    ; the menu is open. The forced hotkey pass still runs.
    If (!force && properties.PauseLootingInWorkshopMode && UI.IsMenuOpen("WorkshopMenu"))
        Return
    EndIf
    ; Update stops while disabled. A manual pass uses the native live weight
    ; check even when the last automatic check saw an overloaded workshop.
    If (!force && properties.IsOverweight && properties.EnableCarryWeightLimit && !properties.LootIsDeliverToPlayer)
        Return
    EndIf
    If (properties.IsInSettlement && !properties.EnableLootingInSettlement)
        Return
    EndIf
    If (!LTMN2:Utils.IsLootingSafe())
        Return
    EndIf

    int enabledFormTypeMask = GetEnabledLootingFormTypeMask()
    If (enabledFormTypeMask <= 0 || properties.IsUninstalled)
        Return
    EndIf

    int[] result = LTMN2:LootMan.LootNearbyEnabledReferences(player, properties.LootManRef, properties.ActivatorRef, properties.LootManWorkshopRef, enabledFormTypeMask, properties.LootableInventoryItemType, properties.PlayPickupSound, properties.PlayContainerAnimation, properties.UnlockLockedContainer, properties.BobbyPin, properties.Locksmith01, properties.Locksmith02, properties.Locksmith03, properties.Locksmith04)
    If (result.Length >= 6 && (result[3] > 0 || result[4] > 0))
        LogSystemEvent("native_loot_pass_limited", "processed=" + result[0] + " successful=" + result[1] + " hit_object_limit=" + result[3] + " hit_time_budget=" + result[4] + " candidates=" + result[5])
    EndIf
EndFunction

Function ResetLootingTimer()
    If (!properties.IsUninstalled && properties.WorkerInvokeInterval > 0)
        StartTimer(properties.WorkerInvokeInterval, TIMER_LOOTING)
    EndIf
EndFunction

bool Function CanShowSystemMessage(int messageId)
    If (properties.IsNotInstalled || properties.IsNotInitialized || properties.IsUninstalled)
        Return false
    EndIf
    If (!properties.DisplaySystemMessage)
        Return false
    EndIf
    If (messageId <= 0 || messageId > MESSAGE_COUNT)
        Return false
    EndIf

    Return true
EndFunction

Function ResetMessageThrottleIfExpired(int arrayIndex, float time)
    If (lastMessageDisplayTime[arrayIndex] > 0 && (time - lastMessageDisplayTime[arrayIndex]) >= 600)
        lastMessageDisplayTime[arrayIndex] = 0
        messageDisplayCount[arrayIndex] = 0
    EndIf
EndFunction

; Throttle system messages to avoid repeated HUD spam.
Function ShowMessage(int messageId, float interval = 30.0, int maxDisplayCount = 0)
    If (!CanShowSystemMessage(messageId))
        Return
    EndIf
    If (!properties.EnableLootMan)
        Return
    EndIf

    int arrayIndex = messageId - 1
    float time = Utility.GetCurrentRealTime()
    ; Expire only the requested message before inspecting its count.
    ResetMessageThrottleIfExpired(arrayIndex, time)

    int count = messageDisplayCount[arrayIndex]
    If (maxDisplayCount > 0 && count >= maxDisplayCount)
        Return
    EndIf

    If (count > 0 && (time - lastMessageDisplayTime[arrayIndex]) < interval)
        Return
    EndIf

    messageDisplayCount[arrayIndex] = count + 1
    lastMessageDisplayTime[arrayIndex] = time

    LTMN2:LootMan.ShowSystemMessage(messageId)
EndFunction

Function ShowMessageImmediate(int messageId)
    If (!CanShowSystemMessage(messageId))
        Return
    EndIf

    LTMN2:LootMan.ShowSystemMessage(messageId)
EndFunction

Function ShowWorkshopMessageImmediate(int messageId, Location workshopLocation)
    If (!CanShowSystemMessage(messageId))
        Return
    EndIf

    LTMN2:LootMan.ShowSystemMessageWithName(messageId, workshopLocation)
EndFunction
