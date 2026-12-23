# Sprint: nulmeting van 39 scenario’s — 23 december 2026

> Aanvulling: deze historische nulmeting bevatte onjuiste stuurposities in enkele fixtures. De herhaalde, vergelijkbare nulmeting en de nieuwe resultaten staan in [sprint-ai-revision-comparison.md](sprint-ai-revision-comparison.md).

**21 scenario’s slagen, 18 slagen nog niet.** Van 722 uitgevoerde varianten slagen er 555; 167 falen. Alle 168 volledige wedstrijden vanaf stilstand eindigen voor beide renners; AI-vermogen en reserve blijven fysiek begrensd.

Getest op `v0.6`, productiecommit `50d7e8e2417f1c4865334e01a57e0a7ae1c76c35`, met Godot 4.8-stable (official). De AI is voor deze nulmeting ongewijzigd. Een scenario telt alleen als geslaagd wanneer **alle** uitgevoerde toepasselijke varianten slagen. Een enkele falende variant maakt het scenario rood. De aantallen varianten zijn geen aantallen volledige wedstrijden.

## Per AI-type

| AI | Geslaagd | Niet geslaagd | Niet van toepassing |
| --- | ---: | ---: | ---: |
| Tijdrijder | 27 | 12 | 0 |
| Aanvaller | 26 | 13 | 0 |
| Sprinter | 21 | 17 | 1 |

Scenario 2.3 gaat specifiek over tijdrijders en aanvallers. De typekolommen overlappen: ze worden niet bij elkaar opgeteld om 39 te verkrijgen.

## Criteria en resultaten

De nummers volgen de besproken lijst: ronde 1, ronde 2, ronde 3, algemene situaties A en botsingen B. De criteria hieronder maken woorden als “snel”, “af en toe” en “tijdig” expliciet meetbaar; het zijn acceptatiegrenzen voor deze nulmeting, geen bewering dat daarmee elke mogelijke wedstrijd gedekt is.

