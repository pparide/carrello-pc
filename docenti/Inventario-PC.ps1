<#
.SYNOPSIS
  Scheda del PC (modello, numero di serie, caratteristiche, rete, posizione ricavata dal nome
  D-P<piano>-<classe>) scritta in C:\ProgramData\GestioneCarrello\inventario.json.
  La legge il Mac con Inventario.sh. Solo dati tecnici, nessun dato personale.
#>
$Base = Join-Path $env:ProgramData 'GestioneCarrello'
if (-not (Test-Path $Base)) { New-Item -ItemType Directory -Path $Base -Force | Out-Null }
function Get-Safe($b) { try { & $b } catch { $null } }

$cs   = Get-Safe { Get-CimInstance Win32_ComputerSystem }
$bios = Get-Safe { Get-CimInstance Win32_BIOS }
$os   = Get-Safe { Get-CimInstance Win32_OperatingSystem }
$cpu  = Get-Safe { (Get-CimInstance Win32_Processor | Select-Object -First 1).Name }
$dsk  = Get-Safe { Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'" }
$nome = $env:COMPUTERNAME
$piano = ''; $classe = ''
if ($nome -match '^D-P(-?\d)-(.+)$') { $piano = $Matches[1]; $classe = $Matches[2] }
elseif ($nome -match '^C(\d)-(\d{2})$') { $piano = ''; $classe = "Carrello $($Matches[1]) PC $($Matches[2])" }

$rete = @()
foreach ($a in (Get-Safe { Get-NetAdapter -Physical | Where-Object Status -eq 'Up' })) {
    $ip = Get-Safe { (Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 | Select-Object -First 1).IPAddress }
    $tipo = if (($a.PhysicalMediaType -match '802\.11|Native') -or ($a.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11')) { 'wifi' } else { 'lan' }
    $rete += [pscustomobject]@{ tipo = $tipo; mac = $a.MacAddress; ip = $ip }
}
$macTutti = Get-Safe { (Get-NetAdapter -Physical | ForEach-Object { '{0}={1}' -f $_.InterfaceDescription, $_.MacAddress }) -join ' | ' }
$ssid = ''
$ln = netsh wlan show interfaces 2>$null | Select-String '^\s+SSID\s+:\s+(.+)$' | Select-Object -First 1
if ($ln) { $ssid = $ln.Matches[0].Groups[1].Value.Trim() }
$bat = Get-Safe { $b = (& powercfg.exe /batteryreport /output (Join-Path $env:TEMP 'bi.xml') /xml 2>&1 | Out-Null); [xml]$x = Get-Content (Join-Path $env:TEMP 'bi.xml') -Raw; $bb = @($x.BatteryReport.Batteries.Battery)[0]; [int](100 * [double]$bb.FullChargeCapacity / [double]$bb.DesignCapacity) }
$buildDoc = ''
foreach ($f in 'build-docenti.txt', 'build.txt') { $p = Join-Path $Base $f; if (Test-Path $p) { $buildDoc = (Get-Content $p -Raw).Trim(); break } }

$o = [ordered]@{
    nome = $nome; piano = $piano; classe = $classe
    produttore = $cs.Manufacturer; modello = $cs.Model; seriale = $bios.SerialNumber
    cpu = $cpu; ram_gb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
    disco_gb = [int]($dsk.Size / 1GB); disco_libero_gb = [int]($dsk.FreeSpace / 1GB)
    windows = $os.Caption; versione_windows = $os.Version
    ultimo_avvio = $(if ($os) { $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm') } else { '' })
    collegamento = $(if ($rete.Count) { ($rete | ForEach-Object tipo) -join '+' } else { 'nessuno' })
    ip = $(if ($rete.Count) { ($rete | ForEach-Object ip) -join ' ' } else { '' })
    mac = $macTutti; ssid = $ssid; batteria_salute_pct = $bat; build_script = $buildDoc
    rilevato = (Get-Date -Format 'yyyy-MM-dd HH:mm')
}
$json = $o | ConvertTo-Json -Compress
try { Set-Content -LiteralPath (Join-Path $Base 'inventario.json') -Value $json -Encoding UTF8 } catch { }
$json
