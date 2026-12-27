unit Z.UpdateCenter.Engine;

{ Z-UpdateCenter - update engine: fetch the remote index, compare installed
  tool versions, download and verify packages, install atomically, roll back
  and keep the update history. UI, CLI and MCP are thin shells over this unit. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, fpjson, Z.UpdateCenter.Types, Z.UpdateCenter.Version,
  Z.UpdateCenter.SHA256, Z.UpdateCenter.JsonUtil, Z.UpdateCenter.Storage,
  Z.UpdateCenter.Net, Z.UpdateCenter.Package;

type
  TEngineLogProc = procedure(const Msg: string) of object;
  TEngineProgressProc = procedure(const Stage: string; Cur, Total: Int64) of object;

  TUpdateEngine = class
  private
    FSettings: TSettings;
    FRegistry: TInstalledToolArray;
    FCatalog: array of TCatalogTool;
    FIndexSource: string;
    FIndexError: string;
    FIndexOverride: string;
    FLastCheck: TCheckResult;
    FOnLog: TEngineLogProc;
    FOnProgress: TEngineProgressProc;
    FNetStage: string;
    procedure DoLog(const Msg: string);
    procedure SetProgress(const Stage: string; Cur, Total: Int64);
    procedure NetProgress(Cur, Total: Int64);
    function ParseIndex(const Text: string; out Err: string): Boolean;
    function LoadIndexFile(const FileName: string; out Err: string): Boolean;
    procedure SaveIndexCache(const Text: string);
    function BuildViews: TToolViewArray;
    procedure RecomputeSummary(var R: TCheckResult);
    function IsPlatformMatch(const P: string): Boolean;
    function PickArtifact(const R: TRelease; out A: TArtifact): Boolean;
    function PickLatestRelease(const T: TCatalogTool; out Rel: TRelease; out Art: TArtifact): Boolean;
    function DownloadArtifact(const ToolId, Version: string; const Art: TArtifact;
      out LocalFile: string; out Err: string): Boolean;
    function ResolveInstallDirFor(const Tool: TInstalledTool): string;
    procedure UpsertRegistry(const View: TToolView; const RelDir: string; const VersionStr: string);
    procedure UpdateViewAfterChange(const ToolId, NewVersion, NewStateText: string; HasUpdate: Boolean);
    function FindCatalogIndex(const Id: string): Integer;
    function FindToolIndexInCheck(const Id: string): Integer;
  public
    constructor Create;
    procedure LoadAll;
    procedure PersistSettings;
    property Settings: TSettings read FSettings write FSettings;
    property Registry: TInstalledToolArray read FRegistry;
    property IndexSource: string read FIndexSource;
    property IndexError: string read FIndexError;
    property LastCheck: TCheckResult read FLastCheck;
    property IndexOverride: string read FIndexOverride write FIndexOverride;
    property OnLog: TEngineLogProc read FOnLog write FOnLog;
    property OnProgress: TEngineProgressProc read FOnProgress write FOnProgress;
    function CatalogCount: Integer;
    function FetchIndex(out Err: string): Boolean;
    function LoadCachedIndex(out Err: string): Boolean;
    function CheckForUpdates(out Err: string): Boolean;
    function ApplyUpdate(const ToolId: string; out Msg, Err: string): Boolean;
    function ApplyAll(out UpdatedCount: Integer; out Msg, Err: string): Boolean;
    function RollbackTool(const ToolId: string; out Msg, Err: string): Boolean;
    function History(Limit: Integer): THistoryEntryArray;
    function FindView(const ToolId: string): TToolView;
    procedure RefreshViews;
    function HasBackup(const ToolId: string): Boolean;
  end;

implementation

function FileSizeOnDisk(const FileName: string): Int64;
var
  FS: TFileStream;
begin
  FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    Result := FS.Size;
  finally
    FS.Free;
  end;
end;

constructor TUpdateEngine.Create;
begin
  inherited Create;
  FSettings := DefaultSettings;
  FRegistry := nil;
  FLastCheck := Default(TCheckResult);
  SetLength(FCatalog, 0);
end;

procedure TUpdateEngine.RefreshViews;
begin
  FLastCheck.Tools := BuildViews;
  RecomputeSummary(FLastCheck);
end;

procedure TUpdateEngine.LoadAll;
var
  CacheErr: string;
begin
  EnsureDataDirs;
  FSettings := LoadSettings;
  LoadRegistry(FRegistry);
  FLastCheck := Default(TCheckResult);
  FCatalog := nil;
  if FileExists(CacheDir + 'index-cache.json') and LoadCachedIndex(CacheErr) then
  begin
    FLastCheck.Ok := True;
    FLastCheck.SourceURL := '本地缓存';
    FLastCheck.ErrorMessage := '尚未联网检查，当前显示上一次成功获取的索引缓存';
  end;
  FLastCheck.Tools := BuildViews;
  RecomputeSummary(FLastCheck);
end;

procedure TUpdateEngine.PersistSettings;
begin
  SaveSettings(FSettings);
end;

procedure TUpdateEngine.DoLog(const Msg: string);
begin
  if Assigned(FOnLog) then
    FOnLog(Msg);
end;

procedure TUpdateEngine.SetProgress(const Stage: string; Cur, Total: Int64);
begin
  if Assigned(FOnProgress) then
    FOnProgress(Stage, Cur, Total);
end;

procedure TUpdateEngine.NetProgress(Cur, Total: Int64);
begin
  SetProgress(FNetStage, Cur, Total);
end;

function TUpdateEngine.CatalogCount: Integer;
begin
  Result := Length(FCatalog);
end;

function TUpdateEngine.IsPlatformMatch(const P: string): Boolean;
begin
  Result := (P = '') or SameText(P, ZUCPlatform) or SameText(P, 'windows') or
    SameText(P, 'win64') or SameText(P, 'any');
end;

function TUpdateEngine.PickArtifact(const R: TRelease; out A: TArtifact): Boolean;
var
  I: Integer;
begin
  Result := False;
  A := Default(TArtifact);
  for I := 0 to High(R.Artifacts) do
  begin
    if not SameText(R.Artifacts[I].Kind, 'zip') then
      Continue;
    if not IsPlatformMatch(R.Artifacts[I].Platform) then
      Continue;
    if (R.Artifacts[I].URL = '') or (R.Artifacts[I].Sha256 = '') then
      Continue;
    A := R.Artifacts[I];
    Exit(True);
  end;
end;

function TUpdateEngine.PickLatestRelease(const T: TCatalogTool; out Rel: TRelease;
  out Art: TArtifact): Boolean;
var
  I: Integer;
  R: TRelease;
  A: TArtifact;
  BestFound: Boolean;
  BestVersion: string;
begin
  Result := False;
  Rel := Default(TRelease);
  Art := Default(TArtifact);
  BestFound := False;
  BestVersion := '';
  for I := 0 to High(T.Releases) do
  begin
    R := T.Releases[I];
    if R.Version = '' then
      Continue;
    if (not FSettings.IncludePrerelease) and IsPreReleaseVersion(R.Version) then
      Continue;
    if not PickArtifact(R, A) then
      Continue;
    if (not BestFound) or IsNewerVersion(R.Version, BestVersion) then
    begin
      BestFound := True;
      BestVersion := R.Version;
      Rel := R;
      Art := A;
    end;
  end;
  Result := BestFound;
end;

function TUpdateEngine.ParseIndex(const Text: string; out Err: string): Boolean;
var
  O, ToolObj, RO, AO: TJSONObject;
  ToolsA, ReleasesA, ArtsA, MirrorsA: TJSONArray;
  I, J, K, N: Integer;
  Tool: TCatalogTool;
  Rel: TRelease;
  Art: TArtifact;
  Schema, ToolCount: Integer;
  Mirrors: TStringArray;
  Idx: Integer;
begin
  Result := False;
  Err := '';
  if not ParseJSONObject(Text, O, Err) then
    Exit;
  try
    Schema := JInt(O, 'schema', ZUCSchema);
    if Schema > ZUCSchema then
    begin
      Err := '更新索引版本过新（schema=' + IntToStr(Schema) + '），请升级 Z-UpdateCenter';
      Exit;
    end;
    ToolsA := JArr(O, 'tools');
    if ToolsA = nil then
    begin
      Err := '更新索引缺少 tools 数组';
      Exit;
    end;
    SetLength(FCatalog, 0);
    ToolCount := 0;
    for I := 0 to ToolsA.Count - 1 do
    begin
      if ToolsA.Items[I].JSONType <> jtObject then
        Continue;
      ToolObj := TJSONObject(ToolsA.Items[I]);
      Tool := Default(TCatalogTool);
      Tool.Id := Trim(JStr(ToolObj, 'id'));
      if Tool.Id = '' then
        Continue;
      Tool.Name := JStr(ToolObj, 'name', Tool.Id);
      Tool.Summary := JStr(ToolObj, 'summary', '');
      Tool.Homepage := JStr(ToolObj, 'homepage', '');
      Tool.Channel := JStr(ToolObj, 'channel', 'stable');
      ReleasesA := JArr(ToolObj, 'releases');
      if ReleasesA <> nil then
      begin
        SetLength(Tool.Releases, ReleasesA.Count);
        N := 0;
        for J := 0 to ReleasesA.Count - 1 do
        begin
          if ReleasesA.Items[J].JSONType <> jtObject then
            Continue;
          RO := TJSONObject(ReleasesA.Items[J]);
          Rel := Default(TRelease);
          Rel.Version := Trim(JStr(RO, 'version'));
          if Rel.Version = '' then
            Continue;
          Rel.Date := JStr(RO, 'date', '');
          Rel.Notes := JStr(RO, 'notes', '');
          Rel.Maintenance := JStr(RO, 'maintenance', '');
          ArtsA := JArr(RO, 'artifacts');
          if ArtsA <> nil then
          begin
            SetLength(Rel.Artifacts, ArtsA.Count);
            Idx := 0;
            for K := 0 to ArtsA.Count - 1 do
            begin
              if ArtsA.Items[K].JSONType <> jtObject then
                Continue;
              AO := TJSONObject(ArtsA.Items[K]);
              Art := Default(TArtifact);
              Art.Platform := JStr(AO, 'platform', ZUCPlatform);
              Art.Kind := JStr(AO, 'kind', 'zip');
              Art.FileName := JStr(AO, 'file', '');
              Art.URL := Trim(JStr(AO, 'url', ''));
              Art.Sha256 := LowerCase(Trim(JStr(AO, 'sha256', '')));
              Art.Size := JInt(AO, 'size', 0);
              MirrorsA := JArr(AO, 'mirrors');
              if MirrorsA <> nil then
              begin
                Mirrors := ArrayToStrings(MirrorsA);
                Art.Mirrors := Mirrors;
              end;
              if (Art.URL <> '') and (Length(Art.Sha256) = 64) and (Art.Size >= 0) then
              begin
                Rel.Artifacts[Idx] := Art;
                Inc(Idx);
              end;
            end;
            SetLength(Rel.Artifacts, Idx);
          end;
          Tool.Releases[N] := Rel;
          Inc(N);
        end;
        SetLength(Tool.Releases, N);
      end;
      SetLength(FCatalog, ToolCount + 1);
      FCatalog[ToolCount] := Tool;
      Inc(ToolCount);
    end;
    Result := True;
  finally
    O.Free;
  end;
end;

procedure TUpdateEngine.SaveIndexCache(const Text: string);
var
  FS: TFileStream;
  FileName: string;
begin
  try
    ForceDirectories(CacheDir);
    FileName := CacheDir + 'index-cache.json';
    FS := TFileStream.Create(FileName, fmCreate);
    try
      if Length(Text) > 0 then
        FS.WriteBuffer(Text[1], Length(Text));
    finally
      FS.Free;
    end;
  except
    // Cache is best-effort only.
  end;
end;

function TUpdateEngine.LoadIndexFile(const FileName: string; out Err: string): Boolean;
var
  FS: TFileStream;
  Text: string;
begin
  Result := False;
  Err := '';
  if not FileExists(FileName) then
  begin
    Err := '本地索引文件不存在';
    Exit;
  end;
  try
    FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Text, FS.Size);
      if FS.Size > 0 then
        FS.ReadBuffer(Text[1], FS.Size);
    finally
      FS.Free;
    end;
  except
    on E: Exception do
    begin
      Err := '读取本地索引失败：' + E.Message;
      Exit;
    end;
  end;
  Result := ParseIndex(Text, Err);
  if Result then
    FIndexSource := '本地文件';
