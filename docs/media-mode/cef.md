# Mediamodus met geïntegreerd Chromium

Deze proef op `feature/media-mode-cef-poc` gebruikt Godot CEF 2.2.1 met CEF 156.0.31 op Godot 4.7.2. Chromium tekent als een Godot-textuur in de bestaande trainings-HUD. Velodrome gebruikt de Compatibility-renderer, dus de proef gebruikt softwarematige browserweergave. **Media**, **Piste**, **Stop training** en de inklapbare grafiek werken via dezelfde trainingssessie.

## Windows x64-testbuild

[Download Velodrome Mediamodus voor Windows x64 (339 MB)](../../downloads/Velodrome-Mediamodus-Windows-x64.zip). Open de link op GitHub en kies **Download**. Pak de volledige ZIP uit en start `Velodrome.exe`. De Sporza-link en instructies voor de virtuele bridge staan in `LEESMIJ.txt`.

De Windows-export gebruikt Godot CEF 2.1.1 met CEF 154.0.34, H.264 en AAC. De Windows-proef bevestigde YouTube-beeld en bracht twee problemen aan het licht: stille video's en Enter in het zoekveld dat de training stopte.

De bijgewerkte export stuurt browseraudio via Godots audio-uitgang en geeft het webveld voorrang bij toetsenbordinvoer. Voor Godot CEF 2.1.1 is ook de [Enter-correctie](../../packaging/windows-media-poc/godot-cef-enter.patch) nodig. Pas de patch toe op de broncode van 2.1.1 en bouw `gdcef.dll` opnieuw met CEF 154.0.34. Vanaf Godot CEF 2.2.1 zit de correctie voor Enter in de addon. Bevestig het YouTube-geluid en het zoeken tijdens een training op Windows met de vernieuwde ZIP.

## Starten

1. Pak de map `dist/addons/godot_cef` uit de volledige release-zip uit naar `game/addons/godot_cef`. Gebruik in deze proefcheckout alleen de CEF-addon. De kleinere Store-zip biedt de instelling **Godot CEF Setup** om alleen de benodigde platformruntime te downloaden.
2. Importeer met `godot --headless --path game --editor --import` en start daarna een nieuw Godot-proces met `godot --path game`.
3. Start een ERG-workout en klik op **Media**. Kies een aanbieder of voer een HTTPS-adres in.

[Godot CEF 2.2.1](https://github.com/dsh0416/godot-cef/releases/tag/v2.2.1) · [Runtime-installatie](https://godotcef.org/api/runtime-installation)

## Linux x86-64

- De integratietest schakelde tussen media en piste, klapte de grafiek in en uit, controleerde de FTP-panelen en behield de trainerlease. Stoppen leverde via de bestaande recorder een FIT-bestand op met opneembare testtelemetrie.
- Een lokale VP9/WebM-video speelde tijdens ERG. De videotijd liep van 2,2 naar 8,2 seconden, met een actieve trainerlease.
- Bij de eerste start ondersteunde Chromium ClearKey. De EME-tests voor Widevine, PlayReady en FairPlay gaven `NotSupportedError`. CEF downloadde Widevine 4.10.3112.0 daarna via de officiële component-updater. Na een volledige herstart met hetzelfde CEF-profiel accepteerde de EME-test op Sporza Widevine voor VP9. [CEF over de component-updater en herstart op Linux](https://github.com/chromiumembedded/cef/issues/3149)
- Met de standaardbuild 156.0.31 toonde Sporza ook na de herstart **Schakel videobeveiliging (DRM) in** bij een klik op afspelen. Deze build rapporteerde geen ondersteuning voor H.264. [Godot CEF over de codecs](https://github.com/dsh0416/godot-cef/blob/v2.2.1/README.md)
- De uitgepakte Linux x86-64-addon besloeg circa 632 MB, inclusief Chromium. Het volledige release-archief met alle platforms is 1,11 GB. Een Windows- of macOS-runtimeproef en vergelijkende prestatiemeting staan open.

## Sporza met H.264 en Widevine

In een tijdelijke kopie van Velodrome vervingen we de Linux x86-64 CEF-runtime en bijbehorende resources door Karere CEF 156.0.26 met H.264 en AAC. De CEF-API-hash voor Linux kwam overeen met die van 156.0.31. De Godot CEF 2.2.1-extensie, subprocess-helper en Velodrome-code bleven dezelfde. Het proefprofiel bevatte Widevine 4.10.3112.0, eerder geleverd door de officiële component-updater. De gebruikte ZIP heeft SHA-256 `027473508ec25227972a8bc9182b15723f98cfa2e301746f8e2224c6a58517d5`. [Karere CEF-release voor deze proef](https://github.com/tobagin/karere/releases/tag/cef-156.0.26-proprietary-codecs-2)

Op de Sporza-pagina accepteerde `requestMediaKeySystemAccess` Widevine in combinatie met H.264 en AAC. Na een klik op afspelen liep de video van 0:00 naar minstens 0:58, met zichtbaar wisselende beelden en een doorlopende gesimuleerde ERG-training. Bij het stoppen was de trainerlease nog actief. De recorder schreef een FIT-bestand waarvan de header en gegevenslengte klopten. De proef verifieerde de videoweergave op Linux x86-64. Audio-uitvoer en andere platforms staan open.

De upstream versie initialiseert Chromium met `no_sandbox: true`. De proef draaide geïsoleerd in de cloudomgeving. Voor Sporza gebruikte Chromium een tijdelijke certificaatdatabase met het cloudcertificaat en actieve TLS-validatie. Voor distributie van een ingebouwde browser voor externe pagina's moet de Chromium-sandbox worden opgelost. [Upstream CEF-initialisatie](https://github.com/dsh0416/godot-cef/blob/v2.2.1/crates/gdcef/src/cef_init.rs#L308)
