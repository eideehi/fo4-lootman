Scriptname LTMN2:FreezeTest extends Quest
{Disposable start quest. Run only in an isolated test game with the Japanese product and no MCM. Never save.}

; VMAD contract of the suite starter. This script replaces its PEX in the test payload only.
string Property Suite Auto
string Property TokenPrefix Auto
float Property StartSeconds Auto
float Property SuiteMinutes Auto
float Property Sentinel Auto

string pip = "PipboyMenu" const
string hm = "PipboyHolotapeMenu" const
string filterTitle = "インベントリフィルター" const
string resetTitle = "カテゴリ初期化" const
string chemsRow = "薬品・食料" const
string ammoRow = "弾薬" const
string apparelRow = "防具" const
string keysRow = "鍵" const
string junkRow = "ジャンク・モジュール" const
string weaponsRow = "武器" const
string rootTitle = "自動収集設定" const
string historyTitle = "最近収集したアイテム" const
string searchTitle = "名前で検索" const
string scrapTitle = "アイテムの解体" const
string scrapAction = "解体を実行" const
string moveTitle = "アイテムの移動" const
string moveAction = "移動を実行" const
string utilityRunning = "実行中" const
string utilityComplete = "完了" const
LTMN2:Properties cfg
LTMN2:System bridge
string nav = ""
string movie = ""
string phase = "boot"
int lap = 0
int token = 0
int delayedMove = 0
bool deferred = false
float closedAt
int checks = 0
int failures = 0
float openedAt
bool finished = false
bool pickup
bool inventory
float radius

Function Mark(string line)
    LTMN2:LootMan.LogEvent("holotape_smoke", "mark", line + " lap=" + lap + " t=" + Utility.GetCurrentRealTime(), 2)
EndFunction

Function Fail(string reason)
    If !finished
        finished = true
        ResumeReady()
        Mark("ERROR reason=" + reason + " final=1 checks=" + checks + " failed=" + failures)
    EndIf
EndFunction

Function Check(string name, bool ok, string observed)
    checks += 1
    If !ok
        failures += 1
    EndIf
    Mark("CHECK case=" + name + " ok=" + ok + " actual=" + observed)
EndFunction

Event OnInit()
    StartTimer(2.0, 1)
EndEvent

Event OnTimer(int id)
    If id == 1
        Mark("BOOT holotape")
        StartTimer(0.2, 2)
        Run()
    ElseIf id == 2
        float deadline = Utility.GetCurrentRealTime() + 260.0
        While !finished && Utility.GetCurrentRealTime() < deadline
            Mark("BEAT phase=" + phase)
            Utility.WaitMenuMode(1)
        EndWhile
        Fail("deadline")
    EndIf
EndEvent

Function Loaded(bool success, string menuName, string sourceVar, string destVar, string assetPath)
    If success && menuName == pip
        nav = destVar
    ElseIf success && menuName == hm
        movie = destVar
    EndIf
    Mark("LOADED menu=" + menuName + " success=" + success + " path=" + destVar)
EndFunction

bool Function SelectTape()
    string seen = UI.Invoke(pip, nav + ".inspectTape") as string
    int retry = 0
    While seen != "SELECTED" && retry < 8
        Utility.WaitMenuMode(0.15)
        seen = UI.Invoke(pip, nav + ".inspectTape") as string
        retry += 1
    EndWhile
    Mark("INVENTORY result=" + seen)
    Return seen == "SELECTED"
EndFunction

Function MenuInput(string direction)
    Var[] args = new Var[2]
    args[0] = direction
    args[1] = true
    UI.Invoke(hm, "root1.ProcessUserEvent", args)
    args[1] = false
    UI.Invoke(hm, "root1.ProcessUserEvent", args)
EndFunction

Function Edge(int code, bool down)
    Var[] args
    If down
        args = new Var[1]
        args[0] = code
        bridge.CallFunctionNoWait("OnKeyDown", args)
    Else
        args = new Var[2]
        args[0] = code
        args[1] = 0.12
        bridge.CallFunctionNoWait("OnKeyUp", args)
    EndIf
EndFunction

Function Button(int code)
    Edge(code, true)
    Utility.WaitMenuMode(0.13)
    Edge(code, false)
    Utility.WaitMenuMode(0.24)
EndFunction

Function StickDown()
    Var[] args = new Var[3]
    args[0] = 0.0
    args[1] = 1.0
    args[2] = 0.016
    UI.Invoke(hm, "root1.OnLeftStickInput", args)
    args[1] = 0.0
    UI.Invoke(hm, "root1.OnLeftStickInput", args)
EndFunction

Function KeyEdge(int code, bool down, bool shift = false, bool ctrl = false)
    Var[] args = new Var[4]
    args[0] = code
    args[1] = down
    args[2] = shift
    args[3] = ctrl
    int actual = UI.Invoke(hm, movie + ".sendKey", args) as int
    If actual != code && down
        Mark("KEY expected=" + code + " received=" + actual)
    EndIf
EndFunction

Function Key(int code, int count = 1, bool shift = false, bool ctrl = false)
    While count > 0
        KeyEdge(code, true, shift, ctrl)
        KeyEdge(code, false, shift, ctrl)
        count -= 1
        Utility.WaitMenuMode(0.13)
    EndWhile
EndFunction

bool Function Click(int x, int y)
    Var[] args = new Var[3]
    args[0] = x
    args[1] = y
    args[2] = true
    bool pressed = UI.Invoke(hm, movie + ".mouse", args) as bool
    args[2] = false
    bool released = UI.Invoke(hm, movie + ".mouse", args) as bool
    Return pressed && released
EndFunction

bool Function Wheel(int delta)
    Var[] args = new Var[3]
    args[0] = 100
    args[1] = 166
    args[2] = delta
    Return UI.Invoke(hm, movie + ".wheel", args) as bool
EndFunction

int Function Focused()
    Return UI.Invoke(hm, movie + ".focused") as int
EndFunction

string Function Title()
    Return UI.Invoke(hm, movie + ".title") as string
EndFunction

string Function Footer(int index)
    Var[] args = new Var[1]
    args[0] = index
    Return UI.Invoke(hm, movie + ".footer", args) as string
EndFunction

string Function Field(int row, int column = 1)
    Var[] args = new Var[2]
    args[0] = row
    args[1] = column
    Return UI.Invoke(hm, movie + ".field", args) as string
EndFunction

Function Snapshot(string name)
    string screen = UI.Invoke(hm, movie + ".screen") as string
    Mark("VIEW name=" + name + " focus=" + Focused() + " screen=" + screen)
EndFunction

Function ResumeReady()
    If deferred
        bridge.RegisterForExternalEvent("LTMN_ConfigReady", "HolotapeReady")
        deferred = false
    EndIf
EndFunction

; Only the fourth play delays initialization. Restore the subscription and
; wait for the production SWF's own retry. Never inject a synthetic snapshot.
Function MoveBeforeReady()
    float until = Utility.GetCurrentRealTime() + 2.0
    While movie == "" && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.05)
    EndWhile
    If movie != ""
        Snapshot("loading")
        int before = Focused()
        StickDown()
        int after = Focused()
        int session = UI.Get(hm, "root1.ltSession") as int
        Check("early_move", before == 0 && after == 1 && session == 0, before + "->" + after + " session=" + session)
    Else
        Check("early_move", false, "missing_observer")
    EndIf
    ResumeReady()
EndFunction