end;

function TUpdateEngine.FetchIndex(out Err: string): Boolean;
var
  URLs: TStringArray;
  I: Integer;
  Status: Integer;
  Body, NetErr, ParseErr, LastErr: string;
  URL: string;
begin
  Result := False;
  Err := '';
  URLs := nil;
  if FIndexOverride <> '' then
  begin
    SetLength(URLs, 1);
    URLs[0] := FIndexOverride;
  end
  else if Length(FSettings.IndexURLs) > 0 then
    URLs := FSettings.IndexURLs
  else
    URLs := DefaultSettings.IndexURLs;
  LastErr := '';
  FIndexError := '';
  for I := 0 to High(URLs) do
  begin
    URL := Trim(URLs[I]);
    if URL = '' then
      Continue;
    DoLog('读取更新索引：' + URL);
    Status := HttpGet(URL, FSettings.TimeoutSeconds, Body, NetErr);
    if Status = 200 then
    begin
      if ParseIndex(Body, ParseErr) then
      begin
        FIndexSource := URL;
        FIndexError := '';
        SaveIndexCache(Body);
        Result := True;
        Exit;
      end
      else
        LastErr := URL + '：' + ParseErr;
    end
    else
    begin
      if NetErr = '' then
        NetErr := 'HTTP ' + IntToStr(Status);
      LastErr := URL + '：' + NetErr;
    end;
    DoLog('更新源不可用：' + LastErr);
  end;
  FIndexError := LastErr;
  Err := '无法获取远程更新索引（已尝试 ' + IntToStr(Length(URLs)) + ' 个更新源）：' + LastErr;
