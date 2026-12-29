# Sprint-omnium

Open **Tornooien → Sprint-omnium**. Kies Vélodrome, Gent of Roubaix en 12 of 18 renners. Vijf onderdelen, elk één keer:

| | Onderdeel | Vélodrome (250 m) | Gent (166,67 m) | Roubaix (500 m) |
|---|---|---|---|---|
| 1 | Kilometer tijdrit, staande start | 4 ronden | 6 ronden | 2 ronden |
| 2 | Baanronde, vliegende start | 250 m | 166,67 m | vliegende 200 m |
| 3 | Verkorte afvalling (12 / 18 renners) | 12 / 18 ronden, elke ronde een afvaller | idem | 6 / 9 ronden, elke halve ronde een afvaller |
| 4 | Keirintornooi, 1500 m, derny weg op 750 m | 6 ronden | 9 ronden | 3 ronden |
| 5 | Sprintduels volgens klassement | 3 ronden | 3 ronden | 2 ronden |

De laatste twee renners van de afvalling rijden nog twee afvallijnen verder om de zege.

**Keirin.** Reeksen van zes, slangverdeling volgens het klassement. Elke renner rijdt één reeks: met 12 renners twee reeksen, met 18 renners drie. Er zijn geen halve finales of finales; het totaalklassement volgt de gereden tijden over alle reeksen (bij gelijke tijd telt de startvolgorde).

**Sprint.** Nummer 1 tegen 2 om de zege, 3 tegen 4 om plaats 3, enzovoort. Eén manche per duel, de hoogste finale als laatste.

## Punten

Volgens de tabellen van de [Rotterdam Sprint Cup 2007](https://en.wikipedia.org/wiki/2007_Rotterdam_Sprint_Cup) (zesdaagse van Rotterdam): de eerste zes krijgen punten.

- tijdrit: 6-5-4-3-2-1
- sprint en keirin: 10-7-5-3-2-1

Eigen keuzes, omdat de bron er niets over zegt: de afvalling telt als wedstrijd (10-7-5-3-2-1), kilometer en baanronde als tijdrit. Bij gelijke punten beslist de beste plaats in het laatst gereden onderdeel. De tabellen staan in `game/sprint_omnium/sprint_omnium_rules.gd`.

## AI, reserve en vermoeidheid

Alle AI-wedstrijden worden echt gereden met de bestaande racefysica en AI (keirin-AI, afvallings-AI, sprint-AI). Niets wordt geschat. Ook een overgeslagen wedstrijd wordt versneld gesimuleerd. De tijdritten rijden op hetzelfde CP/W'-model, zie `sprint_omnium_solo.gd`.

Elke AI-renner neemt zijn W'-reserve en vermoeidheid mee naar het volgende onderdeel, zoals in het sprinttornooi (`wprime = wmax * reserve`, `fatigue = (1 - reserve) * 0.10`). Het herstel volgt de curve van `omnium/energy_recovery.gd` op de tornooiklok. Daarop tellen de wedstrijden, de echte tijd op de rollen en een programmapauze mee: 45 minuten na elk onderdeel (`EVENT_BREAK_S` in `sprint_omnium_manager.gd`). Korter maakt de AI vermoeider, langer frisser. Met deze waarden start de AI de onderdelen 2 tot 5 met ongeveer 70 tot 85% reserve.

## Uitzending en opnames

- **Hybride**: de laatste vier starters van een tijdrit, de reeksen van de keirin, en de duels om plaats 1 en 3 komen vanzelf op tv. **Realistisch** toont alles, **Snel** niets. Elke uitzending is over te slaan en elke overgeslagen AI-wedstrijd is met *Kijk live* toch te volgen.
- Wie in de afvalling uitgeschakeld is of in de keirin al binnen is, gaat naar de rollen en volgt de rest live.
- Elke eigen wedstrijd en elke afvalling, keirin en sprint wordt opgenomen (`user://sprint_omnium/replays`). Eigen herhalingen volgen vanzelf na het onderdeel; de andere staan met een mini-tv in het tornooioverzicht. Bij het afsluiten blijven enkel de winnende keirinreeks en de sprintfinale bewaard. Die zijn te bekijken vanuit de uitslag.
- De zinnen van de presentator staan als `SPRINT_OMNIUM_TV_*` in `translations.csv`, de keuze ervan in `sprint_omnium_lines.gd`. Ze bevatten bewust geen rennersnamen, tijden, plaatsen of reeksnummers, zodat elke zin één keer ingesproken kan worden. `test_sprint_omnium_rules.gd` controleert dat. Namen en cijfers staan in de grafische laag en de nieuwsbalk.

De Strava-activiteit loopt per sessie, zoals in het sprinttornooi. Het tornooi zelf wordt lokaal bewaard en nog niet gesynchroniseerd tussen toestellen; het zit wel in de lokale profielback-up.

## Controle

```sh
godot --headless --path game --script res://tests/test_sprint_omnium_rules.gd
SPRINT_OMNIUM_VENUE=gent SPRINT_OMNIUM_COUNT=18 godot --headless --path game --script res://tests/test_sprint_omnium_flow.gd
```

De flowtest rijdt een volledig sprint-omnium in het echte spel, met verlaten en hervatten, opnames, herhalingen en archief.
