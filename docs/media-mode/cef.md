# Mediamodus met geïntegreerd Chromium

Deze proef op `feature/media-mode-cef-poc` gebruikt Godot CEF 2.2.1 met CEF 156.0.31 op Godot 4.7.2. Chromium tekent als een Godot-textuur in de bestaande trainings-HUD. Velodrome gebruikt de Compatibility-renderer, dus de proef gebruikt softwarematige browserweergave. **Media**, **Piste**, **Stop training** en de inklapbare grafiek werken via dezelfde trainingssessie.

## Starten

1. Pak de map `dist/addons/godot_cef` uit de volledige release-zip uit naar `game/addons/godot_cef`. Gebruik in deze proefcheckout alleen de CEF-addon. De kleinere Store-zip biedt de instelling **Godot CEF Setup** om alleen de benodigde platformruntime te downloaden.
2. Importeer met `godot --headless --path game --editor --import` en start daarna een nieuw Godot-proces met `godot --path game`.
3. Start een ERG-workout en klik op **Media**. Kies een aanbieder of voer een HTTPS-adres in.

[Godot CEF 2.2.1](https://github.com/dsh0416/godot-cef/releases/tag/v2.2.1) · [Runtime-installatie](https://godotcef.org/api/runtime-installation)

## Linux x86-64

- De integratietest schakelde tussen media en piste, klapte de grafiek in en uit, controleerde de FTP-panelen en behield de trainerlease. Stoppen leverde via de bestaande recorder een FIT-bestand op met opneembare testtelemetrie.
- Een lokale VP9/WebM-video speelde tijdens ERG. De videotijd liep van 2,2 naar 8,2 seconden, met een actieve trainerlease.
- De Sporza-pagina laadde in de geïntegreerde speler. Na een klik op afspelen meldde Sporza **Schakel videobeveiliging (DRM) in**. De gesimuleerde training liep door.
- Op Sporza zelf en op de beveiligde loopback-origin ondersteunde Chromium ClearKey. De EME-tests voor Widevine, PlayReady en FairPlay gaven `NotSupportedError`. Deze build bood VP9 aan en rapporteerde geen ondersteuning voor H.264.
- De uitgepakte Linux x86-64-addon besloeg circa 632 MB, inclusief Chromium. Het volledige release-archief met alle platforms is 1,11 GB. Een Windows- of macOS-runtimeproef en vergelijkende prestatiemeting staan open.

De upstream versie initialiseert Chromium met `no_sandbox: true`. De proef draaide geïsoleerd in de cloudomgeving. Voor Sporza gebruikte Chromium een tijdelijke certificaatdatabase met het cloudcertificaat en actieve TLS-validatie. Voor distributie van een ingebouwde browser voor externe pagina's moet de Chromium-sandbox worden opgelost. [Upstream CEF-initialisatie](https://github.com/dsh0416/godot-cef/blob/v2.2.1/crates/gdcef/src/cef_init.rs#L308)