end;

function TUpdateEngine.LoadCachedIndex(out Err: string): Boolean;
var
  FileName: string;
begin
  FileName := CacheDir + 'index-cache.json';
  Result := LoadIndexFile(FileName, Err);
  if Result then
    FIndexSource := '本地缓存';
end;

function TUpdateEngine.BuildViews: TToolViewArray;
var
  I, J, Count, PosInst: Integer;
  View: TToolView;
  Rel: TRelease;
  Art: TArtifact;
  Installed: TInstalledTool;
begin
  SetLength(Result, 0);
  Count := 0;
  // Catalog tools first.
  for I := 0 to High(FCatalog) do
  begin
    View := Default(TToolView);
    View.Id := FCatalog[I].Id;
    View.Name := FCatalog[I].Name;
    View.Summary := FCatalog[I].Summary;
    View.Homepage := FCatalog[I].Homepage;
    View.Channel := FCatalog[I].Channel;
    if PickLatestRelease(FCatalog[I], Rel, Art) then
    begin
      View.Release := Rel;
      View.Artifact := Art;
      View.LatestVersion := Rel.Version;
    end;
    PosInst := FindInstalled(FRegistry, View.Id);
    View.Installed := PosInst >= 0;
    if PosInst >= 0 then
    begin
      Installed := FRegistry[PosInst];
      View.CurrentVersion := Installed.Version;
      View.InstallDir := ResolveInstallDirFor(Installed);
      View.Suite := Installed.Suite;
      if View.LatestVersion <> '' then
      begin
        if IsNewerVersion(View.LatestVersion, Installed.Version) then
        begin
          View.State := tsUpdateAvailable;
          View.HasUpdate := True;
        end
        else
          View.State := tsUpToDate;
      end
      else
        View.State := tsInstalledLocalOnly;
    end
    else
    begin
      View.State := tsNotInstalled;
      View.InstallDir := ToolsRootDir + SafeFileName(View.Id);
    end;
    SetLength(Result, Count + 1);
    Result[Count] := View;
    Inc(Count);
  end;
  // Installed tools absent from the catalog stay visible as local-only rows.
  for J := 0 to High(FRegistry) do
  begin
    if FRegistry[J].Id = '' then
      Continue;
    if J <> FindInstalled(FRegistry, FRegistry[J].Id) then
      Continue; // duplicate registry ids: only keep the first
    if FindCatalogIndex(FRegistry[J].Id) >= 0 then
      Continue;
    View := Default(TToolView);
    View.Id := FRegistry[J].Id;
    View.Name := FRegistry[J].Name;
    if View.Name = '' then
      View.Name := FRegistry[J].Id;
    View.Installed := True;
    View.CurrentVersion := FRegistry[J].Version;
    View.InstallDir := ResolveInstallDirFor(FRegistry[J]);
    View.Suite := FRegistry[J].Suite;
    View.Channel := FRegistry[J].Channel;
    View.State := tsInstalledLocalOnly;
    SetLength(Result, Count + 1);
    Result[Count] := View;
    Inc(Count);
  end;
