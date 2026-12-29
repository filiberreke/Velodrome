# -*- coding: utf-8 -*-
"""Privacyverklaring. Pas de tekst en UPDATED aan zodra spel, website of strava-proxy
andere gegevens verwerkt, bewaart of doorstuurt."""

UPDATED = {"nl": "27 december 2026", "en": "27 December 2026"}
MAIL = '<a href="mailto:privacy@wielerpraat.be">privacy@wielerpraat.be</a>'
STRAVA_APPS = "https://www.strava.com/settings/apps"
STRAVA_PRIVACY = "https://www.strava.com/legal/privacy"
GITHUB_PRIVACY = "https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement"
BLUESKY_PRIVACY = "https://bsky.social/about/support/privacy-policy"


def privacy_page(lang, L):
    nl = lang == "nl"
    title = "Privacyverklaring – Vélodrome" if nl else "Privacy statement – Vélodrome"
    desc = ("Welke gegevens Vélodrome gebruikt, waar ze staan en hoe je ze verwijdert." if nl else
            "What data Vélodrome uses, where it is stored and how to delete it.")
    sections = SECTIONS_NL(L) if nl else SECTIONS_EN(L)
    toc = "".join(f'<a href="#{anchor}">{short}</a>' for anchor, short, _, _ in sections)
    content = "".join(f'''
  <section class="prose" id="{anchor}">
    <h2>{heading}</h2>
    {text.strip()}
  </section>
''' for anchor, _, heading, text in sections)
    lede = ("Je ritten en je hartslag blijven op je eigen computer, tot je zelf kiest om ze te delen." if nl else
            "Your rides and heart rate stay on your own computer until you choose to share them.")
    updated = "Laatst aangepast op" if nl else "Last updated on"
    label = "Op deze pagina" if nl else "On this page"
    body = f'''<main id="main" class="wrap page">
  <header class="page-head"><h1>{"Privacyverklaring" if nl else "Privacy statement"}</h1>
  <p class="lede">{lede}</p>
  <p class="meta">{updated} {UPDATED[lang]}.</p>
  <nav class="toc" aria-label="{label}">{toc}</nav></header>
{content}</main>'''
    return title, desc, body


