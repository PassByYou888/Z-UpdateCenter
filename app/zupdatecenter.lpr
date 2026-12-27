{ Z-UpdateCenter GUI entry. Options: --data-dir= --index= --theme=dark|light
  --select=<tool-id> --open-settings --auto-close-ms=N --smoke --smoke-out=FILE }
program zupdatecenter;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Interfaces, Forms, SysUtils,
  Z.UpdateCenter.AppOptions, Z.UpdateCenter.Storage,
  Z.UpdateCenter.MainForm, Z.UpdateCenter.SettingsForm;
{$R *.res}

var
  Code: Integer;
begin
  ParseAppOptions;
  if GOptionDataDir <> '' then
    SetDataDir(GOptionDataDir);
  if GOptionSmoke then
  begin
    RequireDerivedFormResource := True;
    Application.Scaled := True;
    Application.Title := 'Z-UpdateCenter';
    Application.Initialize;
    Application.CreateForm(TUpdateCenterMainForm, UpdateCenterMainForm);
    UpdateCenterMainForm.Show;
    Application.ProcessMessages;
    Code := RunGuiSmoke(GOptionSmokeOut);
    Halt(Code);
  end;
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Title := 'Z-UpdateCenter';
  Application.Initialize;
  Application.CreateForm(TUpdateCenterMainForm, UpdateCenterMainForm);
  Application.Run;
end.