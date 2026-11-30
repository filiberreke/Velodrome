# Mediamodus met Godot WRY

Deze resultaten horen bij `feature/media-mode-poc`. Zie [de Chromium-proef](cef.md) voor de variant met Godot CEF.

De PoC draait op Godot **4.7.2** en vertrekt van [`v0.4` op `67327e4`](https://github.com/filiberreke/Velodrome/commit/67327e48ef741609a0b8d4672fdbb93d11d1172c). De proefbranch is `feature/media-mode-poc`.

**Acceptatiecriterium staat open.** De cloudproxy weigerde de HTTPS-tunnel naar YouTube met HTTP 403. PeerTube speelde tijdens een gesimuleerde ERG-training en de trainingsregistratie leverde een FIT-bestand op.

## Starten

Installeer WRY vanuit de hoofdmap van de repository en importeer het project met Godot 4.7.2.

```sh
python3 tools/install_media_wry.py
godot --headless --path game --editor --import
godot --path game
```

Voeg op Linux `--display-driver x11` toe aan het laatste commando. Installeer WebKitGTK 4.1 en de GStreamer-plug-ins voor de gewenste codecs. Op Debian zijn `libwebkit2gtk-4.1-0`, `gstreamer1.0-plugins-good` en `gstreamer1.0-libav` hiervoor gebruikt.

Start een ERG-workout of FTP-test en klik in de trainings-HUD op **Media**. Kies een aanbieder of plak een HTTPS-link. Klik **Piste** om de 3D-weergave te hervatten. De speler sluit bij terugschakelen, bij het einde van de training en bij het openen van een dialoog die anders onder de native WebView zou vallen. Bij opnieuw openen laadt de speler het laatst ingevoerde adres. Als WRY ontbreekt of de Godot-displaydriver ongeschikt is, blijft de knop uitgeschakeld.

Klik onder de video op **Grafiek inklappen** om de speler meer hoogte te geven. Klik op **Grafiek uitklappen** om de bijgewerkte vermogensgrafiek weer te zien. De piste toont de grafiek altijd. Mediamodus onthoudt de keuze tot het einde van de training.

**Stop training** staat links onder **Volgende stap**. Tijdens een ERG-workout loopt de speler door tot de rechtermarge. Bij FTP-tests blijft er rechts ruimte voor de testpanelen.

## Training en rendering

De mediamodus schakelt de 3D-rendering van de hoofdviewport en de updates van de 3D-subviewports uit. Tijdens de wissel pauzeren de visuele scènevertakkingen en de handmatig aangestuurde trap- en camera-animatie. De 2D-HUD en vermogensgrafiek blijven actief, buiten de rechthoek van de native WebView. Bij terugkeer krijgt de 3D-scène haar eerdere instellingen terug.

De ERG-workout gebruikt in beide weergaven dezelfde UDP-trainerlease, trainingsklok en recording. De regressietest schakelde tweemaal, controleerde het doorlopen van doelvermogen, grafiek, samples en afstand, en verifieerde dat stoppen de trainer vrijgaf. Dezelfde test draaide met een native X11-WebView en een lokaal testdocument, met de Godot-renderloop uitgeschakeld voor deze afzonderlijke controle. Met opneembare testtelemetrie werd via de normale recorder ook een FIT-bestand aangemaakt. De test gebruikte een virtuele trainer en omvatte geen fysieke BLE- of ANT+-verbinding.

De headless-tests zijn uitvoerbaar vanuit de hoofdmap met een tijdelijke gebruikersmap op Linux.

```sh
export XDG_DATA_HOME="$(mktemp -d)"
export GODOT_BIN="$(command -v godot)"
python -m unittest \
  bridge.tests.test_virtual_bridge_ui.VirtualBridgeTests.test_workout_presentation_switch_keeps_trainer_lease \
  bridge.tests.test_virtual_bridge_ui.VirtualBridgeTests.test_saved_workout_erg_free_and_ramp
```

## Afspeelproeven op Linux

| Dienst | Resultaat in WRY |
| --- | --- |
| YouTube | De cloudproxy weigerde de HTTPS-tunnel met HTTP 403. Afspeelkwaliteit en betrouwbaarheid staan open. |
| Dailymotion | De demopagina laadde. De afzonderlijke speler op `geo.dailymotion.com` gaf HTTP 403. |
| Vimeo | De speler laadde, maar de videotijd bleef op 0 en er kwam geen gedecodeerd videoframe in de proef van 20 seconden. |
| PeerTube | In de Framatube-speler liep de video tijdens een ERG-workout door. Bij twee metingen van acht seconden ging de videotijd van 7,0 naar 15,0 en van 8,3 naar 16,3 seconden. De trainer bleef in ERG en de sessie leverde een FIT-bestand op. |
| VRT MAX | De pagina **Testbeeld** laadde. Afspelen met een VRT-profiel en de DRM-varianten staan open. VRT noemt DRM als mogelijke voorwaarde voor afspelen. |

[YouTube](https://www.youtube.com/watch?v=aqz-KE-bpKQ), [Dailymotion](https://www.dailymotion.com/video/x84sh87), [Vimeo](https://player.vimeo.com/video/76979871), [PeerTube](https://framatube.org/videos/embed/d0dc4349-56a9-4388-bc76-b6b1d52efb6c), [VRT MAX Testbeeld](https://www.vrt.be/vrtmax/a-z/testbeeld/), [VRT-hulp over DRM](https://www.vrt.be/nl/vragen/vrt-max/ik-heb-technische-hulp-nodig).

## Platformen en distributie

| Platform | Vastgesteld | Openstaand |
| --- | --- | --- |
| Linux x86-64 | WRY 1.0.1 werkt op Godot 4.7.2 met X11 en WebKitGTK 4.1. WRY 1.0.2 registreert de klasse, maar faalde vóór het openen van de WebView doordat GTK nog niet geïnitialiseerd was. | Native Wayland valt buiten de ondersteuning van deze WRY-versie. Codec- en audio-ondersteuning hangen af van de lokale WebKitGTK- en GStreamer-installatie. |
| Windows x86-64 | De Godot-export bevat de x64-DLL van WRY 1.0.2. Die versie bevat de upstream-oplossing voor WebView2-profielgegevens bij installatie in `Program Files`. | Werkelijke start, WebView2 Evergreen, geluid, focus en DPI op Windows. |
| macOS Intel en Apple Silicon | De universele Godot-export bevat WRY 1.0.2 als framework met beide architecturen. De Mach-O-slices van WRY geven 10.12 voor Intel en 11.0 voor arm64 als minima op. | De minima van de complete app, WKWebView-afspelen, ondertekening en notarization op macOS. |

De installer verifieert de SHA-256 van beide upstream ZIP-bestanden, kopieert alleen de runtimebestanden en schakelt Godot-hot-reload voor de extensie uit. De OS-webruntime wordt door het platform geleverd. Bij pakketdistributie hoort de [MIT-licentietekst](../../game/media_mode/Godot-WRY-LICENSE.txt). Beoordeel vóór distributie de upstream IPC-afhandeling en het `res://`-protocol voor externe webinhoud. [Godot WRY-platformen](https://godot-wry.doce.sh/guide/what-is-godot-wry.html) · [WRY 1.0.2](https://github.com/doceazedo/godot_wry/releases/tag/v1.0.2)

## Meetresultaten

De prestatieproef draaide op Debian 13 x86-64, Xvfb, Mesa llvmpipe, 960 × 540 en een limiet van 60 fps. Iedere meting duurde ongeveer acht seconden binnen dezelfde ERG-workout. De drawcalls komen uit de zichtbare 3D-pass van de hoofdviewport. De tabel komt uit de tweede meetrun, met een korte opwarming voor de piste en de lege WebView. CPU en PSS tellen Godot en zijn WebKit-processen op. 100% CPU staat voor één logische kern. PSS is de proportionele toerekening van gedeeld geheugen aan de gemeten processen.

| Weergave | Gemiddelde fps | Frametime p50 / p95 | 3D-drawcalls, mediaan | Gem. CPU | PSS einde |
| --- | ---: | ---: | ---: | ---: | ---: |
| Piste | 10,9 | 78,2 / 152,8 ms | 177 | 228% | 1.799 MiB |
| Media, lege WebView | 55,3 | 16,7 / 21,3 ms | 0 | 154% | 1.936 MiB |
| Media, PeerTube | 47,5 | 20,1 / 27,0 ms | 0 | 190% | 2.086 MiB |

De gemeten PSS steeg met circa 287 MiB tijdens afspelen. De 3D-resources blijven in het geheugen zodat de piste direct kan hervatten. In de eerste meetrun waren de waarden 5,6, 59,5 en 51,3 fps, met 186 3D-drawcalls op de piste en nul in mediamodus. Een werkstation met GPU-versnelling kan andere resultaten geven.

De pakketmeting vergelijkt Godot 4.7.2-release-exports van de basiscommit en de PoC met WRY. Windows en Linux tellen uitvoerbaar bestand, PCK en eventuele extensie bij elkaar op. Voor macOS is het gecomprimeerde Godot-app-archief gemeten. De cijfers omvatten de Velodrome-export en laten de bridge, installer-wrapper en OS-webruntime buiten beschouwing. Alle waarden zijn in decimale MB.

| Export | Basis | PoC | Verschil |
| --- | ---: | ---: | ---: |
| Windows x86-64 | 243,88 MB | 248,04 MB | +4,15 MB |
| macOS universele ZIP | 165,93 MB | 167,87 MB | +1,94 MB |
| Linux x86-64 | 208,27 MB | 212,56 MB | +4,29 MB |

Voor de acceptatieproef is een werkstation nodig waarop YouTube bereikbaar is. Speel daar een gewone YouTube-video tijdens een langere training, wissel herhaaldelijk tussen beide weergaven en controleer doelvermogen, klok, geluid en een leesbaar FIT-bestand. Herhaal de proef met een fysieke trainer en de native Windows- en macOS-exports.
