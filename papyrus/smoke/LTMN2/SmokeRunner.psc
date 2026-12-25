Scriptname LTMN2:SmokeRunner extends ObjectReference
{Full-feature developer harness. One suite owns one complete snapshot per pristine load.}
bool running = false
bool used = false
bool captured = false
bool logOpen = false
bool logHealthy = false
bool caseHealthy = false
bool continued = false
bool restorationContaminated = false
bool utilityStarted
bool utilityFinished
bool sawLoad = false
string token
string suite
string caseId
int sequence = 0
int currentCase = 0
int completed = 0
int required = 0
int phase = 0
float deadline = 0.0
Actor player
LTMN2:Properties settings
LTMN2:MCM mcmQuest
LTMN2:System systemQuest
ObjectReference source
ObjectReference destination
ObjectReference quarantine
ObjectReference pinStorage
ObjectReference[] spawned
int spawnedCount = 0
bool[] savedBools
float[] savedFloats
int[] savedInts
int[] savedSelectors
bool[] savedPerks
float savedCarryBase
bool savedOverweight
bool savedSettlement
bool savedBusy
bool savedIdle
int savedLogLevel
Weapon savedWeapon
Location savedAutoLocation
WorkshopScript workshop
Location workshopLocation
bool savedLink = false
bool savedAutoWasLinked = false
int savedPinCount
bool pinsStored = false
int savedMcmLogLevel
ObjectReference selectedWorldTarget
bool workshopCaptured = false
ActorValue carryAV
Form item
Form output
Form controlItem
ObjectReference target
ObjectReference controlRef
ObjectReference receiver
int expected = 0
float firstBefore
float controlBefore

Function Begin(string runToken, string requestedSuite = "all")
    If (running)
        Debug.Notification("LootMan smoke already running; overlapping attempt rejected.")
        Return
    EndIf
    running = true
    phase = 0
    sequence = 0
    completed = 0
    token = runToken
    suite = requestedSuite
    If (suite == "protected-world")
        selectedWorldTarget = Game.GetCurrentConsoleRef()
    EndIf
    required = LTMN2:SmokeData.Count(suite)
    logOpen = Debug.OpenUserLog("LootManSmoke")
    logHealthy = logOpen
    If (!logHealthy)
        running = false
        Debug.Notification("LootMan smoke could not open its user log.")
        Return
    EndIf
    Emit("event=start suite=" + suite + " catalog=full-2 cases=" + required)
    If (used || token == "" || required <= 0)
        Finish(false, "used_empty_token_or_unknown_suite")
        Return
    EndIf
    used = true
    deadline = Utility.GetCurrentRealTime() + 60.0
    Debug.Notification("LootMan smoke queued. Close console and menus; follow smoke stage prompts.")
    StartTimer(0.25, 0)
EndFunction

bool Function Emit(string fields)
    If (!logHealthy)
        Return false
    EndIf
    logHealthy = Debug.TraceUser("LootManSmoke", "LTMN_SMOKE_V2 run=" + token + " seq=" + sequence + " " + fields)
    sequence += 1
    Return logHealthy
EndFunction

bool Function Observe(string checkId, float before, float after, float wanted, bool delta = false, int comparison = 0)
    Emit("event=observe case=" + caseId + " check=" + checkId + " before=" + before + " after=" + after)
    float actual = after
    If (delta)
        actual = after - before
    EndIf
    bool passed = Math.Abs(actual - wanted) < 0.001
    If (comparison == 1)
        passed = actual >= wanted
    ElseIf (comparison == -1)
        passed = actual <= wanted
    EndIf
    caseHealthy = caseHealthy && passed && logHealthy
    Return passed
EndFunction

bool Function Ready()
    Return player && settings && mcmQuest && systemQuest && settings.IsInstalled && settings.IsInitialized && !settings.IsNotInstalled && !settings.IsNotInitialized && !settings.IsUninstalled && settings.LootManRef && settings.ActivatorRef && settings.LootManWorkshopRef && !UI.IsMenuOpen("Console") && !UI.IsMenuOpen("LoadingMenu") && LTMN2:LootMan.IsLootingSafe()
EndFunction

Function PutBool(string name, bool value)
    If (settings.IsPackedSubtypeSetting(name))
        If (LTMN2:Config.ReadBool(settings, name) != value)
            LTMN2:Config.ToggleBit(name)
        EndIf
    Else
        LTMN2:Config.SetBool(name, value)
    EndIf
EndFunction

Function CaptureAndConfigure()
    savedBools = new bool[LTMN2:SmokeData.BoolCount()]
    savedFloats = new float[LTMN2:SmokeData.FloatCount()]
    savedInts = new int[LTMN2:SmokeData.IntCount()]
    savedSelectors = new int[5]
    savedPerks = new bool[4]
    int i = 0
    While (i < savedBools.Length)
        savedBools[i] = LTMN2:Config.ReadBool(settings, LTMN2:SmokeData.BoolName(i))
        i += 1
    EndWhile
    i = 0
    While (i < savedFloats.Length)
        savedFloats[i] = LTMN2:Config.ReadFloat(settings, LTMN2:SmokeData.FloatName(i))
        i += 1
    EndWhile
    i = 0
    While (i < savedInts.Length)
        savedInts[i] = LTMN2:Config.ReadInt(settings, LTMN2:SmokeData.IntName(i))
        i += 1
    EndWhile
    savedSelectors[0] = mcmQuest.MoveItemsFrom
    savedSelectors[1] = mcmQuest.MoveItemsTo
    savedSelectors[2] = mcmQuest.MoveItemsType
    savedSelectors[3] = mcmQuest.ScrapItemsFrom
    savedSelectors[4] = mcmQuest.ScrapItemsType
    savedBusy = mcmQuest.IsBusyUtility
    savedIdle = mcmQuest.IsIdleUtility
    savedOverweight = settings.IsOverweight
    savedSettlement = settings.IsInSettlement
    savedLogLevel = LTMN2:LootMan.GetLogLevel()
    savedMcmLogLevel = mcmQuest.LogLevel
    savedAutoLocation = systemQuest.GetAutoLinkedWorkshopLocation()
    If (savedAutoLocation)
        savedAutoWasLinked = systemQuest.IsWorkshopLinkedToLootMan(savedAutoLocation, "smoke_capture_auto")
    EndIf
    savedWeapon = player.GetEquippedWeapon()
    carryAV = Game.GetFormFromFile(0x2DC, "Fallout4.esm") As ActorValue
    savedCarryBase = player.GetBaseValue(carryAV)
    savedPinCount = player.GetItemCount(settings.BobbyPin)
    savedPerks[0] = player.HasPerk(settings.Locksmith01)
    savedPerks[1] = player.HasPerk(settings.Locksmith02)
    savedPerks[2] = player.HasPerk(settings.Locksmith03)
    savedPerks[3] = player.HasPerk(settings.Locksmith04)
    captured = true
    ; Suppress travel side effects while preserving existing saved workshop relationships.
    settings.AutomaticallyLinkAndUnlinkToWorkshop = false
    LTMN2:Config.SetBool("EnableLootMan", false)
    BaselineConfig()
    spawned = new ObjectReference[128]
EndFunction

Function BaselineConfig()
    int i = 0
    While (i < LTMN2:SmokeData.BoolCount())
        string name = LTMN2:SmokeData.BoolName(i)
        If (name != "EnableLootMan" && name != "AutomaticallyLinkAndUnlinkToWorkshop")
            PutBool(name, true)
        EndIf
        i += 1
    EndWhile
    LTMN2:Config.SetBool("EnableLootMan", false)
    LTMN2:Config.SetBool("EnableCarryWeightLimit", false)
    LTMN2:Config.SetBool("LootingLegendaryOnly", false)
    LTMN2:Config.SetBool("AlwaysLootingExplosives", false)
    LTMN2:Config.SetBool("AlwaysLootingClothing", false)
    LTMN2:Config.SetBool("PlayPickupSound", false)
    LTMN2:Config.SetBool("PlayContainerAnimation", false)
    LTMN2:Config.SetBool("DisplayPickupMessage", false)
    LTMN2:Config.SetBool("DisplaySystemMessage", false)
    LTMN2:Config.SetBool("UseLootingTimeBudget", false)
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", true)
    LTMN2:Config.SetFloat("LootingRange", 6.0)
    LTMN2:Config.SetFloat("WorkerInvokeInterval", 0.5)
    LTMN2:Config.SetFloat("LootingTimeBudgetMs", 4.0)
    LTMN2:Config.SetInt("MaxLootableObjectsPerPass", 64)
    LTMN2:Config.SetInt("MaxContainersPerPass", 64)
    LTMN2:Config.SetInt("MaxActorsPerPass", 64)
    LTMN2:Config.SetInt("MaxActivationRefsPerPass", 64)
EndFunction

bool Function Restore()
    If (!captured)
        Return false
    EndIf
    ; Consume ownership before mutating anything. Recurring collection is restored last.
    captured = false
    LTMN2:Config.SetBool("EnableLootMan", false)
    CleanCase()
    bool ok = true
    If (pinStorage && pinStorage.GetItemCount(settings.BobbyPin) > 0)
        pinStorage.RemoveItem(settings.BobbyPin, pinStorage.GetItemCount(settings.BobbyPin), true, player)
    EndIf
    pinsStored = false
    SetPerk(settings.Locksmith01, savedPerks[0])
    SetPerk(settings.Locksmith02, savedPerks[1])
    SetPerk(settings.Locksmith03, savedPerks[2])
    SetPerk(settings.Locksmith04, savedPerks[3])
    player.SetValue(carryAV, savedCarryBase)
    int i = 1
    While (i < savedBools.Length)
        PutBool(LTMN2:SmokeData.BoolName(i), savedBools[i])
        i += 1
    EndWhile
    i = 0
    While (i < savedFloats.Length)
        LTMN2:Config.SetFloat(LTMN2:SmokeData.FloatName(i), savedFloats[i])
        i += 1
    EndWhile
    i = 0
    While (i < savedInts.Length)
        LTMN2:Config.SetInt(LTMN2:SmokeData.IntName(i), savedInts[i])
        i += 1
    EndWhile
    ; Uninstall intentionally cleared links and native supply state; preserve that terminal effect.
    If (!settings.IsUninstalled)
        If (workshopCaptured)
            ok = RestoreWorkshopLink(workshopLocation, savedLink) && ok
        EndIf
        If (savedAutoLocation)
            ok = RestoreWorkshopLink(savedAutoLocation, savedAutoWasLinked) && ok
        EndIf
        systemQuest.SetAutoLinkedWorkshopLocation(savedAutoLocation)
    EndIf
    LTMN2:Config.SetLogLevel(savedLogLevel)
    mcmQuest.LogLevel = savedMcmLogLevel
    mcmQuest.MoveItemsFrom = savedSelectors[0]
    mcmQuest.MoveItemsTo = savedSelectors[1]
    mcmQuest.MoveItemsType = savedSelectors[2]
    mcmQuest.ScrapItemsFrom = savedSelectors[3]
    mcmQuest.ScrapItemsType = savedSelectors[4]
    mcmQuest.IsBusyUtility = savedBusy
    mcmQuest.IsIdleUtility = savedIdle
    settings.IsOverweight = savedOverweight
    settings.IsInSettlement = savedSettlement
    Weapon currentWeapon = player.GetEquippedWeapon()
    If (savedWeapon)
        player.EquipItem(savedWeapon, false, true)
    ElseIf (currentWeapon)
        player.UnequipItem(currentWeapon, false, true)
    EndIf
    float equipDeadline = Utility.GetCurrentRealTime() + 2.0
    While (player.GetEquippedWeapon() != savedWeapon && Utility.GetCurrentRealTime() < equipDeadline)
        Utility.Wait(0.1)
    EndWhile
    ; Verify every snapshot member with recurring collection still disabled.
    ok = VerifySnapshot() && ok
    LTMN2:Config.SetBool("EnableLootMan", savedBools[0])
    Return ok && settings.EnableLootMan == savedBools[0]

EndFunction

bool Function VerifySnapshot()
    bool ok = !restorationContaminated
    int i = 0
    While (i < savedBools.Length)
        bool expectedValue = savedBools[i]
        If (i == 0)
            ; EnableLootMan is checked disabled now, then independently against its saved value last.
            expectedValue = false
        EndIf
        ok = LTMN2:Config.ReadBool(settings, LTMN2:SmokeData.BoolName(i)) == expectedValue && ok
        i += 1
    EndWhile
    i = 0
    While (i < savedFloats.Length)
        ok = LTMN2:Config.ReadFloat(settings, LTMN2:SmokeData.FloatName(i)) == savedFloats[i] && ok
        i += 1
    EndWhile
    i = 0
    While (i < savedInts.Length)
        ok = LTMN2:Config.ReadInt(settings, LTMN2:SmokeData.IntName(i)) == savedInts[i] && ok
        i += 1
    EndWhile
    ok = mcmQuest.MoveItemsFrom == savedSelectors[0] && mcmQuest.MoveItemsTo == savedSelectors[1] && mcmQuest.MoveItemsType == savedSelectors[2] && mcmQuest.ScrapItemsFrom == savedSelectors[3] && mcmQuest.ScrapItemsType == savedSelectors[4] && ok
    ok = mcmQuest.LogLevel == savedMcmLogLevel && mcmQuest.IsBusyUtility == savedBusy && mcmQuest.IsIdleUtility == savedIdle && ok
    ok = settings.IsOverweight == savedOverweight && settings.IsInSettlement == savedSettlement && ok
    ok = LTMN2:LootMan.GetLogLevel() == savedLogLevel && player.GetItemCount(settings.BobbyPin) == savedPinCount && player.GetBaseValue(carryAV) == savedCarryBase && ok
    ok = player.HasPerk(settings.Locksmith01) == savedPerks[0] && player.HasPerk(settings.Locksmith02) == savedPerks[1] && player.HasPerk(settings.Locksmith03) == savedPerks[2] && player.HasPerk(settings.Locksmith04) == savedPerks[3] && ok
    ok = player.GetEquippedWeapon() == savedWeapon && settings.LootManRef.GetItemCount() == 0 && settings.LootManWorkshopRef.GetItemCount() == 0 && ok
    If (!settings.IsUninstalled)
        ok = systemQuest.GetAutoLinkedWorkshopLocation() == savedAutoLocation && ok
        If (workshopCaptured)
            ok = systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_verify_restore") == savedLink && ok
        EndIf
        If (savedAutoLocation)
            ok = systemQuest.IsWorkshopLinkedToLootMan(savedAutoLocation, "smoke_verify_restore_auto") == savedAutoWasLinked && ok
        EndIf
    EndIf
    Return ok
