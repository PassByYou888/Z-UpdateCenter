{ Z-UpdateCenter CLI: list / check / update / rollback / history / selftest }
program zupdate_cli;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Classes, fpjson,
  Z.UpdateCenter.Types, Z.UpdateCenter.Version, Z.UpdateCenter.SHA256,
  Z.UpdateCenter.JsonUtil, Z.UpdateCenter.Storage, Z.UpdateCenter.Package,
  Z.UpdateCenter.Engine;

type
  TCliLog = class
    procedure Log(const MsgLine: string);
  end;

var
  GJson: Boolean = False;
  GEngine: TUpdateEngine;
  GLog: TCliLog;

procedure TCliLog.Log(const MsgLine: string);
begin
  if not GJson then
    WriteLn('[zupdate] ' + MsgLine);
end;

procedure PrintHelp;
begin
  WriteLn(ZUCProductName + ' CLI ' + ZUCVersion);
  WriteLn('用法：');
  WriteLn('  zupdate-cli list                         列出工具与版本状态');
  WriteLn('  zupdate-cli check                        联网检查更新');
  WriteLn('  zupdate-cli update <工具id|all>          下载校验并安装更新');
  WriteLn('  zupdate-cli rollback <工具id>            回滚到上一次更新前的备份');
  WriteLn('  zupdate-cli history [--limit=N]          查看更新历史');
  WriteLn('  zupdate-cli selftest                     运行内置自检');
  WriteLn('  全局选项：--data-dir=<目录> --index=<索引URL> --json');
end;

function ViewJSON(const V: TToolView): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', V.Id);
  Result.Add('name', V.Name);
  Result.Add('installed', V.Installed);
  Result.Add('current_version', V.CurrentVersion);
  Result.Add('latest_version', V.LatestVersion);
  Result.Add('state', StateToText(V.State));
  Result.Add('has_update', V.HasUpdate);
  Result.Add('suite', V.Suite);
end;

function ToolsPayload: TJSONObject;
var
  A: TJSONArray;
  I: Integer;
begin
  A := TJSONArray.Create;
  for I := 0 to High(GEngine.LastCheck.Tools) do
    A.Add(ViewJSON(GEngine.LastCheck.Tools[I]));
  Result := TJSONObject.Create;
  Result.Add('count', A.Count);
  Result.Add('tools', A);
end;

procedure EmitResult(Ok: Boolean; const Msg: string; Payload: TJSONObject = nil);
var
  O: TJSONObject;
begin
  if GJson then
  begin
    O := TJSONObject.Create;
    try
      O.Add('ok', Ok);
      O.Add('message', Msg);
      if Payload <> nil then
        O.Add('data', Payload) // JSON object takes ownership of its children
      else
        O.Add('data', TJSONNull.Create);
      WriteLn(JSONToText(O, 2));
    finally
      O.Free;
    end;
  end
  else
  begin
    if Msg <> '' then
      WriteLn(Msg);
    if Payload <> nil then
      Payload.Free;
  end;
end;

function RunList: Integer;
var
  I: Integer;
  V: TToolView;
  P: TJSONObject;
begin
  P := ToolsPayload;
  if not GJson then
  begin
    if Length(GEngine.LastCheck.Tools) = 0 then
      WriteLn('没有已安装或索引中的工具。')
    else
      for I := 0 to High(GEngine.LastCheck.Tools) do
      begin
        V := GEngine.LastCheck.Tools[I];
        WriteLn(Format('%-18s %-18s %-12s %-12s %s',
          [V.Id, V.Name, V.CurrentVersion, V.LatestVersion, StateToText(V.State)]));
      end;
  end;
  EmitResult(True, '', P);
  Result := 0;
end;

function RunCheck: Integer;
var
  Err, Summary: string;
  P: TJSONObject;
  I: Integer;
  V: TToolView;
