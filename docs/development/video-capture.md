# Video-opname in Velodrome

## Gebruik

Video-opnames staan standaard uit. Schakel ze in via **Instellingen → Video-opnames → Video-opnames inschakelen**. Pas dan verschijnt de knop **Opnemen** in de HUD en werkt de sneltoets. Uitgeschakeld laat de knop geen lege plek achter: de andere knoppen schuiven op.

Druk tijdens een wedstrijd of training op **F3** of op **Opnemen**. Druk opnieuw om te stoppen. De timer begint bij het eerste beschikbare beeld en de opname stopt uiterlijk bij 60 seconden opnametijd. Zodra het bestand is afgerond kun je nog een fragment opnemen. Pauzeren, instellingen openen, een sessie beëindigen of het spel afsluiten rondt een lopende opname af. Een geannuleerde afsluiting laat de game verdergaan, waarna je desgewenst een nieuw fragment kunt starten.

Via **Instellingen → Video-opnames** kun je de sneltoets aanpassen en desgewenst een Zwift Ride-knop toewijzen in het wedstrijdprofiel. Elke wijziging wordt meteen bewaard in `config/video_capture.cfg` in de oorspronkelijke gebruikersmap, één keer per computer voor alle spelers. Bestaande instellingen per speler worden één keer overgenomen. De codec is H.264 in MP4. De standaardinstellingen zijn 1280 × 720, 30 fps en HUD en spelgeluid aan. Ook 1920 × 1080 en 25 fps zijn beschikbaar. Het besturingssysteem levert de standaardvideomap, met daarin de submap `Velodrome`. Als het systeem geen videomap opgeeft, gebruikt de game de eigen gegevensmap. Een eigen absolute map is mogelijk. Bestandsnamen bevatten de lokale datum en tijd, het stadion, de discipline en een unieke suffix.

De wedstrijdresultaten en het trainingsresultaat tonen bestandsnaam, duur, pad en knoppen om het bestand of de map te openen. Ook bij voortijdig stoppen van een wedstrijd zijn de clips bereikbaar. Opeenvolgende omniumonderdelen delen hun lijst zolang de game draait. De videobestanden zelf blijven na het sluiten van het spel in de gekozen map staan.

## Render- en encodingroute

De projectbasis gebruikt Godot 4.7 met OpenGL Compatibility. De normale en vereenvoudigde stand gebruiken dezelfde renderer, met andere stadiondetails. De game draait in een `SubViewport` met dezelfde logische HUD-afmetingen als voorheen en met een fysieke rendergrootte die het venster volgt. De opnameknop, timer en opnamefeedback worden in de canvas van het buitenvenster getekend. Daardoor zijn ze zichtbaar tijdens het spelen en afwezig in het videobeeld. De viewport wordt eenmaal extra naar het venster gekopieerd, ook wanneer er geen opname actief is.

Met de HUD ingeschakeld leest de recorder een opnamebeeld rechtstreeks uit de gameviewport als de afmetingen overeenkomen. Voor een afwijkende resolutie schaalt een tweede viewport de game-textuur op de GPU vóór de readback. Met de HUD uit gebruikt de recorder een tweede camera in dezelfde 3D-wereld en rendert die uitsluitend voor bemonsterde opnameframes. Dit kost extra GPU- of rendererwerk. OpenGL Compatibility biedt in standaard GDScript geen asynchrone PBO-readback. `ViewportTexture.get_image()` kan daarom ook bij hardware-encoding op de renderthread wachten.

Alleen tijdens een opname zijn de rendercallbacks en eventuele audio-capture actief. De queue bevat maximaal twee wachtende beelden. Bij een volle queue wordt de GPU-readback overgeslagen. De worker houdt daarnaast hooguit het laatste verzonden frame en een frame in verwerking bij. De worker levert RGBA via een tijdelijke TCP-verbinding op loopback aan FFmpeg. De monotone klok bepaalt de positie van het beeld. Ontbrekende posities krijgen het vorige beschikbare beeld zodat de afspeelduur en vaste framerate behouden blijven. De game wacht hierbij niet op de worker.