EndFunction

bool Function RestoreWorkshopLink(Location targetLocation, bool desiredLinked)
    If (!targetLocation)
        Return false
    EndIf
    bool linked = systemQuest.IsWorkshopLinkedToLootMan(targetLocation, "smoke_restore")
    If (desiredLinked)
        If (!linked)
            ; The mutator returns whether it changed the link, not whether it is now correct.
            systemQuest.LinkWorkshopLocation(targetLocation, "smoke_restore")
        EndIf
        If (systemQuest.IsWorkshopLinkedToLootMan(targetLocation, "smoke_restore"))
            ; Rebuild transient native supply state even when the saved link already existed.
            LTMN2:LootMan.RememberWorkshopSupplyLink(targetLocation, settings.LootManWorkshopRef, "smoke_restore")
        EndIf
    Else
        If (linked)
            systemQuest.UnlinkWorkshopLocation(targetLocation, "smoke_restore")
        EndIf
        ; An already absent saved link must not leave a stale native mapping either.
        LTMN2:LootMan.ForgetWorkshopSupplyLink(targetLocation, "smoke_restore")
    EndIf
    Return systemQuest.IsWorkshopLinkedToLootMan(targetLocation, "smoke_restore") == desiredLinked
EndFunction

Function SetPerk(Perk perkForm, bool present)
    If (present && !player.HasPerk(perkForm))
        player.AddPerk(perkForm)
    ElseIf (!present && player.HasPerk(perkForm))
        player.RemovePerk(perkForm)
    EndIf
EndFunction

ObjectReference Function Spawn(Form baseForm, float distance = 80.0)
    If (!baseForm || spawnedCount >= spawned.Length)
        caseHealthy = false
        Return none
    EndIf
    ObjectReference placed = player.PlaceAtMe(baseForm, 1, true, true)
    If (placed)
        placed.MoveTo(player, distance, 0.0, 0.0)
        spawned[spawnedCount] = placed
        spawnedCount += 1
    Else
        caseHealthy = false
    EndIf
    Return placed
EndFunction

Function CleanCase()
    LTMN2:Config.SetBool("EnableLootMan", false)
    int i = 0
    While (i < spawnedCount)
        If (spawned[i])
            spawned[i].DisableNoWait()
            spawned[i].Delete()
            spawned[i] = none
        EndIf
        i += 1
    EndWhile
    spawnedCount = 0
    If (source)
        source.RemoveAllItems(quarantine, true)
    EndIf
    If (destination)
        destination.RemoveAllItems(quarantine, true)
    EndIf
    If (settings && settings.LootManWorkshopRef && quarantine)
        settings.LootManRef.RemoveAllItems(quarantine, true)
        settings.LootManWorkshopRef.RemoveAllItems(quarantine, true)
    EndIf
    If (pinsStored)
        ; Original pins stay untouched in pinStorage until terminal cleanup.
        int extraPins = player.GetItemCount(settings.BobbyPin)
        If (extraPins > 0)
            player.RemoveItem(settings.BobbyPin, extraPins, true, quarantine)
        EndIf
    EndIf
    player.SetValue(carryAV, savedCarryBase)
    settings.IsOverweight = false
EndFunction

bool Function Consumed(ObjectReference ref)
    Return !ref || ref.IsDeleted() || ref.IsDisabled()
EndFunction

Form Function OutputFor(string specimen)
    If (specimen == "container" || specimen == "actor" || specimen == "protected_container" || specimen == "vendor")
        Return LTMN2:SmokeData.Item("pencil")
    ElseIf (specimen == "activator")
        Return Game.GetFormFromFile(0xF, "Fallout4.esm")
    ElseIf (specimen == "flora")
        Return Game.GetFormFromFile(0x1C3FDC, "Fallout4.esm")
    EndIf
    Return LTMN2:SmokeData.Item(specimen)
EndFunction

ObjectReference Function WorldSource(string specimen, float distance = 80.0, bool living = false)
    ObjectReference ref = Spawn(LTMN2:SmokeData.Item(specimen), distance)
    If (!ref)
        Return none
    EndIf
    If (specimen == "actor")
        Actor actorRef = ref As Actor
        actorRef.EnableAI(false)
        actorRef.SetRestrained(true)
        actorRef.RemoveAllItems(quarantine, true)
        actorRef.AddItem(OutputFor(specimen), 1, true)
        If (!living)
            actorRef.KillSilent()
        EndIf
    ElseIf (specimen == "container" || specimen == "protected_container" || specimen == "vendor")
        ref.AddItem(OutputFor(specimen), 1, true)
    EndIf
    ref.EnableNoWait()
    Return ref
EndFunction

Function WaitLoaded(ObjectReference ref)
    float until = Utility.GetCurrentRealTime() + 3.0
    Utility.Wait(0.2)
    While (!ref.Is3DLoaded() && Utility.GetCurrentRealTime() < until)
        Utility.Wait(0.05)
    EndWhile
EndFunction

Function ExecutePass()
    Utility.Wait(0.35)
    mcmQuest.ExecuteLooting()
    Utility.Wait(0.8)
    ; Scripted ACTI output arrives asynchronously on the real destination NPC.
    systemQuest.DeliverLootManInventory()
    Utility.Wait(0.2)
EndFunction

float Function Remaining(ObjectReference ref, string specimen)
    If (specimen == "container" || specimen == "actor" || specimen == "protected_container" || specimen == "vendor")
        Return ref.GetItemCount(OutputFor(specimen))
    ElseIf (Consumed(ref))
        Return 0.0
    EndIf
    Return 1.0
EndFunction

Function SetupControl(string disabledSetting = "")
    controlItem = LTMN2:SmokeData.Item("key")
    If (disabledSetting == "EnableObjectLootingOfKEYM" || disabledSetting == "EnableInventoryLootingOfKEYM")
        controlItem = LTMN2:SmokeData.Item("water")
    EndIf
    controlBefore = player.GetItemCount(controlItem)
    controlRef = Spawn(controlItem, 48.0)
    controlRef.EnableNoWait()
EndFunction

Function ControlAfterPositivePhase()
    ; A global capacity/scheduler gate is released before this separate positive control.
    LTMN2:Config.SetBool("EnableCarryWeightLimit", false)
    LTMN2:Config.SetBool("EnableLootMan", false)
    settings.IsOverweight = false
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", true)
    SetupControl()
    ExecutePass()
    Observe("control", controlBefore, player.GetItemCount(controlItem), 1.0, true)
EndFunction

Function FilterCase(string kind, string specimen, string settingName, int enabledValue)
    item = LTMN2:SmokeData.Item(specimen)
    output = OutputFor(specimen)
    expected = enabledValue
    PutBool(settingName, enabledValue == 1)
    firstBefore = player.GetItemCount(output)
    SetupControl(settingName)
    If (kind == "world")
        target = WorldSource(specimen)
    Else
        source.AddItem(item, 1, true)
        target = WorldSource("container")
        target.RemoveAllItems(quarantine, true)
        source.RemoveItem(item, 1, true, target)
    EndIf
    ExecutePass()
    float actualAfter = player.GetItemCount(output)
    float remains
    If (kind == "world" && specimen == "flora")
        ; Probe remaining yield with the enabled production filter, using the same fresh reference.
        PutBool(settingName, true)
        ExecutePass()
        remains = player.GetItemCount(output) - actualAfter
    ElseIf (kind == "world")
        remains = Remaining(target, specimen)
    Else
        remains = target.GetItemCount(item)
    EndIf
    Observe("received", firstBefore, actualAfter, enabledValue, true)
    Observe("source_remaining", 0.0, remains, 1 - enabledValue)
    Observe("control", controlBefore, player.GetItemCount(controlItem), 1.0, true)
EndFunction

Function RepeatCase()
    Form pencil = LTMN2:SmokeData.Item("pencil")
    Form caps = Game.GetFormFromFile(0xF, "Fallout4.esm")
    int pencilsBefore = player.GetItemCount(pencil)
    int capsBefore = player.GetItemCount(caps)
    ObjectReference firstSource = WorldSource("pencil", 48.0)
    ObjectReference secondSource = Spawn(pencil, 64.0)
    ObjectReference chest = WorldSource("container", 80.0)
    chest.RemoveAllItems(quarantine, true)
    chest.AddItem(caps, 3, true)
    ExecutePass()
    Observe("pencils_first", pencilsBefore, player.GetItemCount(pencil), 1.0, true)
    Observe("caps_first", capsBefore, player.GetItemCount(caps), 3.0, true)
    caseHealthy = Consumed(firstSource) && !Consumed(chest) && secondSource.IsDisabled() && !secondSource.IsDeleted() && caseHealthy
    ; Keep both consumed source and emptied chest untouched through the second real pass.
    secondSource.EnableNoWait()
    ExecutePass()
    Observe("pencils_total", pencilsBefore, player.GetItemCount(pencil), 2.0, true)
    Observe("caps_total", capsBefore, player.GetItemCount(caps), 3.0, true)
    int consumedCount = (Consumed(firstSource) As Int) + (Consumed(secondSource) As Int)
    Observe("consumed", 0.0, consumedCount, 2.0)
    Observe("chest_remaining", 0.0, chest.GetItemCount(), 0.0)
EndFunction

Function GuardCase(string specimen, int mode)
    output = OutputFor(specimen)
    firstBefore = player.GetItemCount(output)
    SetupControl()
    If (mode == 6)
        ; Unscrappable protects scrapping, rather than world pickup: never enable the world copy.
        target = Spawn(LTMN2:SmokeData.Item(specimen))
    Else
        target = WorldSource(specimen, 80.0, mode == 7)
    EndIf
    int wanted = 0
    If (mode == 0)
        target.SetActorOwner(LTMN2:SmokeData.Item("actor") As ActorBase)
    ElseIf (mode == 1)
        target.SetActorOwner(player.GetActorBase())
        wanted = 1
    ElseIf (mode == 2)
        target.BlockActivation(true)
    ElseIf (mode == 6)
        source.AddItem(LTMN2:SmokeData.Item(specimen), 1, true)
        int[] ignored = LTMN2:LootMan.ScrapInventoryItemsWithResults(source, destination, settings.ITEM_TYPE_MISC)
    ElseIf (mode == 8)
        wanted = 1
    ElseIf (mode == 9)
        FormList uniqueItems = Game.GetFormFromFile(0x17C668, "Fallout4.esm") As FormList
        caseHealthy = uniqueItems.HasForm(target.GetBaseObject()) && caseHealthy
    ElseIf (mode == 11)
        caseHealthy = target.GetBaseObject().GetName() == "" && caseHealthy
    EndIf
    ExecutePass()
    Observe("received", firstBefore, player.GetItemCount(output), wanted, true)
    float remains = Remaining(target, specimen)
    If (mode == 6)
        remains = source.GetItemCount(LTMN2:SmokeData.Item(specimen))
    EndIf
    Observe("source_remaining", 0.0, remains, 1 - wanted)
    Observe("control", controlBefore, player.GetItemCount(controlItem), 1.0, true)
EndFunction

Function LegendaryCase(string specimen, int mode)
    item = LTMN2:SmokeData.Item(specimen)
    source.AddItem(item, 1, true)
    LTMN2:Config.SetBool("LootingLegendaryOnly", true)
    LTMN2:Config.SetBool("AlwaysLootingExplosives", mode == 3 || mode == 9)
    LTMN2:Config.SetBool("AlwaysLootingClothing", mode == 5)
    If (mode == 1 || mode == 7)
        ObjectMod legendaryMod = Game.GetFormFromFile(0x1E73BD, "Fallout4.esm") As ObjectMod
        If (mode == 7)
            legendaryMod = Game.GetFormFromFile(0x1CF57F, "Fallout4.esm") As ObjectMod
        EndIf
        caseHealthy = source.AttachModToInventoryItem(item, legendaryMod) && caseHealthy
    EndIf
    firstBefore = destination.GetItemCount(item)
    int moved = LTMN2:LootMan.TransferLootableInventoryItems(source, destination, settings.LootableInventoryItemType)
    int wanted = 0
    If (mode == 1 || mode == 3 || mode == 5 || mode == 7 || mode == 9)
        wanted = 1
    EndIf
    Observe("received", firstBefore, destination.GetItemCount(item), wanted, true)
    Observe("source_remaining", 0.0, source.GetItemCount(item), 1 - wanted)
    LTMN2:Config.SetBool("LootingLegendaryOnly", false)
    ControlAfterPositivePhase()
EndFunction

Function SchedulerCase(int mode)
    output = LTMN2:SmokeData.Item("pencil")
    firstBefore = player.GetItemCount(output)
    target = WorldSource("pencil")
    If (mode == 3)
        LTMN2:Config.SetFloat("WorkerInvokeInterval", 5.0)
    EndIf
    float started = Utility.GetCurrentRealTime()
    systemQuest.ResetLootingTimer()
    LTMN2:Config.SetBool("EnableLootMan", mode != 1 && mode != 2)
    If (mode == 3)
        ; Only the setting change can bring the pending five-second tick forward.
        caseHealthy = !Consumed(target) && player.GetItemCount(output) == firstBefore && caseHealthy
        LTMN2:Config.SetFloat("WorkerInvokeInterval", 0.5)
    EndIf
    If (mode == 2)
        ExecutePass()
    EndIf
    Utility.Wait(2.0)
    int wanted = 1
    If (mode == 1)
        wanted = 0
    EndIf
    float elapsed = Utility.GetCurrentRealTime() - started
    If (mode == 3)
        caseHealthy = elapsed < 5.0 && caseHealthy
    EndIf
    Observe("received", firstBefore, player.GetItemCount(output), wanted, true)
    Observe("elapsed", 0.0, elapsed, 1.0, false, 1)
    LTMN2:Config.SetBool("EnableLootMan", false)
    ControlAfterPositivePhase()
EndFunction

Function SpawnPencilAt(float distance)
    ; Create the pencil at its final position so physics cannot snap it back to the player.
    ObjectReference spot = Spawn(Game.GetFormFromFile(0x3B, "Fallout4.esm"), distance)
    If (!spot || spawnedCount >= spawned.Length)
        caseHealthy = false
        Return
    EndIf
    target = spot.PlaceAtMe(output, 1, true, false)
    If (!target)
        caseHealthy = false
        Return
    EndIf
    spawned[spawnedCount] = target
    spawnedCount += 1
    WaitLoaded(target)
    caseHealthy = target.Is3DLoaded() && caseHealthy
EndFunction

