<#
.SYNOPSIS
    Prüft den Sicherheits- und Dienststatus eines Windows-11-Clients.
.DESCRIPTION
    Ermittelt Windows-Defender-Status, Windows-Firewall-Profile, BitLocker-Status
    sowie den Zustand wichtiger Systemdienste. Läuft auch ohne Administratorrechte stabil.
#>

function Get-SecurityStatus {
    [CmdletBinding()]
    param (
        [Parameter()]
        [string[]]$CriticalServices = @('WinDefend', 'Dhcp', 'Dnscache', 'wuauserv', 'EventLog', 'MpsSvc')
    )

    $ErrorActionPreference = 'Stop'

    # 1. Windows Defender prüfen
    $defenderInfo = $null
    try {
        $mp = Get-MpComputerStatus
        $sigAgeDays = $mp.AntivirusSignatureAge
        $defStatus = 'OK'

        if (-not $mp.RealTimeProtectionEnabled -or -not $mp.AntivirusEnabled) {
            $defStatus = 'CRIT'
        }
        elseif ($sigAgeDays -gt 7) {
            $defStatus = 'WARN'
        }

        $defenderInfo = [PSCustomObject]@{
            AntivirusEnabled  = $mp.AntivirusEnabled
            RealTimeEnabled   = $mp.RealTimeProtectionEnabled
            SignatureVersion  = $mp.AntivirusSignatureVersion
            SignatureAgeDays  = $sigAgeDays
            Status            = $defStatus
            Details           = if ($defStatus -eq 'OK') { 'Aktiv & aktuell' } else { 'Prüfung erforderlich' }
        }
    }
    catch {
        $defenderInfo = [PSCustomObject]@{
            AntivirusEnabled  = $null
            RealTimeEnabled   = $null
            SignatureVersion  = '-'
            SignatureAgeDays  = $null
            Status            = 'INFO'
            Details           = 'Nicht abrufbar (evtl. Drittanbieter-AV oder fehlende Rechte)'
        }
    }

    # 2. Windows Firewall-Profile prüfen
    $firewallProfiles = @()
    try {
        $fwProfiles = Get-NetFirewallProfile
        foreach ($fw in $fwProfiles) {
            $firewallProfiles += [PSCustomObject]@{
                Name    = $fw.Name
                Enabled = [bool]$fw.Enabled
                Status  = if ($fw.Enabled) { 'OK' } else { 'WARN' }
            }
        }
    }
    catch {
        $firewallProfiles += [PSCustomObject]@{
            Name    = 'Firewall'
            Enabled = $null
            Status  = 'INFO'
        }
    }

    # 3. BitLocker-Status prüfen (Systemlaufwerk)
    $bitLockerInfo = $null
    try {
        $blVolume = Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
        $blStatus = if ($blVolume.ProtectionStatus -eq 'On') { 'OK' } else { 'WARN' }
        $bitLockerInfo = [PSCustomObject]@{
            MountPoint       = $blVolume.MountPoint
            ProtectionStatus = $blVolume.ProtectionStatus.ToString()
            VolumeStatus     = $blVolume.VolumeStatus.ToString()
            EncryptionMethod = $blVolume.EncryptionMethod.ToString()
            Status           = $blStatus
            Details          = if ($blStatus -eq 'OK') { 'Laufwerk verschlüsselt' } else { 'BitLocker nicht aktiv' }
        }
    }
    catch {
        $bitLockerInfo = [PSCustomObject]@{
            MountPoint       = $env:SystemDrive
            ProtectionStatus = 'Unbekannt'
            VolumeStatus     = '-'
            EncryptionMethod = '-'
            Status           = 'INFO'
            Details          = 'Administratorrechte erforderlich'
        }
    }

    # 4. Kritische Windows-Dienste prüfen
    $services = @()
    foreach ($svcName in $CriticalServices) {
        try {
            $svc = Get-Service -Name $svcName -ErrorAction Stop
            $svcStatus = if ($svc.Status -eq 'Running') { 'OK' } elseif ($svcName -eq 'wuauserv') { 'INFO' } else { 'WARN' }

            $services += [PSCustomObject]@{
                Name        = $svc.Name
                DisplayName = $svc.DisplayName
                State       = $svc.Status.ToString()
                StartType   = $svc.StartType.ToString()
                Status      = $svcStatus
            }
        }
        catch {
            $services += [PSCustomObject]@{
                Name        = $svcName
                DisplayName = 'Nicht gefunden'
                State       = 'Missing'
                StartType   = '-'
                Status      = 'INFO'
            }
        }
    }

    # Gesamtstatus berechnen
    $allStatuses = @($defenderInfo.Status, $bitLockerInfo.Status) + @($firewallProfiles.Status) + @($services.Status)
    $overallStatus = 'OK'
    if ($allStatuses -contains 'CRIT') {
        $overallStatus = 'CRIT'
    }
    elseif ($allStatuses -contains 'WARN') {
        $overallStatus = 'WARN'
    }

    [PSCustomObject]@{
        Defender         = $defenderInfo
        FirewallProfiles = @($firewallProfiles)
        BitLocker        = $bitLockerInfo
        Services         = @($services)
        Status           = $overallStatus
    }
}
