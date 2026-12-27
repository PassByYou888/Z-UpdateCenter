unit Z.UpdateCenter.Net;

{ Z-UpdateCenter - minimal HTTP GET / download helper built on the Windows
  WinHTTP API (no OpenSSL DLLs required, system TLS and proxy aware).
  Non-Windows builds keep the same interface and report a clear error. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes;

type
  TNetProgressProc = procedure(Cur, Total: Int64) of object;

function HttpGet(const URL: string; TimeoutSeconds: Integer; out Body: string; out Err: string): Integer;
function HttpDownloadFile(const URL, DestFile: string; TimeoutSeconds: Integer;
  AProgress: TNetProgressProc; out Bytes: Int64; out Err: string): Integer;

implementation

{$IFDEF MSWINDOWS}

uses
  Windows;

type
  TURL_COMPONENTS = record
    dwStructSize: DWORD;
    lpszScheme: PWideChar;
    dwSchemeLength: DWORD;
    nScheme: Integer;
    lpszHostName: PWideChar;
    dwHostNameLength: DWORD;
    nPort: WORD;
    lpszUserName: PWideChar;
    dwUserNameLength: DWORD;
    lpszPassword: PWideChar;
    dwPasswordLength: DWORD;
    lpszUrlPath: PWideChar;
    dwUrlPathLength: DWORD;
    lpszExtraInfo: PWideChar;
    dwExtraInfoLength: DWORD;
  end;

const
  WINHTTP_ACCESS_TYPE_DEFAULT_PROXY = 0;
  WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY = 4;
  WINHTTP_NO_PROXY_NAME = nil;
  WINHTTP_NO_PROXY_BYPASS = nil;
  WINHTTP_FLAG_SECURE = $00800000;
  WINHTTP_OPTION_REDIRECT_POLICY = 88;
  WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS = 2;
  WINHTTP_QUERY_STATUS_CODE = 19;
  WINHTTP_QUERY_FLAG_NUMBER = $20000000;
  INTERNET_SCHEME_HTTPS = 2;

function WinHttpOpen(pszAgentW: PWideChar; dwAccessType: DWORD;
  pszProxyW: PWideChar; pszProxyBypassW: PWideChar; dwFlags: DWORD): Pointer;
  stdcall; external 'winhttp.dll' name 'WinHttpOpen';
function WinHttpConnect(hSession: Pointer; pswzServerName: PWideChar;
  nServerPort: WORD; dwReserved: DWORD): Pointer;
  stdcall; external 'winhttp.dll' name 'WinHttpConnect';
function WinHttpOpenRequest(hConnect: Pointer; pwszVerb: PWideChar;
  pwszObjectName: PWideChar; pwszVersion: PWideChar; pwszReferrer: PWideChar;
  ppwszAcceptTypes: Pointer; dwFlags: DWORD): Pointer;
  stdcall; external 'winhttp.dll' name 'WinHttpOpenRequest';
function WinHttpSendRequest(hRequest: Pointer; lpszHeaders: PWideChar;
  dwHeadersLength: DWORD; lpOptional: Pointer; dwOptionalLength: DWORD;
  dwTotalLength: DWORD; dwContext: DWORD_PTR): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpSendRequest';
function WinHttpReceiveResponse(hRequest: Pointer; lpReserved: Pointer): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpReceiveResponse';
function WinHttpQueryHeaders(hRequest: Pointer; dwInfoLevel: DWORD;
  pwszName: PWideChar; lpBuffer: Pointer; var lpdwBufferLength: DWORD;
  lpdwIndex: PDWORD): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpQueryHeaders';
function WinHttpReadData(hRequest: Pointer; lpBuffer: Pointer;
  dwNumberOfBytesToRead: DWORD; var lpdwNumberOfBytesRead: DWORD): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpReadData';
function WinHttpSetTimeouts(hInternet: Pointer; nResolveTimeout, nConnectTimeout,
  nSendTimeout, nReceiveTimeout: Integer): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpSetTimeouts';
function WinHttpSetOption(hInternet: Pointer; dwOption: DWORD; lpBuffer: Pointer;
  dwBufferLength: DWORD): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpSetOption';
function WinHttpCloseHandle(hInternet: Pointer): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpCloseHandle';
function WinHttpCrackUrl(pwszUrl: PWideChar; dwUrlLength: DWORD; dwFlags: DWORD;
  var lpUrlComponents: TURL_COMPONENTS): BOOL;
  stdcall; external 'winhttp.dll' name 'WinHttpCrackUrl';

type
  TParsedURL = record
    Host: string;
    Port: WORD;
    PathQuery: string;
    Secure: Boolean;
    Valid: Boolean;
  end;

function WideBufToString(Buf: PWideChar; Len: DWORD): string;
var
  WS: UnicodeString;
begin
  Result := '';
  if (Buf = nil) or (Len = 0) then
    Exit;
  SetString(WS, Buf, Len);
  Result := UTF8Encode(WS);
end;

function ParseURL(const URL: string; out P: TParsedURL): Boolean;
var
  Components: TURL_COMPONENTS;
  BufScheme: array[0..15] of WideChar;
  BufHost: array[0..511] of WideChar;
  BufUser: array[0..255] of WideChar;
  BufPass: array[0..255] of WideChar;
  BufPath: array[0..2047] of WideChar;
  BufExtra: array[0..2047] of WideChar;
  WURL: UnicodeString;
  Path, Extra: string;
begin
  Result := False;
  P := Default(TParsedURL);
  FillChar(Components, SizeOf(Components), 0);
  FillChar(BufScheme, SizeOf(BufScheme), 0);
  FillChar(BufHost, SizeOf(BufHost), 0);
  FillChar(BufUser, SizeOf(BufUser), 0);
  FillChar(BufPass, SizeOf(BufPass), 0);
  FillChar(BufPath, SizeOf(BufPath), 0);
  FillChar(BufExtra, SizeOf(BufExtra), 0);
  Components.dwStructSize := SizeOf(Components);
  Components.lpszScheme := @BufScheme[0];
  Components.dwSchemeLength := Length(BufScheme);
  Components.lpszHostName := @BufHost[0];
  Components.dwHostNameLength := Length(BufHost);
  Components.lpszUserName := @BufUser[0];
  Components.dwUserNameLength := Length(BufUser);
  Components.lpszPassword := @BufPass[0];
  Components.dwPasswordLength := Length(BufPass);
  Components.lpszUrlPath := @BufPath[0];
  Components.dwUrlPathLength := Length(BufPath);
  Components.lpszExtraInfo := @BufExtra[0];
  Components.dwExtraInfoLength := Length(BufExtra);
  WURL := UTF8Decode(URL);
  if not WinHttpCrackUrl(PWideChar(WURL), 0, 0, Components) then
    Exit;
  P.Host := WideBufToString(@BufHost[0], Components.dwHostNameLength);
  Path := WideBufToString(@BufPath[0], Components.dwUrlPathLength);
  Extra := WideBufToString(@BufExtra[0], Components.dwExtraInfoLength);
  if Path = '' then
    Path := '/';
  P.PathQuery := Path + Extra;
  P.Secure := Components.nScheme = INTERNET_SCHEME_HTTPS;
  if Components.nPort <> 0 then
    P.Port := Components.nPort
  else if P.Secure then
    P.Port := 443
  else
    P.Port := 80;
  P.Valid := P.Host <> '';
  Result := P.Valid;
end;

function LastNetError(const Context: string): string;
var
  Code: DWORD;
begin
  Code := GetLastError;
  Result := Context + '：' + SysErrorMessage(Code) + '（WinHTTP 错误 ' + IntToStr(Code) + '）';
end;

function OpenRequest(const URL: string; TimeoutSeconds: Integer;
  out hSession, hRequest: Pointer; out Err: string): Boolean;
var
  P: TParsedURL;
  hConnect: Pointer;
  Flags: DWORD;
  Policy: DWORD;
  TimeoutMs: Integer;
  HostW, PathW: UnicodeString;
begin
  Result := False;
  hSession := nil;
  hRequest := nil;
  Err := '';
  if not ParseURL(URL, P) then
  begin
    Err := '无效的 URL（需要 http 或 https）：' + URL;
    Exit;
  end;
  if TimeoutSeconds < 5 then
    TimeoutSeconds := 5;
  TimeoutMs := TimeoutSeconds * 1000;
  hSession := WinHttpOpen('Z-UpdateCenter/1.0 (Windows)', WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
    nil, nil, 0);
  if hSession = nil then
    hSession := WinHttpOpen('Z-UpdateCenter/1.0 (Windows)', WINHTTP_ACCESS_TYPE_DEFAULT_PROXY,
      nil, nil, 0);
  if hSession = nil then
  begin
    Err := LastNetError('无法初始化 WinHTTP');
    Exit;
  end;
  WinHttpSetTimeouts(hSession, TimeoutMs, TimeoutMs, TimeoutMs, TimeoutMs);
  HostW := UTF8Decode(P.Host);
  hConnect := WinHttpConnect(hSession, PWideChar(HostW), P.Port, 0);
  if hConnect = nil then
  begin
    Err := LastNetError('无法连接主机 ' + P.Host);
    Exit;
  end;
  Flags := 0;
  if P.Secure then
    Flags := WINHTTP_FLAG_SECURE;
  PathW := UTF8Decode(P.PathQuery);
  hRequest := WinHttpOpenRequest(hConnect, PWideChar(UnicodeString('GET')), PWideChar(PathW),
    nil, nil, nil, Flags);
  if hRequest = nil then
  begin
    Err := LastNetError('无法创建 HTTP 请求');
    Exit;
  end;
  Policy := WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS;
  WinHttpSetOption(hRequest, WINHTTP_OPTION_REDIRECT_POLICY, @Policy, SizeOf(Policy));
  if not WinHttpSendRequest(hRequest, PWideChar(UnicodeString('Accept: */*' + #13#10)),
    DWORD(-1), nil, 0, 0, 0) then
  begin
    Err := LastNetError('请求发送失败');
    Exit;
  end;
  if not WinHttpReceiveResponse(hRequest, nil) then
  begin
    Err := LastNetError('读取响应失败');
    Exit;
  end;
  Result := True;
end;

function QueryStatusCode(hRequest: Pointer): Integer;
var
  Code, Len: DWORD;
begin
  Code := 0;
  Len := SizeOf(Code);
  if WinHttpQueryHeaders(hRequest, WINHTTP_QUERY_STATUS_CODE or WINHTTP_QUERY_FLAG_NUMBER,
    nil, @Code, Len, nil) then
    Result := Integer(Code)
  else
    Result := 0;
end;

function ReadAll(hRequest: Pointer; Stream: TStream; Progress: TNetProgressProc;
  out Err: string): Boolean;
var
  Buf: array[0..65535] of Byte;
  Got, Total: Int64;
  N: DWORD;
begin
  Result := False;
  Err := '';
  Total := -1;
  Got := 0;
  while True do
  begin
    N := 0;
    if not WinHttpReadData(hRequest, @Buf[0], SizeOf(Buf), N) then
    begin
      Err := LastNetError('下载中断');
      Exit;
    end;
    if N = 0 then
      Break;
    if Stream <> nil then
      Stream.WriteBuffer(Buf[0], N);
    Inc(Got, N);
    if Assigned(Progress) then
      Progress(Got, Total);
  end;
  Result := True;
end;

function HttpGet(const URL: string; TimeoutSeconds: Integer; out Body: string; out Err: string): Integer;
var
  hSession, hRequest: Pointer;
  MS: TStringStream;
begin
  Body := '';
  Err := '';
  if not OpenRequest(URL, TimeoutSeconds, hSession, hRequest, Err) then
  begin
    if hSession <> nil then
      WinHttpCloseHandle(hSession);
    Exit(0);
  end;
  try
    Result := QueryStatusCode(hRequest);
    MS := TStringStream.Create('');
    try
      if not ReadAll(hRequest, MS, nil, Err) then
        Exit(0);
      Body := MS.DataString;
    finally
      MS.Free;
    end;
  finally
    WinHttpCloseHandle(hRequest);
    WinHttpCloseHandle(hSession);
  end;
end;

function HttpDownloadFile(const URL, DestFile: string; TimeoutSeconds: Integer;
  AProgress: TNetProgressProc; out Bytes: Int64; out Err: string): Integer;
var
  hSession, hRequest: Pointer;
  FS: TFileStream;
  Dir: string;
  Ok: Boolean;
begin
  Bytes := 0;
  Err := '';
  if not OpenRequest(URL, TimeoutSeconds, hSession, hRequest, Err) then
  begin
    if hSession <> nil then
      WinHttpCloseHandle(hSession);
    Exit(0);
  end;
  try
    Result := QueryStatusCode(hRequest);
    if (Result < 200) or (Result >= 300) then
    begin
      Err := '下载失败：HTTP ' + IntToStr(Result);
      Exit;
    end;
    Dir := ExtractFileDir(DestFile);
    if (Dir <> '') and not DirectoryExists(Dir) then
      ForceDirectories(Dir);
    FS := TFileStream.Create(DestFile, fmCreate);
    Ok := False;
    try
      Ok := ReadAll(hRequest, FS, AProgress, Err);
      if Ok then
        Bytes := FS.Size;
    finally
      FS.Free;
    end;
    if not Ok then
    begin
      SysUtils.DeleteFile(DestFile);
      Result := 0;
      Exit;
    end;
  finally
    WinHttpCloseHandle(hRequest);
    WinHttpCloseHandle(hSession);
  end;
end;

{$ELSE}

function HttpGet(const URL: string; TimeoutSeconds: Integer; out Body: string; out Err: string): Integer;
begin
  Body := '';
  Err := '当前平台未实现 HTTP 传输（Z-UpdateCenter 1.0 的网络层使用 Windows WinHTTP）';
  Result := 0;
end;

function HttpDownloadFile(const URL, DestFile: string; TimeoutSeconds: Integer;
  AProgress: TNetProgressProc; out Bytes: Int64; out Err: string): Integer;
begin
  Bytes := 0;
  Err := '当前平台未实现 HTTP 传输（Z-UpdateCenter 1.0 的网络层使用 Windows WinHTTP）';
  Result := 0;
end;

{$ENDIF}

end.