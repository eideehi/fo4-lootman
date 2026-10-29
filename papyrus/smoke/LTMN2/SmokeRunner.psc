Scriptname LTMN2:SmokeRunner extends ObjectReference
{One bounded pickup suite per pristine save; never included in product builds.}

bool running = false
bool used = false
bool logOpen = false
bool logHealthy = false
bool captured = false
string token
int phase = 0
float deadline
float settleUntil
Actor player
LTMN2:Properties settings
LTMN2:MCM mcmQuest
ObjectReference firstPencil
ObjectReference secondPencil
ObjectReference chest
Form pencil
Form caps
Cell room
int pencilBaseline
int capsBaseline
bool baselinesCaptured = false
bool[] saved
float savedRange
int savedObjects
int savedContainers

Function Begin(string runToken)
    If (running)
        Debug.Notification("LootMan smoke: already running; the new attempt was rejected.")
        Return
    EndIf
    running = true
    baselinesCaptured = false
    phase = 0
    token = runToken
    logOpen = Debug.OpenUserLog("LootManSmoke")
    logHealthy = logOpen
    If (!logHealthy)
        running = false
        Debug.Notification("LootMan smoke: could not open user log; no result is available.")
        Return
    EndIf
    If (!Emit("event=start suite=pickup"))
        Finish(false, "log_write")
        Return
    EndIf
    If (used || token == "")
        Finish(false, "used_or_empty_token")
        Return
    EndIf
    used = true
    deadline = Utility.GetCurrentRealTime() + 60.0
    Debug.Notification("LootMan smoke queued: close console and menus; do not move or open inventory.")
    StartTimer(0.25, 0)
EndFunction

bool Function Emit(string fields)
    If (!logHealthy)
        Return false
    EndIf
    logHealthy = Debug.TraceUser("LootManSmoke", "LTMN_SMOKE_V1 run=" + token + " " + fields)
    Return logHealthy
EndFunction

bool Function Ready()
    If (!player || !settings || !mcmQuest)
        Return false
    EndIf
    If (settings.IsNotInstalled || settings.IsNotInitialized || settings.IsUninstalled)
        Return false
    EndIf
    If (!settings.IsInstalled || !settings.IsInitialized || !settings.LootManRef || !settings.ActivatorRef || !settings.LootManWorkshopRef)
        Return false
    EndIf
    Return !UI.IsMenuOpen("Console") && !UI.IsMenuOpen("LoadingMenu") && LTMN2:LootMan.IsLootingSafe()
EndFunction

Function CaptureAndConfigure()
    saved = new bool[11]
    saved[0] = settings.EnableLootMan
    saved[1] = settings.EnableCarryWeightLimit
    saved[2] = settings.LootIsDeliverToPlayer
    saved[3] = settings.EnableLootingInSettlement
    saved[4] = settings.EnableObjectLootingOfMISC
    saved[5] = settings.EnableObjectLootingOfCONT
    saved[6] = settings.EnableInventoryLootingOfMISC
    saved[7] = settings.EnableMISCItemOther
    saved[8] = settings.PlayPickupSound
    saved[9] = settings.PlayContainerAnimation
    saved[10] = settings.UseLootingTimeBudget
    savedRange = settings.LootingRange
    savedObjects = settings.MaxLootableObjectsPerPass
    savedContainers = settings.MaxContainersPerPass
    captured = true
    ; This remains false through both passes: only the real forced MCM action runs.
    LTMN2:Config.SetBool("EnableLootMan", false)
    LTMN2:Config.SetBool("EnableCarryWeightLimit", false)
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", true)
    LTMN2:Config.SetBool("EnableLootingInSettlement", true)
    LTMN2:Config.SetBool("EnableObjectLootingOfMISC", true)
    LTMN2:Config.SetBool("EnableObjectLootingOfCONT", true)
    If (!settings.EnableInventoryLootingOfMISC)
        LTMN2:Config.ToggleBit("EnableInventoryLootingOfMISC")
    EndIf
    If (!settings.EnableMISCItemOther)
        LTMN2:Config.ToggleBit("EnableMISCItemOther")
    EndIf
    LTMN2:Config.SetBool("PlayPickupSound", false)
    LTMN2:Config.SetBool("PlayContainerAnimation", false)
    LTMN2:Config.SetBool("UseLootingTimeBudget", false)
    LTMN2:Config.SetFloat("LootingRange", 6.0)
    LTMN2:Config.SetInt("MaxLootableObjectsPerPass", 32)
    LTMN2:Config.SetInt("MaxContainersPerPass", 4)
