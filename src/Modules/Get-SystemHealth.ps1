<#
.SYNOPSIS
    Ermittelt System-, Hardware-, Speicher- und Betriebssystem-Daten eines Windows-Clients.
.DESCRIPTION
    Liest über CIM (Get-CimInstance) grundlegende Systeminformationen, RAM-Auslastung,
    Laufwerksbelegung und Systemlaufzeit aus und bewertet sie anhand definierter Schwellenwerte.
#>

function Get-SystemHealth {
    [CmdletBinding()]
    param (
        [Parameter()]
        [int]$DiskFreeWarningPercent = 20,

        [Parameter()]
        [int]$DiskFreeCriticalPercent = 10,

        [Parameter()]
        [int]$RamUsedWarningPercent = 80,

        [Parameter()]
        [int]$RamUsedCriticalPercent = 90,

        [Parameter()]
        [switch]$Anonymize
    )

    $ErrorActionPreference = 'Stop'

    try {
        $osParams = @{ ClassName = 'Win32_OperatingSystem' }
        $csParams = @{ ClassName = 'Win32_ComputerSystem' }
        $cpuParams = @{ ClassName = 'Win32_Processor' }
        $biosParams = @{ ClassName = 'Win32_BIOS' }

        $os = Get-CimInstance @osParams
        $cs = Get-CimInstance @csParams
        $cpu = Get-CimInstance @cpuParams | Select-Object -First 1
        $bios = Get-CimInstance @biosParams

        $uptimeSpan = (Get-Date) - $os.LastBootUpTime
        $uptimeText = '{0} Tage, {1:D2} Std, {2:D2} Min' -f $uptimeSpan.Days, $uptimeSpan.Hours, $uptimeSpan.Minutes

        $totalRamGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
        $freeRamGB = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
        $usedRamGB = [math]::Round($totalRamGB - $freeRamGB, 2)
        $usedRamPercent = if ($totalRamGB -gt 0) {
            [math]::Round(($usedRamGB / $totalRamGB) * 100, 1)
        }
        else {
            0
        }

        $ramStatus = 'OK'
        if ($usedRamPercent -ge $RamUsedCriticalPercent) {
            $ramStatus = 'CRIT'
        }
        elseif ($usedRamPercent -ge $RamUsedWarningPercent) {
            $ramStatus = 'WARN'
        }

        $diskParams = @{
            ClassName = 'Win32_LogicalDisk'
            Filter    = 'DriveType=3'
        }
        $rawDisks = Get-CimInstance @diskParams
        $disks = foreach ($disk in $rawDisks) {
            $sizeGB = if ($disk.Size) { [math]::Round($disk.Size / 1GB, 2) } else { 0 }
            $freeGB = if ($disk.FreeSpace) { [math]::Round($disk.FreeSpace / 1GB, 2) } else { 0 }
            $freePercent = if ($sizeGB -gt 0) { [math]::Round(($freeGB / $sizeGB) * 100, 1) } else { 0 }

            $diskStatus = 'OK'
            if ($freePercent -le $DiskFreeCriticalPercent) {
                $diskStatus = 'CRIT'
            }
            elseif ($freePercent -le $DiskFreeWarningPercent) {
                $diskStatus = 'WARN'
            }

            [PSCustomObject]@{
                Drive       = $disk.DeviceID
                Label       = if ($disk.VolumeName) { $disk.VolumeName } else { 'Lokaler Datenträger' }
                SizeGB      = $sizeGB
                FreeGB      = $freeGB
                FreePercent = $freePercent
                Status      = $diskStatus
            }
        }

        $computerName = if ($Anonymize) { 'CLIENT-WIN11-01' } else { $env:COMPUTERNAME }
        $userName = if ($Anonymize) { 'demo.user' } else { $env:USERNAME }
        $serialNumber = if ($Anonymize) { 'SN-XXXX-DEMO' } else { $bios.SerialNumber }

        [PSCustomObject]@{
            ComputerName   = $computerName
            UserName       = $userName
            Manufacturer   = $cs.Manufacturer
            Model          = $cs.Model
            SerialNumber   = $serialNumber
            OsCaption      = $os.Caption
            OsVersion      = $os.Version
            OsBuild        = $os.BuildNumber
            Architecture   = $os.OSArchitecture
            CpuName        = ($cpu.Name -replace '\s+', ' ').Trim()
            CpuCores       = $cpu.NumberOfCores
            CpuLogical     = $cpu.NumberOfLogicalProcessors
            TotalRamGB     = $totalRamGB
            UsedRamGB      = $usedRamGB
            FreeRamGB      = $freeRamGB
            UsedRamPercent = $usedRamPercent
            RamStatus      = $ramStatus
            LastBootTime   = $os.LastBootUpTime.ToString('dd.MM.yyyy HH:mm')
            Uptime         = $uptimeText
            Disks          = @($disks)
            Status         = if (($disks.Status -contains 'CRIT') -or ($ramStatus -eq 'CRIT')) {
                'CRIT'
            }
            elseif (($disks.Status -contains 'WARN') -or ($ramStatus -eq 'WARN')) {
                'WARN'
            }
            else {
                'OK'
            }
        }
    }
    catch {
        Write-Warning "Fehler bei der Systemanalyse: $($_.Exception.Message)"
        return [PSCustomObject]@{
            ComputerName = if ($Anonymize) { 'CLIENT-WIN11-01' } else { $env:COMPUTERNAME }
            Error        = $_.Exception.Message
            Status       = 'CRIT'
        }
    }
}
