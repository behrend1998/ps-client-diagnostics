<#
.SYNOPSIS
    Prüft Netzwerkadapter, Standard-Gateway, DNS-Auflösung, ICMP-Erreichbarkeit und TCP-Ports.
.DESCRIPTION
    Erfasst aktive IPv4-Netzwerkkonfigurationen und führt konfigurierbare Konnektivitätstests
    für die schnelle Eingrenzung von Netzwerkproblemen im 1st-/2nd-Level-Support durch.
#>

function Test-NetworkHealth {
    [CmdletBinding()]
    param (
        [Parameter()]
        [array]$PingTargets = @(),

        [Parameter()]
        [string[]]$DnsTargets = @(),

        [Parameter()]
        [array]$PortTargets = @(),

        [Parameter()]
        [switch]$Anonymize
    )

    $ErrorActionPreference = 'Stop'

    # Hilfsfunktion zum Maskieren lokaler IP-Adressen bei -Anonymize
    function Format-IpDisplay {
        param ([string]$IpAddress)
        if (-not $IpAddress) { return '-' }
        if (-not $Anonymize) { return $IpAddress }
        if ($IpAddress -match '^(\d+\.\d+)\.\d+\.\d+$') {
            return "$($Matches[1]).x.x"
        }
        return 'x.x.x.x'
    }

    # 1. Aktive Netzwerkadapter erfassen
    $adapters = @()
    try {
        $ipConfigs = Get-NetIPConfiguration | Where-Object { $null -ne $_.IPv4Address }
        foreach ($cfg in $ipConfigs) {
            $ipv4 = ($cfg.IPv4Address | Select-Object -First 1).IPAddress
            $prefix = ($cfg.IPv4Address | Select-Object -First 1).PrefixLength
            $gateway = ($cfg.IPv4DefaultGateway | Select-Object -First 1).NextHop
            $dnsList = @($cfg.DNSServer | Where-Object { $_.AddressFamily -eq 2 } | Select-Object -ExpandProperty ServerAddresses)

            $adapters += [PSCustomObject]@{
                InterfaceAlias = $cfg.InterfaceAlias
                Description    = $cfg.InterfaceDescription
                IPv4Address    = "$(Format-IpDisplay -IpAddress $ipv4)/$prefix"
                Gateway        = Format-IpDisplay -IpAddress $gateway
                DnsServers     = if ($dnsList.Count -gt 0) {
                    ($dnsList | ForEach-Object { Format-IpDisplay -IpAddress $_ }) -join ', '
                }
                else {
                    '-'
                }
                RawGateway     = $gateway
            }
        }
    }
    catch {
        Write-Warning "Netzwerkadapter konnten nicht ausgelesen werden: $($_.Exception.Message)"
    }

    # 2. Ping-Tests (inkl. Standard-Gateway, falls vorhanden)
    $pingResults = @()
    $allPingTargets = @()

    $primaryGateway = ($adapters | Where-Object { $_.RawGateway } | Select-Object -First 1).RawGateway
    if ($primaryGateway) {
        $allPingTargets += [PSCustomObject]@{
            Name        = 'Standard-Gateway'
            Host        = $primaryGateway
            DisplayHost = Format-IpDisplay -IpAddress $primaryGateway
        }
    }

    foreach ($t in $PingTargets) {
        $allPingTargets += [PSCustomObject]@{
            Name        = $t.Name
            Host        = $t.Host
            DisplayHost = $t.Host
        }
    }

    foreach ($target in $allPingTargets) {
        try {
            $ping = New-Object System.Net.NetworkInformation.Ping
            $reply = $ping.Send($target.Host, 2000)
            $isSuccess = ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)

            $pingResults += [PSCustomObject]@{
                Name      = $target.Name
                Target    = $target.DisplayHost
                Reachable = $isSuccess
                LatencyMs = if ($isSuccess) { $reply.RoundtripTime } else { $null }
                Status    = if ($isSuccess) { 'OK' } else { 'CRIT' }
                Details   = $reply.Status.ToString()
            }
        }
        catch {
            $pingResults += [PSCustomObject]@{
                Name      = $target.Name
                Target    = $target.DisplayHost
                Reachable = $false
                LatencyMs = $null
                Status    = 'CRIT'
                Details   = $_.Exception.Message
            }
        }
    }

    # 3. DNS-Auflösung testen
    $dnsResults = @()
    foreach ($domain in $DnsTargets) {
        try {
            $dnsParams = @{
                Name        = $domain
                Type        = 'A'
                ErrorAction = 'Stop'
            }
            $resolved = Resolve-DnsName @dnsParams | Where-Object { $_.QueryType -eq 'A' } | Select-Object -First 1
            $dnsResults += [PSCustomObject]@{
                Domain     = $domain
                ResolvedIP = if ($resolved) { $resolved.IPAddress } else { '-' }
                Status     = if ($resolved) { 'OK' } else { 'WARN' }
                Details    = if ($resolved) { 'Aufgelöst' } else { 'Kein A-Record gefunden' }
            }
        }
        catch {
            $dnsResults += [PSCustomObject]@{
                Domain     = $domain
                ResolvedIP = '-'
                Status     = 'CRIT'
                Details    = $_.Exception.Message
            }
        }
    }

    # 4. TCP-Port-Checks (schneller Socket-Test mit 2s Timeout)
    $portResults = @()
    foreach ($pt in $PortTargets) {
        $tcpClient = $null
        try {
            $tcpClient = New-Object System.Net.Sockets.TcpClient
            $asyncResult = $tcpClient.BeginConnect($pt.Host, [int]$pt.Port, $null, $null)
            $connected = $asyncResult.AsyncWaitHandle.WaitOne(2000, $false)

            if ($connected -and $tcpClient.Connected) {
                $tcpClient.EndConnect($asyncResult)
                $portResults += [PSCustomObject]@{
                    Name      = $pt.Name
                    Host      = $pt.Host
                    Port      = [int]$pt.Port
                    Open      = $true
                    Status    = 'OK'
                    Details   = 'Verbindung erfolgreich'
                }
            }
            else {
                $portResults += [PSCustomObject]@{
                    Name      = $pt.Name
                    Host      = $pt.Host
                    Port      = [int]$pt.Port
                    Open      = $false
                    Status    = 'CRIT'
                    Details   = 'Timeout / Port nicht erreichbar'
                }
            }
        }
        catch {
            $portResults += [PSCustomObject]@{
                Name      = $pt.Name
                Host      = $pt.Host
                Port      = [int]$pt.Port
                Open      = $false
                Status    = 'CRIT'
                Details   = $_.Exception.Message
            }
        }
        finally {
            if ($null -ne $tcpClient) {
                $tcpClient.Dispose()
            }
        }
    }

    # Gesamtstatus berechnen
    $allStatuses = @($pingResults.Status) + @($dnsResults.Status) + @($portResults.Status)
    $overallStatus = 'OK'
    if ($adapters.Count -eq 0 -or ($allStatuses -contains 'CRIT')) {
        $overallStatus = 'WARN'
        if (($pingResults | Where-Object { $_.Status -eq 'OK' }).Count -eq 0 -and $pingResults.Count -gt 0) {
            $overallStatus = 'CRIT'
        }
    }
    elseif ($allStatuses -contains 'WARN') {
        $overallStatus = 'WARN'
    }

    [PSCustomObject]@{
        Adapters    = @($adapters | Select-Object InterfaceAlias, Description, IPv4Address, Gateway, DnsServers)
        PingResults = @($pingResults)
        DnsResults  = @($dnsResults)
        PortResults = @($portResults)
        Status      = $overallStatus
    }
}