bool Function Play(bool early = false)
    phase = "play"
    lap += 1
    movie = ""
    If !SelectTape()
        Fail("selection")
        Return false
    EndIf
    If early
        deferred = true
        bridge.UnregisterForExternalEvent("LTMN_ConfigReady")
    EndIf
    string result = UI.Invoke(pip, nav + ".playTape") as string
    float until = Utility.GetCurrentRealTime() + 5.0
    While !UI.IsMenuOpen(hm) && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.02)
    EndWhile
    openedAt = Utility.GetCurrentRealTime()
    Mark("PLAY result=" + result + " tape=" + UI.IsMenuOpen(hm) + " terminal=" + UI.IsMenuOpen("TerminalMenu"))
    If result != "PLAY" || !UI.IsMenuOpen(hm)
        Fail("playback")
        Return false
    EndIf
    UI.Load(hm, "root1", "HolotapeSmoke.swf", self, "Loaded")
    If early
        MoveBeforeReady()
    EndIf
    until = openedAt + 8.0
    int current = 0
    While UI.IsMenuOpen(hm) && (current <= 0 || movie == "") && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.05)
        current = UI.Get(hm, "root1.ltSession") as int
    EndWhile
    Mark("READY token=" + current + " dt=" + (Utility.GetCurrentRealTime() - openedAt))
    If current <= 0 || current == token
        Fail("no_new_session")
        Return false
    ElseIf movie == ""
        Fail("probe_load")
        Return false
    EndIf
    token = current
    Snapshot("root")
    Return true
EndFunction

bool Function Returned()
    float until = Utility.GetCurrentRealTime() + 4.0
    While UI.IsMenuOpen(hm) && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.04)
    EndWhile
    closedAt = Utility.GetCurrentRealTime()
    float elapsed = closedAt - openedAt
    Utility.WaitMenuMode(0.55)
    bool ok = !UI.IsMenuOpen(hm) && UI.IsMenuOpen(pip) && SelectTape()
    Mark("RETURN ok=" + ok + " elapsed=" + elapsed)
    If !ok
        Fail("return_to_inventory")
    EndIf
    Return ok
EndFunction

bool Function StartPip()
    nav = ""
    UI.OpenMenu(pip)
    Utility.WaitMenuMode(2.1)
    Var[] args = new Var[1]
    args[0] = 1
    UI.Invoke(pip, "root1.Menu_mc.TryToSetPage", args)
    Utility.WaitMenuMode(0.7)
    args[0] = 3
    UI.Invoke(pip, "root1.Menu_mc.TryToSetTab", args)
    Utility.WaitMenuMode(0.8)
    UI.Load(pip, "root1", "HolotapeSmoke.swf", self, "Loaded")
    float until = Utility.GetCurrentRealTime() + 4.0
    While nav == "" && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.05)
    EndWhile
    If nav == ""
        Fail("navigator_load")
        Return false
    EndIf
    Return true
EndFunction

string Function SwitchText(bool enabled)
    If enabled
        Return "ON"
    EndIf
    Return "OFF"
EndFunction

Function General()
    phase = "general"
    bool enabled = cfg.EnableLootMan
    KeyEdge(13, true)
    Utility.WaitMenuMode(0.016)
    MenuInput("Accept")
    KeyEdge(13, false)
    Utility.WaitMenuMode(0.4)
    bool afterAccept = cfg.EnableLootMan
    string generalTitle = Title()
    string looting = Field(0)
    Check("enter_accept", generalTitle == "一般設定" && afterAccept == enabled && looting == SwitchText(enabled), generalTitle + " " + enabled + "->" + afterAccept + " row=" + looting)
    If afterAccept != enabled
        LTMN2:Config.SetBool("EnableLootMan", enabled)
    EndIf
    Snapshot("general")
    Key(40)
    string before = Field(1)
    Key(13)
    Utility.WaitMenuMode(0.8)
    string after = Field(1)
    Check("toggle", before == SwitchText(pickup) && after == SwitchText(!pickup) && cfg.DisplayPickupMessage != pickup, before + "->" + after + " stored=" + cfg.DisplayPickupMessage)

    If (UI.Invoke(hm, movie + ".title") as string) != "一般設定"
        Fail("general_navigation")
        Return
    EndIf
    int level = LTMN2:LootMan.GetLogLevel()
    string oldLevel = Field(5)
    bool first = Click(542, 444)
    bool second = Click(542, 444)
    string immediate = Field(5)
    Utility.WaitMenuMode(1.8)
    string settled = Field(5)
    int nativeLevel = LTMN2:LootMan.GetLogLevel()
    Check("rapid_click", first && second && level == 2 && nativeLevel == 0 && oldLevel == "Info" && immediate == "Trace" && immediate == settled, oldLevel + "->" + immediate + "->" + settled + " native=" + level + "->" + nativeLevel + " dispatch=" + first + "/" + second)
    If nativeLevel == 0
        Click(750, 444)
        Click(750, 444)
    ElseIf nativeLevel == 1
        Click(750, 444)
    EndIf
    Utility.WaitMenuMode(0.9)
    Check("restore_log", Field(5) == oldLevel && LTMN2:LootMan.GetLogLevel() == level, Field(5))
    Key(9)
EndFunction

Function RangeCheck(string name, float target)
    Utility.WaitMenuMode(0.9)
    float stored = cfg.LootingRange
    string value = Field(0)
    string expected = (target as int) + "M"
    Check(name, stored == target && value == expected, value + " stored=" + stored + " expected=" + expected)
EndFunction

Function Collection()
    phase = "collection"
    Key(40)
    Key(13, 2)
    Snapshot("collection")
    Key(39, 1, true)
    RangeCheck("shift_right", radius + 5.0)
    Key(39, 1, false, true)
    RangeCheck("ctrl_right", radius + 55.0)
    Key(9, 2)
EndFunction

Function Filters()
    phase = "filters"
    Key(40)
    Key(13)
    Key(40)
    Key(13)
    Snapshot("inventory")
    string firstPage = Field(0, 0)
    string before = Field(0)
    Key(13)
    Utility.WaitMenuMode(0.8)
    string after = Field(0)
    Check("filter", before == SwitchText(inventory) && after == SwitchText(!inventory) && cfg.EnableInventoryLootingOfALCH != inventory, before + "->" + after + " stored=" + cfg.EnableInventoryLootingOfALCH)
    int bit = Math.LogicalAnd(cfg.LootableInventoryItemType, cfg.ITEM_TYPE_ALCH)
    Check("filter_bit", (bit != 0) == !inventory, bit as string)
    Key(34)
    string secondPage = Field(0, 0)
    Snapshot("inventory_next")
    Key(33)
    Check("pages", firstPage != "" && secondPage != "" && secondPage != firstPage && Field(0, 0) == firstPage, firstPage + "/" + secondPage)
    Key(9, 2)
EndFunction

Function Utilities()
    phase = "utilities"
    Key(40)
    Key(13, 2)
    Key(40, 3)
    string actionLabel = Field(3, 0)
    Key(13)
    Snapshot("confirm")
    string prompt = UI.Invoke(hm, movie + ".title") as string
    bool cancel = Focused() == 0 && Field(0, 0) != ""
    Key(9)
    Check("cancel_move", actionLabel != "" && prompt == actionLabel && cancel && Focused() == 3 && Field(3, 0) == actionLabel, prompt + " focus=" + Focused())
    string actionPage = Title()
    bool correctPage = actionPage == moveTitle && actionLabel == moveAction && Focused() == 3
    If correctPage
        Key(82)
    EndIf
    Check("reset_skips_action", correctPage && Title() == actionPage && Field(3, 0) == actionLabel && Focused() == 3, Title() + " focus=" + Focused())
    Key(9, 2)
EndFunction

Function Hotkeys()
    phase = "hotkeys"
    Key(40)
    Key(13)
    string empty = Field(0, 2)
    Key(13)
    Key(240)
    Key(242)
    Snapshot("waiting")
    Check("ignore_alias", Field(0, 2) == "入力待ち", Field(0, 2))
    Check("capture_footer", Footer(7) == "" && Footer(8) == "取消", Footer(7) + "/" + Footer(8))
    KeyEdge(16, true, true)
    Key(80, 1, true)
    KeyEdge(16, false)
    Utility.WaitMenuMode(0.8)
    Check("combo", empty == "割当なし" && Field(0, 2) == "Shift+P", empty + "->" + Field(0, 2))
    Key(40)
    Key(13)
    Utility.WaitMenuMode(0.35)
    Key(17)
    Utility.WaitMenuMode(0.8)
    Check("solo", Field(1, 2) == "L Ctrl", Field(1, 2))
    StickDown()
    Utility.WaitMenuMode(0.3)
    Check("stick", Focused() == 2, Focused() as string)
    Button(276)
    Utility.WaitMenuMode(0.4)
    Snapshot("waiting_pad")
    Check("pad_wait", Field(2, 2) == "入力待ち", Field(2, 2))
    Button(278)
    Utility.WaitMenuMode(0.7)
    Snapshot("bindings")
    Check("pad_bind", Field(2, 2) == "X", Field(2, 2))
    Button(277)
    Button(277)
