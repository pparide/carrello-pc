<#
.SYNOPSIS
  Mette in ordine il Desktop: tutto cio' che non e' indispensabile viene SPOSTATO (non cancellato) in una cartella
  "File trovati sul desktop" sul Desktop stesso. Restano solo i collegamenti essenziali (OpenBoard, Chrome, GeoGebra,
  Word, Excel, PowerPoint, Veyon Master, Chiedi aiuto), il Cestino e la cartella stessa.
  Crea anche una cartella per ogni disciplina elencata in Discipline.txt (e le lascia sul Desktop).
  Si applica a tutti gli account del PC (anche al Desktop sotto OneDrive). I collegamenti del Desktop pubblico non
  essenziali vanno in C:\ProgramData\GestioneCarrello\Desktop-pubblico-spostato (i programmi restano nel menu Start).
.PARAMETER Giorni
  Esegue solo se sono passati almeno tanti giorni dall'ultima volta (0 = sempre). Lo lancia cosi' l'attivita' all'avvio.
.PARAMETER Simula
  Elenca cosa sposterebbe, senza spostare nulla.
.PARAMETER Radice
  Solo per prove: cartella "C:\Users" alternativa.
#>
[CmdletBinding()]
param([int]$Giorni = 0, [switch]$Simula, [string]$Radice = 'C:\Users', [string]$Pubblico = 'C:\Users\Public\Desktop')

$Base  = Join-Path $env:ProgramData 'GestioneCarrello'
$Stamp = Join-Path $Base 'ordina-desktop.txt'
$Log   = Join-Path $Base 'log.txt'
$Nome  = 'File trovati sul desktop'
$Tieni = 'Chiedi aiuto*', 'OpenBoard*', 'Google Chrome*', 'GeoGebra*', 'Word*', 'Excel*', 'PowerPoint*', 'Veyon Master*', 'AGGIORNA-PC-AULA', 'Cestino*', 'Recycle*', 'desktop.ini', $Nome
$Discipline = @()
foreach ($c in (Join-Path $PSScriptRoot 'Discipline.txt'), (Join-Path $Base 'Discipline.txt')) {
    if (Test-Path -LiteralPath $c) {
        $Discipline = @(Get-Content -LiteralPath $c -Encoding UTF8 | ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ }); break
    }
}
$Tieni = @($Tieni) + @($Discipline)
function New-CartelleDiscipline([string]$desktop) {
    if ($Simula -or -not (Test-Path -LiteralPath $desktop)) { return }
    foreach ($d in $Discipline) {
        $p = Join-Path $desktop $d
        if (-not (Test-Path -LiteralPath $p)) { try { New-Item -ItemType Directory -Path $p -Force | Out-Null } catch { } }
    }
}
function Write-OLog([string]$m) {
    $l = '{0} [INFO] DESKTOP: {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
    Write-Host $l
    if (-not $Simula) { try { Add-Content -Path $Log -Value $l -Encoding UTF8 } catch { } }
}
function Test-Tieni([string]$n) { foreach ($p in $Tieni) { if ($n -like $p) { return $true } }; return $false }

if ($Giorni -gt 0 -and (Test-Path -LiteralPath $Stamp)) {
    $ultimo = [datetime]::MinValue
    if ([datetime]::TryParse((Get-Content -LiteralPath $Stamp -Raw).Trim(), [ref]$ultimo) -and ((Get-Date) - $ultimo).TotalDays -lt $Giorni) { exit 0 }
}