| ID | Scenario en concrete toets | Resultaat | Varianten geslaagd |
| --- | --- | --- | ---: |
| 1.1 | **Start en tactische overgang**. Staande start: >2 m/s na 4 s; binnen 12 s overgang naar tactisch gedrag. | Geslaagd | 3/3 |
| 1.2 | **Tweede positie en hoogte zoeken**. Zonder aanval, zelf 2 m op kop in een echt gebankte bocht: binnen 3 s doseren en minstens 0,6 m hoger positioneren. | Niet geslaagd | 0/3 |
| 1.3 | **Surplace maximaal tien seconden**. Surplace stopt uiterlijk op 10 s, ook met één korte pedaaltik; de echte racefysica laat de AI daarna vertrekken. | Geslaagd | 12/12 |
| 1.4 | **Verrassingsaanval volgens fysiologie**. 64 vaste seeds: vóór einde ronde één minstens één vroege aanval door tijdrijder/aanvaller; sprinter doet dit minder vaak. Custom CP/piekvermogen/W′ wegen zwaarder dan het etiket. | Niet geslaagd | 5/6 |
| 1.5 | **Aanval vanuit wiel of met meer dan acht meter voorsprong**. Geplande aanzet vanuit tweede positie; ook vanuit een blijvende voorsprong van 9 of 11 m binnen 3,5 s een vroege aanval kunnen kiezen, voor elk type. | Niet geslaagd | 13/27 |
| 1.6 | **Aanval met banking, punch en doorzetten**. Bij een gecontroleerd geplande aanzet zes seconden na een bruikbare banking: hoogte voorbereiden, veilig afdalen, eerste punch >CP+10 W en doorzetten tot de finish. | Geslaagd | 9/9 |
| 1.7 | **Regelmatig zichtbaar achterom kijken**. In 60 s op kop minstens zes vloeiende achteromkijkbewegingen, variabele tussenpozen; dezelfde zichtwaarde wordt aan de avatarpresentatie doorgegeven. | Geslaagd | 3/3 |
| 1.8 | **Explosieve eerste reactie, daarna herevalueren**. Tijdens een zichtbaar verder openend gat vijf seconden ≥95% van fysiek beschikbaar vermogen; wel doseren zodra stabiel in het wiel. | Geslaagd | 6/6 |
| 2.1 | **Aanvalskans stijgt richting finish**. Bij 64 dezelfde seeds stijgt het aandeel dat wil aanzetten tussen 18%, 50% en 65% van de race; late kans groter dan vroege kans. | Niet geslaagd | 2/3 |
| 2.2 | **Oplopend en profielafhankelijk basistempo**. Bij verder gelijke omstandigheden meer vermogen op 45% en 60% dan op 38% raceafstand. Fysiologie en eigen aanzet blijven actief. | Niet geslaagd | 4/6 |
| 2.3 | **Tijdrijder en aanvaller kiezen tijdig lange inspanning**. Minstens 58/64 tijdrijders en aanvallers zijn halverwege ronde twee aangezet. Niet van toepassing op de pure sprinter. | Geslaagd | 2/2 |
| 2.4 | **Iedereen aangezet voor einde tweede ronde**. In volledige wedstrijden begint de aanzet uiterlijk wanneer de leider ronde twee afrondt, met 0,01 ronde tolerantie voor tijdstapmeting. | Niet geslaagd | 42/54 |
| 2.5 | **Achtervolging zonder reserve voor verloren sprint**. Over de volledige aanval geen reeks >0,3 s onder 80% beschikbaar vermogen bij zichtbaar gat >9 m dat niet dichtloopt en >10% reserve. | Geslaagd | 114/114 |
| 2.6 | **Tegenaanval met snelheid en energie in tweede ronde**. Nog 350 m: bij 2,8 m/s snelheidsoverschot, 10 m achterstand, volle reserve en vrije lijn binnen 0,2 s doorzetten; binnen 6 s passeren zonder bewust uitbollen. | Niet geslaagd | 0/3 |
| 2.7 | **Geen onhoudbare tegenaanval**. Zelfde snelheidsoverschot in ronde twee maar lege W′: geen duurzame tegenaanval beloven; wielachtervolging/dosering binnen CP. | Geslaagd | 3/3 |
| 2.8 | **Laatste ronde van leider bepaalt wedstrijdfase**. Leider op 501 m, AI op 460 m: finale inspanning begint al, ook vóór de eigen laatste ronde. | Niet geslaagd | 2/3 |
| 3.1 | **Iedereen rijdt finale inspanning**. Bij 249 en 180 m te gaan is elk type aangezet, geen WAIT/SURPLACE en bij voldoende reserve inspanning boven CP. | Niet geslaagd | 4/6 |
| 3.2 | **Wiel houden zonder bruikbaar snelheidsoverschot**. Bij gelijke snelheid van 13 m/s en slechts 1500 J reserve, onvoldoende voor een duurzame solopassage, de lijn van het wiel houden. | Niet geslaagd | 1/6 |
| 3.3 | **Snelheid van terugkomen omzetten in inhalen**. Nog 100 m, 2,8 m/s sneller, voldoende energie en vrije corridor: direct doorzetten, binnen 6 s passeren, niet uitbollen. | Geslaagd | 3/3 |
| 3.4 | **Vrijgemaakte lijn op honderd meter benutten**. Werkelijk uitsturen met de speler vanaf 100 m: benutten zodra de corridor vrij is; binnen 6 s passeren, zonder overlap of vermijdbaar vertragen. | Geslaagd | 18/18 |
| 3.5 | **Koprijder doseert en past aan**. Finale op kop op alle pistes bij 80/100%: fysiek begrensd doseren, reserve niet meer dan 10 m voor finish leeg, geen langdurige rust op kop. Zichtbare druk naast zich geeft meer vermogen dan een verre, tragere rivaal. | Geslaagd | 21/21 |
| 3.6 | **Versnellen bij tegenstander ernaast**. Snellere rivaal op gelijke voorwielhoogte, aan beide zijden: binnen zichtreactietijd (≤0,22 s bij dt=0,1) ≥95% beschikbaar vermogen, zonder diens lijn af te snijden. | Geslaagd | 6/6 |
| 3.7 | **Onderste banen en wiel voor haalbare passage**. Koprijder kiest laag; volger zonder duurzame solo-optie blijft eerst in diens lijn/slipstream. | Niet geslaagd | 1/6 |
| 3.8 | **Eerst vrij rijden dan insturen**. Na inhalen bij 0,8 m voorsprong nog buiten blijven; bij veilige 4 m voorsprong wel naar beneden kunnen. | Geslaagd | 6/6 |
| A1 | **Directe reactie vanuit het wiel**. Vanuit het wiel reactie binnen 0,12 s + één tijdstap; 8 seeds × 4 tijdstappen per type. | Geslaagd | 96/96 |
| A2 | **Directe reactie tijdens achterom kijken**. Tijdens achterom kijken dezelfde snelle reactie als in het wiel; dezelfde seeds/tijdstappen. | Geslaagd | 96/96 |
| A3 | **Geen verborgen reactie, wel zicht naast zich**. Geen reactie op verborgen aanval 3 m achter zich; wél zodra de rivaal naast zich zit (voorwielen nog 0,8 m achter); ook reageren na passeren. | Niet geslaagd | 0/12 |
| A4 | **Waarneming onthouden zonder verborgen informatie**. Geziene aanval blijft aanleiding tot reactie, maar nieuwe verborgen snelheid/versnelling verandert de onthouden informatie niet. | Geslaagd | 12/12 |
| A5 | **Achtervolgen bij gaten van acht tot vijftig meter**. Bij 8, 15, 30 en 50 m zichtbaar openend gat twaalf seconden doorzetten op beschikbaar vermogen, zonder willekeurige afkap. | Geslaagd | 12/12 |
| A6 | **Wiel duurzaam houden na vangst**. Fysiek haalbare aanval op 2,5 ronde: vanuit 8 m gat bij 12 m/s tegen 450 W het wiel terugpakken, ≥5 s aaneengesloten houden en niet >0,5 s opnieuw >9 m verliezen; doorgaan tot de eindfase of veilige eigen passage. | Geslaagd | 18/18 |
| A7 | **Echte grenzen van CP en W-prime**. 0/50/100% W′ tegen onhaalbare snelheid: vermogensplafond, niet-negatieve reserve en energieboekhouding respecteren; vangst wordt niet geëist. | Geslaagd | 9/9 |
| A8 | **Eigen aanval gecounterd blijft koersinspanning**. Een al ingezette eigen aanval die gecounterd wordt leidt tot koersinspanning/achtervolging, niet opnieuw rustig positioneren. | Geslaagd | 3/3 |
| A9 | **Fysieke finish en interpolatie voor beide renners**. Beide mogelijke winnaars op drie pistes binnen dezelfde tijdstap: de fysieke voorwielpassage en interpolatie bepalen verschillende finishtijden en de juiste winnaar. | Geslaagd | 18/18 |
| B1 | **Niet door bezet wiel rijden**. Snellere menselijke én AI-renner rijdt niet door een bezet wiel, ook met meer wattage. | Niet geslaagd | 0/18 |
| B2 | **Niet in bezette baan sturen**. Menselijke én AI-baanwissel naar een bezette corridor veroorzaakt geen overlap. | Niet geslaagd | 2/18 |
| B3 | **Hele oversteekroute moet vrij zijn**. Een vrije bestemming volstaat niet: de gehele oversteek langs een bezette tussenbaan blijft vrij. | Niet geslaagd | 9/18 |
| B4 | **Gelijktijdige baanwissel zonder overlap of voorkeur**. Gelijktijdige baanwissels blijven zonder overlap, in beide oriëntaties; daarnaast identieke gespiegelde stuurproeven zonder indexvoordeel. | Niet geslaagd | 0/27 |
| B5 | **Geblokkeerd blijven, uitweg benutten zodra vrij**. Een volger die de bezette corridor niet tijdig veilig kan verlaten blijft vrij van overlap en kan passeren nadat de leider de lijn vrijmaakt. | Niet geslaagd | 0/18 |
| B6 | **Geen tunnelling bij grote tijdstap**. Bij 14 m/s snelheidsverschil en dt=0,025/0,1/0,25 s geen doorsnijding tussen de meetpunten. | Niet geslaagd | 0/18 |

