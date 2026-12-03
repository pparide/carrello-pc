<#
.SYNOPSIS
  Mette in ordine un PC di classe/docente (Windows 10/11). Nessuna domanda, doppio clic su
  INSTALLA-DOCENTE.bat. NON tocca account, file e programmi dei docenti: non toglie autonomia.

.DESCRIPTION
  1. Rapporto del PC (Rapporto_<PC>.txt): Windows, disco, MAC e IP (per le prenotazioni DHCP),
     antivirus, programmi installati e quelli "sospetti" (solo elenco, non rimuove nulla).
  2. Chrome: Google sempre motore predefinito; account consentiti ma alla chiusura si dimenticano accessi,
     password salvate e compilazione automatica (le password si salvano solo se l'utente preme Salva).
     Edge: tutto disattivato. Le password gia' salvate nei profili vengono copiate in C:\Backup-Docenti
     (solo amministratori) e poi tolte dal browser.
  3. OpenBoard (lavagna) installato se manca (installer ufficiale, hash fissato).
  4. Veyon Master (gratuito) con chiave privata "docenti" e l'elenco dei PC dei carrelli.
  5. Windows Update automatico fuori dall'orario di lavoro; Wi-Fi in connessione automatica.
  6. Gestione remota SSH dal Mac (solo con chiave), se c'e' OpenSSH-Win64*.msi.

.PARAMETER Simula        Non modifica nulla.
.PARAMETER SenzaChrome   Salta il punto 2.
.PARAMETER SenzaOpenBoard Salta il punto 3.
.PARAMETER SenzaVeyon    Salta il punto 4.
.PARAMETER SenzaSSH      Salta il punto 6.
.PARAMETER SoloRapporto  Fa solo il punto 1.
.PARAMETER Nome          Classe (es. 2A) e .PARAMETER Piano (-1, 0 o 1): il PC si chiama D-P1-2A (D-P-1-2A, D-P0-2A). Se mancano e il PC non ha ancora un nome D-..., li chiede.
.PARAMETER Aggiorna      Uso interno: lo lancia Aggiorna-Docente.ps1 (aggiornamento automatico). Nessuna domanda, niente rinomina, rapporto o pulizia password.
.PARAMETER SenzaSalvaschermo Non imposta il salvaschermo standard.
.PARAMETER ConAccountDocente  Fase successiva: crea l'account Docente con accesso automatico e trasferisce i dati. Senza questo l'utente attuale resta com'e'.
.PARAMETER SenzaAccount   Non crea gli account AdminDocente/Docente e non imposta l'accesso automatico.
.PARAMETER SenzaTrasferimento Non copia i file e le app degli altri account nell'account Docente.
.PARAMETER SenzaSfondo   Non imposta lo sfondo uniforme (natura + istituto + classe).
.PARAMETER SenzaRiavvio  Alla fine NON riavvia il PC (di solito si riavvia da solo dopo 45 secondi: il nuovo nome vale dal riavvio).
.PARAMETER Completa      Solo per completare un'installazione parziale: installa soltanto la gestione remota (SSH) e l'aggiornamento automatico, poi il controllo finale. Non chiude programmi, non riavvia.
.PARAMETER SenzaOrdina   Non mette in ordine il desktop (Ordina-Desktop.ps1).
.PARAMETER SenzaAiuto    Non mette l'icona "Chiedi aiuto" sul desktop.
.PARAMETER SenzaMonitor  Non installa il controllo della rete (Monitor-Rete.ps1).
.PARAMETER Rinomina      Chiede di nuovo il nome (es. a settembre, quando cambiano le classi). Lo fa RINOMINA-DOCENTE.bat.
#>
[CmdletBinding()]
param(
    [switch]$Simula, [switch]$SenzaChrome, [switch]$SenzaOpenBoard,
    [switch]$SenzaVeyon, [switch]$SenzaSSH, [switch]$SoloRapporto,
    [string]$Nome, [ValidateSet('-1','0','1')][string]$Piano, [switch]$Rinomina, [switch]$SenzaMonitor, [switch]$SenzaAiuto, [switch]$SenzaOrdina, [switch]$Completa, [switch]$SenzaRiavvio, [switch]$SenzaSfondo, [switch]$SenzaSalvaschermo, [switch]$SenzaAccount, [switch]$ConAccountDocente, [switch]$SenzaTrasferimento, [switch]$Aggiorna
)

$ErrorActionPreference = 'Continue'
$Versione = '0.2'
$Firma = @('Installatore PC docenti - realizzato da Paride Porpora', 'Primo Istituto Comprensivo di Mercato San Severino')
function Show-Banner {
    Write-Host ''
    Write-Host '==============================================================' -ForegroundColor Cyan
    Write-Host ('  {0}  (v{1})' -f $Firma[0], $Versione) -ForegroundColor Cyan
    Write-Host ('  {0}' -f $Firma[1]) -ForegroundColor Cyan
    Write-Host '==============================================================' -ForegroundColor Cyan
}
# sulla penna: lo script sta in NON-TOCCARE e la cartella Report sta accanto a INSTALLA.bat
$RepDir = if ((Split-Path $PSScriptRoot -Leaf) -eq 'NON-TOCCARE') { Join-Path (Split-Path $PSScriptRoot -Parent) 'Report' } else { $PSScriptRoot }
. (Join-Path $PSScriptRoot 'Veyon-Comune.ps1')
$script:VSimula = [bool]$Simula

$OpenBoardVer  = '1.7.7'
$OpenBoardFile = 'OpenBoard_Installer_1.7.7.exe'
$OpenBoardUrl  = 'https://github.com/OpenBoard-org/OpenBoard/releases/download/v1.7.7/OpenBoard_Installer_1.7.7.exe'
$OpenBoardSha  = '0b3e703f5d2971ca2ce68bf7203428d74426d4eb7c1447c728f590b4efaafac9'
$BackupDoc     = 'C:\Backup-Docenti'
$PolDir        = $PSScriptRoot
if (-not (Test-Path -LiteralPath (Join-Path $PolDir 'ElencoProgrammi-da-rimuovere.txt'))) { $PolDir = Join-Path $PSScriptRoot '..' }
$IstitutoNome  = 'Istituto Comprensivo San Tommaso D''Aquino'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Serve eseguire come amministratore (usa INSTALLA-DOCENTE.bat).' -ForegroundColor Red; exit 1 }
if (-not $Simula -and -not (Test-Path $script:VBase)) { New-Item -ItemType Directory -Path $script:VBase -Force | Out-Null }

function Set-Pol([string]$path, [string]$name, [int]$value) {
    if ($Simula) { Write-VLog "[SIMULAZIONE] $path\$name = $value"; return }
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    New-ItemProperty -Path $path -Name $name -PropertyType DWord -Value $value -Force | Out-Null
}

# ---------------------------------------------------------------- 1. rapporto
function New-Rapporto {
    $os  = Get-CimInstance Win32_OperatingSystem
    $cs  = Get-CimInstance Win32_ComputerSystem
    $dsk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
    $L = New-Object System.Collections.Generic.List[string]
    $L.Add("Rapporto PC docente - $($env:COMPUTERNAME) - $(Get-Date -Format 'yyyy-MM-dd HH:mm') - script v$Versione")
    $L.Add("Modello: $($cs.Manufacturer) $($cs.Model)")
    $L.Add("Windows: $($os.Caption) $($os.Version) (installato il $($os.InstallDate.ToString('yyyy-MM-dd')))")
    $L.Add(("Disco C: {0:N0} GB liberi su {1:N0} GB" -f ($dsk.FreeSpace / 1GB), ($dsk.Size / 1GB)))
    $L.Add(("Memoria: {0:N1} GB" -f ($cs.TotalPhysicalMemory / 1GB)))
    $L.Add('')
    $L.Add('Rete (per le prenotazioni DHCP):')
    foreach ($a in (Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object Status -eq 'Up')) {
        $ip = (Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1).IPAddress
        $L.Add("  $($a.Name) ($($a.InterfaceDescription)) MAC $($a.MacAddress) IP $ip")
    }
    $ssid = (netsh wlan show interfaces 2>$null | Select-String '^\s+SSID\s+:\s+(.+)$' | Select-Object -First 1)
    if ($ssid) { $L.Add("  Wi-Fi: $($ssid.Matches[0].Groups[1].Value.Trim())") }
    $L.Add('')
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $L.Add("Defender: attivo=$($mp.AntivirusEnabled) tempo reale=$($mp.RealTimeProtectionEnabled) firme del $($mp.AntivirusSignatureLastUpdated.ToString('yyyy-MM-dd'))")
    } catch { $L.Add('Defender: non leggibile (altro antivirus?)') }
    $hf = Get-HotFix -ErrorAction SilentlyContinue | Sort-Object InstalledOn -Descending | Select-Object -First 1
    if ($hf) { $L.Add("Ultimo aggiornamento di Windows: $($hf.HotFixID) del $($hf.InstalledOn.ToString('yyyy-MM-dd'))") }
    $L.Add('')
    $L.Add('Utenti locali:')
    foreach ($u in (Get-LocalUser -ErrorAction SilentlyContinue)) { $L.Add("  $($u.Name) attivo=$($u.Enabled) ultimo accesso=$($u.LastLogon)") }
    $L.Add('')
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    $apps = @(Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -and -not $_.SystemComponent } |
              Sort-Object DisplayName -Unique)
    $L.Add("Programmi installati ($($apps.Count)):")
    foreach ($a in $apps) { $L.Add("  $($a.DisplayName) $($a.DisplayVersion)") }
    $pat = @()
    $lf = Join-Path $PolDir 'ElencoProgrammi-da-rimuovere.txt'
    if (Test-Path -LiteralPath $lf) {
        $pat = @(Get-Content -LiteralPath $lf | ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ })
    }
    $L.Add('')
    $L.Add('Programmi dell''elenco "da rimuovere" dei carrelli presenti qui (solo segnalati, NON rimossi):')
    foreach ($a in $apps) { foreach ($p in $pat) { if ($a.DisplayName -like $p) { $L.Add("  $($a.DisplayName)"); break } } }
    $L.Add('')
    $nChrome = 0
    foreach ($d in (Get-ChildItem 'C:\Users' -Directory -ErrorAction SilentlyContinue)) {
        $ud = Join-Path $d.FullName 'AppData\Local\Google\Chrome\User Data'
        if (Test-Path -LiteralPath $ud) {
            $prof = @(Get-ChildItem -LiteralPath $ud -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' })
            $withPw = @($prof | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'Login Data') })
            $L.Add("Chrome di $($d.Name): $($prof.Count) profili, $($withPw.Count) con archivio password")
            $nChrome += $prof.Count
        }
    }
    $out = Join-Path $RepDir ("Rapporto_{0}.txt" -f $env:COMPUTERNAME)
    if (-not $Simula) { New-Item -ItemType Directory -Path $RepDir -Force -ErrorAction SilentlyContinue | Out-Null }
    if ($Simula) { $out = Join-Path $env:TEMP ("Rapporto_{0}.txt" -f $env:COMPUTERNAME) }
    try { Set-Content -LiteralPath $out -Value $L -Encoding UTF8 } catch { $out = Join-Path $env:TEMP ("Rapporto_{0}.txt" -f $env:COMPUTERNAME); Set-Content -LiteralPath $out -Value $L -Encoding UTF8 }
    if (-not $Simula) { Copy-Item -LiteralPath $out -Destination (Join-Path $script:VBase 'Rapporto.txt') -Force -ErrorAction SilentlyContinue }
    Write-VLog "Rapporto scritto in $out"
}