Function RangeCase(int mode)
    LTMN2:Config.SetFloat("LootingRange", 1.0)
    output = LTMN2:SmokeData.Item("pencil")
    firstBefore = player.GetItemCount(output)
    float distance = 200.0
    If (mode == 1)
        distance = 32.0
    EndIf
    SpawnPencilAt(distance)
    If (!caseHealthy)
        Return
    EndIf
    caseHealthy = (player.GetDistance(target) > 100.0) == (mode == 0) && caseHealthy
    ; The control is inside the same one-metre range.
    SetupControl()
    controlRef.MoveTo(player, 24.0, 0.0, 0.0)
    ExecutePass()
    Observe("received", firstBefore, player.GetItemCount(output), mode, true)
    Observe("source_remaining", 0.0, Remaining(target, "pencil"), 1 - mode)
    Observe("control", controlBefore, player.GetItemCount(controlItem), 1.0, true)
EndFunction

Function DeliveryCase(int mode)
    receiver = player
    If (mode != 0)
        receiver = settings.LootManWorkshopRef
    EndIf
    output = OutputFor("pencil")
    firstBefore = receiver.GetItemCount(output)
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", mode == 0)
    target = WorldSource("pencil")
    ExecutePass()
    Observe("received", firstBefore, receiver.GetItemCount(output), 1.0, true)
    Observe("source_remaining", 0.0, Remaining(target, "pencil"), 0.0)
    Observe("pending", 0.0, settings.LootManRef.GetItemCount(output), 0.0)
EndFunction

bool Function LocalSourceReady(ObjectReference ref)
    Return ref && !Consumed(ref) && ref.GetParentCell() == player.GetParentCell() && ref.GetDistance(player) < settings.LootingRange * 100.0
EndFunction

bool Function ShipmentReady(Form shipment, bool toPlayer, bool requireUninstallReady = false)
    bool readyForPass = Ready() && shipment && settings.ShipmentItemList && settings.ShipmentItemList.HasForm(shipment)
    readyForPass = readyForPass && !settings.EnableLootMan && !settings.EnableCarryWeightLimit && settings.LootIsDeliverToPlayer == toPlayer
    readyForPass = readyForPass && mcmQuest.IsIdleUtility && !mcmQuest.IsBusyUtility && mcmQuest.IsRunning() && settings.IsRunning() && systemQuest.IsRunning()
    readyForPass = readyForPass && settings.LootManRef.GetItemCount() == 0 && settings.LootManWorkshopRef.GetItemCount() == 0
    If (requireUninstallReady)
        readyForPass = readyForPass && settings.IsNotUninstalled
    EndIf
    Return readyForPass
EndFunction

int[] Function ReadShipmentInventories(Form shipment)
    int[] counts = new int[3]
    counts[0] = player.GetItemCount(shipment)
    counts[1] = settings.LootManRef.GetItemCount(shipment)
    counts[2] = settings.LootManWorkshopRef.GetItemCount(shipment)
    Return counts
EndFunction

Function ObserveShipmentInventories(string prefix, int[] before, int[] after, int playerGain, int workshopGain, string workshopCheck = "workshop")
    Observe(prefix + "player", before[0], after[0], playerGain, true)
    Observe(prefix + "pending", before[1], after[1], 0.0)
    Observe(prefix + workshopCheck, before[2], after[2], workshopGain, true)
    Observe(prefix + "total", before[0] + before[1] + before[2], after[0] + after[1] + after[2], playerGain + workshopGain, true)
EndFunction

Function WaitForShipmentDelivery(Form shipment, int count)
    float until = Utility.GetCurrentRealTime() + 6.0
    While (Utility.GetCurrentRealTime() < until && (settings.LootManWorkshopRef.GetItemCount(shipment) != count || settings.LootManRef.GetItemCount(shipment) != 0))
        Utility.Wait(0.15)
    EndWhile
EndFunction

Function ShipmentCase(int mode)
    Form shipment = LTMN2:SmokeData.Item("shipment")
    bool toPlayer = mode % 2 == 1
    bool fromContainer = mode >= 2
    int count = 1
    ObjectReference shipmentSource
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", toPlayer)
    If (fromContainer)
        count = 3
        shipmentSource = Spawn(LTMN2:SmokeData.Item("container"))
        If (shipmentSource)
            shipmentSource.AddItem(shipment, count, true)
            shipmentSource.EnableNoWait()
        EndIf
    Else
        shipmentSource = WorldSource("shipment")
    EndIf
    Utility.Wait(0.35)
    Observe("ready", 0.0, (ShipmentReady(shipment, toPlayer) && LocalSourceReady(shipmentSource)) As Int, 1.0)
    int sourceBefore = 0
    If (fromContainer && shipmentSource)
        sourceBefore = shipmentSource.GetItemCount(shipment)
    ElseIf (!fromContainer)
        sourceBefore = Remaining(shipmentSource, "shipment") As Int
    EndIf
    Observe("source_seeded", 0.0, sourceBefore, count)
    If (!caseHealthy)
        Return
    EndIf
    int[] before = ReadShipmentInventories(shipment)
    mcmQuest.ExecuteLooting()
    WaitForShipmentDelivery(shipment, count)
    ObserveShipmentInventories("", before, ReadShipmentInventories(shipment), 0, count, "received")
    Utility.Wait(2.0)
    int remaining = Remaining(shipmentSource, "shipment") As Int
    If (fromContainer)
        remaining = shipmentSource.GetItemCount(shipment)
    EndIf
    Observe("source_remaining", sourceBefore, remaining, 0.0)
    ObserveShipmentInventories("delayed_", before, ReadShipmentInventories(shipment), 0, count)
EndFunction

int Function RemainingShipments(ObjectReference[] receipts)
    int count = 0
    int i = 0
    While (i < receipts.Length)
        If (!Consumed(receipts[i]))
            count += 1
        EndIf
        i += 1
    EndWhile
    Return count
EndFunction

bool Function UninstallFlagsSet()
    Return settings.IsUninstalled && settings.IsNotInstalled && settings.IsNotInitialized && !settings.IsInstalled && !settings.IsInitialized && !settings.IsNotUninstalled
EndFunction

bool Function UninstallCompleted()
    If (!settings.LootManLocation || !settings.WorkshopCaravan)
        Return false
    EndIf
    Location[] remainingLinks = settings.LootManLocation.GetAllLinkedLocations(settings.WorkshopCaravan)
    If (remainingLinks.Length > 0)
        Return false
    EndIf
    If (savedAutoLocation && savedAutoLocation.IsLinkedLocation(settings.LootManLocation, settings.WorkshopCaravan))
        Return false
    EndIf
    Return UninstallFlagsSet() && systemQuest.IsStopped() && settings.IsStopped() && mcmQuest.IsStopped()
EndFunction

Function ShipmentBurstCase(bool uninstall)
    Form shipment = LTMN2:SmokeData.Item("shipment")
    ObjectReference[] receipts = new ObjectReference[6]
    int count = receipts.Length
    int i = 0
    While (i < count)
        receipts[i] = WorldSource("shipment", 48.0 + i * 24.0)
        i += 1
    EndWhile
    Utility.Wait(0.35)
    bool readyForPass = ShipmentReady(shipment, true, uninstall) && LTMN2:LootMan.GetLogLevel() <= 2
    i = 0
    While (i < count)
        readyForPass = LocalSourceReady(receipts[i]) && readyForPass
        i += 1
    EndWhile
    Observe("ready", 0.0, readyForPass As Int, 1.0)
    int sourceBefore = RemainingShipments(receipts)
    Observe("source_seeded", 0.0, sourceBefore, count)
    If (!caseHealthy)
        Return
    EndIf
    int[] before = ReadShipmentInventories(shipment)
    string marker = "run=" + token + " suite=" + suite + " case=" + caseId + " item=" + LTMN2:LootMan.GetHexID(shipment) + " count=" + count
    LTMN2:LootMan.LogEvent("smoke", "shipment_pass_begin", marker)
    float started = Utility.GetCurrentRealTime()
    If (uninstall)
        systemQuest.Looting(true)
        mcmQuest.Uninstall()
        int[] immediate = ReadShipmentInventories(shipment)
        int immediateRemaining = RemainingShipments(receipts)
        LTMN2:LootMan.LogEvent("smoke", "shipment_uninstall_returned", marker)
        Observe("immediate_source_remaining", sourceBefore, immediateRemaining, 0.0)
        ObserveShipmentInventories("immediate_", before, immediate, count, 0)
        Observe("immediate_flags", 0.0, UninstallFlagsSet() As Int, 1.0)
    Else
        systemQuest.Looting(true)
        WaitForShipmentDelivery(shipment, count)
        int[] settled = ReadShipmentInventories(shipment)
        LTMN2:LootMan.LogEvent("smoke", "shipment_control_settled", marker)
        Observe("settled_source_remaining", sourceBefore, RemainingShipments(receipts), 0.0)
        ObserveShipmentInventories("settled_", before, settled, 0, count)
    EndIf
    Utility.Wait(2.0)
    int[] delayed = ReadShipmentInventories(shipment)
    int delayedRemaining = RemainingShipments(receipts)
    LTMN2:LootMan.LogEvent("smoke", "shipment_delayed_sample", marker)
    Observe("delayed_source_remaining", sourceBefore, delayedRemaining, 0.0)
    If (uninstall)
        ObserveShipmentInventories("delayed_", before, delayed, count, 0)
        Observe("delayed_stopped", 0.0, UninstallCompleted() As Int, 1.0)
    Else
        ObserveShipmentInventories("delayed_", before, delayed, 0, count)
    EndIf
    Observe("elapsed", 0.0, Utility.GetCurrentRealTime() - started, 0.0, false, 1)
EndFunction

Function LockCase(int mode)
    SetPerk(settings.Locksmith01, false)
    SetPerk(settings.Locksmith02, false)
    SetPerk(settings.Locksmith03, false)
    SetPerk(settings.Locksmith04, false)
    ObjectReference pinSource = player
    If (mode == 7)
        pinSource = settings.LootManWorkshopRef
    EndIf
    If (mode != 1 && mode != 8)
        pinSource.AddItem(settings.BobbyPin, 5, true)
    EndIf
    int level = 1
    int cost = 0
    int wanted = 0
    If (mode == 2 || mode == 7)
        wanted = 1
        cost = 1
    ElseIf (mode == 3 || mode == 4)
        level = 50
        If (mode == 4)
            SetPerk(settings.Locksmith01, true)
            wanted = 1
            cost = 2
        EndIf
    ElseIf (mode == 5)
        level = 100
        SetPerk(settings.Locksmith03, true)
        wanted = 1
        cost = 4
    ElseIf (mode == 6)
        level = 75
        SetPerk(settings.Locksmith02, true)
        wanted = 1
        cost = 3
    ElseIf (mode == 8)
        SetPerk(settings.Locksmith04, true)
        wanted = 1
    ElseIf (mode == 9)
        level = 255
    EndIf
    LTMN2:Config.SetBool("UnlockLockedContainer", mode != 0)
    target = WorldSource("container")
    target.SetLockLevel(level)
    target.Lock(true)
    output = OutputFor("container")
    firstBefore = player.GetItemCount(output)
    int pinsBefore = pinSource.GetItemCount(settings.BobbyPin)
    SetupControl()
    ExecutePass()
    Observe("received", firstBefore, player.GetItemCount(output), wanted, true)
    Observe("locked", 0.0, target.IsLocked() As Int, 1 - wanted)
    ; Chronological inventory readings: consumed pins produce a negative delta.
    Observe("pins_spent", pinsBefore, pinSource.GetItemCount(settings.BobbyPin), -cost, true)
    Observe("control", controlBefore, player.GetItemCount(controlItem), 1.0, true)
EndFunction

Function CapacityCase(int mode)
    bool toPlayer = mode < 6
    int variant = mode % 6
    string specimen = "ingredient"
    If (variant == 3)
        specimen = "ammo"
    ElseIf (variant == 4)
        specimen = "activator"
    EndIf
    receiver = settings.LootManWorkshopRef
    If (toPlayer)
        receiver = player
    EndIf
    output = OutputFor(specimen)
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", toPlayer)
    LTMN2:Config.SetBool("EnableCarryWeightLimit", variant != 5)
    settings.IsOverweight = false
    float weight = receiver.GetInventoryWeight()
    float room = 1.0
    If (variant == 3 || variant == 5)
        room = -1.0
    EndIf
    If (toPlayer)
        ; SetValue changes only the base. Account for any existing modifiers in the limit.
        float desired = weight + room
        player.SetValue(carryAV, player.GetBaseValue(carryAV) + desired - player.GetValue(carryAV))
    Else
        ; Empty workshop prerequisite plus 1-weight fixture makes exact fits integral.
        LTMN2:Config.SetInt("CarryWeight", 1)
        If (variant == 3 || variant == 5)
            settings.LootManWorkshopRef.AddItem(LTMN2:SmokeData.Item("ingredient"), 2, true)
        EndIf
    EndIf
    If (variant == 5)
        If (toPlayer)
            caseHealthy = player.GetInventoryWeight() > player.GetValue(carryAV) && caseHealthy
        Else
            caseHealthy = settings.LootManWorkshopRef.GetInventoryWeight() > settings.CarryWeight && caseHealthy
        EndIf
    EndIf
    firstBefore = receiver.GetItemCount(output)
    If (variant == 0)
        ; Whole stack has weight two and must not be partially admitted to a one-unit budget.
        target = Spawn(LTMN2:SmokeData.Item("container"))
        target.AddItem(output, 2, true)
        target.EnableNoWait()
    Else
        target = WorldSource(specimen)
    EndIf
    If (variant == 2)
        settings.LootManRef.AddItem(LTMN2:SmokeData.Item("ingredient"), 1, true)
    EndIf
    ; Items are looted only once their 3D is loaded.
    WaitLoaded(target)
    ; Direct collection retains pending weight until after the observed capacity decision.
    systemQuest.Looting(true)
    Utility.Wait(0.8)
    int pendingAfter = settings.LootManRef.GetItemCount(output)
    float actualAfter = receiver.GetItemCount(output) + pendingAfter
    int wanted = 0
    If (variant == 1 || variant == 5)
        wanted = 1
    EndIf
    int pendingSeed = 0
    If (variant == 2)
        pendingSeed = 1
    EndIf
    Observe("received", firstBefore + pendingSeed, actualAfter, wanted, true)
    float remains = Remaining(target, specimen)
    If (variant == 0)
        ; Preserve the exact retained whole-stack count in host evidence.
        remains = target.GetItemCount(output)
    EndIf
    If (variant == 0)
        Observe("source_remaining", 0.0, remains, 2.0)
    Else
        Observe("source_remaining", 0.0, remains, 1 - wanted)
    EndIf
    If (variant == 3)
        Observe("unit_weight", 0.0, output.GetWeight(), 0.0)
    EndIf
    LTMN2:Config.SetBool("EnableCarryWeightLimit", false)
    systemQuest.DeliverLootManInventory()
    ControlAfterPositivePhase()
