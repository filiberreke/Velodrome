# Strava-koppeling via de Vélodrome-app

Kleine dienst die het Client Secret van de Vélodrome-app op Strava bewaart. Het
spel stuurt de eenmalige code of het refresh token hierheen, de dienst voegt het
secret toe en geeft Strava's antwoord terug. Ritten gaan rechtstreeks van het spel
naar Strava. De dienst bewaart geen Strava-gegevens en logt geen codes, tokens of
namen. Wel staat bij elke uitnodigingscode een naam in `invites.txt`, en bewaart
nginx IP-adressen in zijn logs (standaard 14 dagen). Dat staat zo in de
privacyverklaring op de website (`tools/website/privacy_content.py`); pas die aan
als je hier iets verandert.

Het spel gebruikt `https://www.wielerpraat.be/velodrome-strava` (`SERVICE_URL` in
`game/strava_client.gd`). Voor een test kan je `service_url` in
`game/config/strava_config.cfg` zetten: een https-adres of `http://127.0.0.1:poort`.

## Installeren

Kopieer vanuit de repo naar de server:

```sh
scp -r strava-proxy root@SERVER:/opt/velodrome-strava
```

Daarna op de server:

```sh
cd /opt/velodrome-strava
python3 -m venv venv
venv/bin/pip install -r requirements.txt
touch invites.txt

cp velodrome-strava.env.example /etc/velodrome-strava.env
chmod 600 /etc/velodrome-strava.env
vi /etc/velodrome-strava.env          # Client ID en Client Secret

cp velodrome-strava.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now velodrome-strava
curl http://127.0.0.1:8011/health     # {"ok":true}
```

Zet de inhoud van `nginx-location.conf` in het 443-blok van www.wielerpraat.be, en dan:

```sh
nginx -t && systemctl reload nginx
curl https://www.wielerpraat.be/velodrome-strava/health
```

## Uitnodigingscodes

```sh
cd /opt/velodrome-strava
venv/bin/python app.py nieuw "Emile"
```

Dit toont een code en zet ze met de naam in `invites.txt`. Een regel wissen trekt
de code meteen in en verwijdert de naam: er kan niet meer mee gekoppeld worden, maar wie al gekoppeld is,
blijft dat. Een code is niet eenmalig, dus geef elke speler een eigen code en niet
meer codes dan je Strava-app sporters toelaat.

## Client Secret vervangen

Maak bij Strava een nieuw secret, zet het in `/etc/velodrome-strava.env` en voer
`systemctl restart velodrome-strava` uit.

## Fouten

`journalctl -u velodrome-strava` toont de statuscodes van Strava. Een antwoord 502
met `misconfigured` betekent dat Client ID of Client Secret op de server niet klopt.

## Tests

```sh
pip install -r requirements.txt pytest
python -m pytest
```