EndFunction

Function World()
    phase = "world"
    UI.CloseMenu(pip)
    Utility.WaitMenuMode(1.4)
    bool before = cfg.EnableLootMan
    Button(80)
    Utility.WaitMenuMode(0.5)
    Check("plain_p", !Utility.IsInMenuMode() && cfg.EnableLootMan == before, cfg.EnableLootMan as string)
    int i = 0
    While i < 2
        Edge(160, true)
        Utility.WaitMenuMode(0.16)
        Button(80)
        Edge(160, false)
        Utility.WaitMenuMode(1.0)
        Check("world_toggle_" + i, cfg.EnableLootMan != before, before + "->" + cfg.EnableLootMan)
        before = cfg.EnableLootMan
        i += 1
    EndWhile
    LTMN2:MCM mcmQuest = LTMN2:MCM.GetInstance()
    float startedAt = Utility.GetCurrentRealTime()
    mcmQuest.ToggleEnableLootMan()
    bool once = cfg.EnableLootMan
    float elapsed = Utility.GetCurrentRealTime() - startedAt
    mcmQuest.ToggleEnableLootMan()
    bool twice = cfg.EnableLootMan
    Check("world_rapid_mcm_toggle", !Utility.IsInMenuMode() && elapsed < 0.2 && once != before && twice == before, before + "->" + once + "->" + twice + " elapsed=" + elapsed)
    If twice != before
        LTMN2:Config.SetBool("EnableLootMan", before)
    EndIf
EndFunction

Function Replay()
    phase = "replay"
    Key(13)
    Snapshot("replay_general")
    Check("pickup_reopen", Field(1) == SwitchText(!pickup) && cfg.DisplayPickupMessage != pickup, Field(1))
    Key(9)
    Key(40, 2)
    Key(13)
    Key(40)
    Key(13)
    Check("filter_reopen", Field(0) == SwitchText(!inventory) && cfg.EnableInventoryLootingOfALCH != inventory, Field(0))
    Key(9, 2)
    Key(40, 2)
    Key(13)
    Snapshot("replay_keys")
    Check("bindings_reopen", Field(0, 2) == "Shift+P" && Field(1, 2) == "L Ctrl" && Field(2, 2) == "X", Field(0, 2) + "/" + Field(1, 2) + "/" + Field(2, 2))
    Key(46)
    Utility.WaitMenuMode(0.7)
    Check("unbind", Field(0, 2) == "割当なし" && Field(1, 2) == "L Ctrl", Field(0, 2))
    Key(9)
    Key(40)
    Key(13)
    Snapshot("system")
    Check("installed", Field(0) == "導入済み" && cfg.IsInstalled && cfg.IsInitialized, Field(0))
    Key(9)
    Key(38, 4)
    Key(13, 2)
    RangeCheck("range_reopen", radius + 55.0)
    Edge(275, true)
    Utility.WaitMenuMode(0.18)
    Button(268)
    Edge(275, false)
    RangeCheck("rb_left", radius + 5.0)
    Edge(274, true)
    Utility.WaitMenuMode(0.18)
    Button(268)
    Edge(274, false)
    RangeCheck("lb_left", radius)
    Button(277)
    Button(277)
    Button(277)
EndFunction

bool Function OpenInventoryFilters()
    Key(40, 2)
    Key(13)
    Key(40)
    Key(13)
    Return Title() == filterTitle && Field(0, 0) == chemsRow && Focused() == 0
EndFunction

Function ScrollFilters()
    phase = "scroll_filters"
    string oldLast = Field(5, 0)
    Key(40, 6)
    string downFirst = Field(0, 0)
    string downLast = Field(5, 0)
    int downFocus = Focused()
    Check("scroll_down", oldLast == keysRow && downFirst == ammoRow && downLast == junkRow && downFocus == 5, oldLast + "->" + downFirst + "/" + downLast + " focus=" + downFocus)
    Key(38, 5)
    string upEdge = Field(0, 0)
    int edgeFocus = Focused()
    Key(38)
    string upFirst = Field(0, 0)
    Check("scroll_up", upEdge == ammoRow && edgeFocus == 0 && upFirst == chemsRow && Focused() == 0, upEdge + "->" + upFirst + " focus=" + edgeFocus + "->" + Focused())

    bool down = Wheel(-1)
    string afterWheel = Field(0, 0)
    Check("wheel_down", down && afterWheel == ammoRow && Field(5, 0) == junkRow && Focused() == 0, afterWheel + " focus=" + Focused() + " dispatch=" + down)
    bool up = Wheel(1)
    string wheelBack = Field(0, 0)
    Check("wheel_up", up && afterWheel == ammoRow && wheelBack == chemsRow && Field(5, 0) == keysRow && Focused() == 0, afterWheel + "->" + wheelBack + " focus=" + Focused() + " dispatch=" + up)
EndFunction

bool Function InventoryFiltersAre(bool chems, bool ammoEnabled, bool weapons)
    Return cfg.EnableInventoryLootingOfALCH == chems && cfg.EnableInventoryLootingOfAMMO == ammoEnabled && cfg.EnableInventoryLootingOfWEAP == weapons
EndFunction

bool Function WaitInventoryFilters(bool chems, bool ammoEnabled, bool weapons)
    float until = Utility.GetCurrentRealTime() + 5.0
    While !InventoryFiltersAre(chems, ammoEnabled, weapons) && UI.IsMenuOpen(hm) && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.08)
    EndWhile
    Return InventoryFiltersAre(chems, ammoEnabled, weapons)
EndFunction

string Function InventoryFilterState()
    Return cfg.EnableInventoryLootingOfALCH + "/" + cfg.EnableInventoryLootingOfAMMO + "/" + cfg.EnableInventoryLootingOfWEAP
EndFunction

Function ResetIndividualFilters()
    phase = "reset_individual_filters"
    Key(38, 6)
    bool seeded = false
    If Title() == filterTitle && Field(0, 0) == chemsRow && Field(1, 0) == ammoRow && Focused() == 0
        Key(37)
        Key(40)
        Key(37)
        seeded = WaitInventoryFilters(false, false, true) && Field(0) == "OFF" && Field(1) == "OFF" && Focused() == 1
    EndIf
    Check("reset_single_seed", seeded, InventoryFilterState())

    bool keyboard = false
    If seeded
        Key(38)
        If Focused() == 0
            Key(82)
            keyboard = WaitInventoryFilters(true, false, true) && Field(0) == "ON" && Field(1) == "OFF"
        EndIf
    EndIf
    Check("reset_key_r", keyboard, InventoryFilterState() + " visible=" + Field(0) + "/" + Field(1))

    bool controller = false
    If seeded && Focused() == 0
        ; Dirty chems again so Y must restore ammo alone.
        Key(37)
        Key(40)
        If WaitInventoryFilters(false, false, true) && Focused() == 1
            Button(279)
            controller = WaitInventoryFilters(false, true, true) && Field(0) == "OFF" && Field(1) == "ON"
            ; Use the real physical-key callback to return to keyboard mode.
            Button(38)
        EndIf
    EndIf
    Check("reset_pad_y", controller, InventoryFilterState() + " visible=" + Field(0) + "/" + Field(1))
EndFunction

bool Function SeedCategoryReset()
    ; The old movie has no Reset Category footer. Leave its remaining settings alone.
    If Title() != filterTitle || Footer(7) != resetTitle || Field(0, 0) != chemsRow || Focused() != 0
        Return false
    EndIf
    Key(37)
    Key(40)
    Key(39)
    Key(40, 6)
    If Focused() != 5 || Field(0, 0) != apparelRow || Field(5, 0) != weaponsRow
        Return false
    EndIf
    Key(37)
    Return WaitInventoryFilters(false, true, false) && Field(5) == "OFF"
