# Video-opname in Velodrome

## Gebruik

Druk tijdens een wedstrijd of training op **F3** of op **Opnemen** bovenaan het scherm. Druk opnieuw om te stoppen. De timer begint bij het eerste beschikbare beeld en de opname stopt uiterlijk bij 60 seconden opnametijd. Zodra het bestand is afgerond kun je nog een fragment opnemen. Pauzeren, instellingen openen, een sessie beëindigen of het spel afsluiten rondt een lopende opname af. Een geannuleerde afsluiting laat de game verdergaan, waarna je desgewenst een nieuw fragment kunt starten.

Via **Instellingen → Video-opnames** kun je de sneltoets aanpassen en desgewenst een Zwift Ride-knop toewijzen in het wedstrijdprofiel. De codec is H.264 in MP4. De standaardinstellingen zijn 1280 × 720, 30 fps en HUD en spelgeluid aan. Ook 1920 × 1080 en 25 fps zijn beschikbaar. Het besturingssysteem levert de standaardvideomap, met daarin de submap `Velodrome`. Een eigen absolute map is mogelijk. Bestandsnamen bevatten de lokale datum en tijd, het stadion, de discipline en een unieke suffix.

De wedstrijdresultaten en het trainingsresultaat tonen bestandsnaam, duur, pad en knoppen om het bestand of de map te openen. Ook bij voortijdig stoppen van een wedstrijd zijn de clips bereikbaar. Opeenvolgende omniumonderdelen delen hun lijst zolang de game draait. De videobestanden zelf blijven na het sluiten van het spel in de gekozen map staan.

## Render- en encodingroute

De projectbasis gebruikt Godot 4.7 met OpenGL Compatibility. De normale en vereenvoudigde stand gebruiken dezelfde renderer, met andere stadiondetails. De game draait in een `SubViewport` met dezelfde logische HUD-afmetingen als voorheen en met een fysieke rendergrootte die het venster volgt. De opnameknop, timer en opnamefeedback worden in de canvas van het buitenvenster getekend. Daardoor zijn ze zichtbaar tijdens het spelen en afwezig in het videobeeld. De viewport wordt eenmaal extra naar het venster gekopieerd, ook wanneer er geen opname actief is.

Met de HUD ingeschakeld leest de recorder een opnamebeeld rechtstreeks uit de gameviewport als de afmetingen overeenkomen. Voor een afwijkende resolutie schaalt een tweede viewport de game-textuur op de GPU vóór de readback. Met de HUD uit gebruikt de recorder een tweede camera in dezelfde 3D-wereld en rendert die uitsluitend voor bemonsterde opnameframes. Dit kost extra GPU- of rendererwerk. OpenGL Compatibility biedt in standaard GDScript geen asynchrone PBO-readback. `ViewportTexture.get_image()` kan daarom ook bij hardware-encoding op de renderthread wachten.

Alleen tijdens een opname zijn de rendercallbacks en eventuele audio-capture actief. De queue bevat maximaal twee wachtende beelden. Bij een volle queue wordt de GPU-readback overgeslagen. De worker houdt daarnaast hooguit het laatste verzonden frame en een frame in verwerking bij. De worker levert RGBA via een tijdelijke TCP-verbinding op loopback aan FFmpeg. De monotone klok bepaalt de positie van het beeld. Ontbrekende posities krijgen het vorige beschikbare beeld zodat de afspeelduur en vaste framerate behouden blijven. De game wacht hierbij niet op de worker.

FFmpeg test bij het starten een hardware-encoder als de adapter en het platform die aanbieden. De kandidaten zijn VideoToolbox op macOS, NVENC, QSV, AMF of Media Foundation op Windows, en NVENC of VA-API op Linux. De meegebouwde Windows-encoder voorziet Media Foundation. Encoderbuilds die de andere Windows-interfaces aanbieden kunnen die ook gebruiken. `libx264` is de softwarefallback. Een optionele Godot Master-buscapture levert stereo naar een tijdelijke WAV. De worker voegt die toe als AAC en verwijdert de werkbestanden. Een fout bij het toevoegen van geluid kan een bruikbare video zonder geluid opleveren.

MP4-afronding en het verplaatsen naar de definitieve bestandsnaam gebeuren op de worker. De uitvoer blijft in een unieke werkmap tot de encoder succesvol is gestopt. Een te trage of vastgelopen encoder wordt afgebroken met feedback. Bij normaal sluiten wacht de game asynchroon op afronding. Een geforceerde procesbeëindiging door het besturingssysteem kan een onafgewerkt tijdelijk bestand achterlaten.

