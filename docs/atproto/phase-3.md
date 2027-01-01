# Fase 3 · ATProto-synchronisatie

## Automatische synchronisatie voor spelers

Aanmelden met een atproto-account schakelt synchronisatie van de renner, uitrusting, vermogensrecords, segmenttijden, spelinstellingen, rennercatalogus, eigen ritten en omniumvoortgang automatisch in. Er zijn geen aparte inschakelknoppen of keuzes voor automatische ritten meer. Bestaande installaties nemen deze instelling bij de eerste start van de bijgewerkte synchronisatieservice over. Lokale spelers blijven lokaal; lokale ritten overzetten naar een online speler blijft een expliciete actie.

Op een nieuwe laptop wordt eerst de private Space opgehaald. Bestaande cloudinstellingen krijgen bij de eerste configuratiesynchronisatie voorrang op lokale standaardwaarden. Als er nog geen cloudinstellingen zijn, worden de lokale waarden opgeslagen. Een mislukte eerste pull mag geen lokale standaardwaarden publiceren. Bij latere wijzigingen wint de laatst opgeslagen versie, zonder vraag aan de speler.

Synchronisatie start zodra de atproto-speler geopend is en blijft op de achtergrond actief tijdens wedstrijden en trainingen. Er zijn geen handmatige synchronisatieknoppen meer. Het toepassen van gedownloade spelinstellingen en het importeren van grote ritbestanden wacht tot de speler weer in het menu is. Een omnium bewaart en verstuurt zijn laatst opgeslagen stand, ook wanneer het volgende onderdeel nog bezig is; het onvoltooide onderdeel zelf wordt niet naar een andere laptop verplaatst.

De wachtrij en de omniumopslag blijven op schijf bewaard. Na netwerkverlies of een herstart wordt de wachtrij automatisch hervat. Ook een omnium dat nog nooit in de wachtrij belandde, wordt bij de volgende sessie uit de eigen spelersopslag teruggevonden. De service probeert iedere vijf seconden opnieuw en haalt daarbij ook wijzigingen van andere laptops op. Een lokale speler wordt nooit automatisch geïmporteerd in een atproto-account.

Het inlogscherm vraagt de service via `/authorization` of de bewaarde machtiging nog geldig is. De synchronisatie blijft daar gepauzeerd en er gaan geen spelersgegevens over de lijn; alleen het token kan vernieuwd worden. Is een nieuwe toestemming nodig, dan staat er een melding boven **Authenticeer opnieuw**. Spelen blijft mogelijk. Wie inlogt voor het antwoord er is, krijgt de melding één keer alsnog. Zonder verbinding of met een oudere service blijft de melding weg. Test: `game/tests/test_login_permission.gd`.

De website vraagt bij het aanmelden meteen leestoegang tot de eigen privéruimte en toont op de profielpagina ook omniumstatus, afgeronde onderdelen, plaats en punten. Deze gegevens worden automatisch vernieuwd zolang de profielpagina zichtbaar is en opnieuw opgehaald bij terugkerende verbinding of focus. De website publiceert daarmee geen privégegevens op de openbare tijdlijn.

De onderstaande fase-3-beschrijving documenteert de oorspronkelijke proefversie.

