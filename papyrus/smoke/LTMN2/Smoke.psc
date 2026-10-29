Scriptname LTMN2:Smoke native hidden
{Developer-only entry points. A new token and pristine load are required for each suite.}
Function Run(string runToken, string suite = "all") global
    LTMN2:SmokeRunner runner = Game.GetFormFromFile(0x801, "LootMan-Smoke.esp") As LTMN2:SmokeRunner
    If (runner)
        runner.Begin(runToken, suite)
    Else
        Debug.Notification("LootMan smoke runner missing; check the ESP and four PEX files.")
    EndIf
EndFunction
Function ContinueRun() global
    LTMN2:SmokeRunner runner = Game.GetFormFromFile(0x801, "LootMan-Smoke.esp") As LTMN2:SmokeRunner
    If (runner)
        runner.ContinueRun()
    EndIf
EndFunction