# ---------------------------------------------------------------- 2. Chrome / Edge
function Set-PolStr([string]$path, [string]$name, [string]$value) {
    if ($Simula) { Write-VLog "[SIMULAZIONE] $path\$name = $value"; return }
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    New-ItemProperty -Path $path -Name $name -PropertyType String -Value $value -Force | Out-Null
}
function Remove-Pol([string]$path, [string]$name) {
    if ($Simula) { return }
    Remove-ItemProperty -Path $path -Name $name -ErrorAction SilentlyContinue
}
function Set-BrowserPolicies {
    # CHROME (dal 03/12/2026): ogni docente usa il PROPRIO profilo Chrome (selettore profili attivo, "Aggiungi persona" consentito)
    # con il proprio account Google: sincronizzazione, password, cronologia e segnalibri restano dentro quel profilo.
    # Chrome non cancella piu' nulla alla chiusura. Restano: Google come motore di ricerca e niente carte di credito salvate.
    $c = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
    Set-Pol $c 'DefaultSearchProviderEnabled' 1
    Set-PolStr $c 'DefaultSearchProviderName' 'Google'
    Set-PolStr $c 'DefaultSearchProviderKeyword' 'google.com'
    Set-PolStr $c 'DefaultSearchProviderSearchURL' 'https://www.google.com/search?q={searchTerms}'
    Set-PolStr $c 'DefaultSearchProviderSuggestURL' 'https://www.google.com/complete/search?output=chrome&q={searchTerms}'
    Set-Pol $c 'BrowserSignin' 1                       # accesso con account consentito (non forzato)
    Set-Pol $c 'BrowserAddPersonEnabled' 1             # ogni docente puo' aggiungere il proprio profilo
    Set-Pol $c 'BrowserGuestModeEnabled' 1
    Set-Pol $c 'AutofillCreditCardEnabled' 0           # carte di credito mai salvate su PC condivisi
    foreach ($n in 'SyncDisabled', 'PasswordManagerEnabled', 'PasswordLeakDetectionEnabled', 'AutofillAddressEnabled', 'ProfilePickerOnStartupAvailability', 'ForceBrowserSignin') { Remove-Pol $c $n }
    $lst = Join-Path $c 'ClearBrowsingDataOnExitList'
    if (-not $Simula -and (Test-Path $lst)) { Remove-Item -Path $lst -Recurse -Force -ErrorAction SilentlyContinue }
    Write-VLog 'Chrome: Google predefinito; profili separati per docente con sincronizzazione, password e cronologia nel proprio profilo (niente cancellazione alla chiusura)'
    # EDGE: restrittivo (non si usa in aula)
    $e = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
    Set-Pol $e 'PasswordManagerEnabled' 0
    Set-Pol $e 'AutofillCreditCardEnabled' 0
    Set-Pol $e 'AutofillAddressEnabled' 0
    Set-Pol $e 'BrowserSignin' 0
    Set-Pol $e 'SyncDisabled' 1
    Write-VLog 'Edge: password, compilazione automatica, account e sincronizzazione disattivati'
}

