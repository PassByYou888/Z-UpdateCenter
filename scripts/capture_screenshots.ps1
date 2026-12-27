# Captures the four documentation screenshots from the built GUI using a
# portable demo suite. Must be run after building bin\zupdatecenter.exe.
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$exeSrc = Join-Path $repo 'bin\zupdatecenter.exe'
if (-not (Test-Path $exeSrc)) { throw 'Build bin\zupdatecenter.exe first (pmmake --build --mode=Release).' }

$demoRoot = Join-Path $repo 'Temp\demo\portable'
& (Join-Path $repo 'tests\demo_suite.ps1') -SuiteRoot $demoRoot | Out-Null
Copy-Item -LiteralPath $exeSrc -Destination (Join-Path $demoRoot 'zupdatecenter.exe') -Force

$emptyRoot = Join-Path $repo 'Temp\demo\empty'
if (Test-Path $emptyRoot) { Remove-Item -Recurse -Force $emptyRoot }
New-Item -ItemType Directory -Force -Path $emptyRoot | Out-Null
Copy-Item -LiteralPath $exeSrc -Destination (Join-Path $emptyRoot 'zupdatecenter.exe') -Force

$shots = Join-Path $repo 'docs\screenshots'
New-Item -ItemType Directory -Force -Path $shots | Out-Null
$cap = Join-Path $repo 'scripts\capture_window.ps1'

& $cap -Exe (Join-Path $demoRoot 'zupdatecenter.exe') -Arguments '--theme=light --select=z-agentchat --no-auto-check' -OutFile (Join-Path $shots '01_main_light.png') -WindowClassLike 'Window' -WindowTitleLike 'Z 系工具体系统一更新中心' -WaitMs 1400
& $cap -Exe (Join-Path $demoRoot 'zupdatecenter.exe') -Arguments '--theme=dark --select=z-agentchat --no-auto-check' -OutFile (Join-Path $shots '02_main_dark.png') -WindowClassLike 'Window' -WindowTitleLike 'Z 系工具体系统一更新中心' -WaitMs 1400
& $cap -Exe (Join-Path $demoRoot 'zupdatecenter.exe') -Arguments '--theme=light --no-auto-check --open-settings' -OutFile (Join-Path $shots '03_settings_light.png') -WindowTitleLike '更新策略与数据源' -WaitMs 1600
& $cap -Exe (Join-Path $emptyRoot 'zupdatecenter.exe') -Arguments '--theme=light --no-auto-check' -OutFile (Join-Path $shots '04_empty_light.png') -WindowClassLike 'Window' -WindowTitleLike 'Z 系工具体系统一更新中心' -WaitMs 1400

Get-ChildItem -LiteralPath $shots -Filter '*.png' | Select-Object Name, Length | Format-Table -AutoSize