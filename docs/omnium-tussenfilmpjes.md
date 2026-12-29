# Tussenfilmpjes in het gewone omnium

De rechter presentator leidt elk onderdeel in vanuit de EuroMax-studio, de reporter doet de nabespreking en de rechter presentator sluit af.

- **Voor elk onderdeel:** de uitleg van het onderdeel (`DISCIPLINE_TV_*`, dezelfde opname als in de intro van een losse wedstrijd), bij de scratch na de opening en bij de puntenkoers gevolgd door een zin over het slotstuk. Daarna volgt de gewone intro, zonder het onderdeel nog eens aan te kondigen.
- **Na scratch, temporace en afvalling:** een zin over de uitslag, een zin over het klassement en dan de laatste vier beslissende momenten. Zijn er geen opnames, dan sluit hij af met een rustzin.
- **Na de puntenkoers:** eerst de beslissende momenten, daarna het slotfilmpje met de einduitslag.
- **Overslaan** kan altijd met de knop, A of B. Overslaan na een onderdeel gaat meteen naar het omnium of het archief. Alle beslissende momenten blijven te bekijken via het tv-icoon bij het onderdeel.

## Zinnen

De zinnen staan als `OMNIUM_TV_*` in `game/translations/translations.csv`, de keuze ervan in `game/omnium/omnium_lines.gd`. Ze bevatten geen rennersnamen, tijden, plaatsen of punten, zodat elke zin één keer ingesproken kan worden. Ze zeggen ook niet "straks" of "vanavond", want tussen twee onderdelen kunnen dagen zitten.

## Code

- `game/euromax/euromax_film.gd`: speelt een reeks zinnen af in de studio, bruikbaar voor elk tornooi.
- `game/omnium/omnium_studio.gd`: bepaalt wat er voor en na een onderdeel komt. `AUTOMATIC_CLIPS` is het aantal momenten dat vanzelf speelt.

## Controle

```sh
godot --headless --path game --script res://tests/test_omnium_studio.gd
```