end;

function TUpdateEngine.FindCatalogIndex(const Id: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FCatalog) do
    if SameText(FCatalog[I].Id, Id) then
      Exit(I);
  Result := -1;
end;

procedure TUpdateEngine.RecomputeSummary(var R: TCheckResult);
var
  I: Integer;
begin
  R.UpdatesCount := 0;
  R.InstalledCount := Length(FRegistry);
  R.CatalogCount := Length(FCatalog);
  for I := 0 to High(R.Tools) do
    if R.Tools[I].HasUpdate then
      Inc(R.UpdatesCount);
end;

function TUpdateEngine.CheckForUpdates(out Err: string): Boolean;
begin
  Result := False;
  Err := '';
  if not FetchIndex(Err) then
  begin
    FLastCheck.Ok := False;
    FLastCheck.CheckedAt := NowISO;
    FLastCheck.ErrorMessage := Err;
    Exit;
  end;
  FLastCheck := Default(TCheckResult);
  FLastCheck.Ok := True;
  FLastCheck.SourceURL := FIndexSource;
  FLastCheck.CheckedAt := NowISO;
  FLastCheck.Tools := BuildViews;
  RecomputeSummary(FLastCheck);
  FSettings.LastCheck := FLastCheck.CheckedAt;
  FSettings.LastSource := FLastCheck.SourceURL;
  PersistSettings;
  DoLog('更新检查完成：' + IntToStr(FLastCheck.InstalledCount) + ' 个已安装，' +
    IntToStr(FLastCheck.UpdatesCount) + ' 个可更新');
  Result := True;
