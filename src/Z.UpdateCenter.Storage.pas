unit Z.UpdateCenter.Storage;

{ Z-UpdateCenter - local data layout: settings.json, installed.json and an
  append-only history.jsonl. In portable mode everything lives under the
  program directory's data\ folder; --data-dir / ZUPDATE_DATA_DIR override it
  (used by tests, smoke runs and demo workspaces). }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, fpjson, Z.UpdateCenter.Types, Z.UpdateCenter.JsonUtil;

type
  TInstalledToolArray = array of TInstalledTool;
  THistoryEntryArray = array of THistoryEntry;

procedure SetDataDir(const ADir: string);
function GetDataDir: string;
function GetSuiteRoot: string;
function ToolsRootDir: string;
function CacheDir: string;
function BackupDir: string;
function StagingDir: string;
function SettingsFile: string;
function RegistryFile: string;
function HistoryFile: string;
procedure EnsureDataDirs;

function LoadSettings: TSettings;
procedure SaveSettings(const S: TSettings);
procedure LoadRegistry(out Items: TInstalledToolArray);
procedure SaveRegistry(const Items: TInstalledToolArray);
procedure AppendHistory(const E: THistoryEntry);
function LoadHistory(Limit: Integer): THistoryEntryArray;
function FindInstalled(const Items: TInstalledToolArray; const Id: string): Integer;
function ResolveInstallDir(const Rel: string): string;
function MakeRegistryRelDir(const AbsDir: string): string;

implementation

var
  GDataDir: string = '';

procedure SetDataDir(const ADir: string);
begin
  if Trim(ADir) = '' then
    GDataDir := ''
  else
    GDataDir := ExcludeTrailingPathDelimiter(ExpandFileName(ADir));
end;

function GetDataDir: string;
var
  EnvDir: string;
begin
  if GDataDir <> '' then
    Exit(GDataDir);
  EnvDir := Trim(GetEnvironmentVariable('ZUPDATE_DATA_DIR'));
  if EnvDir <> '' then
  begin
    GDataDir := ExcludeTrailingPathDelimiter(ExpandFileName(EnvDir));
    Exit(GDataDir);
  end;
  Result := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + PathDelim + 'data';
end;

function GetSuiteRoot: string;
begin
  Result := ExcludeTrailingPathDelimiter(ExtractFileDir(GetDataDir));
end;

function ToolsRootDir: string;
begin
  Result := GetSuiteRoot + PathDelim + 'tools' + PathDelim;
end;

function CacheDir: string;
begin
  Result := GetDataDir + PathDelim + 'cache' + PathDelim;
end;

function BackupDir: string;
begin
  Result := GetDataDir + PathDelim + 'backup' + PathDelim;
end;

function StagingDir: string;
begin
  Result := CacheDir + 'staging' + PathDelim;
end;

function SettingsFile: string;
begin
  Result := GetDataDir + PathDelim + 'settings.json';
end;

function RegistryFile: string;
begin
  Result := GetDataDir + PathDelim + 'installed.json';
end;

function HistoryFile: string;
begin
  Result := GetDataDir + PathDelim + 'history.jsonl';
end;

procedure EnsureDataDirs;
begin
  ForceDirectories(GetDataDir);
  ForceDirectories(ToolsRootDir);
  ForceDirectories(CacheDir);
  ForceDirectories(BackupDir);
  ForceDirectories(StagingDir);
end;

function ReadTextFile(const FileName: string; out Text: string): Boolean;
var
  FS: TFileStream;
begin
  Result := False;
  Text := '';
  if not FileExists(FileName) then
    Exit;
  FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Text, FS.Size);
    if FS.Size > 0 then
      FS.ReadBuffer(Text[1], FS.Size);
    Result := True;
  finally
    FS.Free;
  end;
end;

procedure WriteTextFile(const FileName: string; const Text: string);
var
  FS: TFileStream;
begin
  ForceDirectories(ExtractFileDir(FileName));
  FS := TFileStream.Create(FileName, fmCreate);
  try
    if Length(Text) > 0 then
      FS.WriteBuffer(Text[1], Length(Text));
  finally
    FS.Free;
  end;
end;

function LoadSettings: TSettings;
var
  Text, Err: string;
  O: TJSONObject;
  A: TJSONArray;
  URLs: TStringArray;
  Policy: string;
