<#
.SYNOPSIS
  "Chiedi aiuto": finestrella per segnalare un problema all'amministratore. Si apre dall'icona
  sul desktop. Il docente sceglie il tipo di problema e (se vuole) scrive due righe.
  Il PC aggiunge da solo i dati utili (nome PC, rete, ultime righe del registro).
  Invio: modulo Google (Supporto.txt) se configurato; in ogni caso copia sul PC in
  C:\ProgramData\GestioneCarrello\richieste, che il Mac legge con Raccogli-Rete.sh.
  Nessuno schermo catturato, nessun dato personale oltre al nome scritto dal docente.
#>
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$Base  = Join-Path $env:ProgramData 'GestioneCarrello'
$Cart  = Join-Path $Base 'richieste'
$Conf  = @{}
$cf = Join-Path $PSScriptRoot 'Supporto.txt'
if (-not (Test-Path -LiteralPath $cf)) { $cf = Join-Path $Base 'Supporto.txt' }
if (Test-Path -LiteralPath $cf) {
    foreach ($l in (Get-Content -LiteralPath $cf)) {
        $t = ($l -replace '^\s*#.*$', '').Trim()
        if ($t -match '^([A-Za-z0-9_]+)\s*=\s*(.+)$') { $Conf[$Matches[1]] = $Matches[2].Trim() }
    }
}

function Get-Tecnico {
    $L = New-Object System.Collections.Generic.List[string]
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $dk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
        $L.Add(('Windows {0}, acceso da {1}, disco libero {2:N0} GB' -f $os.Version, $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm'), ($dk.FreeSpace / 1GB)))
    } catch { }
    $r = Join-Path $Base 'rete\rete.csv'
    if (Test-Path -LiteralPath $r) {
        $L.Add('Ultime misure di rete (ora,pc,tipo,ssid,bssid,segnale,link,gw,gw_ms,gw_persi,net_ms,net_persi,dns,web):')
        Get-Content -LiteralPath $r -Tail 4 | ForEach-Object { $L.Add('  ' + $_) }
    }
    $g = Join-Path $Base 'log.txt'
    if (Test-Path -LiteralPath $g) {
        $L.Add('Ultime righe del registro:')
        Get-Content -LiteralPath $g -Tail 8 | ForEach-Object { $L.Add('  ' + $_) }
    }
    return ($L -join "`r`n")
}

$f = New-Object System.Windows.Forms.Form
$f.Text = 'Chiedi aiuto'; $f.Size = New-Object System.Drawing.Size(460, 440); $f.StartPosition = 'CenterScreen'
$f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.TopMost = $true
$f.Font = New-Object System.Drawing.Font('Segoe UI', 10)
function Add-Ctl($c, $x, $y, $w, $h, $t) { $c.Location = New-Object System.Drawing.Point($x, $y); $c.Size = New-Object System.Drawing.Size($w, $h); if ($t) { $c.Text = $t }; $f.Controls.Add($c); $c }
[void](Add-Ctl (New-Object System.Windows.Forms.Label) 15 12 420 22 ("PC: {0}" -f $env:COMPUTERNAME))
[void](Add-Ctl (New-Object System.Windows.Forms.Label) 15 42 420 22 'Che problema hai?')
$cb = Add-Ctl (New-Object System.Windows.Forms.ComboBox) 15 66 410 28 ''
$cb.DropDownStyle = 'DropDownList'
foreach ($v in 'Internet assente o lento', 'Wi-Fi che si disconnette', 'Lavagna / OpenBoard', 'Audio, video o proiettore', 'Stampante', 'PC lento o bloccato', 'Carrello: PC scarico o guasto', 'Altro') { [void]$cb.Items.Add($v) }
$cb.SelectedIndex = 0
[void](Add-Ctl (New-Object System.Windows.Forms.Label) 15 105 420 22 'Cosa succede? (facoltativo, poche righe)')
$tx = Add-Ctl (New-Object System.Windows.Forms.TextBox) 15 129 410 110 ''
$tx.Multiline = $true; $tx.ScrollBars = 'Vertical'
[void](Add-Ctl (New-Object System.Windows.Forms.Label) 15 250 420 22 'Il tuo nome (facoltativo)')
$nm = Add-Ctl (New-Object System.Windows.Forms.TextBox) 15 274 410 26 ''
$info = Add-Ctl (New-Object System.Windows.Forms.Label) 15 308 420 40 'Verranno inviati: nome del PC, il problema scelto, il tuo testo e dati tecnici sulla rete. Nessuna schermata, nessuna password.'
$info.ForeColor = [System.Drawing.Color]::DimGray; $info.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
$ok = Add-Ctl (New-Object System.Windows.Forms.Button) 225 355 100 32 'Invia'
$no = Add-Ctl (New-Object System.Windows.Forms.Button) 335 355 90 32 'Annulla'
$no.Add_Click({ $f.Close() })
$ok.Add_Click({
    $ok.Enabled = $false
    $ora = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $tec = Get-Tecnico
    $testo = "Ora: $ora`r`nPC: $($env:COMPUTERNAME)`r`nUtente Windows: $($env:USERNAME)`r`nProblema: $($cb.SelectedItem)`r`nNome: $($nm.Text)`r`nMessaggio: $($tx.Text)`r`n`r`n$tec`r`n"
    $salvato = $false
    try {
        if (-not (Test-Path $Cart)) { New-Item -ItemType Directory -Path $Cart -Force | Out-Null }
        Set-Content -LiteralPath (Join-Path $Cart ((Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')) -Value $testo -Encoding UTF8
        $salvato = $true
    } catch { }
    $inviato = $false
    if ($Conf['FormUrl']) {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $body = @{}
            if ($Conf['EntryPC'])       { $body[$Conf['EntryPC']] = $env:COMPUTERNAME }
            if ($Conf['EntryProblema']) { $body[$Conf['EntryProblema']] = [string]$cb.SelectedItem }
            if ($Conf['EntryMessaggio']){ $body[$Conf['EntryMessaggio']] = ("{0}`r`n(da: {1})" -f $tx.Text, $nm.Text) }
            if ($Conf['EntryDettagli']) { $body[$Conf['EntryDettagli']] = $tec }
            Invoke-WebRequest -Uri $Conf['FormUrl'] -Method Post -Body $body -UseBasicParsing -TimeoutSec 15 | Out-Null
            $inviato = $true
        } catch { }
    }
    if ($inviato) { [void][System.Windows.Forms.MessageBox]::Show('Richiesta inviata. Grazie!', 'Chiedi aiuto') }
    elseif ($salvato -and -not $Conf['FormUrl']) { [void][System.Windows.Forms.MessageBox]::Show('Richiesta registrata su questo PC: l''amministratore la riceve. Se e'' urgente avvisalo anche a voce. Grazie!', 'Chiedi aiuto') }
    elseif ($salvato) { [void][System.Windows.Forms.MessageBox]::Show('Richiesta salvata su questo PC, ma non sono riuscito a inviarla (probabilmente manca Internet). Avvisa a voce l''amministratore.', 'Chiedi aiuto') }
    else { [void][System.Windows.Forms.MessageBox]::Show('Non sono riuscito a inviare la richiesta. Avvisa a voce l''amministratore.', 'Chiedi aiuto') }
    $f.Close()
})
[void]$f.ShowDialog()
