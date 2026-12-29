# MyLuxCar 個人化介面 安裝程式（Windows 10／11，使用系統內建的 PowerShell 5.1）
#   install-windows.ps1 install   安裝或更新
#   install-windows.ps1 check     只檢查連線與車機，不做任何變更
#   install-windows.ps1 restore   移除並還原原廠介面
# 流程與 install-mac.sh 相同：檢查車機 → 取得安裝清單並驗證簽章 → 逐檔下載、核對、傳入車機後立即刪除 → 由車機自行安裝。
param([ValidateSet('install', 'check', 'restore')][string]$Mode = 'install')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Base = 'https://ota.howard.taipei/n7-ivi'
$S = '/data/local/tmp/n7stage'
$D = '/data/local/tmp/n7mod'
$Support = Join-Path $env:LOCALAPPDATA 'MyLuxCar-Installer'
$T = Join-Path ([IO.Path]::GetTempPath()) ('mlc-' + [Guid]::NewGuid().ToString('N'))
$script:Adb = 'adb'
$script:Ver = ''

function Stop-Install([string]$m) { throw "MLC:$m" }
function Invoke-Adb([string[]]$a) {
    $ErrorActionPreference = 'Continue'   # adb 會把一般訊息寫到標準錯誤，不當成例外
    $o = & $script:Adb @a 2>$null
    $script:Code = $LASTEXITCODE
    return (@($o) -join "`n") -replace "`r", ''
}
function Invoke-Car([string]$c) { return Invoke-Adb @('shell', $c) }
function Test-Link { [void](Invoke-Adb @('get-state')); return $script:Code -eq 0 }
function Send-File([string]$from, [string]$to) { [void](Invoke-Adb @('push', $from, $to)); return $script:Code -eq 0 }
function Get-Bytes([string]$url) {
    $w = New-Object Net.WebClient
    $w.Headers.Add('User-Agent', 'myluxcar-installer')
    try { return , $w.DownloadData($url) } finally { $w.Dispose() }
}
function Get-Sha([byte[]]$b) {
    $h = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($h.ComputeHash($b)) -replace '-', '').ToLower() } finally { $h.Dispose() }
}
function ConvertFrom-DerSignature([byte[]]$d) {   # DER → 固定 64 位元組（r、s 各 32）
    if ($d.Length -lt 8 -or $d[0] -ne 0x30 -or $d[1] -ne ($d.Length - 2)) { throw 'sig' }
    $out = New-Object byte[] 64; $p = 2
    foreach ($slot in 0, 1) {
        if ($d[$p] -ne 2) { throw 'sig' }
        $n = [int]$d[$p + 1]; $p += 2; $from = $p; $p += $n
        while ($n -gt 32 -and $d[$from] -eq 0) { $from++; $n-- }
        if ($n -gt 32) { throw 'sig' }
        [Array]::Copy($d, $from, $out, $slot * 32 + 32 - $n, $n)
    }
    if ($p -ne $d.Length) { throw 'sig' }
    return , $out
}
function Test-Signature([byte[]]$data, [byte[]]$sig) {
    try {
        $pem = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'release-key.pem')) -replace '-----[A-Z ]+-----', '' -replace '\s', ''
        $der = [Convert]::FromBase64String($pem)
        if ($der.Length -ne 91 -or $der[26] -ne 4) { return $false }
        $q = New-Object Security.Cryptography.ECPoint
        $q.X = [byte[]]$der[27..58]; $q.Y = [byte[]]$der[59..90]
        $k = New-Object Security.Cryptography.ECParameters
        $k.Curve = [Security.Cryptography.ECCurve]::CreateFromFriendlyName('nistP256'); $k.Q = $q
        $e = [Security.Cryptography.ECDsa]::Create($k)
        return $e.VerifyData($data, (ConvertFrom-DerSignature $sig), [Security.Cryptography.HashAlgorithmName]::SHA256)
    } catch { return $false }
}

