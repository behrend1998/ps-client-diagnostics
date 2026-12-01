<#
.SYNOPSIS
    Führt eine strukturierte System-, Netzwerk-, Sicherheits- und Event-Log-Diagnose für Windows-Clients durch.
.DESCRIPTION
    Sammelt relevante Support- und Troubleshooting-Daten für Windows 10/11 Clients, gibt eine
    kompakte Ampel-Übersicht im Terminal aus und erstellt einen offline-fähigen HTML-Bericht
    (optional zusätzlich als JSON-Export).
.PARAMETER ConfigPath
    Pfad zur JSON-Konfigurationsdatei mit Netzwerkzielen, Diensten und Schwellenwerten.
.PARAMETER OutputDirectory
    Zielordner für die generierten Diagnoseberichte. Standard: .\reports
.PARAMETER ExportJson
    Exportiert die Diagnoseergebnisse zusätzlich als JSON-Datei.
.PARAMETER Anonymize
    Maskiert Hostnamen, Benutzernamen, Seriennummer und lokale IP-Adressen (ideal für Screenshots oder externe Tickets).
.PARAMETER OpenReport
    Öffnet den generierten HTML-Bericht nach Abschluss automatisch im Standardbrowser.
.EXAMPLE
    .\src\Invoke-ClientDiagnostics.ps1
    Führt die Standarddiagnose aus und speichert den HTML-Bericht unter .\reports.
.EXAMPLE
    .\src\Invoke-ClientDiagnostics.ps1 -Anonymize -ExportJson -OpenReport
    Erstellt anonymisierte HTML- und JSON-Berichte und öffnet den HTML-Bericht direkt im Browser.
#>

[CmdletBinding()]
param (
    [Parameter()]
    [string]$ConfigPath,

    [Parameter()]
    [string]$OutputDirectory,

    [Parameter()]
    [switch]$ExportJson,

    [Parameter()]
    [switch]$Anonymize,

    [Parameter()]
    [switch]$OpenReport
)

$ErrorActionPreference = 'Stop'

$scriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $ConfigPath) {
    $ConfigPath = [System.IO.Path]::GetFullPath((Join-Path -Path $scriptRoot -ChildPath '..\config\targets.example.json'))
}
if (-not $OutputDirectory) {
    $OutputDirectory = [System.IO.Path]::GetFullPath((Join-Path -Path $scriptRoot -ChildPath '..\reports'))
}

# Module laden
$moduleRoot = Join-Path -Path $scriptRoot -ChildPath 'Modules'
$requiredModules = @(
    'Get-SystemHealth.ps1',
    'Test-NetworkHealth.ps1',
    'Get-SecurityStatus.ps1',
    'Get-RecentErrors.ps1',
    'Export-HtmlReport.ps1'
)

foreach ($moduleFile in $requiredModules) {
    $fullPath = Join-Path -Path $moduleRoot -ChildPath $moduleFile
    if (-not (Test-Path -Path $fullPath)) {
        throw "Erforderliches Modul nicht gefunden: $fullPath"
    }
    . $fullPath
}

# Konfiguration laden
if (-not (Test-Path -Path $ConfigPath)) {
    throw "Konfigurationsdatei nicht gefunden: $ConfigPath"
}
$config = Get-Content -Path $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json

Write-Host ''
Write-Host '============================================================' -ForegroundColor Cyan
Write-Host '  Win11-Client-Diagnostics – Automatisierte Client-Analyse  ' -ForegroundColor Cyan
Write-Host '============================================================' -ForegroundColor Cyan

# 1. Systemanalyse
Write-Host '[1/4] Prüfe System, Hardware & Speicher...' -ForegroundColor Gray
$sysParams = @{
    DiskFreeWarningPercent  = $config.Thresholds.DiskFreeWarningPercent
    DiskFreeCriticalPercent = $config.Thresholds.DiskFreeCriticalPercent
    RamUsedWarningPercent   = $config.Thresholds.RamUsedWarningPercent
    RamUsedCriticalPercent  = $config.Thresholds.RamUsedCriticalPercent
    Anonymize               = $Anonymize.IsPresent
}
$systemHealth = Get-SystemHealth @sysParams