function Clear-SavedPasswords {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmm'
    foreach ($d in (Get-ChildItem 'C:\Users' -Directory -ErrorAction SilentlyContinue)) {
        foreach ($root in @('AppData\Local\Google\Chrome\User Data', 'AppData\Local\Microsoft\Edge\User Data')) {
            $ud = Join-Path $d.FullName $root
            if (-not (Test-Path -LiteralPath $ud)) { continue }
            foreach ($p in (Get-ChildItem -LiteralPath $ud -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' })) {
                foreach ($f in (Get-ChildItem -LiteralPath $p.FullName -File -Filter 'Login Data*' -ErrorAction SilentlyContinue)) {
                    $dest = Join-Path $BackupDoc ("Chrome-Password\{0}\{1}\{2}\{3}" -f $stamp, $d.Name, ($root -replace '[\\ ]', '_'), $p.Name)
                    if ($Simula) { Write-VLog "[SIMULAZIONE] salverei e toglierei $($f.FullName)"; continue }
                    try {
                        New-Item -ItemType Directory -Path $dest -Force | Out-Null
                        Copy-Item -LiteralPath $f.FullName -Destination $dest -Force -ErrorAction Stop
                        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                        Write-VLog "Archivio password tolto dal profilo $($d.Name)\$($p.Name) (copia in $dest)"
                    } catch { Write-VLog "Archivio password in uso, non toccato ($($f.FullName)): chiudere il browser e rilanciare" 'AVVISO' }
                }
            }
        }
    }
    if (-not $Simula -and (Test-Path $BackupDoc)) {
        & icacls.exe $BackupDoc /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
        Get-ChildItem (Join-Path $BackupDoc 'Chrome-Password') -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.CreationTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------------------------------------------------------------- 3. OpenBoard
function Install-OpenBoard {
    $exists = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
              Where-Object { $_.DisplayName -like 'OpenBoard*' } | Select-Object -First 1
    if ($exists) { Write-VLog "OpenBoard gia' installato ($($exists.DisplayVersion))"; return }
    if ($Simula) { Write-VLog "[SIMULAZIONE] installerei OpenBoard $OpenBoardVer"; return }
    $exe = Join-Path $PSScriptRoot ('Installer\' + $OpenBoardFile)
    if (-not (Test-Path -LiteralPath $exe)) {
        $exe = Join-Path $env:TEMP $OpenBoardFile
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Write-VLog "Scarico OpenBoard $OpenBoardVer (circa 200 MB)"
            Invoke-WebRequest -Uri $OpenBoardUrl -OutFile $exe -UseBasicParsing
        } catch { Write-VLog "Download di OpenBoard non riuscito: $($_.Exception.Message)" 'ERRORE'; return }
    }
    if ((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash -ine $OpenBoardSha) {
        Write-VLog 'Hash di OpenBoard NON valido: non lo installo' 'ERRORE'
        if ($exe -like "$env:TEMP*") { Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue }
        return
    }
    $p = Start-Process -FilePath $exe -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-' -Wait -PassThru
    Write-VLog "OpenBoard installato (codice $($p.ExitCode))"
}

# ---------------------------------------------------------------- 4. Veyon Master
function Install-VeyonMaster {
    $rete = Get-ReteVeyon $PSScriptRoot
    if (-not (Install-Veyon $PSScriptRoot $true)) { return }
    if ($Simula) { Write-VLog '[SIMULAZIONE] chiavi, configurazione del Master ed elenco dei carrelli'; return }

    # chiavi: la privata sta solo sulla pennina (Chiavi-Veyon) e sui PC docenti.
    # Anche con -Aggiorna le riallineo se la cartella Chiavi-Veyon e' accanto allo script (lancio dalla penna o dal Mac);
    # nell'aggiornamento automatico dal repository la privata non c'e': li' controllo solo che la pubblica coincida.
    $haChiavi = Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Chiavi-Veyon\docenti-privata.key')
    if ($Aggiorna -and -not $haChiavi) {
        $pubRif = Join-Path $PSScriptRoot 'veyon-docenti-pubblica.key'
        $pubQui = Join-Path $env:ProgramData 'Veyon\keys\public\docenti\key'
        if ((Test-Path -LiteralPath $pubRif) -and (Test-Path -LiteralPath $pubQui)) {
            if ((Get-FileHash -LiteralPath $pubRif -Algorithm SHA256).Hash -ine (Get-FileHash -LiteralPath $pubQui -Algorithm SHA256).Hash) {
                Write-VLog 'ATTENZIONE: la chiave Veyon di questo PC e'' diversa da quella dei carrelli: rilancia AGGIORNA dalla penna (o chiedi a Paride)' 'ERRORE'
            }
        }
    }
    if ((-not $Aggiorna) -or $haChiavi) {
        $kd = Join-Path $PSScriptRoot 'Chiavi-Veyon'
        $priv = Join-Path $kd 'docenti-privata.key'
        $pub  = Join-Path $kd 'docenti-pubblica.key'
        $k = $script:VeyonChiave
        if (Test-Path -LiteralPath $priv) {
            # la chiave della penna e' quella della scuola: sostituisce eventuali chiavi gia' presenti (altrimenti l'import fallisce)
        Invoke-VeyonCli authkeys delete "$k/private" | Out-Null
        Invoke-VeyonCli authkeys delete "$k/public" | Out-Null
        $r = Invoke-VeyonCli authkeys import "$k/private" $priv
            if ($r.Code -ne 0) { Write-VLog "Import della chiave privata non riuscito: $($r.Output)" 'ERRORE'; return }
            if (Test-Path -LiteralPath $pub) { Invoke-VeyonCli authkeys import "$k/public" $pub | Out-Null } else { Invoke-VeyonCli authkeys extract "$k/private" | Out-Null }
            Write-VLog 'Chiavi Veyon dei docenti allineate a quelle della scuola'
        } elseif ((Invoke-VeyonCli authkeys list).Output -notmatch "$k/private") {
            New-Item -ItemType Directory -Path $kd -Force | Out-Null
            $r = Invoke-VeyonCli authkeys create $k
            if ($r.Code -ne 0) { Write-VLog "Creazione delle chiavi non riuscita: $($r.Output)" 'ERRORE'; return }
            Write-VLog 'PRIMO PC: create le chiavi Veyon "docenti"'
        }
        if ((Invoke-VeyonCli authkeys list).Output -match "$k/private") {
            if (-not (Test-Path -LiteralPath $priv)) { Invoke-VeyonCli authkeys export "$k/private" $priv | Out-Null }
            if (-not (Test-Path -LiteralPath $pub))  { Invoke-VeyonCli authkeys export "$k/public"  $pub  | Out-Null }
            Copy-Item -LiteralPath $pub -Destination (Join-Path $PSScriptRoot 'veyon-docenti-pubblica.key') -Force -ErrorAction SilentlyContinue
            # la chiave privata puo' essere letta solo da amministratori e utenti locali di questo PC
            $grpUsers = (Get-LocalGroup -SID 'S-1-5-32-545').Name
            $r = Invoke-VeyonCli authkeys setaccessgroup "$k/private" $grpUsers
            if ($r.Code -ne 0) { Write-VLog "setaccessgroup: $($r.Output)" 'AVVISO' }
        } else { Write-VLog 'Chiave privata Veyon non disponibile: metto la cartella Chiavi-Veyon (dalla pennina del primo PC)' 'ERRORE'; return }

    }
    Set-VeyonConfig 'Authentication/Method' '1'
    Set-VeyonConfig 'Network/FirewallExceptionEnabled' '0'
    # il PC del docente non deve ricevere connessioni Veyon: Service fermo e disattivato
    Stop-Service VeyonService -ErrorAction SilentlyContinue
    Set-Service VeyonService -StartupType Disabled -ErrorAction SilentlyContinue
    Remove-VeyonFirewallRules

    # elenco dei PC dei carrelli (indirizzi reali da Carrelli-IP.txt se c'e', altrimenti lo schema di Rete-Veyon.txt)
    $n = New-ElencoVeyon $PSScriptRoot
    if ($n -lt 0) { Write-VLog "Carrelli-IP.txt non disponibile: elenco dei carrelli del Master lasciato com'era" 'AVVISO' }
    else { Write-VLog "Veyon Master pronto: chiave '$($script:VeyonChiave)', $n PC dei carrelli in elenco" }
}

# LAN sempre prima del Wi-Fi; Wi-Fi di classe automatico, le altre reti salvate non si collegano da sole
function Set-ReteClasse {
    $wifi = (Get-ReteVeyon $PSScriptRoot).WifiClasse
    try {
        foreach ($a in (Get-NetAdapter -Physical -ErrorAction SilentlyContinue)) {
            $isWifi = ($a.PhysicalMediaType -match '802\.11|Native') -or ($a.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11')
            $metric = if ($isWifi) { 50 } else { 10 }
            Set-NetIPInterface -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -AutomaticMetric Disabled -InterfaceMetric $metric -ErrorAction SilentlyContinue
        }
        $wcm = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WcmSvc\GroupPolicy'
        if (-not (Test-Path $wcm)) { New-Item -Path $wcm -Force | Out-Null }
        New-ItemProperty -Path $wcm -Name 'fMinimizeConnections' -PropertyType DWord -Value 1 -Force | Out-Null
        Write-VLog 'Rete: cavo LAN con precedenza sul Wi-Fi (metrica 10 contro 50)'
    } catch { Write-VLog "Priorita' LAN non impostata: $($_.Exception.Message)" 'AVVISO' }
    $px = Join-Path $PSScriptRoot 'Impostazioni-Wifi-Docenti.xml'
    if (Test-Path -LiteralPath $px) {
        & netsh wlan add profile filename="$px" user=all 2>&1 | Out-Null
        Write-VLog 'Wi-Fi: profilo importato da Impostazioni-Wifi-Docenti.xml'
    }
    $trovato = $false
    foreach ($l in (netsh wlan show profiles 2>$null)) {
        if ($l -match '(?i)profil' -and $l -match ':\s*(.+?)\s*$') {
            $n = $Matches[1]
            if ($n -ieq $wifi) { & netsh wlan set profileparameter name="$n" connectionmode=auto | Out-Null; $trovato = $true; Write-VLog "Wi-Fi: '$n' in connessione automatica" }
            else { & netsh wlan set profileparameter name="$n" connectionmode=manual | Out-Null; Write-VLog "Wi-Fi: '$n' non si collega piu' da sola" }
        }
    }
    if (-not $trovato) { Write-VLog "Wi-Fi: la rete '$wifi' non e' salvata su questo PC. Collegarsi UNA volta a mano (la password non e' nello script)." 'AVVISO' }
}

# ---------------------------------------------------------------- 5. Windows Update / Wi-Fi
function Set-UpdateAndWifi {
    $wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
    Set-Pol $wu 'NoAutoUpdate' 0
    Set-Pol $wu 'AUOptions' 4
    Set-Pol $wu 'NoAutoRebootWithLoggedOnUsers' 1
    Set-Pol 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'ActiveHoursStart' 7
    Set-Pol 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'ActiveHoursEnd' 19
    Write-VLog 'Windows Update automatico (ore attive 7-19, niente riavvio con utente connesso)'
    if ($Simula) { Write-VLog "[SIMULAZIONE] LAN prioritaria, Wi-Fi solo '$((Get-ReteVeyon $PSScriptRoot).WifiClasse)'"; return }
    Set-ReteClasse
    & UsoClient.exe StartScan 2>$null
}

# ---------------------------------------------------------------- nome del PC: D-P<piano>-<classe>
function Set-NomePC {
    $attuale = $env:COMPUTERNAME
    $script:NomeFinale = $attuale
    $pian = $Piano
    if (-not $Nome -and -not $Rinomina -and $attuale -like 'D-*') {
        if ($Aggiorna -or $Simula) { return }
        $c = Read-Host "Il PC si chiama gia' $attuale. Vuoi cambiare piano/classe? (S = si, Invio = no)"
        if ($c -notmatch '^[sS]') { return }
    }
    if (-not $Nome) {
        if ($Simula) { Write-VLog "[SIMULAZIONE] chiederei piano e classe (oggi: $attuale)"; return }
        Write-Host ''
        Write-Host "Nome attuale del PC: $attuale" -ForegroundColor Cyan
        do {
            $pian = (Read-Host 'Piano: -1, 0 oppure 1 (Invio = lascia il nome com''e'')').Trim()
            if (-not $pian) { Write-VLog "Nome non cambiato ($attuale)"; return }
            if ($pian -notin '-1', '0', '1') { Write-Host 'Scrivi solo -1, 0 oppure 1.' -ForegroundColor Yellow }
        } until ($pian -in '-1', '0', '1')
        $Piano = $pian
        do {
            $Nome = (Read-Host 'Classe (es. 2A, massimo 8 lettere o numeri)').Trim()
            $okc = ($Nome -match '^[A-Za-z0-9]{1,8}$')
            if (-not $okc) { Write-Host 'Scrivi solo lettere e numeri, senza spazi (es. 2A).' -ForegroundColor Yellow }
        } until ($okc)
    }
    if ($Piano -notin '-1', '0', '1') { Write-VLog "Piano '$Piano' non valido: usare -1, 0 o 1" 'AVVISO'; return }
    $pi = $Piano
    $cl = (($Nome.ToUpper()) -replace '[^A-Z0-9]', '')
    if (-not $pi -or -not $cl) { Write-VLog "Nome non cambiato ($attuale): servono piano e classe"; return }
    if ($cl.Length -gt 8) { $cl = $cl.Substring(0, 8) }
    $nuovo = "D-P$pi-$cl"
    $script:NomeFinale = $nuovo
    if ($nuovo -ieq $attuale) { return }
    if ($Simula) { Write-VLog "[SIMULAZIONE] rinominerei $attuale in $nuovo"; return }
    try { Rename-Computer -NewName $nuovo -Force -ErrorAction Stop; Write-VLog "PC rinominato $attuale -> $nuovo (vale dal prossimo riavvio)" }
    catch { Write-VLog "Rinomina non riuscita: $($_.Exception.Message)" 'AVVISO' }
}

# applica un blocco di impostazioni a TUTTI i profili utente (connessi, non connessi e profilo Default)
function Invoke-PerUtente([scriptblock]$apply) {
    $n = 0
    foreach ($h in (Get-ChildItem Registry::HKEY_USERS -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' })) {
        & $apply ('Registry::HKEY_USERS\' + $h.PSChildName); $n++
    }
    foreach ($d in (Get-ChildItem 'C:\Users' -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($d.Name -in 'Public', 'All Users', 'Default User') { continue }
        $f = Join-Path $d.FullName 'NTUSER.DAT'
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $loaded = $false
        foreach ($p in (Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | Where-Object { $_.LocalPath -eq $d.FullName -and $_.Loaded })) { $loaded = $true }
        if ($loaded) { continue }
        & reg.exe load 'HKU\DocTmp' $f 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            & $apply 'Registry::HKEY_USERS\DocTmp'; $n++
            [gc]::Collect(); Start-Sleep -Milliseconds 300
            & reg.exe unload 'HKU\DocTmp' 2>&1 | Out-Null
        }
    }
    return $n
}

# icone del desktop: disposizione automatica (si riordinano da sole, per nome) uguale per tutti.
# FFlags = 0x40200225 (disposizione automatica + allinea alla griglia); il layout salvato viene azzerato.
function Set-IconeDesktop {
    if ($Simula) { Write-VLog '[SIMULAZIONE] icone del desktop con disposizione automatica per nome'; return }
    $n = Invoke-PerUtente {
        param($root)
        $k = Join-Path $root 'Software\Microsoft\Windows\Shell\Bags\1\Desktop'
        New-Item -Path $k -Force | Out-Null
        New-ItemProperty -Path $k -Name 'FFlags' -PropertyType DWord -Value 1075839525 -Force | Out-Null
        Remove-ItemProperty -Path $k -Name 'IconLayouts' -ErrorAction SilentlyContinue
        # le icone non si spostano: Explorer non salva piu' la disposizione che l'utente cambia (a ogni accesso tornano in ordine)
        $ex = Join-Path $root 'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
        New-Item -Path $ex -Force | Out-Null
        New-ItemProperty -Path $ex -Name 'NoSaveSettings' -PropertyType DWord -Value 1 -Force | Out-Null
    }
    Write-VLog "Icone del desktop: disposizione automatica per nome in $n profili (si vede al prossimo accesso)"
}

# ---------------------------------------------------------------- sfondo uniforme
function Set-SfondoClasse {
    $nome = $script:NomeFinale
    if (-not $nome) { $nome = $env:COMPUTERNAME }
    $classe = ''; $piano = ''
    if ($nome -match '^D-P(-?\d)-(.+)$') { $piano = $Matches[1]; $classe = $Matches[2] }
    if ($Simula) { Write-VLog "[SIMULAZIONE] sfondo di natura con '$IstitutoNome' e la classe '$classe'"; return }
    try {
        Add-Type -AssemblyName System.Drawing
        $src = $null
        foreach ($c in (Join-Path $PSScriptRoot 'Sfondi\classe.jpg'), (Join-Path $PSScriptRoot '..\Sfondi\classe.jpg'),
                       'C:\Windows\Web\Wallpaper\ThemeC\img29.jpg', 'C:\Windows\Web\Wallpaper\Windows\img0.jpg') {
            if (Test-Path -LiteralPath $c) { $src = $c; break }
        }
        $w = 1920; $h = 1080
        $bmp = New-Object System.Drawing.Bitmap $w, $h
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $g.TextRenderingHint = 'AntiAliasGridFit'
        if ($src) {
            $img = [System.Drawing.Image]::FromFile($src)
            $sc = [math]::Max($w / $img.Width, $h / $img.Height)
            $dw = [int]($img.Width * $sc); $dh = [int]($img.Height * $sc)
            $g.DrawImage($img, [int](($w - $dw) / 2), [int](($h - $dh) / 2), $dw, $dh)
            $img.Dispose()
        } else {
            $rect = New-Object System.Drawing.Rectangle 0, 0, $w, $h
            $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, [System.Drawing.Color]::FromArgb(255, 16, 42, 96), [System.Drawing.Color]::FromArgb(255, 40, 100, 170), [single]45)
            $g.FillRectangle($br, $rect)
        }
        $f1 = New-Object System.Drawing.Font('Segoe UI', 34, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $f2 = New-Object System.Drawing.Font('Segoe UI', 96, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $t2 = ''
        if ($classe) { $t2 = "Classe $classe" } else { $t2 = $nome }
        $s1 = $g.MeasureString($IstitutoNome, $f1); $s2 = $g.MeasureString($t2, $f2)
        $bw = [math]::Max($s1.Width, $s2.Width) + 70
        $bh = $s1.Height + $s2.Height + 40
        $bx = $w - $bw - 40; $by = 40
        $g.FillRectangle((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(140, 10, 20, 40))), [single]$bx, [single]$by, [single]$bw, [single]$bh)
        $y = $by + 14
        $g.DrawString($IstitutoNome, $f1, [System.Drawing.Brushes]::White, [single]($bx + 35), [single]$y); $y += $s1.Height
        $g.DrawString($t2, $f2, [System.Drawing.Brushes]::White, [single]($bx + 35), [single]$y)
        $dest = Join-Path $script:VBase 'sfondo-classe.png'
        $bmp.Save($dest, [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
        # uguale per tutti gli utenti del PC
        $pol = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
        New-ItemProperty -Path $pol -Name 'Wallpaper' -PropertyType String -Value $dest -Force | Out-Null
        New-ItemProperty -Path $pol -Name 'WallpaperStyle' -PropertyType String -Value '4' -Force | Out-Null
        # ATTENZIONE: nel criterio (Policies\System) il riempimento e' 4 (0 centrato, 1 affiancato, 2 stira, 3 adatta, 4 riempie, 5 estende); in Control Panel\Desktop e' 10. Con 10 nel criterio lo sfondo risultava centrato.
        # l'impostazione di sfondo e' un criterio PER UTENTE: va scritta in ogni profilo, altrimenti ognuno tiene il suo sfondo
        $np = Invoke-PerUtente {
            param($root)
            $ps = Join-Path $root 'Software\Microsoft\Windows\CurrentVersion\Policies\System'
            New-Item -Path $ps -Force | Out-Null
            New-ItemProperty -Path $ps -Name 'Wallpaper' -PropertyType String -Value $dest -Force | Out-Null
            New-ItemProperty -Path $ps -Name 'WallpaperStyle' -PropertyType String -Value '4' -Force | Out-Null
            $ad = Join-Path $root 'Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop'
            New-Item -Path $ad -Force | Out-Null
            New-ItemProperty -Path $ad -Name 'NoChangingWallPaper' -PropertyType DWord -Value 1 -Force | Out-Null
            $cd = Join-Path $root 'Control Panel\Desktop'
            if (Test-Path $cd) {
                New-ItemProperty -Path $cd -Name 'Wallpaper' -PropertyType String -Value $dest -Force | Out-Null
                New-ItemProperty -Path $cd -Name 'WallpaperStyle' -PropertyType String -Value '10' -Force | Out-Null
            }
        }
        Write-VLog "Sfondo bloccato (non modificabile) in $np profili e nel profilo Default; si vede al prossimo accesso di ogni utente"
        & rundll32.exe user32.dll, UpdatePerUserSystemParameters 1, True
        Write-VLog "Sfondo impostato: natura con '$IstitutoNome' e $t2 (immagine: $(if ($src) { Split-Path $src -Leaf } else { 'sfumatura' }))"
    } catch { Write-VLog "Sfondo non impostato: $($_.Exception.Message)" 'AVVISO' }
}

# ---------------------------------------------------------------- controllo della rete
function Install-MonitorRete {
    $m = Join-Path $PSScriptRoot 'Monitor-Rete.ps1'
    if (-not (Test-Path -LiteralPath $m)) { Write-VLog 'Manca Monitor-Rete.ps1: controllo della rete non installato' 'AVVISO'; return }
    if ($Simula) { Write-VLog '[SIMULAZIONE] installerei il controllo della rete (campione ogni 5 minuti, prova di velocita'' 3 volte al giorno)'; return }
    & $m -Installa
}

# ---------------------------------------------------------------- icona "Chiedi aiuto"
function Install-ChiediAiuto {
    if ($Simula) { Write-VLog '[SIMULAZIONE] metterei l''icona "Chiedi aiuto" sul desktop di tutti'; return }
    $src = Join-Path $PSScriptRoot 'Chiedi-Aiuto.ps1'
    if (-not (Test-Path -LiteralPath $src)) { Write-VLog 'Manca Chiedi-Aiuto.ps1' 'AVVISO'; return }
    $rich = Join-Path $script:VBase 'richieste'
    New-Item -ItemType Directory -Path $rich -Force | Out-Null
    & icacls.exe $rich /grant '*S-1-5-32-545:(OI)(CI)M' | Out-Null     # gli utenti possono scrivere le richieste
    Copy-Item -LiteralPath $src -Destination $script:VBase -Force
    foreach ($x in 'Gestisci-App.ps1', 'Inventario-PC.ps1', 'ElencoProgrammi-da-rimuovere.txt') {
        $xs = Join-Path $PSScriptRoot $x
        if (-not (Test-Path -LiteralPath $xs)) { $xs = Join-Path $PolDir $x }
        if (Test-Path -LiteralPath $xs) { Copy-Item -LiteralPath $xs -Destination $script:VBase -Force }
    }
    $sup = Join-Path $PSScriptRoot 'Supporto.txt'
    if (Test-Path -LiteralPath $sup) { Copy-Item -LiteralPath $sup -Destination $script:VBase -Force }
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut('C:\Users\Public\Desktop\Chiedi aiuto.lnk')
    $lnk.TargetPath = 'powershell.exe'
    $lnk.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + (Join-Path $script:VBase 'Chiedi-Aiuto.ps1') + '"'
    $lnk.IconLocation = 'shell32.dll,23'
    $lnk.Description = 'Segnala un problema all''amministratore'
    $lnk.Save()
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:VBase 'Gestisci-App.ps1') -Elenco | Out-Null
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:VBase 'Inventario-PC.ps1') | Out-Null
    Write-VLog 'Icona "Chiedi aiuto" creata sul desktop (tutti gli utenti)'
}

# ---------------------------------------------------------------- salvaschermo standard
# Criterio per utente (non c'e' un criterio di macchina): scritto in tutti i profili esistenti e nel profilo Default.
function Set-SalvaschermoStandard {
    $min = [int](Get-ReteVeyon $PSScriptRoot).ScreensaverMinuti
    if ($Simula) { Write-VLog "[SIMULAZIONE] salvaschermo standard (vuoto) dopo $min minuti per tutti gli utenti"; return }
    $sub = 'Software\Policies\Microsoft\Windows\Control Panel\Desktop'
    $apply = {
        param($root)
        $k = Join-Path $root $sub
        if ($min -le 0) {
            Remove-Item -Path $k -Recurse -Force -ErrorAction SilentlyContinue
            return
        }
        New-Item -Path $k -Force | Out-Null
        New-ItemProperty -Path $k -Name 'ScreenSaveActive' -PropertyType String -Value '1' -Force | Out-Null
        New-ItemProperty -Path $k -Name 'ScreenSaveTimeOut' -PropertyType String -Value ([string]($min * 60)) -Force | Out-Null
        New-ItemProperty -Path $k -Name 'SCRNSAVE.EXE' -PropertyType String -Value 'C:\Windows\System32\scrnsave.scr' -Force | Out-Null
        New-ItemProperty -Path $k -Name 'ScreenSaverIsSecure' -PropertyType String -Value '0' -Force | Out-Null
    }
    $n = 0
    try {
        # utenti con il profilo gia' caricato (connessi ora)
        foreach ($h in (Get-ChildItem Registry::HKEY_USERS -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' })) {
            & $apply ('Registry::HKEY_USERS\' + $h.PSChildName); $n++
        }
        # profili non caricati + Default
        $dat = New-Object System.Collections.Generic.List[string]
        foreach ($d in (Get-ChildItem 'C:\Users' -Directory -Force -ErrorAction SilentlyContinue)) {
            if ($d.Name -in 'Public', 'All Users', 'Default User') { continue }
            $f = Join-Path $d.FullName 'NTUSER.DAT'
            if (Test-Path -LiteralPath $f) { $dat.Add($f) }
        }
        foreach ($f in $dat) {
            $loaded = $false
            foreach ($h in (Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | Where-Object { $_.LocalPath -eq (Split-Path $f) -and $_.Loaded })) { $loaded = $true }
            if ($loaded) { continue }
            & reg.exe load 'HKU\DocScr' $f 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                & $apply 'Registry::HKEY_USERS\DocScr'; $n++
                [gc]::Collect(); Start-Sleep -Milliseconds 300
                & reg.exe unload 'HKU\DocScr' 2>&1 | Out-Null
            }
        }
        Write-VLog "Salvaschermo standard (vuoto, $min min) impostato in $n profili e nel profilo Default"
    } catch { Write-VLog "Salvaschermo non impostato: $($_.Exception.Message)" 'AVVISO' }
}

# ---------------------------------------------------------------- account e accesso automatico
# AdminDocente = amministratore (password in Impostazioni-docenti.txt); Docente = utente standard con accesso automatico.
# Gli altri account del PC restano com'erano (non vengono toccati ne' disattivati).
function Get-ImpostazioniDocenti {
    $h = @{}
    $f = Join-Path $PSScriptRoot 'Impostazioni-docenti.txt'
    if (Test-Path -LiteralPath $f) {
        foreach ($l in (Get-Content -LiteralPath $f)) {
            $t = ($l -replace '^\s*#.*$', '').Trim()
            if ($t -match '^([A-Za-z]+)\s*=\s*(.+)$') { $h[$Matches[1]] = $Matches[2].Trim() }
        }
    }
    return $h
}
function Set-AccountDocente {
    $imp = Get-ImpostazioniDocenti
    if (-not $imp['AdminPassword'] -or ($ConAccountDocente -and -not $imp['DocentePassword'])) { Write-VLog 'Mancano le password in Impostazioni-docenti.txt: account e accesso automatico non impostati' 'ERRORE'; return }
    if ($Simula) { Write-VLog $(if ($ConAccountDocente) { '[SIMULAZIONE] creerei AdminDocente e Docente con accesso automatico' } else { '[SIMULAZIONE] creerei solo AdminDocente (amministratore); l''utente attuale resta com''e''' }); return }
    try {
        $grpAdmin = (Get-LocalGroup -SID 'S-1-5-32-544').Name
        $grpUsers = (Get-LocalGroup -SID 'S-1-5-32-545').Name
        $secA = ConvertTo-SecureString $imp['AdminPassword'] -AsPlainText -Force
        if (Get-LocalUser -Name 'AdminDocente' -ErrorAction SilentlyContinue) { Set-LocalUser -Name 'AdminDocente' -Password $secA -PasswordNeverExpires $true; Enable-LocalUser -Name 'AdminDocente' }
        else { New-LocalUser -Name 'AdminDocente' -Password $secA -PasswordNeverExpires -FullName 'Amministratore PC' -Description 'Amministratore dei PC della scuola' | Out-Null }
        Add-LocalGroupMember -Group $grpAdmin -Member 'AdminDocente' -ErrorAction SilentlyContinue
        if (-not $ConAccountDocente) {
            Write-VLog "Account: AdminDocente (amministratore) pronto. L'utente attuale e l'accesso restano come sono (nessun account Docente per ora)."
            return
        }
        $secD = ConvertTo-SecureString $imp['DocentePassword'] -AsPlainText -Force
        if (Get-LocalUser -Name 'Docente' -ErrorAction SilentlyContinue) { Set-LocalUser -Name 'Docente' -Password $secD -PasswordNeverExpires $true; Enable-LocalUser -Name 'Docente' }
        else { New-LocalUser -Name 'Docente' -Password $secD -PasswordNeverExpires -FullName 'Docente' -Description 'Account del PC di aula' | Out-Null }
        Add-LocalGroupMember -Group $grpUsers -Member 'Docente' -ErrorAction SilentlyContinue
        Remove-LocalGroupMember -Group $grpAdmin -Member 'Docente' -ErrorAction SilentlyContinue
        $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
        New-ItemProperty -Path $wl -Name 'AutoAdminLogon' -PropertyType String -Value '1' -Force | Out-Null
        New-ItemProperty -Path $wl -Name 'DefaultUserName' -PropertyType String -Value 'Docente' -Force | Out-Null
        New-ItemProperty -Path $wl -Name 'DefaultDomainName' -PropertyType String -Value $env:COMPUTERNAME -Force | Out-Null
        New-ItemProperty -Path $wl -Name 'DefaultPassword' -PropertyType String -Value $imp['DocentePassword'] -Force | Out-Null
        Remove-ItemProperty -Path $wl -Name 'AutoLogonCount' -ErrorAction SilentlyContinue
        Write-VLog "Account: AdminDocente (amministratore) e Docente (standard, accesso automatico) pronti. Gli altri account restano ma non compaiono piu' da soli all'accensione."
    } catch { Write-VLog "Account non impostati: $($_.Exception.Message)" 'ERRORE' }
}

# ---------------------------------------------------------------- trasferimento dei dati degli altri account nell'account Docente
# COPIA (gli originali restano dove sono): Desktop (anche quello sotto OneDrive), Documenti, Immagini, Video, Musica, Download,
# segnalibri di Chrome e le app installate "solo per quell'utente" (AppData\Local\Programs), poi corregge i collegamenti.
# Un solo account di origine: i file vanno direttamente sul Desktop/Documenti di Docente. Piu' account: una cartella per account.
function Copy-DatiVersoDocente {
    $rep = New-Object System.Collections.Generic.List[string]
    $rep.Add("Trasferimento verso l'account Docente - $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
    $skip = 'Public', 'Default', 'Default User', 'All Users', 'Docente', 'AdminDocente', 'Studente', 'defaultuser0', 'WsiAccount'
    $origini = @(Get-ChildItem 'C:\Users' -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
        $skip -notcontains $_.Name -and $_.Name -notlike 'Docente.*' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'NTUSER.DAT')) })
    if ($origini.Count -eq 0) { Write-VLog 'Trasferimento: nessun altro account con dati da copiare'; return }
    if ($Simula) { Write-VLog "[SIMULAZIONE] copierei desktop, documenti, app e segnalibri di: $(($origini | ForEach-Object Name) -join ', ') nell'account Docente"; return }
    $du = Get-LocalUser -Name 'Docente' -ErrorAction SilentlyContinue
    if (-not $du) { Write-VLog 'Trasferimento: account Docente assente' 'AVVISO'; return }
    $dest = Join-Path 'C:\Users' 'Docente'
    if (-not (Test-Path -LiteralPath $dest)) {
        try {
            Add-Type -Namespace Docente -Name Profilo -MemberDefinition @'
[DllImport("userenv.dll", CharSet=CharSet.Unicode)]
public static extern int CreateProfile(string pszUserSid, string pszUserName, System.Text.StringBuilder pszProfilePath, uint cchProfilePath);
'@ -ErrorAction Stop
            $sb = New-Object System.Text.StringBuilder 260
            [void][Docente.Profilo]::CreateProfile($du.SID.Value, 'Docente', $sb, 260)
            if ($sb.Length -gt 0) { $dest = $sb.ToString() }
        } catch { Write-VLog "Profilo Docente non creato ora: $($_.Exception.Message)" 'AVVISO' }
    }
    if (-not (Test-Path -LiteralPath $dest)) {
        Write-VLog "Profilo di Docente non disponibile: il trasferimento si fara' rilanciando INSTALLA dopo il primo accesso di Docente" 'AVVISO'
        return
    }
    $multi = ($origini.Count -gt 1)
    $cartelle = @(@{ N = 'Desktop'; D = 'Desktop' }, @{ N = 'Documents'; D = 'Documents' }, @{ N = 'Pictures'; D = 'Pictures' },
                  @{ N = 'Videos'; D = 'Videos' }, @{ N = 'Music'; D = 'Music' }, @{ N = 'Downloads'; D = 'Downloads' })
    foreach ($o in $origini) {
        $rep.Add(''); $rep.Add("== Da: $($o.Name)")
        foreach ($c in $cartelle) {
            $srcs = @((Join-Path $o.FullName $c.N)) + @(Get-ChildItem $o.FullName -Directory -Force -Filter 'OneDrive*' -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName $c.N })
            foreach ($src in $srcs) {
                if (-not (Test-Path -LiteralPath $src)) { continue }
                $n = @(Get-ChildItem -LiteralPath $src -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' }).Count
                if ($n -eq 0) { continue }
                $dst = Join-Path $dest $c.D
                if ($multi) { $dst = Join-Path $dst ("Da " + $o.Name) }
                New-Item -ItemType Directory -Path $dst -Force | Out-Null
                & robocopy.exe $src $dst /E /XO /R:1 /W:1 /XF desktop.ini /NFL /NDL /NJH /NJS /NP | Out-Null
                $rep.Add("  $($c.N): $n elementi copiati in $dst")
            }
        }
        # segnalibri di Chrome (solo se Docente non ne ha ancora)
        $bm = Join-Path $o.FullName 'AppData\Local\Google\Chrome\User Data\Default\Bookmarks'
        $bmd = Join-Path $dest 'AppData\Local\Google\Chrome\User Data\Default'
        if ((Test-Path -LiteralPath $bm) -and -not $multi -and -not (Test-Path -LiteralPath (Join-Path $bmd 'Bookmarks'))) {
            New-Item -ItemType Directory -Path $bmd -Force | Out-Null
            Copy-Item -LiteralPath $bm -Destination $bmd -Force
            $rep.Add('  Segnalibri di Chrome copiati')
        }
        # app installate solo per quell'utente
        $prog = Join-Path $o.FullName 'AppData\Local\Programs'
        if (Test-Path -LiteralPath $prog) {
            foreach ($a in (Get-ChildItem -LiteralPath $prog -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'Common' -and $_.Name -notlike 'Microsoft*' })) {
                $d2 = Join-Path $dest ('AppData\Local\Programs\' + $a.Name)
                if (-not (Test-Path -LiteralPath $d2)) {
                    & robocopy.exe $a.FullName $d2 /E /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
                    $rep.Add("  App copiata: $($a.Name) (da verificare che parta; se no, va reinstallata per tutti)")
                }
            }
        }
        $store = @(Get-AppxPackage -User $o.Name -ErrorAction SilentlyContinue | Where-Object { -not $_.IsFramework -and -not $_.NonRemovable -and $_.SignatureKind -eq 'Store' } | ForEach-Object Name)
        if ($store.Count -gt 0) { $rep.Add("  App di Microsoft Store dell'utente (non trasferibili, da reinstallare se servono): " + ($store -join ', ')) }
    }
    # collegamenti copiati che puntano al vecchio profilo: ora puntano al profilo di Docente
    try {
        $ws = New-Object -ComObject WScript.Shell
        $fix = 0
        foreach ($l in (Get-ChildItem -LiteralPath (Join-Path $dest 'Desktop') -Recurse -Filter '*.lnk' -Force -ErrorAction SilentlyContinue)) {
            $lk = $ws.CreateShortcut($l.FullName)
            foreach ($o in $origini) {
                $old = 'C:\Users\' + $o.Name + '\'
                if ($lk.TargetPath -like "$old*") { $lk.TargetPath = 'C:\Users\Docente\' + $lk.TargetPath.Substring($old.Length); if ($lk.WorkingDirectory -like "$old*") { $lk.WorkingDirectory = 'C:\Users\Docente\' + $lk.WorkingDirectory.Substring($old.Length) }; $lk.Save(); $fix++ ; break }
            }
        }
        if ($fix -gt 0) { $rep.Add("Collegamenti corretti: $fix") }
    } catch { }
    # i file copiati devono appartenere a Docente
    & icacls.exe $dest /setowner Docente /T /C /Q 2>&1 | Out-Null
    & icacls.exe $dest /grant 'Docente:(OI)(CI)F' /T /C /Q 2>&1 | Out-Null
    $rep.Add(''); $rep.Add("Gli originali NON sono stati cancellati: restano negli account di origine.")
    try { New-Item -ItemType Directory -Path $RepDir -Force -ErrorAction Stop | Out-Null; Set-Content -LiteralPath (Join-Path $RepDir ("Trasferimento_{0}.txt" -f $env:COMPUTERNAME)) -Value $rep -Encoding UTF8 } catch { }
    Set-Content -LiteralPath (Join-Path $script:VBase 'trasferimento.txt') -Value $rep -Encoding UTF8 -ErrorAction SilentlyContinue
    Write-VLog "Trasferimento verso Docente completato (resoconto: Report\Trasferimento_$($env:COMPUTERNAME).txt)"
}

# desktop in ordine: i file non essenziali vanno in "File trovati sul desktop" (spostati, mai cancellati)
function Install-OrdinaDesktop {
    $src = Join-Path $PSScriptRoot 'Ordina-Desktop.ps1'
    if ($Simula) { & $src -Simula -Giorni 0 | Out-Null; Write-VLog '[SIMULAZIONE] desktop: elenco sopra, attivita'' di riordino all''avvio'; return }
    if (-not (Test-Path -LiteralPath $src)) { Write-VLog 'Manca Ordina-Desktop.ps1: desktop non riordinato' 'AVVISO'; return }
    Copy-Item -LiteralPath $src -Destination $script:VBase -Force
    $dl = Join-Path $PSScriptRoot 'Discipline.txt'
    if (Test-Path -LiteralPath $dl) { Copy-Item -LiteralPath $dl -Destination $script:VBase -Force }
    $ora = (Get-ReteVeyon $PSScriptRoot).OrdinaOra
    $ps = Join-Path $script:VBase 'Ordina-Desktop.ps1'
    # nelle installazioni il desktop si riordina subito; negli aggiornamenti automatici no (a meta' lezione i file non spariscono): lo fa l'attivita' all'avvio e all'ora stabilita
    if (-not $Aggiorna) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps -Giorni 0 | Out-Null }
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Giorni 0' -f $ps)
    $t1 = New-ScheduledTaskTrigger -AtStartup; $t1.Delay = 'PT2M'
    $trigger = @($t1)
    if ($ora -match '^\d{1,2}:\d{2}$') { $trigger += (New-ScheduledTaskTrigger -Daily -At $ora) }
    $prn = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
    Register-ScheduledTask -TaskName 'Docente-Ordina' -Action $act -Trigger $trigger -Principal $prn -Settings $set -Force | Out-Null
    Write-VLog ("Desktop in ordine ora, all'avvio" + $(if ($ora -match '^\d{1,2}:\d{2}$') { " e ogni giorno alle $ora" } else { '' }) + " (cartella 'File trovati sul desktop')")
}

# ---------------------------------------------------------------- GeoGebra, barra "quick launch", aggiornamento automatico
function Install-GeoGebraDocente {
    $sm = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
    if (Get-ChildItem -LiteralPath $sm -Recurse -Filter 'GeoGebra*.lnk' -ErrorAction SilentlyContinue | Select-Object -First 1) { Write-VLog "GeoGebra gia' presente"; return }
    $zip = $null
    foreach ($d in (Join-Path $PSScriptRoot 'Installer'), (Join-Path $PSScriptRoot '..\Installer')) {
        $zip = Get-ChildItem -LiteralPath $d -Filter 'GeoGebra*.zip' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($zip) { break }
    }
    if (-not $zip) { Write-VLog 'GeoGebra non installato: manca GeoGebra*.zip nella cartella Installer' 'AVVISO'; return }
    if ($Simula) { Write-VLog "[SIMULAZIONE] installerei GeoGebra da $($zip.Name)"; return }
    try {
        $dest = Join-Path $env:ProgramFiles 'GeoGebra Classic 6'
        if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force -ErrorAction SilentlyContinue }
        Expand-Archive -LiteralPath $zip.FullName -DestinationPath $dest -Force
        $exe = Get-ChildItem -LiteralPath $dest -Recurse -Filter 'GeoGebra*.exe' -ErrorAction SilentlyContinue | Sort-Object Length -Descending | Select-Object -First 1
        if (-not $exe) { Write-VLog 'GeoGebra: programma non trovato nello zip' 'AVVISO'; return }
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut((Join-Path $sm 'GeoGebra Classic 6.lnk'))
        $lnk.TargetPath = $exe.FullName; $lnk.WorkingDirectory = $exe.DirectoryName; $lnk.Save()
        Write-VLog "GeoGebra installato in $($exe.DirectoryName)"
    } catch { Write-VLog "GeoGebra non installato: $($_.Exception.Message)" 'AVVISO' }
}

# Office (Microsoft 365 "Click-to-Run") spesso non ha i collegamenti nel menu Start di sistema: se manca il .lnk ma c'e' il programma, lo creo
function Install-OfficeShortcutsDocente {
    if ($Simula) { Write-VLog '[SIMULAZIONE] creerei i collegamenti di Word, Excel e PowerPoint se mancano'; return }
    $sm = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
    foreach ($a in @(@('Word', 'WINWORD.EXE'), @('Excel', 'EXCEL.EXE'), @('PowerPoint', 'POWERPNT.EXE'))) {
        if (Get-ChildItem -LiteralPath $sm -Recurse -Filter ($a[0] + '.lnk') -ErrorAction SilentlyContinue | Select-Object -First 1) { continue }
        $exe = Get-OfficeExe $a[1]
        if (-not $exe) { Write-VLog "$($a[0]): programma non trovato (Office non installato?)" 'AVVISO'; continue }
        try {
            $w = New-Object -ComObject WScript.Shell
            $l = $w.CreateShortcut((Join-Path $sm ($a[0] + '.lnk')))
            $l.TargetPath = $exe; $l.IconLocation = "$exe,0"; $l.Save()
            Write-VLog "Collegamento di $($a[0]) creato nel menu Start"
        } catch { Write-VLog "Collegamento di $($a[0]) non creato: $($_.Exception.Message)" 'AVVISO' }
    }
}
function Get-OfficeExe([string]$exe) {
    foreach ($b in $env:ProgramFiles, ${env:ProgramFiles(x86)}) {
        foreach ($v in 'Office16', 'Office15', 'Office14') {
            $f = Join-Path $b "Microsoft Office\root\$v\$exe"
            if (Test-Path -LiteralPath $f) { return $f }
            $f = Join-Path $b "Microsoft Office\$v\$exe"
            if (Test-Path -LiteralPath $f) { return $f }
        }
    }
    return $null
}

# barra: OpenBoard, Chrome, GeoGebra, Word, Excel, PowerPoint (solo quelli installati) + pulsante Start a sinistra.
# Tutto il lavoro lo fa lo script Barra-Rinfresca.ps1, che parte a ogni avvio del PC (prima dell'accesso di qualunque utente):
# rilegge i collegamenti realmente presenti, riscrive il file della barra con un nuovo "timbro" (cosi' Windows lo riapplica
# al primo accesso), e rimette Start a sinistra e le icone del desktop ordinate in tutti i profili. Cosi' la barra si ripara da sola
# anche dopo un aggiornamento di Windows/Office o se un docente la cambia.
function Set-BarraDocente {
    if ($Simula) { Write-VLog '[SIMULAZIONE] imposterei barra (6 icone), Start a sinistra e icone del desktop; attivita Docente-Barra'; return }
    $rinfresca = Join-Path $script:VBase 'Barra-Rinfresca.ps1'
    $code = @'
$ErrorActionPreference = 'SilentlyContinue'
$base = Join-Path $env:ProgramData 'GestioneCarrello'
New-Item -ItemType Directory -Path $base -Force | Out-Null
$log = Join-Path $base 'barra.log'
function L($m) { try { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $m) } catch { } }
if ((Test-Path $log) -and ((Get-Item $log).Length -gt 100KB)) { Remove-Item $log -Force }
$sm = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
$lnks = Get-ChildItem -LiteralPath $sm -Recurse -File -Filter '*.lnk'
$pins = @()
foreach ($rx in '^OpenBoard.*\.lnk$', '^Google Chrome\.lnk$', '^GeoGebra.*\.lnk$', '^(Microsoft )?Word( \d+)?\.lnk$', '^(Microsoft )?Excel( \d+)?\.lnk$', '^(Microsoft )?PowerPoint( \d+)?\.lnk$') {
    $f = $lnks | Where-Object { $_.Name -match $rx } | Select-Object -First 1
    if ($f) { $pins += ('        <taskbar:DesktopApp DesktopApplicationLinkPath="{0}" />' -f $f.FullName) } else { L "manca il collegamento per $rx" }
}
$xmlPath = Join-Path $base 'BarraDocente.xml'
$lines = @(
    '<?xml version="1.0" encoding="utf-8"?>',
    '<LayoutModificationTemplate xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification" xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout" xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout" xmlns:taskbar="http://schemas.microsoft.com/Start/2014/TaskbarLayout" Version="1">',
    ('  <!--stamp ' + (Get-Date -Format 'yyyyMMddHHmmss') + '-->'),
    '  <CustomTaskbarLayoutCollection PinListPlacement="Replace">',
    '    <defaultlayout:TaskbarLayout>',
    '      <taskbar:TaskbarPinList>') + $pins + @(
    '      </taskbar:TaskbarPinList>',
    '    </defaultlayout:TaskbarLayout>',
    '  </CustomTaskbarLayoutCollection>',
    '</LayoutModificationTemplate>')
if ($pins.Count -gt 0) {
    Set-Content -LiteralPath $xmlPath -Value ($lines -join "`r`n") -Encoding UTF8
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
    if (-not (Test-Path $pol)) { New-Item -Path $pol -Force | Out-Null }
    New-ItemProperty -Path $pol -Name 'StartLayoutFile' -PropertyType String -Value $xmlPath -Force | Out-Null
    New-ItemProperty -Path $pol -Name 'StartLayoutFileOptions' -PropertyType DWord -Value 0 -Force | Out-Null
    New-ItemProperty -Path $pol -Name 'LockedStartLayout' -PropertyType DWord -Value 0 -Force | Out-Null
    $sh = 'C:\Users\Default\AppData\Local\Microsoft\Windows\Shell'
    New-Item -ItemType Directory -Path $sh -Force | Out-Null
    Copy-Item -LiteralPath $xmlPath -Destination (Join-Path $sh 'LayoutModification.xml') -Force
    L ('barra riscritta con ' + $pins.Count + ' icone')
} else { L 'nessuna icona trovata: lascio il file della barra com''era' }
# in tutti i profili non connessi (Default compreso): Start a sinistra e icone del desktop in disposizione automatica
$dat = Get-ChildItem 'C:\Users' -Directory -Force | Where-Object { $_.Name -notin 'Public', 'All Users', 'Default User' } | ForEach-Object { Join-Path $_.FullName 'NTUSER.DAT' } | Where-Object { Test-Path -LiteralPath $_ }
foreach ($ff in $dat) {
    & reg.exe load 'HKU\DocIc' $ff 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        & reg.exe add 'HKU\DocIc\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' /v TaskbarAl /t REG_DWORD /d 0 /f 2>&1 | Out-Null
        & reg.exe add 'HKU\DocIc\Software\Microsoft\Windows\Shell\Bags\1\Desktop' /v FFlags /t REG_DWORD /d 1075839525 /f 2>&1 | Out-Null
        [gc]::Collect(); Start-Sleep -Milliseconds 300
        & reg.exe unload 'HKU\DocIc' 2>&1 | Out-Null
    } else { L ('profilo in uso o non leggibile: ' + $ff) }
}
'@
    Set-Content -LiteralPath $rinfresca -Value $code -Encoding ASCII
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f $rinfresca)
    $trg = New-ScheduledTaskTrigger -AtStartup
    $prn = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName 'Docente-Barra' -Action $act -Trigger $trg -Principal $prn -Force | Out-Null
    # la prima volta lo eseguo subito (vale dal prossimo accesso)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $rinfresca 2>&1 | Out-Null
    $n = ([regex]::Matches((Get-Content -LiteralPath (Join-Path $script:VBase 'BarraDocente.xml') -Raw -ErrorAction SilentlyContinue), 'DesktopApp ')).Count
    Write-VLog "Barra impostata: $n icone, Start a sinistra (dal prossimo accesso); si ripara da sola a ogni avvio"
}

# aggiornamento automatico dal repository (stesso schema firmato dei carrelli)
function Install-AggiornaDocente {
    $src = Join-Path $PSScriptRoot 'Aggiorna-Docente.ps1'
    if ($Simula) { Write-VLog "[SIMULAZIONE] registrerei l'aggiornamento automatico (Docente-Aggiorna)"; return }
    if (-not (Test-Path -LiteralPath $src)) { Write-VLog 'Manca Aggiorna-Docente.ps1: aggiornamento automatico non installato' 'AVVISO'; return }
    Copy-Item -LiteralPath $src -Destination $script:VBase -Force
    $bf = Join-Path $script:VBase 'build-docenti.txt'
    if (-not (Test-Path $bf)) {
        $vf = Join-Path $PSScriptRoot 'VERSIONE-DOCENTI.txt'
        $b0 = '0'
        if (Test-Path -LiteralPath $vf) { $b0 = (Get-Content -LiteralPath $vf -Raw).Trim() }
        Set-Content -Path $bf -Value $b0 -Encoding ascii
    }
    $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f (Join-Path $script:VBase 'Aggiorna-Docente.ps1')
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
    $t1 = New-ScheduledTaskTrigger -AtStartup; $t1.Delay = 'PT3M'
    $t2 = New-ScheduledTaskTrigger -Daily -At '08:00'
    $t2.Repetition = (New-ScheduledTaskTrigger -Once -At '08:00' -RepetitionInterval (New-TimeSpan -Hours 3) -RepetitionDuration (New-TimeSpan -Hours 10)).Repetition
    $prn = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    $set = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -StartWhenAvailable -RunOnlyIfNetworkAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 10) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName 'Docente-Aggiorna' -Action $act -Trigger @($t1, $t2) -Principal $prn -Settings $set -Force | Out-Null
    Write-VLog "Aggiornamento automatico registrato (all'avvio e ogni 3 ore dalle 8:00, con la rete)"
}

# ================================================================ esecuzione
# controllo di un'attivita' pianificata: alcuni PC hanno il provider di Get-ScheduledTask rotto, schtasks funziona sempre
function Test-Task([string]$nome) {
    & schtasks.exe /Query /TN $nome 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Show-Verifica {
    $nomeAtteso = if ($script:NomeFinale) { $script:NomeFinale } else { $env:COMPUTERNAME }
    $risultati = New-Object System.Collections.Generic.List[object]
    function Add-Check([string]$nome, [scriptblock]$test) {
        $ok = $false
        try { $ok = [bool](& $test) } catch { $ok = $false }
        $risultati.Add([pscustomobject]@{ Nome = $nome; Ok = $ok })
    }
    $sm = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
    $hasLnk = { param($n) [bool](Get-ChildItem -LiteralPath $sm -Recurse -Filter $n -ErrorAction SilentlyContinue | Select-Object -First 1) }
    Add-Check "Nome del PC: $nomeAtteso (attivo dopo il riavvio)" { (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName').ComputerName -eq $nomeAtteso }
    if (-not $SenzaAccount) {
        Add-Check 'Account AdminDocente (amministratore)' { (Get-LocalUser 'AdminDocente').Enabled -and (Get-LocalGroupMember -Group (Get-LocalGroup -SID 'S-1-5-32-544').Name | Where-Object { $_.Name -like '*\AdminDocente' }) }
        if ($ConAccountDocente) { Add-Check 'Account Docente con accesso automatico' { (Get-LocalUser 'Docente').Enabled -and ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon').AutoAdminLogon -eq '1') -and ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon').DefaultUserName -eq 'Docente') } }
    }
    Add-Check 'OpenBoard installato' { & $hasLnk 'OpenBoard*.lnk' }
    Add-Check 'Chrome installato' { Test-Path "$env:ProgramFiles\Google\Chrome\Application\chrome.exe" }
    foreach ($a in @(@('Word', 'WINWORD.EXE'), @('Excel', 'EXCEL.EXE'), @('PowerPoint', 'POWERPNT.EXE'))) { $nn = "$($a[0]).lnk"; $ee = $a[1]; $blk = { (& $hasLnk $nn) -or (Get-OfficeExe $ee) }.GetNewClosure(); Add-Check "$($a[0]) installato" $blk }
    Add-Check 'GeoGebra installato' { & $hasLnk 'GeoGebra*.lnk' }
    if (-not $SenzaChrome) { Add-Check 'Chrome: Google predefinito, accessi e password dimenticati alla chiusura' { $c = Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Google\Chrome'; ($c.DefaultSearchProviderName -eq 'Google') -and ($c.BrowserSignin -eq 1) -and (Test-Path 'HKLM:\SOFTWARE\Policies\Google\Chrome\ClearBrowsingDataOnExitList') } }
    if (-not $SenzaSfondo) { Add-Check 'Sfondo di natura con istituto e classe, non modificabile' { (Test-Path (Join-Path $script:VBase 'sfondo-classe.png')) -and ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System').Wallpaper) } }
    if (-not $SenzaSalvaschermo) { Add-Check 'Salvaschermo standard' { (Get-ItemProperty 'Registry::HKEY_USERS\.DEFAULT\Software\Policies\Microsoft\Windows\Control Panel\Desktop' -ErrorAction SilentlyContinue) -or (Test-Path 'C:\Users\Default\NTUSER.DAT') } }
    Add-Check 'Barra delle applicazioni pulita (criterio e attivita)' { (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer').StartLayoutFile -and (Test-Task 'Docente-Barra') }
    if (-not $SenzaVeyon) {
        Add-Check 'Veyon Master installato' { Test-Path "$env:ProgramFiles\Veyon\veyon-master.exe" }
        Add-Check 'Veyon: chiave dei docenti presente' { (Invoke-VeyonCli authkeys list).Output -match 'docenti/private' }
        Add-Check 'Veyon: elenco dei carrelli (Carrello 1 e 2)' { (Invoke-VeyonCli networkobjects list).Output -match 'C2-0' }
    }
    Add-Check 'Windows Update automatico' { (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU').NoAutoUpdate -eq 0 }
    Add-Check 'Cavo LAN con precedenza sul Wi-Fi' { (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WcmSvc\GroupPolicy').fMinimizeConnections -eq 1 }
    if (-not $SenzaMonitor) { Add-Check 'Controllo della rete (attivita)' { (Test-Task 'Rete-Campione') -and (Test-Path (Join-Path $script:VBase 'rete\rete.csv')) } }
    Add-Check 'Scheda del PC per l''inventario' { Test-Path (Join-Path $script:VBase 'inventario.json') }
    if (-not $SenzaAiuto) { Add-Check 'Icona Chiedi aiuto' { Test-Path 'C:\Users\Public\Desktop\Chiedi aiuto.lnk' } }
    if (-not $SenzaOrdina) { Add-Check 'Desktop in ordine (script installato)' { Test-Path (Join-Path $script:VBase 'Ordina-Desktop.ps1') } }
    Add-Check 'Aggiornamento automatico (attivita)' { (Test-Task 'Docente-Aggiorna') }
    if (-not $SenzaSSH) { Add-Check 'Gestione remota dal Mac (SSH) attiva' { (Get-Service sshd).Status -eq 'Running' } }
    Write-Host ''
    Write-Host '--- CONTROLLO FINALE ---' -ForegroundColor Cyan
    $righe = @()
    foreach ($r in $risultati) {
        if ($r.Ok) { Write-Host ('  [ OK ]     ' + $r.Nome) -ForegroundColor Green; $righe += ('OK      ' + $r.Nome) }
        else { Write-Host ('  [ ERRORE ] ' + $r.Nome) -ForegroundColor Red; $righe += ('ERRORE  ' + $r.Nome) }
    }
    $err = @($risultati | Where-Object { -not $_.Ok }).Count
    Write-Host ''
    if ($err -eq 0) { Write-Host 'TUTTO A POSTO.' -ForegroundColor Green } else { Write-Host ("ATTENZIONE: {0} controlli non riusciti. Scrivi il nome del PC e la riga rossa a Paride." -f $err) -ForegroundColor Red }
    # se qualcosa non e' riuscito, mostra anche il PERCHE' (file mancanti + ultimi avvisi del registro) e lo mette nel resoconto
    $motivi = @()
    if ($err -gt 0) {
        foreach ($f in 'Aggiorna-Docente.ps1', 'OpenSSH-Win64*.msi', 'chiave-mac.pub', 'Veyon-Comune.ps1') {
            if (-not (Get-ChildItem -LiteralPath $PSScriptRoot -Filter $f -ErrorAction SilentlyContinue)) { $motivi += ("MANCA il file '{0}' nella cartella {1}" -f $f, $PSScriptRoot) }
        }
        try { if (Test-Path -LiteralPath $script:VLog) { $motivi += @(Get-Content -LiteralPath $script:VLog -Tail 400 | Where-Object { $_ -match '\[(AVVISO|ERRORE)\]' } | Select-Object -Last 8) } } catch { }
        if ($motivi.Count -gt 0) {
            Write-Host 'MOTIVO (per Paride):' -ForegroundColor Yellow
            foreach ($m in $motivi) { Write-Host ('  ' + $m) -ForegroundColor Yellow }
            $righe += ''; $righe += 'MOTIVO:'; $righe += $motivi
        }
    }
    $testo = @("Installazione $nomeAtteso - $(Get-Date -Format 'yyyy-MM-dd HH:mm')", "$($Firma[0]) (v$Versione) - $($Firma[1])", '') + $righe
    try { Set-Content -LiteralPath (Join-Path $script:VBase 'verifica.txt') -Value $testo -Encoding UTF8 } catch { }
    try {
        New-Item -ItemType Directory -Path $RepDir -Force -ErrorAction Stop | Out-Null
        Set-Content -LiteralPath (Join-Path $RepDir ("Verifica_{0}.txt" -f $nomeAtteso)) -Value $testo -Encoding UTF8
    } catch { }
    try { Set-Content -LiteralPath (Join-Path $script:VBase 'Installato-da.txt') -Value @("$($Firma[0]) (v$Versione)", $Firma[1], "PC: $nomeAtteso", "Data: $(Get-Date -Format 'yyyy-MM-dd HH:mm')") -Encoding UTF8 } catch { }
}

# diagnosi automatica (sola lettura) alla fine: scrive Report\Diagnosi_<PC>.txt accanto a INSTALLA.bat, cosi' c'e' sempre un resoconto da mandare a Paride
function Invoke-DiagnosiAuto {
    $d = Join-Path $PSScriptRoot 'Diagnosi-PC.ps1'
    if ($Simula -or -not (Test-Path -LiteralPath $d)) { return }
    try {
        Write-Host 'Diagnosi automatica (solo lettura)...' -ForegroundColor Cyan
        Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $d) -Wait -WindowStyle Hidden -ErrorAction Stop
        $rep = if ((Split-Path $PSScriptRoot -Leaf) -eq 'NON-TOCCARE') { Join-Path (Split-Path $PSScriptRoot -Parent) 'Report' } else { $PSScriptRoot }
        Write-Host ("Resoconto per Paride: {0}\Diagnosi_{1}.txt  (mandalo a Paride se ci sono righe rosse)" -f $rep, $env:COMPUTERNAME) -ForegroundColor Cyan
    } catch { Write-Host ("Diagnosi automatica non riuscita: " + $_.Exception.Message) -ForegroundColor Yellow }
}

# ================================================================ esecuzione
if (-not $Aggiorna) { Show-Banner }
if ($Simula) { Write-Host 'SIMULAZIONE: non viene modificato nulla.' -ForegroundColor Yellow }
Write-VLog "Installa-Docente v${Versione}: inizio"

if (-not $Simula -and -not $Aggiorna) {
    try { Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop; Checkpoint-Computer -Description 'Prima di Installa-Docente' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop } catch { Write-VLog "Punto di ripristino non creato: $($_.Exception.Message)" 'AVVISO' }
}
if ($Completa) {
    $script:NomeFinale = $env:COMPUTERNAME
    Enable-SshRemoto $PSScriptRoot (Get-ReteVeyon $PSScriptRoot).SshDa
    Install-AggiornaDocente
    Show-Verifica
    Invoke-DiagnosiAuto
    Write-Host 'Completato. Nessun riavvio necessario.' -ForegroundColor Green
    exit 0
}
if (-not $Aggiorna) { New-Rapporto }
if (-not $SoloRapporto) {
    if ($Aggiorna) { $script:NomeFinale = $env:COMPUTERNAME } else { Set-NomePC }
    if (-not $SenzaAccount -and -not $Aggiorna) { Set-AccountDocente; if ($ConAccountDocente -and -not $SenzaTrasferimento) { Copy-DatiVersoDocente } }
    if (-not $SenzaSfondo) { Set-SfondoClasse }
    if (-not $SenzaSalvaschermo) { Set-SalvaschermoStandard }
    if (-not $SenzaChrome)    { Set-BrowserPolicies }
    if (-not $SenzaOpenBoard) { Install-OpenBoard }
    Install-GeoGebraDocente
    if (-not $SenzaVeyon)     { Install-VeyonMaster }
    Set-UpdateAndWifi
    if (-not $SenzaMonitor)   { Install-MonitorRete }
    if (-not $SenzaAiuto)     { Install-ChiediAiuto }
    Install-OfficeShortcutsDocente
    Set-BarraDocente
    if (-not $SenzaOrdina) { Install-OrdinaDesktop }
    Set-IconeDesktop
    if (-not $Aggiorna)       { Install-AggiornaDocente }
    if (-not $SenzaSSH -and -not $Aggiorna) { Enable-SshRemoto $PSScriptRoot (Get-ReteVeyon $PSScriptRoot).SshDa }
}
if ($Aggiorna) { Write-VLog "Aggiornamento di configurazione applicato (script v$Versione)"; exit 0 }
if ($Simula -or $SoloRapporto) { Write-Host 'FATTO (nessuna modifica).' -ForegroundColor Green; exit 0 }
Show-Verifica
Invoke-DiagnosiAuto
Write-Host ''
Write-Host '=== FATTO ===' -ForegroundColor Green
Show-Banner
Write-Host "Nome PC : $(if ($script:NomeFinale) { $script:NomeFinale } else { $env:COMPUTERNAME }) (dopo il riavvio)"
Write-Host "Il resoconto e' salvato nella cartella Report accanto a INSTALLA (file Verifica_...)."
Write-Host ''
if ($SenzaRiavvio) {
    Write-Host 'Riavvio non eseguito (opzione -SenzaRiavvio): il nuovo nome del PC vale solo dopo il riavvio.' -ForegroundColor Yellow
} else {
    # il nome del PC e le impostazioni valgono solo dopo il riavvio: lo facciamo da soli, con un conto alla rovescia (chiudere questa finestra lo annulla)
    Write-VLog 'Installazione finita: riavvio automatico tra 45 secondi'
    Write-Host 'IL PC SI RIAVVIA DA SOLO tra 45 secondi (salva eventuali file aperti).' -ForegroundColor Yellow
    Write-Host 'Per annullare il riavvio chiudi questa finestra adesso.' -ForegroundColor Yellow
    for ($i = 45; $i -gt 0; $i--) { Write-Host -NoNewline ("`rRiavvio tra {0,2} secondi...  " -f $i); Start-Sleep -Seconds 1 }
    Write-Host ''
    Restart-Computer -Force
}
