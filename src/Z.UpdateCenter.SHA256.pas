unit Z.UpdateCenter.SHA256;

{ Z-UpdateCenter - self-contained SHA-256 (FIPS 180-4) used to verify every
  downloaded package before installation. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

function SHA256String(const S: string): string;
function SHA256Buffer(const Buf; Len: SizeInt): string;
function SHA256Stream(AStream: TStream): string;
function SHA256File(const AFileName: string; out AError: string): string;

implementation

type
  TSHA256Context = record
    H: array[0..7] of LongWord;
    Buf: array[0..63] of Byte;
    BufLen: LongWord;
    TotalBits: QWord;
  end;

const
  K: array[0..63] of LongWord = (
    $428a2f98, $71374491, $b5c0fbcf, $e9b5dba5, $3956c25b, $59f111f1, $923f82a4, $ab1c5ed5,
    $d807aa98, $12835b01, $243185be, $550c7dc3, $72be5d74, $80deb1fe, $9bdc06a7, $c19bf174,
    $e49b69c1, $efbe4786, $0fc19dc6, $240ca1cc, $2de92c6f, $4a7484aa, $5cb0a9dc, $76f988da,
    $983e5152, $a831c66d, $b00327c8, $bf597fc7, $c6e00bf3, $d5a79147, $06ca6351, $14292967,
    $27b70a85, $2e1b2138, $4d2c6dfc, $53380d13, $650a7354, $766a0abb, $81c2c92e, $92722c85,
    $a2bfe8a1, $a81a664b, $c24b8b70, $c76c51a3, $d192e819, $d6990624, $f40e3585, $106aa070,
    $19a4c116, $1e376c08, $2748774c, $34b0bcb5, $391c0cb3, $4ed8aa4a, $5b9cca4f, $682e6ff3,
    $748f82ee, $78a5636f, $84c87814, $8cc70208, $90befffa, $a4506ceb, $bef9a3f7, $c67178f2);

function ROTR(X: LongWord; N: Integer): LongWord; inline;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure SHA256Init(out C: TSHA256Context);
begin
  C.H[0] := $6a09e667; C.H[1] := $bb67ae85;
  C.H[2] := $3c6ef372; C.H[3] := $a54ff53a;
  C.H[4] := $510e527f; C.H[5] := $9b05688c;
  C.H[6] := $1f83d9ab; C.H[7] := $5be0cd19;
  C.BufLen := 0;
  C.TotalBits := 0;
end;

procedure SHA256Transform(var C: TSHA256Context; const Block: array of Byte);
var
  W: array[0..63] of LongWord;
  A, B, CC, D, E, F, G, H, S0, S1, CH, MAJ, T1, T2: LongWord;
  I, J: Integer;
begin
  for I := 0 to 15 do
  begin
    J := I * 4;
    W[I] := (LongWord(Block[J]) shl 24) or (LongWord(Block[J + 1]) shl 16) or
      (LongWord(Block[J + 2]) shl 8) or LongWord(Block[J + 3]);
  end;
  for I := 16 to 63 do
  begin
    S0 := ROTR(W[I - 15], 7) xor ROTR(W[I - 15], 18) xor (W[I - 15] shr 3);
    S1 := ROTR(W[I - 2], 17) xor ROTR(W[I - 2], 19) xor (W[I - 2] shr 10);
    W[I] := W[I - 16] + S0 + W[I - 7] + S1;
  end;
  A := C.H[0]; B := C.H[1]; CC := C.H[2]; D := C.H[3];
  E := C.H[4]; F := C.H[5]; G := C.H[6]; H := C.H[7];
  for I := 0 to 63 do
  begin
    S1 := ROTR(E, 6) xor ROTR(E, 11) xor ROTR(E, 25);
    CH := (E and F) xor ((not E) and G);
    T1 := H + S1 + CH + K[I] + W[I];
    S0 := ROTR(A, 2) xor ROTR(A, 13) xor ROTR(A, 22);
    MAJ := (A and B) xor (A and CC) xor (B and CC);
    T2 := S0 + MAJ;
    H := G; G := F; F := E; E := D + T1;
    D := CC; CC := B; B := A; A := T1 + T2;
  end;
  Inc(C.H[0], A); Inc(C.H[1], B); Inc(C.H[2], CC); Inc(C.H[3], D);
  Inc(C.H[4], E); Inc(C.H[5], F); Inc(C.H[6], G); Inc(C.H[7], H);
end;

procedure SHA256UpdateRaw(var C: TSHA256Context; const Data; Len: SizeInt); forward;

function SHA256Final(var C: TSHA256Context): string;
var
  Pad: array[0..127] of Byte;
  PadLen: Integer;
  LenBytes: array[0..7] of Byte;
  I: Integer;
begin
  FillChar(Pad, SizeOf(Pad), 0);
  Pad[0] := $80;
  if C.BufLen < 56 then
    PadLen := 56 - C.BufLen
  else
    PadLen := 120 - C.BufLen;
  for I := 0 to 7 do
    LenBytes[7 - I] := Byte((C.TotalBits shr (I * 8)) and $FF);
  SHA256UpdateRaw(C, Pad[0], PadLen);
  SHA256UpdateRaw(C, LenBytes[0], 8);
  Result := '';
  for I := 0 to 7 do
    Result := Result + LowerCase(IntToHex(C.H[I], 8));
end;

procedure SHA256UpdateRaw(var C: TSHA256Context; const Data; Len: SizeInt);
var
  P: PByte;
  N: SizeInt;
begin
  P := @Data;
  Inc(C.TotalBits, QWord(Len) * 8);
  while Len > 0 do
  begin
    N := 64 - C.BufLen;
    if N > Len then
      N := Len;
    Move(P^, C.Buf[C.BufLen], N);
    Inc(C.BufLen, N);
    Inc(P, N);
    Dec(Len, N);
    if C.BufLen = 64 then
    begin
      SHA256Transform(C, C.Buf);
      C.BufLen := 0;
    end;
  end;
end;

function SHA256Buffer(const Buf; Len: SizeInt): string;
var
  C: TSHA256Context;
begin
  SHA256Init(C);
  if Len > 0 then
    SHA256UpdateRaw(C, Buf, Len);
  Result := SHA256Final(C);
end;

function SHA256String(const S: string): string;
var
  B: Byte;
begin
  B := 0;
  if S = '' then
    Result := SHA256Buffer(B, 0)
  else
    Result := SHA256Buffer(S[1], Length(S));
end;

function SHA256Stream(AStream: TStream): string;
var
  C: TSHA256Context;
  Buf: array[0..65535] of Byte;
  N: SizeInt;
begin
  SHA256Init(C);
  AStream.Position := 0;
  repeat
    N := AStream.Read(Buf[0], SizeOf(Buf));
    if N > 0 then
      SHA256UpdateRaw(C, Buf[0], N);
  until N <= 0;
  Result := SHA256Final(C);
end;

function SHA256File(const AFileName: string; out AError: string): string;
var
  F: TFileStream;
begin
  Result := '';
  AError := '';
  try
    F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    try
      Result := SHA256Stream(F);
    finally
      F.Free;
    end;
  except
    on E: Exception do
      AError := E.Message;
  end;
end;

end.