EndFunction

bool Function Restore()
    If (!captured)
        Return false
    EndIf
    ; Consume this attempt's snapshot before any side effects, even if restoration fails.
    captured = false
    ; EnableLootMan is restored last so recurring collection cannot race cleanup.
    LTMN2:Config.SetBool("EnableCarryWeightLimit", saved[1])
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", saved[2])
    LTMN2:Config.SetBool("EnableLootingInSettlement", saved[3])
    LTMN2:Config.SetBool("EnableObjectLootingOfMISC", saved[4])
    LTMN2:Config.SetBool("EnableObjectLootingOfCONT", saved[5])
    If (settings.EnableInventoryLootingOfMISC != saved[6])
        LTMN2:Config.ToggleBit("EnableInventoryLootingOfMISC")
    EndIf
    If (settings.EnableMISCItemOther != saved[7])
        LTMN2:Config.ToggleBit("EnableMISCItemOther")
    EndIf
    LTMN2:Config.SetBool("PlayPickupSound", saved[8])
    LTMN2:Config.SetBool("PlayContainerAnimation", saved[9])
    LTMN2:Config.SetBool("UseLootingTimeBudget", saved[10])
    LTMN2:Config.SetFloat("LootingRange", savedRange)
    LTMN2:Config.SetInt("MaxLootableObjectsPerPass", savedObjects)
    LTMN2:Config.SetInt("MaxContainersPerPass", savedContainers)
    LTMN2:Config.SetBool("EnableLootMan", saved[0])
    Return settings.EnableLootMan == saved[0] && settings.EnableCarryWeightLimit == saved[1] && settings.LootIsDeliverToPlayer == saved[2] && settings.EnableLootingInSettlement == saved[3] && settings.EnableObjectLootingOfMISC == saved[4] && settings.EnableObjectLootingOfCONT == saved[5] && settings.EnableInventoryLootingOfMISC == saved[6] && settings.EnableMISCItemOther == saved[7] && settings.PlayPickupSound == saved[8] && settings.PlayContainerAnimation == saved[9] && settings.UseLootingTimeBudget == saved[10] && settings.LootingRange == savedRange && settings.MaxLootableObjectsPerPass == savedObjects && settings.MaxContainersPerPass == savedContainers
EndFunction

bool Function Consumed(ObjectReference target)
    Return target.IsDeleted() || target.IsDisabled()
EndFunction

bool Function CountsMatch(int pencilsExpected)
    Return player.GetItemCount(pencil) - pencilBaseline == pencilsExpected && player.GetItemCount(caps) - capsBaseline == 3 && chest.GetItemCount() == 0 && settings.LootManRef.GetItemCount(pencil) == 0 && settings.LootManRef.GetItemCount(caps) == 0 && Consumed(firstPencil)
EndFunction

bool Function FixtureReady()
    Return firstPencil && secondPencil && chest && pencil && caps && room && firstPencil.GetBaseObject() == pencil && secondPencil.GetBaseObject() == pencil && firstPencil.GetParentCell() == room && secondPencil.GetParentCell() == room && chest.GetParentCell() == room && firstPencil.IsDisabled() && secondPencil.IsDisabled() && !firstPencil.IsDeleted() && !secondPencil.IsDeleted() && !chest.IsDisabled() && !chest.IsDeleted() && chest.GetItemCount() == 0
EndFunction

