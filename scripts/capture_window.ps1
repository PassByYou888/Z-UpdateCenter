# Launch an executable and capture the client area of one of its windows to PNG.
# Pure client-area capture: no title bar, no desktop background, no mouse cursor.
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Arguments = '',
  [Parameter(Mandatory)][string]$OutFile,
  [string]$WindowTitleLike = '',
  [string]$WindowClassLike = '',
  [int]$WaitMs = 1500,
  [switch]$KeepProcess
)
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing
$src = @'
using System;
using System.Text;
using System.Runtime.InteropServices;

public static class ZucWin32 {
  public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }

  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder sb, int max);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr hWnd, ref POINT p);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();

  public static IntPtr FindWindowForProcess(int pid, string titleLike, string classLike) {
    IntPtr found = IntPtr.Zero;
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      uint wpid; GetWindowThreadProcessId(h, out wpid);
      if ((int)wpid != pid || !IsWindowVisible(h)) return true;
      var title = new StringBuilder(512); GetWindowText(h, title, 512);
      var cls = new StringBuilder(256); GetClassName(h, cls, 256);
      bool titleOk = string.IsNullOrEmpty(titleLike) || title.ToString().IndexOf(titleLike, StringComparison.OrdinalIgnoreCase) >= 0;
      bool classOk = string.IsNullOrEmpty(classLike) || cls.ToString().IndexOf(classLike, StringComparison.OrdinalIgnoreCase) >= 0;
      RECT cr; GetClientRect(h, out cr);
      if (titleOk && classOk && cr.Right > 100 && cr.Bottom > 100) { found = h; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static string Describe(IntPtr h) {
    var title = new StringBuilder(512); GetWindowText(h, title, 512);
    var cls = new StringBuilder(256); GetClassName(h, cls, 256);
    RECT wr, cr; GetWindowRect(h, out wr); GetClientRect(h, out cr);
    return string.Format("class={0}; title={1}; window={2}x{3}; client={4}x{5}", cls, title, wr.Right-wr.Left, wr.Bottom-wr.Top, cr.Right, cr.Bottom);
  }

  public static bool CaptureToHdc(IntPtr hwnd, IntPtr hdc) {
    return PrintWindow(hwnd, hdc, 2);
  }
}
'@
Add-Type -TypeDefinition $src

[void][ZucWin32]::SetProcessDPIAware()

$outDir = Split-Path -Parent $OutFile
if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
$logOut = [System.IO.Path]::ChangeExtension($OutFile, '.stdout.log')
$logErr = [System.IO.Path]::ChangeExtension($OutFile, '.stderr.log')
$argList = @()
if ($Arguments.Trim() -ne '') { $argList = $Arguments.Trim() -split '\s+' }
$proc = Start-Process -FilePath $Exe -ArgumentList $argList -PassThru -RedirectStandardOutput $logOut -RedirectStandardError $logErr

try {
  $hwnd = [IntPtr]::Zero
  $deadline = (Get-Date).AddMilliseconds($WaitMs + 8000)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 200
    if ($proc.HasExited) { throw "Process exited early with code $($proc.ExitCode)" }
    $hwnd = [ZucWin32]::FindWindowForProcess($proc.Id, $WindowTitleLike, $WindowClassLike)
    if ($hwnd -ne [IntPtr]::Zero) { break }
  }
  if ($hwnd -eq [IntPtr]::Zero) { throw "Window not found for $Exe ($Arguments)" }
  Start-Sleep -Milliseconds $WaitMs
  $hwnd = [ZucWin32]::FindWindowForProcess($proc.Id, $WindowTitleLike, $WindowClassLike)
  if ($hwnd -eq [IntPtr]::Zero) {
    $retry = (Get-Date).AddSeconds(5)
    while ((Get-Date) -lt $retry -and -not $proc.HasExited) {
      Start-Sleep -Milliseconds 200
      $hwnd = [ZucWin32]::FindWindowForProcess($proc.Id, $WindowTitleLike, $WindowClassLike)
      if ($hwnd -ne [IntPtr]::Zero) { break }
    }
  }
  if ($hwnd -eq [IntPtr]::Zero) { throw "Window disappeared before capture" }
  $wr = New-Object ZucWin32+RECT
  $cr = New-Object ZucWin32+RECT
  $pt = New-Object ZucWin32+POINT
  [void][ZucWin32]::GetWindowRect($hwnd, [ref]$wr)
  [void][ZucWin32]::GetClientRect($hwnd, [ref]$cr)
  [void][ZucWin32]::ClientToScreen($hwnd, [ref]$pt)
  $ww = $wr.Right - $wr.Left; $wh = $wr.Bottom - $wr.Top
  $full = New-Object System.Drawing.Bitmap $ww, $wh
  try {
    $g = [System.Drawing.Graphics]::FromImage($full)
    try {
      $hdc = $g.GetHdc()
      [void][ZucWin32]::CaptureToHdc($hwnd, $hdc)
      $g.ReleaseHdc($hdc)
    } finally { $g.Dispose() }
    $ox = $pt.X - $wr.Left; $oy = $pt.Y - $wr.Top
    if ($ox -lt 0) { $ox = 0 }; if ($oy -lt 0) { $oy = 0 }
    $cw = $cr.Right - $cr.Left; $ch = $cr.Bottom - $cr.Top
    if ($ox + $cw -gt $ww) { $cw = $ww - $ox }; if ($oy + $ch -gt $wh) { $ch = $wh - $oy }
    $rect = New-Object System.Drawing.Rectangle $ox, $oy, $cw, $ch
    $bmp = $full.Clone($rect, $full.PixelFormat)
    try {
      $bmp.Save($OutFile, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally { $bmp.Dispose() }
  } finally { $full.Dispose() }
  Write-Host ("CAPTURED {0} bytes={1} {2}" -f $OutFile, (Get-Item -LiteralPath $OutFile).Length, [ZucWin32]::Describe($hwnd))
}
finally {
  if (-not $KeepProcess -and $proc -and -not $proc.HasExited) {
    try { $proc.Kill() } catch { }
    try { [void]$proc.WaitForExit(3000) } catch { }
  }
}