begin
  if not GEngine.CheckForUpdates(Err) then
  begin
    EmitResult(False, Err);
    Exit(1);
  end;
  P := ToolsPayload;
  if not GJson then
  begin
    WriteLn(Format('检查完成：已安装 %d 个，可更新 %d 个（来源：%s）',
      [GEngine.LastCheck.InstalledCount, GEngine.LastCheck.UpdatesCount,
       GEngine.LastCheck.SourceURL]));
    for I := 0 to High(GEngine.LastCheck.Tools) do
    begin
      V := GEngine.LastCheck.Tools[I];
      if V.HasUpdate or (V.State = tsNotInstalled) then
        WriteLn(Format('  %-18s %-12s → %-12s %s',
          [V.Id, V.CurrentVersion, V.LatestVersion, StateToText(V.State)]));
    end;
  end;
  Summary := Format('检查完成：已安装 %d 个，可更新 %d 个',
    [GEngine.LastCheck.InstalledCount, GEngine.LastCheck.UpdatesCount]);
  EmitResult(True, Summary, P);
  Result := 0;
end;

function RunUpdate(const Target: string): Integer;
var
  Msg, Err: string;
  Updated: Integer;
  Ok: Boolean;
begin
  if Target = '' then
  begin
    EmitResult(False, '缺少工具 id（或 all）');
    Exit(2);
  end;
  // Always refresh the remote index before applying an update from the CLI;
  // this also makes --index take effect even when a local cache exists.
  if not GEngine.CheckForUpdates(Err) then
  begin
    EmitResult(False, Err);
    Exit(1);
  end;
  if SameText(Target, 'all') then
  begin
    Ok := GEngine.ApplyAll(Updated, Msg, Err);
    if not Ok then
    begin
      EmitResult(False, Msg + '：' + Err);
      Exit(1);
    end;
    EmitResult(True, Msg);
    Exit(0);
  end;
  Msg := '';
  Err := '';
  Ok := GEngine.ApplyUpdate(Target, Msg, Err);
  if Ok then
  begin
    EmitResult(True, Msg);
    Exit(0);
  end;
  EmitResult(False, Err);
  Result := 1;
end;

function RunRollback(const Target: string): Integer;
var
  Msg, Err: string;
begin
  if Target = '' then
  begin
    EmitResult(False, '缺少工具 id');
    Exit(2);
  end;
  Msg := '';
  Err := '';
  if GEngine.RollbackTool(Target, Msg, Err) then
  begin
    EmitResult(True, Msg);
    Exit(0);
  end;
  EmitResult(False, Err);
  Result := 1;
end;

function RunHistory(Limit: Integer): Integer;
var
  Items: THistoryEntryArray;
  I: Integer;
  P: TJSONObject;
  A: TJSONArray;
  O: TJSONObject;
begin
  Items := GEngine.History(Limit);
  P := TJSONObject.Create;
  A := TJSONArray.Create;
  for I := 0 to High(Items) do
  begin
    O := TJSONObject.Create;
    O.Add('time', Items[I].Time);
    O.Add('tool_id', Items[I].ToolId);
    O.Add('action', Items[I].Action);
    O.Add('from_version', Items[I].FromVersion);
    O.Add('to_version', Items[I].ToVersion);
    O.Add('status', Items[I].Status);
    O.Add('message', Items[I].Message);
    A.Add(O);
    if not GJson then
      WriteLn(Format('%s  %-18s %-8s %-12s %-12s %s  %s',
        [Items[I].Time, Items[I].ToolId, Items[I].Action, Items[I].FromVersion,
         Items[I].ToVersion, Items[I].Status, Items[I].Message]));
  end;
  P.Add('count', A.Count);
  P.Add('items', A);
  if not GJson then
    EmitResult(True, '', nil)
  else
    EmitResult(True, '', P);
  Result := 0;
end;