EndFunction

bool Function CategoryPrompt(int row)
    Return Title() == resetTitle && Focused() == row && Field(0, 0) == "キャンセル" && Field(1, 0) == "初期値に戻す" && Field(2, 0) == ""
EndFunction

bool Function OpenResetPrompt()
    ; Enter must never activate an unrelated action on an old or unexpected screen.
    If Title() != filterTitle || Field(0, 0) != apparelRow || Field(5, 0) != weaponsRow || Footer(7) != resetTitle || Focused() != 7
        Return false
    EndIf
    Key(13)
    Return CategoryPrompt(0)
EndFunction

Function ResetFilterCategory()
    phase = "reset_filter_category"
    bool seeded = SeedCategoryReset()
    Check("reset_category_seed", seeded, InventoryFilterState() + " first=" + Field(0, 0) + " last=" + Field(5, 0) + " footer=" + Footer(7))

    int downFocus = -1
    bool cancelled = false
    If seeded
        Key(40)
        downFocus = Focused()
        Key(37)
        If downFocus == 8 && OpenResetPrompt()
            Snapshot("reset_prompt")
            Key(13)
            Utility.WaitMenuMode(0.6)
            cancelled = Title() == filterTitle && Focused() == 7 && Field(0, 0) == apparelRow && Field(5) == "OFF" && InventoryFiltersAre(false, true, false)
        EndIf
    EndIf
    Check("reset_default_footer", downFocus == 8, "focus=" + downFocus + " footer=" + Footer(7))
    Check("reset_cancel_category", cancelled, Title() + " focus=" + Focused() + " stored=" + InventoryFilterState())

    string during = "not_run"
    bool restored = false
    If cancelled && OpenResetPrompt()
        Key(40)
        If CategoryPrompt(1)
            during = UI.Invoke(hm, movie + ".confirmFilterReset") as string
            restored = WaitInventoryFilters(true, true, true)
            Utility.WaitMenuMode(0.45)
            Snapshot("reset_result")
        EndIf
    EndIf
    Check("reset_blocks_edit", during == "BLOCKED", during)
    int mask = cfg.LootableInventoryItemType
    bool bits = Math.LogicalAnd(mask, cfg.ITEM_TYPE_ALCH) != 0 && Math.LogicalAnd(mask, cfg.ITEM_TYPE_WEAP) != 0
    Check("reset_category_defaults", restored && bits, InventoryFilterState() + " mask=" + mask)

    bool retained = restored && Title() == filterTitle && Field(0, 0) == apparelRow && Field(5, 0) == weaponsRow && Field(5) == "ON" && Focused() == 7
    Check("reset_keeps_view", retained, Title() + " first=" + Field(0, 0) + " last=" + Field(5, 0) + " focus=" + Focused())

    bool nextEdit = false
    If retained
        Key(38, 2)
        If Focused() == 4 && Field(4, 0) == junkRow && Field(4) == "ON" && cfg.EnableInventoryLootingOfMISC
            Key(37)
            Utility.WaitMenuMode(0.9)
            nextEdit = Field(4) == "OFF" && !cfg.EnableInventoryLootingOfMISC
        EndIf
    EndIf
    Check("reset_next_edit", nextEdit, Field(4) + " stored=" + cfg.EnableInventoryLootingOfMISC)
EndFunction

Function ReadReopenedFilters()
    phase = "reopen_filters"
    bool first = OpenInventoryFilters()
    Check("reset_reopen_first", first && Field(0) == "ON" && cfg.EnableInventoryLootingOfALCH, Field(0, 0) + "=" + Field(0) + " stored=" + cfg.EnableInventoryLootingOfALCH)
    If first
        Key(40, 7)
    EndIf
    bool bottom = first && Focused() == 5 && Field(5, 0) == weaponsRow && Field(4, 0) == junkRow
    Check("reset_reopen_last", bottom && Field(5) == "ON" && cfg.EnableInventoryLootingOfWEAP && Field(4) == "OFF" && !cfg.EnableInventoryLootingOfMISC, Field(5, 0) + "=" + Field(5) + " junk=" + Field(4))
    If bottom && !cfg.EnableInventoryLootingOfMISC
        Key(38)
        Key(39)
        Utility.WaitMenuMode(0.8)
    EndIf
    Check("reset_restore_fixture", bottom && Field(4) == "ON" && cfg.EnableInventoryLootingOfMISC, Field(4) + " stored=" + cfg.EnableInventoryLootingOfMISC)
EndFunction

ObjectReference Function PlaceLoot(Actor player, Form item, float distance)
    ObjectReference ref = player.PlaceAtMe(item, 1, true, true)
    If ref
        ref.MoveTo(player, distance, 0.0, 0.0)
        ref.EnableNoWait()
    EndIf
    Return ref
EndFunction

bool Function NearbyLoot(Actor player, ObjectReference ref)
    Return LootPresent(ref) && ref.GetParentCell() == player.GetParentCell() && ref.GetDistance(player) < cfg.LootingRange * 100.0
EndFunction

bool Function LootPresent(ObjectReference ref)
    Return ref && !ref.IsDisabled() && !ref.IsDeleted()
EndFunction

Function RemoveFixture(ObjectReference ref)
    If LootPresent(ref)
        ref.DisableNoWait()
        ref.Delete()
    EndIf
EndFunction

Function AutomaticPickup(Actor player, Form pencil, Form water, bool includeWater)
    ObjectReference supply = cfg.LootManWorkshopRef
    int pencilBefore = supply.GetItemCount(pencil)
    int waterBefore = supply.GetItemCount(water)
    Mark("SEED menu=" + Utility.IsInMenuMode() + " water=" + includeWater)
    ObjectReference pencilRef = PlaceLoot(player, pencil, 48.0)
    ObjectReference waterRef
    If includeWater
        waterRef = PlaceLoot(player, water, 72.0)
    EndIf
    Utility.WaitMenuMode(0.35)
    bool ready = NearbyLoot(player, pencilRef) && (!includeWater || NearbyLoot(player, waterRef))
    Mark("PLACED ready=" + ready + " enabled=" + cfg.EnableLootMan)
    If ready
        LTMN2:Config.SetBool("EnableLootMan", true)
        bridge.ResetLootingTimer()
        float until = Utility.GetCurrentRealTime() + 8.0
        While (supply.GetItemCount(pencil) == pencilBefore || (includeWater && supply.GetItemCount(water) == waterBefore)) && Utility.GetCurrentRealTime() < until
            Utility.WaitMenuMode(0.15)
        EndWhile
        LTMN2:Config.SetBool("EnableLootMan", false)
    EndIf
    int pencils = supply.GetItemCount(pencil) - pencilBefore
    int drinks = supply.GetItemCount(water) - waterBefore
    bool remaining = LootPresent(pencilRef) || LootPresent(waterRef)
    RemoveFixture(pencilRef)
    RemoveFixture(waterRef)
    Check("history_automatic_pickup_" + (includeWater as int), ready && !remaining && pencils == 1 && drinks == (includeWater as int), "ready=" + ready + " remaining=" + remaining + " pencils=" + pencils + " water=" + drinks)
EndFunction

Function SeedRecentLoot(Actor player, Form pencil, Form water)
    phase = "history_automatic_pickup"
    bool enabled = cfg.EnableLootMan
    bool deliverToPlayer = cfg.LootIsDeliverToPlayer
    LTMN2:Config.SetBool("EnableLootMan", false)
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", false)
    AutomaticPickup(player, pencil, water, true)
    AutomaticPickup(player, pencil, water, false)
    LTMN2:Config.SetBool("LootIsDeliverToPlayer", deliverToPlayer)
    LTMN2:Config.SetBool("EnableLootMan", enabled)
EndFunction

