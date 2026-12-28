Velodrome - Windows demo

Pak de ZIP volledig uit en start Start-Velodrome.cmd.
Houd Velodrome.exe, Velodrome.pck en de overige meegeleverde bestanden samen.
De Zwift Ride bridge wordt niet meegeleverd.

Bij de eerste start worden ontbrekende configuraties aangemaakt in config/:
- riders_config.cfg: 48 vaste fictieve renners (24 mannen en 24 vrouwen).
- strava_config.cfg: lege client_id, client_secret en refresh_token.
  redirect_uri blijft http://localhost, zoals in het bestaande voorbeeld.
Je kunt deze bestanden daarna aanpassen. Behoud de rider-ID's voor records.
Strava is optioneel; zonder eigen gegevens is er geen account gekoppeld.
Je uitnodigingscode of eigen Client ID en Client Secret vul je in het spel in
bij Instellingen > Strava.
De catalogus wordt gebruikt voor losse wedstrijden en omnium. De gekozen
discipline bepaalt het aantal deelnemers in een wedstrijd.

Bestaande configuraties worden nooit overschreven door het startbestand.
Ook een bestand op de oude locatie naast de exe of in de Godot-gebruikersmap
wordt behouden en krijgt voorrang op het aanmaken van een nieuw voorbeeld.
Voor het rennersbestand zoekt het spel eerst in config/ naast de exe, dan
in de Godot-gebruikersmap onder config/, en ten slotte naast de exe.
Een oudere persoonlijke catalogus blijft actief. Volg de procedure in
CONFIGURATION.txt om die met je bestaande omniumroosters samen te voegen
en bewaar een reservekopie. Opgeslagen toernooien behouden hun deelnemers.

Updates: pak de nieuwe demo uit in je bestaande map. De ZIP bevat alleen
sjablonen in defaults/ en bevat GEEN actieve config/*.cfg-bestanden.
Daardoor overschrijft uitpakken je eigen configuraties niet. Start daarna
Start-Velodrome.cmd; het maakt alleen nog ontbrekende bestanden aan.
Bewerk config/*.cfg, niet defaults/*.cfg.
Rechtstreeks Velodrome.exe starten slaat het aanmaken van voorbeelden over,
maar gebruikt zonder eigen configuratie dezelfde 48 renners.

Open Configuratie → Mijn renner om je avatar te bewerken. Het profiel wordt
bewaard in player_appearance.cfg in de gebruikersmap. In defaults/ staat
player_appearance.example.cfg ter referentie.

OAuth-tokens en opgeslagen instellingen blijven in de Godot-gebruikersmap:
%APPDATA%/Godot/app_userdata/Velodrome 250 - Sprint Beta/config/
De demo levert geen tokens, persoonlijke gegevens of bestaande records mee.

Handleiding: https://velodrome.wielerpraat.be/nl/handleiding/
Problemen melden: https://github.com/filiberreke/Velodrome/issues
