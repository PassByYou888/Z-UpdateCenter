unit Z.UpdateCenter.Package;

{ Z-UpdateCenter - package extraction and transactional installation.
  Every install first copies the existing tool folder into
  data\backup\<tool>\<timestamp>\files, then swaps in the staged folder.
  A failed swap restores the old folder; rollback replays the latest backup. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, zipper, Z.UpdateCenter.Types, Z.UpdateCenter.JsonUtil,
  Z.UpdateCenter.Storage;

function CopyDirTree(const SrcDir, DstDir: string): Boolean;
function DeleteDirTree(const Dir: string): Boolean;
function ExtractZipToDir(const ZipFile, DestDir: string; out Err: string): Boolean;
function BackupCurrent(const ToolId, OldVersion, InstallDir: string;
  out BackupPath: string; out Err: string): Boolean;
function ApplyStagedDir(const ToolId, OldVersion, NewVersion, StagedDir,
  InstallDir: string; out BackupPath: string; out Err: string): Boolean;
function FindLatestBackup(const ToolId: string): string;
function RollbackFromBackup(const ToolId, InstallDir: string;
  out RestoredVersion: string; out Err: string): Boolean;

implementation

uses
  fpjson;

function ListNames(const Dir: string): TStringList;
var
  SR: TSearchRec;
begin
  Result := TStringList.Create;
  if not DirectoryExists(Dir) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') then
          Result.Add(SR.Name);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
end;

function CopyFileStream(const Src, Dst: string): Boolean;
var
  FSIn, FSOut: TFileStream;
begin
  Result := False;
  try
    FSIn := TFileStream.Create(Src, fmOpenRead or fmShareDenyNone);
    try
      FSOut := TFileStream.Create(Dst, fmCreate);
      try
        FSOut.CopyFrom(FSIn, 0);
        Result := True;
      finally
        FSOut.Free;
      end;
    finally
      FSIn.Free;
    end;
  except
    Result := False;
  end;
end;

function CopyDirTree(const SrcDir, DstDir: string): Boolean;
var
  SR: TSearchRec;
  S, D: string;
begin
  Result := False;
  if not DirectoryExists(SrcDir) then
    Exit;
  if not ForceDirectories(DstDir) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(SrcDir) + '*', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then
          Continue;
        S := IncludeTrailingPathDelimiter(SrcDir) + SR.Name;
        D := IncludeTrailingPathDelimiter(DstDir) + SR.Name;
        if (SR.Attr and faDirectory) <> 0 then
        begin
          if not CopyDirTree(S, D) then
            Exit;
        end
        else if not CopyFileStream(S, D) then
          Exit;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
  Result := True;
end;

function DeleteDirTree(const Dir: string): Boolean;
var
  SR: TSearchRec;
  S: string;
  Attr: LongInt;
begin
  Result := True;
  if not DirectoryExists(Dir) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then
          Continue;
        S := IncludeTrailingPathDelimiter(Dir) + SR.Name;
        if (SR.Attr and faDirectory) <> 0 then
          DeleteDirTree(S)
        else
        begin
          if not DeleteFile(S) then
          begin
            Attr := FileGetAttr(S);
            if (Attr and faReadOnly) <> 0 then
              FileSetAttr(S, Attr and not faReadOnly);
            if not DeleteFile(S) then
              Result := False;
          end;
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
  if not RemoveDir(Dir) then
  begin
    // Clear read-only directory attribute and retry once.
    Attr := FileGetAttr(Dir);
    if Attr >= 0 then
      FileSetAttr(Dir, Attr and not faReadOnly);
    if not RemoveDir(Dir) then
      Result := False;
  end;
end;

function IsUnsafeZipName(const Name: string): Boolean;
var
  S: string;
  P: Integer;
begin
  Result := True;
  S := StringReplace(Name, '/', '\', [rfReplaceAll]);
  if (S = '') or (S[1] = '\') or (Pos(':', S) > 0) then
    Exit;
  // Reject any ".." path segment.
  while S <> '' do
  begin
    P := Pos('\', S);
    if P > 0 then
    begin
      if Copy(S, 1, P - 1) = '..' then
        Exit;
      Delete(S, 1, P);
    end
    else
    begin
      if S = '..' then
        Exit;
      S := '';
    end;
  end;
  Result := False;
end;

procedure FlattenSingleRoot(const DestDir: string);
var
  Names: TStringList;
  I: Integer;
  Root, Child: string;
begin
  Names := ListNames(DestDir);
  try
    if Names.Count <> 1 then
      Exit;
    Root := IncludeTrailingPathDelimiter(DestDir) + Names[0];
    if not DirectoryExists(Root) then
      Exit;
    Names.Clear;
    Names.Assign(ListNames(Root));
    for I := 0 to Names.Count - 1 do
    begin
      Child := Names[I];
      if not RenameFile(IncludeTrailingPathDelimiter(Root) + Child,
        IncludeTrailingPathDelimiter(DestDir) + Child) then
        Exit; // leave the original layout if moving is not possible
    end;
    RemoveDir(Root);
  finally
    Names.Free;
  end;
end;

function ExtractZipToDir(const ZipFile, DestDir: string; out Err: string): Boolean;
var
  UnZipper: TUnZipper;
  I: Integer;
begin
  Result := False;
  Err := '';
  if not FileExists(ZipFile) then
  begin
    Err := '压缩包不存在：' + ExtractFileName(ZipFile);
    Exit;
  end;
  DeleteDirTree(DestDir);
  if not ForceDirectories(DestDir) then
  begin
    Err := '无法创建解压目录';
    Exit;
  end;
  try
    UnZipper := TUnZipper.Create;
    try
      UnZipper.FileName := ZipFile;
      UnZipper.OutputPath := IncludeTrailingPathDelimiter(DestDir);
      UnZipper.Examine;
      if UnZipper.Entries.Count = 0 then
      begin
        Err := '压缩包内没有任何文件';
        Exit;
      end;
      for I := 0 to UnZipper.Entries.Count - 1 do
        if IsUnsafeZipName(UnZipper.Entries[I].ArchiveFileName) then
        begin
          Err := '压缩包包含不安全的路径：' + UnZipper.Entries[I].ArchiveFileName;
          Exit;
        end;
      UnZipper.UnZipAllFiles;
      FlattenSingleRoot(DestDir);
      Result := True;
    finally
      UnZipper.Free;
    end;
  except
    on E: Exception do
      Err := '解压失败：' + E.Message;
  end;
end;

function UniqueBackupPath(const ToolId, OldVersion: string): string;
var
  Base, Root: string;
  N: Integer;
begin
  Root := BackupDir + SafeFileName(ToolId);
  ForceDirectories(Root);
  Base := Root + PathDelim + FormatDateTime('yyyymmdd_hhnnss', Now) + '_' + SafeFileName(OldVersion);
  Result := Base;
  N := 1;
  while DirectoryExists(Result) do
  begin
    Result := Base + '_' + IntToStr(N);
    Inc(N);
  end;
end;

function BackupCurrent(const ToolId, OldVersion, InstallDir: string;
  out BackupPath: string; out Err: string): Boolean;
var
  O: TJSONObject;
  FS: TFileStream;
  Text: string;
begin
  Result := False;
  Err := '';
  BackupPath := UniqueBackupPath(ToolId, OldVersion);
  if DirectoryExists(InstallDir) then
  begin
    if not CopyDirTree(InstallDir, BackupPath + PathDelim + 'files') then
    begin
      Err := '备份现有安装目录失败';
      DeleteDirTree(BackupPath);
      Exit;
    end;
  end
  else
    ForceDirectories(BackupPath + PathDelim + 'files');
  O := TJSONObject.Create;
  try
    O.Add('schema', ZUCSchema);
    O.Add('tool_id', ToolId);
    O.Add('version', OldVersion);
    O.Add('backed_up_at', NowISO);
    Text := JSONToText(O, 2);
  finally
    O.Free;
  end;
  try
    FS := TFileStream.Create(BackupPath + PathDelim + 'meta.json', fmCreate);
    try
      if Length(Text) > 0 then
        FS.WriteBuffer(Text[1], Length(Text));
    finally
      FS.Free;
    end;
  except
    Err := '写入备份元数据失败';
    DeleteDirTree(BackupPath);
    Exit;
  end;
  Result := True;
end;

function ApplyStagedDir(const ToolId, OldVersion, NewVersion, StagedDir,
  InstallDir: string; out BackupPath: string; out Err: string): Boolean;
var
  NewDir, OldMove: string;
begin
  Result := False;
  Err := '';
  BackupPath := '';
  if not DirectoryExists(StagedDir) then
  begin
    Err := '暂存目录不存在';
    Exit;
  end;
  if not BackupCurrent(ToolId, OldVersion, InstallDir, BackupPath, Err) then
    Exit;
  ForceDirectories(ExtractFileDir(InstallDir));
  NewDir := InstallDir + '.new';
  OldMove := InstallDir + '.old';
  DeleteDirTree(NewDir);
  DeleteDirTree(OldMove);
  if not CopyDirTree(StagedDir, NewDir) then
  begin
    Err := '写入新版本目录失败（检查磁盘空间与写权限）';
    DeleteDirTree(NewDir);
    Exit;
  end;
  if DirectoryExists(InstallDir) then
  begin
    if not RenameFile(InstallDir, OldMove) then
    begin
      Err := '无法移动旧版本目录（可能被正在运行的工具占用）';
      DeleteDirTree(NewDir);
      Exit;
    end;
  end;
  if not RenameFile(NewDir, InstallDir) then
  begin
    if DirectoryExists(OldMove) then
      RenameFile(OldMove, InstallDir);
    DeleteDirTree(NewDir);
    Err := '无法启用新版本目录';
    Exit;
  end;
  DeleteDirTree(OldMove);
  Result := True;
end;

function FindLatestBackup(const ToolId: string): string;
var
  Root: string;
  SR: TSearchRec;
  Best: string;
begin
  Result := '';
  Root := BackupDir + SafeFileName(ToolId);
  if not DirectoryExists(Root) then
    Exit;
  Best := '';
  if FindFirst(IncludeTrailingPathDelimiter(Root) + '*', faDirectory, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then
          Continue;
        if (SR.Attr and faDirectory) <> 0 then
          if DirectoryExists(IncludeTrailingPathDelimiter(Root) + SR.Name + PathDelim + 'files') then
            if SR.Name > Best then
              Best := SR.Name;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
  if Best <> '' then
    Result := IncludeTrailingPathDelimiter(Root) + Best;
end;

function RollbackFromBackup(const ToolId, InstallDir: string;
  out RestoredVersion: string; out Err: string): Boolean;
var
  BackupPath, MetaText, FailedDir: string;
  O: TJSONObject;
  Err2: string;
  FS: TFileStream;
  Text: string;
begin
  Result := False;
  Err := '';
  RestoredVersion := '';
  BackupPath := FindLatestBackup(ToolId);
  if BackupPath = '' then
  begin
    Err := '没有可回滚的备份';
    Exit;
  end;
  if not FileExists(BackupPath + PathDelim + 'meta.json') then
  begin
    Err := '备份元数据缺失';
    Exit;
  end;
  MetaText := '';
  FS := TFileStream.Create(BackupPath + PathDelim + 'meta.json', fmOpenRead or fmShareDenyNone);
  try
    SetLength(MetaText, FS.Size);
    if FS.Size > 0 then
      FS.ReadBuffer(MetaText[1], FS.Size);
  finally
    FS.Free;
  end;
  if not ParseJSONObject(MetaText, O, Err2) then
  begin
    Err := Err2;
    Exit;
  end;
  try
    RestoredVersion := JStr(O, 'version');
  finally
    O.Free;
  end;
  FailedDir := InstallDir + '.failed';
  DeleteDirTree(FailedDir);
  if DirectoryExists(InstallDir) then
    if not RenameFile(InstallDir, FailedDir) then
    begin
      Err := '无法移动当前版本目录（可能被正在运行的工具占用）';
      Exit;
    end;
  if not CopyDirTree(BackupPath + PathDelim + 'files', InstallDir) then
  begin
    DeleteDirTree(InstallDir);
    if DirectoryExists(FailedDir) then
      RenameFile(FailedDir, InstallDir);
    Err := '恢复备份文件失败';
    Exit;
  end;
  DeleteDirTree(FailedDir);
  DeleteDirTree(BackupPath);
  Text := '';
  Result := True;
end;

end.