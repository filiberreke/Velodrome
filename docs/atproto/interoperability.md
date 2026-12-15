# Sportinteroperabiliteit en latere publicatie

## Voorkeursformaat voor vrijwillige ritexport

Gebruik `space.for-my.activity` (beta v1) als voorkeursformaat voor een toekomstige vrijwillige, openbare ritexport. Treeline en Kimbia gebruiken dit gedeelde Lexicon om dezelfde activiteit uit de PDS van de renner te lezen. Delen via Spaces staat bij het project op de roadmap. De persoonlijke Space blijft de bron voor Velodrome, inclusief omniumstanden, instellingen, originele `.samples` en vermogensherkomst. Een export zet alleen de expliciet vrijgegeven gegevens om naar het gedeelde formaat. [Publicatie van 8 december 2026](https://www.for-my.space/blog/launch) · [Lexiconreferentie](https://www.for-my.space/docs/lexicon)

| Velodrome | `space.for-my.activity` |
| --- | --- |
| Virtuele baanrit | `sport: "ride"`, `discipline: "track"`, `environment: "virtual"`. Laat `polyline` en `altitude` weg. [Sportclassificatie](https://www.for-my.space/docs/sports) |
| Start, titel en beschrijving | Zet de toegestane start om naar `startedAt` in UTC. Bij dagprecisie gebruik je de lokale kalenderdatum om 12.00 uur UTC, met `startedAtPrecision: "day"` en zonder `utcOffsetMinutes`. De aanmaakdatum van het exportrecord is `createdAt`. Neem titel en beschrijving over voor zover vrijgegeven. |
| Afstand en tijd | Zet `distanceMm` om naar een decimale tekenreeks in meters. Gebruik verstreken duur in hele seconden voor `elapsedTime` als die bekend en vrijgegeven is. Vul `movingTime` alleen met vastgestelde beweegtijd. Voor een definitieve, vrijgegeven finishtijd die de officiële wedstrijdtijd voorstelt, past `race.result.result.finishMs` direct in `officialTimeMs`. |
| Ronden en sensormetingen | Koppel bekende rondetijden in ms aan `laps[].elapsedTimeMs` en voeg `startOffsetMs` toe als het startmoment van de ronde bekend is. Neem alleen vrijgegeven metingen op. Converteer gemeten vermogen naar hele watt, hartslag naar hele bpm en cadans naar een decimale tekenreeks in omwentelingen per minuut. De waarde `virtual` beschrijft de baanomgeving. Ook in die omgeving kan het trainervermogen gemeten zijn. Laat gesimuleerd, gemengd en onbekend vermogen buiten de vermogensvelden. |

Controleer vóór een toekomstige publicatie welke gegevens een ontvanger uit de volledige payload kan afleiden. Een onbewerkt FIT-, GPX- of TCX-bestand kan exacte tijden, coördinaten en sensordata bevatten, ook als de samenvatting die afschermt. Laat `sources[].file` standaard weg. Bij afzonderlijke toestemming komt alleen een gecontroleerde, voor publicatie geschikte kopie in aanmerking. Houd Strava-ID’s, originele bestandshashes en private URI’s en blobverwijzingen lokaal of in de private Space. [Privacyconventies](https://www.for-my.space/docs/conventions)

Zoek vóór het aanmaken opnieuw naar een bestaand openbaar record voor dezelfde rit volgens de for-my.space-deduplicatieconventies. Hergebruik het bestaande record als de koppeling bevestigd is. Voor een nieuw record krijgt de export een TID op het moment van schrijven. Bewaar de koppeling tussen het private Velodrome-ID en de publieke AT-URI lokaal, zodat een herhaalde export dezelfde rit kan terugvinden. Bij een eventuele publieke uitbreiding kan een afzonderlijke collectie dezelfde TID en een sterke verwijzing naar het gedeelde record gebruiken. [Deduplicatie](https://www.for-my.space/docs/conventions) · [Uitbreidingen](https://www.for-my.space/docs/extending)

## Overige uitwisselingsformaten

| Project | Mogelijke mapping | Beperkingen |
| --- | --- | --- |
| Treeline `world.treeline.activity.record` | Treeline gebruikt deze collectie ook voor app-specifieke uitbreidingen van het gedeelde record, zoals foto’s. | Het veld `privacy` regelt zichtbaarheid in de AppView. De gegevens in een publiek reporecord en zijn blobs zijn openbaar. [Treeline Lexicon](https://pds.larakin.systems/xrpc/com.atproto.repo.getRecord?repo=did%3Aplc%3Asjejpugpajgvxweilujzjcmq&collection=com.atproto.lexicon.schema&rkey=world.treeline.activity.record) · [Uitbreidingen](https://www.for-my.space/docs/extending) |
| FitSky `app.fitsky.workout` | `type=cycling`, `title`, `startedAt`, `endedAt`, `duration` in hele seconden en `cardioDetails.distanceMeters` en hartslag waar geschikt. | `workoutPlan` modelleert momenteel oefeningen/herhalingen, zonder equivalent voor FTP-rampen en ERG-intervallen. `visibility` vervangt geen private Space. Maak een export alleen met expliciete toestemming. [workout.json](https://github.com/thats-it-dev/fitsky-app/blob/main/lexicons/app/fitsky/workout.json) · [workoutPlan.json](https://github.com/thats-it-dev/fitsky-app/blob/main/lexicons/app/fitsky/workoutPlan.json) |
| Better Than Last Time `internal.btlt.workout` en `.stream` | Ondersteunt FIT-import, bronkoppelingen en gechunkte streams in een private Space. FIT is een mogelijke uitwisselingsgrens. | De Lexicons zijn instance-local. Velodrome behoudt de oorspronkelijke `.samples` en afzonderlijke resultaatrecords. [BTLT-architectuur](https://tangled.org/mattkunze.bsky.social/btlt/blob/18042f5ab02ffd06296015c0096e2df0b2578f01/APP.md) |

De publicatie van **schema’s** draagt de vorm van data over. Een toekomstige export van **gebruikersrecords** vereist een afzonderlijk ontwerp en een expliciete gebruikersactie per rit.

## Namespace en toekomstige publicatieprocedure

De omgekeerde basisnaam voor `velodrome.wielerpraat.be` is `be.wielerpraat.velodrome`. De NSID-authority omvat alle componenten behalve de laatste. Bij `be.wielerpraat.velodrome.actor.profile` is DNS-discovery daarom `_lexicon.actor.velodrome.wielerpraat.be`. Bij `be.wielerpraat.velodrome.temp.actor.profile` is het `_lexicon.actor.temp.velodrome.wielerpraat.be`. Per gebruikt groepslabel is een eigen TXT-record nodig. Een tijdelijk schema is een coherente kopie: herschrijf in de JSON `id`, volledig gekwalificeerde `ref/refs`, waarden in `collections` en collectie-NSID’s in enums. Bij records pas je ook `$type` en `collection` aan en gebruik je het tijdelijke Space-type. Lokale fragmenten en officiële `com.atproto`-verwijzingen houden hun waarden. De tests passen deze omzetting toe zonder extra canonieke bestanden.

Wanneer formele publicatie is goedgekeurd:

1. Kies een beheerde publisher-DID met bijbehorende repo. Valideer de definitieve JSON, compatibiliteit bij schema-evolutie en alle refs lokaal. Behoud eerder gepubliceerde betekenis en verander achteraf geen veldtypes, eenheden of sleutelregels. Voeg compatibele optionele velden toe of gebruik een nieuw schema als dat niet haalbaar is.
2. Leg voor de negen groepen `actor`, `activity`, `race`, `catalog`, `asset`, `training`, `game`, `sync` en `space` de overeenkomstige authorities vast. Gebruik alleen de omgevingsauthorities die je daadwerkelijk gaat publiceren. Per authority wijst `_lexicon.<authority>` met TXT-waarde `did=<publisher-DID>` naar de schemahouder.
3. Publiceer elk goedgekeurd Lexicon als `com.atproto.lexicon.schema` in de schemahouderrepo met de volledige schema-NSID als rkey en conform de officiële wrapper. De publicatiegids gebruikt `goat lex publish`. Controleer DNS en resolutie vanaf een onafhankelijk clientproces en vergelijk het opgehaalde schema en de refs met de geteste versie.
4. Gebruik experimentele gegevens alleen in de tijdelijke Space. Bij later overzetten worden de records opnieuw gecodeerd en gevalideerd onder het nieuwe Space-type. Schakel pas over na bevestigde import met behoud van aliassen en verwijderfeiten. Toekomstige openbare ritexport volgt een aparte publicatieflow met het gedeelde Lexicon.

[NSID](https://atproto.com/specs/nsid) · [Publishing Lexicons](https://atproto.com/guides/publishing-lexicons) · [Lexicon Style Guide](https://atproto.com/guides/lexicon-style-guide)