end;

function TUpdateEngine.ResolveInstallDirFor(const Tool: TInstalledTool): string;
begin
  Result := ResolveInstallDir(Tool.InstallDir);
  if Result = '' then
    Result := ExcludeTrailingPathDelimiter(ToolsRootDir + SafeFileName(Tool.Id));
end;

function TUpdateEngine.DownloadArtifact(const ToolId, Version: string;
  const Art: TArtifact; out LocalFile: string; out Err: string): Boolean;
var
  Candidates: TStringArray;
  I, Status, N: Integer;
  URL, NetErr, Hash, ShaErr, LocalErr: string;
  Bytes: Int64;
  HashMatch: Boolean;
begin
  Result := False;
  Err := '';
  LocalFile := CacheDir + SafeFileName(ToolId) + '-' + SafeFileName(Version) + '-' +
    SafeFileName(Art.FileName);
  if Art.FileName = '' then
    LocalFile := CacheDir + SafeFileName(ToolId) + '-' + SafeFileName(Version) + '.zip';
  ForceDirectories(CacheDir);
  // Reuse a complete cached download.
  if FileExists(LocalFile) then
  begin
    if (Art.Size > 0) and (FileSizeOnDisk(LocalFile) <> Art.Size) then
      DeleteFile(LocalFile)
    else
    begin
      Hash := SHA256File(LocalFile, ShaErr);
      if (ShaErr = '') and SameText(Hash, Art.Sha256) then
      begin
        DoLog('复用已下载并通过校验的缓存包：' + ExtractFileName(LocalFile));
        Exit(True);
      end;
      DeleteFile(LocalFile);
    end;
  end;
  SetLength(Candidates, 1 + Length(Art.Mirrors));
  Candidates[0] := Art.URL;
  for I := 0 to High(Art.Mirrors) do
    Candidates[I + 1] := Art.Mirrors[I];
  LocalErr := '';
  for I := 0 to High(Candidates) do
  begin
    URL := Trim(Candidates[I]);
    if URL = '' then
      Continue;
    DoLog('下载 ' + ToolId + ' ' + Version + '：' + URL);
    FNetStage := '下载 ' + ToolId + ' ' + Version;
    SetProgress(FNetStage, 0, Art.Size);
    Status := HttpDownloadFile(URL, LocalFile, FSettings.TimeoutSeconds, @NetProgress, Bytes, NetErr);
    if Status <> 200 then
    begin
      if NetErr = '' then
        NetErr := 'HTTP ' + IntToStr(Status);
      LocalErr := URL + '：' + NetErr;
      DoLog('下载失败：' + LocalErr);
      DeleteFile(LocalFile);
      Continue;
    end;
    if (Art.Size > 0) and (Bytes <> Art.Size) then
    begin
      LocalErr := URL + '：文件大小不符（期望 ' + IntToStr(Art.Size) + '，实际 ' + IntToStr(Bytes) + '）';
      DoLog(LocalErr);
      DeleteFile(LocalFile);
      Continue;
    end;
    SetProgress('校验 SHA-256 ' + ToolId + ' ' + Version, Bytes, Bytes);
    Hash := SHA256File(LocalFile, ShaErr);
    if ShaErr <> '' then
    begin
      LocalErr := URL + '：' + ShaErr;
      DeleteFile(LocalFile);
      Continue;
    end;
    HashMatch := SameText(Hash, Art.Sha256);
    if not HashMatch then
    begin
      LocalErr := URL + '：SHA-256 校验失败（期望 ' + Art.Sha256 + '，实际 ' + Hash + '）';
      DoLog(LocalErr);
      DeleteFile(LocalFile);
      Continue;
    end;
    SetProgress('下载完成', Bytes, Bytes);
    Result := True;
    Exit;
  end;
  if LocalErr = '' then
    LocalErr := '更新条目没有可用的下载地址';
  Err := '下载 ' + ToolId + ' ' + Version + ' 失败：' + LocalErr;