EndFunction

Function WorkshopOverweightSwitchCase()
    Form sample = LTMN2:SmokeData.Item("ingredient")
    ObjectReference pending = settings.LootManRef
    ObjectReference supply = settings.LootManWorkshopRef
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", false)
    LTMN2:Config.SetBool("EnableCarryWeightLimit", true)
    LTMN2:Config.SetInt("CarryWeight", 1)
    ; Keep automatic passes outside the measured window. Update needs EnableLootMan.
    LTMN2:Config.SetFloat("WorkerInvokeInterval", 30.0)
    supply.AddItem(sample, 2, true)
    Observe("overweight_before", 0.0, settings.IsOverweight As Int, 0.0)
    Observe("workshop_excess", 0.0, supply.GetInventoryWeight() - settings.CarryWeight, 1.0)
    LTMN2:Config.SetBool("EnableLootMan", true)
    systemQuest.Update()
    LTMN2:Config.SetBool("EnableLootMan", false)
    Observe("overweight_after_update", 0.0, settings.IsOverweight As Int, 1.0)

    ObjectReference sampleSource = WorldSource("ingredient")
    Utility.Wait(0.35)
    Observe("source_ready", 0.0, LocalSourceReady(sampleSource) As Int, 1.0)
    If (!caseHealthy)
        Return
    EndIf
    int playerBefore = player.GetItemCount(sample)
    int workshopBefore = supply.GetItemCount(sample)
    Observe("pending_before", 0.0, pending.GetItemCount(), 0.0)
    float started = Utility.GetCurrentRealTime()
    systemQuest.Looting(true)
    Utility.Wait(0.8)
    Observe("blocked_remaining", 0.0, Remaining(sampleSource, "ingredient"), 1.0)
    Observe("blocked_player", playerBefore, player.GetItemCount(sample), 0.0, true)
    Observe("blocked_workshop", workshopBefore, supply.GetItemCount(sample), 0.0, true)
    Observe("blocked_pending", 0.0, pending.GetItemCount(), 0.0)

    float room = player.GetValue(carryAV) - player.GetInventoryWeight() - pending.GetInventoryWeight()
    player.SetValue(carryAV, player.GetBaseValue(carryAV) + 5.0 - room)
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", true)
    Observe("player_mode_limit", 0.0, (settings.LootIsDeliverToPlayer && settings.EnableCarryWeightLimit) As Int, 1.0)
    Observe("player_room", 0.0, player.GetValue(carryAV) - player.GetInventoryWeight() - pending.GetInventoryWeight(), 1.0, false, 1)
    systemQuest.Looting(true)
    Utility.Wait(0.35)
    Observe("collected_pending", 0.0, pending.GetItemCount(sample), 1.0)
    systemQuest.DeliverLootManInventory()
    Utility.Wait(0.2)
    Observe("released_remaining", 0.0, Remaining(sampleSource, "ingredient"), 0.0)
    Observe("released_player", playerBefore, player.GetItemCount(sample), 1.0, true)
    Observe("released_workshop", workshopBefore, supply.GetItemCount(sample), 0.0, true)
    Observe("released_pending", 0.0, pending.GetItemCount(), 0.0)
    Observe("workshop_excess_after", 0.0, supply.GetInventoryWeight() - settings.CarryWeight, 1.0)
    Observe("elapsed", 0.0, Utility.GetCurrentRealTime() - started, 0.0, false, 1)
EndFunction

Function AutomaticMixedRound(string prefix)
    Form pencil = LTMN2:SmokeData.Item("pencil")
    Form water = LTMN2:SmokeData.Item("water")
    Form ingredientItem = LTMN2:SmokeData.Item("ingredient")
    Form armorItem = LTMN2:SmokeData.Item("armor")
    ObjectReference looseOne = WorldSource("pencil", 48.0)
    ObjectReference looseTwo = WorldSource("pencil", 72.0)
    ObjectReference looseThree = WorldSource("pencil", 96.0)
    ObjectReference keptArmor = WorldSource("armor", 120.0)
    ObjectReference chestOne = Spawn(LTMN2:SmokeData.Item("container"), 144.0)
    ObjectReference chestTwo = Spawn(LTMN2:SmokeData.Item("container"), 168.0)
    ObjectReference corpse = WorldSource("actor", 192.0)
    If (!chestOne || !chestTwo || !corpse)
        caseHealthy = false
        Return
    EndIf
    chestOne.AddItem(water, 2, true)
    chestOne.AddItem(armorItem, 1, true)
    chestTwo.AddItem(water, 2, true)
    chestOne.EnableNoWait()
    chestTwo.EnableNoWait()
    corpse.RemoveAllItems(quarantine, true)
    corpse.AddItem(ingredientItem, 2, true)

    Utility.Wait(0.35)
    bool readyForPass = LocalSourceReady(looseOne) && LocalSourceReady(looseTwo) && LocalSourceReady(looseThree) && LocalSourceReady(keptArmor)
    Actor deadActor = corpse As Actor
    readyForPass = readyForPass && LocalSourceReady(chestOne) && LocalSourceReady(chestTwo) && LocalSourceReady(corpse) && deadActor.IsDead()
    readyForPass = readyForPass && !settings.EnableLootMan && !settings.EnableObjectLootingOfARMO && !settings.EnableInventoryLootingOfARMO
    readyForPass = readyForPass && settings.LootManRef.GetItemCount() == 0 && settings.LootManWorkshopRef.GetItemCount() == 0
    Observe(prefix + "ready", 0.0, readyForPass As Int, 1.0)
    Observe(prefix + "first_chest_seeded", 0.0, chestOne.GetItemCount(water), 2.0)
    Observe(prefix + "chest_armor_seeded", 0.0, chestOne.GetItemCount(armorItem), 1.0)
    Observe(prefix + "second_chest_seeded", 0.0, chestTwo.GetItemCount(water), 2.0)
    Observe(prefix + "corpse_seeded", 0.0, corpse.GetItemCount(ingredientItem), 2.0)
    If (!caseHealthy)
        Return
    EndIf

    int pencilBefore = player.GetItemCount(pencil)
    int waterBefore = player.GetItemCount(water)
    int ingredientBefore = player.GetItemCount(ingredientItem)
    int armorBefore = player.GetItemCount(armorItem)
    float started = Utility.GetCurrentRealTime()
    LTMN2:Config.SetBool("EnableLootMan", true)
    systemQuest.ResetLootingTimer()
    Utility.Wait(4.0)
    LTMN2:Config.SetBool("EnableLootMan", false)
    Observe(prefix + "elapsed", 0.0, Utility.GetCurrentRealTime() - started, 0.0, false, 1)
    Observe(prefix + "pencils", pencilBefore, player.GetItemCount(pencil), 3.0, true)
    Observe(prefix + "water", waterBefore, player.GetItemCount(water), 4.0, true)
    Observe(prefix + "ingredients", ingredientBefore, player.GetItemCount(ingredientItem), 2.0, true)
    Observe(prefix + "armor", armorBefore, player.GetItemCount(armorItem), 0.0, true)
    Observe(prefix + "loose_remaining", 0.0, Remaining(looseOne, "pencil") + Remaining(looseTwo, "pencil") + Remaining(looseThree, "pencil"), 0.0)
    Observe(prefix + "first_chest_remaining", 0.0, chestOne.GetItemCount(water), 0.0)
    Observe(prefix + "chest_armor_remaining", 0.0, chestOne.GetItemCount(armorItem), 1.0)
    Observe(prefix + "second_chest_remaining", 0.0, chestTwo.GetItemCount(water), 0.0)
    Observe(prefix + "corpse_remaining", 0.0, corpse.GetItemCount(ingredientItem), 0.0)
    Observe(prefix + "armor_remaining", 0.0, Remaining(keptArmor, "armor"), 1.0)
    Observe(prefix + "pending", 0.0, settings.LootManRef.GetItemCount(), 0.0)
    Observe(prefix + "workshop", 0.0, settings.LootManWorkshopRef.GetItemCount(), 0.0)
EndFunction

Function AutomaticMixedCase()
    PutBool("EnableObjectLootingOfARMO", false)
    PutBool("EnableInventoryLootingOfARMO", false)
    AutomaticMixedRound("first_")
    If (caseHealthy)
        AutomaticMixedRound("second_")
    EndIf
EndFunction

int[] Function NativePass()
    Return LTMN2:LootMan.LootNearbyEnabledReferences(player, settings.LootManRef, settings.ActivatorRef, settings.LootManWorkshopRef, systemQuest.GetEnabledLootingFormTypeMask(), settings.LootableInventoryItemType, false, false, true, settings.BobbyPin, settings.Locksmith01, settings.Locksmith02, settings.Locksmith03, settings.Locksmith04)
EndFunction

Function BudgetCase(int mode)
    string specimen = LTMN2:SmokeData.Specimen(currentCase)
    output = OutputFor(specimen)
    firstBefore = player.GetItemCount(output)
    int total = 3
    If (mode == 4)
        total = 64
    EndIf
    int i = 0
    While (i < total)
        ObjectReference budgetSource = WorldSource(specimen, 48.0 + (i % 8) * 16.0)
        If (mode == 4)
            int j = 0
            While (j < 22)
                Form extraItem = LTMN2:SmokeData.Item(LTMN2:SmokeData.SpecimenName(j))
                If (extraItem != output)
                    budgetSource.AddItem(extraItem, 1, true)
                EndIf
                j += 1
            EndWhile
        EndIf
        i += 1
    EndWhile
    If (mode == 0)
        LTMN2:Config.SetInt("MaxLootableObjectsPerPass", 1)
    ElseIf (mode == 1)
        LTMN2:Config.SetInt("MaxContainersPerPass", 1)
    ElseIf (mode == 2)
        LTMN2:Config.SetInt("MaxActorsPerPass", 1)
    ElseIf (mode == 3)
        LTMN2:Config.SetInt("MaxActivationRefsPerPass", 1)
    ElseIf (mode == 4)
        LTMN2:Config.SetBool("UseLootingTimeBudget", true)
        LTMN2:Config.SetFloat("LootingTimeBudgetMs", 0.1)
    EndIf
    Utility.Wait(0.4)
    int[] result = NativePass()
    Utility.Wait(0.8)
    systemQuest.DeliverLootManInventory()
    int firstCount = player.GetItemCount(output) - firstBefore As Int
    int bounded = 0
    If (result.Length >= 18)
        If (mode == 0)
            bounded = (result[0] == 1 && result[3] == 1) As Int
        ElseIf (mode > 0 && mode < 4)
            bounded = (result[0] == 1) As Int
        ElseIf (mode == 4)
            bounded = (result[0] >= 1 && result[0] <= total && result[4] == 1) As Int
        Else
            bounded = (result[0] == 3 && result[3] == 0 && result[4] == 0) As Int
        EndIf
    EndIf
    If (mode == 4)
        Observe("first_count", 0.0, firstCount, 1.0, false, 1)
        Observe("time_hit", 0.0, result[4], 1.0)
    ElseIf (mode == 5)
        Observe("first_count", 0.0, firstCount, 3.0)
    Else
        Observe("first_count", 0.0, firstCount, 1.0)
    EndIf
    Observe("bounded", 0.0, bounded, 1.0)
    LTMN2:Config.SetBool("UseLootingTimeBudget", false)
    LTMN2:Config.SetInt("MaxLootableObjectsPerPass", 64)
    LTMN2:Config.SetInt("MaxContainersPerPass", 64)
    LTMN2:Config.SetInt("MaxActorsPerPass", 64)
    LTMN2:Config.SetInt("MaxActivationRefsPerPass", 64)
    i = 0
    While (i < 10 && player.GetItemCount(output) - firstBefore < total)
        ExecutePass()
        i += 1
    EndWhile
    Observe("completed", firstBefore, player.GetItemCount(output), total, true)
EndFunction

Function FillStressInventory(ObjectReference inventory)
    int formCount = LTMN2:SmokeData.StressItemCount()
    int i = 0
    While (i < formCount)
        Form pencil = LTMN2:SmokeData.StressItem(i)
        If (!pencil)
            caseHealthy = false
            Return
        EndIf
        inventory.AddItem(pencil, 1, true)
        i += 1
    EndWhile
EndFunction

int Function StressFormsWithCount(ObjectReference inventory, int count)
    int matchingForms = 0
    int i = 0
    int formCount = LTMN2:SmokeData.StressItemCount()
    While (i < formCount)
        Form pencil = LTMN2:SmokeData.StressItem(i)
        If (pencil && inventory.GetItemCount(pencil) == count)
            matchingForms += 1
        EndIf
        i += 1
    EndWhile
    Return matchingForms
EndFunction

Function StressDeliveryCase()
    ObjectReference pending = settings.LootManRef
    ObjectReference delivered = settings.LootManWorkshopRef
    int formCount = LTMN2:SmokeData.StressItemCount()
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", false)
    FillStressInventory(pending)
    Observe("source_total", 0.0, pending.GetItemCount(), formCount)
    Observe("source_forms", 0.0, StressFormsWithCount(pending, 1), formCount)
    int before = delivered.GetItemCount()
    Observe("destination_empty", 0.0, before, 0.0)
    If (!caseHealthy)
        Return
    EndIf
    float started = Utility.GetCurrentRealTime()
    systemQuest.DeliverLootManInventory()
    float elapsedMs = (Utility.GetCurrentRealTime() - started) * 1000.0
    Observe("elapsed_ms", 0.0, elapsedMs, 0.0, false, 1)
    Observe("source_remaining", 0.0, pending.GetItemCount(), 0.0)
    Observe("received", before, delivered.GetItemCount(), formCount, true)
    Observe("received_forms", 0.0, StressFormsWithCount(delivered, 1), formCount)
EndFunction