function RunSelfTest: Integer;
var
  Fails: Integer;
  Tmp, Err, Hash: string;
  S1, S2: TSettings;
  Items: array of TInstalledTool;
  Hist: THistoryEntryArray;
  E: THistoryEntry;
  V1, V2: TToolView;

  procedure Check(const Name: string; Cond: Boolean);
  begin
    if Cond then
      WriteLn('[PASS] ' + Name)
    else
    begin
      WriteLn('[FAIL] ' + Name);
      Inc(Fails);
    end;
  end;

begin
  Fails := 0;
  Check('SHA-256 empty vector',
    SHA256String('') = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  Check('SHA-256 abc vector',
    SHA256String('abc') = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  Check('Version 1.1.0 > 1.0.0', CompareVersions('1.1.0', '1.0.0') > 0);
  Check('Version v2.0.0 = 2.0.0', CompareVersions('v2.0.0', '2.0.0') = 0);
  Check('Version 1.0.0 > 1.0.0-beta.1', CompareVersions('1.0.0', '1.0.0-beta.1') > 0);
  Check('Version beta.2 > beta.1', CompareVersions('1.0.0-beta.2', '1.0.0-beta.1') > 0);
  Check('Version 1.2.10 > 1.2.9', CompareVersions('1.2.10', '1.2.9') > 0);
  Check('Version 2.0 = 2.0.0', CompareVersions('2.0', '2.0.0') = 0);
  Check('IsNewer empty local', IsNewerVersion('1.0.0', ''));
  Check('SafeFileName strips separators', Pos('/', SafeFileName('../a\b:c')) = 0);

  Tmp := IncludeTrailingPathDelimiter(GetTempDir) + 'zuc_selftest_' + IntToStr(GetProcessID);
  DeleteDirTree(Tmp);
  ForceDirectories(Tmp);
  SetDataDir(Tmp + PathDelim + 'data');
  EnsureDataDirs;
  S1 := DefaultSettings;
  S1.Theme := 'dark';
  S1.Policy := ZUCStateInterval;
  S1.IntervalMinutes := 90;
  S1.AutoApply := True;
  SetLength(S1.IndexURLs, 1);
  S1.IndexURLs[0] := 'http://127.0.0.1:1/index.json';
  SaveSettings(S1);
  S2 := LoadSettings;
  Check('Settings roundtrip',
    (S2.Theme = 'dark') and (S2.Policy = ZUCStateInterval) and
    (S2.IntervalMinutes = 90) and S2.AutoApply and (Length(S2.IndexURLs) = 1));
  SetLength(Items, 1);
  Items[0] := Default(TInstalledTool);
  Items[0].Id := 'demo-tool';
  Items[0].Name := '演示工具';
  Items[0].Version := '1.0.0';
  Items[0].InstallDir := 'tools\demo-tool';
  Items[0].Suite := 'test-suite';
  SaveRegistry(Items);
  LoadRegistry(Items);
  Check('Registry roundtrip', (Length(Items) = 1) and (Items[0].Id = 'demo-tool') and
    (Items[0].Version = '1.0.0'));
  E := Default(THistoryEntry);
  E.Time := NowISO;
  E.ToolId := 'demo-tool';
  E.Action := 'update';
  E.FromVersion := '1.0.0';
  E.ToVersion := '1.1.0';
  E.Status := 'ok';
  E.Message := 'selftest';
  AppendHistory(E);
  Hist := LoadHistory(10);
  Check('History append/load', (Length(Hist) = 1) and (Hist[0].ToVersion = '1.1.0'));
  // File tree helpers
  ForceDirectories(Tmp + PathDelim + 'a' + PathDelim + 'sub');
  ForceDirectories(Tmp + PathDelim + 'b');
  Hash := 'hello';
  with TFileStream.Create(Tmp + PathDelim + 'a' + PathDelim + 'sub' + PathDelim + 'x.txt', fmCreate) do
  try
    WriteBuffer(Hash[1], Length(Hash));
  finally
    Free;
  end;
  Check('CopyDirTree', CopyDirTree(Tmp + PathDelim + 'a', Tmp + PathDelim + 'b' + PathDelim + 'copy'));
  Check('Copied file exists', FileExists(Tmp + PathDelim + 'b' + PathDelim + 'copy' + PathDelim + 'sub' + PathDelim + 'x.txt'));
  Check('SHA-256 file', SHA256File(Tmp + PathDelim + 'b' + PathDelim + 'copy' + PathDelim + 'sub' + PathDelim + 'x.txt', Err) =
    '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824');
  Check('DeleteDirTree', DeleteDirTree(Tmp + PathDelim + 'b'));
  SetDataDir('');
  DeleteDirTree(Tmp);
  if Fails = 0 then
  begin
    WriteLn('SELFTEST OK');
    Result := 0;
  end
  else
  begin
    WriteLn('SELFTEST FAILED: ' + IntToStr(Fails));
    Result := 1;
  end;
end;

var
  I: Integer;
  Arg, Cmd, Target, DataDirArg, IndexArg, Msg, Err: string;
  Limit: Integer;
  CmdSet: Boolean;
begin
  DataDirArg := '';
  IndexArg := '';
  Cmd := '';
  Target := '';
  Limit := 20;
  CmdSet := False;
  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if Copy(Arg, 1, 11) = '--data-dir=' then
      DataDirArg := Copy(Arg, 12, MaxInt)
    else if Copy(Arg, 1, 8) = '--index=' then
      IndexArg := Copy(Arg, 9, MaxInt)
    else if Arg = '--json' then
      GJson := True
    else if Copy(Arg, 1, 8) = '--limit=' then
      Limit := StrToIntDef(Copy(Arg, 9, MaxInt), 20)
    else if (Arg = '--version') or (Arg = 'version') then
    begin
      Cmd := 'version';
      CmdSet := True;
    end
    else if (Arg = '--help') or (Arg = '-h') or (Arg = 'help') then
    begin
      Cmd := 'help';
      CmdSet := True;
    end
    else if (Arg = '--selftest') or (Arg = 'selftest') then
    begin
      Cmd := 'selftest';
      CmdSet := True;
    end
    else if (Arg = '--list') or (Arg = 'list') then
    begin
      Cmd := 'list';
      CmdSet := True;
    end
    else if (Arg = '--check') or (Arg = 'check') then
    begin
      Cmd := 'check';
      CmdSet := True;
    end
    else if (Arg = '--history') or (Arg = 'history') then
    begin
      Cmd := 'history';
      CmdSet := True;
    end
    else if (Arg = '--update') or (Arg = 'update') then
    begin
      Cmd := 'update';
      CmdSet := True;
      if I < ParamCount then
      begin
        Inc(I);
        Target := ParamStr(I);
      end;
    end
    else if (Arg = '--rollback') or (Arg = 'rollback') then
    begin
      Cmd := 'rollback';
      CmdSet := True;
      if I < ParamCount then
      begin
        Inc(I);
        Target := ParamStr(I);
      end;
    end;
    Inc(I);
  end;

  if (not CmdSet) or (Cmd = 'help') then
  begin
    PrintHelp;
    Halt(0);
  end;
  if Cmd = 'version' then
  begin
    WriteLn(ZUCProductName + ' CLI ' + ZUCVersion);
    Halt(0);
  end;
  if Cmd = 'selftest' then
    Halt(RunSelfTest);

  if DataDirArg <> '' then
    SetDataDir(DataDirArg);
  GEngine := TUpdateEngine.Create;
  try
    if IndexArg <> '' then
      GEngine.IndexOverride := IndexArg;
    GLog := TCliLog.Create;
    GEngine.OnLog := @GLog.Log;
    GEngine.LoadAll;
    if Cmd = 'list' then
      Halt(RunList)
    else if Cmd = 'check' then
      Halt(RunCheck)
    else if Cmd = 'update' then
      Halt(RunUpdate(Target))
    else if Cmd = 'rollback' then
      Halt(RunRollback(Target))
    else if Cmd = 'history' then
      Halt(RunHistory(Limit))
    else
      Halt(2);
  finally
    GEngine.Free;
  end;
end.