end;

procedure TUpdateEngine.UpsertRegistry(const View: TToolView; const RelDir: string;
  const VersionStr: string);
var
  Idx: Integer;
begin
  Idx := FindInstalled(FRegistry, View.Id);
  if Idx < 0 then
  begin
    SetLength(FRegistry, Length(FRegistry) + 1);
    Idx := High(FRegistry);
    FRegistry[Idx] := Default(TInstalledTool);
    FRegistry[Idx].Id := View.Id;
    FRegistry[Idx].InstalledAt := NowISO;
    FRegistry[Idx].Suite := View.Suite;
    if FRegistry[Idx].Suite = '' then
      FRegistry[Idx].Suite := 'z-suite';
  end;
  FRegistry[Idx].Name := View.Name;
  FRegistry[Idx].Version := VersionStr;
  FRegistry[Idx].InstallDir := RelDir;
  FRegistry[Idx].Channel := View.Channel;
  FRegistry[Idx].LastUpdated := NowISO;
  SaveRegistry(FRegistry);
end;

procedure TUpdateEngine.UpdateViewAfterChange(const ToolId, NewVersion, NewStateText: string;
  HasUpdate: Boolean);
var
  I: Integer;
begin
  for I := 0 to High(FLastCheck.Tools) do
    if SameText(FLastCheck.Tools[I].Id, ToolId) then
    begin
      FLastCheck.Tools[I].CurrentVersion := NewVersion;
      FLastCheck.Tools[I].Installed := True;
      FLastCheck.Tools[I].HasUpdate := HasUpdate;
      if HasUpdate then
        FLastCheck.Tools[I].State := tsUpdateAvailable
      else if NewStateText = 'local' then
        FLastCheck.Tools[I].State := tsInstalledLocalOnly
      else
        FLastCheck.Tools[I].State := tsUpToDate;
    end;
  RecomputeSummary(FLastCheck);
end;

function TUpdateEngine.ApplyUpdate(const ToolId: string; out Msg, Err: string): Boolean;
var
  View: TToolView;
  LocalFile, StageDir, InstallDir, BackupPath, OldVersion, Hash, ShaErr: string;
  OldRel: TInstalledTool;
  Idx: Integer;
  Hist: THistoryEntry;