FFmpeg test bij het starten een hardware-encoder als de adapter en het platform die aanbieden. De kandidaten zijn VideoToolbox op macOS, NVENC, QSV, AMF of Media Foundation op Windows, en NVENC of VA-API op Linux. De meegebouwde Windows-encoder voorziet Media Foundation. Encoderbuilds die de andere Windows-interfaces aanbieden kunnen die ook gebruiken. `libx264` is de softwarefallback. Een optionele Godot Master-buscapture levert stereo naar een tijdelijke WAV. De worker voegt die toe als AAC en verwijdert de werkbestanden. Een fout bij het toevoegen van geluid kan een bruikbare video zonder geluid opleveren.

MP4-afronding en het verplaatsen naar de definitieve bestandsnaam gebeuren op de worker. De uitvoer blijft in een unieke werkmap tot de encoder succesvol is gestopt. Een te trage of vastgelopen encoder wordt afgebroken met feedback. Bij normaal sluiten wacht de game asynchroon op afronding. Een geforceerde procesbeëindiging door het besturingssysteem kan een onafgewerkt tijdelijk bestand achterlaten.

## Distributie

### Testen vanuit de Godot-editor

- **Windows x64.** Download `Velodrome-Godot-FFmpeg-Windows-x64` bij een geslaagde Windows-build van `feature/video-capture`. Pak de zip uit in de hoofdmap van de checkout, naast `game` en `packaging`. De encoder komt terecht op `tools/ffmpeg/ffmpeg.exe`. Je kunt ook uit het [eerder gevalideerde Windows-gamepakket](https://github.com/filiberreke/Velodrome/actions/runs/48090145300/artifacts/16182730779) de hele map `video` kopiëren naar `tools/ffmpeg`.
- **macOS en Linux.** Godot gebruikt een FFmpeg in `tools/ffmpeg/ffmpeg` of op `PATH`. Op macOS vindt de game in de editor ook de gewone Homebrew-locaties in `/opt/homebrew/bin` en `/usr/local/bin`.

Open `game/project.godot`, start het project met F5 en druk tijdens een rit op F3. Een projectlokale encoder vereist geen wijziging aan `PATH`.

### Geëxporteerde game

De Windows- en macOS-gameworkflows bouwen FFmpeg 7.1.5 en statisch gekoppeld x264 vanaf vastgelegde bronversies via `packaging/video/build-ffmpeg.sh`. Windows levert `video/ffmpeg.exe` naast de game. macOS levert een universele encoder in `Contents/Resources/video`, met macOS 10.13 als minimale buildtarget voor Intel en macOS 11 voor Apple Silicon. De bestaande bridge-bundels nemen het game-artifact als geheel over. Zij houden hun eigen bridge- en launcherlogica. Een ontwikkelcheckout of andere desktop-export kan ook een FFmpeg op het lokale `PATH` gebruiken. Zonder bruikbare encoder geeft de game feedback en blijft de sessie speelbaar.

FFmpeg wordt hier met `--enable-gpl` gebouwd wegens libx264. De verpakking bevat de licentieteksten, exacte bronarchieven en het buildscript naast de aparte encoder. De build gebruikt geen `--enable-nonfree`. Codecpatenten en eventuele licentieverplichtingen voor H.264-distributie staan los van de opensourcelicenties. De applicatie-, hardware- en codeccompatibiliteit van de distributiepakketten moet op Windows en op beide ondersteunde macOS-architecturen worden gecontroleerd. De kwetsbaarheid van softwarematige readback bij hoge renderresoluties blijft ook daar relevant.

De encoderproef maakt een korte MP4 met dezelfde invoerindeling als een opname. Godot logt time-outs en de foutuitvoer van FFmpeg per geteste encoder. Op Windows staat het logboek standaard in `%APPDATA%\Godot\app_userdata\Velodrome 250 - Sprint Beta\logs\godot.log`. De Windows-workflow voert ook de Godot-encoderworker uit met een geforceerde hardwarefout en controleert of de softwarefallback een decodeerbare MP4 met geluid oplevert.

## Testprotocol

`game/tests/benchmark_video_capture.gd` draait uitsluitend met een actieve renderer en geïsoleerde gebruikersinstellingen. De nulmeting gebruikt de code van `fd607fd72e431d01c78b9dca51af1bf32a9b5e31`. Kopieer het benchmarkscript naar `game/tests` in een aparte checkout van die commit om de nulmeting later te herhalen.

Zet `VELO_VIDEO_BENCH=1`, `VELO_VIDEO_VARIANT` op `baseline`, `idle`, `720` of `1080`, `VELO_VIDEO_VENUE` op `velodrome` of `roubaix`, `VELO_VIDEO_SIMPLE` op 0 of 1, en `VELO_VIDEO_MODE` op -1 voor vrije training, 0 voor scratch, 2 voor afvalling of 1 voor puntenkoers. Stel een absolute `VELO_VIDEO_OUTPUT` in voor de uitvoer. Draai `godot --path game --audio-driver Dummy --script res://tests/benchmark_video_capture.gd` met een eigen `XDG_DATA_HOME`. Het script fixeert de gebruikelijke camerakeuze per scenario, een 1280 × 720-venster en een rennersfixture van 24 voor de wedstrijden. Scratch en puntenkoers krijgen 24 via de testfixture omdat het bestaande gewone keuzemenu een kleinere limiet heeft. Elke meting bemonstert ongeveer vijf seconden na acht warm-upframes. De opnamevarianten krijgen drie extra frames om de encoder te laten starten en gebruiken opname zonder audio om de video-overhead te meten. Registreer per scenario de JSON-regel `VIDEO_BENCH`. De 1%-low is gebaseerd op ten minste één traag frame. De korte meetvensters geven op softwarematige OpenGL weinig frames en dus ruwe 1%-lows.

Draai `game/tests/test_video_capture.gd` met een actief scherm, `VELO_VIDEO_TEST=1`, een eigen `XDG_DATA_HOME`, FFmpeg en een absolute `VELO_VIDEO_OUTPUT`. De test gebruikt Godot-invoergebeurtenissen en gesimuleerde Ride-randen. `ffprobe` kan het codecprofiel, de framerate, de duur en de audiostream van de resulterende MP4-bestanden bevestigen.

## Meetresultaten op 8 december 2026

De primaire matrix bevat 64 metingen met Godot 4.7.2, Mesa llvmpipe en een virtueel Xorg-scherm. Er was geen hardware-GPU beschikbaar. De 16 scenario's combineren vrije training, scratch, afvalling en puntenkoers met de twee grafische standen en Vélodrome en Roubaix. De drie wedstrijden hebben elk 24 renners in de testfixture.

| Variant | Mediaan FPS | Mediaan 1%-low | Mediaan van frametimepieken | Mediaan FPS-verschil per scenario t.o.v. de basis |
| --- | ---: | ---: | ---: | ---: |
| `v0.4` | 2,18 | 1,98 | 506 ms | — |
| Feature zonder actieve opname | 2,26 | 2,02 | 496 ms | +2,1% |
| Actief 720p/30 | 2,26 | 1,99 | 504 ms | −6,9% |
| Actief 1080p/30 | 1,99 | 1,66 | 603 ms | −17,1% |

De metingen zonder opname liepen uiteen van −15,6% tot +27,7% ten opzichte van de overeenkomstige nulmetingen. De afvalling in Roubaix met normale grafische instellingen was in alle drie gepaarde metingen trager zonder opname: −15,6%, −14,0% en −7,0%. De eis van geen betekenisvolle idle-regressie is in die testomgeving dus niet gehaald. De uitkomst op doelhardware vraagt een afzonderlijke meting. Bij 720p waren de clips 2,06–5,70 MB en sloeg de recorder 114–180 opnameposities over. Bij 1080p waren de clips 2,62–7,62 MB met 117–182 overgeslagen opnameposities. Alle 32 benchmarkclips hadden het gevraagde beeldformaat en een H.264-videostream van 30 fps volgens `ffprobe`.

De [ruwe meetgegevens](video-capture-benchmarks.csv) bevatten gemiddelden, pieken en 1%-lows per scenario, het statische geheugengebruik dat Godot rapporteert, de clipduur en -grootte en de overgeslagen opnameposities. Proces-CPU geldt voor de volledige testuitvoering inclusief out-of-game opstart en afronding, met 100% als één CPU-kern. CPU en totale uitvoertijd zijn weggelaten wanneer de benchmark-shell tussentijds gepauzeerd was. Er is geen GPU-belasting gemeten.

## Uitgevoerde controles

- De gerenderde featuretest controleerde F3 en toetsherhaling, de HUD-knop, gesimuleerde Ride-randen en een ingedrukte knop, bewaarde instellingen en mappings, meerdere clips in dezelfde wedstrijd en training, resultaatweergave en een omniumovergang. Ook openen van instellingen, pauzeren en voortijdig stoppen zijn getest.
- De openknoppen gaven in de Linux-test het volledige bestandspad en de bovenliggende map door aan een testvervanger van `xdg-open`. Een ongeldige map en ontbrekende FFmpeg zijn getest. Een afzonderlijke venstersluiting met bevestiging leverde een afspeelbare MP4 op. Na de opeenvolgende clips en de venstersluiting waren er geen FFmpeg-processen meer actief. De audiocapture werd op een gegenereerde toon getest en leverde een AAC-spoor. `ffprobe` bevestigde de automatisch afgeronde clip van exact 60,000 seconden op 720p/25.
- De afzonderlijke toetsenbord-, controller-, Ride-routing-, pauze- en resultatennavigatietests slaagden, evenals de virtuele UDP-bridgetest. De omniumtests voor tempo, afvalling en puntenkoers slaagden met de Nederlandse testtaal. De bestaande vrije-trainingstest gaf in beide checkouts dezelfde twee fouten rond het opslaan van activiteiten en het tonen van nieuwe vliegende starts. De eerste afzonderlijke menu-invoerstresstest bereikte zijn ingestelde tijdslimiet.
- GitHub Actions heeft de Windows-export, de meegeleverde FFmpeg met een native H.264-proef en de opstart van de geëxporteerde Windows-game geverifieerd. [Windows-build](https://github.com/filiberreke/Velodrome/actions/runs/48090145300)
- De macOS-build stond bij de laatste controle in de GitHub Actions-wachtrij. [macOS-build](https://github.com/filiberreke/Velodrome/actions/runs/48090462920)

## Manuele releasecontrole

- Test een fysieke Zwift Ride met de native bridge en de virtuele bridge, inclusief lang indrukken, loslaten, herverbinden en reeds toegewezen acties.
- Controleer de muisknop en de twee openknoppen op Windows en macOS, in volledig scherm en vensterweergave. Controleer de uitgepakte distributiepakketten, inclusief de encoder op Apple Silicon en Intel.
- Herhaal de prestatiematrix met hardwarematige encoding op ondersteunde GPU's. Verzamel proces-RSS, CPU- en GPU-belasting tijdens het meetvenster en gebruik langere herhaalde meetblokken voor 1%-lows.
- Meet langere reeksen opeenvolgende clips op één proces om geheugengroei en achterblijvende encoderprocessen te controleren. Controleer het gedrag bij een volle schijf en geforceerde encoderfout op de doelplatformen.

## Gewijzigde onderdelen

- `game/game_window.tscn`, `game/project.godot` en `game/video/` bevatten het gamevenster, de recorder en encoder, de HUD-bediening, de instellingen en de clipweergave.
- `game/main.gd`, `game/race_menu.gd`, `game/exit_menu.gd` en `game/display_settings.gd` verbinden de opname met gameplay, pauzes, trainings- en wedstrijdresultaten en instellingen.
- `game/ride_mapping.gd`, `game/controller_settings.gd`, `game/keyboard_mapping.gd` en `game/keyboard_settings.gd` verzorgen toewijzingen en behouden bestaande configuraties. `game/startlist_page.gd`, `game/pursuit_options.gd` en `game/omnium/omnium_page.gd` plaatsen hun dialoogvensters in de spelviewport.
- `game/translations/translations.csv` bevat de nieuwe Nederlandse en Engelse teksten. `game/tests/benchmark_video_capture.gd` en `game/tests/test_video_capture.gd` bevatten de testfixtures.
- `packaging/video/build-ffmpeg.sh`, `.github/workflows/windows-demo.yml` en `.github/workflows/build-macos.yml` voegen FFmpeg, de licenties en de bijbehorende broncode toe aan de desktopartifacts.
