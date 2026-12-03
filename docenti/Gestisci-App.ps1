<#
.SYNOPSIS
  Elenco delle app installate sul PC e disinstallazione di UNA app alla volta, scelta da te
  (di solito dal Mac con App-PC.sh). Niente viene rimosso in automatico.

.PARAMETER Elenco
  Scrive e stampa l'elenco (CSV con ';'): tipo;nome;versione;editore;data;MB;sospetta;protetta.
.PARAMETER Disinstalla
  Nome ESATTO (come nell'elenco) dell'app da togliere. Programmi protetti (Windows, Office, Chrome,
  OpenBoard, GeoGebra, Veyon, driver) non vengono toccati, salvo -Forza.
.PARAMETER Forza
  Permette anche le app protette.
#>
[CmdletBinding()]
param([switch]$Elenco, [string]$Disinstalla, [switch]$Forza)

$Base = Join-Path $env:ProgramData 'GestioneCarrello'
$Log  = Join-Path $Base 'log.txt'
function Write-ALog([string]$m, [string]$lv = 'INFO') {
    $l = '{0} [{1}] APP: {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $lv, $m
    Write-Host $l
    try { Add-Content -Path $Log -Value $l -Encoding UTF8 } catch { }
}
$protette = 'Microsoft Office*', 'Microsoft 365*', 'Microsoft Visual C++*', 'Microsoft Edge*', 'Microsoft .NET*', 'Windows*', 'Google Chrome', 'OpenBoard*', 'GeoGebra*', 'Veyon*',
            'OpenSSH*', 'Intel*', 'NVIDIA*', 'AMD*', 'Realtek*', 'Synaptics*', 'Samsung*', 'Update for*', 'Security Update*', 'Microsoft Update*', 'Microsoft OneDrive*'
$sospette = @()
foreach ($c in (Join-Path $PSScriptRoot 'ElencoProgrammi-da-rimuovere.txt'), (Join-Path $Base 'ElencoProgrammi-da-rimuovere.txt')) {
    if (Test-Path -LiteralPath $c) {
        $sospette = @(Get-Content -LiteralPath $c | ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ }); break
    }
}
function Test-Pat([string]$t, $pats) { foreach ($p in $pats) { if ($t -like $p) { return $true } }; return $false }

function Get-App {
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    $out = New-Object System.Collections.Generic.List[object]
    foreach ($a in (Get-ItemProperty $keys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -and -not $_.SystemComponent -and -not $_.ParentKeyName } | Sort-Object DisplayName -Unique)) {
        $out.Add([pscustomobject]@{ Tipo = 'programma'; Nome = $a.DisplayName; Versione = $a.DisplayVersion; Editore = $a.Publisher; Data = $a.InstallDate
                                    MB = [int](([double]$a.EstimatedSize) / 1024); Sospetta = (Test-Pat $a.DisplayName $sospette); Protetta = (Test-Pat $a.DisplayName $protette); Voce = $a })
    }
    foreach ($p in (Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object { -not $_.IsFramework -and -not $_.NonRemovable -and -not $_.IsResourcePackage -and $_.SignatureKind -eq 'Store' } | Sort-Object Name -Unique)) {
        $out.Add([pscustomobject]@{ Tipo = 'store'; Nome = $p.Name; Versione = [string]$p.Version; Editore = $p.Publisher; Data = ''; MB = 0
                                    Sospetta = (Test-Pat $p.Name $sospette); Protetta = (Test-Pat $p.Name @('Microsoft.*', 'Windows*', 'Realtek*', 'Samsung*')); Voce = $p })
    }
    return $out
}

if ($Elenco -or -not $Disinstalla) {
    $apps = Get-App
    $csv = Join-Path $Base 'app.csv'
    $righe = @('tipo;nome;versione;editore;data;MB;sospetta;protetta') +
        @($apps | ForEach-Object { '{0};{1};{2};{3};{4};{5};{6};{7}' -f $_.Tipo, ($_.Nome -replace ';', ','), $_.Versione, ($_.Editore -replace ';', ','), $_.Data, $_.MB, [int]$_.Sospetta, [int]$_.Protetta })
    try { Set-Content -LiteralPath $csv -Value $righe -Encoding UTF8 } catch { }
    $righe
    exit 0
}

$cand = @(Get-App | Where-Object { $_.Nome -ieq $Disinstalla })
if ($cand.Count -eq 0) { Write-ALog "Nessuna app con nome esatto '$Disinstalla'" 'AVVISO'; exit 1 }
foreach ($a in $cand) {
    if ($a.Protetta -and -not $Forza) { Write-ALog "'$($a.Nome)' e' protetta: non la tocco (usare -Forza se serve davvero)" 'AVVISO'; continue }
    if ($a.Tipo -eq 'store') {
        Get-AppxPackage -AllUsers -Name $a.Nome | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
        Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq $a.Nome } | Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Out-Null
        Write-ALog "App di Store rimossa: $($a.Nome)"
        continue
    }
    $p = $a.Voce; $cmd = $null; $us = [string]$p.UninstallString
    if ($p.QuietUninstallString) { $cmd = [string]$p.QuietUninstallString }
    elseif ($us -match '(?i)msiexec') {
        $guid = [regex]::Match($us, '\{[0-9A-Fa-f-]+\}').Value
        if ($guid) { $cmd = "msiexec.exe /x $guid /qn /norestart" }
    }
    elseif ($us -match '(?i)(uninstall|unins\d*|helper)\.exe') { $cmd = $us + ' /S' }
    if (-not $cmd) { Write-ALog "'$($a.Nome)': nessuna procedura silenziosa, da disinstallare a mano" 'AVVISO'; continue }
    try {
        $pr = Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c "{0}"' -f $cmd) -PassThru -WindowStyle Hidden
        if (-not $pr.WaitForExit(300000)) { Stop-Process -Id $pr.Id -Force -ErrorAction SilentlyContinue; Write-ALog "Disinstallazione troppo lunga, interrotta: $($a.Nome)" 'AVVISO' }
        else { Write-ALog "Disinstallato (codice $($pr.ExitCode)): $($a.Nome)" }
    } catch { Write-ALog "Disinstallazione non riuscita per $($a.Nome): $($_.Exception.Message)" 'ERRORE' }
}