Function Finish(bool success, string reason)
    CancelTimer(0)
    bool restored = Restore()
    If (!success)
        string evidence = "event=error reason=" + reason + " phase=" + phase
        If (baselinesCaptured && player && chest && settings && settings.LootManRef)
            evidence += " pencils=" + (player.GetItemCount(pencil) - pencilBaseline) + " caps=" + (player.GetItemCount(caps) - capsBaseline) + " remaining=" + chest.GetItemCount() + " pending=" + settings.LootManRef.GetItemCount()
        EndIf
        Emit(evidence)
    EndIf
    If (success && restored && logHealthy)
        Emit("event=cleanup status=PASS restored=1")
    ElseIf (logHealthy)
        If (restored)
            Emit("event=cleanup status=FAIL restored=1")
        Else
            Emit("event=cleanup status=FAIL restored=0")
        EndIf
    EndIf
    If (success && restored && logHealthy)
        If (Emit("event=end status=PASS cases=3"))
            Debug.Notification("LootMan smoke recorded PASS. Verify the matching run token on the host.")
        Else
            Debug.Notification("LootMan smoke: terminal log write failed; no PASS is available.")
        EndIf
    Else
        Emit("event=end status=ERROR cases=0")
        Debug.Notification("LootMan smoke failed: " + reason + ". Reload the pristine test save.")
    EndIf
    If (logOpen)
        Debug.CloseUserLog("LootManSmoke")
    EndIf
    logOpen = false
    baselinesCaptured = false
    running = false
EndFunction

