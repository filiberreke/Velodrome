# De weg buiten de piste van Roubaix

Verborgen in de vrije training op Roubaix: de poort aan de overkant staat open.

## Rijden
- Rijd aan de poort **hoger dan rijlijn 6**: je draait vanzelf de straat op. Lager blijf je op de piste.
- Avenue de Verdun, Rue Robert Schuman, Rue de Lannoy, Espace Charles Crupelandt (300 m kasseien),
  Avenue Roger Salengro, rechtsaf en weer de piste op. Een lus is 2,4 km.
- Aan de vork na Rue Schuman: **rechts sturen** voor L'Enfer du Nord (Carrefour de l'Arbre en
  Trouée d'Arenberg), anders volg je de lus.
- Buiten telt de hele wegbreedte. Rijlijntoetsen en stuur werken zoals op de piste.
- Drie renners, twee cameramotoren en een rode wagen rijden mee. De voertuigen draaien af voor de piste;
  met de renners sprint je nog anderhalve ronde voor de zege.
- Rijd dicht langs de man van het café voor een bidon.
- Eén rit op vier is een natte editie, nooit de allereerste.

## Kasseien op tijd
Elke strook heeft een top 10 van je eigen snelste tijden, met tussentijden, een doorzichtige renner die
je beste rit rijdt, en een lijst op de trainingspagina. Trainer en toetsenbord staan apart.
De sectortijden komen ook in de beschrijving voor Strava.
Bewaard in `user://roubaix_tour.json` (met `.bak`).

## Weerstand
Extra rolweerstand bovenop de gewone 0,004: Crupelandt 0,006, Carrefour de l'Arbre 0,012,
Arenberg 0,017. Dat gaat als een kleine extra helling naar de trainer. De kruin en de berm lopen lichter.

## Code
Alles staat in `game/venues/roubaix/tour/`; `tour_route.gd` bevat de wegen, `tour_ride.gd` het rijden.
Texturen, modellen en geluid worden gemaakt door de scripts in `game/assets/source_blender/roubaix_tour/`.
De poort is in alle speltypes 9 m breed in plaats van 6,2 m.

Omgevingsgeluid uit: `[sound] tour_ambience=false` in `user://display_settings.cfg`.
Test: `tests/test_roubaix_tour.gd`.