Open **Instellingen → Account & synchronisatie** of gebruik het cloudicoon in het hoofdmenu. De proof of concept synchroniseert de taal en één synthetische proefrit met de originele FIT- en samples-bestanden uit fase 2. Kies bij een nieuw account **Huidige taal synchroniseren** om de eerste taalversie te schrijven. Verdere taalwijzigingen bij een gekoppeld account komen in de outbox zodra je de instellingen opslaat. Bij een gedetecteerd conflict toont de popup de taal op dit apparaat en de taal in de Space. Je kiest welke versie je gebruikt en of je jouw wijziging wilt delen. De proefrit kan zelfstandig blijven synchroniseren terwijl de taalwijziging wacht. [Keuzes bij een synchronisatieconflict](migration.md#keuze-bij-een-synchronisatieconflict)

De Python-hardwarebridge heeft geen afhankelijkheid van de Node-service. Godot start de sidecar wanneer je de accountpagina opent of wanneer een gekoppeld account bij opstarten hersteld moet worden. Het spel blijft beschikbaar als de sidecar of provider ontbreekt. De synthetische proefrit wordt via de technische test gebruikt. Een eerder geïmporteerde proefrit verschijnt bij de baantrainingen voor de gekoppelde DID en is uitgesloten van de Strava-wachtrij en van prestatierecords.

## Protocol en grenzen

- De sidecar bindt een dynamische poort op `127.0.0.1`. Godot geeft een willekeurig token van 256 bits door via stdin. Het opstartbestand bevat alleen de poort. Normale routes eisen het token. De native callback gebruikt een aparte route, een kortlevend OAuth-statebestand en de state- en issuercontrole van het officiële SDK. Het browservenster ontvangt geen game-IPC-token.
- De officiële OAuth-client verzorgt PKCE S256, PAR, DPoP en tokenvernieuwing. Windows registreert het schema voor de huidige gebruiker en versleutelt het sessieobject en de DPoP-sleutel met DPAPI CurrentUser. macOS registreert dezelfde URI via de meegeleverde kleine applicatie en bewaart de sessie in Keychain. Sign-out wist lokale referenties en probeert serverrevocatie. De PDS kan een eerder uitgegeven token nog accepteren als revocatie tijdens een netwerkstoring niet aankomt.
- De service verifieert vóór iedere synchronisatieronde de authority, het Space-type, `skey=self` en `com.atproto.personalspace.policy`. De OAuth-grant beperkt writes tot vier collecties in die Space. Upload gebruikt het officiële tijdelijke blobendpoint `com.atproto.repo.uploadBlob`. Een privaat Space-record is de enige referentie die de service creëert. Download gebruikt `com.atproto.space.getBlob`; bij de synthetische fixture worden lengte, CID en originele bytes gecontroleerd. De PDS en bevoegde apps kunnen Space-data lezen. [Spaces-specificatie](https://atproto.com/specs/space) · [Spaces-protocolvoorstel](https://github.com/bluesky-social/proposals/tree/main/0016-permissioned-data)
- Elke wijziging heeft een UUID, stabiele installatie-UUID, oplopend volgnummer per DID/installatie en Lamport-klok per DID. Causale verwijzingen wijzen naar de waargenomen hoofden van dezelfde veldgroep. De service bewaart onafhankelijke groepen en alle concurrerende waarden. De taalweergave gebruikt de hoogste combinatie van Lamport-klok en operatie-ID. Een resolve-write verwijst naar alle waargenomen hoofden. Een ontbrekende ouder houdt de afhankelijke wijziging buiten de projectie tot die ouder beschikbaar is.
- Per DID bevat SQLite de wijzigingshistoriek, outbox, conflicten, repo-revisie en LtHash-status, mapping van collecties en record keys naar CIDs en gedownloade bestanden. Verwerking van een pull en het opslaan van zijn cursor delen één SQLite-transactie. De officiële SDK probeert incrementele pull en herstelt via een geverifieerde snapshot wanneer nodig. Iedere write gebruikt create-only en een stabiele sleutel. Na een onduidelijk antwoord leest de service de sleutel terug en vergelijkt de inhoud. Een onderbroken upload vóór het aanmaken van het bestandsrecord kan de bytes opnieuw verzenden. Er ontstaat één bestandsrecord per content-ID.
- Verwijdering schrijft een deterministische tombstone en een wijziging. Een opgehaalde tombstone blijft geldig na cursorverlies, snapshot of een offline create. De sidecar verwijdert de lokale downloadcache en Godot verwijdert de geïmporteerde bestanden. De onveranderlijke bronrecords en de blobs kunnen in de private Space blijven staan. Deze fase doet logische verwijdering, zonder fysieke verwijdering op de PDS of een nieuw exemplaar van dezelfde proefrit.
- Automatische sync start bij het openen van de menu's, relevante wijzigingen en iedere 60 seconden zolang menu's actief zijn. Handmatige sync blijft mogelijk bij uitgeschakelde automatische sync. Godot stuurt gameplay-overgangen via IPC. De sidecar breekt lopende uitwisseling af wanneer een training of wedstrijd begint. Een request die de PDS intussen al heeft toegepast, is via de vaste sleutel veilig te hervatten. Godot en SQLite verwerken uitsluitend lokale synthetische gegevens tijdens de regressies.

## Bouwen en testen

Gebruik Node.js 24 bij het bouwen. De distributiemap bevat Node zelf. Bouw de distributie op het doelplatform en voor de gewenste architectuur. De officiële vooraf gebouwde Node 24-binary voor macOS vereist macOS 13.5 of hoger. Voor oudere macOS-versies blijft het Godot-spel offline bruikbaar. De macOS-bundle uit deze proof of concept is lokaal ondertekend voor ontwikkeltests. Neem de helper en de Node-binary op in de ondertekening en notarisatie van een eventuele distributie. [Node 24-platformvereisten](https://github.com/nodejs/nodejs.org/blob/main/apps/site/pages/en/blog/migrations/v22-to-v24.mdx)

```sh
cd sync-service
npm ci --ignore-scripts
npm test
npm run bundle -- "/path/to/Velodrome.app/Contents/Resources/sync-service"
```

Gebruik op Windows `npm run bundle -- "C:\path\to\game-export\sync-service"`, naast de Godot-executable. Bij ontwikkeltests kun je respectievelijk `VELODROME_SYNC_ENTRY` en `VELODROME_SYNC_NODE` naar `dist/server.js` en de Node-executable laten wijzen. Voor macOS OAuth met Keychain start je vanuit de gebundelde sidecar zodat de helper op het juiste pad staat.

Bij testen vanuit de broncode: sluit Godot volledig en start opnieuw met `sh start-atproto.sh "/pad/naar/Godot.exe"` (of `sh start-atproto.sh` als Godot beschikbaar is op je PATH). Dit script bouwt de Node-sidecar opnieuw en stelt beide omgevingsvariabelen in. Alleen de GDScript-bestanden vernieuwen werkt niet bij wijzigingen aan de IPC/OAuth-service. De knop **ATProto opnieuw machtigen** toont een blijvende diagnose als het browserverzoek mislukt; deel in een bugrapport uitsluitend de getoonde fase en foutcode, nooit tokens of de OAuth-aanmeldlink.

```sh
cd tests/atproto
npm ci --ignore-scripts
npm test
```

`game/tests/test_account_sync.gd` controleert de menu-ingang, ritimport, accountisolatie en Strava-uitsluiting. Voer de Godot-test uit met een lege gebruikersdatamap. Met beide omgevingsvariabelen hierboven test hij ook het opstarten van de echte sidecar en het gameplay-pauzesignaal. Gebruik voor een schone headless import dezelfde Blender-isolatie en textuurcacheprocedure als `windows-demo.yml`.

Op Windows met Godot 4.7.2 slaagde de oorspronkelijke accounttest inclusief IPC. Negen van de elf bestaande uitgevoerde regressies slaagden, waaronder lokalisatie, grafische instellingen, controllerinstellingen, ritopslag, ritanalyse, Strava en headless gameplay. De twee overige fouten reproduceren op de fase‑2-basisbranch `db911c2`. `test_menu_navigation` focust bij naar beneden navigeren op `Venue_gent` en `test_v02_menu` faalt op de verwachting over de race-ID’s en keirin. Na toevoeging van de popup slaagden op Linux de bijgewerkte Godot-accounttest, alle 83 Lexicon-checks en 10 sidecar-tests. De sidecar-test voor DPAPI wordt alleen op Windows uitgevoerd.

De Windows-bundel is lokaal gestart met de ingesloten Node 24.23.0. Een meting zonder PDS-sessie over zes seconden per toestand registreerde 16 ms CPU-tijd in een idle menu met drie statuspolls en 16 ms in gepauzeerde toestand. Het werkgeheugen bedroeg respectievelijk 101 en 78 MiB met een piek van 104 MiB. Dit zijn afzonderlijke procesmetingen. Doorvoersnelheid met een echte provider en frametijden op twee computers horen bij de live test hieronder.

## Proef tegen de referentie-PDS

Voer vanuit `sync-service` onder Linux uit. De officiële ontwikkel-PDS en PLC-dienst draaien lokaal en maken tijdelijke accounts met synthetische data aan. De proef gebruikt testsessies van de PDS. De browseraanmelding, native callback en OS-kluis worden afzonderlijk getest.

```sh
npm ci --ignore-scripts
npm run build
pds_test_dir=$(mktemp -d)
npm install --prefix "$pds_test_dir" @atproto/dev-env@0.9.1
node test/live-pds.mjs "$pds_test_dir"
```

Op de referentie-PDS 0.7.1 kon een tweede installatie met hetzelfde account de opgeslagen rit en beide oorspronkelijke bestanden ophalen. De bytes kwamen exact overeen. Anonieme reads kregen HTTP 401 `AuthMissing`. De tweede DID kreeg HTTP 400 `RepoNotFound` voor de Space-reads. De publieke reporoute gaf `RecordNotFound` en de publieke blobroute gaf `BlobNotFound` voor beide CIDs. Een expliciete taalkeuze werd op beide installaties toegepast. De verwijdermarkering liet de tweede installatie haar beide lokale downloads verwijderen.

## Voorbereiding voor live tests

1. De gehoste OAuth-metadata is via HTTPS gecontroleerd en komt overeen met `sync-service/oauth-client-metadata.json`, inclusief de native redirect `be.wielerpraat.velodrome:/callback`. Controleer vóór de live aanmeldproef opnieuw status 200 en de inhoud. Dit is gescheiden van Lexicon-resolutie. [OAuth-metadata](https://velodrome.wielerpraat.be/oauth-client-metadata.json) · [ATProto OAuth-specificatie](https://atproto.com/specs/oauth)
2. Controleer met de te testen PDS of de expliciete scopes en Space-creatie werken met lokale, ongepubliceerde schema's. De codegenerator schrijft de 18 tijdelijke Lexicons onder `sync-service/build/lexicons`. Als de host voor Space-creatie of consent netwerkresolutie vereist, publiceer na toestemming de benodigde tijdelijke schema's als `com.atproto.lexicon.schema` bij de DID achter `@velodrome.wielerpraat.be`. De record keys zijn de tijdelijke NSIDs. Begin met het Space-type, `sync.operation`, `sync.tombstone`, `activity.ride` en `activity.file`. Publiceer aanvullende tijdelijke definities als de provider hun referenties valideert.
3. Voeg uitsluitend na aparte toestemming eventuele DNS TXT-records met `did=<project-DID>` toe. Lexicon-resolutie vraagt het exacte omgekeerde NSID-authority-domein op. Voor de eerste schema's zijn dat `_lexicon.space.temp.velodrome.wielerpraat.be`, `_lexicon.sync.temp.velodrome.wielerpraat.be` en `_lexicon.activity.temp.velodrome.wielerpraat.be`. Gebruik de project-DID voor de schema's en twee speciale testaccounts voor gebruikersdata. [Lexicon-publicatie en DNS](https://atproto.com/specs/lexicon#lexicon-publication-and-resolution)

## Live test met twee computers

Voer deze stappen uitsluitend na toestemming uit. Gebruik twee schone Velodrome-installaties, bij voorkeur Windows en macOS, en twee speciale test-DIDs. Gebruik dezelfde eerste DID op beide computers. Gebruik de tweede DID alleen voor de toegangs- en accountscheidingstests.

1. Meld aan op A via de standaardbrowser. Controleer de beperkte OAuth-rechten, de native terugkeer, `skey=self` en het persoonlijke beleid. Herstart A en voer een sync uit. Meld dan op B aan en controleer dat beide dezelfde Space gebruiken. Herhaal op minstens één andere PDS-provider en registreer versie en foutcode bij incompatibiliteit.
2. Bereid op twee offline installaties met dezelfde uitgangsversie verschillende taalwaarden voor. Controleer dat de popup na hereniging beide waarden toont. Test de drie keuzes, inclusief het blijvende lokale gedrag na herstart en een gewijzigde Space-versie vóór wegschrijven. Sla een trainerrit op A op. Controleer de onafhankelijke voortgang van taal en rit en behoud van de outbox tijdens een netwerkfout en herstart.
3. Haal de trainerrit op B op. Vergelijk SHA-256 en bytegrootte van de FIT en oorspronkelijke samples met de bestanden op A. Controleer de activiteitspagina en Strava-wachtrij. Simuleer verlies van een response na een write met een testproxy of een gecontroleerde PDS. Controleer dat de volgende ronde één record per sleutel oplevert.
4. Test weigering van ongeauthenticeerde requests en requests van de tweede DID voor `space.getRecord`, `space.getBlob` en het aanvragen van een read-credential. Directe toegang op het publieke blobendpoint moet ook worden geweigerd voor een CID dat uitsluitend in de test-Space is gebruikt. Test met een beheerste PDS die de synthetische fixture weigert door een lage opslaglimiet. Leg HTTP- en XRPC-foutcodes vast en controleer dat de outbox behouden blijft.
5. Gebruik de proef tegen de referentie-PDS om te controleren dat een verwijderde synthetische proefrit wegblijft wanneer een offline installatie terugkeert. Meld op B af en aan met de tweede DID. Controleer dat bestanden, conflicten en wachtrij van de eerste DID afwezig zijn.
6. Neem per platform drie metingen van 60 seconden voor een menu zonder sidecar, een idle menu met sidecar, een synchronisatieronde en een training of wedstrijd. Vergelijk CPU-tijd, piek-RSS en frametijden met dezelfde scène en grafische instellingen. Verifieer in de PDS-logs dat na de pauze geen nieuwe sync-requests worden verstuurd. Dit onderscheidt de proceskosten van echte gameplay-impact.

## Trainerritten, configuratie en omnium

### Spelersprofiel kiezen

Kies bij het opstarten **Lokaal account** of **ATProto-account**. **Lokaal of ATProto: wat past bij jou?** legt daar het verschil uit (`game/account_help.gd`); pas die tekst (`PLAYER_HELP_*`) mee aan als de synchronisatie verandert. Je bestaande lokale saves blijven beschikbaar onder **Bestaande lokale speler**. Nieuwe lokale profielen beginnen blanco. Bij **ATProto-account** kun je doorgaan met de huidige account of via de browser van account wisselen. Het keuzescherm toont naam en avatar uit het openbare Bluesky-profiel als die beschikbaar zijn. De game bewaart de naam, handle en een verkleinde avatar lokaal per DID. Bij een trage verbinding of offline gebruikt het keuzescherm de laatst bekende gegevens. Ontbreekt een weergavenaam, dan verschijnt de handle of de eerder ingestelde rennernaam van dat account. De profielweergave gebruikt geen aanmeldtokens. Tijdens het keuzescherm blijft de uitwisseling met de privéruimte gepauzeerd. Kies rechtsboven **Speler uitloggen** om naar het keuzescherm terug te gaan. Vélodrome sluit de actieve spelsessie af en onthoudt de ATProto-koppeling voor de volgende profielkeuze. Via **Aanmelden als andere gebruiker** meld je ook de bestaande ATProto-sessie af.

Lokale profielen en ATProto-DIDs krijgen elk hun eigen opslag. Eerdere lokale ritten met een vastgelegde ATProto-eigenaar worden bij gebruik van die account gekopieerd met hun originele ID's en bestanden. Ritten zonder bekende eigenaar blijven bij de bestaande lokale speler totdat je ze expliciet overneemt. Opgeslagen vermogensrecords en hun resets gaan mee naar het eigen ATProto-profiel, ook wanneer de bijbehorende ritbestanden ontbreken. De huidige grafische instellingen en invoermapping zijn apparaatgebonden.

Via het keuzescherm maak je een reservekopie van een lokaal profiel en herstel je die als een nieuw lokaal profiel. Het reservebestand bevat de aanwezige spelersbestanden uit de opgenomen mappen, tot 100 MiB aan brondata. Tokens, ATProto-wachtrijen, externe afbeeldingen, video en exports maken geen deel uit van de reservekopie. Persoonlijke reservekopieën bevatten de opgeslagen ritbestanden en vragen een veilige lokale bewaarplaats.

Deze uitbreiding gebruikt dezelfde OAuth-rechten en dezelfde persoonlijke Space als de proefrit. De app genereert de tijdelijke schema's lokaal en er is geen DNS-aanpassing nodig op een PDS die de huidige Space ondersteunt. Gebruik dezelfde bijgewerkte versie van game en sidecar op beide toestellen. De eerdere proefversie kent de nieuwe types in `sync.operation.change` niet.

Op de integratiebranch voor `v0.5` komt de rennernaam uit het avatarprofiel dat de game werkelijk gebruikt. De profielsync gebruikt de ingebouwde outfit-, helm- en viziercodes uit dat profiel. Eigen afbeeldingen en lichaamsvormen van de spelersavatar vragen een afzonderlijke uitbreiding. De AI-catalogus heeft een eigen synchronisatiekeuze voor alleen afwijkingen. Het beste 1 s-vermogen staat onder **Instellingen → Algemeen**, naast de taalkeuze. **Account & sync** blijft bereikbaar via het cloudicoon.

### Ritten

Vélodrome heeft twee besturingsmodi, **Trainer** en **Toetsenbord**. Tijdens de bèta valt de virtuele trainer onder **Trainer**. Beide trainers tellen mee voor dezelfde vermogensrecords en kunnen naar Strava. De aparte Strava-instelling bepaalt of die upload automatisch gebeurt.

Na koppeling van ATProto vraagt de game welke instelling je voor de getoonde account wilt gebruiken. Je kiest alleen nieuwe ritten, ook bestaande ritten, of alleen handmatig synchroniseren. Sluiten of later beslissen laat automatische rittensync uit. Onder **Account & sync → Privésync van ritten** kun je de keuze wijzigen. De eerdere standaardinstelling geldt niet als toestemming.

Bij **Alleen nieuwe ritten** markeert de game een opname bij het afronden onder die keuze. Die markering blijft na herstart beschikbaar. Eerder opgenomen ritten en automatische opdrachten zonder de juiste markering blijven geblokkeerd. Na invoering van spelersprofielen werkt **Ook bestaande ritten** binnen het gekozen ATProto-profiel. Oude ritten zonder eigenaar kun je expliciet overnemen zoals hieronder beschreven. Traineropnames synchroniseren vanuit de menu's, bij wedstrijden zodra de uitslag vastligt. Het originele `.samples`-bestand is vereist en kan een ontbrekend FIT-bestand opnieuw opbouwen. Bij offline gebruik blijft de opdracht lokaal in de wachtrij. Toetsenbordritten, demo's en ritten die tussen toetsenbord en trainer wisselen worden buiten de automatische privésync gehouden.

Met **Lokale ritten overnemen** onder de ATProto-account op het startscherm, of onder **Instellingen → Account & sync**, kies je een lokaal spelersprofiel. Het venster toont het aantal afgeronde trainerritten en de handle plus DID van de bestemming. **Kopiëren en privé synchroniseren** geeft eenmalig toestemming voor de bestaande ritten van dat profiel. De automatische keuze voor toekomstige ritten verandert niet. Toetsenbordritten, onafgeronde opnames, ritten van een andere DID en ritten zonder originele samples worden uitgesloten. De bron blijft volledig behouden. FIT en samples worden ongewijzigd gekopieerd; ontbreekt FIT, dan bouwt de bestaande rittenwachtrij het opnieuw op uit de samples. Gelijke rit-ID’s en eerdere downloads worden niet gedupliceerd; botsingen of schrijffouten worden geteld en kunnen opnieuw geprobeerd worden. Er wordt niets openbaar gemaakt of opnieuw naar Strava gestuurd. De overdracht omvat ritten, geen volledige profielinstellingen of actieve omniumvoortgang.

De overdracht werkt ook voor een eerder gebruikte ATProto-account zonder internet of werkende sidecar. De lokaal onthouden DID blijft beschikbaar als de service tijdelijk geen sessie teruggeeft. Je kunt met dat profiel doorgaan, lokale gegevens bekijken en nieuwe ritten opslaan. Bronbestanden, eigenaar en toestemming voor nieuwe ritten blijven bewaard. Een expliciete overdrachtsopdracht staat duurzaam bij de kopie totdat de gewone menu-uitwisseling haar in de outbox zet. Na herstart en terugkeer van de verbinding gebruikt een herhaalde opdracht dezelfde operatie-ID. Tijdens gameplay blijft de uitwisseling gepauzeerd. Een werkelijk verlopen of ontbrekende sessie kan nog **Toegang vernieuwen** vereisen; de spelergegevens en wachtrijen blijven daarbij behouden. Eerste aanmelding bij een nog onbekende account vereist internet.

In **Mijn activiteiten** betekent blauw dat de rit wacht of synchroniseert, groen dat ze in de privéruimte staat en rood dat de sync is mislukt. Via **Details** kun je opnieuw proberen of een rit alsnog handmatig opslaan wanneer automatische rittensync uitstaat. De algemene instelling **Automatische sync** bepaalt of de sidecar zelfstandig synchroniseert. De openbare webexport blijft beperkt tot ritten met gemeten vermogen.

Een vroegtijdig gestopte workout telt mee als traineropname zodra ze definitief is opgeslagen. De rit behoudt haar markering als gedeeltelijke workout.

De desktop verstuurt het vaste rit-ID, metadata en beide bronbestanden. Automatische rittensync bewaart de eventuele omniumstand bij de rit. Voor het volledige hervatbare omnium gebruik je de afzonderlijke synchronisatiekeuze bij dat omnium. De sidecar controleert de stagingmap per account, verwerkt de opdracht duurzaam in SQLite en bewaart eerst de twee private blobverwijzingen. Pas daarna wordt de rit zichtbaar in `activity.ride` en op de ingelogde webtijdlijn. Een hervatting gebruikt dezelfde ritsleutel en bestands-ID's. Die laatste volgen de migratieregel met de raw CIDv1 van de originele bytes. De download controleert bestandsgrootte, CID en inhoudsleutel. De andere desktop gebruikt zijn bestaande activiteitengeschiedenis voor de import en berekent afgeleide analyses uit de samples. Dezelfde opname verschijnt eenmaal als het origineel al lokaal aanwezig is. Geïmporteerde ritten gaan nooit vanzelf naar Strava. Sinds v0.7 kan de speler er wel zelf om vragen in **Mijn activiteiten**, voor als Strava op de andere computer niet gekoppeld was. Strava herkent hetzelfde FIT-bestand als de rit er toch al stond.

| Godot | ATProto |
| --- | --- |
| `venue_id`, `geometry_version`, `lap_length_m` | `activity.ride.venue`, lengte in mm |
| `race_mode`, `participants`, `event_distance_m`, `difficulty`, format, teamgrootte en startwijze | `activity.ride.race.category` met dezelfde types als `race.result#category` |
| `result`, tussentijden, sprints en rondegebeurtenissen | `activity.ride.race.performance` met dezelfde types als `race.result#performance` |
| `omnium_id`, `attempt_id` | `activity.ride.omniumId`, `activity.ride.race.attemptId` en eventuele teruglink in de etappe |
| `weight_kg`, `ftp_w`, `hr_max_bpm` bij opname | optionele analyse-referenties bij de rit |
| Tijd, afstand en gemeten trainingsstatistieken | geschaalde gehele waarden in de bestaande velden, plus bekende trainingsparameters |

Het zelfstandige `race.result`-schema blijft beschikbaar voor toekomstig gebruik. De desktop legt het resultaat nu naast de ritmetadata vast binnen de bestaande verzameling.

### Configuratie

Kies op elk toestel onder **Account & sync** voor **Synchroniseer mijn renner en spelinstellingen**. Als automatische sync is uitgeschakeld, gebruik **Nu synchroniseren** zodra de lokale opdrachten in de sidecar staan.

| Instellingenbestand | Overdraagbare voorkeuren |
| --- | --- |
| `display_settings.cfg` | Taal en wedstrijdintro |
| `rider_profile.cfg` | Naam, gewicht, FTP, bron en tijdstip van de FTP-waarde, maximale hartslag en de vermogensrecords van de actieve renner |
| `player_appearance.cfg` | Ingebouwde outfit, helm en vizier via codes |
| `race_difficulty.cfg` | Baan, AI-niveau en Dernytempo |
| `opponent_selection.cfg` | Afstand, ploeggrootte, tegenstandertype, ingebouwde AI-keuze en sterkte per achtervolgingsvariant |
| `madison_progress.cfg` | Geavanceerde modus en laatste voltooide test |
| `roubaix_tour.json` | De tien snelste trainertijden per segment en per hele rit buiten het stadion, met de tussentijden van de snelste |

Grafische, invoer-, hardware- en Strava-instellingen, tokens, lokale replays en hun paden blijven lokaal. De selectie `configured` verwijst op elk toestel naar diens eigen externe configuratie. De uitgebreidere spelersavatar, eigen afbeeldingen, workouts en andere persoonlijke records vallen buiten deze profielsynchronisatie. Afwijkingen in de AI-catalogus hebben hieronder een afzonderlijke synchronisatiekeuze.

De game bewaart de beste gemiddelde vermogens aller tijden per duur in `rider_profile.cfg`, afzonderlijk voor elke gekoppelde account. **Instellingen → Speler** toont het beste 1 s-vermogen. Profielsync verzendt de records in milliwatt, de datum en het stabiele rit-ID, samen met het tijdstip van de laatste vermogensreset. Bij parallelle wijzigingen geldt eerst de recentste reset en daarna het hoogste bewaarde vermogen per duur. Een ontvangen record kan worden getoond voordat de originele rit op dit toestel beschikbaar is. De website leest de opgeslagen records uit deze configuratie en haalt daarvoor geen ritbestanden op. Werk beide game-installaties bij voordat je de uitgebreide profielsync gebruikt.

Segmenttijden (sinds v0.7) worden samengevoegd, zoals de vermogensrecords: elke computer voegt zijn eigen ritten toe en krijgt die van de andere, zodat geen enkele synchronisatie een tijd wist. Elk segment is een eigen groep (`settings:riderSegmentTimes:<segment>`), want één IPC-bericht is hoogstens 8 KiB. Een rit wordt herkend aan zijn moment en zijn tijd in milliseconden. Bovenaan staan de tussentijden van de snelste rit, zodat het live verschil en de schim op elke computer dezelfde rit volgen. Tijden met het toetsenbord, overwinningen en de teller van het aantal ritten blijven lokaal. Het Lexicon kent er een type bij in `sync.operation#configuration`; een synchronisatieservice van v0.6 weigert dat type en stopt dan met ophalen, dus werk alle computers van een speler bij. Tests: `game/tests/test_segment_sync.gd` en `sync-service/test/sync.test.mjs`.

De sidecar bewaart overdraagbare groepen als getypeerde, onveranderlijke `sync.operation#configuration`-records. Dat houdt het bestaande OAuth-bereik bruikbaar. De desktop past de waarden toe in de bestaande ConfigFiles, met behoud van overige sleutels. De laatst geobserveerde groepsversies bepalen of twee wijzigingen gelijktijdig zijn. Bij gelijktijdige wijzigingen wint de laatst opgeslagen versie, zoals hieronder beschreven. Verschillende groepen kunnen ondertussen verder synchroniseren. Spaces biedt in de gebruikte versie geen bruikbare voorwaardelijke update voor deze stroom. De writes zijn daarom append-only met onveranderlijke record-ID's en terugleescontrole na een onduidelijk schrijfresultaat.

De taal en alle instellingengroepen gebruiken automatische overschrijving zonder conflictvenster. Eerst gold dat alleen voor `racePreferences`, sinds 29 december 2026 voor alles. Vermogensrecords worden samengevoegd en een vrijgespeelde Madison-oefening blijft vrijgespeeld. Een nieuwe lokale keuze vervangt alle reeds ontvangen versies, ook wanneer de desktop nog een oudere basis meestuurt. Bij gelijktijdige offline wijzigingen wint de laatst opgeslagen versie volgens `createdAt`; bij gelijke tijdstippen beslissen de Lamport-klok en daarna het record-ID. Hiervoor moeten de toestelklokken voldoende gelijklopen. Bestaande conflicten worden met dezelfde regel automatisch afgehandeld en blokkeren de upload niet meer. Eerdere keuzes om deze voorkeuren alleen lokaal te bewaren blokkeren verdere synchronisatie evenmin. De eerste synchronisatie op een nieuwe laptop blijft bestaande cloudvoorkeuren downloaden voordat lokale standaardwaarden worden gepubliceerd. Deze afhandeling vereist een bijgewerkte synchronisatieservice; er wijzigt niets aan het Lexicon of de OAuth-rechten.

### Alleen afwijkingen in de rennerscatalogus

Onder **Account & synchronisatie → Afwijkingen in mijn rennerscatalogus synchroniseren** geef je afzonderlijk toestemming per ATProto-account en toestel. De bestaande keuze voor je eigen renner en spelinstellingen schakelt deze catalogussync niet automatisch in. De catalogus van een ATProto-profiel staat in de eigen spelersmap; de configuratie naast het spel wordt daarvoor niet als gedeelde accountopslag gebruikt. Een lokale catalogusoverdracht naar een ander profiel is een aparte handeling en maakt geen deel uit van de knop voor ritoverdracht.

De standaardcatalogus wordt uit de met het spel meegeleverde `config/riders_config.example.cfg` gelezen. Een onaangepaste catalogus levert nul sync-opdrachten op. Voor een standaardrenner gaan alleen gewijzigde velden en expliciet verwijderde velden mee. Een eigen renner heeft geen standaardrij en verstuurt zijn overdraagbare waarden. Een verwijdering reist als een kleine verwijdermarkering mee; de ID blijft gereserveerd. Terugzetten naar de standaardwaarden schrijft een lege override voor die renner, zodat dit ook op andere toestellen wordt toegepast zonder standaardwaarden te kopiëren.

De catalogusnummers 1–200 zijn gereserveerd voor standaardrenners. Nieuwe en geïmporteerde eigen renners krijgen een vrije sectie vanaf `rider_201`. Bestaande customsecties onder 201 verhuizen met behoud van hun permanente ID. De standaardrensters uit de vroegere secties 200–223 staan voortaan in 130–153, met dezelfde permanente IDs, namen en eigenschappen. Het catalogusnummer is een lokale plaats; de vaste ID blijft de sleutel voor synchronisatie, records en historische wedstrijdsnapshots. Twee toestellen mogen daardoor dezelfde eigen renner op een andere vrije plaats boven 200 zetten zonder duplicatie.

Een lokale basisweergave en overrides laten latere standaardupdates doorwerken in alle niet-aangepaste velden. Nieuwe standaardrenners verschijnen vanzelf. Een override van een nog onbekende of verwijderde standaard-ID blijft bewaard totdat die ID beschikbaar is. De eigen overrides worden niet vervangen door verouderde volledige cataloguskopieën. Lokale schrijfacties gebruiken een herstelbaar journaal voor de combinatie van catalogus en overridestatus.

De privésync gebruikt per renner een `sync.operation#configuration` met een `catalogRiderDelta`. Verschillende renners hebben afzonderlijke causale groepen; bij gelijktijdige wijzigingen aan dezelfde renner wint de laatst opgeslagen versie. De normale duurzame outbox, accountisolatie en gameplay-pauze blijven gelden. Beide desktopinstallaties en de synchronisatieservice moeten bijgewerkt zijn vanwege de nieuwe variant in het gesloten Lexicon-type. Dit gebruikt dezelfde privécollectie en geeft geen publieke publicatie.

Ondersteund zijn naam, categorie, nationaliteit, specialiteit en vermogensfactoren, lichaamsschuiven, kleuren, ondersteunde outfitkeuzes en de expliciete recordwaarden in de catalogus. Ingebouwde landenkits reizen als codes. Eigen PNG-bestanden, portretten, externe afbeeldings-URLs en lokale paden worden uitgesloten en blijven lokaal behouden. De afzonderlijke gemeten AI-resultatenopslag en de eigen spelersavatar vallen buiten deze catalogusoverride.

Validatie: `game/tests/test_catalog_delta.gd` controleert twee lokale installaties, nuloverdracht voor defaults, veldafwijkingen, toevoeging, verwijdering, reset, standaardupdates, de grens 201, herstart/herstel en accountisolatie. De synchronisatieservice test offline herhaling, onzekere writes, conflicten per renner en afwijzing van niet-overdraagbare velden. De bestaande editor-, CFG-import-, omnium- en accounttests blijven van toepassing. Live PDS- en Windows/macOS-praktijkvalidatie blijven nodig.

### Omnium voortzetten

Kies op A in het omnium **Synchroniseer dit omnium privé**. Daarna reist de laatst opgeslagen voortgang mee tussen onderdelen. Meld B aan met hetzelfde account, laat de sync voltooien en kies in de omniumweergave **Omnium voortzetten op dit toestel** bij de gewenste stand. B kan ook het eindklassement van een voltooid omnium bekijken. Rond het huidige onderdeel af en synchroniseer vóór je naar het andere toestel gaat. Een race in uitvoering kan alleen op het toestel worden afgemaakt waarop die gestart werd.

De voortgang gebruikt een afzonderlijke getypeerde `sync.operation#omniumProgress` per omniumversie. Ze bevat de baan, format, sterkte, oorspronkelijke deelnemersgegevens, groepsuitslagen, totaalklassement, energiereserves en tijden voor herstel en deadlines. Deelnemersnamen, nationaliteit, kleurkeuzes en AI-prestatieparameters komen uit de wedstrijdsnapshot. Bestandsverwijzingen zijn beperkt tot bekende ingebouwde landenkits. Eerdere etappes zonder gedeelde opname blijven beschikbaar als sportuitslag, zonder FIT of samples. Bij verschillende vervolgetappes blijven beide standen beschikbaar om uit te kiezen. Een ander lokaal actief omnium blijft beschermd. De reservekopie van de native omniumopslag bevat de vorige lokale toestand na een bevestigde vervanging.

### Tests voor deze uitbreiding

```sh
# Uit de repository. Gebruik voor Godot een lege gebruikersdatamap.
cd sync-service
npm test
cd ..
VELODROME_TEST_PORTABLE_MANIFEST=/tmp/velodrome-portable.json   godot --headless --path game --script res://tests/test_atproto_portable.gd
cd sync-service
node test/live-pds.mjs "$pds_test_dir" /tmp/velodrome-portable.json
```

De uitgebreide lokale PDS-proef gebruikt een door Godot opgebouwde rit- en omniumsnapshot. Ze test twee afzonderlijke installaties, baan, klassering, deelnemersaantal, exacte bestanden, de zeven configuratiegroepen, accountisolatie, de volgende omniumetappe en een herhaalde upload. Een live reproductie met twee fysieke toestellen en een echte trainer blijft open.

### Wedstrijduitslag bij vrijwillig openbaar delen

Nieuwe privésynchronisaties van een omniumwedstrijd bewaren ook de stand van
de speler direct na dat onderdeel in `activity.ride.race.omniumStanding`.
De desktop berekent die stand uit de historische uitslagen tot en met het
onderdeel van die rit. Het veld bevat plaats, punten, deelnemersaantal en
aantal voltooide onderdelen. De website kan dit veld lezen met haar bestaande
toegang tot privéritten. Bij een eerdere upload blijft de oorspronkelijke
weergave beschikbaar met de velden die toen zijn opgeslagen.

De gebruiker kiest in de website per rit of de baangegevens, wedstrijduitslag
en beschikbare omniumstand openbaar worden. De openbare extensie bevat
de bekende baancode en de opgeslagen baanlengte in millimeters. De resultaten
bevatten de discipline, klassering, punten en aantal deelnemers als ze
beschikbaar zijn. Er gaan geen deelnemerslijsten, omnium-ID's, bestanden
of trainergegevens mee in de extensie.


### Sprinttornooi

De privéoperatie `sprintProgress` gebruikt een stabiele tornooi-ID, een versienummer en een begrensde lokale snapshot met een journal van kwalificatie en afgeronde manches. De service vervangt een voorouder wanneer de nieuwe stand op dezelfde uitslagen voortbouwt. Ze behoudt afzonderlijke causale toppen als twee toestellen verschillende manche-uitslagen vastleggen. De game laat de speler een stand kiezen en bewaart de eerdere lokale stand. Een afgeronde trainingsrit kan via `sprintTournamentId` naar hetzelfde tornooi verwijzen. Replaybestanden blijven lokaal.
