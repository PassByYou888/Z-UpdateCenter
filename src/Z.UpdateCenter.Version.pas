unit Z.UpdateCenter.Version;

{ Z-UpdateCenter - semantic-ish version comparison for tool releases.
  Accepts leading "v", numeric dotted cores and optional SemVer pre-release
  suffixes ("1.2.0-beta.1"). Build metadata after "+" is ignored. }

{$mode objfpc}{$H+}

interface

function NormalizeVersion(const V: string): string;
function CompareVersions(const A, B: string): Integer;
function IsNewerVersion(const RemoteV, LocalV: string): Boolean;
function IsPreReleaseVersion(const V: string): Boolean;

implementation

uses
  SysUtils, Classes;

function NormalizeVersion(const V: string): string;
begin
  Result := Trim(V);
  if (Length(Result) > 0) and (Result[1] in ['v', 'V']) then
    Delete(Result, 1, 1);
  Result := Trim(Result);
end;

procedure SplitCorePre(const V: string; out Core, Pre: string);
var
  S: string;
  P: Integer;
begin
  S := NormalizeVersion(V);
  P := Pos('+', S);
  if P > 0 then
    S := Copy(S, 1, P - 1);
  P := Pos('-', S);
  if P > 0 then
  begin
    Core := Copy(S, 1, P - 1);
    Pre := Copy(S, P + 1, MaxInt);
  end
  else
  begin
    Core := S;
    Pre := '';
  end;
end;

function ParseCorePart(const S: string; AIndex: Integer): Int64;
var
  Parts: TStringList;
  I: Integer;
  Token: string;
  P: Integer;
begin
  Parts := TStringList.Create;
  try
    Parts.StrictDelimiter := True;
    Parts.Delimiter := '.';
    Parts.DelimitedText := S;
    if (AIndex < 0) or (AIndex >= Parts.Count) then
      Exit(0);
    Token := Trim(Parts[AIndex]);
    P := 1;
    while (P <= Length(Token)) and (Token[P] in ['0'..'9']) do
      Inc(P);
    Token := Copy(Token, 1, P - 1);
    if Token = '' then
      Result := 0
    else
      Result := StrToInt64Def(Token, 0);
  finally
    Parts.Free;
  end;
end;

function CorePartCount(const Core: string): Integer;
var
  I: Integer;
begin
  Result := 1;
  for I := 1 to Length(Core) do
    if Core[I] = '.' then
      Inc(Result);
end;

function IsAllDigits(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then
      Exit(False);
end;

function ComparePre(const A, B: string): Integer;
var
  PA, PB: TStringList;
  I, N, VA, VB, CA, CB: Integer;
  SA, SB: string;
  NA, NB: Boolean;
begin
  if (A = '') and (B = '') then
    Exit(0);
  if A = '' then
    Exit(1); // no pre-release has higher precedence
  if B = '' then
    Exit(-1);
  PA := TStringList.Create;
  PB := TStringList.Create;
  try
    PA.StrictDelimiter := True;
    PA.Delimiter := '.';
    PA.DelimitedText := A;
    PB.StrictDelimiter := True;
    PB.Delimiter := '.';
    PB.DelimitedText := B;
    N := PA.Count;
    if PB.Count < N then
      N := PB.Count;
    for I := 0 to N - 1 do
    begin
      SA := PA[I];
      SB := PB[I];
      NA := IsAllDigits(SA);
      NB := IsAllDigits(SB);
      if NA and NB then
      begin
        VA := StrToIntDef(SA, 0);
        VB := StrToIntDef(SB, 0);
        if VA < VB then
          Exit(-1)
        else if VA > VB then
          Exit(1);
      end
      else if NA <> NB then
      begin
        if NA then
          Exit(-1)
        else
          Exit(1);
      end
      else
      begin
        CA := CompareText(SA, SB);
        if CA < 0 then
          Exit(-1)
        else if CA > 0 then
          Exit(1);
      end;
    end;
    if PA.Count < PB.Count then
      Result := -1
    else if PA.Count > PB.Count then
      Result := 1
    else
      Result := 0;
  finally
    PA.Free;
    PB.Free;
  end;
end;

function CompareVersions(const A, B: string): Integer;
var
  CoreA, CoreB, PreA, PreB: string;
  N, I: Integer;
  NA, NB: Int64;
begin
  SplitCorePre(A, CoreA, PreA);
  SplitCorePre(B, CoreB, PreB);
  N := CorePartCount(CoreA);
  if CorePartCount(CoreB) > N then
    N := CorePartCount(CoreB);
  for I := 0 to N - 1 do
  begin
    NA := ParseCorePart(CoreA, I);
    NB := ParseCorePart(CoreB, I);
    if NA < NB then
      Exit(-1)
    else if NA > NB then
      Exit(1);
  end;
  Result := ComparePre(PreA, PreB);
end;

function IsNewerVersion(const RemoteV, LocalV: string): Boolean;
begin
  if NormalizeVersion(LocalV) = '' then
    Exit(NormalizeVersion(RemoteV) <> '');
  Result := CompareVersions(RemoteV, LocalV) > 0;
end;

function IsPreReleaseVersion(const V: string): Boolean;
var
  Core, Pre: string;
begin
  SplitCorePre(V, Core, Pre);
  Result := Pre <> '';
end;

end.