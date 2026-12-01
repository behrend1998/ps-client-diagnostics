# Architektur & Aufbau

## Datenfluss

```mermaid
flowchart LR
    A["config/targets.example.json"] --> B["Invoke-ClientDiagnostics.ps1"]
    B --> C["Get-SystemHealth.ps1"]
    B --> D["Test-NetworkHealth.ps1"]
    B --> E["Get-SecurityStatus.ps1"]
    B --> F["Get-RecentErrors.ps1"]
    C & D & E & F --> G["Diagnose-Gesamtobjekt (PSCustomObject)"]
    G --> H["Konsole (Ampel-Summary)"]
    G --> I["Export-HtmlReport.ps1 (HTML5 Dashboard)"]
    G --> J["Optional: JSON-Export"]
```

## Design-Entscheidungen

- **Modularer Aufbau:** Jeder Prüfbereich (System, Netzwerk, Sicherheit, Event-Log, Reporting) ist in einer eigenen Funktion unter `src/Modules/` gekapselt. Dadurch lassen sich einzelne Prüfungen leicht testen oder um neue Module (z. B. Intune-Sync-Status oder Windows-Update-Historie) erweitern.
- **Keine externen Abhängigkeiten:** Das Tool nutzt ausschließlich native Windows-PowerShell-Bordmittel (`Get-CimInstance`, `Get-NetIPConfiguration`, `Resolve-DnsName`, `Get-WinEvent`, `.NET`-Sockets) und erzeugt ein selbstständiges HTML-Dokument ohne CDN-Links.
- **Fehlertoleranz ohne Adminrechte:** Abfragen, die erhöhte Rechte benötigen (z. B. `Get-BitLockerVolume`), werden über `try/catch` abgefangen und sauber als `INFO` markiert, statt die gesamte Diagnose abzubrechen.
- **Privacy-by-Design (`-Anonymize`):** Sensible Client-Daten wie Hostname, Benutzername, Seriennummer und lokale IPv4-Adressen können per Parameter maskiert werden, bevor ein Bericht geteilt oder dokumentiert wird.
