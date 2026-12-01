<#
.SYNOPSIS
    Liest aktuelle kritische Fehler und Fehlermeldungen aus dem Windows Event Log aus.
.DESCRIPTION
    Filtert die Protokolle 'System' und 'Application' nach Einträgen der Schweregrade
    Critical (1) und Error (2) innerhalb des angegebenen Zeitraums.
#>

function Get-RecentErrors {
    [CmdletBinding()]
    param (
        [Parameter()]
        [int]$Hours = 24,

        [Parameter()]
        [int]$MaxEventsPerLog = 15
    )

    $ErrorActionPreference = 'Stop'
    $startTime = (Get-Date).AddHours(-$Hours)
    $logNames = @('System', 'Application')
    $collectedEvents = @()

    foreach ($logName in $logNames) {
        try {
            $filterHash = @{
                LogName   = $logName
                Level     = @(1, 2) # 1 = Critical, 2 = Error
                StartTime = $startTime
            }

            $eventParams = @{
                FilterHashtable = $filterHash
                MaxEvents       = $MaxEventsPerLog
                ErrorAction     = 'Stop'
            }

            $events = Get-WinEvent @eventParams
            foreach ($ev in $events) {
                $shortMsg = if ($ev.Message) {
                    (($ev.Message -split "`r?`n")[0]).Trim()
                }
                else {
                    'Keine Detailmeldung verfügbar.'
                }

                if ($shortMsg.Length -gt 180) {
                    $shortMsg = $shortMsg.Substring(0, 177) + '...'
                }

                $collectedEvents += [PSCustomObject]@{
                    TimeCreated = $ev.TimeCreated.ToString('dd.MM.yyyy HH:mm:ss')
                    LogName     = $ev.LogName
                    Level       = if ($ev.Level -eq 1) { 'Critical' } else { 'Error' }
                    EventId     = $ev.Id
                    Provider    = $ev.ProviderName
                    Message     = $shortMsg
                }
            }
        }
        catch [System.Exception] {
            # "No events were found" ist kein Fehler, sondern ein gutes Zeichen
            if ($_.Exception.Message -notmatch 'No events were found|Es wurden keine Ereignisse gefunden') {
                Write-Warning "Event-Log '$logName' konnte nicht gelesen werden: $($_.Exception.Message)"
            }
        }
    }

    $sortedEvents = @($collectedEvents | Sort-Object TimeCreated -Descending)
    $criticalCount = ($sortedEvents | Where-Object { $_.Level -eq 'Critical' }).Count
    $errorCount = ($sortedEvents | Where-Object { $_.Level -eq 'Error' }).Count

    $status = 'OK'
    if ($criticalCount -gt 0) {
        $status = 'CRIT'
    }
    elseif ($errorCount -gt 5) {
        $status = 'WARN'
    }

    [PSCustomObject]@{
        LookbackHours = $Hours
        CriticalCount = $criticalCount
        ErrorCount    = $errorCount
        Events        = $sortedEvents
        Status        = $status
    }
}