def SECTIONS_NL(L):
    return [
        ("kort", "In het kort", "In het kort", '''
    <ul>
      <li>Het spel werkt zonder account. Wat je rijdt, wordt op je eigen computer bewaard.</li>
      <li>Koppel je Strava met een uitnodigingscode, dan loopt het aanmelden via onze server. Die bewaart je Strava-gegevens niet. Je ritten gaan rechtstreeks van je computer naar Strava.</li>
      <li>Synchroniseren en openbaar delen gebeurt alleen als je dat zelf aanzet.</li>
      <li>Het spel en de website bevatten geen advertenties en geen trackers. We verkopen geen gegevens.</li>
    </ul>'''),
        ("wie", "Wie", "Wie is verantwoordelijk?", f'''
    <p>Tim Rombouts is verantwoordelijk voor Vélodrome, deze website en de Strava-koppeling. Je bereikt hem op {MAIL}.</p>'''),
        ("spel", "In het spel", "Wat het spel op je computer bewaart", '''
    <ul>
      <li>je ritten en resultaten, met onder meer tijd, afstand, vermogen, cadans en hartslag als je die meet;</li>
      <li>je renner en je instellingen, zoals naam, gewicht, FTP en maximale hartslag;</li>
      <li>video-opnames die je zelf maakt;</li>
      <li>de toegang tot je Strava-account, als je dat koppelt.</li>
    </ul>
    <p>Wij kunnen niet bij die gegevens. Ze blijven staan tot je ze zelf verwijdert. In de ''' + f'<a href="{L("manual")}#instellingen">handleiding</a>' + ''' lees je in welke map ze staan.</p>'''),
        ("strava", "Strava", "Als je Strava koppelt", f'''
    <p>Je meldt je aan op strava.com, in je browser. Vélodrome krijgt je wachtwoord niet te zien.</p>
    <h3>Via Vélodrome, met een uitnodigingscode</h3>
    <ul>
      <li>Je code en de toegangssleutels van Strava passeren onze server in Amsterdam, bij DigitalOcean. Strava stuurt daarbij je naam en sportersnummer mee.</li>
      <li>Onze server geeft dat door aan je spel en bewaart het niet. Je ritten passeren onze server niet.</li>
      <li>Bij elke uitnodigingscode bewaren we een naam, zodat we weten van wie ze is. Die verwijderen we als je code vervalt of als je dat vraagt.</li>
      <li>De server bewaart je IP-adres en het tijdstip van je aanvragen 14 dagen in een logbestand. Dat dient om storingen en misbruik op te sporen.</li>
    </ul>
    <h3>Met je eigen Strava-app</h3>
    <p>Dan gaat alles rechtstreeks tussen je computer en Strava.</p>
    <h3>Wat naar Strava gaat</h3>
    <p>Alleen ritten die je zelf uploadt, of alle voltooide ritten als je automatisch uploaden aanzet. Zo'n rit bevat onder meer vermogen, cadans, snelheid en hartslag. Je lijst met activiteiten op Strava leest het spel alleen om na te gaan of een upload gelukt is. We tonen je Strava-gegevens niet aan anderen.</p>
    <h3>Ontkoppelen</h3>
    <p>Trek de toegang in bij <a href="{STRAVA_APPS}">je apps op Strava</a>. Het spel kan daarna niets meer uploaden. Ritten die al op Strava staan, verwijder je daar zelf. Wat Strava met je gegevens doet, staat in <a href="{STRAVA_PRIVACY}">de privacyverklaring van Strava</a>.</p>'''),
        ("account", "Account en sync", "Als je je aanmeldt met Bluesky of een ander AT Protocol-account", f'''
    <ul>
      <li><strong>Privé synchroniseren.</strong> Zet je dit aan in het spel, dan bewaart het je ritten, renner, vermogensrecords, wedstrijdresultaten en spelinstellingen in je eigen privéruimte bij je accountprovider. Daar kunnen gezondheidsgegevens bij zitten, zoals je hartslag en gewicht. Je provider en de apps die je toelaat, kunnen erbij. De gegevens zijn daar niet van begin tot eind versleuteld.</li>
      <li><strong>Aanmelden op de website.</strong> Je browser haalt je ritten en profiel rechtstreeks bij je provider op. Ze komen niet op een server van ons. Je openbare naam, foto en bio komen van Bluesky, dat daarbij je IP-adres ziet.</li>
      <li><strong>Openbaar delen.</strong> Deel je een rit op je tijdlijn, dan ziet iedereen de datum, de discipline, de piste, de afstand, de duur, je gemiddelde vermogen, je tijd en je account. Je kan ook je wedstrijdresultaat meedelen. Je krijgt vooraf te zien wat openbaar wordt. Je hartslag en het exacte startuur horen daar niet bij.</li>
    </ul>
    <p>Openbare ritten staan ook op onze <a href="{L("community")}">pelotontijdlijn</a>. Verwijder je zo'n rit op je tijdlijn, dan verdwijnt ze daar bij de volgende verversing. Die loopt normaal elk half uur. Anderen kunnen een openbare rit intussen wel gekopieerd hebben.</p>
    <p>Voor je account zelf geldt de privacyverklaring van je provider, bijvoorbeeld <a href="{BLUESKY_PRIVACY}">die van Bluesky</a>.</p>'''),
        ("website", "Website en radio", "Als je de website bezoekt of naar de radio luistert", f'''
    <ul>
      <li>De website staat bij GitHub. GitHub bewaart het IP-adres van bezoekers om de dienst te beveiligen, zoals beschreven in <a href="{GITHUB_PRIVACY}">de privacyverklaring van GitHub</a>.</li>
      <li>We gebruiken geen cookies. Je browser onthoudt je taal, en je sessie en gedeelde ritten als je je aanmeldt. Dat is nodig om de website te laten werken. Je wist het via de instellingen van je browser.</li>
      <li>Vélodrome Radio haalt de lijst met podcasts op bij wielerpraat.be. Die server bewaart je IP-adres 14 dagen in een logbestand. Afleveringen en afbeeldingen komen van de podcastaanbieder, die daarbij ook je IP-adres ziet.</li>
    </ul>'''),
        ("grond", "Waarom dit mag", "Waarom we dit mogen", '''
    <ul>
      <li><strong>Je toestemming</strong> voor de Strava-koppeling, synchroniseren en openbaar delen. Je kan die altijd intrekken.</li>
      <li><strong>Ons gerechtvaardigd belang</strong> om de server te beveiligen en de beperkte Strava-plaatsen te beheren. Daarvoor dienen de logbestanden en de namen bij de uitnodigingscodes.</li>
    </ul>
    <p>Strava, GitHub en Bluesky zijn Amerikaanse bedrijven. Gebruik je hun diensten, dan kunnen je gegevens in de Verenigde Staten terechtkomen.</p>'''),
        ("rechten", "Je rechten", "Je rechten", f'''
    <p>Je mag je gegevens inkijken, laten verbeteren, laten verwijderen of meenemen. Je mag ook vragen om het gebruik te beperken of er bezwaar tegen maken. Mail daarvoor naar {MAIL}. Je krijgt binnen een maand antwoord. Je bericht gebruiken we alleen om je te helpen.</p>
    <p>Veel gegevens beheer je zelf, op je computer, bij Strava of bij je accountprovider. Wij kunnen daar niet bij, maar helpen je wel op weg.</p>
    <p>Ben je niet tevreden, dan kan je een klacht indienen bij de <a href="https://www.gegevensbeschermingsautoriteit.be">Gegevensbeschermingsautoriteit</a>, Drukpersstraat 35, 1000 Brussel.</p>
    <p>Verandert er iets aan wat we met je gegevens doen, dan passen we deze pagina aan.</p>'''),
    ]


