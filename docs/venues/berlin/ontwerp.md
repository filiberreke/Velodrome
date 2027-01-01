# Berlin: het Velodrom

Vierde stadion, gebouwd op 30 en 31 december 2026 naar het echte Velodrom aan de Landsberger Allee, met de opstelling van een zesdaagse-avond. Alles staat in `game/venues/berlin/` en `game/venues/berlin.tres`.

![Overzicht vanuit de bocht met de trappen](screenshots/01-overzicht.jpg)

## Keuzes van Tim (30/12)

- Sixdays-sfeer met een strook rennersboxen, niet de opstelling van het WK.
- Landenvlaggen aan het plafond boven het middenplein.
- Eigen spelsponsors, en een eigen logo **6 Tage Berlin**. Geen logo's van het echte event of van zijn sponsors.
- Geen Eerlijke Stef's in Berlin. Wielerprono hangt er in de plaats, met **enkel het logo** en geen grap erbij.
- Alleen het stadion: nog geen eigen zesdaagse-formule en nog geen promomateriaal.

## Maten

| Onderdeel | In het spel | Herkomst |
|---|---|---|
| Ronde | 250 m | [Technische fiche](https://convention.visitberlin.de/sites/default/files/2020-11/20190326%20Velo%20fact%20sheet%20deu_0.pdf) |
| Breedte en banking | 7,5 m; 13° op de rechte stukken, 45° in de bochten | [Rad und Kultur](https://radundkultur.wordpress.com/2016/12/12/velodrom/) |
| Binnenkant van de baan | 44,3 m breed | Fiche: vloer van 44 m, 38 m zonder veiligheidsstrook |
| Veiligheidsstrook | 3 m tot het glas | Afgeleid uit die 44 en 38 m |
| Zaal | Rond, binnenstraal 64,5 m, 16 pijlers | [Wikipedia](https://wikiwand.com/de/Velodrom_(Berlin)): 142 m doorsnede, overspanning 115 m, 16 pijlers |
| Onderkant staalwerk | 14,6 m | Fiche noemt 13 m vrije hoogte; iets hoger voor de camera's |
| Zitplaatsen | ongeveer 6.700 | Fiche: 5.668 vaste plaatsen; bij de zesdaagse staan er extra |

Geschat, want niet gevonden: de bochtstraal (20,5 m, gekozen zodat de binnenbreedte klopt), de overgangen (44 m), de plaats van de finish en de hoogte van de tribunes. De indeling van het middenplein volgt Tims foto's en is geen opgemeten plan.

## Indeling

Gezien vanuit de bocht met de trappen, zoals op de foto: finish links (+X), boxen rechts (-X), groot scherm in de verre bocht (+Z).

| Bestand | Inhoud |
|---|---|
| `berlin_arena.gd` | Baan, reclame, boarding, tribunes, buitenmuur, scherm met de stand, licht, camera van het menu |
| `berlin_roof.gd` | Spaakdak, lampen boven de baan, 25 landenvlaggen, bewegende spots |
| `berlin_stairs.gd` | Trappen, podium, kelder en gang onder de baan |
| `berlin_tunnel.gd` | De helling naar de stad, enkel in vrije training |
| `berlin_infield.gd` | Glazen reling, 12 landenboxen, jury, bar, Kurvenwurst, container met de rode wagen, kiosken, dj, publiek |
| `berlin_build.gd` | Hulpfuncties; alles met dezelfde afwerking wordt één mesh |
| `assets/source_blender/berlin/make_art.py` | Tekent 6 Tage Berlin, Kurvenwurst en het bord van Wielerprono |

![Middenplein met bar, persmuur en Kurvenwurst](screenshots/04-middenplein.jpg)

![In de wedstrijd, na de finish](screenshots/03-wedstrijd.jpg)

De tribunes hebben een eigen `crowd_kit`, zodat ze donkerder kunnen zijn dan het middenplein. `crowd.gdshader` kreeg daarvoor `house_light`, `house_from` en `house_to`; in de andere stadions verandert er niets.

## De weg naar buiten

![De trappen en de gang onder de baan](screenshots/02-trappen.jpg)

In vrije training, en alleen daar: **T** 5 seconden vasthouden. Zie `docs/roubaix-tour.md`, "Het Velodrom in en uit".

- De gang loopt recht vanuit het midden van de bocht onder de baan door (`x = 0`), 4,8 m breed en 2,8 m hoog. Op `z = -76` hangt
  een rolluik met "RAMPE" (`BerlinShutter`); daarachter begint de tunnel van `berlin_tunnel.gd`.
- Het podium tussen de smalle trappen (`BerlinPlatform`) zakt 4,6 m. De vloer erachter klapt neer tot `RAMP_TOP` (`z = -26`).
  Samen 22,5 m helling voor 3,2 m hoogte: gemiddeld 14 %, op het steilst 17 %.
- Naar buiten: van de rechte lijn voor de meet schuin over het middenplein naar de helling. De reling gaat daar 5,8 m open. Naar
  binnen: rechtdoor en door het bestaande poortje tussen de boxen, op `z = 0`.
- Vier statafels op die twee lijnen zijn weggelaten. Mensen die er staan, stappen opzij (`clear_way()`).
- Tijdens een training is het middenplein leeg. Wie van buiten komt, rijdt een volle zesdaagse binnen (`welcome()`).
- Alles staat terug zoals het was zodra de training stopt.

![De helling op, het middenplein in](screenshots/05-helling.jpg)

![De ingang onder het dak, in de stad](screenshots/06-ingang.jpg)

## Aangesloten

Menu, wedstrijden, omnium, sprinttoernooi, sprint-omnium, trainingen, intro met eigen vlucht, afvalling (weg naar de boxen), rennerrecords en basistijden. Uitslagen gebruiken de finishcamera, zoals in Gent.

- Basistijden: `generate_sprint_qualification.gd -- --venue=berlin` meet één stadion en laat de rest ongemoeid.
- `sprint_ai_result.gd`: 101,65 s voor Berlin, afgeleid uit dezelfde kalibratie als het Vélodrome (verhouding 1,0148).
- ATProto: `berlin` staat nu in de lijst van stadions in `rideDetails.json`. Een oudere versie van dat schema weigert ritten uit Berlin, dus publiceer het opnieuw vóór de release.

## Controle

`tests/test_berlin_venue.gd` bewaakt de maten, de open trappen, de vlaggen, de weg naar de boxen, de reclame en de vlucht van de intro. De beeldsnelheid op een echte videokaart is niet gemeten. Op dezelfde software-renderer, 12 punten rond de baan op 1280 × 720:

| Stadion | ms per beeld | Draw calls |
|---|---:|---:|
| Vélodrome | 379-403 | 791 |
| Gent | 341-350 | 1.000 |
| Berlin | 278-301 | 578 |