begin
  Result := False;
  Msg := '';
  Err := '';
  EnsureDataDirs;
  if (not FLastCheck.Ok) or (Length(FLastCheck.Tools) = 0) then
    if not CheckForUpdates(Err) then
      Exit;
  View := FindView(ToolId);
  if View.Id = '' then
  begin
    Err := '未找到工具：' + ToolId;
    Exit;
  end;
  if View.State = tsInstalledLocalOnly then
  begin
    Err := '远程索引中没有 ' + View.Name + ' 的更新条目';
    Exit;
  end;
  if View.LatestVersion = '' then
  begin
    Err := '远程索引中没有 ' + View.Name + ' 的可用 ZIP 发布包';
    Exit;
  end;
  if View.Installed and (not View.HasUpdate) then
  begin
    Msg := View.Name + ' 已是最新版本（' + View.CurrentVersion + '）';
    Exit(True);
  end;
  // Download and verify.
  if not DownloadArtifact(View.Id, View.LatestVersion, View.Artifact, LocalFile, Err) then
  begin
    Hist := Default(THistoryEntry);
    Hist.Time := NowISO; Hist.ToolId := View.Id; Hist.Action := 'update';
    Hist.FromVersion := View.CurrentVersion; Hist.ToVersion := View.LatestVersion;
    Hist.Status := 'failed'; Hist.Message := Err; Hist.Sha256 := View.Artifact.Sha256;
    AppendHistory(Hist);
    Exit;
  end;
  Hash := SHA256File(LocalFile, ShaErr);
  // Extract into staging.
  StageDir := StagingDir + SafeFileName(View.Id);
  SetProgress('解压 ' + View.Name + ' ' + View.LatestVersion, 0, 0);
  if not ExtractZipToDir(LocalFile, StageDir, Err) then
  begin
    Hist := Default(THistoryEntry);
    Hist.Time := NowISO; Hist.ToolId := View.Id; Hist.Action := 'update';
    Hist.FromVersion := View.CurrentVersion; Hist.ToVersion := View.LatestVersion;
    Hist.Status := 'failed'; Hist.Message := Err; Hist.Sha256 := Hash;
    AppendHistory(Hist);
    Exit;
  end;
  // Install into the tool directory.
  Idx := FindInstalled(FRegistry, View.Id);
  if Idx >= 0 then
  begin
    OldRel := FRegistry[Idx];
    OldVersion := OldRel.Version;
    InstallDir := ResolveInstallDirFor(OldRel);
  end
  else
  begin
    OldVersion := '';
    InstallDir := ToolsRootDir + SafeFileName(View.Id);
  end;
  SetProgress('安装 ' + View.Name + ' ' + View.LatestVersion, 0, 0);
  if not ApplyStagedDir(View.Id, OldVersion, View.LatestVersion, StageDir, InstallDir, BackupPath, Err) then
  begin
    Hist := Default(THistoryEntry);
    Hist.Time := NowISO; Hist.ToolId := View.Id; Hist.Action := 'update';
    Hist.FromVersion := OldVersion; Hist.ToVersion := View.LatestVersion;
    Hist.Status := 'failed'; Hist.Message := Err; Hist.Sha256 := Hash;
    AppendHistory(Hist);
    Exit;
  end;
  // Commit registry + history.
  UpsertRegistry(View, MakeRegistryRelDir(InstallDir), View.LatestVersion);
  Hist := Default(THistoryEntry);
  Hist.Time := NowISO; Hist.ToolId := View.Id;
  if OldVersion = '' then
    Hist.Action := 'install'
  else
    Hist.Action := 'update';
  Hist.FromVersion := OldVersion;
  Hist.ToVersion := View.LatestVersion;
  Hist.Status := 'ok';
  if OldVersion = '' then
    Hist.Message := '安装 ' + View.Name + ' ' + View.LatestVersion
  else
    Hist.Message := '更新 ' + View.Name + '：' + OldVersion + ' → ' + View.LatestVersion;
  Hist.Sha256 := Hash;
  AppendHistory(Hist);
  UpdateViewAfterChange(View.Id, View.LatestVersion, 'up-to-date', False);
  if OldVersion = '' then
    Msg := '已安装 ' + View.Name + ' ' + View.LatestVersion
  else
    Msg := '已更新 ' + View.Name + '：' + OldVersion + ' → ' + View.LatestVersion;
  DoLog(Msg);
  SetProgress('完成', 1, 1);
  Result := True;
end;

function TUpdateEngine.ApplyAll(out UpdatedCount: Integer; out Msg, Err: string): Boolean;
var
  I: Integer;
  SingleMsg, SingleErr: string;
  FailedCount: Integer;
  Failures: string;
  Ids: TStringArray;
