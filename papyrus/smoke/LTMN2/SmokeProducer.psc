Scriptname LTMN2:SmokeProducer extends ObjectReference
{Smoke-only deterministic activation source. Never grants output to an asserted inventory during setup.}
bool yielded = false
Event OnActivate(ObjectReference akActionRef)
    If (!yielded && akActionRef)
        yielded = true
        akActionRef.AddItem(Game.GetFormFromFile(0xF, "Fallout4.esm"), 1, true)
        DisableNoWait()
    EndIf
EndEvent