Event OnTimer(int aiTimerID)
    If (!running || aiTimerID != 0)
        Return
    EndIf
    float now = Utility.GetCurrentRealTime()
    If (now > deadline)
        Finish(false, "deadline")
        Return
    EndIf
    If (phase == 0)
        ; Probe before calling any LootMan native, as the product does on load.
        If (F4SE.GetPluginVersion("lootman") >= 0)
            player = Game.GetPlayer()
            settings = LTMN2:Properties.GetInstance()
            mcmQuest = LTMN2:MCM.GetInstance()
            If (Ready())
                CaptureAndConfigure()
                phase = 1
                settleUntil = now + 2.0
            EndIf
        EndIf
    ElseIf (phase == 1 && now >= settleUntil)
        If (!Ready())
            Finish(false, "readiness_lost")
            Return
        EndIf
        ; A previous pending inventory must never impersonate our fixture delivery.
        If (settings.LootManRef.GetItemCount() != 0)
            Finish(false, "pending_inventory")
            Return
        EndIf
        room = Game.GetFormFromFile(0x800, "LootMan-Smoke.esp") As Cell
        pencil = Game.GetFormFromFile(0x59AF8, "Fallout4.esm")
        caps = Game.GetFormFromFile(0xF, "Fallout4.esm")
        If (!room || !pencil || !caps)
            Finish(false, "missing_forms")
            Return
        EndIf
        player.MoveTo(self)
        phase = 2
        deadline = Utility.GetCurrentRealTime() + 30.0
    ElseIf (phase == 2)
        If (Ready() && player.GetParentCell() == room && room.IsAttached())
            ; Temporary fixture references are resolved only once their cell is loaded.
            firstPencil = Game.GetFormFromFile(0x803, "LootMan-Smoke.esp") As ObjectReference
            secondPencil = Game.GetFormFromFile(0x804, "LootMan-Smoke.esp") As ObjectReference
            chest = Game.GetFormFromFile(0x805, "LootMan-Smoke.esp") As ObjectReference
            If (!FixtureReady() || settings.LootManRef.GetItemCount() != 0)
                Finish(false, "fixture_changed")
                Return
            EndIf
            pencilBaseline = player.GetItemCount(pencil)
            capsBaseline = player.GetItemCount(caps)
            baselinesCaptured = true
            ; Setup never grants fixture items to the destination.
            chest.AddItem(caps, 3, true)
            firstPencil.EnableNoWait()
            If (chest.GetItemCount(caps) != 3 || chest.GetItemCount() != 3 || firstPencil.IsDeleted())
                Finish(false, "setup")
                Return
            EndIf
            phase = 3
            settleUntil = now + 1.0
            deadline = now + 20.0
        EndIf
    ElseIf (phase == 3 && now >= settleUntil)
        If (!Ready() || player.GetParentCell() != room || firstPencil.IsDisabled() || secondPencil.IsDeleted() || !secondPencil.IsDisabled() || chest.GetItemCount(caps) != 3 || player.GetItemCount(pencil) != pencilBaseline || player.GetItemCount(caps) != capsBaseline)
            Finish(false, "setup_changed")
            Return
        EndIf
        mcmQuest.ExecuteLooting()
        phase = 4
        deadline = Utility.GetCurrentRealTime() + 20.0
    ElseIf (phase == 4)
        If (CountsMatch(1) && !secondPencil.IsDeleted() && secondPencil.IsDisabled())
            phase = 5
            settleUntil = now + 2.0
        EndIf
    ElseIf (phase == 5 && now >= settleUntil)
        If (!Ready() || player.GetParentCell() != room || !CountsMatch(1) || secondPencil.IsDeleted() || !secondPencil.IsDisabled())
            Finish(false, "first_pass")
            Return
        EndIf
        int firstPencilAfter = player.GetItemCount(pencil)
        int firstCapsAfter = player.GetItemCount(caps)
        int firstPencilDelta = firstPencilAfter - pencilBaseline
        int firstCapsDelta = firstCapsAfter - capsBaseline
        int firstRemaining = chest.GetItemCount()
        int firstConsumed = 0
        If (Consumed(firstPencil))
            firstConsumed += 1
        EndIf
        If (firstPencilDelta != 1 || firstCapsDelta != 3 || firstRemaining != 0 || firstConsumed != 1)
            Finish(false, "first_measurement")
            Return
        EndIf
        If (!Emit("event=result case=loose_pickup status=PASS pencils=" + firstPencilDelta + " consumed=" + firstConsumed + " pencil_before=" + pencilBaseline + " pencil_after=" + firstPencilAfter) || !Emit("event=result case=container_pickup status=PASS caps=" + firstCapsDelta + " remaining=" + firstRemaining + " caps_before=" + capsBaseline + " caps_after=" + firstCapsAfter))
            Finish(false, "log_write")
            Return
        EndIf
        ; A newly enabled second source is the positive control for the repeat pass.
        secondPencil.EnableNoWait()
        phase = 6
        settleUntil = now + 1.0
        deadline = now + 20.0
    ElseIf (phase == 6 && now >= settleUntil)
        If (!Ready() || player.GetParentCell() != room || !CountsMatch(1) || secondPencil.IsDeleted() || secondPencil.IsDisabled())
            Finish(false, "repeat_setup")
            Return
        EndIf
        mcmQuest.ExecuteLooting()
        phase = 7
        deadline = Utility.GetCurrentRealTime() + 20.0
    ElseIf (phase == 7)
        If (CountsMatch(2) && Consumed(secondPencil))
            phase = 8
            settleUntil = now + 2.0
        EndIf
    ElseIf (phase == 8 && now >= settleUntil)
        If (!Ready() || player.GetParentCell() != room || !CountsMatch(2) || !Consumed(secondPencil))
            Finish(false, "repeat_pass")
            Return
        EndIf
        int repeatPencilAfter = player.GetItemCount(pencil)
        int repeatCapsAfter = player.GetItemCount(caps)
        int repeatPencilDelta = repeatPencilAfter - pencilBaseline
        int repeatCapsDelta = repeatCapsAfter - capsBaseline
        int repeatRemaining = chest.GetItemCount()
        int repeatConsumed = 0
        If (Consumed(firstPencil))
            repeatConsumed += 1
        EndIf
        If (Consumed(secondPencil))
            repeatConsumed += 1
        EndIf
        If (repeatPencilDelta != 2 || repeatCapsDelta != 3 || repeatRemaining != 0 || repeatConsumed != 2)
            Finish(false, "repeat_measurement")
            Return
        EndIf
        If (!Emit("event=result case=repeat_no_duplicate status=PASS pencils=" + repeatPencilDelta + " caps=" + repeatCapsDelta + " consumed=" + repeatConsumed + " remaining=" + repeatRemaining + " pencil_before=" + pencilBaseline + " pencil_after=" + repeatPencilAfter + " caps_before=" + capsBaseline + " caps_after=" + repeatCapsAfter))
            Finish(false, "log_write")
            Return
        EndIf
        Finish(true, "complete")
        Return
    EndIf
    StartTimer(0.25, 0)
EndEvent
