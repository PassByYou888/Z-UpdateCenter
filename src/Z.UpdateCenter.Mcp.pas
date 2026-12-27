unit Z.UpdateCenter.Mcp;

{ Z-UpdateCenter - standard MCP stdio server (newline-delimited JSON-RPC 2.0).
  Exposes the update center as agent-callable tools; works with Z-AgentHub
  (default backend), LM Studio or any other MCP host. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, fpjson, Z.UpdateCenter.Types, Z.UpdateCenter.JsonUtil,
  Z.UpdateCenter.Storage, Z.UpdateCenter.Engine;

procedure RunMcpServer;

implementation

const
  McpProtocolVersion = '2024-11-05';

type
  TMcpServer = class
  private
    FEngine: TUpdateEngine;
    function HandleLine(const Line: string): string;
    function BuildToolList: TJSONArray;
    function CallTool(const ToolName: string; Args: TJSONObject; out Text: string;
      out IsError: Boolean): Boolean;
    function PayloadStatus: TJSONObject;
    function PayloadTools: TJSONObject;
    function PayloadCheck(const CheckResult: TCheckResult): TJSONObject;
    function PayloadHistory(Limit: Integer): TJSONObject;
  public
    constructor Create;
    destructor Destroy; override;
  end;

function AddTool(const Name, Desc: string; Schema: TJSONObject): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('name', Name);
  Result.Add('description', Desc);
  Result.Add('inputSchema', Schema);
end;

function EmptySchema: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('type', 'object');
  Result.Add('properties', TJSONObject.Create);
end;

function SchemaWithString(const Prop, Desc: string; Required: Boolean): TJSONObject;
var
  Props: TJSONObject;
  P: TJSONObject;
  Req: TJSONArray;
begin
  Result := TJSONObject.Create;
  Result.Add('type', 'object');
  Props := TJSONObject.Create;
  P := TJSONObject.Create;
  P.Add('type', 'string');
  P.Add('description', Desc);
  Props.Add(Prop, P);
  Result.Add('properties', Props);
  if Required then
  begin
    Req := TJSONArray.Create;
    Req.Add(Prop);
    Result.Add('required', Req);
  end;
end;

constructor TMcpServer.Create;
begin
  inherited Create;
  FEngine := TUpdateEngine.Create;
  FEngine.LoadAll;
end;

destructor TMcpServer.Destroy;
begin
  FEngine.Free;
  inherited Destroy;
end;

function ViewToJSON(const V: TToolView): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', V.Id);
  Result.Add('name', V.Name);
  Result.Add('installed', V.Installed);
  Result.Add('current_version', V.CurrentVersion);
  Result.Add('latest_version', V.LatestVersion);
  Result.Add('state', StateToText(V.State));
  Result.Add('has_update', V.HasUpdate);
  Result.Add('suite', V.Suite);
  Result.Add('summary', V.Summary);
  Result.Add('homepage', V.Homepage);
  Result.Add('release_date', V.Release.Date);
  Result.Add('release_notes', V.Release.Notes);
  if V.Artifact.Sha256 <> '' then
  begin
    Result.Add('package_file', V.Artifact.FileName);
    Result.Add('package_size', V.Artifact.Size);
    Result.Add('sha256', V.Artifact.Sha256);
  end;
end;

function TMcpServer.PayloadStatus: TJSONObject;
var
  Check: TCheckResult;
begin
  Check := FEngine.LastCheck;
  Result := TJSONObject.Create;
  Result.Add('product', ZUCProductName);
  Result.Add('version', ZUCVersion);
  Result.Add('installed_count', Check.InstalledCount);
  Result.Add('updates_count', Check.UpdatesCount);
  Result.Add('catalog_count', Check.CatalogCount);
  Result.Add('last_check', FEngine.Settings.LastCheck);
  Result.Add('source', Check.SourceURL);
  Result.Add('index_warning', Check.ErrorMessage);
  Result.Add('policy', FEngine.Settings.Policy);
  Result.Add('policy_text', PolicyToText(FEngine.Settings.Policy));
  Result.Add('interval_minutes', FEngine.Settings.IntervalMinutes);
  Result.Add('auto_apply', FEngine.Settings.AutoApply);
  Result.Add('include_prerelease', FEngine.Settings.IncludePrerelease);
end;

function TMcpServer.PayloadTools: TJSONObject;
var
  A: TJSONArray;
  I: Integer;
begin
  A := TJSONArray.Create;
  for I := 0 to High(FEngine.LastCheck.Tools) do
    A.Add(ViewToJSON(FEngine.LastCheck.Tools[I]));
  Result := TJSONObject.Create;
  Result.Add('count', A.Count);
  Result.Add('tools', A);
end;

function TMcpServer.PayloadCheck(const CheckResult: TCheckResult): TJSONObject;
var
  A, U: TJSONArray;
  I: Integer;
begin
  A := TJSONArray.Create;
  U := TJSONArray.Create;
  for I := 0 to High(CheckResult.Tools) do
  begin
    A.Add(ViewToJSON(CheckResult.Tools[I]));
    if CheckResult.Tools[I].HasUpdate then
      U.Add(ViewToJSON(CheckResult.Tools[I]));
  end;
  Result := TJSONObject.Create;
  Result.Add('ok', CheckResult.Ok);
  Result.Add('checked_at', CheckResult.CheckedAt);
  Result.Add('source', CheckResult.SourceURL);
  Result.Add('error', CheckResult.ErrorMessage);
  Result.Add('installed_count', CheckResult.InstalledCount);
  Result.Add('updates_count', CheckResult.UpdatesCount);
  Result.Add('updatable', U);
  Result.Add('tools', A);
end;

function TMcpServer.PayloadHistory(Limit: Integer): TJSONObject;
var
  Items: THistoryEntryArray;
  A: TJSONArray;
  I: Integer;
  O: TJSONObject;
begin
  Items := FEngine.History(Limit);
  A := TJSONArray.Create;
  for I := 0 to High(Items) do
  begin
    O := TJSONObject.Create;
    O.Add('time', Items[I].Time);
    O.Add('tool_id', Items[I].ToolId);
    O.Add('action', Items[I].Action);
    O.Add('from_version', Items[I].FromVersion);
    O.Add('to_version', Items[I].ToVersion);
    O.Add('status', Items[I].Status);
    O.Add('message', Items[I].Message);
    O.Add('sha256', Items[I].Sha256);
    A.Add(O);
  end;
  Result := TJSONObject.Create;
  Result.Add('count', A.Count);
  Result.Add('items', A);
end;

function TMcpServer.BuildToolList: TJSONArray;
var
  S: TJSONObject;
  Props: TJSONObject;
  P: TJSONObject;
  EnumA: TJSONArray;
begin
  Result := TJSONArray.Create;
  Result.Add(AddTool('updatecenter_status',
    '返回 Z-UpdateCenter 当前状态：已安装数量、可更新数量、上次检查时间、索引源与更新策略。',
    EmptySchema));
  Result.Add(AddTool('updatecenter_list_tools',
    '列出所有工具及其当前版本、最新版本和状态（需要时自动读取本地索引缓存）。',
    EmptySchema));
  Result.Add(AddTool('updatecenter_check',
    '联网读取远程更新索引并比较已安装版本，返回可更新工具清单。',
    EmptySchema));
  Result.Add(AddTool('updatecenter_update_tool',
    '下载、校验 SHA-256 并安装指定工具的可用更新（未安装时首次安装）。',
    SchemaWithString('tool_id', '工具 id，例如 z-snap', True)));
  Result.Add(AddTool('updatecenter_update_all',
    '依次更新所有发现可用更新的已安装工具，返回成功与失败统计。',
    EmptySchema));
  Result.Add(AddTool('updatecenter_rollback_tool',
    '把指定工具回滚到最近一次更新前的备份版本。',
    SchemaWithString('tool_id', '工具 id，例如 z-snap', True)));
  S := TJSONObject.Create;
  S.Add('type', 'object');
  Props := TJSONObject.Create;
  P := TJSONObject.Create;
  P.Add('type', 'integer');
  P.Add('description', '最多返回多少条历史记录（默认 20）');
  Props.Add('limit', P);
  S.Add('properties', Props);
  Result.Add(AddTool('updatecenter_get_history',
    '返回最近的安装、更新与回滚历史记录。', S));
  S := TJSONObject.Create;
  S.Add('type', 'object');
  Props := TJSONObject.Create;
  P := TJSONObject.Create;
  P.Add('type', 'string');
  EnumA := TJSONArray.Create;
  EnumA.Add('manual');
  EnumA.Add('on_start');
  EnumA.Add('interval');
  P.Add('enum', EnumA);
  P.Add('description', '运行方式：manual 仅手动 / on_start 启动时检查 / interval 定时检查');
  Props.Add('policy', P);
  P := TJSONObject.Create;
  P.Add('type', 'integer');
  P.Add('description', '定时间隔（分钟，最小 5）');
  Props.Add('interval_minutes', P);
  P := TJSONObject.Create;
  P.Add('type', 'boolean');
  P.Add('description', '发现更新后是否自动下载并安装');
  Props.Add('auto_apply', P);
  P := TJSONObject.Create;
  P.Add('type', 'boolean');
  P.Add('description', '是否接收预览版（pre-release）更新');
  Props.Add('include_prerelease', P);
  S.Add('properties', Props);
  Result.Add(AddTool('updatecenter_set_policy',
    '修改自动检查与自动安装策略（写入本机 settings.json，立即生效）。', S));
end;

function TMcpServer.CallTool(const ToolName: string; Args: TJSONObject;
  out Text: string; out IsError: Boolean): Boolean;
var
  Msg, Err: string;
  Payload: TJSONObject;
  ToolId: string;
  Policy: string;
  Interval: Integer;
  Updated: Integer;
  S: TSettings;
begin
  Result := False;
  Text := '';
  IsError := False;
  if ToolName = 'updatecenter_status' then
  begin
    Payload := PayloadStatus;
    try
      Text := JSONToText(Payload, 2);
    finally
      Payload.Free;
    end;
    Exit(True);
  end;
  if ToolName = 'updatecenter_list_tools' then
  begin
    if FEngine.CatalogCount = 0 then
    begin
      if FEngine.LoadCachedIndex(Err) then
        FEngine.RefreshViews;
    end;
    Payload := PayloadTools;
    try
      Text := JSONToText(Payload, 2);
    finally
      Payload.Free;
    end;
    Exit(True);
  end;
  if ToolName = 'updatecenter_check' then
  begin
    if not FEngine.CheckForUpdates(Err) then
    begin
      Text := Err;
      IsError := True;
      Exit(False);
    end;
    Payload := PayloadCheck(FEngine.LastCheck);
    try
      Text := JSONToText(Payload, 2);
    finally
      Payload.Free;
    end;
    Exit(True);
  end;
  if ToolName = 'updatecenter_update_tool' then
  begin
    ToolId := Trim(JStr(Args, 'tool_id'));
    if ToolId = '' then
    begin
      Text := '缺少必填参数 tool_id';
      IsError := True;
      Exit(False);
    end;
    Result := FEngine.ApplyUpdate(ToolId, Msg, Err);
    if Result then
      Text := Msg
    else
    begin
      Text := Err;
      IsError := True;
    end;
    Exit;
  end;
  if ToolName = 'updatecenter_update_all' then
  begin
    Result := FEngine.ApplyAll(Updated, Msg, Err);
    if Result then
      Text := Msg + '（' + IntToStr(Updated) + ' 个）'
    else
    begin
      Text := Msg + '：' + Err;
      IsError := True;
    end;
    Exit;
  end;
  if ToolName = 'updatecenter_rollback_tool' then
  begin
    ToolId := Trim(JStr(Args, 'tool_id'));
    if ToolId = '' then
    begin
      Text := '缺少必填参数 tool_id';
      IsError := True;
      Exit(False);
    end;
    Result := FEngine.RollbackTool(ToolId, Msg, Err);
    if Result then
      Text := Msg
    else
    begin
      Text := Err;
      IsError := True;
    end;
    Exit;
  end;
  if ToolName = 'updatecenter_get_history' then
  begin
    Payload := PayloadHistory(Integer(JInt(Args, 'limit', 20)));
    try
      Text := JSONToText(Payload, 2);
    finally
      Payload.Free;
    end;
    Exit(True);
  end;
  if ToolName = 'updatecenter_set_policy' then
  begin
    Policy := Trim(JStr(Args, 'policy'));
    S := FEngine.Settings;
    if Policy <> '' then
    begin
      if (Policy <> ZUCStateManual) and (Policy <> ZUCStateOnStart) and (Policy <> ZUCStateInterval) then
      begin
        Text := 'policy 只能是 manual / on_start / interval';
        IsError := True;
        Exit(False);
      end;
      S.Policy := Policy;
    end;
    Interval := Integer(JInt(Args, 'interval_minutes', 0));
    if Interval > 0 then
      S.IntervalMinutes := Interval;
    if S.IntervalMinutes < 5 then
      S.IntervalMinutes := 5;
    if Args <> nil then
    begin
      if Args.Find('auto_apply') <> nil then
        S.AutoApply := JBool(Args, 'auto_apply', S.AutoApply);
      if Args.Find('include_prerelease') <> nil then
        S.IncludePrerelease := JBool(Args, 'include_prerelease', S.IncludePrerelease);
    end;
    FEngine.Settings := S;
    FEngine.PersistSettings;
    Payload := PayloadStatus;
    try
      Text := JSONToText(Payload, 2);
    finally
      Payload.Free;
    end;
    Exit(True);
  end;
  Text := '未知工具：' + ToolName;
  IsError := True;
  Result := False;
end;

function MakeErrorResponse(Id: TJSONData; Code: Integer; const Msg: string): TJSONObject;
var
  E: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('jsonrpc', '2.0');
  if Id = nil then
    Result.Add('id', TJSONNull.Create)
  else
    Result.Add('id', Id.Clone);
  E := TJSONObject.Create;
  E.Add('code', Code);
  E.Add('message', Msg);
  Result.Add('error', E);
end;

function TMcpServer.HandleLine(const Line: string): string;
var
  Root, Resp, Params, Res, E: TJSONObject;
  Id: TJSONData;
  RpcMethod, Text, ToolName, Err: string;
  Args: TJSONObject;
  Content: TJSONArray;
  ContentItem, ToolObj: TJSONObject;
  IsErr: Boolean;
  SchemaStr: string;
begin
  Result := '';
  if not ParseJSONObject(Line, Root, Err) then
  begin
    Resp := MakeErrorResponse(nil, -32700, 'Parse error: ' + Err);
    try
      Result := Resp.AsJSON;
    finally
      Resp.Free;
    end;
    Exit;
  end;
  try
    RpcMethod := JStr(Root, 'method');
    Id := Root.Find('id');
    if (RpcMethod = '') or (Id = nil) then
      Exit; // notification or unsolicited message: no response
    if RpcMethod = 'initialize' then
    begin
      Resp := TJSONObject.Create;
      Resp.Add('jsonrpc', '2.0');
      Resp.Add('id', Id.Clone);
      Res := TJSONObject.Create;
      Res.Add('protocolVersion', McpProtocolVersion);
      E := TJSONObject.Create;
      E.Add('tools', TJSONObject.Create);
      Res.Add('capabilities', E);
      E := TJSONObject.Create;
      E.Add('name', 'z-updatecenter');
      E.Add('version', ZUCVersion);
      Res.Add('serverInfo', E);
      Resp.Add('result', Res);
      try
        Result := Resp.AsJSON;
      finally
        Resp.Free;
      end;
      Exit;
    end;
    if RpcMethod = 'ping' then
    begin
      Resp := TJSONObject.Create;
      Resp.Add('jsonrpc', '2.0');
      Resp.Add('id', Id.Clone);
      Resp.Add('result', TJSONObject.Create);
      try
        Result := Resp.AsJSON;
      finally
        Resp.Free;
      end;
      Exit;
    end;
    if RpcMethod = 'tools/list' then
    begin
      Resp := TJSONObject.Create;
      Resp.Add('jsonrpc', '2.0');
      Resp.Add('id', Id.Clone);
      Res := TJSONObject.Create;
      Res.Add('tools', BuildToolList);
      Resp.Add('result', Res);
      try
        Result := Resp.AsJSON;
      finally
        Resp.Free;
      end;
      Exit;
    end;
    if RpcMethod = 'tools/call' then
    begin
      Params := JObj(Root, 'params');
      ToolName := JStr(Params, 'name');
      Args := JObj(Params, 'arguments');
      if Args = nil then
        Args := TJSONObject.Create; // never freed separately: not added; free below
      IsErr := False;
      Text := '';
      try
        CallTool(ToolName, Args, Text, IsErr);
      finally
        if (JObj(Root, 'params') <> nil) and (JObj(JObj(Root, 'params'), 'arguments') = nil) then
          Args.Free;
      end;
      Resp := TJSONObject.Create;
      Resp.Add('jsonrpc', '2.0');
      Resp.Add('id', Id.Clone);
      Res := TJSONObject.Create;
      Content := TJSONArray.Create;
      ContentItem := TJSONObject.Create;
      ContentItem.Add('type', 'text');
      ContentItem.Add('text', Text);
      Content.Add(ContentItem);
      Res.Add('content', Content);
      Res.Add('isError', IsErr);
      Resp.Add('result', Res);
      try
        Result := Resp.AsJSON;
      finally
        Resp.Free;
      end;
      Exit;
    end;
    if RpcMethod = 'resources/list' then
    begin
      Resp := TJSONObject.Create;
      Resp.Add('jsonrpc', '2.0');
      Resp.Add('id', Id.Clone);
      Res := TJSONObject.Create;
      Res.Add('resources', TJSONArray.Create);
      Resp.Add('result', Res);
      try
        Result := Resp.AsJSON;
      finally
        Resp.Free;
      end;
      Exit;
    end;
    if RpcMethod = 'prompts/list' then
    begin
      Resp := TJSONObject.Create;
      Resp.Add('jsonrpc', '2.0');
      Resp.Add('id', Id.Clone);
      Res := TJSONObject.Create;
      Res.Add('prompts', TJSONArray.Create);
      Resp.Add('result', Res);
      try
        Result := Resp.AsJSON;
      finally
        Resp.Free;
      end;
      Exit;
    end;
    Resp := MakeErrorResponse(Id, -32601, 'Method not found: ' + RpcMethod);
    try
      Result := Resp.AsJSON;
    finally
      Resp.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure RunMcpServer;
var
  Server: TMcpServer;
  Line, Resp, Arg, DataDirArg, IndexArg: string;
  I: Integer;
begin
  DataDirArg := '';
  IndexArg := '';
  for I := 1 to ParamCount do
  begin
    Arg := ParamStr(I);
    if Copy(Arg, 1, 11) = '--data-dir=' then
      DataDirArg := Copy(Arg, 12, MaxInt)
    else if Copy(Arg, 1, 8) = '--index=' then
      IndexArg := Copy(Arg, 9, MaxInt);
  end;
  if DataDirArg <> '' then
    SetDataDir(DataDirArg);
  Server := TMcpServer.Create;
  try
    if IndexArg <> '' then
      Server.FEngine.IndexOverride := IndexArg;
    SetTextLineEnding(Output, #10);
    while not Eof(Input) do
    begin
      ReadLn(Input, Line);
      while (Line <> '') and (Line[1] <> '{') and (Line[1] <> '[') do
        Delete(Line, 1, 1);
      Line := TrimRight(Line);
      if Line = '' then
        Continue;
      Resp := Server.HandleLine(Line);
      if Resp <> '' then
      begin
        WriteLn(Output, Resp);
        Flush(Output);
      end;
    end;
  finally
    Server.Free;
  end;
end;

end.