function Find-Adb {
    $own = Join-Path $Support 'platform-tools\adb.exe'
    if (Test-Path $own) { $script:Adb = $own; return }
    $c = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($c) { $script:Adb = $c.Source; return }
    Write-Host '首次使用：正在由 Google 官方網站下載 Android 連線工具……'
    [void](New-Item -ItemType Directory -Force $Support)
    $zip = Join-Path $T 'pt.zip'
    try {
        [IO.File]::WriteAllBytes($zip, (Get-Bytes 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip'))
        Expand-Archive -LiteralPath $zip -DestinationPath $Support -Force
    } catch { Stop-Install '下載連線工具失敗，請確認電腦已連上網路後再試。' }
    if (-not (Test-Path $own)) { Stop-Install '連線工具不完整，請再執行一次。' }
    $script:Adb = $own
}
function Select-Car {   # 同時接著手機時，只選車機
    [void](Invoke-Adb @('start-server'))
    $found = @()
    foreach ($l in (Invoke-Adb @('devices')) -split "`n" | Select-Object -Skip 1) {
        $f = @($l.Trim() -split '\s+'); if ($f.Count -lt 2) { continue }
        if ($f[1] -eq 'unauthorized') { Stop-Install '車機尚未允許這台電腦連線，請在車機畫面上按「允許」後再試。' }
        if ($f[1] -ne 'device') { continue }
        if ((Invoke-Adb @('-s', $f[0], 'shell', 'getprop ro.product.model')).Trim() -eq 'HA200') { $found += $f[0] }
    }
    if ($found.Count -eq 0) { Stop-Install '找不到適用的車機（型號 HA200）。請確認傳輸線已接妥、車輛已上電，且已開啟車機的電腦連線。' }
    if ($found.Count -gt 1) { Stop-Install '偵測到兩台以上的車機，請只連接一台。' }
    $env:ANDROID_SERIAL = $found[0]
}
function Test-Car {
    Write-Host '[1/4] 檢查車機……'
    if ((Invoke-Car 'su 0 id') -notmatch 'uid=0') { Stop-Install '這台車機目前無法取得安裝所需的權限。' }
    if ((Invoke-Car 'getprop ro.adb.secure').Trim() -eq '1') { Stop-Install '這台車機重新開機後無法自動啟動個人化介面，目前不支援安裝。' }
    if ((Invoke-Car 'pm list users') -notmatch 'UserInfo\{10:') { Stop-Install '這台車機的使用者設定與已驗證的車輛不同，目前不支援安裝。' }
    if ((Invoke-Car 'cmd car_service get-property-value 0x11400400') -notmatch 'int32Values: \[4\]') { Stop-Install '請將車輛停妥並排入 P 檔後再試。' }
    Write-Host '[1/4] 檢查車機……完成'
}
function Get-Manifest {
    Write-Host '[2/4] 取得安裝清單……'
    try { $m = Get-Bytes "$Base/stable/install.json"; $sig = Get-Bytes "$Base/stable/install.sig" }
    catch { Stop-Install "無法連上下載伺服器，請確認網路後再試。車機沒有任何變更。`n  詳細：$($_.Exception.GetBaseException().Message)" }
    if (-not (Test-Signature $m $sig)) { Stop-Install '安裝清單未通過簽章驗證，已停止。車機沒有任何變更。' }
    $j = [Text.Encoding]::UTF8.GetString($m) | ConvertFrom-Json   # 簽章通過後才解析；路徑與網址另外再檢查一次
    $script:Files = @($j.files); $script:Ver = [string]$j.version
    if ($script:Files.Count -eq 0) { Stop-Install '安裝清單沒有內容，已停止。' }
    foreach ($f in $script:Files) {
        if ($f.dest -cnotmatch '^[A-Za-z0-9_][A-Za-z0-9_.\/+@-]*$' -or ($f.dest -split '/') -contains '..' -or $f.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            $f.url -cne "https://ota.howard.taipei/n7-ivi/files/$($f.sha256)") { Stop-Install '安裝清單格式不正確，已停止。' }
    }
    $script:Kb = [long](($script:Files | Measure-Object size -Sum).Sum / 1024)
    $cur = (Invoke-Car "su 0 cat $D/version") -replace '[^0-9.]', ''
    try { $isNewer = $cur -and ([version]$cur -gt [version]$script:Ver) } catch { $isNewer = $false }
    if ($isNewer) { Stop-Install "車機目前為 $cur，比公開版本 $($script:Ver) 新，不需要安裝。" }
    Write-Host "[2/4] 取得安裝清單……完成（版本 $($script:Ver)，$($script:Files.Count) 個檔案，約 $([int]($script:Kb / 1024)) MB）"
}
function Send-Files {
    $free = 0L; $col = @((Invoke-Car 'df -k /data | tail -1').Trim() -split '\s+')
    if ($col.Count -ge 4) { [void][long]::TryParse($col[3], [ref]$free) }
    if ($free -lt $script:Kb * 2 + 307200) { Stop-Install '車機剩餘空間不足，請先移除不使用的應用程式。' }
    [void](Invoke-Car "su 0 sh -c 'mkdir -p $S && chown -R 2000:2000 $S && chmod 755 $S'")
    $utf8 = New-Object Text.UTF8Encoding $false
    $mk = Join-Path $T 'mk.sh'; $list = Join-Path $T 'list'
    $dirs = $script:Files | Where-Object { $_.dest.Contains('/') } | ForEach-Object { $_.dest.Substring(0, $_.dest.LastIndexOf('/')) } | Sort-Object -Unique
    [IO.File]::WriteAllText($mk, (($dirs | ForEach-Object { "mkdir -p $S/$_" }) -join "`n") + "`n", $utf8)
    [IO.File]::WriteAllText($list, (($script:Files | ForEach-Object { "$($_.sha256) $($_.dest)" }) -join "`n") + "`n", $utf8)
    if (-not (Send-File $mk "$S/.mk.sh")) { Stop-Install '傳送失敗，請確認傳輸線後再試。車機沒有任何變更。' }
    [void](Invoke-Car "sh $S/.mk.sh; rm -f $S/.mk.sh")
    if (-not (Send-File $list "$S/payload.sha256")) { Stop-Install '傳送失敗，請確認傳輸線後再試。車機沒有任何變更。' }
    $have = @{}   # 已傳過的不重傳
    foreach ($l in (Invoke-Car "cd $S && find . -type f -exec sha256sum {} +") -split "`n") { if ($l -match '^([0-9a-f]{64})\s+\./(.+)$') { $have[$Matches[2]] = $Matches[1] } }
    $part = Join-Path $T 'part'; $n = 0
    foreach ($f in $script:Files) {
        $n++; Write-Host -NoNewline "`r[3/4] 下載並傳送：$n / $($script:Files.Count) "
        if ($have[$f.dest] -eq $f.sha256) { continue }
        $ok = $false
        foreach ($try in 1..3) {
            try {
                $b = Get-Bytes "$Base/files/$($f.sha256)"
                if ((Get-Sha $b) -ne $f.sha256) { continue }
                [IO.File]::WriteAllBytes($part, $b)
                $ok = Send-File $part "$S/$($f.dest)"
            } catch { $ok = $false } finally { Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue }
            if ($ok) { break }
            if (-not (Test-Link)) { Stop-Install '傳輸線中斷。車機沒有任何變更；重新接妥後再執行一次，已傳送的檔案不會重傳。' }
        }
        if (-not $ok) { Stop-Install '檔案無法完整下載或傳送，請確認網路與傳輸線後再試。車機沒有任何變更。' }
    }
    Write-Host ''
    if ((Invoke-Car "su 0 sh $S/install_device.sh --check-stage") -notmatch '(?m)^N7STAGE ok') { Stop-Install '傳送內容核對未通過，請再執行一次。車機沒有任何變更。' }
    Write-Host '[3/4] 下載並傳送……完成（電腦上的暫存檔已清除）'
}
function Get-Status {
    $l = @((Invoke-Car "su 0 sh $S/install_device.sh --status") -split "`n" | Where-Object { $_ -like 'N7STATUS *' })
    if ($l.Count -eq 0) { return @('none', '') }
    $p = @($l[-1] -split ' ', 3); if ($p.Count -lt 3) { $p += '' }
    return @($p[1], $p[2])
}
function Save-Log {
    $o = Join-Path ([Environment]::GetFolderPath('Desktop')) ('MyLuxCar-安裝紀錄-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    $log = (Invoke-Car "su 0 cat $S/install.log") -split "`n" | Where-Object { $_ -notmatch 'psk|passphrase|mPassword' }
    @("版本 $($script:Ver)", (Invoke-Car 'getprop ro.vendor.fxivi.version; df -k /data | tail -1')) + $log + @((Invoke-Car "su 0 cat $S/install_result")) | Set-Content -LiteralPath $o -Encoding UTF8
    Write-Host "安裝紀錄已存於桌面：$(Split-Path -Leaf $o)"
}
function Watch-Car {
    $last = ''; $i = 0
    while ($true) {
        Start-Sleep -Seconds 3; $i++
        if (-not (Test-Link)) { Write-Host "`n傳輸線已拔除。車機會自行完成安裝；若未成功，將自動恢復原狀。"; return }
        $st, $msg = Get-Status
        switch ($st) {
            'run' { if ($msg -ne $last) { Write-Host "      車機：$msg"; $last = $msg }; if ($i -gt 400) { Save-Log; Stop-Install '安裝時間超過預期。' } }
            'ok' { Write-Host "`n[4/4] 安裝完成，可以拔除傳輸線。車機畫面將於數秒內載入。"; return }
            'reverted' { Save-Log; Stop-Install "安裝未完成，車機已自動恢復原狀。原因：$msg" }
            'fail' { Stop-Install "未安裝：$msg。車機沒有任何變更。" }
            default { if ($i -gt 10) { Save-Log; Stop-Install '車機的安裝程序未啟動。' } }
        }
    }
}
function Restore-Car {
    if ((Invoke-Car "su 0 test -f $D/n7-ivi-restore.sh && echo yes") -notmatch 'yes') { Stop-Install '這台車機沒有安裝個人化介面，不需要還原。' }
    if ((Read-Host '即將移除個人化介面與其設定，並恢復原廠介面。輸入 YES 後按 Enter 繼續') -cne 'YES') { Write-Host '已取消，車機沒有任何變更。'; return }
    [void](Invoke-Car "su 0 cp $D/n7-ivi-restore.sh /data/local/tmp/n7-ivi-restore.sh")
    Write-Host '還原中，約需 1 至 2 分鐘，請勿拔除傳輸線……'
    [void](Invoke-Car 'su 0 sh /data/local/tmp/n7-ivi-restore.sh')
    [void](Invoke-Car 'su 0 rm -f /data/local/tmp/n7-ivi-restore.sh')
    if ((Invoke-Car "su 0 test -f $D/n7mod.dex && echo yes") -match 'yes') { Stop-Install '還原未完成，請確認傳輸線後再執行一次。' }
    Write-Host '還原完成，請重新啟動車機。'
}

Write-Host "MyLuxCar 個人化介面 安裝程式`n"
$exit = 0
try {
    [void](New-Item -ItemType Directory -Force $T)
    Find-Adb; Select-Car
    if ($Mode -eq 'restore') { Restore-Car }
    else {
        Test-Car
        if ($Mode -eq 'check') { Write-Host "`n連線與車機檢查皆通過，可以安裝。本次未做任何變更。" }
        elseif ((Get-Status)[0] -eq 'run') { Write-Host '車機正在安裝中，接著顯示進度。'; Watch-Car }
        else {
            Get-Manifest
            Send-Files
            Write-Host '[4/4] 車機安裝中（此時起可拔除傳輸線，車機會自行完成）'
            [void](Invoke-Car "su 0 sh -c 'rm -f $S/install_result $S/install.log; cd /; setsid sh $S/install_device.sh --tier full --from-pc --isolate-cf no --sysui yes --channel stable </dev/null >$S/install.log 2>&1 &'")
            Watch-Car
        }
    }
} catch {
    $m = $_.Exception.Message
    if ($m.StartsWith('MLC:')) { Write-Host "`n✕ $($m.Substring(4))" -ForegroundColor Yellow } else { Write-Host "`n✕ 發生未預期的錯誤：$m" -ForegroundColor Yellow }
    $exit = 1
} finally { Remove-Item -LiteralPath $T -Recurse -Force -ErrorAction SilentlyContinue }
exit $exit
