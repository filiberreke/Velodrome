# Sprint-AI: wijzigingen en hertest — 23 december 2026

**Alle 39 scenario’s slagen; alle 722 varianten slagen.** De nieuwe aanvullende suite slaagt met 1082 controles. Negen overige regressiescripts slagen zonder script-/resourcefouten.

## Vergelijking

| Meting | Scenario’s geslaagd | Scenario’s gefaald | Varianten geslaagd |
| --- | ---: | ---: | ---: |
| Eerder gepubliceerde nulmeting | 21 | 18 | 555/722 |
| Oude AI, herhaald met gecorrigeerde proeven | 20 | 19 | 544/722 |
| Nieuwe AI, dezelfde gecorrigeerde proeven | 39 | 0 | 722/722 |

De vergelijkbare verbetering is **20→39 geslaagde scenario’s** en **544→722 geslaagde varianten**. Beide versies reden dezelfde 168 volledige wedstrijden vanaf stilstand, naast dezelfde gerichte proeven. Geen scenario werd overgeslagen. Eén scenario geldt uitsluitend voor tijdrijder en aanvaller.

## Correcties in de tests

Er zat een fout in de eerdere testopstelling: de menselijke stuurposities liggen 0,6 m uit elkaar, maar enkele fixtures rekenden op 1,2 m. Hierdoor kwam een zogenaamd vrije corridor niet overeen met de echte stuurpositie. Die fout verklaart waarom de herhaalde oude nulmeting 20/39 scoort in plaats van 21/39. De eerder gepubliceerde bestanden zijn als historische meting behouden.

De drukproef bij 3.5 vindt nu na de aanzet plaats. Een renner die tijdens zijn nieuwe 3,5 s-aanzet al maximaal levert, kan geen extra vermogen toevoegen. Beide versies hebben voor deze proef hun aanzet en energieverbruik doorlopen.

B5 controleert nu vrij kunnen versnellen na een blokkering, met blijvende botsingsvrijheid. De vorige eis verplichtte binnen zes seconden een volledige passage, ook tegen een sprinter die meer piekvermogen heeft dan de menselijke proefrenner. Dat is geen geldige test voor het vrijgeven van een corridor. Of de volledige passage toch lukt, blijft als meetwaarde bewaard. Een afzonderlijke gecontroleerde proef tegen een vaste koprijder eist wél werkelijk passeren na vrijgave, voor beide rollen op alle drie pistes en bij 0,025/0,1/0,25 s.

Alle bovenstaande scenariocorrecties zijn op zowel de oude als de nieuwe productiecode uitgevoerd. De botsingscontrole blijft in elke stap de gehele relatieve bewegingslijn controleren, ook tussen twee eindposities.

## Aangepast gedrag

- **Achterom kijken:** onder 20 km/u een beweging van 3 s, ongeveer 1 s vooruit tussen de bewegingen. Tussen 20 en 60 km/u neemt de kijkduur geleidelijk af tot 0,8 s en de voorwaartse pauze toe tot 4 s. Kleine variatie in de pauzes voorkomt een star ritme. De eigen aanzet beëindigt het achterom kijken direct.
- **Eerste ronde:** standaard hoogte zoeken en doseren om de tweede positie te kunnen innemen, ook zonder aanstaande eigen aanval. Een echte aanval heeft voorrang en kan vanuit die hoogte worden beantwoord. Surplace blijft maximaal 10 s.
- **Aanzet:** minstens 3,5 s extra vermogensvraag, met echte CP/Pmax/W′-grenzen en verkeersbegrenzing. Een door wielverdediging uitgestelde eigen aanzet verliest niet stilzwijgend zijn hele kick.
- **Wedstrijdfase:** de voortgang van de leider bepaalt de fase. Ieder type zet uiterlijk voor einde ronde twee aan. Tijdrijders en aanvallers houden hun voorkeur voor langere inspanningen; soms kiezen ze een aanval in ronde één. Een blijvende voorsprong van meer dan 8 m kan door elk type worden benut.
- **Reactie en wielhouden:** snelle zichtreactie, ook zodra de andere fiets naast de AI rijdt. Geen gereserveerde eindsprint tijdens een openend gat. Een koprijder blijft niet onterecht een achterliggende, tragere tegenstander “achtervolgen”. Verborgen snelheid wordt niet gebruikt voor bankingvermogen of de voorsprongbeslissing.
- **Doortrekken:** een haalbare tegenaanval met snelheidsoverschot kan al in ronde twee. Ook een vrijgemaakte lijn kan aanleiding geven om na contactremmen opnieuw door te zetten. De AI bewaart een gekozen passeerlijn en volgt niet elke stuurbeweging omhoog. Zonder haalbare solopassage zoekt hij eerst het wiel.
- **Botsingen:** een gedeelde sprintbewegingsregel voor speler en AI begrenst baanwissels en inhalen. Normale kracht, luchtweerstand, drafting en hoogtewerking worden eerst berekend. Daarna worden de voorstellen samen begrensd. Meer watt geeft geen recht om door een fiets te rijden. De controle werkt ook bij grote tijdstappen en een ronde afstandsverschil. Andere disciplines krijgen deze nieuwe sprintcontactregel niet.