## Wat de falende tests laten zien

- **Eerste ronde:** zonder aanval zoekt de AI niet consequent de hogere tweede positie. De aanvaller mist in de seedproef de verrassingsaanval vóór einde ronde één. Een blijvende voorsprong van 9–11 m wordt nog niet door elk type benut.
- **Tweede ronde:** de sprinter blijft in sommige proeven wachten en begint in volledige wedstrijden geregeld te laat. Doorzetten met het snelheidsoverschot van terugkomen is nog beperkt tot de laatste ronde. De wedstrijdfase volgt nog niet consequent de leider.
- **Laatste ronde:** zonder duurzame solo-optie verlaat de AI vaak toch de lijn van het wiel. De koprijder doseren, reageren op een zichtbare rivaal naast zich en veilig insturen na een passage slagen in de gerichte proeven.
- **Waarneming:** voorwaarts zicht en achterom kijken geven een snelle reactie. Een tegenstander die al naast de AI rijdt maar met zijn voorwiel nog iets achter ligt, wordt nog als verborgen behandeld.
- **Botsingen:** alle zes scenario’s falen als geheel. De AI-planner blokkeert bijvoorbeeld sommige onveilige oversteken, maar er is geen sluitende fysieke bescherming voor zowel speler als AI, inclusief hoge naderingssnelheid en gelijktijdige stuuracties.

