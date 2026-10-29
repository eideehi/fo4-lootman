{ Read-only validation of the generated smoke ESP. Use the documented -S: and
  stage-en/stage-ja -D: workflow. No records are edited or saved. }
unit ValidateSmokePlugin;

var
  failures: Integer;

procedure Require(ok: Boolean; const detail: string);
begin
  if ok then Exit;
  Inc(failures);
  AddMessage('SMOKE_VALIDATE_ERROR ' + detail);
end;

procedure CheckTree(e: IInterface);
var
  i: Integer;
  detail: string;
begin
  detail := Check(e);
  if detail <> '' then Require(False, Name(e) + ': ' + detail);
  for i := 0 to Pred(ElementCount(e)) do
    CheckTree(ElementByIndex(e, i));
end;

function Initialize: Integer;
var
  i: Integer;
  f, runner, scripts, source, target: IInterface;
  stage: string;
begin
  Result := 0;
  failures := 0;
  stage := ExtractFileName(ExcludeTrailingBackslash(DataPath));
  if not (SameText(stage, 'stage-en') or SameText(stage, 'stage-ja')) then begin
    Require(False, 'Use workspace stage-en or stage-ja');
    Exit;
  end;
  f := nil;
  for i := 0 to Pred(FileCount) do
    if SameText(GetFileName(FileByIndex(i)), 'LootMan-Smoke.esp') then
      f := FileByIndex(i);
  if not Assigned(f) then begin
    Require(False, 'LootMan-Smoke.esp is not loaded');
    Exit;
  end;
  Require(MasterCount(f) = 2, 'Expected Fallout4.esm and LootMan.esp masters');
  if MasterCount(f) = 2 then begin
    Require(SameText(GetFileName(MasterByIndex(f, 0)), 'Fallout4.esm'), 'Wrong first master');
    Require(SameText(GetFileName(MasterByIndex(f, 1)), 'LootMan.esp'), 'Wrong second master');
  end;
  for i := 0 to Pred(RecordCount(f)) do
    CheckTree(RecordByIndex(f, i));
  runner := RecordByFormID(f, $02000801, False);
  Require(Assigned(runner), 'Persistent runner reference missing');
  if Assigned(runner) then begin
    Require(EditorID(runner) = 'LTMN_SmokeRunner', 'Wrong runner EditorID');
    scripts := ElementByPath(runner, 'VMAD\Scripts');
    Require(Assigned(scripts), 'Runner VMAD scripts missing');
    if Assigned(scripts) then begin
      Require(ElementCount(scripts) = 1, 'Expected one runner script');
      if ElementCount(scripts) = 1 then
        Require(GetElementEditValues(ElementByIndex(scripts, 0), 'scriptName') =
          'LTMN2:SmokeRunner', 'Wrong runner script name');
    end;
  end;
  for i := $02000803 to $02000804 do begin
    source := RecordByFormID(f, i, False);
    Require(Assigned(source), 'Pencil reference missing');
    if Assigned(source) then begin
      target := LinksTo(ElementBySignature(source, 'NAME'));
      Require(Assigned(target), 'Pencil base reference unresolved');
      if Assigned(target) then Require(EditorID(target) = 'Pencil', 'Wrong pencil base');
    end;
  end;
  source := RecordByFormID(f, $02000807, False);
  Require(Assigned(source), 'Deterministic ACTI base missing');
  if Assigned(source) then begin
    Require(Signature(source) = 'ACTI', 'Producer must be ACTI');
    scripts := ElementByPath(source, 'VMAD\Scripts');
    Require(Assigned(scripts), 'Producer script VMAD missing');
    if Assigned(scripts) and (ElementCount(scripts) = 1) then
      Require(GetElementEditValues(ElementByIndex(scripts, 0), 'scriptName') =
        'LTMN2:SmokeProducer', 'Wrong producer script');
  end;
  for i := $02000820 to $02000840 do begin
    source := RecordByFormID(f, i, False);
    Require(Assigned(source), 'Full-feature specimen base missing ' + IntToHex(i, 8));
    if Assigned(source) then
      Require(not Assigned(ElementBySignature(source, 'VMAD')), 'Specimen copied a vanilla script');
  end;
  for i := $0200080B to $0200080C do begin
    source := RecordByFormID(f, i, False);
    Require(Assigned(source), 'Independent scrap recipe missing');
    if Assigned(source) then begin
      Require(Signature(source) = 'COBJ', 'Scrap recipe must be COBJ');
      target := LinksTo(ElementBySignature(source, 'CNAM'));
      Require(Assigned(target), 'Recipe created item unresolved');
    end;
  end;
  if failures = 0 then
    AddMessage('SMOKE_VALIDATE_PASS records=' + IntToStr(RecordCount(f)))
  else
    AddMessage('SMOKE_VALIDATE_FAIL errors=' + IntToStr(failures));
end;

end.