begin
  Result := DefaultSettings;
  if not ReadTextFile(SettingsFile, Text) then
    Exit;
  if not ParseJSONObject(Text, O, Err) then
    Exit;
  try
    Result.Theme := JStr(O, 'theme', Result.Theme);
    if Result.Theme <> 'dark' then
      Result.Theme := 'light';
    Policy := JStr(O, 'policy', Result.Policy);
    if (Policy <> ZUCStateManual) and (Policy <> ZUCStateOnStart) and (Policy <> ZUCStateInterval) then
      Policy := ZUCStateOnStart;
    Result.Policy := Policy;
    Result.IntervalMinutes := JInt(O, 'interval_minutes', Result.IntervalMinutes);
    if Result.IntervalMinutes < 5 then
      Result.IntervalMinutes := 5;
    Result.AutoApply := JBool(O, 'auto_apply', Result.AutoApply);
    Result.IncludePrerelease := JBool(O, 'include_prerelease', Result.IncludePrerelease);
    Result.TimeoutSeconds := JInt(O, 'timeout_seconds', Result.TimeoutSeconds);
    if Result.TimeoutSeconds < 5 then
      Result.TimeoutSeconds := 5;
    A := JArr(O, 'index_urls');
    if (A <> nil) and (A.Count > 0) then
    begin
      URLs := ArrayToStrings(A);
      if Length(URLs) > 0 then
        Result.IndexURLs := URLs;
    end;
    Result.LastCheck := JStr(O, 'last_check', '');
    Result.LastSource := JStr(O, 'last_source', '');
  finally
    O.Free;
  end;
end;

procedure SaveSettings(const S: TSettings);
var
  O: TJSONObject;
  A: TJSONArray;
  I: Integer;
begin
  O := TJSONObject.Create;
  try
    O.Add('schema', ZUCSchema);
    O.Add('theme', S.Theme);
    O.Add('policy', S.Policy);
    O.Add('interval_minutes', S.IntervalMinutes);
    O.Add('auto_apply', S.AutoApply);
    O.Add('include_prerelease', S.IncludePrerelease);
    O.Add('timeout_seconds', S.TimeoutSeconds);
    A := TJSONArray.Create;
    for I := 0 to High(S.IndexURLs) do
      A.Add(S.IndexURLs[I]);
    O.Add('index_urls', A);
    O.Add('last_check', S.LastCheck);
    O.Add('last_source', S.LastSource);
    WriteTextFile(SettingsFile, JSONToText(O, 2) + LineEnding);
  finally
    O.Free;
  end;
end;

procedure LoadRegistry(out Items: TInstalledToolArray);
var
  Text, Err: string;
  O, ToolObj: TJSONObject;
  A: TJSONArray;
  I: Integer;
begin
  Items := nil;
  if not ReadTextFile(RegistryFile, Text) then
    Exit;
  if not ParseJSONObject(Text, O, Err) then
    Exit;
  try
    A := JArr(O, 'tools');
    if A = nil then
      Exit;
    SetLength(Items, A.Count);
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].JSONType <> TJSONType.jtObject then
        Continue;
      ToolObj := TJSONObject(A.Items[I]);
      Items[I] := Default(TInstalledTool);
      Items[I].Id := JStr(ToolObj, 'id');
      Items[I].Name := JStr(ToolObj, 'name');
      Items[I].Version := JStr(ToolObj, 'version');
      Items[I].InstallDir := JStr(ToolObj, 'install_dir');
      Items[I].Channel := JStr(ToolObj, 'channel', 'stable');
      Items[I].Suite := JStr(ToolObj, 'suite', 'z-suite');
      Items[I].InstalledAt := JStr(ToolObj, 'installed_at');
      Items[I].LastUpdated := JStr(ToolObj, 'last_updated');
    end;
  finally
    O.Free;
  end;
end;

procedure SaveRegistry(const Items: TInstalledToolArray);
var
  O, ToolObj: TJSONObject;
  A: TJSONArray;
  I: Integer;