Function SeedSkippedLoot(Actor player, Form suit, Form safeBase)
    phase = "history_skipped"
    bool enabled = cfg.EnableLootMan
    LTMN2:Config.SetBool("EnableLootMan", false)
    ObjectReference parcel = PlaceLoot(player, suit, 60.0)
    ObjectReference box = PlaceLoot(player, safeBase, 95.0)
    ObjectReference locked = PlaceLoot(player, safeBase, 140.0)
    box.RemoveAllItems()
    box.AddItem(suit, 1, true)
    locked.SetLockLevel(1)
    locked.Lock(true)
    int pins = player.GetItemCount(cfg.BobbyPin)
    If pins > 0
        player.RemoveItem(cfg.BobbyPin, pins, true, cfg.TemporaryContainerRef)
    EndIf
    Utility.WaitMenuMode(0.6)
    ; No workshop pin source in these passes. Repeated scans must keep the
    ; loose package and the identical item inside the safe on separate rows.
    int pass = 0
    While pass < 3
        LTMN2:LootMan.LootNearbyEnabledReferences(player, cfg.LootManRef, cfg.ActivatorRef, None, bridge.GetEnabledLootingFormTypeMask(), cfg.LootableInventoryItemType, false, false, true, cfg.BobbyPin, cfg.Locksmith01, cfg.Locksmith02, cfg.Locksmith03, cfg.Locksmith04)
        Utility.WaitMenuMode(0.25)
        pass += 1
    EndWhile
    string[] rows = LTMN2:LootMan.GetRecentSkippedItems()
    int loose = rows.Find("1:" + LTMN2:LootMan.GetHexID(parcel) + ":" + suit.GetName())
    int inside = rows.Find("1:" + LTMN2:LootMan.GetHexID(box) + ":" + suit.GetName() + "\n" + safeBase.GetName())
    int noPins = rows.Find("2:" + LTMN2:LootMan.GetHexID(locked) + ":" + safeBase.GetName())
    Check("skipped_package", loose >= 0 && inside >= 0 && LootPresent(parcel) && box.GetItemCount(suit) == 1, "loose=" + loose + " inside=" + inside)
    Check("skipped_pins", noPins >= 0 && locked.IsLocked(), "locked=" + noPins + " entries=" + rows.Length)
    If pins > 0
        cfg.TemporaryContainerRef.RemoveItem(cfg.BobbyPin, pins, true, player)
    EndIf
    RemoveFixture(locked)
    RemoveFixture(box)
    RemoveFixture(parcel)
    LTMN2:Config.SetBool("EnableLootMan", enabled)
EndFunction

Function SkippedLoot(string suit, string safeName)
    phase = "history_skipped_readback"
    bool opened = OpenNamedRow("システム") && OpenNamedRow("最近取得できなかったもの")
    float until = Utility.GetCurrentRealTime() + 5.0
    While opened && Field(0, 0) == "履歴を読み込み中…" && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.08)
    EndWhile
    opened = opened && Field(0, 0) == "理由" && Field(1, 0) == searchTitle
    Check("skipped_open", opened, "screen=" + Title())
    bool pins = false
    bool filtered = false
    If opened
        Key(39, 2)
        Snapshot("skipped_pins")
        pins = Field(0) == "ロックピック不足" && Field(2, 0) == safeName && Field(2) == Field(0)
        Key(37)
        Key(40)
        Key(13)
        If SetDisplaySample("新品")
            Key(13)
            Snapshot("skipped_packages")
            filtered = Field(0) == "除外対象" && Field(1) == "新品" && Field(2, 0) == suit && Field(3, 0) == suit && Field(4, 0) == ""
        EndIf
    EndIf
    Check("skipped_reason", pins, "safe=" + safeName)
    Check("skipped_search", filtered, "package=" + suit)
    BackToRoot()
EndFunction

bool Function OpenNamedRow(string label)
    int attempts = 0
    While attempts < 8
        int row = Focused()
        If row >= 0 && row < 6 && Field(row, 0) == label
            Key(13)
            Return true
        ElseIf row == 8
            Return false
        EndIf
        Key(40)
        attempts += 1
    EndWhile
    Return false
EndFunction

Function BackToRoot()
    int attempts = 0
    While UI.IsMenuOpen(hm) && Title() != rootTitle && attempts < 4
        Key(9)
        attempts += 1
    EndWhile
EndFunction

bool Function OpenRecentLoot()
    If Title() != rootTitle || !OpenNamedRow("システム") || Title() != "システム" || Field(1, 0) != historyTitle
        Return false
    EndIf
    ; Establish that this movie also receives vertical menu events.
    MenuInput("Down")
    If Focused() != 1
        Return false
    EndIf
    Key(13)
    float until = Utility.GetCurrentRealTime() + 5.0
    While UI.IsMenuOpen(hm) && Title() == historyTitle && Field(0, 0) == "履歴を読み込み中…" && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.08)
    EndWhile
    Return Title() == historyTitle && Field(0, 0) == "カテゴリ" && Field(1, 0) == searchTitle
EndFunction

int Function HistoryCount(string itemName)
    Var[] args = new Var[1]
    args[0] = itemName
    Return UI.Invoke(hm, movie + ".historyItemCount", args) as int
EndFunction

string Function PickPencilCharacter(string pencil, string water)
    Var[] args = new Var[2]
    args[0] = pencil
    args[1] = water
    string previous = ""
    string page = UI.Invoke(hm, movie + ".screen") as string
    While UI.IsMenuOpen(hm) && page != previous && Title() == searchTitle
        string query = UI.Invoke(hm, movie + ".chooseHistoryCharacter", args) as string
        If query != ""
            Return query
        EndIf
        previous = page
        Key(34)
        page = UI.Invoke(hm, movie + ".screen") as string
    EndWhile
    Return ""
EndFunction

bool Function EditSearch()
    If Title() != historyTitle || Focused() != 1 || Field(1, 0) != searchTitle
        Return false
    EndIf
    Key(13)
    Return Title() == searchTitle && Focused() == 0
EndFunction

string Function SearchDraft()
    Return UI.Invoke(hm, movie + ".searchText") as string
EndFunction

bool Function SearchShows(string value, bool tail = false)
    Var[] args = new Var[2]
    args[0] = value
    args[1] = tail
    Return UI.Invoke(hm, movie + ".searchShows", args) as bool
EndFunction

Function SearchShot(string stateName)
    Var[] args = new Var[1]
    args[0] = "input"
    Mark("FORMAT " + stateName + " input " + (UI.Invoke(hm, movie + ".searchFormat", args) as string))
    args[0] = "label"
    Mark("FORMAT " + stateName + " label " + (UI.Invoke(hm, movie + ".searchFormat", args) as string))
    args[0] = "title"
    Mark("FORMAT " + stateName + " title " + (UI.Invoke(hm, movie + ".searchFormat", args) as string))
    Mark("SHOT " + stateName)
    Utility.WaitMenuMode(1.5)
EndFunction

bool Function SearchMenuKeys()
    ; Simulate the menu aliases on both sides of the corresponding raw keys.
    MenuInput("Up")
    Key(87)
    Key(65)
    MenuInput("Left")
    Key(83)
    MenuInput("Down")
    bool stayed = Focused() == 0
    MenuInput("Right")
    Key(68)
    MenuInput("Accept")
    bool changed = UI.Invoke(hm, movie + ".typeSearchE") as bool
    Utility.WaitMenuMode(0.25)
    If Title() != searchTitle
        Return false
    EndIf
    Key(32)
    MenuInput("Jump")
    Utility.WaitMenuMode(0.25)
    If Title() != searchTitle
        Return false
    EndIf
    Key(49)
    Key(189)
    Return stayed && changed && Focused() == 0 && SearchDraft() == "wasde 1-"
EndFunction

Function TypePencil()
    ; Type enpitsu through the raw keyboard path without a change event.
    Key(69)
    Key(78)
    Key(80)
    Key(73)
    Key(84)
    Key(83)
    Key(85)
EndFunction

