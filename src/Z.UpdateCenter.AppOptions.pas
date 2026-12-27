unit Z.UpdateCenter.AppOptions;

{ Command-line options for the GUI executable (portable data directory,
  index override for testing/demo, screenshot automation, smoke mode). }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

var
  GOptionDataDir: string = '';
  GOptionIndexOverride: string = '';
  GOptionTheme: string = '';
  GOptionSelectTool: string = '';
  GOptionSmokeOut: string = '';
  GOptionOpenSettings: Boolean = False;
  GOptionSmoke: Boolean = False;
  GOptionNoAutoCheck: Boolean = False;
  GOptionQuiet: Boolean = False;
  GOptionAutoCloseMs: Integer = 0;

procedure ParseAppOptions;

implementation

uses
  SysUtils;

procedure ParseAppOptions;
var
  I: Integer;
  Arg: string;
begin
  for I := 1 to ParamCount do
  begin
    Arg := ParamStr(I);
    if Copy(Arg, 1, 11) = '--data-dir=' then
      GOptionDataDir := Copy(Arg, 12, MaxInt)
    else if Copy(Arg, 1, 8) = '--index=' then
      GOptionIndexOverride := Copy(Arg, 9, MaxInt)
    else if Copy(Arg, 1, 8) = '--theme=' then
      GOptionTheme := LowerCase(Copy(Arg, 9, MaxInt))
    else if Copy(Arg, 1, 9) = '--select=' then
      GOptionSelectTool := Copy(Arg, 10, MaxInt)
    else if Copy(Arg, 1, 12) = '--smoke-out=' then
      GOptionSmokeOut := Copy(Arg, 13, MaxInt)
    else if Copy(Arg, 1, 16) = '--auto-close-ms=' then
      GOptionAutoCloseMs := StrToIntDef(Copy(Arg, 17, MaxInt), 0)
    else if Arg = '--open-settings' then
      GOptionOpenSettings := True
    else if Arg = '--smoke' then
      GOptionSmoke := True
    else if Arg = '--no-auto-check' then
      GOptionNoAutoCheck := True
    else if Arg = '--quiet' then
      GOptionQuiet := True;
  end;
end;

end.