begin
  O := TJSONObject.Create;
  try
    O.Add('schema', ZUCSchema);
    O.Add('updated', NowISO);
    A := TJSONArray.Create;
    for I := 0 to High(Items) do
    begin
      if Items[I].Id = '' then
        Continue;
      ToolObj := TJSONObject.Create;
      ToolObj.Add('id', Items[I].Id);
      ToolObj.Add('name', Items[I].Name);
      ToolObj.Add('version', Items[I].Version);
      ToolObj.Add('install_dir', Items[I].InstallDir);
      ToolObj.Add('channel', Items[I].Channel);
      ToolObj.Add('suite', Items[I].Suite);
      ToolObj.Add('installed_at', Items[I].InstalledAt);
      ToolObj.Add('last_updated', Items[I].LastUpdated);
      A.Add(ToolObj);
    end;
    O.Add('tools', A);
    WriteTextFile(RegistryFile, JSONToText(O, 2) + LineEnding);
  finally
    O.Free;
  end;
end;

procedure AppendHistory(const E: THistoryEntry);
var
  O: TJSONObject;
  FS: TFileStream;
  Line: string;
begin
  O := TJSONObject.Create;
  try
    O.Add('time', E.Time);
    O.Add('tool_id', E.ToolId);
    O.Add('action', E.Action);
    O.Add('from_version', E.FromVersion);
    O.Add('to_version', E.ToVersion);
    O.Add('status', E.Status);
    O.Add('message', E.Message);
    O.Add('sha256', E.Sha256);
    Line := O.AsJSON + LineEnding;
  finally
    O.Free;
  end;
  ForceDirectories(GetDataDir);
  if FileExists(HistoryFile) then
    FS := TFileStream.Create(HistoryFile, fmOpenReadWrite or fmShareDenyNone)
  else
    FS := TFileStream.Create(HistoryFile, fmCreate);
  try
    FS.Seek(0, soEnd);
    FS.WriteBuffer(Line[1], Length(Line));
  finally
    FS.Free;
  end;
end;

function LoadHistory(Limit: Integer): THistoryEntryArray;
var
  Lines: TStringList;
  I, N, StartIdx: Integer;
  O: TJSONObject;
  Err: string;
begin
  Result := nil;
  if not FileExists(HistoryFile) then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(HistoryFile);
    if Limit <= 0 then
      Limit := 50;
    StartIdx := Lines.Count - Limit;
    if StartIdx < 0 then
      StartIdx := 0;
    N := 0;
    SetLength(Result, Lines.Count - StartIdx);
    for I := Lines.Count - 1 downto StartIdx do
    begin
      if Trim(Lines[I]) = '' then
        Continue;
      if not ParseJSONObject(Lines[I], O, Err) then
        Continue;
      try
        Result[N].Time := JStr(O, 'time');
        Result[N].ToolId := JStr(O, 'tool_id');
        Result[N].Action := JStr(O, 'action');
        Result[N].FromVersion := JStr(O, 'from_version');
        Result[N].ToVersion := JStr(O, 'to_version');
        Result[N].Status := JStr(O, 'status');
        Result[N].Message := JStr(O, 'message');
        Result[N].Sha256 := JStr(O, 'sha256');
        Inc(N);
      finally
        O.Free;
      end;
      if N >= Limit then
        Break;
    end;
    SetLength(Result, N);
  finally
    Lines.Free;
  end;
end;

function FindInstalled(const Items: TInstalledToolArray; const Id: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Items) do
    if SameText(Items[I].Id, Id) then
      Exit(I);
  Result := -1;
end;

function IsAbsolutePath(const P: string): Boolean;
begin
  Result := (P <> '') and ((P[1] = '\') or (P[1] = '/') or
    ((Length(P) >= 2) and (P[2] = ':')));
end;

function ResolveInstallDir(const Rel: string): string;
begin
  if Rel = '' then
    Result := ''
  else if IsAbsolutePath(Rel) then
    Result := ExcludeTrailingPathDelimiter(Rel)
  else
    Result := ExcludeTrailingPathDelimiter(GetSuiteRoot + PathDelim + Rel);
end;

function MakeRegistryRelDir(const AbsDir: string): string;
var
  Root, Full: string;
begin
  Full := ExcludeTrailingPathDelimiter(ExpandFileName(AbsDir));
  Root := IncludeTrailingPathDelimiter(GetSuiteRoot);
  if Pos(LowerCase(Root), LowerCase(IncludeTrailingPathDelimiter(Full)) + PathDelim) = 1 then
    Result := Copy(Full, Length(Root) + 1, MaxInt)
  else
    Result := Full;
end;

end.