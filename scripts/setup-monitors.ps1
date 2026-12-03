# HertzBeat demo 監控建立腳本（Windows PowerShell）
# 用法：先 docker compose up -d，等 Manager 起來，再跑：
#   powershell -ExecutionPolicy Bypass -File scripts\setup-monitors.ps1
# 會建 4 台監控：website x2（:9988、:2302，60 秒）+ ssl_cert x2（:9988、:2302，3600 秒）。
# .env 裡 OFFICIAL_WEBSITE_HOST 有填的話，會再多建官網 website + ssl_cert 各 1 台。
# 可重複跑：已存在的同名監控會自動跳過。
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

$Base = if ($env:HERTZBEAT_URL) { $env:HERTZBEAT_URL } else { 'http://localhost:1157' }
$User = if ($env:HERTZBEAT_USER) { $env:HERTZBEAT_USER } else { 'admin' }
$Pass = if ($env:HERTZBEAT_PASS) { $env:HERTZBEAT_PASS } else { 'hertzbeat' }

$OfficialHost = ''; $OfficialPort = 443; $OfficialSsl = $true
if (Test-Path '.env') {
    foreach ($line in Get-Content '.env') {
        if ($line -match '^\s*OFFICIAL_WEBSITE_HOST\s*=\s*(.+)\s*$') { $OfficialHost = $Matches[1].Trim() }
        if ($line -match '^\s*OFFICIAL_WEBSITE_PORT\s*=\s*(.+)\s*$') { $OfficialPort = [int]$Matches[1].Trim() }
        if ($line -match '^\s*OFFICIAL_WEBSITE_SSL\s*=\s*(.+)\s*$') { $OfficialSsl = $Matches[1].Trim() -eq 'true' }
    }
}

Write-Host "登入 $Base ..."
$login = Invoke-RestMethod -Method Post -Uri "$Base/api/account/auth/form" `
    -ContentType 'application/json' `
    -Body (@{ identifier = $User; credential = $Pass } | ConvertTo-Json)
$Token = $login.data.token
if (-not $Token) { Write-Host '登入失敗：帳號密碼不對，或 Manager 還沒起來（先確認 docker compose ps，再等 30 秒重跑）。'; exit 1 }
Write-Host '登入成功。'
$Headers = @{ Authorization = "Bearer $Token" }

$existing = @()
try {
    $list = Invoke-RestMethod -Uri "$Base/api/monitors?pageIndex=0&pageSize=200" -Headers $Headers
    $existing = @($list.data.content | ForEach-Object { $_.name })
} catch { Write-Host '讀取現有監控失敗（繼續建，撞名時後端會擋下）。' }

function New-Param($field, $type, $value = $null) {
    $p = @{ field = $field; type = $type }
    if ($null -ne $value) { $p.value = $value; $p.paramValue = $value }
    return $p
}

function New-Monitor($name, $app, $host, $port, $ssl, $intervals) {
    if ($existing -contains $name) { Write-Host "跳過：$name 已存在"; return }
    if ($app -eq 'website') {
        $params = @(
            (New-Param 'host' 1 $host), (New-Param 'port' 0 $port), (New-Param 'uri' 1),
            (New-Param 'ssl' 1 $ssl), (New-Param 'timeout' 0), (New-Param 'authType' 1),
            (New-Param 'username' 1), (New-Param 'password' 1), (New-Param 'keyword' 1)
        )
    } else {
        $params = @(
            (New-Param 'host' 1 $host), (New-Param 'port' 0 $port), (New-Param 'uri' 1)
        )
    }
    $body = @{
        detected  = $false
        collector = ''
        monitor   = @{ name = $name; app = $app; host = $host; intervals = $intervals; status = 1; tags = @() }
        params    = $params
    } | ConvertTo-Json -Depth 6
    try {
        Invoke-RestMethod -Method Post -Uri "$Base/api/monitor" -Headers $Headers `
            -ContentType 'application/json' -Body $body | Out-Null
        Write-Host "已建立：$name"
    } catch {
        Write-Host "失敗：$name（$($_.Exception.Message)，請看 README 疑難排解）"
    }
}

New-Monitor 'icu-frontend-9988' 'website'  'pc.medtechdatai.com' 9988 $true 60
New-Monitor 'icu-frontend-2302' 'website'  'pc.medtechdatai.com' 2302 $true 60
New-Monitor 'pc.medtechdatai.com-9988-ssl' 'ssl_cert' 'pc.medtechdatai.com' 9988 $true 3600
New-Monitor 'pc.medtechdatai.com-2302-ssl' 'ssl_cert' 'pc.medtechdatai.com' 2302 $true 3600

if ($OfficialHost) {
    New-Monitor 'official-website' 'website' $OfficialHost $OfficialPort $OfficialSsl 60
    New-Monitor 'official-website-ssl' 'ssl_cert' $OfficialHost $OfficialPort $OfficialSsl 3600
} else {
    Write-Host '提醒：.env 的 OFFICIAL_WEBSITE_HOST 是空的，官網監控沒建（README 第 4 步）。先補 URL 再重跑這支腳本即可。'
}

Write-Host "完成。打開 $Base 看監控列表（帳號 admin，第一次登入請先改密碼）。"
