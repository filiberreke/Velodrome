# Sprinttornooi

Open **Tornooien → Sprinttornooi**. Kies Gent, Vélodrome of Roubaix, 8, 16 of 28 deelnemers en een kwalificatie over 200 m of één vliegende baanronde. De startlijst kan vóór de kwalificatie worden aangepast. Het tornooi bewaart de uitrusting, lichaamsvorm en huidskleur van elke deelnemer samen met de prestatieparameters.

De boom volgt de kwalificatierang. Bij 28 deelnemers zijn seeds 1–4 vrijgesteld in de 1/16 finale. De WK-preset rijdt de eerste twee rondes in één manche en de latere rondes als best of drie. Een besliste reeks heeft geen extra manche. De kleine en grote finale worden per manche afgewisseld, met de kleine finale eerst. Tornooiduels duren twee ronden op Roubaix en drie ronden op Gent en Vélodrome. De AI gebruikt dezelfde tactiek als in een losse H2H-sprint.

## Referentietijden regenereren

Voer dit uit vanuit de repository met Godot 4.7.2.

```sh
godot --headless --path game --editor --import
godot --headless --path game --script res://tools/generate_sprint_qualification.gd
```

De generator schrijft `game/config/sprint_qualification.json`. Deze tabel hoort bij de ingebouwde rennerprofielen en bevat per vaste renner-ID, piste en discipline (vliegende 200 m, baanronde, en 1 km en 4 km vanuit stilstand: de snelste van een constante achtervolgingsinspanning en een startsprint zoals de kilometer van het sprintomnium). Per renner, piste en afstand staan de gekozen tactiek en beide tijden in de tabel; `tools/analyze_standing_tactics.gd` vat ze samen per rennerstype. De AI-tegenstander in de individuele achtervolging kiest met dezelfde berekening (`pursuit_pacer.gd`) de snelste tactiek en rijdt dus zijn basistijd; de ploegenachtervolging houdt een constant kopvermogen de referentietijd, eindsplit en resterende W′. De 744 basismetingen gebruiken de bestaande solofysica op 60 Hz bij 100% AI-sterkte en vorm 1,0. De renner versnelt, rijdt een deel van de aanloop rond CP en verdeelt de resterende W′ over de aanloop naar de meetlijn en de getimede sectie binnen zijn vermogensgrenzen.

Een deel van de renners rijdt ook op 40%, 80% en 120% en met de twee uiterste vormfactoren. Op basis daarvan fit het script per piste en discipline de exponent waarmee tijden uit relatieve vermogensverhoudingen worden afgeleid. De grootste gemeten relatieve fout in deze kalibratiesteekproeven lag tussen 1,15% en 6,64%, afhankelijk van de piste en discipline. Een ontbrekende of verouderde referentie wordt lokaal met dezelfde simulatie gemeten. Bij het toevoegen of bewerken van een renner in de rennerseditor (profiel, CP-, sprint- of reservefactor) worden de basistijden voor alle pistes en disciplines meteen opnieuw gemeten en in de lokale cache bewaard, en worden de records van de renner herberekend: de basistijd bij 100% moeilijkheid en de best mogelijke dagvorm (1,025). Ze staan als `record_<lap|200m|1000m|4000m>_<piste>_s` in het rennersprofiel. Voor de voorbeeldcatalogus schrijft `tools/generate_rider_time_records.gd` ze in `riders_config.example.cfg`. Verhoog `SprintQualification.VERSION` in `game/sprint_tournament/sprint_qualification.gd` en regenereer de tabel wanneer de kwalificatiestrategie, integratiestap of relevante racefysica wijzigt. De sleutel omvat discipline, geometrieversie en effectieve CP, piekvermogen en W′.

De rangschikking vergelijkt de afgeronde milliseconden. Bij gelijke tijd telt de laatste 100 m voor de vliegende 200 m en de Gentse baanronde en de laatste 200 m voor de langere baanronden. Als een renner in de groep met gelijke tijd geen vergelijkbare eindsplit heeft, beslist de opgeslagen loting voor de hele groep.

## Recuperatie, sessies en synchronisatie

Euromax gebruikt dezelfde H2H-integratiestap voor een live AI-uitzending en een versnelde manche. In hybride modus wordt het gekoppelde duel echt gereden. Onafhankelijke AI-duels in de twee vroegste rondes gebruiken een model met kwalificatietijd, vermogensprofiel, beschikbare W′ en de opgeslagen mancheloting. De duur en gewichten zijn afgestemd op 18 echte headless referentieduels met verschillende profielen, reserves en AI-sterktes op alle drie pistes. Reproduceer de steekproef met `test_sprint_tournament_physics.gd -- --calibration`. De uitslagen vermelden hoe de manche is afgewerkt.

Na de kwalificatierit opent een overzicht met alle tijden, vrijstellingen en de ingevulde tornooiboom. Je kunt het later opnieuw openen via **Tornooioverzicht**.

AI-herstel gebruikt de bewaarde virtuele wedstrijdklok. De aftelklok op de rollenbank gebruikt de werkelijk verstreken recuperatietijd en geeft standaard drie minuten advies. Start een volgende manche met de knop. In derde persoon wordt de avatar op de rollenbank eenmaal vanuit Godot gerenderd voor de achtergrond. De tweede weergave opent dezelfde Euromax-uitzending schermvullend. De tv-camera blijft aan de binnenkant van de piste en filmt boven de banking. De uitzending rendert tot 30 beelden per seconde op 960 × 540 in de tv en tot 1920 × 1080 schermvullend. De studiozinnen van EuroMax komen uit een eigen kleine wereld (`euromax/presenters/presenter_set.gd`): enkel de presentatoren zijn 3D, de cabine is per camerastand een gebakken afbeelding, en de piste wordt dan niet getekend. Finalereplays zijn lokale toestandsopnames met 20 samples per seconde en worden afgespeeld zonder de race opnieuw te simuleren.

Eén aansluitende trainersessie kan de kwalificatie, de eigen manches, de recuperatie en de cooling-down bevatten. De opname gebruikt eigen sensordata en exporteert indoor zonder fictieve GPS-beweging op de rollen. Opslaan en verlaten beëindigt de activiteit. Hervatten begint een nieuwe sessie. De normale instellingen voor lokale opslag en Strava blijven van toepassing.

Bij aangemelde profielen synchroniseert de service Sprint-checkpoints als privéoperaties. Afwijkende uitslagen blijven afzonderlijk beschikbaar. Selecteer in het tornooioverzicht expliciet de stand waarmee je wilt verdergaan. Op een ander toestel blijft de stand bruikbaar als de oorspronkelijke lokale replaybestanden ontbreken. Zie [ATProto fase 3](atproto/phase-3.md).

## Controle

```sh
godot --headless --path game --script res://tests/test_sprint_tournament.gd
godot --headless --path game --script res://tests/test_sprint_tournament_physics.gd
godot --headless --path game --script res://tests/test_sprint_tournament_flow.gd
cd sync-service
npm test
```

Meet de beeldsnelheid en beoordeel het tv-kader en de ritweergave op de doelhardware. Test daar ook de vlakke trainerweerstand, sensordata tijdens een uitzending, een Strava-upload met een testaccount en hervatten via een tweede aangemeld toestel.
