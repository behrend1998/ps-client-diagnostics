<#
.SYNOPSIS
    Erzeugt einen übersichtlichen, offline-fähigen HTML-Diagnosebericht.
.DESCRIPTION
    Wandelt das gesammelte Diagnose-Objekt in ein responsives HTML5-Dashboard mit
    Status-Badges, Speicherbalken und strukturierten Tabellen um.
#>

function Export-HtmlReport {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [PSCustomObject]$DiagnosticData,

        [Parameter(Mandatory)]
        [string]$OutputPath
    )

    $ErrorActionPreference = 'Stop'

    function ConvertTo-SafeHtml {
        param ([AllowNull()][object]$Value)
        if ($null -eq $Value) { return '-' }
        return [System.Net.WebUtility]::HtmlEncode([string]$Value)
    }

    function Get-StatusBadge {
        param ([string]$Status)
        switch ($Status) {
            'OK'   { return '<span class="badge badge-ok">OK</span>' }
            'WARN' { return '<span class="badge badge-warn">WARNUNG</span>' }
            'CRIT' { return '<span class="badge badge-crit">KRITISCH</span>' }
            default { return '<span class="badge badge-info">INFO</span>' }
        }
    }

    $sys = $DiagnosticData.System
    $net = $DiagnosticData.Network
    $sec = $DiagnosticData.Security
    $evt = $DiagnosticData.Events

    # Laufwerke als HTML-Zeilen
    $diskRows = foreach ($d in $sys.Disks) {
        $usedPercent = [math]::Round(100 - $d.FreePercent, 1)
        $barClass = switch ($d.Status) { 'CRIT' { 'bar-crit' } 'WARN' { 'bar-warn' } default { 'bar-ok' } }
        "<tr>
            <td><strong>$(ConvertTo-SafeHtml $d.Drive)</strong> ($(ConvertTo-SafeHtml $d.Label))</td>
            <td>$(ConvertTo-SafeHtml $d.FreeGB) GB / $(ConvertTo-SafeHtml $d.SizeGB) GB</td>
            <td>
                <div class='progress'><div class='progress-fill $barClass' style='width: ${usedPercent}%'></div></div>
                <small>$(ConvertTo-SafeHtml $d.FreePercent)% frei</small>
            </td>
            <td>$(Get-StatusBadge -Status $d.Status)</td>
        </tr>"
    }

    # Netzwerkadapter
    $adapterRows = if ($net.Adapters.Count -gt 0) {
        foreach ($a in $net.Adapters) {
            "<tr>
                <td><strong>$(ConvertTo-SafeHtml $a.InterfaceAlias)</strong><br><small>$(ConvertTo-SafeHtml $a.Description)</small></td>
                <td><code>$(ConvertTo-SafeHtml $a.IPv4Address)</code></td>
                <td><code>$(ConvertTo-SafeHtml $a.Gateway)</code></td>
                <td><code>$(ConvertTo-SafeHtml $a.DnsServers)</code></td>
            </tr>"
        }
    }
    else {
        "<tr><td colspan='4'>Keine aktiven IPv4-Adapter gefunden.</td></tr>"
    }

    # Ping-Ergebnisse
    $pingRows = foreach ($p in $net.PingResults) {
        $latency = if ($null -ne $p.LatencyMs) { "$($p.LatencyMs) ms" } else { '-' }
        "<tr>
            <td>$(ConvertTo-SafeHtml $p.Name)</td>
            <td><code>$(ConvertTo-SafeHtml $p.Target)</code></td>
            <td>$(ConvertTo-SafeHtml $latency)</td>
            <td>$(ConvertTo-SafeHtml $p.Details)</td>
            <td>$(Get-StatusBadge -Status $p.Status)</td>
        </tr>"
    }

    # DNS-Ergebnisse
    $dnsRows = foreach ($d in $net.DnsResults) {
        "<tr>
            <td>$(ConvertTo-SafeHtml $d.Domain)</td>
            <td><code>$(ConvertTo-SafeHtml $d.ResolvedIP)</code></td>
            <td>$(ConvertTo-SafeHtml $d.Details)</td>
            <td>$(Get-StatusBadge -Status $d.Status)</td>
        </tr>"
    }

    # TCP-Port-Ergebnisse
    $portRows = foreach ($pt in $net.PortResults) {
        "<tr>
            <td>$(ConvertTo-SafeHtml $pt.Name)</td>
            <td><code>$(ConvertTo-SafeHtml $pt.Host):$(ConvertTo-SafeHtml $pt.Port)</code></td>
            <td>$(ConvertTo-SafeHtml $pt.Details)</td>
            <td>$(Get-StatusBadge -Status $pt.Status)</td>
        </tr>"
    }

    # Firewall-Profile
    $fwRows = foreach ($fw in $sec.FirewallProfiles) {
        $stateText = if ($fw.Enabled -eq $true) { 'Aktiv' } elseif ($fw.Enabled -eq $false) { 'Deaktiviert' } else { 'Unbekannt' }
        "<tr>
            <td>$(ConvertTo-SafeHtml $fw.Name)</td>
            <td>$stateText</td>
            <td>$(Get-StatusBadge -Status $fw.Status)</td>
        </tr>"
    }

    # Kritische Dienste
    $svcRows = foreach ($s in $sec.Services) {
        "<tr>
            <td><code>$(ConvertTo-SafeHtml $s.Name)</code></td>
            <td>$(ConvertTo-SafeHtml $s.DisplayName)</td>
            <td>$(ConvertTo-SafeHtml $s.State)</td>
            <td>$(ConvertTo-SafeHtml $s.StartType)</td>
            <td>$(Get-StatusBadge -Status $s.Status)</td>
        </tr>"
    }

    # Event-Log-Einträge
    $eventRows = if ($evt.Events.Count -gt 0) {
        foreach ($e in $evt.Events) {
            $lvlBadge = if ($e.Level -eq 'Critical') { '<span class="badge badge-crit">CRITICAL</span>' } else { '<span class="badge badge-warn">ERROR</span>' }
            "<tr>
                <td style='white-space:nowrap;'>$(ConvertTo-SafeHtml $e.TimeCreated)</td>
                <td>$(ConvertTo-SafeHtml $e.LogName)</td>
                <td>$lvlBadge</td>
                <td><code>$(ConvertTo-SafeHtml $e.EventId)</code></td>
                <td>$(ConvertTo-SafeHtml $e.Provider)</td>
                <td>$(ConvertTo-SafeHtml $e.Message)</td>
            </tr>"
        }
    }
    else {
        "<tr><td colspan='6'>Keine kritischen Fehler oder Fehlermeldungen in den letzten $($evt.LookbackHours) Stunden gefunden.</td></tr>"
    }

    $ramBarClass = switch ($sys.RamStatus) { 'CRIT' { 'bar-crit' } 'WARN' { 'bar-warn' } default { 'bar-ok' } }

    $html = @"