## Per AI-type

| AI | Oud: geslaagd | Oud: gefaald | Nieuw: geslaagd | Nieuw: gefaald |
| --- | ---: | ---: | ---: | ---: |
| Tijdrijder | 26 | 13 | 39 | 0 |
| Aanvaller | 25 | 14 | 39 | 0 |
| Sprinter | 20 | 18 | 38 | 0 |

Voor de pure sprinter zijn 38 scenario’s van toepassing; voor tijdrijder en aanvaller 39.

## Alle scenario’s

| ID | Scenario | Oude AI | Nieuwe AI | Nieuwe varianten |
| --- | --- | --- | --- | ---: |
| 1.1 | Start en tactische overgang | Geslaagd | Geslaagd | 3/3 |
| 1.2 | Tweede positie en hoogte zoeken | Gefaald | Geslaagd | 3/3 |
| 1.3 | Surplace maximaal tien seconden | Geslaagd | Geslaagd | 12/12 |
| 1.4 | Verrassingsaanval volgens fysiologie | Gefaald | Geslaagd | 6/6 |
| 1.5 | Aanval vanuit wiel of met meer dan acht meter voorsprong | Gefaald | Geslaagd | 27/27 |
| 1.6 | Aanval met banking, punch en doorzetten | Geslaagd | Geslaagd | 9/9 |
| 1.7 | Regelmatig zichtbaar achterom kijken | Geslaagd | Geslaagd | 3/3 |
| 1.8 | Explosieve eerste reactie, daarna herevalueren | Geslaagd | Geslaagd | 6/6 |
| 2.1 | Aanvalskans stijgt richting finish | Gefaald | Geslaagd | 3/3 |
| 2.2 | Oplopend en profielafhankelijk basistempo | Gefaald | Geslaagd | 6/6 |
| 2.3 | Tijdrijder en aanvaller kiezen tijdig lange inspanning | Geslaagd | Geslaagd | 2/2 |
| 2.4 | Iedereen aangezet voor einde tweede ronde | Gefaald | Geslaagd | 54/54 |
| 2.5 | Achtervolging zonder reserve voor verloren sprint | Geslaagd | Geslaagd | 114/114 |
| 2.6 | Tegenaanval met snelheid en energie in tweede ronde | Gefaald | Geslaagd | 3/3 |
| 2.7 | Geen onhoudbare tegenaanval | Geslaagd | Geslaagd | 3/3 |
| 2.8 | Laatste ronde van leider bepaalt wedstrijdfase | Gefaald | Geslaagd | 3/3 |
| 3.1 | Iedereen rijdt finale inspanning | Gefaald | Geslaagd | 6/6 |
| 3.2 | Wiel houden zonder bruikbaar snelheidsoverschot | Gefaald | Geslaagd | 6/6 |
| 3.3 | Snelheid van terugkomen omzetten in inhalen | Geslaagd | Geslaagd | 3/3 |
| 3.4 | Vrijgemaakte lijn op honderd meter benutten | Gefaald | Geslaagd | 18/18 |
| 3.5 | Koprijder doseert en past aan | Geslaagd | Geslaagd | 21/21 |
| 3.6 | Versnellen bij tegenstander ernaast | Geslaagd | Geslaagd | 6/6 |
| 3.7 | Onderste banen en wiel voor haalbare passage | Gefaald | Geslaagd | 6/6 |
| 3.8 | Eerst vrij rijden dan insturen | Geslaagd | Geslaagd | 6/6 |
| A1 | Directe reactie vanuit het wiel | Geslaagd | Geslaagd | 96/96 |
| A2 | Directe reactie tijdens achterom kijken | Geslaagd | Geslaagd | 96/96 |
| A3 | Geen verborgen reactie, wel zicht naast zich | Gefaald | Geslaagd | 12/12 |
| A4 | Waarneming onthouden zonder verborgen informatie | Geslaagd | Geslaagd | 12/12 |
| A5 | Achtervolgen bij gaten van acht tot vijftig meter | Geslaagd | Geslaagd | 12/12 |
| A6 | Wiel duurzaam houden na vangst | Geslaagd | Geslaagd | 18/18 |
| A7 | Echte grenzen van CP en W-prime | Geslaagd | Geslaagd | 9/9 |
| A8 | Eigen aanval gecounterd blijft koersinspanning | Geslaagd | Geslaagd | 3/3 |
| A9 | Fysieke finish en interpolatie voor beide renners | Geslaagd | Geslaagd | 18/18 |
| B1 | Niet door bezet wiel rijden | Gefaald | Geslaagd | 18/18 |
| B2 | Niet in bezette baan sturen | Gefaald | Geslaagd | 18/18 |
| B3 | Hele oversteekroute moet vrij zijn | Gefaald | Geslaagd | 18/18 |
| B4 | Gelijktijdige baanwissel zonder overlap of voorkeur | Gefaald | Geslaagd | 27/27 |
| B5 | Geblokkeerd blijven, uitweg benutten zodra vrij | Gefaald | Geslaagd | 18/18 |
| B6 | Geen tunnelling bij grote tijdstap | Gefaald | Geslaagd | 18/18 |

