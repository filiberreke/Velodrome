# Surplace en rondepresentatie — 23 december 2026

De sprinter op kop krijgt per geschikte vertragingsfase één kans van 20% om vrijwillig naar een surplace af te remmen. Een nieuwe blik achterom veroorzaakt geen nieuwe loting. Een aanval of passage beëindigt het wachten; de bestaande grens van tien seconden surplace blijft gelden.

Rondebord, schermbel en bellende commissaris gebruiken dezelfde fysieke passage en dezelfde grens van 40 meter. Het bord wisselt bij elke ronde 40 meter voor de lijn. De bel begint voor de passage naar de laatste ronde en stopt op de lijn. Tijdmeting, finish en jury blijven aan de fysieke passage gekoppeld. De schermbel is half zo groot en staat linksboven in het vrije wedstrijdbeeld; de hele zwaaibeweging blijft buiten de HUD.

| Controle | Resultaat |
| --- | ---: |
| Nieuwe surplaceproeven | 1125 controles, 0 fouten |
| Rondebord, bel, commissaris en HUD | 2006 controles, 0 fouten |
| Bestaande sprintscenario’s | 39/39 scenario’s, 722/722 varianten |
| Overige tien regressiescripts | Alle geslaagd |

De surplaceloting kiest 190 van 1000 vaste startwaarden. De tests controleren werkelijk afremmen en wachten op alle drie pistes, weigering, reageren op een aanval, de tijdslimiet en het ontbreken van ongewenste herlotingen. De presentatieproeven bestrijken alle relevante wedstrijdmodi op de drie pistes, iedere ronde inclusief de finish, vliegende aanloop, gewonnen/verloren ronden, uitgeschakelde renners en HUD-layout op drie resoluties.

De bestaande scenarioresultaten blijven gelijk aan de vorige versie: 39/39 en 722/722. De nieuwe suites leggen het toegevoegde gedrag vast. Details, bronsommen en uitslagen staan in `surplace-bell-validation.json`; historische rapporten zijn behouden.

Validatie gebeurde met Godot 4.8 stable; het doelproject gebruikt 4.7. De headless fixture vervangt ontbrekende binaire modellen, afbeeldingen en geluiden door inerte middelen. Physics, geometrie en productiecode blijven behouden. Dit bevestigt geen volledige 3D- of animatiewerking. Het bestaande menu-flow-script heeft ontbrekende model-/mondanimaties en is niet als geslaagde regressie meegeteld. Bestaande ObjectDB-opruimwaarschuwingen blijven zichtbaar.

Voor de positiepreview werd de echte HUD met de originele bel, het woordmerk en het lettertype gerenderd via Godot OpenGL op 1920 × 1080. De achtergrond is uitdrukkelijk neutraal; dit is geen volledige gameplay-opname. De bel meet 215 × 215 pixels. De preview verandert geen projectbestanden of testresultaten.

Bestemd voor branch `v0.6`.
