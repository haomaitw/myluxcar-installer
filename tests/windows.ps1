# Windows 安裝流程自動測試（PowerShell 5.1，不需要車輛）：tests\windows.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $env:TEMP 'mlc-test'; Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
$bin = Join-Path $work 'bin'; $car = Join-Path $work 'car'
[void](New-Item -ItemType Directory -Force $bin, $car)
Add-Type -TypeDefinition ([IO.File]::ReadAllText("$PSScriptRoot\FakeAdb.cs")) -OutputAssembly "$bin\adb.exe" -OutputType ConsoleApplication -ReferencedAssemblies System.Core
# 以測試金鑰與樣本檔取代雲端，其餘程式碼與正式版相同
$tools = Join-Path $work 'tools'; [void](New-Item -ItemType Directory -Force $tools); Copy-Item "$PSScriptRoot\fixture" $work -Recurse
$src = [IO.File]::ReadAllText("$root\tools\install-windows.ps1"); $line = "`$Base = 'https://ota.howard.taipei/n7-ivi'"
if (-not $src.Contains($line)) { throw '找不到下載網址設定' }
[IO.File]::WriteAllText("$tools\install-windows.ps1", $src.Replace($line, "`$Base = '" + ([Uri]"$work\fixture").AbsoluteUri + "'"), (New-Object Text.UTF8Encoding $true))
Copy-Item "$PSScriptRoot\fixture\test-key.pem" "$tools\release-key.pem"
$env:PATH = "$bin;$env:PATH"; $env:FAKE_CAR = $car
$script:bad = 0
function Run([string]$mode) {
    $o = & powershell -NoProfile -ExecutionPolicy Bypass -File "$tools\install-windows.ps1" $mode 2>&1 | Out-String
    return @($o, $LASTEXITCODE)
}
function Expect([string]$name, $r, [int]$code, [string]$text) {
    if ($r[1] -eq $code -and $r[0].Contains($text)) { Write-Host "OK  $name" } else { $script:bad++; Write-Host "NG  $name（$($r[1])）`n$($r[0])" }
}
function Reset-Car { Remove-Item $car -Recurse -Force -ErrorAction SilentlyContinue; [void](New-Item -ItemType Directory -Force $car) }
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Expect '檢查連線' (Run 'check') 0 '可以安裝'
$env:FAKE_GEAR = '8'; Expect '非 P 檔不安裝' (Run 'install') 1 'P 檔'; $env:FAKE_GEAR = $null
$env:FAKE_VER = '99.0.0'; Expect '車機版本較新不覆蓋' (Run 'install') 1 '不需要安裝'; $env:FAKE_VER = $null
Expect '未安裝時不還原' (Run 'restore') 1 '不需要還原'
Reset-Car; Expect '完整安裝' (Run 'install') 0 '安裝完成'
if (-not (Test-Path "$car\pushed")) { exit 1 }
$n = @(Get-Content "$car\pushed").Count; Write-Host "    傳送 $n 個檔案"
Remove-Item "$car\started", "$car\pushed"; Remove-Item "$car\data\local\tmp\n7stage\files\n7d.sh"
Expect '中斷後續傳' (Run 'install') 0 '安裝完成'
if (@(Get-Content "$car\pushed").Count -ne 3) { $script:bad++; Write-Host 'NG  續傳應只傳缺少的檔案' }
$key = "$tools\release-key.pem"; $old = [IO.File]::ReadAllText($key)
$i = $old.IndexOf("`n") + 60; $c = if ($old[$i] -eq 'A') { 'B' } else { 'A' }
[IO.File]::WriteAllText($key, $old.Remove($i, 1).Insert($i, $c)); Reset-Car
Expect '簽章不符即停止' (Run 'install') 1 '未通過簽章驗證'
if (Test-Path "$car\pushed") { $script:bad++; Write-Host 'NG  簽章不符時不得傳送檔案' }
[IO.File]::WriteAllText($key, $old)
if (@(Get-ChildItem $env:TEMP -Filter 'mlc-????????????????????????????????').Count) { $script:bad++; Write-Host 'NG  電腦上留有暫存檔'; Get-ChildItem $env:TEMP -Filter 'mlc-*' -Recurse | ForEach-Object FullName | Select-Object -First 10 }
$dex = @(Get-ChildItem "$work\fixture\files" | Sort-Object Length)[-1].FullName; [IO.File]::WriteAllText($dex, 'changed'); Reset-Car
Expect '檔案遭更動即停止' (Run 'install') 1 '無法完整下載'
if ($script:bad) { exit 1 }; Write-Host '全部通過'
