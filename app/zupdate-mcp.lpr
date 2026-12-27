{ Z-UpdateCenter MCP server entry: newline-delimited JSON-RPC 2.0 over stdio.
  Options: --data-dir=<dir> --index=<url> }
program zupdate_mcp;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Z.UpdateCenter.Mcp;

begin
  RunMcpServer;
end.