Function StressScrapCase()
    ObjectReference inventory = settings.LootManWorkshopRef
    Form lead = Game.GetFormFromFile(0xAEC63, "Fallout4.esm")
    Form wood = Game.GetFormFromFile(0x731A3, "Fallout4.esm")
    int formCount = LTMN2:SmokeData.StressItemCount()
    FillStressInventory(inventory)
    Observe("source_total", 0.0, inventory.GetItemCount(), formCount)
    Observe("source_forms", 0.0, StressFormsWithCount(inventory, 1), formCount)
    If (!caseHealthy || !lead || !wood)
        caseHealthy = false
        Return
    EndIf
    int leadBefore = inventory.GetItemCount(lead)
    int woodBefore = inventory.GetItemCount(wood)
    mcmQuest.ScrapItemsFrom = mcmQuest.INVENTORY_LOOTMAN
    mcmQuest.ScrapItemsType = mcmQuest.SCRAP_ITEM_ALL
    float started = Utility.GetCurrentRealTime()
    mcmQuest.ScrapItems()
    WaitUtility()
    float elapsedMs = (Utility.GetCurrentRealTime() - started) * 1000.0
    Observe("elapsed_ms", 0.0, elapsedMs, 0.0, false, 1)
    Observe("removed_forms", 0.0, StressFormsWithCount(inventory, 0), formCount)
    Observe("output_total", 0.0, inventory.GetItemCount(), formCount * 2)
    Observe("lead", leadBefore, inventory.GetItemCount(lead), formCount, true)
    Observe("wood", woodBefore, inventory.GetItemCount(wood), formCount, true)
    Observe("busy_started", 0.0, utilityStarted As Int, 1.0)
    Observe("idle_after", 0.0, utilityFinished As Int, 1.0)
EndFunction

Function StressScanCase()
    ; Keep MISC enabled in the inventory mask so the precheck visits each
    ; pencil before its disabled Other subtype rejects it.
    PutBool("EnableMISCItemOther", false)
    LTMN2:Config.SetFloat("LootingTimeBudgetMs", 0.1)
    LTMN2:Config.SetBool("UseLootingTimeBudget", true)
    int formCount = LTMN2:SmokeData.StressItemCount()
    Form boxBase = LTMN2:SmokeData.Item("container")
    Form pickupItem = LTMN2:SmokeData.Item("key")
    If (!boxBase || !pickupItem)
        caseHealthy = false
        Return
    EndIf
    int playerBefore = player.GetItemCount(pickupItem)
    ObjectReference nearBox = Spawn(boxBase, 48.0)
    ObjectReference secondBox = Spawn(boxBase, 112.0)
    ObjectReference pickup = WorldSource("key", 208.0)
    If (!nearBox || !secondBox || !pickup)
        caseHealthy = false
        Return
    EndIf
    FillStressInventory(nearBox)
    FillStressInventory(secondBox)
    nearBox.EnableNoWait()
    secondBox.EnableNoWait()
    Utility.Wait(0.4)

    Cell room = player.GetParentCell()
    float nearDistance = player.GetDistance(nearBox)
    float secondDistance = player.GetDistance(secondBox)
    float pickupDistance = player.GetDistance(pickup)
    bool boxesReady = !Consumed(nearBox) && !Consumed(secondBox) && !nearBox.IsLocked() && !secondBox.IsLocked()
    boxesReady = boxesReady && nearBox.GetParentCell() == room && secondBox.GetParentCell() == room && pickup.GetParentCell() == room
    boxesReady = boxesReady && nearDistance > 0.0 && nearDistance < secondDistance && secondDistance < pickupDistance && pickupDistance < settings.LootingRange * 100.0
    bool filtersReady = settings.EnableObjectLootingOfCONT && settings.EnableObjectLootingOfKEYM && settings.EnableInventoryLootingOfMISC && !settings.EnableMISCItemOther
    Observe("boxes_ready", 0.0, boxesReady As Int, 1.0)
    Observe("filters_ready", 0.0, filtersReady As Int, 1.0)
    Observe("near_total_before", 0.0, nearBox.GetItemCount(), formCount)
    Observe("near_forms_before", 0.0, StressFormsWithCount(nearBox, 1), formCount)
    Observe("second_total_before", 0.0, secondBox.GetItemCount(), formCount)
    Observe("second_forms_before", 0.0, StressFormsWithCount(secondBox, 1), formCount)
    Observe("control_consumed_before", 0.0, Consumed(pickup) As Int, 0.0)
    Observe("control_received_before", playerBefore, player.GetItemCount(pickupItem), 0.0, true)
    Observe("pending_before", 0.0, settings.LootManRef.GetItemCount(), 0.0)
    If (!caseHealthy)
        Return
    EndIf

    int timeoutsBeforeControl = 0
    float previousStart = 0.0
    int passNumber = 1
    While (passNumber <= 5)
        string prefix = "pass_" + passNumber + "_"
        Observe(prefix + "budget_enabled", 0.0, (settings.UseLootingTimeBudget && !settings.EnableLootMan) As Int, 1.0)
        Observe(prefix + "budget_ms", 0.0, settings.LootingTimeBudgetMs, 0.1)
        If (!caseHealthy)
            Return
        EndIf
        If (passNumber > 1)
            float waitFor = previousStart + 10.0 - Utility.GetCurrentRealTime()
            While (waitFor > 0.0)
                Utility.Wait(waitFor)
                waitFor = previousStart + 10.0 - Utility.GetCurrentRealTime()
            EndWhile
        EndIf
        float started = Utility.GetCurrentRealTime()
        int[] result = NativePass()
        float elapsedMs = (Utility.GetCurrentRealTime() - started) * 1000.0
        If (result.Length != 18)
            caseHealthy = false
            Return
        EndIf
        If (passNumber > 1)
            float interval = started - previousStart
            caseHealthy = interval >= 10.0 && caseHealthy
            Observe(prefix + "interval_seconds", 0.0, interval, 14.99, false, -1)
        EndIf
        previousStart = started
        int timeHit = result[4]
        systemQuest.DeliverLootManInventory()
        int received = player.GetItemCount(pickupItem) - playerBefore
        bool pickupConsumed = Consumed(pickup)
        If (timeHit == 1 && received == 0 && !pickupConsumed)
            timeoutsBeforeControl += 1
        EndIf
        caseHealthy = timeHit >= 0 && received >= 0 && (pickupConsumed == (received == 1)) && caseHealthy
        caseHealthy = !Consumed(nearBox) && !Consumed(secondBox) && caseHealthy
        Observe(prefix + "elapsed_ms", 0.0, elapsedMs, 0.0, false, 1)
        Observe(prefix + "candidates", 0.0, result[5], 2.0, false, 1)
        Observe(prefix + "time_hit", 0.0, timeHit, 1.0, false, -1)
        Observe(prefix + "control_received", 0.0, received, 1.0, false, -1)
        Observe(prefix + "near_total", 0.0, nearBox.GetItemCount(), formCount)
        Observe(prefix + "second_total", 0.0, secondBox.GetItemCount(), formCount)
        passNumber += 1
    EndWhile
    Observe("timeouts_before_control", 0.0, timeoutsBeforeControl, 1.0, false, 1)
    Observe("control_received", playerBefore, player.GetItemCount(pickupItem), 1.0, true)
    Observe("control_consumed", 0.0, Consumed(pickup) As Int, 1.0)
    Observe("near_forms_after", 0.0, StressFormsWithCount(nearBox, 1), formCount)
    Observe("second_forms_after", 0.0, StressFormsWithCount(secondBox, 1), formCount)
    Observe("pending_after", 0.0, settings.LootManRef.GetItemCount(), 0.0)
EndFunction

Function MoveCase(string specimen, int mode)
    item = LTMN2:SmokeData.Item(specimen)
    If (mode == 5)
        ; The game marks only items that an object modification refers to as loose mods.
        item = Game.GetFormFromFile(0x1A8A44, "Fallout4.esm")
    EndIf
    Form otherItem = LTMN2:SmokeData.Item("key")
    If (mode == 8)
        otherItem = LTMN2:SmokeData.Item("pencil")
    EndIf
    settings.LootManWorkshopRef.AddItem(item, 1, true)
    If (mode != 0)
        settings.LootManWorkshopRef.AddItem(otherItem, 1, true)
    EndIf
    firstBefore = player.GetItemCount(item)
    mcmQuest.MoveItemsFrom = mcmQuest.INVENTORY_LOOTMAN
    mcmQuest.MoveItemsTo = mcmQuest.INVENTORY_PLAYER
    mcmQuest.MoveItemsType = mode
    mcmQuest.MoveItems()
    WaitUtility()
    Observe("received", firstBefore, player.GetItemCount(item), 1.0, true)
    Observe("source_remaining", 0.0, settings.LootManWorkshopRef.GetItemCount(item), 0.0)
    If (mode == 0)
        ; ALL is controlled with one input; the unrelated inventory is a separate isolated container.
        source.AddItem(otherItem, 1, true)
        Observe("other_retained", 0.0, source.GetItemCount(otherItem), 1.0)
    Else
        Observe("other_retained", 0.0, settings.LootManWorkshopRef.GetItemCount(otherItem), 1.0)
    EndIf
    Observe("busy_started", 0.0, utilityStarted As Int, 1.0)
    Observe("idle_after", 0.0, utilityFinished As Int, 1.0)
EndFunction

Function WaitUtility()
    utilityStarted = mcmQuest.IsBusyUtility && !mcmQuest.IsIdleUtility
    float until = Utility.GetCurrentRealTime() + 20.0
    While (mcmQuest.IsBusyUtility && Utility.GetCurrentRealTime() < until)
        Utility.Wait(0.1)
    EndWhile
    utilityFinished = mcmQuest.IsIdleUtility && !mcmQuest.IsBusyUtility
    caseHealthy = utilityStarted && utilityFinished && caseHealthy
EndFunction

Function UtilityScrapCase(int mode)
    Form steel = Game.GetFormFromFile(0x731A4, "Fallout4.esm")
    Form lead = Game.GetFormFromFile(0xAEC63, "Fallout4.esm")
    Form wood = Game.GetFormFromFile(0x731A3, "Fallout4.esm")
    ObjectReference inventory = settings.LootManWorkshopRef
    If (mode == 0)
        inventory.AddItem(LTMN2:SmokeData.Item("scrap_weapon"), 1, true)
        inventory.AddItem(LTMN2:SmokeData.Item("scrap_armor"), 1, true)
        inventory.AddItem(LTMN2:SmokeData.Item("pencil"), 2, true)
    ElseIf (mode == 1)
        inventory.AddItem(LTMN2:SmokeData.Item("scrap_weapon"), 2, true)
    ElseIf (mode == 2)
        inventory.AddItem(LTMN2:SmokeData.Item("scrap_armor"), 2, true)
    Else
        inventory.AddItem(LTMN2:SmokeData.Item("pencil"), 2, true)
    EndIf
    int steelBefore = inventory.GetItemCount(steel)
    int leadBefore = inventory.GetItemCount(lead)
    int woodBefore = inventory.GetItemCount(wood)
    mcmQuest.ScrapItemsFrom = mcmQuest.INVENTORY_LOOTMAN
    mcmQuest.ScrapItemsType = mode
    mcmQuest.ScrapItems()
    WaitUtility()
    int remains = inventory.GetItemCount(LTMN2:SmokeData.Item("scrap_weapon")) + inventory.GetItemCount(LTMN2:SmokeData.Item("scrap_armor")) + inventory.GetItemCount(LTMN2:SmokeData.Item("pencil"))
    int expectedSteel = 4
    int expectedJunk = 0
    If (mode == 3)
        expectedSteel = 0
    EndIf
    If (mode == 0 || mode == 3)
        expectedJunk = 2
    EndIf
    Observe("source_remaining", 0.0, remains, 0.0)
    Observe("steel", steelBefore, inventory.GetItemCount(steel), expectedSteel, true)
    Observe("lead", leadBefore, inventory.GetItemCount(lead), expectedJunk, true)
    Observe("wood", woodBefore, inventory.GetItemCount(wood), expectedJunk, true)
    Observe("busy_started", 0.0, utilityStarted As Int, 1.0)
    Observe("idle_after", 0.0, utilityFinished As Int, 1.0)
EndFunction

bool Function OnlyFixtureKeys(ObjectReference inventory, Form fixtureKey)
    Form[] items = inventory.GetInventoryItems()
    int i = 0
    While (i < items.Length)
        If ((items[i] As Key) && items[i] != fixtureKey)
            Return false
        EndIf
        i += 1
    EndWhile
    Return true
EndFunction

Function WorkshopRouteCase(int mode)
    item = LTMN2:SmokeData.Item("key")
    If (!OnlyFixtureKeys(player, item) || !OnlyFixtureKeys(workshop, item))
        caseHealthy = false
        Return
    EndIf
    int fromIndex = 0
    int toIndex = 1
    If (mode == 1)
        fromIndex = 1
        toIndex = 0
    ElseIf (mode == 2)
        toIndex = 2
    ElseIf (mode == 3)
        fromIndex = 2
        toIndex = 0
    ElseIf (mode == 4)
        fromIndex = 1
        toIndex = 2
    ElseIf (mode == 5)
        fromIndex = 2
    EndIf
    ObjectReference fromInventory = mcmQuest.GetTargetInventory(fromIndex)
    ObjectReference toInventory = mcmQuest.GetTargetInventory(toIndex)
    If (!fromInventory || !toInventory || fromInventory.GetItemCount(item) != 0)
        caseHealthy = false
        Return
    EndIf
    firstBefore = toInventory.GetItemCount(item)
    fromInventory.AddItem(item, 1, true)
    mcmQuest.MoveItemsFrom = fromIndex
    mcmQuest.MoveItemsTo = toIndex
    mcmQuest.MoveItemsType = mcmQuest.MOVE_ITEM_KEY
    mcmQuest.MoveItems()
    WaitUtility()
    Observe("received", firstBefore, toInventory.GetItemCount(item), 1.0, true)
    Observe("source_remaining", 0.0, fromInventory.GetItemCount(item), 0.0)
    Observe("busy_started", 0.0, utilityStarted As Int, 1.0)
    Observe("idle_after", 0.0, utilityFinished As Int, 1.0)
    toInventory.RemoveItem(item, 1, true, quarantine)
EndFunction

