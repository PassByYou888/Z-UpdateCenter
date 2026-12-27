unit Z.UpdateCenter.MainForm;

{ Z-UpdateCenter - main window logic. All visuals live in the paired .lfm;
  this unit only binds data, theme, policy timer and user actions. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Grids, ComCtrls,
  Dialogs, LCLIntf, LCLType, fpjson,
  Z.UpdateCenter.Types, Z.UpdateCenter.Storage, Z.UpdateCenter.Engine,
  Z.UpdateCenter.Theme, Z.UpdateCenter.SettingsForm, Z.UpdateCenter.AppOptions,
  Z.UpdateCenter.JsonUtil;

type
  TUpdateCenterMainForm = class(TForm)
    PnlHeader: TPanel;
    PnlHeaderLine: TPanel;
    PnlBrandTile: TPanel;
    LblBrand: TLabel;
    LblSubtitle: TLabel;
    BtnSettings: TButton;
    BtnUpdateAll: TButton;
    BtnCheck: TButton;
    BtnTheme: TButton;
    PnlSummary: TPanel;
    PnlStat1: TPanel;
    LblStatInstalledCaption: TLabel;
    LblStatInstalledValue: TLabel;
    PnlStat2: TPanel;
    LblStatUpdatesCaption: TLabel;
    LblStatUpdatesValue: TLabel;
    PnlStat3: TPanel;
    LblStatPolicyCaption: TLabel;
    LblStatPolicyValue: TLabel;
    PnlStat4: TPanel;
    LblStatLastCaption: TLabel;
    LblStatLastValue: TLabel;
    PnlBottom: TPanel;
    PnlBottomLine: TPanel;
    ProgressBar: TProgressBar;
    LblStatus: TLabel;
    LblVersion: TLabel;
    PnlBody: TPanel;
    PnlList: TPanel;
    LblListTitle: TLabel;
    LblListHint: TLabel;
    GridTools: TStringGrid;
    PnlDetail: TPanel;
    LblDetailName: TLabel;
    LblDetailState: TLabel;
    LblDetailMeta: TLabel;
    LblSummaryCaption: TLabel;
    MemoSummary: TMemo;
    LblNotesCaption: TLabel;
    MemoNotes: TMemo;
    LblMaintenanceCaption: TLabel;
    MemoMaintenance: TMemo;
    BtnUpdateSelected: TButton;
    BtnRollback: TButton;
    BtnOpenDir: TButton;
    TmrInterval: TTimer;
    TmrAuto: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure BtnCheckClick(Sender: TObject);
    procedure BtnUpdateAllClick(Sender: TObject);
    procedure BtnSettingsClick(Sender: TObject);
    procedure BtnThemeClick(Sender: TObject);
    procedure BtnUpdateSelectedClick(Sender: TObject);
    procedure BtnRollbackClick(Sender: TObject);
    procedure BtnOpenDirClick(Sender: TObject);
    procedure GridToolsClick(Sender: TObject);
    procedure GridToolsKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TmrIntervalTimer(Sender: TObject);
    procedure TmrAutoTimer(Sender: TObject);
  private
    FEngine: TUpdateEngine;
    FViews: TToolViewArray;
    FSelectedIndex: Integer;
    FBusy: Boolean;
    FDark: Boolean;
    FShownOnce: Boolean;
    FSettingsDlg: TUpdateCenterSettingsForm;
    FAutoCloseAt: TDateTime;
    FNeedSettingsOpen: Boolean;
    FAutoStepDone: Boolean;
    procedure ApplyTheme;
    procedure RefreshGrid(const KeepToolId: string = '');
    procedure UpdateSummary;
    procedure UpdateDetail;
    procedure ShowEmptyDetail;
    procedure UpdateButtonsForSelection;
    procedure SetStatus(const Msg: string; Kind: Integer);
    procedure HandleEngineLog(const Msg: string);
    procedure HandleProgress(const Stage: string; Cur, Total: Int64);
    procedure DoCheck(AutoTriggered: Boolean);
    procedure DoUpdate(const ToolId: string);
    procedure DoUpdateAll;
    procedure OpenSettingsModal;
    procedure ShowSettingsNonModal;
    procedure SelectToolById(const Id: string);
    procedure StartPolicyTimer;
    procedure RefreshFromEngine;
    function CurrentSelectedId: string;
    function DataDirDisplay: string;
  public
  end;

var
  UpdateCenterMainForm: TUpdateCenterMainForm;

function RunGuiSmoke(const OutFile: string): Integer;

implementation

{$R *.lfm}

function TUpdateCenterMainForm.CurrentSelectedId: string;
begin
  Result := '';
  if (FSelectedIndex >= 0) and (FSelectedIndex < Length(FViews)) then
    Result := FViews[FSelectedIndex].Id;
end;

function TUpdateCenterMainForm.DataDirDisplay: string;
var
  DefaultDir, CurDir: string;
begin
  DefaultDir := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + PathDelim + 'data';
  CurDir := ExcludeTrailingPathDelimiter(GetDataDir);
  if SameText(CurDir, DefaultDir) then
    Result := '程序目录\data（便携模式）'
  else if GOptionDataDir <> '' then
    Result := '自定义数据目录（测试或演示模式）'
  else
    Result := '自定义数据目录（环境变量指定）';
end;

procedure TUpdateCenterMainForm.FormCreate(Sender: TObject);
var
  S: TSettings;
begin
  FSelectedIndex := -1;
  FBusy := False;
  FShownOnce := False;
  FSettingsDlg := nil;
  FNeedSettingsOpen := False;
  FAutoStepDone := False;
  FAutoCloseAt := 0;

  FEngine := TUpdateEngine.Create;
  if GOptionIndexOverride <> '' then
    FEngine.IndexOverride := GOptionIndexOverride;
  FEngine.OnLog := @HandleEngineLog;
  FEngine.OnProgress := @HandleProgress;
  FEngine.LoadAll;
  FDark := FEngine.Settings.Theme = 'dark';
  if (GOptionTheme = 'dark') or (GOptionTheme = 'light') then
  begin
    FDark := GOptionTheme = 'dark';
    S := FEngine.Settings;
    S.Theme := GOptionTheme;
    FEngine.Settings := S;
  end;

  GridTools.ColCount := 4;
  GridTools.RowCount := 2;
  GridTools.FixedRows := 1;
  GridTools.FixedCols := 0;
  GridTools.ColWidths[0] := 240;
  GridTools.ColWidths[1] := 110;
  GridTools.ColWidths[2] := 110;
  GridTools.ColWidths[3] := 196;
  GridTools.Cells[0, 0] := '工具';
  GridTools.Cells[1, 0] := '当前版本';
  GridTools.Cells[2, 0] := '最新版本';
  GridTools.Cells[3, 0] := '状态';
  ProgressBar.Style := pbstNormal;
  ProgressBar.Position := 0;

  ApplyTheme;
  RefreshFromEngine;
  SetStatus('就绪；点击「检查更新」读取远程版本索引。', 0);
  StartPolicyTimer;
end;

procedure TUpdateCenterMainForm.FormShow(Sender: TObject);
begin
  if FShownOnce then
    Exit;
  FShownOnce := True;
  if GOptionSelectTool <> '' then
    SelectToolById(GOptionSelectTool);
  if GOptionAutoCloseMs > 0 then
    FAutoCloseAt := Now + (GOptionAutoCloseMs / 86400000.0);
  if GOptionOpenSettings then
    FNeedSettingsOpen := True;
  if GOptionOpenSettings or (GOptionAutoCloseMs > 0) or (GOptionSelectTool <> '') then
  begin
    TmrAuto.Interval := 300;
    TmrAuto.Enabled := True;
  end;
  // Startup policy check (unless disabled or in smoke mode).
  if (not GOptionSmoke) and (not GOptionNoAutoCheck) and
     ((FEngine.Settings.Policy = ZUCStateOnStart) or (FEngine.Settings.Policy = ZUCStateInterval)) then
  begin
    TmrAuto.Interval := 250;
    TmrAuto.Enabled := True;
  end;
end;

procedure TUpdateCenterMainForm.TmrAutoTimer(Sender: TObject);
begin
  // Only run the automated startup work once per timer firing step.
  if not FAutoStepDone then
  begin
    FAutoStepDone := True;
    if (not GOptionNoAutoCheck) and (not GOptionSmoke) and
       ((FEngine.Settings.Policy = ZUCStateOnStart) or (FEngine.Settings.Policy = ZUCStateInterval)) then
    begin
      DoCheck(True);
      if GOptionSelectTool <> '' then
        SelectToolById(GOptionSelectTool);
    end;
    if FNeedSettingsOpen then
    begin
      FNeedSettingsOpen := False;
      ShowSettingsNonModal;
    end;
    if FAutoCloseAt = 0 then
      TmrAuto.Enabled := False;
  end;

  if (FAutoCloseAt > 0) and (Now >= FAutoCloseAt) then
  begin
    FAutoCloseAt := 0;
    TmrAuto.Enabled := False;
    if FSettingsDlg <> nil then
    begin
      FSettingsDlg.Close;
      FreeAndNil(FSettingsDlg);
    end;
    Close;
  end;
end;

procedure TUpdateCenterMainForm.TmrIntervalTimer(Sender: TObject);
begin
  if FBusy then
    Exit;
  DoCheck(True);
end;

procedure TUpdateCenterMainForm.StartPolicyTimer;
begin
  TmrInterval.Enabled := False;
  if FEngine.Settings.Policy = ZUCStateInterval then
  begin
    TmrInterval.Interval := FEngine.Settings.IntervalMinutes * 60000;
    if TmrInterval.Interval < 60000 then
      TmrInterval.Interval := 60000;
    TmrInterval.Enabled := True;
  end;
end;

procedure TUpdateCenterMainForm.ApplyTheme;
var
  P: TThemePalette;
begin
  P := GetThemePalette(FDark);
  Color := P.Bg;
  PnlHeader.Color := P.Surface;
  PnlHeaderLine.Color := P.Border;
  PnlBottomLine.Color := P.Border;
  PnlBottom.Color := P.Surface;
  PnlSummary.Color := P.Bg;
  PnlBody.Color := P.Bg;
  PnlList.Color := P.Surface;
  PnlDetail.Color := P.Surface;
  PnlStat1.Color := P.SurfaceAlt;
  PnlStat2.Color := P.SurfaceAlt;
  PnlStat3.Color := P.SurfaceAlt;
  PnlStat4.Color := P.SurfaceAlt;
  PnlBrandTile.Color := P.Accent;
  PnlBrandTile.Font.Color := P.AccentInk;
  LblBrand.Font.Color := P.Text;
  StyleLabel(LblSubtitle, P, 1);
  StyleLabel(LblListTitle, P, 0);
  StyleLabel(LblListHint, P, 1);
  StyleLabel(LblDetailName, P, 0);
  StyleLabel(LblDetailMeta, P, 1);
  StyleLabel(LblSummaryCaption, P, 0);
  StyleLabel(LblNotesCaption, P, 0);
  StyleLabel(LblMaintenanceCaption, P, 0);
  StyleLabel(LblStatInstalledCaption, P, 1);
  StyleLabel(LblStatUpdatesCaption, P, 1);
  StyleLabel(LblStatPolicyCaption, P, 1);
  StyleLabel(LblStatLastCaption, P, 1);
  StyleLabel(LblStatInstalledValue, P, 0);
  StyleLabel(LblStatPolicyValue, P, 0);
  StyleLabel(LblStatLastValue, P, 0);
  StyleLabel(LblStatus, P, 0);
  StyleLabel(LblVersion, P, 1);
  StyleMemo(MemoSummary, P);
  StyleMemo(MemoNotes, P);
  StyleMemo(MemoMaintenance, P);
  StyleGrid(GridTools, P);
  LblStatUpdatesValue.Font.Color := P.Warning;
  if FDark then
    BtnTheme.Caption := '浅色'
  else
    BtnTheme.Caption := '深色';
  UpdateSummary;
  UpdateDetail;
end;

procedure TUpdateCenterMainForm.SetStatus(const Msg: string; Kind: Integer);
var
  P: TThemePalette;
begin
  LblStatus.Caption := Msg;
  P := GetThemePalette(FDark);
  case Kind of
    1, 3: LblStatus.Font.Color := P.Success;
    2, 4: LblStatus.Font.Color := P.Warning;
    5: LblStatus.Font.Color := P.Danger;
  else
    LblStatus.Font.Color := P.Text;
  end;
end;

procedure TUpdateCenterMainForm.HandleEngineLog(const Msg: string);
begin
  SetStatus(Msg, 0);
end;

procedure TUpdateCenterMainForm.HandleProgress(const Stage: string; Cur, Total: Int64);
var
  Pct: Integer;
begin
  if (Total > 0) then
  begin
    if Cur > Total then
      Cur := Total;
    Pct := Round(Cur * 100 / Total);
  end
  else
    Pct := 0;
  ProgressBar.Position := Pct;
  if Stage <> '' then
  begin
    if Total > 0 then
      SetStatus(Stage + '  ' + IntToStr(Pct) + '%', 0)
    else
      SetStatus(Stage + '…', 0);
  end;
  Application.ProcessMessages;
end;

procedure TUpdateCenterMainForm.UpdateSummary;
var
  Installed, Updates: Integer;
  PolicyStr, LastStr: string;
begin
  Installed := FEngine.LastCheck.InstalledCount;
  Updates := FEngine.LastCheck.UpdatesCount;
  LblStatInstalledValue.Caption := IntToStr(Installed);
  LblStatUpdatesValue.Caption := IntToStr(Updates);
  PolicyStr := PolicyToText(FEngine.Settings.Policy);
  if FEngine.Settings.AutoApply then
    PolicyStr := PolicyStr + ' · 自动安装';
  LblStatPolicyValue.Caption := PolicyStr;
  LastStr := FEngine.Settings.LastCheck;
  if LastStr = '' then
    LblStatLastValue.Caption := '尚未检查'
  else
    LblStatLastValue.Caption := Copy(LastStr, 6, 5) + ' ' + Copy(LastStr, 12, 5);
end;

procedure TUpdateCenterMainForm.UpdateButtonsForSelection;
var
  V: TToolView;
  HasSel: Boolean;
begin
  HasSel := (FSelectedIndex >= 0) and (FSelectedIndex < Length(FViews));
  BtnCheck.Enabled := not FBusy;
  BtnUpdateAll.Enabled := (not FBusy) and (FEngine.LastCheck.UpdatesCount > 0);
  BtnSettings.Enabled := not FBusy;
  BtnTheme.Enabled := not FBusy;
  if not HasSel then
  begin
    BtnUpdateSelected.Enabled := False;
    BtnUpdateSelected.Caption := '更新选中';
    BtnRollback.Enabled := False;
    BtnOpenDir.Enabled := False;
    Exit;
  end;
  V := FViews[FSelectedIndex];
  BtnUpdateSelected.Enabled := (not FBusy) and (V.State in [tsUpdateAvailable, tsNotInstalled]);
  if V.State = tsNotInstalled then
    BtnUpdateSelected.Caption := '安装选中'
  else
    BtnUpdateSelected.Caption := '更新选中';
  BtnRollback.Enabled := (not FBusy) and V.Installed and FEngine.HasBackup(V.Id);
  BtnOpenDir.Enabled := (not FBusy) and V.Installed;
end;

procedure TUpdateCenterMainForm.ShowEmptyDetail;
var
  P: TThemePalette;
begin
  P := GetThemePalette(FDark);
  LblDetailName.Caption := '尚未加载工具';
  LblDetailState.Caption := '点击「检查更新」读取远程索引';
  LblDetailState.Font.Color := P.Muted;
  LblDetailMeta.Caption := '索引地址与检查策略可在「设置」中调整';
  MemoSummary.Text := 'Z-UpdateCenter 统一管理 Z 系工具体系的版本：联网检查远程更新索引，下载 ZIP 包并校验 SHA-256，原子替换安装目录，失败时自动回滚。';
  MemoNotes.Text := '步骤 1 · 点击「检查更新」获取各工具最新版本' + LineEnding +
    '步骤 2 · 在左侧选择工具，查看发布说明与维护记录' + LineEnding +
    '步骤 3 · 点击「更新选中」或「全部更新」' + LineEnding +
    '步骤 4 · 需要时点击「回滚」恢复上一版本';
  MemoMaintenance.Text := '更新前自动把旧版本备份到 data\backup，操作历史写入 data\history.jsonl。';
end;

procedure TUpdateCenterMainForm.UpdateDetail;
var
  V: TToolView;
  P: TThemePalette;
  MetaParts: string;
  Kind: Integer;
  procedure AddPart(const S: string);
  begin
    if S = '' then
      Exit;
    if MetaParts <> '' then
      MetaParts := MetaParts + ' · ';
    MetaParts := MetaParts + S;
  end;
begin
  P := GetThemePalette(FDark);
  if (FSelectedIndex < 0) or (FSelectedIndex >= Length(FViews)) then
  begin
    ShowEmptyDetail;
    Exit;
  end;
  V := FViews[FSelectedIndex];
  LblDetailName.Caption := V.Name;
  Case V.State of
    tsUpdateAvailable:
      begin
        LblDetailState.Caption := '● 发现更新：' + V.CurrentVersion + ' → ' + V.LatestVersion;
        Kind := 4;
      end;
    tsUpToDate:
      begin
        LblDetailState.Caption := '● 已是最新版本（' + V.CurrentVersion + '）';
        Kind := 3;
      end;
    tsNotInstalled:
      begin
        if V.LatestVersion <> '' then
          LblDetailState.Caption := '● 未安装（远程提供 ' + V.LatestVersion + '）'
        else
          LblDetailState.Caption := '● 未安装';
        Kind := 1;
      end;
    tsInstalledLocalOnly:
      begin
        LblDetailState.Caption := '● 仅本地登记（远程索引暂无条目）';
        Kind := 5;
      end;
  else
    begin
      LblDetailState.Caption := '● 状态未知';
      Kind := 5;
    end;
  end;
  StyleLabel(LblDetailState, P, Kind);

  MetaParts := '';
  if V.Installed then
    AddPart('已装 ' + V.CurrentVersion)
  else
    AddPart('未安装');
  if V.LatestVersion <> '' then
    AddPart('最新 ' + V.LatestVersion);
  if V.Release.Date <> '' then
    AddPart(V.Release.Date);
  if V.Artifact.Size > 0 then
    AddPart(HumanSize(V.Artifact.Size));
  if V.Artifact.FileName <> '' then
    AddPart('ZIP 包');
  if V.Artifact.Sha256 <> '' then
    AddPart('SHA-256 校验');
  LblDetailMeta.Caption := MetaParts;

  if V.Summary <> '' then
    MemoSummary.Text := V.Summary
  else
    MemoSummary.Text := '暂无简介（远程索引未提供说明）。';
  if V.Release.Version <> '' then
  begin
    if V.Release.Notes <> '' then
      MemoNotes.Text := V.Release.Notes
    else
      MemoNotes.Text := '该版本未附发布说明。';
    if V.Release.Maintenance <> '' then
      MemoMaintenance.Text := V.Release.Maintenance
    else
      MemoMaintenance.Text := '暂无维护记录。';
  end
  else
  begin
    MemoNotes.Text := '尚无远程发布说明；请先点击「检查更新」读取远程索引。';
    MemoMaintenance.Text := '暂无维护记录。';
  end;
  UpdateButtonsForSelection;
end;

procedure TUpdateCenterMainForm.RefreshGrid(const KeepToolId: string);
var
  I, Sel: Integer;
  KeepId: string;
begin
  KeepId := KeepToolId;
  if KeepId = '' then
    KeepId := CurrentSelectedId;
  FViews := FEngine.LastCheck.Tools;
  GridTools.RowCount := Length(FViews) + 1;
  if GridTools.RowCount < 2 then
    GridTools.RowCount := 2;
  if Length(FViews) = 0 then
  begin
    GridTools.Cells[0, 1] := '尚未登记工具';
    GridTools.Cells[1, 1] := '—';
    GridTools.Cells[2, 1] := '—';
    GridTools.Cells[3, 1] := '等待检查更新';
    FSelectedIndex := -1;
  end
  else
  begin
    for I := 0 to High(FViews) do
    begin
      GridTools.Cells[0, I + 1] := FViews[I].Name;
      if FViews[I].CurrentVersion <> '' then
        GridTools.Cells[1, I + 1] := FViews[I].CurrentVersion
      else
        GridTools.Cells[1, I + 1] := '—';
      if FViews[I].LatestVersion <> '' then
        GridTools.Cells[2, I + 1] := FViews[I].LatestVersion
      else
        GridTools.Cells[2, I + 1] := '—';
      GridTools.Cells[3, I + 1] := StateToText(FViews[I].State);
    end;
    Sel := 0;
    if KeepId <> '' then
      for I := 0 to High(FViews) do
        if SameText(FViews[I].Id, KeepId) then
        begin
          Sel := I;
          Break;
        end;
    FSelectedIndex := Sel;
    GridTools.Row := Sel + 1;
  end;
  UpdateSummary;
  UpdateDetail;
  UpdateButtonsForSelection;
end;

procedure TUpdateCenterMainForm.RefreshFromEngine;
begin
  FSelectedIndex := -1;
  RefreshGrid('');
end;

procedure TUpdateCenterMainForm.SelectToolById(const Id: string);
var
  I: Integer;
begin
  for I := 0 to High(FViews) do
    if SameText(FViews[I].Id, Id) then
    begin
      FSelectedIndex := I;
      GridTools.Row := I + 1;
      UpdateDetail;
      UpdateButtonsForSelection;
      Exit;
    end;
end;

procedure TUpdateCenterMainForm.DoCheck(AutoTriggered: Boolean);
var
  Err, SelId: string;
  Ok: Boolean;
  NeedAutoApply: Boolean;
begin
  if FBusy then
    Exit;
  FBusy := True;
  UpdateButtonsForSelection;
  SelId := CurrentSelectedId;
  SetStatus('正在检查更新…', 0);
  ProgressBar.Position := 0;
  ProgressBar.Style := pbstMarquee;
  Application.ProcessMessages;
  Ok := False;
  try
    Ok := FEngine.CheckForUpdates(Err);
  finally
    ProgressBar.Style := pbstNormal;
    ProgressBar.Position := 0;
  end;
  if Ok then
  begin
    if GOptionSelectTool <> '' then
      SelId := GOptionSelectTool;
    RefreshGrid(SelId);
    if FEngine.LastCheck.UpdatesCount > 0 then
      SetStatus(Format('检查完成：已安装 %d 个，可更新 %d 个 · 来源 %s',
        [FEngine.LastCheck.InstalledCount, FEngine.LastCheck.UpdatesCount,
         FEngine.LastCheck.SourceURL]), 4)
    else
      SetStatus(Format('检查完成：已安装 %d 个，全部为最新版本 · 来源 %s',
        [FEngine.LastCheck.InstalledCount, FEngine.LastCheck.SourceURL]), 3);
  end
  else
  begin
    UpdateSummary;
    SetStatus('检查失败：' + Err, 5);
  end;
  FBusy := False;
  UpdateButtonsForSelection;
  NeedAutoApply := Ok and FEngine.Settings.AutoApply and (FEngine.LastCheck.UpdatesCount > 0);
  if NeedAutoApply then
    DoUpdateAll;
end;

procedure TUpdateCenterMainForm.DoUpdate(const ToolId: string);
var
  Msg, Err: string;
  Ok: Boolean;
begin
  if FBusy then
    Exit;
  FBusy := True;
  UpdateButtonsForSelection;
  ProgressBar.Position := 0;
  ProgressBar.Style := pbstNormal;
  SetStatus('正在处理 ' + ToolId + '…', 0);
  Application.ProcessMessages;
  Msg := '';
  Err := '';
  try
    Ok := FEngine.ApplyUpdate(ToolId, Msg, Err);
    RefreshGrid(ToolId);
    if Ok then
      SetStatus(Msg, 3)
    else
      SetStatus('更新失败：' + Err, 5);
  finally
    FBusy := False;
    ProgressBar.Position := 0;
    UpdateButtonsForSelection;
  end;
end;

procedure TUpdateCenterMainForm.DoUpdateAll;
var
  Msg, Err, SelId: string;
  UpdatedCount: Integer;
  Ok: Boolean;
begin
  if FBusy then
    Exit;
  FBusy := True;
  UpdateButtonsForSelection;
  ProgressBar.Position := 0;
  ProgressBar.Style := pbstNormal;
  SelId := CurrentSelectedId;
  SetStatus('正在更新全部工具…', 0);
  Application.ProcessMessages;
  Msg := '';
  Err := '';
  try
    Ok := FEngine.ApplyAll(UpdatedCount, Msg, Err);
    RefreshGrid(SelId);
    if Ok then
      SetStatus(Msg, 3)
    else
      SetStatus('批量更新完成但存在失败：' + Msg + ' — ' + Err, 5);
  finally
    FBusy := False;
    ProgressBar.Position := 0;
    UpdateButtonsForSelection;
  end;
end;

procedure TUpdateCenterMainForm.BtnCheckClick(Sender: TObject);
begin
  DoCheck(False);
end;

procedure TUpdateCenterMainForm.BtnUpdateAllClick(Sender: TObject);
begin
  if FBusy then
    Exit;
  if FEngine.LastCheck.UpdatesCount = 0 then
  begin
    SetStatus('当前没有可更新的工具。', 0);
    Exit;
  end;
  DoUpdateAll;
end;

procedure TUpdateCenterMainForm.BtnUpdateSelectedClick(Sender: TObject);
begin
  if (FSelectedIndex < 0) or (FSelectedIndex >= Length(FViews)) then
    Exit;
  DoUpdate(FViews[FSelectedIndex].Id);
end;

procedure TUpdateCenterMainForm.BtnRollbackClick(Sender: TObject);
var
  V: TToolView;
  Msg, Err: string;
begin
  if (FSelectedIndex < 0) or (FSelectedIndex >= Length(FViews)) then
    Exit;
  V := FViews[FSelectedIndex];
  if not FEngine.HasBackup(V.Id) then
  begin
    SetStatus('没有可回滚的备份。', 4);
    Exit;
  end;
  if (not GOptionQuiet) and
     (MessageDlg('确认将「' + V.Name + '」回滚到最近一次更新前的备份版本吗？',
       mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
    Exit;
  FBusy := True;
  UpdateButtonsForSelection;
  SetStatus('正在回滚 ' + V.Name + '…', 0);
  Application.ProcessMessages;
  Msg := '';
  Err := '';
  try
    if FEngine.RollbackTool(V.Id, Msg, Err) then
    begin
      RefreshGrid(V.Id);
      SetStatus(Msg, 3);
    end
    else
    begin
      RefreshGrid(V.Id);
      SetStatus('回滚失败：' + Err, 5);
    end;
  finally
    FBusy := False;
    UpdateButtonsForSelection;
  end;
end;

procedure TUpdateCenterMainForm.BtnOpenDirClick(Sender: TObject);
var
  V: TToolView;
begin
  if (FSelectedIndex < 0) or (FSelectedIndex >= Length(FViews)) then
    Exit;
  V := FViews[FSelectedIndex];
  if V.Installed and DirectoryExists(V.InstallDir) then
    OpenDocument(V.InstallDir)
  else
    SetStatus('安装目录不存在。', 4);
end;

procedure TUpdateCenterMainForm.BtnSettingsClick(Sender: TObject);
begin
  if FBusy then
    Exit;
  OpenSettingsModal;
end;

procedure TUpdateCenterMainForm.OpenSettingsModal;
var
  Dlg: TUpdateCenterSettingsForm;
  SelId: string;
begin
  SelId := CurrentSelectedId;
  Dlg := TUpdateCenterSettingsForm.Create(Self);
  try
    Dlg.Settings := FEngine.Settings;
    Dlg.ThemeDark := FDark;
    Dlg.DataDirDisplay := DataDirDisplay;
    if Dlg.ShowModal = mrOk then
    begin
      FEngine.Settings := Dlg.Settings;
      FEngine.PersistSettings;
      FDark := FEngine.Settings.Theme = 'dark';
      ApplyTheme;
      RefreshGrid(SelId);
      StartPolicyTimer;
      SetStatus('设置已保存并生效。', 3);
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TUpdateCenterMainForm.ShowSettingsNonModal;
begin
  if FSettingsDlg <> nil then
    Exit;
  FSettingsDlg := TUpdateCenterSettingsForm.Create(Self);
  FSettingsDlg.Settings := FEngine.Settings;
  FSettingsDlg.ThemeDark := FDark;
  FSettingsDlg.DataDirDisplay := DataDirDisplay;
  FSettingsDlg.Show;
end;

procedure TUpdateCenterMainForm.BtnThemeClick(Sender: TObject);
var
  S: TSettings;
begin
  FDark := not FDark;
  S := FEngine.Settings;
  if FDark then
    S.Theme := 'dark'
  else
    S.Theme := 'light';
  FEngine.Settings := S;
  FEngine.PersistSettings;
  ApplyTheme;
end;

procedure TUpdateCenterMainForm.GridToolsClick(Sender: TObject);
begin
  if FBusy then
    Exit;
  if (GridTools.Row >= 1) and (GridTools.Row - 1 < Length(FViews)) then
    FSelectedIndex := GridTools.Row - 1
  else
    FSelectedIndex := -1;
  UpdateDetail;
  UpdateButtonsForSelection;
end;

procedure TUpdateCenterMainForm.GridToolsKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END] then
    GridToolsClick(nil);
end;

function BuildSmokeOutput(const Checks: TJSONArray; Ok: Boolean; Form: TUpdateCenterMainForm): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('ok', Ok);
  Result.Add('checks', Checks);
  Result.Add('views', Length(Form.FViews));
  Result.Add('updates', Form.FEngine.LastCheck.UpdatesCount);
  Result.Add('installed', Form.FEngine.LastCheck.InstalledCount);
  Result.Add('theme', Form.FEngine.Settings.Theme);
  Result.Add('selected', Form.CurrentSelectedId);
  Result.Add('detail_title', Form.LblDetailName.Caption);
end;

function RunGuiSmoke(const OutFile: string): Integer;
var
  Form: TUpdateCenterMainForm;
  Checks: TJSONArray;
  Ok: Boolean;
  Dlg: TUpdateCenterSettingsForm;
  OldDark: Boolean;
  Idx: Integer;
  Text, OutPath: string;
  FS: TFileStream;

  procedure AddCheck(const Name: string; Cond: Boolean);
  var
    C: TJSONObject;
  begin
    if not Cond then
      Ok := False;
    C := TJSONObject.Create;
    C.Add('name', Name);
    C.Add('pass', Cond);
    Checks.Add(C);
  end;

begin
  Form := UpdateCenterMainForm;
  Checks := TJSONArray.Create;
  Ok := True;
  AddCheck('main form created', Form <> nil);
  if Form = nil then
    Exit(1);
  AddCheck('grid has 4 columns and header', (Form.GridTools.ColCount = 4) and
    (Form.GridTools.Cells[0, 0] = '工具') and (Form.GridTools.Cells[3, 0] = '状态'));
  AddCheck('summary labels initialized', Form.LblStatInstalledValue.Caption <> '');

  if Length(Form.FViews) > 0 then
  begin
    Form.FSelectedIndex := 0;
    Form.GridTools.Row := 1;
    Form.UpdateDetail;
    AddCheck('detail shows first tool name', Form.LblDetailName.Caption = Form.FViews[0].Name);
    AddCheck('detail notes populated', Trim(Form.MemoNotes.Text) <> '');
    AddCheck('detail state colored text', Pos('●', Form.LblDetailState.Caption) = 1);
  end
  else
  begin
    AddCheck('empty-state detail visible', Form.LblDetailName.Caption = '尚未加载工具');
  end;

  OldDark := Form.FDark;
  Form.BtnThemeClick(nil);
  AddCheck('theme toggle flips palette', Form.FDark <> OldDark);
  AddCheck('theme applies header surface', Form.PnlHeader.Color = GetThemePalette(Form.FDark).Surface);
  Form.BtnThemeClick(nil);
  AddCheck('theme toggle restores', Form.FDark = OldDark);

  Dlg := TUpdateCenterSettingsForm.Create(Application);
  try
    Dlg.Settings := Form.FEngine.Settings;
    Dlg.ThemeDark := Form.FDark;
    Dlg.DataDirDisplay := Form.DataDirDisplay;
    Dlg.Show;
    Application.ProcessMessages;
    AddCheck('settings policy combo matches', Dlg.CbPolicy.ItemIndex in [0..2]);
    AddCheck('settings interval field loaded',
      Dlg.EdInterval.Text = IntToStr(Form.FEngine.Settings.IntervalMinutes));
    AddCheck('settings sources populated', Dlg.MemoSources.Lines.Count >= 1);
    AddCheck('settings theme combo matches', Dlg.CbTheme.ItemIndex = Ord(Form.FDark));
    Idx := Dlg.CbTheme.ItemIndex;
    if Idx < 0 then
      AddCheck('settings controls bound', False)
    else
      AddCheck('settings controls bound', True);
    Dlg.Close;
  finally
    Dlg.Free;
  end;

  OutPath := OutFile;
  if OutPath = '' then
    OutPath := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + PathDelim + 'smoke_gui_result.json';
  try
    Text := JSONToText(BuildSmokeOutput(Checks, Ok, Form), 2);
    FS := TFileStream.Create(OutPath, fmCreate);
    try
      if Length(Text) > 0 then
        FS.WriteBuffer(Text[1], Length(Text));
    finally
      FS.Free;
    end;
  except
    Ok := False;
  end;
  Checks.Free;
  if Ok then
    Result := 0
  else
    Result := 1;
end;

end.