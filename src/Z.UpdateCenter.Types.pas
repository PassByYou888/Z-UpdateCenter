unit Z.UpdateCenter.Types;

{ Z-UpdateCenter - unified update center for the Z-series tool family.
  Copyright (c) 2026 Lao Zhang (PassByYou888). MIT License, see LICENSE. }

{ Shared data model: installed tool registry, remote release index, update
  history and settings. All textual dates use ISO-8601 local time. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes;

const
  ZUCProductName = 'Z-UpdateCenter';
  ZUCVersion = '1.0.0';
  ZUCSchema = 1;
  ZUCPlatform = 'windows-x64';

  ZUCStateManual = 'manual';
  ZUCStateOnStart = 'on_start';
  ZUCStateInterval = 'interval';

  ZUCDefaultIndexGitee = 'https://gitee.com/passbyyou888/Z-UpdateCenter/raw/main/index/index.json';
  ZUCDefaultIndexGitHub = 'https://raw.githubusercontent.com/PassByYou888/Z-UpdateCenter/main/index/index.json';
  ZUCDefaultIndexSite = 'https://zpascal.net/download/pushed/z-updatecenter/index.json';

type
  TStringArray = array of string;

  TArtifact = record
    Platform: string;
    Kind: string;
    FileName: string;
    URL: string;
    Mirrors: TStringArray;
    Sha256: string;
    Size: Int64;
  end;

  TRelease = record
    Version: string;
    Date: string;
    Notes: string;
    Maintenance: string;
    Artifacts: array of TArtifact;
  end;

  TCatalogTool = record
    Id: string;
    Name: string;
    Summary: string;
    Homepage: string;
    Channel: string;
    Releases: array of TRelease;
  end;

  TInstalledTool = record
    Id: string;
    Name: string;
    Version: string;
    InstallDir: string;
    Channel: string;
    Suite: string;
    InstalledAt: string;
    LastUpdated: string;
  end;

  THistoryEntry = record
    Time: string;
    ToolId: string;
    Action: string;
    FromVersion: string;
    ToVersion: string;
    Status: string;
    Message: string;
    Sha256: string;
  end;

  TToolState = (tsUnknown, tsUpToDate, tsUpdateAvailable, tsNotInstalled, tsInstalledLocalOnly);

  TToolView = record
    Id: string;
    Name: string;
    Summary: string;
    Homepage: string;
    Channel: string;
    Installed: Boolean;
    CurrentVersion: string;
    LatestVersion: string;
    State: TToolState;
    InstallDir: string;
    Suite: string;
    Release: TRelease;
    Artifact: TArtifact;
    HasUpdate: Boolean;
  end;

  TToolViewArray = array of TToolView;

  TCheckResult = record
    Ok: Boolean;
    SourceURL: string;
    CheckedAt: string;
    ErrorMessage: string;
    Tools: TToolViewArray;
    UpdatesCount: Integer;
    InstalledCount: Integer;
    CatalogCount: Integer;
  end;

  TSettings = record
    Theme: string;
    Policy: string;
    IntervalMinutes: Integer;
    AutoApply: Boolean;
    IncludePrerelease: Boolean;
    TimeoutSeconds: Integer;
    IndexURLs: TStringArray;
    LastCheck: string;
    LastSource: string;
  end;

function DefaultSettings: TSettings;
function NowISO: string;
function StateToText(AState: TToolState): string;
function PolicyToText(const APolicy: string): string;
function HumanSize(ABytes: Int64): string;
function SafeFileName(const AName: string): string;
function NormalizeDir(const ADir: string): string;

implementation

function DefaultSettings: TSettings;
begin
  Result := Default(TSettings);
  Result.Theme := 'light';
  Result.Policy := ZUCStateOnStart;
  Result.IntervalMinutes := 360;
  Result.AutoApply := False;
  Result.IncludePrerelease := False;
  Result.TimeoutSeconds := 30;
  SetLength(Result.IndexURLs, 3);
  Result.IndexURLs[0] := ZUCDefaultIndexGitee;
  Result.IndexURLs[1] := ZUCDefaultIndexGitHub;
  Result.IndexURLs[2] := ZUCDefaultIndexSite;
end;

function NowISO: string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now);
end;

function StateToText(AState: TToolState): string;
begin
  case AState of
    tsUpToDate: Result := '已是最新';
    tsUpdateAvailable: Result := '发现更新';
    tsNotInstalled: Result := '未安装';
    tsInstalledLocalOnly: Result := '仅本地登记';
  else
    Result := '状态未知';
  end;
end;

function PolicyToText(const APolicy: string): string;
begin
  if APolicy = ZUCStateManual then
    Result := '仅手动检查'
  else if APolicy = ZUCStateInterval then
    Result := '定时检查'
  else
    Result := '启动时检查';
end;

function HumanSize(ABytes: Int64): string;
begin
  if ABytes >= 1024 * 1024 then
    Result := Format('%.1f MB', [ABytes / (1024 * 1024)])
  else if ABytes >= 1024 then
    Result := Format('%.1f KB', [ABytes / 1024])
  else
    Result := IntToStr(ABytes) + ' B';
end;

function SafeFileName(const AName: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    if C in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-', '+'] then
      Result := Result + C
    else
      Result := Result + '_';
  end;
  Result := StringReplace(Result, '..', '_', [rfReplaceAll]);
  if Result = '' then
    Result := 'package.zip';
end;

function NormalizeDir(const ADir: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ADir);
end;

end.