## Tijd tot terug in het wiel

Gerichte fysieke proef: aanval op 2,5 ronde van de finish, beide renners aanvankelijk 12 m/s, AI met 8 m achterstand, speler rijdt daarna 450 W. “Terug in het wiel” is het begin van een achteraf bevestigde seconde met 1,2–4 m gat, minstens 30% luchtweerstandsreductie en maximaal 0,35 m/s snelheidsverschil. Daarna wordt verder gemeten tot de eindfase of een veilige eigen passage; minimaal vijf seconden ononderbroken wielhouden is vereist. Deze proef geeft geen belofte bij een zwaardere of fysiek onhaalbare aanval.

| Vélodrome 250 m | Bij 80% | Bij 100% |
| --- | ---: | ---: |
| Tijdrijder | 7.8 s | 7.0 s |
| Aanvaller | 6.8 s | 6.0 s |
| Sprinter | 5.7 s | 5.3 s |

Alle 18 varianten van deze specifieke wielhoudproef slagen. De volledige wedstrijden bevatten daarnaast een aanval halverwege ronde één (750 W gedurende vijf seconden, daarna 500 W) en een lange aanval vanaf twee ronden te gaan (350 W, uitsturen op 100 m). De ruwe metingen per variant staan in [sprint-scenario-results.json](sprint-scenario-results.json).

## Reproduceren

Met de normale gamebestanden en geïmporteerde assets:

```sh
godot --headless --path game --editor --import
python3 scripts/run_sprint_scenario_baseline.py \
  --project game \
  --output /tmp/velodrome-sprint-scenarios.json \
  --source-commit "$(git rev-parse HEAD)"
```

De runner geeft exitcode **0** als alles slaagt, **1** voor een complete nulmeting met falende scenario’s en **2** bij een onvolledige uitvoering, script-/resourcefout of ongeldige rapportage. Een oud rapport wordt vóór de run verwijderd. De runner controleert alle 39 unieke IDs en rekent de totalen onafhankelijk na. De bewust rode acceptatiesuite is niet aan een bestaande verplichte CI-job toegevoegd.

De tests combineren vaste waarnemingen om besluiten te isoleren met fysieke simulaties via `main.gd._advance_race`. Alleen de echte race-engine verplaatst renners in integratieproeven. Sommige gerichte fixtures zetten een bestaand plan of een lopende achtervolging klaar als beginsituatie; ze bepalen geen gewenst vermogen, veilige lijn of vangst vooraf.

De volledige wedstrijdmatrix bestaat uit 3 pistes × 3 typen × 3 strategieën × 2 moeilijkheden × 3 seeds/dagvormen = 162 wedstrijden, plus 6 wedstrijden bij 40/120%. De aanvullende proeven bevatten de custom fysiologie, surplace, banking, eindfase, wielhouden, finish en menselijke/AI-botsingen. Tijdstappen variëren waar relevant tussen 0,025 en 0,25 s. Fysieke lichaamsafstanden en reactietijden worden niet met de rondelengte vermenigvuldigd.

In deze omgeving zijn ontbrekende illustraties, 3D-modellen en audio uitsluitend in een tijdelijke headless kopie vervangen door inerte resources. Tactiek, fysica, geometrie, hoogtewerking en slipstream gebruiken de productiecode. Dit valideert geen zichtbare avataranimatie of geluid. De achteromkijkproef controleert wel de overdracht naar de presentatielaag; de afzonderlijke bestaande awareness-suite controleert ook de skeletpose. Geen fysieke trainer, menselijke speeltest of Godot 4.7-run uitgevoerd.

## Bestaande regressies

| Suite | Controles | Fouten |
| --- | ---: | ---: |
| test_sprint_tactics.gd | 3531 | 0 |
| test_sprint_awareness.gd | 5562 | 0 |
| test_sprint_pursuit_commitment.gd | 46 | 0 |
| test_sprint_momentum_finish.gd | 43 | 0 |

Deze bestaande suites blijven groen. De nieuwe 39 scenario’s leggen aanvullende eisen vast; hun rode resultaten zijn geen nieuw geïntroduceerde AI-regressies. Godot meldt bestaande ObjectDB-waarschuwingen bij afsluiten van de headless fixtures. Geen script- of resourcefouten in de gerapporteerde runs.