Function KeyboardSearch(string query, string pencil, string water, int expectedPencils, int expectedWater)
    phase = "history_keyboard"
    bool editing = EditSearch()
    bool focusedInput = editing && query != "" && SearchDraft() == query
    Check("history_input_focus", focusedInput, "opened=" + editing)
    If editing
        Key(46)
        ; Optional external character-delivery observation. Only wait with an
        ; empty focused product input, and never record its raw contents.
        If SearchDraft() == ""
            Mark("TEXT_PROBE_READY")
            Utility.WaitMenuMode(4.0)
            Mark("TEXT_PROBE_RESULT " + (UI.Invoke(hm, movie + ".probeResult") as string))
            Key(46)
        EndIf
    EndIf

    bool buttons = editing && Footer(7) == "検索結果を表示" && Footer(8) == "取消"
    Check("history_search_actions", buttons, "apply=" + Footer(7) + " cancel=" + Footer(8))
    bool kana = false
    bool keyboardApply = false
    bool padApply = false
    If Title() == searchTitle && Field(0) == "かな"
        TypePencil()
        kana = SearchDraft() == "えんぴつ"
        ; Enter must always submit, even when the erase row has focus.
        Key(40)
        bool eraseRow = Focused() == 1
        Key(13)
        Utility.WaitMenuMode(0.25)
        keyboardApply = eraseRow && Title() == historyTitle && Field(1) == "えんぴつ" && HistoryCount(pencil) == expectedPencils && HistoryCount(water) == 0
        If EditSearch()
            Key(46)
            Var[] original = new Var[1]
            original[0] = query
            UI.Invoke(hm, movie + ".changeSearch", original)
            StickDown()
            Button(278)
            padApply = Title() == historyTitle && Field(1) == query
            If padApply
                Button(13)
            EndIf
        EndIf
        If Title() == searchTitle
            Key(46)
            Key(113) ; F2 switches to literal input for the remaining checks.
        EndIf
    EndIf
    Check("history_kana_typing", kana, "edit=" + editing)
    Check("history_enter_from_erase", keyboardApply, "entered=" + kana)
    Check("history_pad_confirm", padApply, "title=" + Title())
    bool changed = false
    If Title() == searchTitle
        Var[] args = new Var[1]
        args[0] = "えんぴつ-1"
        changed = UI.Invoke(hm, movie + ".changeSearch", args) as bool
        Utility.WaitMenuMode(0.15)
        changed = changed && (UI.Invoke(hm, movie + ".noSearchMatches") as bool)
        Key(8)
        changed = changed && SearchDraft() == "えんぴつ-"
        Key(46)
        changed = changed && SearchDraft() == ""
    EndIf
    Check("history_input_change", changed, "title=" + Title())
    bool aliases = Title() == searchTitle && SearchMenuKeys()
    Check("history_menu_keys", aliases, "title=" + Title() + " focus=" + Focused())
    Key(46)
    bool mixed = UI.Invoke(hm, movie + ".mixedSearchKeys") as bool
    Utility.WaitMenuMode(0.25)
    Check("history_mixed_keys", mixed && SearchDraft() == "ep", "matched=" + (SearchDraft() == "ep"))

    bool takeover = false
    If Title() == searchTitle
        Key(46)
        ; The Down alias can precede the physical D-pad event from Papyrus.
        ; S also emits this alias, so the alias alone must not navigate.
        MenuInput("Down")
        bool stayed = Focused() == 0
        Button(267)
        Utility.WaitMenuMode(0.3)
        bool pad = Focused() == 1
        Check("history_first_dpad", stayed && pad, "stayed=" + stayed + " focus=" + Focused())
        If !pad
            StickDown()
            pad = Focused() == 1
        EndIf
        Key(80)
        Button(80)
        takeover = pad && Focused() == 0 && SearchDraft() == "p"
        If !takeover
            ; Older movies ignore P in pad mode. Restore keyboard navigation.
            Button(38)
        EndIf
    EndIf
    Check("history_pad_to_keyboard", takeover, "focus=" + Focused())
    If Title() == searchTitle
        Key(9)
    EndIf
    bool cancelled = Title() == historyTitle && Field(1) == query && SearchDraft() == "NO_INPUT"
    Check("history_keyboard_cancel", cancelled, "title=" + Title())

    bool submitted = false
    If EditSearch()
        Key(46)
        TypePencil()
        If Title() == searchTitle && Focused() == 0
            Key(13)
            Utility.WaitMenuMode(0.25)
            submitted = Title() == historyTitle && Field(1) == "enpitsu" && SearchDraft() == "NO_INPUT"
            submitted = submitted && HistoryCount(pencil) == expectedPencils && HistoryCount(water) == 0
        EndIf
        If EditSearch()
            Key(46)
            Key(13)
            submitted = submitted && Title() == historyTitle && Field(1) == "検索" && HistoryCount(water) == expectedWater
        Else
            submitted = false
        EndIf
    EndIf
    Check("history_romaji_search", submitted, "item=" + pencil + " title=" + Title())
EndFunction

Function KanjiSearch(string pencil, string water, int expectedWater)
    phase = "history_kanji"
    bool converted = false
    bool restored = false
    bool matched = false
    bool kanaShown = false
    bool kanjiShown = false
    bool undoShown = false
    If EditSearch()
        Key(46)
        If Field(0) == "英数"
            Key(113)
        EndIf
        If Field(0) == "かな"
            ; jirai -> じらい. Cycle the conversion without leaving the editor.
            Key(74)
            Key(73)
            Key(82)
            Key(65)
            Key(73)
            bool typed = SearchDraft() == "じらい"
            SearchShot("kana")
            kanaShown = Title() == searchTitle && SearchShows("じらい")
            Key(32)
            ; Space starts an asynchronous request. Do not measure just the
            ; first key frame while the VM is still waiting for the response.
            int retries = 0
            While retries < 32 && SearchDraft() == "じらい"
                Utility.WaitMenuMode(0.1)
                retries += 1
            EndWhile
            converted = typed && SearchDraft() == "地雷"
            If Title() == searchTitle
                SearchShot("kanji")
                kanjiShown = SearchShows("地雷")
                Key(32)
                restored = converted && SearchDraft() == "じらい"
                SearchShot("undo")
                undoShown = Title() == searchTitle && SearchShows("じらい")
            EndIf
        EndIf
    EndIf
    Check("history_kanji_conversion", converted, "title=" + Title())
    Check("history_kanji_restore", restored, "title=" + Title())
    Check("history_display_kana", kanaShown, "title=" + Title())
    Check("history_display_kanji", kanjiShown, "title=" + Title())
    Check("history_display_undo", undoShown, "title=" + Title())

    ; Test reading lookup independently, without converting mizu to 水.
    ; The area can also contain dirty water, so check the seeded item by name.
    If Title() == historyTitle
        EditSearch()
    EndIf
    If Title() == searchTitle && Field(0) == "かな"
        Key(46)
        Key(77)
        Key(73)
        Key(90)
        Key(85)
        bool reading = SearchDraft() == "みず"
        Key(13)
        Utility.WaitMenuMode(0.25)
        matched = reading && Title() == historyTitle && Field(1) == "みず" && HistoryCount(water) == expectedWater && HistoryCount(pencil) == 0
    EndIf
    Check("history_kanji_reading", matched, "item=" + water + " title=" + Title())
EndFunction

bool Function SetDisplaySample(string value)
    Var[] args = new Var[1]
    args[0] = value
    bool changed = UI.Invoke(hm, movie + ".changeSearch", args) as bool
    Utility.WaitMenuMode(0.15)
    Return changed && Title() == searchTitle && SearchDraft() == value
EndFunction