# 2. Netzwerkanalyse
Write-Host '[2/4] Prüfe Netzwerkadapter, Ping, DNS & TCP-Ports...' -ForegroundColor Gray
$netParams = @{
    PingTargets = @($config.PingTargets)
    DnsTargets  = @($config.DnsTargets)
    PortTargets = @($config.PortTargets)
    Anonymize   = $Anonymize.IsPresent
}
$networkHealth = Test-NetworkHealth @netParams

# 3. Sicherheits- & Dienstanalyse
Write-Host '[3/4] Prüfe Defender, Firewall, BitLocker & Dienste...' -ForegroundColor Gray
$secParams = @{
    CriticalServices = @($config.CriticalServices)
}
$securityStatus = Get-SecurityStatus @secParams

# 4. Event-Log-Analyse
Write-Host '[4/4] Analysiere Windows Event-Logs...' -ForegroundColor Gray
$evtParams = @{
    Hours           = $config.Thresholds.EventLogHours
    MaxEventsPerLog = $config.Thresholds.MaxEventsPerLog
}
$recentErrors = Get-RecentErrors @evtParams

# Gesamtstatus ermitteln
$sectionStatuses = @($systemHealth.Status, $networkHealth.Status, $securityStatus.Status, $recentErrors.Status)
$overallStatus = 'OK'
if ($sectionStatuses -contains 'CRIT') {
    $overallStatus = 'CRIT'
}
elseif ($sectionStatuses -contains 'WARN') {
    $overallStatus = 'WARN'
}

$now = Get-Date
$diagnosticData = [PSCustomObject]@{
    Timestamp     = $now.ToString('dd.MM.yyyy HH:mm:ss')
    PSVersion     = $PSVersionTable.PSVersion.ToString()
    Anonymized    = $Anonymize.IsPresent
    OverallStatus = $overallStatus
    System        = $systemHealth
    Network       = $networkHealth
    Security      = $securityStatus
    Events        = $recentErrors
}

# Reports exportieren
if (-not (Test-Path -Path $OutputDirectory)) {
    New-Item -Path $OutputDirectory -ItemType Directory -Force | Out-Null
}

$fileStamp = $now.ToString('yyyyMMdd_HHmmss')
$safeHost = $systemHealth.ComputerName -replace '[^a-zA-Z0-9_-]', '_'
$htmlPath = Join-Path -Path $OutputDirectory -ChildPath "Diagnostics_${safeHost}_${fileStamp}.html"

$htmlParams = @{
    DiagnosticData = $diagnosticData
    OutputPath     = $htmlPath
}
$createdHtml = Export-HtmlReport @htmlParams

$createdJson = $null
if ($ExportJson) {
    $jsonPath = Join-Path -Path $OutputDirectory -ChildPath "Diagnostics_${safeHost}_${fileStamp}.json"
    $jsonText = $diagnosticData | ConvertTo-Json -Depth 6
    $utf8WithBom = New-Object System.Text.UTF8Encoding($true)
    [System.IO.File]::WriteAllText($jsonPath, $jsonText, $utf8WithBom)
    $createdJson = $jsonPath
}

# Konsolen-Zusammenfassung ausgeben
function Write-StatusLine {
    param (
        [string]$Label,
        [string]$Status
    )
    $color = switch ($Status) {
        'OK'   { 'Green' }
        'WARN' { 'Yellow' }
        'CRIT' { 'Red' }
        default { 'Gray' }
    }
    Write-Host ("  {0,-28} [{1}]" -f $Label, $Status) -ForegroundColor $color
}

Write-Host ''
Write-Host 'Zusammenfassung:' -ForegroundColor White
Write-StatusLine -Label 'System & Ressourcen' -Status $systemHealth.Status
Write-StatusLine -Label 'Netzwerk & Konnektivität' -Status $networkHealth.Status
Write-StatusLine -Label 'Sicherheit & Dienste' -Status $securityStatus.Status
Write-StatusLine -Label 'Windows Event-Log' -Status $recentErrors.Status
Write-Host '------------------------------------------------------------' -ForegroundColor DarkGray
Write-StatusLine -Label 'Gesamtstatus' -Status $overallStatus
Write-Host ''
Write-Host "HTML-Bericht : $createdHtml" -ForegroundColor Cyan
if ($createdJson) {
    Write-Host "JSON-Export  : $createdJson" -ForegroundColor Cyan
}
Write-Host ''

if ($OpenReport) {
    Start-Process -FilePath $createdHtml
}