Function TransferCase(int mode)
    item = LTMN2:SmokeData.Item("pencil")
    source.AddItem(item, 2, true)
    firstBefore = destination.GetItemCount(item)
    int wanted = 0
    If (mode == 0)
        LTMN2:LootMan.MoveInventoryItems(source, source, settings.ITEM_TYPE_ALL)
    ElseIf (mode == 1)
        LTMN2:LootMan.MoveInventoryItems(none, destination, settings.ITEM_TYPE_ALL)
    ElseIf (mode == 2)
        LTMN2:LootMan.MoveInventoryItems(source, none, settings.ITEM_TYPE_ALL)
    ElseIf (mode == 3)
        Form excluded = LTMN2:SmokeData.Item("excluded")
        source.RemoveAllItems(quarantine, true)
        source.AddItem(item, 1, true)
        source.AddItem(excluded, 1, true)
        FormList excludedForms = Game.GetFormFromFile(0x808, "LootMan-Smoke.esp") As FormList
        LTMN2:LootMan.TransferInventoryItems(source, destination, settings.ITEM_TYPE_ALL, -1, settings.ObjectTypeLooseMod, true, excludedForms)
        wanted = 1
    ElseIf (mode == 4)
        LTMN2:LootMan.MoveInventoryItem(source, destination, item, 1)
        wanted = 1
    Else
        source.RemoveAllItems(quarantine, true)
        item = LTMN2:SmokeData.Item("weapon")
        If (player.GetItemCount(item) != 0)
            ; Prior fixture outputs are quarantined before testing stack protection.
            player.RemoveItem(item, player.GetItemCount(item), true, quarantine)
        EndIf
        player.AddItem(item, 1, true)
        firstBefore = destination.GetItemCount(item)
        If (mode == 5)
            player.EquipItem(item, false, true)
            float until = Utility.GetCurrentRealTime() + 3.0
            While (!player.IsEquipped(item) && Utility.GetCurrentRealTime() < until)
                Utility.Wait(0.05)
            EndWhile
            caseHealthy = player.IsEquipped(item) && caseHealthy
        Else
            player.MarkItemAsFavorite(item)
        EndIf
        LTMN2:LootMan.MoveInventoryItem(player, destination, item)
    EndIf
    Observe("received", firstBefore, destination.GetItemCount(item), wanted, true)
    int retained
    If (mode == 3)
        retained = source.GetItemCount(LTMN2:SmokeData.Item("excluded"))
    ElseIf (mode >= 5)
        retained = player.GetItemCount(item)
        player.RemoveItem(item, player.GetItemCount(item), true, quarantine)
    ElseIf (mode < 3)
        retained = (source.GetItemCount(item) == 2) As Int
    Else
        retained = source.GetItemCount(item)
    EndIf
    Observe("retained", 0.0, retained, 1.0)
EndFunction

int Function ResultCount(int[] results, Form material)
    int i = 0
    int count = 0
    While (i + 1 < results.Length)
        If (results[i] == material.GetFormID())
            count += results[i + 1]
        EndIf
        i += 2
    EndWhile
    Return count
EndFunction

Function ScrapCase(int mode)
    Form steel = Game.GetFormFromFile(0x731A4, "Fallout4.esm")
    Form lead = Game.GetFormFromFile(0xAEC63, "Fallout4.esm")
    Form wood = Game.GetFormFromFile(0x731A3, "Fallout4.esm")
    Form weaponItem = LTMN2:SmokeData.Item("scrap_weapon")
    Form armorItem = LTMN2:SmokeData.Item("scrap_armor")
    Form junkItem = LTMN2:SmokeData.Item("pencil")
    int filter = settings.ITEM_TYPE_MISC + settings.ITEM_TYPE_WEAP + settings.ITEM_TYPE_ARMO
    If (mode == 0)
        source.AddItem(weaponItem, 1, true)
        source.AddItem(armorItem, 1, true)
        source.AddItem(junkItem, 2, true)
    ElseIf (mode == 1)
        source.AddItem(weaponItem, 2, true)
        filter = settings.ITEM_TYPE_WEAP
    ElseIf (mode == 2)
        source.AddItem(armorItem, 2, true)
        filter = settings.ITEM_TYPE_ARMO
    Else
        source.AddItem(junkItem, 2, true)
        filter = settings.ITEM_TYPE_MISC
    EndIf
    int steelBefore = destination.GetItemCount(steel)
    int leadBefore = destination.GetItemCount(lead)
    int woodBefore = destination.GetItemCount(wood)
    int[] result = LTMN2:LootMan.ScrapInventoryItemsWithResults(source, destination, filter)
    int steelAfter = destination.GetItemCount(steel)
    int leadAfter = destination.GetItemCount(lead)
    int woodAfter = destination.GetItemCount(wood)
    int expectedSteel = 4
    int expectedJunk = 0
    If (mode == 3)
        expectedSteel = 0
    EndIf
    If (mode == 0 || mode == 3)
        expectedJunk = 2
    EndIf
    Observe("source_remaining", 0.0, source.GetItemCount(), 0.0)
    Observe("steel", steelBefore, steelAfter, expectedSteel, true)
    Observe("lead", leadBefore, leadAfter, expectedJunk, true)
    Observe("wood", woodBefore, woodAfter, expectedJunk, true)
    ; Expected components come from authored recipes/CVPA, independently of the returned pairs.
    bool matches = result.Length % 2 == 0 && ResultCount(result, steel) == expectedSteel && ResultCount(result, lead) == expectedJunk && ResultCount(result, wood) == expectedJunk
    int i = 0
    While (i + 1 < result.Length)
        matches = (result[i] == steel.GetFormID() || result[i] == lead.GetFormID() || result[i] == wood.GetFormID()) && matches
        i += 2
    EndWhile
    Observe("oracle_matches", 0.0, matches As Int, 1.0)
EndFunction

Function ConfigCase(int mode, string specimen)
    int verified = 0
    int i = 0
    If (mode == 0 || mode == 1)
        While (i < LTMN2:SmokeData.BoolCount())
            string name = LTMN2:SmokeData.BoolName(i)
            bool packed = settings.IsPackedSubtypeSetting(name)
            If ((mode == 0 && !packed) || (mode == 1 && packed))
                bool original = LTMN2:Config.ReadBool(settings, name)
                PutBool(name, !original)
                bool changed = LTMN2:Config.ReadBool(settings, name) == !original
                PutBool(name, original)
                If (changed && LTMN2:Config.ReadBool(settings, name) == original)
                    verified += 1
                EndIf
            EndIf
            i += 1
        EndWhile
        If (mode == 0)
            verified = (verified == 27) As Int
        Else
            verified = (verified == 23) As Int
        EndIf
    ElseIf (mode == 2)
        int inventoryMask = settings.LootableInventoryItemType
        int alchMask = settings.LootableALCHItemType
        int bookMask = settings.LootableBOOKItemType
        int miscMask = settings.LootableMISCItemType
        int weapMask = settings.LootableWEAPItemType
        mcmQuest.ApplySettingSideEffects("EnableInventoryLootingOfMISC")
        mcmQuest.ApplySettingSideEffects("EnableInventoryLootingOfMISC")
        verified = (settings.LootableInventoryItemType == inventoryMask && settings.LootableALCHItemType == alchMask && settings.LootableBOOKItemType == bookMask && settings.LootableMISCItemType == miscMask && settings.LootableWEAPItemType == weapMask) As Int
    ElseIf (mode == 3)
        While (i < LTMN2:SmokeData.FloatCount())
            string name = LTMN2:SmokeData.FloatName(i)
            float original = LTMN2:Config.ReadFloat(settings, name)
            LTMN2:Config.SetFloat(name, 2.5)
            bool changed = LTMN2:Config.ReadFloat(settings, name) == 2.5
            LTMN2:Config.SetFloat(name, original)
            If (changed && LTMN2:Config.ReadFloat(settings, name) == original)
                verified += 1
            EndIf
            i += 1
        EndWhile
        verified = (verified == LTMN2:SmokeData.FloatCount()) As Int
    ElseIf (mode == 4)
        While (i < LTMN2:SmokeData.IntCount())
            string name = LTMN2:SmokeData.IntName(i)
            int original = LTMN2:Config.ReadInt(settings, name)
            LTMN2:Config.SetInt(name, 3)
            bool changed = LTMN2:Config.ReadInt(settings, name) == 3
            LTMN2:Config.SetInt(name, original)
            If (changed && LTMN2:Config.ReadInt(settings, name) == original)
                verified += 1
            EndIf
            i += 1
        EndWhile
        verified = (verified == LTMN2:SmokeData.IntCount()) As Int
    ElseIf (mode == 5)
        LTMN2:Config.SetFloat("LootingRange", 5.0)
        float low = LTMN2:Config.AdjustFloat("LootingRange", -100.0, 1.0, 10.0)
        float high = LTMN2:Config.AdjustFloat("LootingRange", 100.0, 1.0, 10.0)
        verified = (low == 1.0 && high == 10.0 && settings.LootingRange == 10.0) As Int
    ElseIf (mode == 6)
        LTMN2:Config.SetInt("CarryWeight", 5)
        int low = LTMN2:Config.AdjustInt("CarryWeight", -100, 1, 10)
        int high = LTMN2:Config.AdjustInt("CarryWeight", 100, 1, 10)
        verified = (low == 1 && high == 10 && settings.CarryWeight == 10) As Int
    ElseIf (mode == 7)
        While (i < 7)
            LTMN2:Config.SetLogLevel(i)
            If (LTMN2:LootMan.GetLogLevel() == i && mcmQuest.LogLevel == i)
                verified += 1
            EndIf
            i += 1
        EndWhile
        LTMN2:Config.SetLogLevel(savedLogLevel)
        verified = (verified == 7) As Int
    ElseIf (mode == 8)
        Form tape = Game.GetFormFromFile(0xFB6, "LootMan.esp")
        int baseline = player.GetItemCount(tape)
        bool granted = LTMN2:System.GrantConfigHolotape(player)
        int once = player.GetItemCount(tape)
        bool repeated = LTMN2:System.GrantConfigHolotape(player)
        int twice = player.GetItemCount(tape)
        verified = (!repeated && twice == once && ((baseline == 0 && granted && once == 1) || (baseline > 0 && !granted && once == baseline))) As Int
    ElseIf (mode == 9)
        DiagnosticCase(specimen)
        Return
    ElseIf (mode == 10)
        bool original = settings.EnableLootMan
        mcmQuest.ToggleEnableLootMan()
        bool toggled = settings.EnableLootMan != original
        mcmQuest.ToggleEnableLootMan()
        verified = (toggled && settings.EnableLootMan == original) As Int
    EndIf
    Observe("verified", 0.0, verified, 1.0)
EndFunction

Function DiagnosticCase(string specimen)
    Form baseForm = LTMN2:SmokeData.Item(specimen)
    ; Place the specimen near the player so it is among the closest rows in the capped scan.
    ObjectReference specimenRef = WorldSource(specimen, 24.0)
    Utility.Wait(0.35)
    bool present = !Consumed(specimenRef) && specimenRef.GetBaseObject() == baseForm && specimenRef.GetParentCell() == player.GetParentCell()
    Observe("specimen_present", 0.0, present As Int, 1.0)
    If (!caseHealthy)
        Return
    EndIf

    int previousLevel = LTMN2:LootMan.GetLogLevel()
    int previousMcmLevel = mcmQuest.LogLevel
    LTMN2:Config.SetLogLevel(1)
    Observe("debug_level", previousLevel, LTMN2:LootMan.GetLogLevel(), 1.0)
    Observe("debug_mcm_level", previousMcmLevel, mcmQuest.LogLevel, 1.0)

    string context = "smoke-" + token
    string identity = "run=" + token + " context=" + context + " ref=" + LTMN2:LootMan.GetHexID(specimenRef) + " base=" + LTMN2:LootMan.GetHexID(baseForm)
    LTMN2:LootMan.LogEvent("smoke", "diagnostic_begin", identity)
    LTMN2:Utils.CheckEnv()
    LTMN2:Utils.CheckStatus()
    int rows = LTMN2:LootMan.DumpNearbyObjectDiagnostics(player, context)
    Observe("diagnostic_rows", 0.0, rows, 1.0, false, 1)

    int before = player.GetItemCount(baseForm)
    ExecutePass()
    int after = player.GetItemCount(baseForm)
    int remaining = Remaining(specimenRef, specimen) As Int
    Observe("received", before, after, 1.0, true)
    Observe("source_remaining", 0.0, remaining, 0.0)
    LTMN2:LootMan.LogEvent("smoke", "diagnostic_end", identity + " received=" + (after - before) + " remaining=" + remaining)

    LTMN2:Config.SetLogLevel(previousLevel)
    mcmQuest.LogLevel = previousMcmLevel
    Observe("native_log_level_restored", previousLevel, LTMN2:LootMan.GetLogLevel(), 0.0, true)
    Observe("mcm_log_level_restored", previousMcmLevel, mcmQuest.LogLevel, 0.0, true)
EndFunction

bool Function WaitForMenu(string menu, bool open, float seconds = 90.0)
    float until = Utility.GetCurrentRealTime() + seconds
    While (running && Utility.GetCurrentRealTime() < until)
        If (UI.IsMenuOpen(menu) == open && !UI.IsMenuOpen("Console"))
            Return true
        EndIf
        Utility.WaitMenuMode(0.25)
    EndWhile
    Return false
EndFunction

Function ContinueRun()
    If (running)
        continued = true
    EndIf
EndFunction

bool Function OperatorStage(string instruction, float seconds = 180.0)
    continued = false
    Debug.Notification("LootMan smoke: " + instruction)
    float until = Utility.GetCurrentRealTime() + seconds
    While (running && !continued && Utility.GetCurrentRealTime() < until)
        Utility.WaitMenuMode(0.25)
    EndWhile
    Return continued && running
EndFunction

bool Function CaptureWorkshop()
    workshop = LTMN2:Utils.GetCurrentWorkshop(player)
    If (!workshop || !workshop.OwnedByPlayer || !workshop.myLocation)
        Return false
    EndIf
    workshopLocation = workshop.myLocation
    savedLink = systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_capture")
    workshopCaptured = true
    Return true
EndFunction

int Function InventoryComponentCount(ObjectReference inventory, Component componentForm)
    Form[] entries = inventory.GetInventoryItems()
    Form scrapItem = componentForm.GetScrapItem()
    int i = 0
    int count = 0
    While (i < entries.Length)
        If (entries[i] == scrapItem)
            count += inventory.GetItemCount(entries[i])
        Else
            MiscObject misc = entries[i] As MiscObject
            If (misc)
                count += misc.GetObjectComponentCount(componentForm) * inventory.GetItemCount(entries[i])
            EndIf
        EndIf
        i += 1
    EndWhile
    Return count
EndFunction

bool Function ManualWorkshopLinkIntact()
    Return !settings.AutomaticallyLinkAndUnlinkToWorkshop && !systemQuest.GetAutoLinkedWorkshopLocation() && systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_crafting")
EndFunction