<!DOCTYPE html>
<html lang="de">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Windows Client Diagnosebericht – $(ConvertTo-SafeHtml $sys.ComputerName)</title>
    <style>
        :root {
            --bg: #0f172a;
            --surface: #1e293b;
            --surface-alt: #263348;
            --border: #334155;
            --text: #f1f5f9;
            --muted: #94a3b8;
            --accent: #38bdf8;
            --ok: #22c55e;
            --warn: #f59e0b;
            --crit: #ef4444;
            --info: #64748b;
        }
        * { box-sizing: border-box; }
        body {
            margin: 0;
            padding: 24px;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            background: var(--bg);
            color: var(--text);
            line-height: 1.5;
        }
        .container { max-width: 1200px; margin: 0 auto; }
        header {
            display: flex;
            flex-wrap: wrap;
            justify-content: space-between;
            align-items: center;
            gap: 16px;
            padding: 20px 24px;
            background: var(--surface);
            border: 1px solid var(--border);
            border-radius: 12px;
            margin-bottom: 20px;
        }
        header h1 { margin: 0; font-size: 1.45rem; color: var(--text); }
        header p { margin: 4px 0 0; color: var(--muted); font-size: 0.9rem; }
        .kpi-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
            gap: 16px;
            margin-bottom: 20px;
        }
        .kpi-card {
            background: var(--surface);
            border: 1px solid var(--border);
            border-radius: 12px;
            padding: 16px 20px;
            display: flex;
            justify-content: space-between;
            align-items: center;
        }
        .kpi-card .label { color: var(--muted); font-size: 0.85rem; }
        .kpi-card .value { font-size: 1.15rem; font-weight: 600; margin-top: 4px; }
        section {
            background: var(--surface);
            border: 1px solid var(--border);
            border-radius: 12px;
            padding: 20px 24px;
            margin-bottom: 20px;
        }
        section h2 {
            margin: 0 0 16px;
            font-size: 1.15rem;
            border-bottom: 1px solid var(--border);
            padding-bottom: 10px;
            display: flex;
            justify-content: space-between;
            align-items: center;
        }
        h3 { margin: 18px 0 10px; font-size: 0.98rem; color: var(--accent); }
        .info-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
            gap: 12px;
            margin-bottom: 16px;
        }
        .info-item {
            background: var(--surface-alt);
            padding: 12px 14px;
            border-radius: 8px;
            border: 1px solid var(--border);
        }
        .info-item span { display: block; color: var(--muted); font-size: 0.8rem; }
        .info-item strong { font-size: 0.95rem; }
        table {
            width: 100%;
            border-collapse: collapse;
            font-size: 0.88rem;
            margin-bottom: 12px;
        }
        th, td {
            text-align: left;
            padding: 10px 12px;
            border-bottom: 1px solid var(--border);
            vertical-align: top;
        }
        th { color: var(--muted); font-weight: 600; background: rgba(15, 23, 42, 0.45); }
        tr:hover td { background: rgba(56, 189, 248, 0.05); }
        code {
            background: rgba(15, 23, 42, 0.7);
            padding: 2px 6px;
            border-radius: 4px;
            font-family: Consolas, monospace;
            font-size: 0.85em;
            color: #7dd3fc;
        }
        .badge {
            display: inline-block;
            padding: 3px 10px;
            border-radius: 999px;
            font-size: 0.75rem;
            font-weight: 700;
            letter-spacing: 0.03em;
        }
        .badge-ok { background: rgba(34, 197, 94, 0.18); color: #4ade80; border: 1px solid rgba(34, 197, 94, 0.4); }
        .badge-warn { background: rgba(245, 158, 11, 0.18); color: #fbbf24; border: 1px solid rgba(245, 158, 11, 0.4); }
        .badge-crit { background: rgba(239, 68, 68, 0.18); color: #f87171; border: 1px solid rgba(239, 68, 68, 0.4); }
        .badge-info { background: rgba(100, 116, 139, 0.2); color: #cbd5e1; border: 1px solid rgba(100, 116, 139, 0.4); }
        .progress {
            width: 100%;
            height: 8px;
            background: #0f172a;
            border-radius: 999px;
            overflow: hidden;
            margin-bottom: 4px;
        }
        .progress-fill { height: 100%; border-radius: 999px; }
        .bar-ok { background: var(--ok); }
        .bar-warn { background: var(--warn); }
        .bar-crit { background: var(--crit); }
        footer {
            text-align: center;
            color: var(--muted);
            font-size: 0.8rem;
            margin-top: 24px;
        }
        @media (max-width: 720px) {
            body { padding: 12px; }
            table { display: block; overflow-x: auto; }
        }
    </style>
</head>
<body>
<div class="container">
    <header>
        <div>
            <h1>Windows Client Diagnosebericht</h1>
            <p>Host: <strong>$(ConvertTo-SafeHtml $sys.ComputerName)</strong> &middot; Benutzer: $(ConvertTo-SafeHtml $sys.UserName) &middot; Erstellt: $(ConvertTo-SafeHtml $DiagnosticData.Timestamp)</p>
        </div>
        <div>
            $(Get-StatusBadge -Status $DiagnosticData.OverallStatus)
        </div>
    </header>

    <div class="kpi-grid">
        <div class="kpi-card">
            <div>
                <div class="label">System &amp; Ressourcen</div>
                <div class="value">RAM $(ConvertTo-SafeHtml $sys.UsedRamPercent)% belegt</div>
            </div>
            $(Get-StatusBadge -Status $sys.Status)
        </div>
        <div class="kpi-card">
            <div>
                <div class="label">Netzwerk &amp; Konnektivität</div>
                <div class="value">$($net.Adapters.Count) Adapter aktiv</div>
            </div>
            $(Get-StatusBadge -Status $net.Status)
        </div>
        <div class="kpi-card">
            <div>
                <div class="label">Sicherheit &amp; Dienste</div>
                <div class="value">Defender &amp; Firewall</div>
            </div>
            $(Get-StatusBadge -Status $sec.Status)
        </div>
        <div class="kpi-card">
            <div>
                <div class="label">Event-Log ($($evt.LookbackHours)h)</div>
                <div class="value">$($evt.CriticalCount) Kritisch / $($evt.ErrorCount) Fehler</div>
            </div>
            $(Get-StatusBadge -Status $evt.Status)
        </div>
    </div>

    <section>
        <h2>1. System &amp; Hardware $(Get-StatusBadge -Status $sys.Status)</h2>
        <div class="info-grid">
            <div class="info-item"><span>Betriebssystem</span><strong>$(ConvertTo-SafeHtml $sys.OsCaption) (Build $(ConvertTo-SafeHtml $sys.OsBuild))</strong></div>
            <div class="info-item"><span>Hersteller / Modell</span><strong>$(ConvertTo-SafeHtml $sys.Manufacturer) $(ConvertTo-SafeHtml $sys.Model)</strong></div>
            <div class="info-item"><span>Prozessor</span><strong>$(ConvertTo-SafeHtml $sys.CpuName) ($($sys.CpuCores) Kerne / $($sys.CpuLogical) Threads)</strong></div>
            <div class="info-item"><span>Laufzeit (Uptime)</span><strong>$(ConvertTo-SafeHtml $sys.Uptime) (Boot: $(ConvertTo-SafeHtml $sys.LastBootTime))</strong></div>
            <div class="info-item">
                <span>Arbeitsspeicher (RAM)</span>
                <strong>$(ConvertTo-SafeHtml $sys.UsedRamGB) GB / $(ConvertTo-SafeHtml $sys.TotalRamGB) GB ($(ConvertTo-SafeHtml $sys.UsedRamPercent)%)</strong>
                <div class="progress" style="margin-top:6px;"><div class="progress-fill $ramBarClass" style="width: $($sys.UsedRamPercent)%"></div></div>
            </div>
            <div class="info-item"><span>Seriennummer</span><strong>$(ConvertTo-SafeHtml $sys.SerialNumber)</strong></div>
        </div>
        <h3>Lokale Laufwerke</h3>
        <table>
            <thead><tr><th>Laufwerk</th><th>Frei / Gesamt</th><th>Belegung</th><th>Status</th></tr></thead>
            <tbody>$($diskRows -join "`n")</tbody>
        </table>
    </section>

    <section>
        <h2>2. Netzwerk &amp; Konnektivität $(Get-StatusBadge -Status $net.Status)</h2>
        <h3>Aktive IPv4-Adapter</h3>
        <table>
            <thead><tr><th>Interface</th><th>IPv4 / CIDR</th><th>Gateway</th><th>DNS-Server</th></tr></thead>
            <tbody>$($adapterRows -join "`n")</tbody>
        </table>

        <h3>ICMP / Ping-Prüfung</h3>
        <table>
            <thead><tr><th>Zielname</th><th>Host</th><th>Latenz</th><th>Ergebnis</th><th>Status</th></tr></thead>
            <tbody>$($pingRows -join "`n")</tbody>
        </table>

        <h3>DNS-Namensauflösung</h3>
        <table>
            <thead><tr><th>Domain</th><th>Aufgelöste IP</th><th>Details</th><th>Status</th></tr></thead>
            <tbody>$($dnsRows -join "`n")</tbody>
        </table>

        <h3>TCP-Port-Prüfung</h3>
        <table>
            <thead><tr><th>Dienst</th><th>Ziel:Port</th><th>Details</th><th>Status</th></tr></thead>
            <tbody>$($portRows -join "`n")</tbody>
        </table>
    </section>

    <section>
        <h2>3. Sicherheit &amp; Systemdienste $(Get-StatusBadge -Status $sec.Status)</h2>
        <div class="info-grid">
            <div class="info-item">
                <span>Microsoft Defender</span>
                <strong>$(ConvertTo-SafeHtml $sec.Defender.Details)</strong>
                <div style="margin-top:4px; color:var(--muted); font-size:0.82rem;">Signatur: $(ConvertTo-SafeHtml $sec.Defender.SignatureVersion) (Alter: $(ConvertTo-SafeHtml $sec.Defender.SignatureAgeDays) Tage)</div>
                <div style="margin-top:6px;">$(Get-StatusBadge -Status $sec.Defender.Status)</div>
            </div>
            <div class="info-item">
                <span>BitLocker ($(ConvertTo-SafeHtml $sec.BitLocker.MountPoint))</span>
                <strong>$(ConvertTo-SafeHtml $sec.BitLocker.Details)</strong>
                <div style="margin-top:4px; color:var(--muted); font-size:0.82rem;">Status: $(ConvertTo-SafeHtml $sec.BitLocker.ProtectionStatus) &middot; Methode: $(ConvertTo-SafeHtml $sec.BitLocker.EncryptionMethod)</div>
                <div style="margin-top:6px;">$(Get-StatusBadge -Status $sec.BitLocker.Status)</div>
            </div>
        </div>

        <h3>Windows Firewall-Profile</h3>
        <table>
            <thead><tr><th>Profil</th><th>Zustand</th><th>Status</th></tr></thead>
            <tbody>$($fwRows -join "`n")</tbody>
        </table>

        <h3>Wichtige Systemdienste</h3>
        <table>
            <thead><tr><th>Dienstname</th><th>Anzeigename</th><th>Status</th><th>Starttyp</th><th>Bewertung</th></tr></thead>
            <tbody>$($svcRows -join "`n")</tbody>
        </table>
    </section>

    <section>
        <h2>4. Windows Event-Log (Letzte $($evt.LookbackHours) Stunden) $(Get-StatusBadge -Status $evt.Status)</h2>
        <table>
            <thead><tr><th>Zeitpunkt</th><th>Protokoll</th><th>Level</th><th>Event-ID</th><th>Quelle</th><th>Meldung</th></tr></thead>
            <tbody>$($eventRows -join "`n")</tbody>
        </table>
    </section>

    <footer>
        Erstellt mit <strong>Win11-Client-Diagnostics</strong> (PowerShell $($DiagnosticData.PSVersion)) &middot; Modus: $(if ($DiagnosticData.Anonymized) { 'Anonymisiert' } else { 'Standard' })
    </footer>
</div>
</body>
</html>
"@

    $outputDir = Split-Path -Path $OutputPath -Parent
    if ($outputDir -and -not (Test-Path -Path $outputDir)) {
        New-Item -Path $outputDir -ItemType Directory -Force | Out-Null
    }

    $utf8WithBom = New-Object System.Text.UTF8Encoding($true)
    [System.IO.File]::WriteAllText($OutputPath, $html, $utf8WithBom)
    return $OutputPath
}
