<#
.SYNOPSIS
  Registra la qualita' della connessione del PC (Wi-Fi/LAN) in un piccolo file CSV, senza
  disturbare chi usa il PC. Il Mac lo legge via SSH (Raccogli-Rete.sh).

.DESCRIPTION
  -Installa   registra due attivita' pianificate (SYSTEM, nascoste):
              Rete-Campione  ogni 5 minuti: ping al router e a Internet (perdita/latenza), tempo DNS,
                             raggiungibilita' web, Wi-Fi (rete, access point, segnale, velocita' di collegamento);
              Rete-Velocita  due volte al giorno (10:00 e 12:30, lun-ven): scarico di 10 MB per misurare i Mbps.
  -Campione   una misura (lo lancia l'attivita').
  -Velocita   una prova di velocita' (lo lancia l'attivita').
  -Rimuovi    toglie le attivita'.
  File: C:\ProgramData\GestioneCarrello\rete\rete.csv e velocita.csv (ruotano a 5 MB, ~100 giorni).
  Consumo: pochi KB ogni 5 minuti; 20 MB al giorno per le prove di velocita'.
#>
[CmdletBinding()]
param([switch]$Installa, [switch]$Campione, [switch]$Velocita, [switch]$Rimuovi)

$Base  = Join-Path $env:ProgramData 'GestioneCarrello'
$Dir   = Join-Path $Base 'rete'
$CsvR  = Join-Path $Dir 'rete.csv'
$CsvV  = Join-Path $Dir 'velocita.csv'
$Copia = Join-Path $Base 'Monitor-Rete.ps1'
$Intestazione = 'ora,pc,tipo,ssid,bssid,segnale,link_mbps,gw,gw_ms,gw_persi,net_ms,net_persi,dns_ms,web_ms'

