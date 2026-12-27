unit Z.UpdateCenter.Theme;

{ Z-UpdateCenter - two calm, high-contrast palettes shared by the main window
  and the settings dialog. Dark palette follows Z-Studio 2.10 night tokens. }

{$mode objfpc}{$H+}

interface

uses
  Graphics, Controls, StdCtrls, Grids, ExtCtrls, Forms;

type
  TThemePalette = record
    Bg: TColor;
    Surface: TColor;
    SurfaceAlt: TColor;
    Border: TColor;
    Text: TColor;
    Muted: TColor;
    Accent: TColor;
    AccentInk: TColor;
    AccentSoft: TColor;
    Success: TColor;
    Warning: TColor;
    Danger: TColor;
  end;

function GetThemePalette(Dark: Boolean): TThemePalette;
procedure StyleLabel(L: TLabel; P: TThemePalette; Kind: Integer);
procedure StylePanel(Pnl: TPanel; Color: TColor);
procedure StyleInput(E: TCustomEdit; P: TThemePalette);
procedure StyleMemo(M: TCustomMemo; P: TThemePalette);
procedure StyleGrid(G: TStringGrid; P: TThemePalette);

implementation

function C(const R, G, B: Byte): TColor;
begin
  Result := TColor(R or (G shl 8) or (B shl 16));
end;

function GetThemePalette(Dark: Boolean): TThemePalette;
begin
  if Dark then
  begin
    Result.Bg := C($0D, $12, $1B);
    Result.Surface := C($14, $1C, $2A);
    Result.SurfaceAlt := C($1A, $24, $35);
    Result.Border := C($2A, $3A, $52);
    Result.Text := C($EA, $F0, $F9);
    Result.Muted := C($9B, $AE, $C8);
    Result.Accent := C($5B, $9B, $FF);
    Result.AccentInk := C($08, $11, $1F);
    Result.AccentSoft := C($1B, $30, $52);
    Result.Success := C($5F, $D3, $A0);
    Result.Warning := C($F0, $BE, $6A);
    Result.Danger := C($FF, $7E, $7E);
  end
  else
  begin
    Result.Bg := C($F3, $F6, $FB);
    Result.Surface := C($FF, $FF, $FF);
    Result.SurfaceAlt := C($EA, $F0, $F8);
    Result.Border := C($D3, $DD, $EB);
    Result.Text := C($17, $24, $33);
    Result.Muted := C($5B, $6B, $80);
    Result.Accent := C($2F, $6F, $ED);
    Result.AccentInk := C($FF, $FF, $FF);
    Result.AccentSoft := C($E3, $ED, $FF);
    Result.Success := C($22, $99, $6A);
    Result.Warning := C($A5, $6A, $12);
    Result.Danger := C($D6, $45, $45);
  end;
end;

procedure StyleLabel(L: TLabel; P: TThemePalette; Kind: Integer);
begin
  if L = nil then
    Exit;
  case Kind of
    0: L.Font.Color := P.Text;      // body
    1: L.Font.Color := P.Muted;     // muted / caption
    2: L.Font.Color := P.Accent;    // accent
    3: L.Font.Color := P.Success;
    4: L.Font.Color := P.Warning;
    5: L.Font.Color := P.Danger;
  else
    L.Font.Color := P.Text;
  end;
end;

procedure StylePanel(Pnl: TPanel; Color: TColor);
begin
  if Pnl = nil then
    Exit;
  Pnl.Color := Color;
  Pnl.BevelOuter := bvNone;
end;

procedure StyleInput(E: TCustomEdit; P: TThemePalette);
begin
  if E = nil then
    Exit;
  E.Color := P.SurfaceAlt;
  E.Font.Color := P.Text;
end;

procedure StyleMemo(M: TCustomMemo; P: TThemePalette);
begin
  if M = nil then
    Exit;
  M.Color := P.SurfaceAlt;
  M.Font.Color := P.Text;
end;

procedure StyleGrid(G: TStringGrid; P: TThemePalette);
begin
  if G = nil then
    Exit;
  G.Color := P.Surface;
  G.FixedColor := P.SurfaceAlt;
  G.Font.Color := P.Text;
  G.AlternateColor := P.Bg;
end;

end.