# ps-client-diagnostics

![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207%2B-5391FE?logo=powershell&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6?logo=windows&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-22c55e)

Ein modulares **PowerShell-Diagnose- und Reporting-Tool** für den 1st- und 2nd-Level-IT-Support unter Windows 10/11.  
Es erfasst auf Knopfdruck die wichtigsten System-, Netzwerk-, Sicherheits- und Event-Log-Daten eines Clients, bewertet sie nach Ampel-Schwellenwerten (`OK` / `WARN` / `CRIT`) und erzeugt einen **offline-fähigen HTML-Bericht** sowie optional einen **JSON-Export**.

---

## Warum dieses Projekt?

Im IT-Support kostet die erste Fehleraufnahme an Benutzer-Arbeitsplätzen oft unnötig Zeit: IP-Konfiguration prüfen, Gateway pingen, DNS testen, Speicherplatz checken, Defender-Status kontrollieren und das Event-Log nach Fehlern durchsuchen.  
Dieses Tool bündelt alle Standardprüfungen in einem reproduzierbaren PowerShell-Skript – ohne externe Module oder Internetabhängigkeit für das Dashboard.

---

## Features

- **System & Ressourcen (`Get-SystemHealth`):** OS-Build, Hardware-Modell, CPU, Uptime, RAM-Auslastung und lokale Laufwerke mit konfigurierbaren Warn-/Kritisch-Schwellenwerten.
- **Netzwerk & Konnektivität (`Test-NetworkHealth`):** Aktive IPv4-Adapter (IP/CIDR, Gateway, DNS), automatischer Gateway- & Internet-Ping inkl. Latenz, DNS-Auflösung (`A`-Records) und TCP-Port-Checks (z. B. `443`, `53`).
- **Sicherheit & Dienste (`Get-SecurityStatus`):** Microsoft-Defender-Status (Echtzeitschutz & Signaturalter), Windows-Firewall-Profile, BitLocker-Status (sofern mit Adminrechten ausgeführt) sowie Prüfung kritischer Windows-Dienste.
- **Event-Log-Analyse (`Get-RecentErrors`):** Filtert kritische Fehler (`Critical` & `Error`) aus `System` und `Application` der letzten 24 Stunden.
- **Offline-HTML-Bericht (`Export-HtmlReport`):** Übersichtlicher HTML5-Bericht im dunklen Design ohne externe CSS- oder JavaScript-Abhängigkeiten.
- **Anonymisierungsmodus (`-Anonymize`):** Maskiert Hostnamen, Benutzer, Seriennummer und lokale IP-Adressen – ideal für Dokumentation, Screenshots oder externe Support-Tickets.

---

## Projektstruktur

```text
ps-client-diagnostics/
├── config/
│   └── targets.example.json       # Konfigurierbare Ping-/DNS-/Port-Ziele & Schwellenwerte
├── docs/
│   └── architecture.md            # Datenfluss & technische Design-Entscheidungen
├── src/
│   ├── Invoke-ClientDiagnostics.ps1
│   └── Modules/
│       ├── Get-SystemHealth.ps1
│       ├── Test-NetworkHealth.ps1
│       ├── Get-SecurityStatus.ps1
│       ├── Get-RecentErrors.ps1
│       └── Export-HtmlReport.ps1
├── .gitignore
├── LICENSE
└── README.md
```

---

## Voraussetzungen

- Windows 10 oder Windows 11
- Windows PowerShell 5.1 oder PowerShell 7+
- Optional: **Administratorrechte** für vollständige BitLocker-Informationen (alle übrigen Prüfungen laufen auch als Standardbenutzer stabil)

---

## Verwendung

Repository klonen und das Skript aus dem Projektordner heraus starten:

```powershell
# Standard-Diagnose (erzeugt HTML-Bericht unter .\reports)
.\src\Invoke-ClientDiagnostics.ps1

# Diagnose ausführen und HTML-Bericht direkt im Browser öffnen
.\src\Invoke-ClientDiagnostics.ps1 -OpenReport

# Anonymisierter Bericht inkl. JSON-Export (ideal für Screenshots / Tickets)
.\src\Invoke-ClientDiagnostics.ps1 -Anonymize -ExportJson -OpenReport

# Eigene Konfigurationsdatei verwenden
.\src\Invoke-ClientDiagnostics.ps1 -ConfigPath .\config\targets.local.json
```

### Beispiel-Konsolenausgabe

```text
============================================================
  ps-client-diagnostics – Automatisierte Client-Analyse
============================================================
[1/4] Prüfe System, Hardware & Speicher...
[2/4] Prüfe Netzwerkadapter, Ping, DNS & TCP-Ports...
[3/4] Prüfe Defender, Firewall, BitLocker & Dienste...
[4/4] Analysiere Windows Event-Logs...

Zusammenfassung:
  System & Ressourcen          [OK]
  Netzwerk & Konnektivität     [OK]
  Sicherheit & Dienste         [OK]
  Windows Event-Log            [WARN]
------------------------------------------------------------
  Gesamtstatus                 [WARN]

HTML-Bericht : C:\...\ps-client-diagnostics\reports\Diagnostics_CLIENT-WIN11-01_20261201_090000.html
```

Weitere technische Details zum Aufbau und Datenfluss findest du in [docs/architecture.md](docs/architecture.md).

---

## Konfiguration

Über `config/targets.example.json` lassen sich Prüfziele und Schwellenwerte ohne Code-Änderung anpassen (z. B. interne Firmen-Server, Domain-Controller oder RDP-/HTTPS-Ports). Für eigene interne Ziele einfach eine Kopie als `config/targets.local.json` anlegen – diese ist bereits in `.gitignore` hinterlegt.

---

## Geplante Erweiterungen

- [ ] Optionaler Check auf ausstehende Windows-Updates & Pending-Reboot-Status
- [ ] Export-Option für Intune-Device-Sync-Status (`dsregcmd /status` Auswertung)
- [ ] Pester-Unit-Tests für die einzelnen Diagnosemodule

---

## Autor

**Jan Behrend** – Angehender Fachinformatiker für Systemintegration (FISI)  
Fokus: Microsoft Endpoint Management (Intune, Entra ID, Defender), Windows-Administration & PowerShell-Automatisierung.
