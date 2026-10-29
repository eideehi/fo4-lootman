Scriptname LTMN2:Smoke native hidden
{Developer-only entry point. Supply a fresh token for every console attempt.}

Function Run(string runToken) global
    LTMN2:SmokeRunner runner = Game.GetFormFromFile(0x801, "LootMan-Smoke.esp") As LTMN2:SmokeRunner
    If (!runner)
        Debug.Notification("LootMan smoke: runner missing; check the smoke ESP and PEX install.")
        Return
    EndIf
    runner.Begin(runToken)
EndFunction
