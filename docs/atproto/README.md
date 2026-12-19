# ATProto Lexicons voor Velodrome

Fase 2 definieerde zestien private recordcollecties en één persoonlijk Space-type. Fase 3 voegt een zeventiende collectie toe voor onveranderlijke synchronisatiewijzigingen. De JSON-bestanden in [lexicons/](../../lexicons/be/wielerpraat/velodrome/) volgen ATProto Lexicon v1. Het spel blijft offline werken met zijn eigen lokale opslag.

- [Dataschema’s en Godot-veldmapping](schema-mapping.md)
- [Identiteit, migratie en conflicten](migration.md)
- [Privacy, Spaces en fase 3](privacy.md)
- [Sportinteroperabiliteit en latere publicatie](interoperability.md)
- [Geldige voorbeelden](examples/valid.json), [ongeldige voorbeelden](examples/invalid.json) en [synthetische blobbytes](examples/blobs/)
- [Fase 3 bouwen en live testen op twee computers](phase-3.md)

De veldmapping volgt `v0.4` op `b513ea4650c87018828c003e92a33ecf2bf27f9d` en gebruikt de drie issue-66-branches voor de opvolgende avatar- en catalogusformaten. De Lexicons staan onder `be.wielerpraat.velodrome`. Tijdelijke implementaties kunnen dezelfde definities opbouwen onder `be.wielerpraat.velodrome.temp` in een aparte personal Space. De tests bouwen beide varianten.

## Tests uitvoeren

Gebruik Node.js 24 of hoger met de bijbehorende npm-versie. De lockfile legt de officiële codegenerator `@atproto/lex-builder` en validator `@atproto/lex` vast.

```sh
cd tests/atproto
npm ci --ignore-scripts
npm test
```

De suite genereert TypeScript-schema’s vanuit de Lexicon-documenten en valideert records, record keys, gesloten unions, refs, datumformaten, inhoudsgrenzen en MIME-types met het officiële SDK. Velodrome-controles testen onder meer ID-afleiding, omniumstanden, Strava-ontvangstbewijzen en veldselectie. De blobvoorbeelden bevatten echte bytes met controleerbare raw CIDs. De FIT-fixture komt uit `game/fit_export.gd`, op basis van de synthetische samples bij het voorbeeld en zonder GPS. Blobtests controleren metadata en bytes lokaal. Authenticatie, daadwerkelijke PDS-opslag, toegangscontrole en netwerkgedrag vereisen integratietests in fase 3.

`valid.json` bevat een `com.atproto.space.createSpace`-invoer in `space` en een lijst `{rkey, record}`-enveloppen. Stuur per write de recordwaarde mee en gebruik `record.$type` als collectie. Elke rij in `invalid.json` vermeldt welke validatielaag die rij afkeurt. Publieke repo’s en Spaces hanteren dezelfde vorm voor de recordwaarde. De Space en het endpoint bepalen de toegang. [ATProto Lexicon](https://atproto.com/specs/lexicon) · [Spaces Data](https://atproto.com/guides/spaces-data)

De lokale codegenerator gebruikt ook de standaarddefinitie `com.atproto.repo.strongRef` voor publieke ritdetails. De meegeleverde [strongRef-definitie](../../lexicons/com/atproto/repo/strongRef.json) komt uit de [officiële ATProto Lexicons](https://github.com/bluesky-social/atproto/blob/main/lexicons/com/atproto/repo/strongRef.json), zodat bouwen geen externe schemaresolutie nodig heeft.