function Add-Riga([string]$file, [string]$head, [string]$riga) {
    if (-not (Test-Path $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }
    if ((Test-Path $file) -and ((Get-Item $file).Length -gt 5MB)) { Move-Item $file ($file + '.old') -Force }
    if (-not (Test-Path $file)) { Set-Content -Path $file -Value $head -Encoding ASCII }
    Add-Content -Path $file -Value $riga -Encoding ASCII
}

# prova n ping a un indirizzo: restituisce latenza media (ms) e numero di pacchetti persi
function Get-PingStats([string]$target, [int]$n) {
    $ping = New-Object System.Net.NetworkInformation.Ping
    $tot = 0; $ok = 0
    for ($i = 0; $i -lt $n; $i++) {
        try { $r = $ping.Send($target, 1500); if ($r.Status -eq 'Success') { $ok++; $tot += $r.RoundtripTime } } catch { }
    }
    $ms = ''
    if ($ok -gt 0) { $ms = [string][math]::Round($tot / $ok) }
    return [pscustomobject]@{ Ms = $ms; Persi = ($n - $ok) }
}

function Get-WifiInfo {
    $o = @{ ssid = ''; bssid = ''; segnale = ''; link = '' }
    $righe = netsh wlan show interfaces 2>$null
    foreach ($l in $righe) {
        if ($l -match '^\s*SSID\s*:\s*(.+?)\s*$' -and -not $o.ssid) { $o.ssid = $Matches[1] }
        elseif ($l -match '^\s*BSSID\s*:\s*(\S+)') { $o.bssid = $Matches[1] }
        elseif ($l -match '^\s*(Signal|Segnale)\s*:\s*(\d+)') { $o.segnale = $Matches[2] }
        elseif ($l -match 'Mbps\)?\s*:\s*([\d\.,]+)' -and -not $o.link) { $o.link = ($Matches[1] -replace ',', '.') }
    }
    return $o
}

function Get-Default {
    $r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object { $_.RouteMetric + $_.InterfaceMetric } | Select-Object -First 1
    if (-not $r) { return $null }
    $a = Get-NetAdapter -InterfaceIndex $r.ifIndex -ErrorAction SilentlyContinue
    return [pscustomobject]@{ Gw = $r.NextHop; Adapter = $a }
}

if ($Campione) {
    $d = Get-Default
    $tipo = 'nessuna'; $gw = ''; $w = @{ ssid = ''; bssid = ''; segnale = ''; link = '' }
    if ($d -and $d.Adapter) {
        $gw = $d.Gw
        if ($d.Adapter.PhysicalMediaType -match '802\.11|Native') { $tipo = 'wifi'; $w = Get-WifiInfo } else { $tipo = 'lan' }
        if ($tipo -eq 'lan') { $w.link = [string][math]::Round($d.Adapter.Speed / 1e6) }
    }
    $g = if ($gw) { Get-PingStats $gw 4 } else { [pscustomobject]@{ Ms = ''; Persi = 4 } }
    $n = Get-PingStats '1.1.1.1' 4
    $dns = ''
    try { $sw = [Diagnostics.Stopwatch]::StartNew(); [void][Net.Dns]::GetHostAddresses('www.google.com'); $dns = [string]$sw.ElapsedMilliseconds } catch { $dns = 'errore' }
    $web = ''
    try {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $rq = [Net.WebRequest]::Create('http://connectivitycheck.gstatic.com/generate_204'); $rq.Timeout = 5000
        $rs = $rq.GetResponse(); $rs.Close(); $web = [string]$sw.ElapsedMilliseconds
    } catch { $web = 'errore' }
    $riga = ('{0},{1},{2},"{3}",{4},{5},{6},{7},{8},{9},{10},{11},{12},{13}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $tipo,
             $w.ssid, $w.bssid, $w.segnale, $w.link, $gw, $g.Ms, $g.Persi, $n.Ms, $n.Persi, $dns, $web)
    Add-Riga $CsvR $Intestazione $riga
    exit 0
}

if ($Velocita) {
    $mbps = ''; $ms = ''
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $rq = [Net.WebRequest]::Create('https://speed.cloudflare.com/__down?bytes=10000000'); $rq.Timeout = 30000
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $rs = $rq.GetResponse(); $st = $rs.GetResponseStream()
        $buf = New-Object byte[] 65536; $tot = 0
        while (($k = $st.Read($buf, 0, $buf.Length)) -gt 0) { $tot += $k }
        $st.Close(); $rs.Close(); $sw.Stop()
        $ms = [string]$sw.ElapsedMilliseconds
        $mbps = [string][math]::Round(($tot * 8 / 1e6) / ($sw.Elapsed.TotalSeconds), 1)
    } catch { $mbps = 'errore' }
    Add-Riga $CsvV 'ora,pc,mbps,ms' ('{0},{1},{2},{3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $mbps, $ms)
    exit 0
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Serve eseguire come amministratore.' -ForegroundColor Red; exit 1 }

if ($Rimuovi) {
    foreach ($t in 'Rete-Campione', 'Rete-Velocita') { Unregister-ScheduledTask -TaskName $t -Confirm:$false -ErrorAction SilentlyContinue }
    Write-Host 'Controllo della rete rimosso.'
    exit 0
}

if ($Installa) {
    if (-not (Test-Path $Base)) { New-Item -ItemType Directory -Path $Base -Force | Out-Null }
    if ($PSCommandPath -ne $Copia) { Copy-Item -LiteralPath $PSCommandPath -Destination $Copia -Force }
    $princ = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -Hidden -ExecutionTimeLimit (New-TimeSpan -Minutes 5)

    $a1 = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Campione' -f $Copia)
    $t1 = New-ScheduledTaskTrigger -Once -At (Get-Date).Date -RepetitionInterval (New-TimeSpan -Minutes 5)
    Register-ScheduledTask -TaskName 'Rete-Campione' -Action $a1 -Trigger $t1 -Principal $princ -Settings $set -Force | Out-Null

    $a2 = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Velocita' -f $Copia)
    $giorni = 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'
    $t2 = @((New-ScheduledTaskTrigger -Weekly -DaysOfWeek $giorni -At '10:00'), (New-ScheduledTaskTrigger -Weekly -DaysOfWeek $giorni -At '12:30'))
    Register-ScheduledTask -TaskName 'Rete-Velocita' -Action $a2 -Trigger $t2 -Principal $princ -Settings $set -Force | Out-Null

    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Copia -Campione
    $ok = Test-Path $CsvR
    Write-Host ("Controllo della rete installato (prima misura scritta: {0}). Dati in {1}" -f $ok, $Dir)
    try { Add-Content -Path (Join-Path $Base 'log.txt') -Value ('{0} [INFO] RETE: controllo installato' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) -Encoding UTF8 } catch { }
    exit 0
}

Write-Host 'Uso: -Installa | -Rimuovi (le misure le lancia l''attivita'' pianificata).'