# icona dedicata (arancione, a "vassoio") per la cartella "File trovati sul desktop": si distingue subito dalle cartelle delle discipline
function New-IconaArchivio([string]$path) {
    if (Test-Path -LiteralPath $path) { return $true }
    try {
        Add-Type -AssemblyName System.Drawing
        $bmp = New-Object System.Drawing.Bitmap 128, 128
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = 'AntiAlias'
        $g.Clear([System.Drawing.Color]::Transparent)
        $arancio = [System.Drawing.Color]::FromArgb(255, 235, 110, 20)
        $scuro   = [System.Drawing.Color]::FromArgb(255, 170, 70, 5)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush $scuro), 10, 24, 52, 20)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush $arancio), 10, 38, 108, 78)
        $bianco = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
        $g.FillRectangle($bianco, 58, 54, 12, 26)
        $g.FillPolygon($bianco, @((New-Object System.Drawing.Point 46, 78), (New-Object System.Drawing.Point 82, 78), (New-Object System.Drawing.Point 64, 98)))
        $g.FillRectangle($bianco, 38, 100, 52, 6)
        $ico = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
        $fs = [System.IO.File]::Create($path)
        $ico.Save($fs); $fs.Close()
        $g.Dispose(); $bmp.Dispose()
        return $true
    } catch { return $false }
}
# crea (se manca) la cartella dei file trovati sul Desktop e le da' l'icona dedicata
function New-ArchivioDesktop([string]$desktop) {
    if ($Simula -or -not (Test-Path -LiteralPath $desktop)) { return }
    $dir = Join-Path $desktop $Nome
    try {
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $ico = Join-Path $Base 'file-trovati.ico'
        if (New-IconaArchivio $ico) {
            $ini = Join-Path $dir 'desktop.ini'
            if (Test-Path -LiteralPath $ini) { & attrib.exe -s -h $ini | Out-Null }
            Set-Content -LiteralPath $ini -Value ("[.ShellClassInfo]`r`nIconResource=$ico,0`r`nInfoTip=Qui finiscono i file lasciati sul Desktop. Si svuota da solo ogni giorno: cosa serve va spostato nelle cartelle delle materie o in Documenti.") -Encoding Unicode
            & attrib.exe +s +h $ini | Out-Null
            & attrib.exe +r $dir | Out-Null
        }
    } catch { }
}

function Move-Eccesso([string]$desktop, [string]$dest) {
    if (-not (Test-Path -LiteralPath $desktop)) { return 0 }
    $n = 0
    foreach ($it in (Get-ChildItem -LiteralPath $desktop -Force -ErrorAction SilentlyContinue)) {
        if (Test-Tieni $it.Name) { continue }
        if ($it.Attributes -band [IO.FileAttributes]::System) { continue }
        $target = Join-Path $dest $it.Name
        if (Test-Path -LiteralPath $target) {
            $target = Join-Path $dest ('{0}_{1}{2}' -f $it.BaseName, (Get-Date -Format 'yyyyMMddHHmmss'), $it.Extension)
        }
        if ($Simula) { Write-Host ("  sposterei: {0}" -f $it.FullName); $n++; continue }
        try {
            if (-not (Test-Path -LiteralPath $dest)) { New-Item -ItemType Directory -Path $dest -Force | Out-Null }
            Move-Item -LiteralPath $it.FullName -Destination $target -Force -ErrorAction Stop
            $n++
        } catch { }
    }
    return $n
}

$tot = 0
$saltati = 'Public', 'Default', 'Default User', 'All Users', 'defaultuser0', 'WsiAccount'
foreach ($u in (Get-ChildItem -LiteralPath $Radice -Directory -Force -ErrorAction SilentlyContinue)) {
    if ($saltati -contains $u.Name) { continue }
    $dts = @(Join-Path $u.FullName 'Desktop') + @(Get-ChildItem -LiteralPath $u.FullName -Directory -Force -Filter 'OneDrive*' -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'Desktop' })
    foreach ($d in $dts) {
        New-ArchivioDesktop $d
        $k = Move-Eccesso $d (Join-Path $d $Nome)
        if ($d -eq $dts[0] -or (Test-Path -LiteralPath $d)) { New-CartelleDiscipline $d }
        if ($k -gt 0) { Write-OLog "$($u.Name): $k elementi spostati in '$Nome' ($d)"; $tot += $k }
    }
}
New-CartelleDiscipline (Join-Path $Radice 'Default\Desktop')
$k = Move-Eccesso $Pubblico (Join-Path $Base 'Desktop-pubblico-spostato')
if ($k -gt 0) { Write-OLog "Desktop pubblico: $k collegamenti non essenziali spostati in $Base\Desktop-pubblico-spostato"; $tot += $k }
if (-not $Simula) { try { Set-Content -LiteralPath $Stamp -Value (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') -Encoding ASCII } catch { } }
Write-OLog "Ordine del desktop: $tot elementi $(if ($Simula) { 'da spostare' } else { 'spostati' })"
exit 0