begin
  Result := True;
  UpdatedCount := 0;
  FailedCount := 0;
  Failures := '';
  Err := '';
  Msg := '';
  if (not FLastCheck.Ok) or (Length(FLastCheck.Tools) = 0) then
    if not CheckForUpdates(Err) then
    begin
      Result := False;
      Exit;
    end;
  // Snapshot ids first because views are refreshed in place during the loop.
  SetLength(Ids, 0);
  for I := 0 to High(FLastCheck.Tools) do
    if FLastCheck.Tools[I].HasUpdate then
    begin
      SetLength(Ids, Length(Ids) + 1);
      Ids[High(Ids)] := FLastCheck.Tools[I].Id;
    end;
  if Length(Ids) = 0 then
  begin
    Msg := '所有已安装工具均为最新版本';
    Exit(True);
  end;
  for I := 0 to High(Ids) do
  begin
    SingleMsg := '';
    SingleErr := '';
    if ApplyUpdate(Ids[I], SingleMsg, SingleErr) then
      Inc(UpdatedCount)
    else
    begin
      Inc(FailedCount);
      if Failures <> '' then
        Failures := Failures + '；';
      Failures := Failures + Ids[I] + '：' + SingleErr;
    end;
  end;
  if FailedCount = 0 then
    Msg := '已更新 ' + IntToStr(UpdatedCount) + ' 个工具'
  else
  begin
    Msg := '完成 ' + IntToStr(UpdatedCount) + ' 个，失败 ' + IntToStr(FailedCount) + ' 个';
    Err := Failures;
    Result := False;
  end;
  DoLog(Msg);
end;

function TUpdateEngine.RollbackTool(const ToolId: string; out Msg, Err: string): Boolean;
var
  Idx: Integer;
  Tool: TInstalledTool;
  InstallDir, Restored, OldVersion: string;
  Hist: THistoryEntry;
  NewState: string;
begin
  Result := False;
  Msg := '';
  Err := '';
  EnsureDataDirs;
  Idx := FindInstalled(FRegistry, ToolId);
  if Idx < 0 then
  begin
    Err := '工具未安装或未登记：' + ToolId;
    Exit;
  end;
  Tool := FRegistry[Idx];
  InstallDir := ResolveInstallDirFor(Tool);
  OldVersion := Tool.Version;
  if not RollbackFromBackup(Tool.Id, InstallDir, Restored, Err) then
    Exit;
  FRegistry[Idx].Version := Restored;
  FRegistry[Idx].LastUpdated := NowISO;
  SaveRegistry(FRegistry);
  Hist := Default(THistoryEntry);
  Hist.Time := NowISO; Hist.ToolId := Tool.Id; Hist.Action := 'rollback';
  Hist.FromVersion := OldVersion; Hist.ToVersion := Restored;
  Hist.Status := 'ok'; Hist.Message := '回滚 ' + Tool.Name + '：' + OldVersion + ' → ' + Restored;
  AppendHistory(Hist);
  // Refresh the displayed view without network.
  NewState := 'up-to-date';
  UpdateViewAfterChange(Tool.Id, Restored, NewState, False);
  // If the catalog knows a newer release than the restored version, re-mark update.
  if FLastCheck.Ok then
  begin
    if FindToolIndexInCheck(Tool.Id) >= 0 then
    begin
      if (FLastCheck.Tools[FindToolIndexInCheck(Tool.Id)].LatestVersion <> '') and
        IsNewerVersion(FLastCheck.Tools[FindToolIndexInCheck(Tool.Id)].LatestVersion, Restored) then
        UpdateViewAfterChange(Tool.Id, Restored, 'up-to-date', True);
    end;
  end;
  Msg := '已回滚 ' + Tool.Name + '：' + OldVersion + ' → ' + Restored;
  DoLog(Msg);
  Result := True;
end;

function TUpdateEngine.FindToolIndexInCheck(const Id: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FLastCheck.Tools) do
    if SameText(FLastCheck.Tools[I].Id, Id) then
      Exit(I);
  Result := -1;
end;

function TUpdateEngine.FindView(const ToolId: string): TToolView;
var
  I: Integer;
begin
  Result := Default(TToolView);
  for I := 0 to High(FLastCheck.Tools) do
    if SameText(FLastCheck.Tools[I].Id, ToolId) then
      Exit(FLastCheck.Tools[I]);
end;

function TUpdateEngine.HasBackup(const ToolId: string): Boolean;
begin
  Result := FindLatestBackup(ToolId) <> '';
end;

function TUpdateEngine.History(Limit: Integer): THistoryEntryArray;
begin
  Result := LoadHistory(Limit);
end;

end.