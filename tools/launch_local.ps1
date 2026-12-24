# Launch 1 host + N clients on this PC over ENet (direct IP 127.0.0.1) for multiplayer testing.
# Usage:  powershell -ExecutionPolicy Bypass -File tools/launch_local.ps1 -Clients 3 [-Bots] [-Seconds 900] [-Exe path\to\BigHeadRanch.exe]
param(
    [int]$Clients = 3,
    [switch]$Bots,
    [switch]$HostBot,
    [int]$Seconds = 0,
    [string]$Exe = ""
)
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path $root "logs"
New-Item -ItemType Directory -Force $logs | Out-Null
if ($Exe -eq "") {
    $godot = "C:\Users\Admin\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
    $base = "--path `"$root`""
} else {
    $godot = $Exe
    $base = ""
}
$quit = ""
if ($Seconds -gt 0) { $quit = "--quit-after-sec $Seconds" }
$w = 640; $h = 360
$hostArgs = "$base --log-file `"$logs\host.log`" -- --host --name Host --window 0,0,$w,$h $quit"
if ($HostBot) { $hostArgs += " --bot" }
Start-Process $godot -ArgumentList $hostArgs
Start-Sleep -Seconds 4
for ($i = 1; $i -le $Clients; $i++) {
    $x = ($i % 3) * $w
    $y = [math]::Floor($i / 3) * ($h + 30)
    $botFlag = ""
    if ($Bots) { $botFlag = "--bot" }
    $args = "$base --log-file `"$logs\client$i.log`" -- --join 127.0.0.1 --name Bot$i $botFlag --window $x,$y,$w,$h $quit"
    Start-Process $godot -ArgumentList $args
    Start-Sleep -Milliseconds 600
}
Write-Host "Started host + $Clients clients. Logs in $logs"