## Distributie

De Windows- en macOS-gameworkflows bouwen FFmpeg 7.1.5 en statisch gekoppeld x264 vanaf vastgelegde bronversies via `packaging/video/build-ffmpeg.sh`. Windows levert `video/ffmpeg.exe` naast de game. macOS levert een universele encoder in `Contents/Resources/video`, met macOS 10.13 als minimale buildtarget voor Intel en macOS 11 voor Apple Silicon. De bestaande bridge-bundels nemen het game-artifact als geheel over. Zij houden hun eigen bridge- en launcherlogica. Een ontwikkelcheckout of andere desktop-export kan ook een FFmpeg op het lokale `PATH` gebruiken. Zonder bruikbare encoder geeft de game feedback en blijft de sessie speelbaar.

FFmpeg wordt hier met `--enable-gpl` gebouwd wegens libx264. De verpakking bevat de licentieteksten, exacte bronarchieven en het buildscript naast de aparte encoder. De build gebruikt geen `--enable-nonfree`. Codecpatenten en eventuele licentieverplichtingen voor H.264-distributie staan los van de opensourcelicenties. De applicatie-, hardware- en codeccompatibiliteit van de distributiepakketten moet op Windows en op beide ondersteunde macOS-architecturen worden gecontroleerd. De kwetsbaarheid van softwarematige readback bij hoge renderresoluties blijft ook daar relevant.

## Testprotocol

`game/tests/benchmark_video_capture.gd` draait uitsluitend met een actieve renderer en geïsoleerde gebruikersinstellingen. De nulmeting gebruikt de code van `fd607fd72e431d01c78b9dca51af1bf32a9b5e31`. Kopieer het benchmarkscript naar `game/tests` in een aparte checkout van die commit om de nulmeting later te herhalen.

Zet `VELO_VIDEO_BENCH=1`, `VELO_VIDEO_VARIANT` op `baseline`, `idle`, `720` of `1080`, `VELO_VIDEO_VENUE` op `velodrome` of `roubaix`, `VELO_VIDEO_SIMPLE` op 0 of 1, en `VELO_VIDEO_MODE` op -1 voor vrije training, 0 voor scratch, 2 voor afvalling of 1 voor puntenkoers. Stel een absolute `VELO_VIDEO_OUTPUT` in voor de uitvoer. Draai `godot --path game --audio-driver Dummy --script res://tests/benchmark_video_capture.gd` met een eigen `XDG_DATA_HOME`. Het script fixeert de gebruikelijke camerakeuze per scenario, een 1280 × 720-venster en een rennersfixture van 24 voor de wedstrijden. Scratch en puntenkoers krijgen 24 via de testfixture omdat het bestaande gewone keuzemenu een kleinere limiet heeft. Elke meting bemonstert ongeveer vijf seconden na acht warm-upframes. De opnamevarianten krijgen drie extra frames om de encoder te laten starten en gebruiken opname zonder audio om de video-overhead te meten. Registreer per scenario de JSON-regel `VIDEO_BENCH`.

Draai `game/tests/test_video_capture.gd` met een actief scherm, `VELO_VIDEO_TEST=1`, een eigen `XDG_DATA_HOME`, FFmpeg en een absolute `VELO_VIDEO_OUTPUT`. De test gebruikt Godot-invoergebeurtenissen en gesimuleerde Ride-randen. `ffprobe` kan het codecprofiel, de framerate, de duur en de audiostream van de resulterende MP4-bestanden bevestigen.

## Manuele releasecontrole

- Test een fysieke Zwift Ride met de native bridge en de virtuele bridge, inclusief lang indrukken, loslaten, herverbinden en reeds toegewezen acties.
- Controleer de muisknop en de twee openknoppen op Windows en macOS, in volledig scherm en vensterweergave. Controleer de uitgepakte distributiepakketten, inclusief de encoder op Apple Silicon en Intel.
- Herhaal de prestatiematrix met hardwarematige encoding op ondersteunde GPU's. Verzamel proces-RSS, CPU- en GPU-belasting tijdens het meetvenster en gebruik langere herhaalde meetblokken voor 1%-lows.
- Meet langere reeksen opeenvolgende clips op één proces om geheugengroei en achterblijvende encoderprocessen te controleren. Controleer het gedrag bij een volle schijf en geforceerde encoderfout op de doelplatformen.
