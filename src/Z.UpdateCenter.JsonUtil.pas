unit Z.UpdateCenter.JsonUtil;

{ Z-UpdateCenter - tiny helpers over FPC's fpjson to keep object parsing and
  serialization concise and null-safe. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, fpjson, jsonparser;

function JStr(O: TJSONObject; const Key: string; const Def: string = ''): string;
function JInt(O: TJSONObject; const Key: string; Def: Int64 = 0): Int64;
function JBool(O: TJSONObject; const Key: string; Def: Boolean = False): Boolean;
function JObj(O: TJSONObject; const Key: string): TJSONObject;
function JArr(O: TJSONObject; const Key: string): TJSONArray;
function ParseJSONObject(const Text: string; out O: TJSONObject; out Err: string): Boolean;
function JSONToText(D: TJSONData; Indent: Integer = 2): string;
function ArrayToStrings(A: TJSONArray): TStringArray;

implementation

function JStr(O: TJSONObject; const Key: string; const Def: string): string;
var
  D: TJSONData;
begin
  Result := Def;
  if O = nil then
    Exit;
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType in [jtString, jtNumber, jtBoolean]) then
    Result := D.AsString;
end;

function JInt(O: TJSONObject; const Key: string; Def: Int64): Int64;
var
  D: TJSONData;
begin
  Result := Def;
  if O = nil then
    Exit;
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType in [jtNumber, jtString]) then
  begin
    if D.JSONType = jtNumber then
      Result := D.AsInt64
    else
      Result := StrToInt64Def(D.AsString, Def);
  end;
end;

function JBool(O: TJSONObject; const Key: string; Def: Boolean): Boolean;
var
  D: TJSONData;
begin
  Result := Def;
  if O = nil then
    Exit;
  D := O.Find(Key);
  if D = nil then
    Exit;
  if D.JSONType = jtBoolean then
    Result := D.AsBoolean
  else if D.JSONType = jtString then
    Result := SameText(D.AsString, 'true') or (D.AsString = '1')
  else if D.JSONType = jtNumber then
    Result := D.AsInt64 <> 0;
end;

function JObj(O: TJSONObject; const Key: string): TJSONObject;
var
  D: TJSONData;
begin
  Result := nil;
  if O = nil then
    Exit;
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtObject) then
    Result := TJSONObject(D);
end;

function JArr(O: TJSONObject; const Key: string): TJSONArray;
var
  D: TJSONData;
begin
  Result := nil;
  if O = nil then
    Exit;
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtArray) then
    Result := TJSONArray(D);
end;

function ParseJSONObject(const Text: string; out O: TJSONObject; out Err: string): Boolean;
var
  D: TJSONData;
  S: string;
begin
  O := nil;
  Err := '';
  Result := False;
  S := Text;
  if Trim(S) = '' then
  begin
    Err := 'JSON 内容为空';
    Exit;
  end;
  // Strip a UTF-8 BOM if a tool wrote one.
  if (Length(S) >= 3) and (Ord(S[1]) = $EF) and (Ord(S[2]) = $BB) and (Ord(S[3]) = $BF) then
    Delete(S, 1, 3);
  try
    D := GetJSON(S);
  except
    on E: Exception do
    begin
      Err := 'JSON 解析失败：' + E.Message;
      Exit;
    end;
  end;
  if D = nil then
  begin
    Err := 'JSON 解析结果为空';
    Exit;
  end;
  if D.JSONType <> jtObject then
  begin
    Err := 'JSON 顶层必须是对象';
    D.Free;
    Exit;
  end;
  O := TJSONObject(D);
  Result := True;
end;

function JSONToText(D: TJSONData; Indent: Integer): string;
begin
  if D = nil then
    Result := ''
  else
    Result := D.FormatJSON([], Indent);
end;

function ArrayToStrings(A: TJSONArray): TStringArray;
var
  I, N: Integer;
begin
  Result := nil;
  if A = nil then
    Exit;
  N := 0;
  SetLength(Result, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    if A.Items[I].JSONType = jtString then
    begin
      Result[N] := A.Items[I].AsString;
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

end.