def SECTIONS_EN(L):
    return [
        ("summary", "In short", "In short", '''
    <ul>
      <li>The game works without an account. What you ride is saved on your own computer.</li>
      <li>If you connect Strava with an invitation code, signing in goes through our server. It does not store your Strava data. Your rides go straight from your computer to Strava.</li>
      <li>Syncing and public sharing only happen if you turn them on yourself.</li>
      <li>The game and the website contain no ads and no trackers. We do not sell data.</li>
    </ul>'''),
        ("who", "Who", "Who is responsible?", f'''
    <p>Tim Rombouts is responsible for Vélodrome, this website and the Strava connection. You can reach him at {MAIL}.</p>'''),
        ("game", "In the game", "What the game saves on your computer", '''
    <ul>
      <li>your rides and results, including time, distance, power, cadence and, if you measure it, heart rate;</li>
      <li>your rider and settings, such as name, weight, FTP and maximum heart rate;</li>
      <li>video recordings you make yourself;</li>
      <li>access to your Strava account, if you connect it.</li>
    </ul>
    <p>We cannot access that data. It stays there until you delete it. The ''' + f'<a href="{L("manual")}#data">manual</a>' + ''' tells you which folder it is in.</p>'''),
        ("strava", "Strava", "If you connect Strava", f'''
    <p>You log in on strava.com, in your browser. Vélodrome never sees your password.</p>
    <h3>Through Vélodrome, with an invitation code</h3>
    <ul>
      <li>Your code and Strava's access keys pass through our server in Amsterdam, hosted by DigitalOcean. Strava includes your name and athlete number.</li>
      <li>Our server passes this on to your game and does not store it. Your rides do not pass through our server.</li>
      <li>We keep a name with each invitation code, so we know whose it is. We delete it when your code expires or when you ask us to.</li>
      <li>The server keeps your IP address and the time of your requests in a log file for 14 days. This helps us trace faults and abuse.</li>
    </ul>
    <h3>With your own Strava app</h3>
    <p>Everything then goes directly between your computer and Strava.</p>
    <h3>What goes to Strava</h3>
    <p>Only rides you upload yourself, or all completed rides if you turn on automatic upload. Such a ride includes power, cadence, speed and heart rate. The game only reads your list of activities on Strava to check whether an upload succeeded. We do not show your Strava data to others.</p>
    <h3>Disconnecting</h3>
    <p>Revoke access under <a href="{STRAVA_APPS}">your apps on Strava</a>. The game can then no longer upload anything. Rides already on Strava have to be deleted there. What Strava does with your data is explained in <a href="{STRAVA_PRIVACY}">Strava's privacy policy</a>.</p>'''),
        ("account", "Account and sync", "If you sign in with Bluesky or another AT Protocol account", f'''
    <ul>
      <li><strong>Private sync.</strong> If you turn this on in the game, it saves your rides, rider, power records, race results and game settings in your own private space with your account provider. This can include health data, such as your heart rate and weight. Your provider and the apps you allow can access it. The data is not end-to-end encrypted there.</li>
      <li><strong>Signing in on the website.</strong> Your browser gets your rides and profile straight from your provider. They do not reach a server of ours. Your public name, photo and bio come from Bluesky, which sees your IP address when they load.</li>
      <li><strong>Public sharing.</strong> If you share a ride on your timeline, everyone can see the date, discipline, track, distance, duration, your average power, your time and your account. You can choose to share your race result too. You see beforehand what becomes public. Your heart rate and exact start time are not included.</li>
    </ul>
    <p>Public rides also appear on our <a href="{L("community")}">community timeline</a>. If you remove such a ride on your timeline, it disappears there at the next refresh, which normally runs every half hour. Others may have copied a public ride in the meantime.</p>
    <p>Your account itself is covered by your provider's privacy policy, for example <a href="{BLUESKY_PRIVACY}">Bluesky's</a>.</p>'''),
        ("website", "Website and radio", "If you visit the website or listen to the radio", f'''
    <ul>
      <li>The website is hosted by GitHub. GitHub stores visitors' IP addresses to secure its service, as described in <a href="{GITHUB_PRIVACY}">GitHub's privacy statement</a>.</li>
      <li>We do not use cookies. Your browser remembers your language, and your session and shared rides if you sign in. The website needs this to work. You can clear it in your browser settings.</li>
      <li>Vélodrome Radio gets its list of podcasts from wielerpraat.be. That server keeps your IP address in a log file for 14 days. Episodes and images come from the podcast provider, which also sees your IP address.</li>
    </ul>'''),
        ("basis", "Why this is allowed", "Why we are allowed to do this", '''
    <ul>
      <li><strong>Your consent</strong> for the Strava connection, syncing and public sharing. You can withdraw it at any time.</li>
      <li><strong>Our legitimate interest</strong> in securing the server and managing the limited Strava places. This is what the log files and the names with the invitation codes are for.</li>
    </ul>
    <p>Strava, GitHub and Bluesky are American companies. If you use their services, your data may end up in the United States.</p>'''),
        ("rights", "Your rights", "Your rights", f'''
    <p>You may see your data, have it corrected or deleted, or take it with you. You may also ask us to limit its use, or object to it. Email {MAIL}. You will get an answer within a month. We only use your message to help you.</p>
    <p>You manage much of the data yourself, on your computer, on Strava or with your account provider. We cannot access it there, but we can point you in the right direction.</p>
    <p>If you are not satisfied, you can file a complaint with the <a href="https://www.gegevensbeschermingsautoriteit.be">Belgian Data Protection Authority</a>, Drukpersstraat 35, 1000 Brussels, or with the authority in your own country.</p>
    <p>If anything changes in what we do with your data, we will update this page.</p>'''),
    ]