Function SearchDisplay()
    phase = "history_display"
    bool tailShown = false
    bool cleared = false
    bool cancelled = false
    string original = Field(1)
    If EditSearch()
        string sample = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめも末尾１２"
        tailShown = SetDisplaySample(sample) && SearchShows("末尾１２", true)
        bool beforeClear = SetDisplaySample("消去前") && SearchShows("消去前")
        Key(46)
        cleared = beforeClear && Title() == searchTitle && SearchDraft() == "" && SearchShows("")
        bool beforeCancel = SetDisplaySample("取消前") && SearchShows("取消前")
        If Title() == searchTitle
            Key(9)
        EndIf
        cancelled = beforeCancel && Title() == historyTitle && Field(1) == original && SearchShows("")
    EndIf
    Check("history_display_tail", tailShown, "title=" + Title())
    Check("history_display_clear", cleared, "title=" + Title())
    Check("history_display_cancel", cancelled, "title=" + Title())
EndFunction

Function RecentLoot(string pencil, string water, int[] baseline)
    phase = "history_readback"
    int expectedPencils = baseline[0] + 2
    int expectedWater = baseline[1] + 1
    int pencils = -1
    int drinks = -1
    bool all = false
    bool category = false
    string query = ""
    bool filtered = false
    If OpenRecentLoot()
        float until = Utility.GetCurrentRealTime() + 6.0
        While UI.IsMenuOpen(hm) && Utility.GetCurrentRealTime() < until && (pencils != expectedPencils || drinks != expectedWater)
            pencils = HistoryCount(pencil)
            drinks = HistoryCount(water)
            Utility.WaitMenuMode(0.08)
        EndWhile
        all = baseline[0] >= 0 && baseline[1] >= 0 && Field(0) == "すべて" && pencils == expectedPencils && drinks == expectedWater
        Snapshot("history_all")

        If Focused() == 0
            Key(39)
            category = Field(0) == chemsRow && HistoryCount(pencil) == 0 && HistoryCount(water) == expectedWater
            Snapshot("history_category")
            Key(37)
            Key(40)
            If Field(0) == "すべて" && Focused() == 1 && Field(1, 0) == searchTitle
                Key(13)
                query = PickPencilCharacter(pencil, water)
                If query != ""
                    Var[] args = new Var[1]
                    args[0] = "検索結果を表示"
                    bool submitted = UI.Invoke(hm, movie + ".clickText", args) as bool
                    Utility.WaitMenuMode(0.3)
                    filtered = submitted && Title() == historyTitle && Field(1) == query && HistoryCount(pencil) == expectedPencils && HistoryCount(water) == 0
                    Snapshot("history_search")
                EndIf
            EndIf
        EndIf
    EndIf
    Check("history_aggregate", all, "pencils=" + baseline[0] + "->" + pencils + " water=" + baseline[1] + "->" + drinks)
    Check("history_category", category, "title=" + Title())
    Check("history_name_search", filtered, "query=" + query + " visible=" + Field(1))
    KeyboardSearch(query, pencil, water, expectedPencils, expectedWater)
    KanjiSearch(pencil, water, expectedWater)
    SearchDisplay()
    BackToRoot()
EndFunction

bool Function OpenScrapPrompt()
    If !OpenNamedRow("ユーティリティ") || Title() != "ユーティリティ" || !OpenNamedRow(scrapTitle) || Title() != scrapTitle
        Return false
    EndIf
    ; This disposable run starts with Player and All. Select the dedicated
    ; LootMan inventory and Junk, and verify the settings before we confirm.
    Key(39)
    Key(40)
    Key(39, 3)
    Key(40)
    Utility.WaitMenuMode(1.0)
    If Focused() != 2 || Field(0) != "LootMan" || Field(1) != "ジャンク" || Field(2, 0) != scrapAction
        Return false
    EndIf
    Key(13)
    Snapshot("scrap_confirm")
    If Title() != scrapAction || Focused() != 0 || Field(0, 0) != "キャンセル"
        Return false
    EndIf
    Key(40)
    Return true
EndFunction

bool Function OpenMovePrompt()
    If !UI.IsMenuOpen(hm) || Title() != "ユーティリティ" || Focused() != 1 || Field(0, 0) != moveTitle
        Return false
    EndIf
    Key(38)
    If !OpenNamedRow(moveTitle) || Title() != moveTitle || Focused() != 0
        Return false
    EndIf
    ; Move the remaining water to the player and leave the scrap yields in storage.
    Key(39)
    Key(40)
    Key(37)
    Key(40)
    Key(39, 3)
    Key(40)
    Utility.WaitMenuMode(1.0)
    If Focused() != 3 || Field(0) != "LootMan" || Field(1) != "プレイヤー" || Field(2) != chemsRow || Field(3, 0) != moveAction
        Return false
    EndIf
    Key(13)
    Snapshot("move_confirm")
    If Title() != moveAction || Focused() != 0 || Field(0, 0) != "キャンセル"
        Return false
    EndIf
    Key(40)
    Return true
EndFunction

bool Function CheckUtilityProgress(string operation, string page, bool ready)
    string started = "NO_PROMPT"
    string ended = ""
    If ready
        Var[] args = new Var[1]
        args[0] = operation
        started = UI.Invoke(hm, movie + ".confirmUtility", args) as string
        float until = Utility.GetCurrentRealTime() + 8.0
        ; Older movies close on confirmation. Stop polling as soon as they do.
        While UI.IsMenuOpen(hm) && ended != utilityComplete && Utility.GetCurrentRealTime() < until
            ended = UI.Invoke(hm, movie + ".utilityProgress") as string
            Utility.WaitMenuMode(0.05)
        EndWhile
    EndIf
    bool sameTape = UI.IsMenuOpen(hm) && (UI.Get(hm, "root1.ltSession") as int) == token && Title() == page
    Check(operation + "_running", started == utilityRunning, started)
    Check(operation + "_completed_in_same_tape", ended == utilityComplete && sameTape, ended + " same=" + sameTape + " open=" + UI.IsMenuOpen(hm))
    Return sameTape
EndFunction

Function ReturnFromUtility(string operation, bool sameTape)
    bool returned = false
    If sameTape && UI.IsMenuOpen(hm)
        Snapshot(operation + "_result")
        Key(9)
        returned = UI.IsMenuOpen(hm) && (UI.Get(hm, "root1.ltSession") as int) == token && Title() == "ユーティリティ"
    EndIf
    Check(operation + "_navigation_after_completion", returned, "open=" + UI.IsMenuOpen(hm))
EndFunction

Function ScrapInTape(Form pencil, Form water, Form lead, Form wood)
    phase = "scrap_in_tape"
    ObjectReference supply = cfg.LootManWorkshopRef
    int pencilBefore = supply.GetItemCount(pencil)
    int waterBefore = supply.GetItemCount(water)
    int leadBefore = supply.GetItemCount(lead)
    int woodBefore = supply.GetItemCount(wood)
    bool prompt = OpenScrapPrompt()
    bool sameTape = CheckUtilityProgress("scrap", scrapTitle, prompt && pencilBefore >= 2 && waterBefore >= 1)
    int pencilAfter = supply.GetItemCount(pencil)
    int waterAfter = supply.GetItemCount(water)
    int leadDelta = supply.GetItemCount(lead) - leadBefore
    int woodDelta = supply.GetItemCount(wood) - woodBefore
    ; Other junk picked up in the area can also yield lead and wood.
    Check("scrap_inventory", pencilBefore >= 2 && pencilAfter == 0 && waterBefore >= 1 && waterAfter == waterBefore && leadDelta >= pencilBefore && woodDelta >= pencilBefore, "pencils=" + pencilBefore + "->" + pencilAfter + " water=" + waterBefore + "->" + waterAfter + " lead=" + leadDelta + " wood=" + woodDelta)
    ReturnFromUtility("scrap", sameTape)
EndFunction

Function MoveInTape(Actor player, Form water, Form lead, Form wood)
    phase = "move_in_tape"
    ObjectReference supply = cfg.LootManWorkshopRef
    int stored = supply.GetItemCount(water)
    int carried = player.GetItemCount(water)
    int leadBefore = supply.GetItemCount(lead)
    int woodBefore = supply.GetItemCount(wood)
    bool prompt = OpenMovePrompt()
    bool sameTape = CheckUtilityProgress("move", moveTitle, prompt && stored >= 1)
    int remaining = supply.GetItemCount(water)
    int received = player.GetItemCount(water) - carried
    bool materials = supply.GetItemCount(lead) == leadBefore && supply.GetItemCount(wood) == woodBefore
    Check("move_inventory", stored >= 1 && remaining == 0 && received == stored && materials, "water=" + stored + "->" + remaining + " received=" + received + " materials=" + materials)
    ReturnFromUtility("move", sameTape)