bool Function PrepareManualWorkshopLink()
    ; The earlier automatic transition leaves a link. Replace it through the public manual action.
    LTMN2:Config.SetBool("AutomaticallyLinkAndUnlinkToWorkshop", false)
    systemQuest.UnlinkWorkshopLocation(workshopLocation, "smoke_setup")
    mcmQuest.ToggleLinkToWorkshop()
    Observe("manual_link", 0.0, ManualWorkshopLinkIntact() As Int, 1.0)
    If (!caseHealthy)
        Return false
    EndIf

    Location departure = player.GetCurrentLocation()
    bool left = OperatorStage("Leave this settlement for a different Location with NO workshop, then ContinueRun. Do not visit another settlement.")
    WorkshopScript arrived = LTMN2:Utils.GetCurrentWorkshop(player)
    Location away = player.GetCurrentLocation()
    If (arrived && arrived != workshop)
        restorationContaminated = true
    EndIf
    Observe("left_location", 0.0, (left && departure && away && away != departure && !arrived) As Int, 1.0)
    Observe("linked_away", 0.0, ManualWorkshopLinkIntact() As Int, 1.0)
    If (!caseHealthy)
        Return false
    EndIf

    bool returned = OperatorStage("Return to the SAME starting Location, then ContinueRun and close the console.")
    arrived = LTMN2:Utils.GetCurrentWorkshop(player)
    If (arrived && arrived != workshop)
        restorationContaminated = true
    EndIf
    Observe("returned_location", 0.0, (returned && arrived == workshop && player.GetCurrentLocation() == departure) As Int, 1.0)
    Observe("linked_on_return", 0.0, ManualWorkshopLinkIntact() As Int, 1.0)
    Return caseHealthy && WaitForMenu("Console", false)
EndFunction

bool Function WaitForCheckpoint(string instruction)
    sawLoad = false
    RegisterForRemoteEvent(player, "OnPlayerLoadGame")
    Debug.Notification(instruction)
    float until = Utility.GetCurrentRealTime() + 180.0
    While (running && !sawLoad && Utility.GetCurrentRealTime() < until)
        Utility.WaitMenuMode(0.25)
    EndWhile
    UnregisterForRemoteEvent(player, "OnPlayerLoadGame")
    If (!sawLoad)
        Return false
    EndIf

    ; Product reinitialization is scheduled three seconds after its load event.
    Utility.Wait(4.0)
    until = Utility.GetCurrentRealTime() + 30.0
    While (running && Utility.GetCurrentRealTime() < until)
        If (Ready() && settings.IsNativePluginPresent && !settings.IsNativePluginMissing && mcmQuest.IsIdleUtility && !mcmQuest.IsBusyUtility)
            Return true
        EndIf
        Utility.WaitMenuMode(0.25)
    EndWhile
    Return false
EndFunction

Function WorkshopCraftingCase()
    If (!PrepareManualWorkshopLink())
        caseHealthy = false
        Return
    EndIf

    ; Travel comes before the checkpoint so a location-change event cannot repair a missing reload link.
    ; Recipe 23AE1A (metal wall shelf) requires two steel in the master FVPA.
    Form steel = Game.GetFormFromFile(0x731A4, "Fallout4.esm")
    Component steelComponent = Game.GetFormFromFile(0x1FABD, "Fallout4.esm") As Component
    Location checkpointLocation = player.GetCurrentLocation()
    settings.LootManWorkshopRef.AddItem(steel, 20, true)
    bool initialized = WaitForCheckpoint("LootMan smoke: make a NEW checkpoint save and load it here. Stay at this workshop and wait for the build prompt.")
    WorkshopScript arrived = LTMN2:Utils.GetCurrentWorkshop(player)
    If (arrived && arrived != workshop)
        restorationContaminated = true
    EndIf
    Observe("checkpoint_reinitialized", 0.0, initialized As Int, 1.0)
    Observe("linked_after_load", 0.0, (arrived == workshop && player.GetCurrentLocation() == checkpointLocation && ManualWorkshopLinkIntact()) As Int, 1.0)
    int beforeSteel = settings.LootManWorkshopRef.GetItemCount(steel)
    int playerBefore = InventoryComponentCount(player, steelComponent)
    int workshopBefore = InventoryComponentCount(workshop, steelComponent)
    Observe("steel_seeded", 0.0, beforeSteel, 20.0)
    Observe("player_steel_before", 0.0, playerBefore, 0.0)
    Observe("workshop_steel_before", 0.0, workshopBefore, 0.0)
    If (!caseHealthy)
        Return
    EndIf

    string identity = "run=" + token + " recipe=0023AE1A current_workshop=" + LTMN2:LootMan.GetHexID(workshop) + " current_location=" + LTMN2:LootMan.GetHexID(workshopLocation) + " lootman_workshop=" + LTMN2:LootMan.GetHexID(settings.LootManWorkshopRef)
    LTMN2:LootMan.LogEvent("smoke", "workshop_crafting_begin", identity)
    LTMN2:Utils.CheckEnv()
    LTMN2:Utils.CheckStatus()
    Debug.Notification("LootMan smoke: build ONE metal wall shelf (two steel) from LootMan supply, then exit Workshop.")
    bool opened = WaitForMenu("WorkshopMenu", true)
    bool closed = false
    If (opened)
        closed = WaitForMenu("WorkshopMenu", false)
    EndIf
    int afterSteel = settings.LootManWorkshopRef.GetItemCount(steel)
    int playerAfter = InventoryComponentCount(player, steelComponent)
    int workshopAfter = InventoryComponentCount(workshop, steelComponent)
    LTMN2:LootMan.LogEvent("smoke", "workshop_crafting_end", identity + " lootman_steel_before=" + beforeSteel + " lootman_steel_after=" + afterSteel + " player_steel_before=" + playerBefore + " player_steel_after=" + playerAfter + " workshop_steel_before=" + workshopBefore + " workshop_steel_after=" + workshopAfter)
    Observe("menu_opened", 0.0, opened As Int, 1.0)
    Observe("menu_closed", 0.0, closed As Int, 1.0)
    Observe("steel", beforeSteel, afterSteel, -2.0, true)
    Observe("player_steel", playerBefore, playerAfter, 0.0, true)
    Observe("workshop_steel", workshopBefore, workshopAfter, 0.0, true)
    Observe("linked_after_build", 0.0, ManualWorkshopLinkIntact() As Int, 1.0)
EndFunction

Function WorkshopTimingCase(int mode)
    string context = "smoke_workshop_timing"
    If (mode == 1)
        systemQuest.LinkWorkshop(workshop, context)
    Else
        RestoreWorkshopLink(workshopLocation, false)
    EndIf
    Form steel = Game.GetFormFromFile(0x731A4, "Fallout4.esm")
    settings.LootManWorkshopRef.AddItem(steel, 20, true)
    Observe("auto_link_disabled", 0.0, (!settings.AutomaticallyLinkAndUnlinkToWorkshop) As Int, 1.0)
    Observe("linked", 0.0, systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, context) As Int, mode)
    Observe("lootman_steel", 0.0, settings.LootManWorkshopRef.GetItemCount(steel), 20.0)
    Observe("workshop_items", 0.0, workshop.GetItemCount(), 0.0, false, 1)
    Observe("menu_closed_before", 0.0, (!UI.IsMenuOpen("WorkshopMenu")) As Int, 1.0)
    If (!caseHealthy)
        Return
    EndIf

    ; The owned workbench's vanilla OnActivate calls the same engine native.
    float started = Utility.GetCurrentRealTime()
    workshop.StartWorkshop()
    bool opened = UI.IsMenuOpen("WorkshopMenu")
    float elapsed = Utility.GetCurrentRealTime() - started
    While (running && !opened && elapsed < 90.0)
        Utility.WaitMenuMode(0.25)
        opened = UI.IsMenuOpen("WorkshopMenu")
        elapsed = Utility.GetCurrentRealTime() - started
    EndWhile
    Observe("menu_opened", 0.0, (opened && elapsed >= 0.0) As Int, 1.0)
    Observe("menu_open_seconds", 0.0, elapsed, 90.0, false, -1)
    bool closed = false
    If (opened)
        Debug.Notification("LootMan smoke: Workshop menu measured. Exit Workshop mode now without building or scrapping.")
        closed = WaitForMenu("WorkshopMenu", false)
    EndIf
    Observe("menu_closed_after", 0.0, closed As Int, 1.0)
    Observe("linked_after", 0.0, systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, context) As Int, mode)
EndFunction