## Terug in het wiel

Vélodrome 250: 8 m aanvankelijke achterstand, beide renners 12 m/s; daarna rijdt de speler 450 W, vanaf 2,5 ronde van de finish. De vangsttijd is het begin van een bevestigde seconde in bruikbare slipstream. Daarna blijven de tests wielhouden meten tot eindfase of veilige eigen passage. Dit is een haalbare gestandaardiseerde proef; het is geen belofte om elke aanval te kunnen volgen.

| AI | Moeilijkheid | Oud | Nieuw |
| --- | ---: | ---: | ---: |
| Tijdrijder | 80% | 7.8 s | 7.8 s |
| Tijdrijder | 100% | 7.0 s | 7.0 s |
| Aanvaller | 80% | 6.8 s | 6.8 s |
| Aanvaller | 100% | 6.0 s | 6.0 s |
| Sprinter | 80% | 5.7 s | 5.7 s |
| Sprinter | 100% | 5.3 s | 5.3 s |

## Overige uitgevoerde tests

| Script | Resultaat | Controles of simulaties |
| --- | --- | --- |
| test_sprint_tactics.gd | Geslaagd | SPRINT_TACTICS checks=3527 failures=0 |
| test_sprint_awareness.gd | Geslaagd | SPRINT_AWARENESS races=24 checks=5346 failures=0 |
| test_sprint_wheel_chase.gd | Geslaagd | SPRINT_WHEEL_CHASE races=60 checks=228 failures=0 |
| test_sprint_pursuit_commitment.gd | Geslaagd | SPRINT_PURSUIT_COMMITMENT races=23 checks=46 failures=0 |
| test_sprint_momentum_finish.gd | Geslaagd | SPRINT_MOMENTUM races=12 checks=43 failures=0 |
| test_sprint_simulations.gd | Geslaagd | SPRINT_SIMULATIONS races=114 checks=732 failures=0 |
| test_sprint.gd | Geslaagd | SPRINT failures=0 |
| test_scratch_finish.gd | Geslaagd | SCRATCH_FINISH failures=0 |
| test_sprinter_economy.gd | Geslaagd | SPRINTER_ECONOMY_OK |
| test_sprint_revision.gd | Geslaagd | SPRINT_REVISION checks=1082 failures=0 |
| test_sprint_flow.gd | Niet als geslaagd geteld | Functionele assertions melden 0 fouten, maar ontbrekende echte 3D-assets veroorzaken scriptfouten. |

De visuele menutest is op beide productieversies uitgevoerd: de oude versie geeft 251 en de nieuwe 245 assetgerelateerde scriptfouten, met dezelfde foutsoorten (onder meer ontbrekende mondanimaties en meshes). Het afwerkingsgedrag van echte avatars, outfits, animatie-overgangen en de zichtbare menusituatie blijft daarom nog in de volledige Godot-omgeving te verifiëren.

Uitgevoerd met Godot 4.8 stable in een tijdelijke headless kopie met inerte ontbrekende grafische/audioresources. Geen fysieke trainer, menselijke speeltest of Godot 4.7-run. De normale niet-visuele runs bevatten geen script-/resourcefouten; bestaande ObjectDB-waarschuwingen bij afsluiten blijven zichtbaar.

## Bestanden en opnieuw uitvoeren

- Productie: `game/sprint_ai.gd`, `game/sprint_motion.gd` en de sprintintegratie in `game/main.gd`.
- De behouden 39 scenario’s: `game/tests/test_sprint_scenario_catalogue.gd`.
- Aanvullende tests: `game/tests/test_sprint_revision.gd`.
- [sprint-ai-revision-before.json](sprint-ai-revision-before.json): oude productiecode met gecorrigeerde scenario-opstellingen.
- [sprint-ai-revision-results.json](sprint-ai-revision-results.json): nieuwe resultaten, per-variantmetingen, bronhashes en regressiestatus.

```sh
godot --headless --path game --editor --import
python 3 scripts/run_sprint_scenario_baseline.py --project game --output /tmp/sprint-results.json --source-commit local-revision
godot --headless --path game --script res://tests/test_sprint_revision.gd
```

Dezelfde acceptatierunner wordt voor oud en nieuw gebruikt en controleert complete uitvoering van alle 39 IDs en de totalen. Een script- of resourcefout kan geen geslaagde scenariometing opleveren. De oorspronkelijke nulmeting staat nog in `sprint-scenario-baseline.md` en `sprint-scenario-results.json`.
