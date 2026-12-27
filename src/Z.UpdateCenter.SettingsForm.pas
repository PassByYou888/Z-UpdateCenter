unit Z.UpdateCenter.SettingsForm;

{ Z-UpdateCenter - settings dialog (real LFM form): check policy, interval,
  auto-apply, pre-release channel, mirror index URLs, timeout and theme. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Dialogs, LCLIntf,
  Z.UpdateCenter.Types, Z.UpdateCenter.Storage, Z.UpdateCenter.Theme;

type
  TUpdateCenterSettingsForm = class(TForm)
    LblTitle: TLabel;
    LblSubtitle: TLabel;
    LblSecBehavior: TLabel;
    LblPolicy: TLabel;
    CbPolicy: TComboBox;
    LblInterval: TLabel;
    EdInterval: TEdit;
    ChkAutoApply: TCheckBox;
    ChkPrerelease: TCheckBox;
    LblSecSource: TLabel;
    MemoSources: TMemo;
    LblSourceHint: TLabel;
    LblSecOther: TLabel;
    LblDataDirCaption: TLabel;
    LblDataDir: TLabel;
    BtnOpenData: TButton;
    LblTimeout: TLabel;
    EdTimeout: TEdit;
    LblTheme: TLabel;
    CbTheme: TComboBox;
    LblStatus: TLabel;
    BtnResetDefaults: TButton;
    BtnCancel: TButton;
    BtnSave: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure BtnResetDefaultsClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure BtnOpenDataClick(Sender: TObject);
  private
    FSettings: TSettings;
    FDataDirDisplay: string;
    FThemeDark: Boolean;
    procedure LoadControls(const S: TSettings);
    procedure ApplyTheme(Dark: Boolean);
    procedure SetStatus(const Msg: string; IsError: Boolean);
  public
    property Settings: TSettings read FSettings write FSettings;
    property DataDirDisplay: string read FDataDirDisplay write FDataDirDisplay;
    property ThemeDark: Boolean read FThemeDark write FThemeDark;
  end;

implementation

{$R *.lfm}

procedure TUpdateCenterSettingsForm.FormCreate(Sender: TObject);
begin
  FSettings := DefaultSettings;
  FDataDirDisplay := '程序目录\data（便携模式）';
  FThemeDark := False;
  CbPolicy.ItemIndex := 1;
  CbTheme.ItemIndex := 0;
end;

procedure TUpdateCenterSettingsForm.FormShow(Sender: TObject);
begin
  LblDataDir.Caption := FDataDirDisplay;
  LoadControls(FSettings);
  ApplyTheme(FThemeDark);
  SetStatus('', False);
end;

procedure TUpdateCenterSettingsForm.LoadControls(const S: TSettings);
begin
  if S.Policy = ZUCStateManual then
    CbPolicy.ItemIndex := 0
  else if S.Policy = ZUCStateInterval then
    CbPolicy.ItemIndex := 2
  else
    CbPolicy.ItemIndex := 1;
  EdInterval.Text := IntToStr(S.IntervalMinutes);
  ChkAutoApply.Checked := S.AutoApply;
  ChkPrerelease.Checked := S.IncludePrerelease;
  MemoSources.Lines.Clear;
  MemoSources.Lines.AddStrings(S.IndexURLs);
  EdTimeout.Text := IntToStr(S.TimeoutSeconds);
  if S.Theme = 'dark' then
    CbTheme.ItemIndex := 1
  else
    CbTheme.ItemIndex := 0;
end;

procedure TUpdateCenterSettingsForm.ApplyTheme(Dark: Boolean);
var
  P: TThemePalette;
begin
  P := GetThemePalette(Dark);
  Color := P.Bg;
  StyleLabel(LblTitle, P, 0);
  StyleLabel(LblSubtitle, P, 1);
  StyleLabel(LblSecBehavior, P, 0);
  StyleLabel(LblSecSource, P, 0);
  StyleLabel(LblSecOther, P, 0);
  StyleLabel(LblPolicy, P, 1);
  StyleLabel(LblInterval, P, 1);
  StyleLabel(LblSourceHint, P, 1);
  StyleLabel(LblDataDirCaption, P, 1);
  StyleLabel(LblDataDir, P, 0);
  StyleLabel(LblTimeout, P, 1);
  StyleLabel(LblTheme, P, 1);
  StyleLabel(LblStatus, P, 1);
  ChkAutoApply.Font.Color := P.Text;
  ChkPrerelease.Font.Color := P.Text;
  CbPolicy.Color := P.SurfaceAlt;
  CbPolicy.Font.Color := P.Text;
  CbTheme.Color := P.SurfaceAlt;
  CbTheme.Font.Color := P.Text;
  StyleInput(EdInterval, P);
  StyleInput(EdTimeout, P);
  StyleMemo(MemoSources, P);
end;

procedure TUpdateCenterSettingsForm.SetStatus(const Msg: string; IsError: Boolean);
var
  P: TThemePalette;
begin
  LblStatus.Caption := Msg;
  P := GetThemePalette(FThemeDark);
  if IsError then
    LblStatus.Font.Color := P.Danger
  else
    LblStatus.Font.Color := P.Muted;
end;

procedure TUpdateCenterSettingsForm.BtnResetDefaultsClick(Sender: TObject);
begin
  FSettings := DefaultSettings;
  LoadControls(FSettings);
  ApplyTheme(FThemeDark);
  SetStatus('已恢复默认值；点击「保存并应用」后生效。', False);
end;

procedure TUpdateCenterSettingsForm.BtnSaveClick(Sender: TObject);
var
  NewSettings: TSettings;
  Interval, Timeout, I: Integer;
  Line, Trimmed: string;
  URLs: TStringArray;
  Count: Integer;
  BadURL: Boolean;
begin
  Interval := StrToIntDef(Trim(EdInterval.Text), -1);
  if (Interval < 5) or (Interval > 10080) then
  begin
    SetStatus('定时间隔必须是 5 到 10080 之间的整数（分钟）。', True);
    EdInterval.SetFocus;
    Exit;
  end;
  Timeout := StrToIntDef(Trim(EdTimeout.Text), -1);
  if (Timeout < 5) or (Timeout > 300) then
  begin
    SetStatus('网络超时必须是 5 到 300 之间的整数（秒）。', True);
    EdTimeout.SetFocus;
    Exit;
  end;
  Count := 0;
  BadURL := False;
  SetLength(URLs, 0);
  for I := 0 to MemoSources.Lines.Count - 1 do
  begin
    Line := Trim(MemoSources.Lines[I]);
    if Line = '' then
      Continue;
    Trimmed := LowerCase(Line);
    if (Copy(Trimmed, 1, 7) <> 'http://') and (Copy(Trimmed, 1, 8) <> 'https://') then
      BadURL := True;
    SetLength(URLs, Count + 1);
    URLs[Count] := Line;
    Inc(Count);
  end;
  if Count = 0 then
  begin
    SetStatus('至少保留一个更新源地址（JSON 索引 URL）。', True);
    MemoSources.SetFocus;
    Exit;
  end;
  if BadURL then
  begin
    SetStatus('更新源地址必须以 http:// 或 https:// 开头。', True);
    MemoSources.SetFocus;
    Exit;
  end;
  NewSettings := FSettings; // keep last_check / last_source
  case CbPolicy.ItemIndex of
    0: NewSettings.Policy := ZUCStateManual;
    2: NewSettings.Policy := ZUCStateInterval;
  else
    NewSettings.Policy := ZUCStateOnStart;
  end;
  NewSettings.IntervalMinutes := Interval;
  NewSettings.AutoApply := ChkAutoApply.Checked;
  NewSettings.IncludePrerelease := ChkPrerelease.Checked;
  NewSettings.TimeoutSeconds := Timeout;
  NewSettings.IndexURLs := URLs;
  if CbTheme.ItemIndex = 1 then
    NewSettings.Theme := 'dark'
  else
    NewSettings.Theme := 'light';
  FSettings := NewSettings;
  FThemeDark := NewSettings.Theme = 'dark';
  ModalResult := mrOk;
end;

procedure TUpdateCenterSettingsForm.BtnOpenDataClick(Sender: TObject);
begin
  try
    OpenDocument(GetDataDir);
  except
    SetStatus('无法打开数据目录。', True);
  end;
end;

end.