Function WorkshopCase(int mode)
    bool verified = false
    If (mode == 0)
        systemQuest.UnlinkWorkshopLocation(workshopLocation, "smoke_setup")
        mcmQuest.ToggleLinkToWorkshop()
        verified = systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_manual")
    ElseIf (mode == 1)
        systemQuest.LinkWorkshop(workshop, "smoke_setup")
        mcmQuest.ToggleLinkToWorkshop()
        verified = !systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_manual")
    ElseIf (mode == 2)
        systemQuest.UnlinkWorkshopLocation(workshopLocation, "smoke_setup")
        LTMN2:Config.SetBool("AutomaticallyLinkAndUnlinkToWorkshop", true)
        verified = systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_auto") && systemQuest.GetAutoLinkedWorkshopLocation() == workshopLocation
    ElseIf (mode == 3)
        LTMN2:Config.SetBool("AutomaticallyLinkAndUnlinkToWorkshop", true)
        LTMN2:Config.SetBool("AutomaticallyLinkAndUnlinkToWorkshop", false)
        verified = !systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_auto") && !systemQuest.GetAutoLinkedWorkshopLocation()
    ElseIf (mode == 4 || mode == 5)
        LTMN2:Config.SetBool("EnableLootingInSettlement", mode == 5)
        output = LTMN2:SmokeData.Item("pencil")
        firstBefore = player.GetItemCount(output)
        target = WorldSource("pencil")
        ExecutePass()
        bool settlement = settings.IsInSettlement
        int delta = player.GetItemCount(output) - firstBefore As Int
        verified = settlement && ((mode == 4 && delta == 0 && !Consumed(target)) || (mode == 5 && delta == 1 && Consumed(target)))
        If (mode == 4)
            LTMN2:Config.SetBool("EnableLootingInSettlement", true)
            ExecutePass()
            verified = verified && player.GetItemCount(output) - firstBefore == 1
        EndIf
    ElseIf (mode == 6)
        item = LTMN2:SmokeData.Item("pencil")
        firstBefore = workshop.GetItemCount(item)
        settings.LootManWorkshopRef.AddItem(item, 1, true)
        mcmQuest.MoveItemsFrom = mcmQuest.INVENTORY_LOOTMAN
        mcmQuest.MoveItemsTo = mcmQuest.INVENTORY_WORKSHOP
        mcmQuest.MoveItemsType = mcmQuest.MOVE_ITEM_JUNK
        mcmQuest.MoveItems()
    WaitUtility()
        verified = utilityStarted && utilityFinished && workshop.GetItemCount(item) - firstBefore == 1 && settings.LootManWorkshopRef.GetItemCount(item) == 0 && mcmQuest.GetTargetInventory(mcmQuest.INVENTORY_WORKSHOP) == workshop
        workshop.RemoveItem(item, 1, true, quarantine)
    ElseIf (mode == 7)
        output = LTMN2:SmokeData.Item("shipment")
        firstBefore = settings.LootManWorkshopRef.GetItemCount(output)
        target = WorldSource("shipment")
        ExecutePass()
        verified = settings.LootManWorkshopRef.GetItemCount(output) - firstBefore == 1 && settings.LootManRef.GetItemCount(output) == 0 && Consumed(target)
    ElseIf (mode == 8)
        WorkshopCraftingCase()
        Return
    ElseIf (mode == 9)
        Location departure = player.GetCurrentLocation()
        LTMN2:Config.SetBool("AutomaticallyLinkAndUnlinkToWorkshop", true)
        bool left = OperatorStage("Leave this settlement into a different Location with NO workshop, then ContinueRun. Do not visit another settlement.")
        WorkshopScript arrived = LTMN2:Utils.GetCurrentWorkshop(player)
        bool outside = left && player.GetCurrentLocation() != departure && !arrived
        If (arrived && arrived != workshop)
            restorationContaminated = true
        EndIf
        Observe("left_location", 0.0, outside As Int, 1.0)
        Observe("unlinked", 0.0, (!systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_travel") && !systemQuest.GetAutoLinkedWorkshopLocation()) As Int, 1.0)
        If (!outside)
            Return
        EndIf
        bool returned = OperatorStage("Return to the SAME settlement, then ContinueRun.")
        bool atOrigin = returned && LTMN2:Utils.GetCurrentWorkshop(player) == workshop
        Observe("returned_location", 0.0, atOrigin As Int, 1.0)
        Observe("relinked", 0.0, (systemQuest.IsWorkshopLinkedToLootMan(workshopLocation, "smoke_travel") && systemQuest.GetAutoLinkedWorkshopLocation() == workshopLocation) As Int, 1.0)
        Return
    EndIf
    Observe("verified", 0.0, verified As Int, 1.0)
EndFunction

Function MenuCase(int mode)
    bool verified = false
    If (mode == 0)
        mcmQuest.OpenLootManInventory()
        bool opened = WaitForMenu("ContainerMenu", true)
        bool closed = false
        If (opened)
            Debug.Notification("LootMan smoke: close the LootMan inventory without moving items.")
            closed = WaitForMenu("ContainerMenu", false)
        EndIf
        verified = opened && closed
    ElseIf (mode == 1 || mode == 2)
        If (!workshop)
            caseHealthy = false
            Return
        EndIf
        LTMN2:Config.SetBool("PauseLootingInWorkshopMode", true)
        LTMN2:Config.SetBool("EnableLootMan", false)
        Debug.Notification("LootMan smoke: enter Workshop mode and remain there until prompted.")
        bool opened = WaitForMenu("WorkshopMenu", true)
        If (opened)
            target = WorldSource("pencil")
            output = OutputFor("pencil")
            firstBefore = player.GetItemCount(output)
            LTMN2:Config.SetBool("EnableLootMan", true)
            systemQuest.ResetLootingTimer()
            Utility.WaitMenuMode(2.0)
            bool blocked = player.GetItemCount(output) == firstBefore && !Consumed(target) && UI.IsMenuOpen("WorkshopMenu")
            If (mode == 2)
                mcmQuest.ExecuteLooting()
                Utility.WaitMenuMode(1.0)
            EndIf
            LTMN2:Config.SetBool("EnableLootMan", false)
            bool forced = mode == 1 || player.GetItemCount(output) - firstBefore == 1
            Debug.Notification("LootMan smoke: exit Workshop mode now.")
            bool closed = WaitForMenu("WorkshopMenu", false)
            ExecutePass()
            verified = blocked && forced && closed && player.GetItemCount(output) - firstBefore == 1 && Consumed(target)
        EndIf
    ElseIf (mode == 3)
        bool original = settings.DisplayPickupMessage
        Debug.Notification("LootMan smoke: use LootMan config holotape, toggle pickup messages once, exit, then ContinueRun.")
        bool acknowledged = OperatorStage("Use config holotape, toggle pickup messages ONCE, close it, then cgf LTMN2:Smoke.ContinueRun.")
        verified = acknowledged && settings.DisplayPickupMessage != original && !UI.IsMenuOpen("TerminalMenu") && !UI.IsMenuOpen("PipboyMenu")
        PutBool("DisplayPickupMessage", original)
    EndIf
    Observe("verified", 0.0, verified As Int, 1.0)
EndFunction

Event Actor.OnPlayerLoadGame(Actor akSender)
    If (running && akSender == player)
        sawLoad = true
    EndIf
EndEvent

Function LifecycleCase(int mode)
    bool verified = false
    If (mode < 2)
        verified = WaitForCheckpoint("LootMan smoke: make a NEW smoke checkpoint save now, then reload that same save. Do not reload pristine yet.")
        Observe("load_ready", 0.0, verified As Int, 1.0)
        If (!caseHealthy)
            Return
        EndIf
        Form shipment = LTMN2:SmokeData.Item("shipment")
        ObjectReference shipmentSource = WorldSource("shipment")
        ObjectReference pencilSource
        Form pencil = LTMN2:SmokeData.Item("pencil")
        int pencilBefore = player.GetItemCount(pencil)
        If (mode == 1)
            pencilSource = WorldSource("pencil", 120.0)
        EndIf
        Utility.Wait(0.35)
        Observe("source_ready", 0.0, (ShipmentReady(shipment, true) && LocalSourceReady(shipmentSource)) As Int, 1.0)
        If (mode == 1)
            Observe("pencil_ready", 0.0, LocalSourceReady(pencilSource) As Int, 1.0)
        EndIf
        If (!caseHealthy)
            Return
        EndIf
        int[] shipmentBefore = ReadShipmentInventories(shipment)
        If (mode == 1)
            LTMN2:Config.SetBool("EnableLootMan", true)
            systemQuest.ResetLootingTimer()
            Utility.Wait(2.0)
            LTMN2:Config.SetBool("EnableLootMan", false)
            Observe("pencil_received", pencilBefore, player.GetItemCount(pencil), 1.0, true)
            Observe("pencil_remaining", 0.0, Remaining(pencilSource, "pencil"), 0.0)
            Observe("shipment_auto_remaining", 1.0, Remaining(shipmentSource, "shipment"), 0.0)
        EndIf
        mcmQuest.ExecuteLooting()
        WaitForShipmentDelivery(shipment, 1)
        ObserveShipmentInventories("shipment_", shipmentBefore, ReadShipmentInventories(shipment), 0, 1)
        Utility.Wait(2.0)
        Observe("shipment_remaining", 1.0, Remaining(shipmentSource, "shipment"), 0.0)
        ObserveShipmentInventories("delayed_", shipmentBefore, ReadShipmentInventories(shipment), 0, 1)
        Return
    ElseIf (mode == 2)
        ; Terminal suite on a disposable initialized save. No lifecycle flags are fabricated.
        Form sample = LTMN2:SmokeData.Item("pencil")
        Form storedTape = Game.GetFormFromFile(0xFB6, "LootMan.esp")
        If (!sample || !storedTape)
            caseHealthy = false
            Return
        EndIf
        int before = player.GetItemCount(sample)
        int tapeBefore = player.GetItemCount(storedTape)
        settings.LootManRef.AddItem(sample, 1, true)
        settings.LootManWorkshopRef.AddItem(sample, 1, true)
        settings.LootManWorkshopRef.AddItem(storedTape, 1, true)
        Observe("tape_seeded", 0.0, settings.LootManWorkshopRef.GetItemCount(storedTape), 1.0)
        If (!caseHealthy)
            Return
        EndIf
        mcmQuest.Uninstall()
        Utility.Wait(1.0)
        Observe("pencils_returned", before, player.GetItemCount(sample), 2.0, true)
        Observe("tape_returned", tapeBefore, player.GetItemCount(storedTape), 1.0, true)
        Observe("pending_remaining", 0.0, settings.LootManRef.GetItemCount(), 0.0)
        Observe("workshop_remaining", 0.0, settings.LootManWorkshopRef.GetItemCount(), 0.0)
        verified = UninstallCompleted()
    ElseIf (mode == 3)
        ; A pre-existing tape must not count as evidence of the install grant.
        Form tape = Game.GetFormFromFile(0xFB6, "LootMan.esp")
        If (!settings.IsNotInstalled || settings.IsInstalled || settings.IsUninstalled || !tape || player.GetItemCount(tape) != 0)
            caseHealthy = false
            Return
        EndIf
        systemQuest.Install()
        Utility.Wait(4.0)
        verified = settings.IsInstalled && settings.IsInitialized && !settings.IsNotInstalled && !settings.IsNotInitialized && !settings.IsUninstalled && player.GetItemCount(tape) == 1
    EndIf
    Observe("verified", 0.0, verified As Int, 1.0)
EndFunction

Function ProtectedWorldCase()
    If (!selectedWorldTarget || selectedWorldTarget.IsDeleted() || selectedWorldTarget.IsDisabled() || !selectedWorldTarget.IsQuestItem() || selectedWorldTarget.GetParentCell() != player.GetParentCell() || selectedWorldTarget.GetDistance(player) > 500.0)
        caseHealthy = false
        Return
    EndIf
    Form targetBase = selectedWorldTarget.GetBaseObject()
    If ((targetBase As ActorBase) || (targetBase As Container) || (targetBase As Activator) || (targetBase As Flora))
        caseHealthy = false
        Return
    EndIf
    firstBefore = player.GetItemCount(targetBase)
    SetupControl()
    Observe("quest_item", 0.0, selectedWorldTarget.IsQuestItem() As Int, 1.0)
    ExecutePass()
    Observe("received", firstBefore, player.GetItemCount(targetBase), 0.0, true)
    Observe("source_remaining", 0.0, (!Consumed(selectedWorldTarget)) As Int, 1.0)
    Observe("control", controlBefore, player.GetItemCount(controlItem), 1.0, true)
EndFunction

Function OutdoorCase(int mode)
    If (mode == 2)
        RepeatCase()
        Return
    EndIf
    output = LTMN2:SmokeData.Item("pencil")
    firstBefore = player.GetItemCount(output)
    LTMN2:Config.SetFloat("LootingRange", 60.0)
    float distance = 80.0
    If (mode == 1)
        distance = 4600.0
    ElseIf (mode == 3)
        distance = 7000.0
    EndIf
    SpawnPencilAt(distance)
    If (!caseHealthy || !target.Is3DLoaded() || !target.GetParentCell() || !target.GetParentCell().IsAttached())
        caseHealthy = false
        Return
    EndIf
    float actualDistance = player.GetDistance(target)
    If (actualDistance <= 0.0 || (actualDistance > 6000.0) != (mode == 3))
        caseHealthy = false
        Return
    EndIf
    If (mode == 1)
        Observe("different_cell", 0.0, (target.GetParentCell() != player.GetParentCell()) As Int, 1.0)
        Observe("attached", 0.0, target.GetParentCell().IsAttached() As Int, 1.0)
        If (!caseHealthy)
            Return
        EndIf
    EndIf
    If (mode == 3)
        SetupControl()
    EndIf
    ExecutePass()
    int wanted = 1
    If (mode == 3)
        wanted = 0
    EndIf
    Observe("received", firstBefore, player.GetItemCount(output), wanted, true)
    Observe("source_remaining", 0.0, Remaining(target, "pencil"), 1 - wanted)
    If (mode == 3)
        Observe("control", controlBefore, player.GetItemCount(controlItem), 1.0, true)
    EndIf
EndFunction

Function RunCase()
    BaselineConfig()
    string kind = LTMN2:SmokeData.Kind(currentCase)
    string specimen = LTMN2:SmokeData.Specimen(currentCase)
    string settingName = LTMN2:SmokeData.Setting(currentCase)
    int mode = LTMN2:SmokeData.Value(currentCase)
    If (kind == "world" || kind == "inventory" || kind == "subtype")
        FilterCase(kind, specimen, settingName, mode)
    ElseIf (kind == "repeat")
        RepeatCase()
    ElseIf (kind == "guard")
        GuardCase(specimen, mode)
    ElseIf (kind == "legendary")
        LegendaryCase(specimen, mode)
    ElseIf (kind == "scheduler")
        SchedulerCase(mode)
    ElseIf (kind == "range")
        RangeCase(mode)
    ElseIf (kind == "delivery")
        DeliveryCase(mode)
    ElseIf (kind == "shipment")
        ShipmentCase(mode)
    ElseIf (kind == "shipment_burst")
        ShipmentBurstCase(mode == 1)
    ElseIf (kind == "lock")
        LockCase(mode)
    ElseIf (kind == "capacity")
        CapacityCase(mode)
    ElseIf (kind == "overweight_switch")
        WorkshopOverweightSwitchCase()
    ElseIf (kind == "automatic_mixed")
        AutomaticMixedCase()
    ElseIf (kind == "budget")
        BudgetCase(mode)
    ElseIf (kind == "stress_delivery")
        StressDeliveryCase()
    ElseIf (kind == "stress_scrap")
        StressScrapCase()
    ElseIf (kind == "stress_scan")
        StressScanCase()
    ElseIf (kind == "move")
        MoveCase(specimen, mode)
    ElseIf (kind == "transfer")
        TransferCase(mode)
    ElseIf (kind == "scrap_utility")
        UtilityScrapCase(mode)
    ElseIf (kind == "workshop_route")
        WorkshopRouteCase(mode)
    ElseIf (kind == "scrap")
        ScrapCase(mode)
    ElseIf (kind == "config")
        ConfigCase(mode, specimen)
    ElseIf (kind == "workshop")
        WorkshopCase(mode)
    ElseIf (kind == "workshop_timing")
        WorkshopTimingCase(mode)
    ElseIf (kind == "menu")
        MenuCase(mode)
    ElseIf (kind == "protected_world")
        ProtectedWorldCase()
    ElseIf (kind == "outdoor")
        OutdoorCase(mode)
    ElseIf (kind == "lifecycle")
        LifecycleCase(mode)
    Else
        caseHealthy = false
    EndIf
EndFunction

Function RunSuite()
    int endCase = currentCase + required
    While (running && currentCase < endCase)
        caseId = LTMN2:SmokeData.CaseId(currentCase)
        caseHealthy = logHealthy
        If (suite != "fresh-install" && suite != "uninstall" && !Ready())
            Finish(false, "readiness_lost")
            Return
        EndIf
        RunCase()
        If (!caseHealthy)
            Finish(false, "case_failed_" + caseId)
            Return
        EndIf
        Emit("event=result case=" + caseId + " status=PASS")
        completed += 1
        CleanCase()
        currentCase += 1
    EndWhile
    Finish(completed == required, "complete")
EndFunction

Function Finish(bool success, string reason)
    CancelTimer(0)
    bool restored = Restore()
    If (!success)
        Emit("event=error reason=" + reason)
    EndIf
    If (success && restored && logHealthy)
        Emit("event=cleanup status=PASS restored=1")
        Emit("event=end status=PASS cases=" + completed)
        Debug.Notification("LootMan smoke recorded its measurements. Verify this token on the host; reload pristine save.")
    Else
        Emit("event=cleanup status=FAIL restored=" + (restored As Int))
        Emit("event=end status=ERROR cases=" + completed)
        Debug.Notification("LootMan smoke ERROR: " + reason + ". Reload the pristine disposable save.")
    EndIf
    If (logOpen)
        Debug.CloseUserLog("LootManSmoke")
    EndIf
    logOpen = false
    running = false
EndFunction

bool Function UsesFixtureRoom()
    Return suite == "all" || suite == "lifecycle" || suite == "shipment-control" || suite == "shipment-uninstall" || suite == "inventory-stress"
EndFunction

Event OnTimer(int aiTimerID)
    If (!running || aiTimerID != 0)
        Return
    EndIf
    If (Utility.GetCurrentRealTime() > deadline)
        Finish(false, "readiness_deadline")
        Return
    EndIf
    If (phase == 0 && F4SE.GetPluginVersion("lootman") >= 0)
        player = Game.GetPlayer()
        settings = LTMN2:Properties.GetInstance()
        mcmQuest = LTMN2:MCM.GetInstance()
        systemQuest = LTMN2:System.GetInstance()
        bool admitted = Ready()
        If (suite == "fresh-install")
            admitted = player && settings && mcmQuest && systemQuest && settings.IsNotInstalled && !settings.IsInstalled && !settings.IsUninstalled && !UI.IsMenuOpen("Console") && !UI.IsMenuOpen("LoadingMenu")
        EndIf
        If (admitted)
            If (mcmQuest.IsBusyUtility || settings.LootManRef.GetItemCount() != 0 || settings.LootManWorkshopRef.GetItemCount() != 0)
                Finish(false, "requires_idle_and_empty_lootman_inventories")
                Return
            EndIf
            If (suite == "outdoor" && !player.GetWorldSpace())
                Finish(false, "requires_real_exterior")
                Return
            EndIf
            CaptureAndConfigure()
            If (suite == "workshop" || suite == "menu" || suite == "workshop-timing-linked" || suite == "workshop-timing-unlinked")
                If (!CaptureWorkshop())
                    Finish(false, "requires_owned_real_workshop")
                    Return
                EndIf
            ElseIf (UsesFixtureRoom())
                player.MoveTo(self)
            EndIf
            phase = 1
            deadline = Utility.GetCurrentRealTime() + 30.0
        EndIf
    ElseIf (phase == 1)
        Cell room = Game.GetFormFromFile(0x800, "LootMan-Smoke.esp") As Cell
        If (!UsesFixtureRoom() || (player.GetParentCell() == room && room.IsAttached()))
            ; Disabled helper inventories cannot become native nearby candidates.
            Form base = LTMN2:SmokeData.Item("container")
            source = self.PlaceAtMe(base, 1, true, true)
            destination = self.PlaceAtMe(base, 1, true, true)
            quarantine = self.PlaceAtMe(base, 1, true, true)
            pinStorage = self.PlaceAtMe(base, 1, true, true)
            If (!source || !destination || !quarantine || !pinStorage)
                Finish(false, "helper_creation")
                Return
            EndIf
            If (savedPinCount > 0)
                player.RemoveItem(settings.BobbyPin, savedPinCount, true, pinStorage)
            EndIf
            pinsStored = pinStorage.GetItemCount(settings.BobbyPin) == savedPinCount && player.GetItemCount(settings.BobbyPin) == 0
            If (!pinsStored)
                Finish(false, "pin_storage")
                Return
            EndIf
            currentCase = LTMN2:SmokeData.First(suite)
            RunSuite()
            Return
        EndIf
    EndIf
    StartTimer(0.25, 0)
EndEvent