EndFunction

Function ObserveMove(string actionName, int session, int request)
    If actionName == "MoveItems" && session == token
        delayedMove = request
    EndIf
EndFunction

; Intercept a second move after the real transfer. No inventory operation
; should be authorized by a positive ACK after the visible timeout.
Function LateMoveAck()
    phase = "late_move"
    bool refused = false
    If Title() == "ユーティリティ" && OpenNamedRow(moveTitle) && Title() == moveTitle
        Key(40, 3)
        Key(13)
        Key(40)
        bridge.UnregisterForExternalEvent("LTMN_ConfigAction")
        RegisterForExternalEvent("LTMN_ConfigAction", "ObserveMove")
        Var[] args = new Var[1]
        args[0] = "move"
        string started = UI.Invoke(hm, movie + ".confirmUtility", args) as string
        Utility.WaitMenuMode(2.8)
        bool timedOut = UI.Invoke(hm, movie + ".actionTimedOut") as bool
        If started == utilityRunning && delayedMove > 0 && timedOut
            Var[] ack = new Var[4]
            ack[0] = token
            ack[1] = delayedMove
            ack[2] = 0
            ack[3] = true
            bool authorized = UI.Invoke(hm, "root1.ltAck", ack) as bool
            refused = !authorized && Title() == moveTitle && (UI.Invoke(hm, movie + ".utilityProgress") as string) != utilityRunning
        EndIf
        UnregisterForExternalEvent("LTMN_ConfigAction")
        bridge.RegisterForExternalEvent("LTMN_ConfigAction", "HolotapeAction")
    EndIf
    Check("late_move_refused", refused, "request=" + delayedMove)
EndFunction

Function Run()
    Actor player = Game.GetPlayer()
    cfg = LTMN2:Properties.GetInstance()
    bridge = LTMN2:System.GetInstance()
    Form tape = Game.GetFormFromFile(0xFB6, "LootMan.esp")
    If !cfg || !bridge || !tape
        Fail("missing_forms")
        Return
    EndIf
    If player.GetItemCount(cfg.Pipboy) == 0
        player.AddItem(cfg.Pipboy, 1, true)
    EndIf
    player.EquipItem(cfg.Pipboy, false, true)
    float until = Utility.GetCurrentRealTime() + 55.0
    While (!cfg.IsInitialized || UI.IsMenuOpen("LoadingMenu") || player.GetItemCount(tape) < 1) && Utility.GetCurrentRealTime() < until
        Utility.WaitMenuMode(0.4)
    EndWhile
    pickup = cfg.DisplayPickupMessage
    inventory = cfg.EnableInventoryLootingOfALCH
    radius = cfg.LootingRange
    Mark("START init=" + cfg.IsInitialized + " count=" + player.GetItemCount(tape) + " pickup=" + pickup + " inventory=" + inventory + " radius=" + radius)
    If !cfg.IsInitialized || player.GetItemCount(tape) != 1
        Fail("init_or_grant")
        Return
    EndIf
    Form pencil = Game.GetFormFromFile(0x59AF8, "Fallout4.esm")
    Form water = Game.GetFormFromFile(0x366C0, "Fallout4.esm")
    Form lead = Game.GetFormFromFile(0xAEC63, "Fallout4.esm")
    Form wood = Game.GetFormFromFile(0x731A3, "Fallout4.esm")
    If !pencil || !water || !lead || !wood || !cfg.LootManWorkshopRef
        Fail("missing_loot_fixtures")
        Return
    EndIf
    ; Seed before opening any UI. Gameplay timers can remain paused on a
    ; background client even after closing a programmatically opened Pip-Boy.
    ; Give the initial area scan time to collect loose and container loot
    ; before measuring the two exact deltas from our own placed references.
    phase = "history_area_scan"
    bridge.ResetLootingTimer()
    Utility.WaitMenuMode(5.0)
    int[] baseline = new int[2]
    baseline[0] = cfg.LootManWorkshopRef.GetItemCount(pencil)
    baseline[1] = cfg.LootManWorkshopRef.GetItemCount(water)
    SeedRecentLoot(player, pencil, water)
    Form suit = Game.GetFormFromFile(0x98E9D, "Fallout4.esm")
    Form safeBase = Game.GetFormFromFile(0x21A172, "Fallout4.esm")
    SeedSkippedLoot(player, suit, safeBase)
    Utility.WaitMenuMode(1.2)
    If !StartPip() || !Play()
        Return
    EndIf
    Check("initial", Focused() == 0 && Field(0, 0) == "一般設定", Field(0, 0))
    int i = 0
    While i < 7
        MenuInput("Down")
        i += 1
    EndWhile
    Check("footer", Focused() == 8, Focused() as string)
    float pressedAt = Utility.GetCurrentRealTime()
    Button(276)
    If !Returned()
        Return
    EndIf
    Check("fast_close", closedAt - openedAt < 5.0 && closedAt - pressedAt < 1.5, closedAt - pressedAt + " sinceOpen=" + (closedAt - openedAt))
    If !Play()
        Return
    EndIf
    General()
    If finished
        Return
    EndIf
    Collection()
    If finished
        Return
    EndIf
    Filters()
    If finished
        Return
    EndIf
    Utilities()
    If finished
        Return
    EndIf
    Hotkeys()
    If !Returned()
        Return
    EndIf
    If finished
        Return
    EndIf
    World()
    If !StartPip() || !Play()
        Return
    EndIf
    If finished
        Return
    EndIf
    Replay()
    If !Returned()
        Return
    EndIf
    If finished || !Play(true)
        Return
    EndIf
    Utility.WaitMenuMode(0.7)
    Check("early_focus", Focused() == 1, Focused() as string)
    Button(277)
    If !Returned() || !Play()
        Return
    EndIf
    ; Commit by mouse, back out at once, then check that the change was flushed.
    Key(13)
    bool dispatched = Click(630, 222)
    Key(9, 2)
    If !Returned()
        Return
    EndIf
    Check("click_close", dispatched && cfg.DisplayPickupMessage == pickup, cfg.DisplayPickupMessage as string)
    If !Play()
        Return
    EndIf
    Key(13)
    Utility.WaitMenuMode(0.7)
    Check("click_reopen", Field(1) == SwitchText(pickup) && cfg.DisplayPickupMessage == pickup, Field(1))
    Key(9, 2)
    If !Returned()
        Return
    EndIf

    If !Play()
        Return
    EndIf
    If !OpenInventoryFilters()
        Fail("reset_filter_navigation")
        Return
    EndIf
    ScrollFilters()
    ResetIndividualFilters()
    ResetFilterCategory()
    Key(9, 3)
    If !Returned() || !Play()
        Return
    EndIf
    ReadReopenedFilters()
    Key(9, 3)
    If !Returned() || !Play()
        Return
    EndIf
    SkippedLoot(suit.GetName(), safeBase.GetName())
    RecentLoot(pencil.GetName(), water.GetName(), baseline)
    Key(38, 7)
    ScrapInTape(pencil, water, lead, wood)
    MoveInTape(player, water, lead, wood)
    LateMoveAck()
    If UI.IsMenuOpen(hm)
        BackToRoot()
        If UI.IsMenuOpen(hm) && Title() == rootTitle
            Key(9)
        EndIf
    EndIf
    If !Returned()
        Return
    EndIf
    UI.CloseMenu(pip)
    Utility.WaitMenuMode(1.0)
    If finished
        Return
    ElseIf checks != 94 || lap != 9
        Fail("incomplete")
    ElseIf failures > 0
        Fail("assertions")
    Else
        finished = true
        Mark("PASS holotape checks=" + checks)
    EndIf
EndFunction
