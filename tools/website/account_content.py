def account_page(lang, timeline=False):
    nl = lang == "nl"
    title = "Je profiel – Vélodrome" if nl else "Your profile – Vélodrome"
    desc = ("Meld je aan met je AT Protocol-account en bekijk je profiel." if nl else
            "Sign in with your AT Protocol account and view your profile.")
    body = f'''<main class="wrap page account-page" id="main" data-account>
  <header class="pagehead"><p class="eyebrow">VÉLODROME · AT PROTOCOL</p>
    <h1>{"Je profiel" if nl else "Your profile"}</h1>
    <p class="lede">{desc}</p>
  </header>
  <p data-status role="status" aria-live="polite">{"Je sessie wordt gecontroleerd…" if nl else "Checking your session…"}</p>
  <p data-error role="alert" hidden></p>
  <section class="account-card" data-login hidden aria-labelledby="login-title">
    <h2 id="login-title">{"Welkom op de piste" if nl else "Welcome to the track"}</h2>
    <p>{"Gebruik je Bluesky-account of een ander AT Protocol-account." if nl else "Use your Bluesky account or another AT Protocol account."}</p>
    <form data-login-form>
      <label for="account-handle">{"Je handle" if nl else "Your handle"}</label>
      <input id="account-handle" name="handle" type="text" placeholder="renner.bsky.social" autocomplete="username" autocapitalize="none" spellcheck="false" required maxlength="253" aria-describedby="handle-help" disabled>
      <p class="meta" id="handle-help">{"Bijvoorbeeld renner.bsky.social of je eigen domeinnaam." if nl else "For example rider.bsky.social or your own domain name."}</p>
      <button class="btn primary" type="submit" data-signin disabled>{"Aanmelden met AT Protocol" if nl else "Sign in with AT Protocol"}</button>
    </form>
    <p class="meta account-note">{"Je meldt je aan bij je eigen provider. Vélodrome vraagt hier nooit je wachtwoord en vraagt geen toestemming om berichten of ritten te plaatsen." if nl else "You sign in with your own provider. Vélodrome never asks for your password here and does not request permission to publish posts or rides."}</p>
    <p class="account-note"><a href="{'/nl/account-aanmaken/' if nl else '/en/create-account/'}">{"Nog geen account? Zo maak je er een aan" if nl else "No account yet? Here’s how to create one"}</a></p>
  </section>
  <section class="account-card" data-profile hidden aria-labelledby="profile-name">
    <div class="profile-heading">
      <div class="profile-avatar"><span data-avatar-placeholder aria-hidden="true">V</span><img data-avatar width="96" height="96" alt="" referrerpolicy="no-referrer" hidden></div>
      <div><p class="eyebrow">{"Aangemeld" if nl else "Signed in"}</p><h2 id="profile-name" data-name></h2><p data-handle></p></div>
    </div>
    <p class="profile-description" data-description></p>
    <p class="meta" data-profile-note></p>
    <dl class="profile-details"><dt>{"Account-ID" if nl else "Account ID"}</dt><dd data-did></dd></dl>
    <div class="actions">
      <a class="btn" data-bluesky target="_blank" rel="noopener noreferrer" hidden>{"Bekijk op Bluesky" if nl else "View on Bluesky"}</a>
      <button class="btn" type="button" data-retry hidden>{"Profiel opnieuw laden" if nl else "Reload profile"}</button>
      <button class="btn" type="button" data-signout>{"Afmelden" if nl else "Sign out"}</button>
    </div>
  </section>
  <aside class="account-info">
    <h2>{"Jouw account, jouw gegevens" if nl else "Your account, your data"}</h2>
    <p>{"Je sessie wordt in deze browser bewaard. Je openbare Bluesky-profiel levert je naam, foto en bio. Zonder Bluesky-profiel tonen we je account-ID." if nl else "Your session is saved in this browser. Your public Bluesky profile provides your name, photo and bio. If you have no Bluesky profile, we show your account ID."}</p>
    <p class="meta">{"Bluesky verzorgt het opzoeken van je handle en openbare profielgegevens. Daarbij ontvangt Bluesky je IP-adres en de opgevraagde handle of account-ID." if nl else "Bluesky resolves your handle and provides public profile information. In doing so, Bluesky receives your IP address and the requested handle or account ID."}</p>
  </aside>
  <noscript><p>{"Schakel JavaScript in om je aan te melden en je profiel te bekijken." if nl else "Enable JavaScript to sign in and view your profile."}</p></noscript>
</main>'''
    route = '/nl/tijdlijn/' if nl else '/en/timeline/'
    label = 'Naar je tijdlijn' if nl else 'Go to your timeline'
    if timeline:
        title = 'Je tijdlijn – Vélodrome' if nl else 'Your timeline – Vélodrome'
        heading = 'Je tijdlijn' if nl else 'Your timeline'
        lede = 'Je ritten op de piste, op één plek. Voorlopig met voorbeeldritten.' if nl else 'Your track rides, all in one place. Currently showing sample rides.'
        body = body.replace('<h1>Je profiel</h1>' if nl else '<h1>Your profile</h1>', f'<h1>{heading}</h1>')
        body = body.replace(desc, lede)
        desc = lede
        body = body.replace('account-page" id=', 'account-page timeline-page" id=')
        route = '/nl/profiel/' if nl else '/en/profile/'
        label = 'Je profiel' if nl else 'Your profile'
        body = body.replace('  <aside class="account-info">', mock_timeline(lang) + '  <aside class="account-info">')
    body = body.replace('<button class="btn" type="button" data-signout>', f'<a class="btn" href="{route}">{label}</a><button class="btn" type="button" data-signout>')
    return title, desc, body


def mock_timeline(lang):
    nl = lang == "nl"
    rides = [
        ("2026-12-11T18:30:00+01:00", "11 dec · 18:30", "training", "ERG · Sweet spot", "Gent", "45:00", "24,8", "212", "142"),
        ("2026-12-10T19:00:00+01:00", "10 dec · 19:00", "race", "Puntenkoers" if nl else "Points race", "Roubaix", "32:18", "25,0", "238", "158"),
        ("2026-12-09T17:15:00+01:00", "9 dec · 17:15", "training", "Vrije training" if nl else "Free ride", "Gent", "38:42", "22,6", "186", "134"),
        ("2026-12-07T10:00:00+01:00", "7 dec · 10:00", "race", "Scratch", "Roubaix", "14:36", "10,0", "264", "165"),
    ]
    cards = []
    for started, date, kind, title, venue, duration, distance, power, heart in rides:
        metrics = [("Afstand" if nl else "Distance", distance if nl else distance.replace(',', '.'), "km"),
                   ("Duur" if nl else "Duration", duration, ""),
                   ("Gem. vermogen" if nl else "Avg. power", power, "W"),
                   ("Gem. hartslag" if nl else "Avg. heart rate", heart, "bpm")]
        stats = ''.join(f'<div><dt>{label}</dt><dd>{value} <span>{unit}</span></dd></div>' for label, value, unit in metrics)
        category = ("Wedstrijd" if nl else "Race") if kind == "race" else "Training"
        cards.append(f'''<article class="ride-card" data-ride data-kind="{kind}" data-started="{started}">
          <div class="ride-card-top"><span class="ride-kind">{category}</span><span class="mock-chip">{"Voorbeeldrit" if nl else "Sample ride"}</span></div>
          <p class="meta"><time datetime="{started}">{date}</time> · {venue}</p>
          <h3>{title}</h3><dl class="ride-metrics">{stats}</dl>
        </article>''')
    return f'''<section data-timeline hidden aria-labelledby="rides-title">
      <div class="timeline-notice"><strong>{"Voorbeeldtijdlijn" if nl else "Sample timeline"}</strong>
      <p>{"Deze vier ritten zijn fictief en horen niet bij je account. Ritten opslaan en ophalen via AT Protocol is nog niet beschikbaar." if nl else "These four rides are fictional and do not belong to your account. Saving and loading rides through AT Protocol is not available yet."}</p></div>
      <div class="timeline-toolbar"><h2 id="rides-title">{"Ritten" if nl else "Rides"}</h2>
        <label>{"Toon" if nl else "Show"} <select data-ride-filter><option value="all">{"Alle ritten" if nl else "All rides"}</option><option value="race">{"Wedstrijden" if nl else "Races"}</option><option value="training">Training</option></select></label>
        <label>{"Volgorde" if nl else "Order"} <select data-ride-sort><option value="newest">{"Nieuwste eerst" if nl else "Newest first"}</option><option value="oldest">{"Oudste eerst" if nl else "Oldest first"}</option></select></label>
      </div><div class="ride-list" data-ride-list>{''.join(cards)}</div>
    </section>'''


def account_help_page(lang, L):
    nl = lang == "nl"
    title = "Een account aanmaken – Vélodrome" if nl else "Create an account – Vélodrome"
    desc = ("Nieuw bij Bluesky of AT Protocol? Maak een account en meld je aan bij Vélodrome." if nl else
            "New to Bluesky or AT Protocol? Create an account and sign in to Vélodrome.")
    body = f'''<main class="wrap page account-page" id="main">
  <header class="pagehead"><p class="eyebrow">VÉLODROME · AT PROTOCOL</p>
    <h1>{"Nog geen account?" if nl else "No account yet?"}</h1>
    <p class="lede">{"Een Bluesky-account is ook een AT Protocol-account. Je kunt daarmee aanmelden bij Vélodrome." if nl else "A Bluesky account is also an AT Protocol account. You can use it to sign in to Vélodrome."}</p>
  </header>
  <section class="account-card" aria-labelledby="create-title">
    <h2 id="create-title">{"Begin met een Bluesky-account" if nl else "Start with a Bluesky account"}</h2>
    <p>{"Je hebt geen uitnodigingscode nodig. Je kunt je account gewoon in je browser maken." if nl else "You don’t need an invitation code. You can create your account in your browser."}</p>
    <ol class="account-steps">
      <li>{'Open <a href="https://bsky.app/" target="_blank" rel="noopener noreferrer">bsky.app</a> en kies <strong>Account aanmaken</strong> (Create account).' if nl else 'Open <a href="https://bsky.app/" target="_blank" rel="noopener noreferrer">bsky.app</a> and choose <strong>Create account</strong>.'}</li>
      <li>{"Volg de registratie bij Bluesky. Vul daar de gevraagde gegevens in en kies een wachtwoord." if nl else "Follow the registration process on Bluesky. Enter the requested details there and choose a password."}</li>
      <li>{'Kies je gebruikersnaam, ook wel <strong>handle</strong> genoemd. Bijvoorbeeld <code>renner.bsky.social</code>. Bewaar je volledige handle.' if nl else 'Choose your username, also called a <strong>handle</strong>. For example <code>rider.bsky.social</code>. Keep your full handle handy.'}</li>
      <li>{"Rond de registratie af. Je kunt bij Bluesky ook je weergavenaam, profielfoto en bio instellen." if nl else "Complete registration. You can also set your display name, profile photo and bio on Bluesky."}</li>
      <li>{f'Ga terug naar <a href="{L("account")}">je profiel bij Vélodrome</a>, vul je volledige handle in en kies <strong>Aanmelden met AT Protocol</strong>.' if nl else f'Return to <a href="{L("account")}">your Vélodrome profile</a>, enter your full handle and choose <strong>Sign in with AT Protocol</strong>.'}</li>
      <li>{"Je wordt doorgestuurd naar je provider. Meld je daar aan en bevestig dat Vélodrome je identiteit mag gebruiken. Daarna kom je op je tijdlijn." if nl else "You will be redirected to your provider. Sign in there and confirm that Vélodrome may use your identity. You will then arrive on your timeline."}</li>
    </ol>
    <div class="actions"><a class="btn primary" href="https://bsky.app/" target="_blank" rel="noopener noreferrer">{"Account maken bij Bluesky ↗" if nl else "Create an account on Bluesky ↗"}</a><a class="btn" href="{L('account')}">{"Terug naar aanmelden" if nl else "Back to sign-in"}</a></div>
  </section>
  <section class="prose">
    <h2>{"Wat is AT Protocol?" if nl else "What is AT Protocol?"}</h2>
    <p>{"AT Protocol is het open netwerk waarop onder andere Bluesky draait. Je account wordt beheerd door een accountprovider. Bluesky is een mogelijke provider; je kunt ook een account bij een andere AT Protocol-provider gebruiken als die OAuth-aanmelden ondersteunt." if nl else "AT Protocol is the open network used by Bluesky and other apps. Your account is managed by an account provider. Bluesky is one option; you can also use an account with another AT Protocol provider if it supports OAuth sign-in."}</p>
    <h2>{"Heb je al een account bij een andere provider?" if nl else "Already have an account with another provider?"}</h2>
    <p>{"Dan hoef je geen extra Bluesky-account te maken. Vul op het aanmeldscherm je volledige handle in, bijvoorbeeld je eigen domeinnaam. Vélodrome zoekt je provider op. Zonder openbaar Bluesky-profiel tonen we na aanmelden je account-ID." if nl else "You don’t need an additional Bluesky account. Enter your full handle on the sign-in page, such as your own domain name. Vélodrome finds your provider. If you have no public Bluesky profile, we show your account ID after sign-in."}</p>
    <h2>{"Welke gegevens gebruikt Vélodrome?" if nl else "What information does Vélodrome use?"}</h2>
    <p>{"Voor deze website-login bevestig je je identiteit. Vélodrome toont je openbare naam, foto en bio als die beschikbaar zijn. Deze aanmelding geeft Vélodrome geen toestemming om berichten of ritten te plaatsen." if nl else "This website login confirms your identity. Vélodrome shows your public name, photo and bio if available. Signing in does not grant Vélodrome permission to publish posts or rides."}</p>
    <p>{"Vul je wachtwoord alleen bij je provider in. Op het Vélodrome-aanmeldscherm vul je alleen je handle in; je hebt hier geen app-wachtwoord nodig." if nl else "Enter your password only with your provider. On the Vélodrome sign-in screen, enter only your handle; you do not need an app password here."}</p>
    <h2>{"Lukt aanmelden niet?" if nl else "Having trouble signing in?"}</h2>
    <p>{"Controleer of je de volledige handle gebruikt, niet alleen je weergavenaam of e-mailadres. Een eigen domein als handle kan ook. Is de aanmelding geannuleerd, probeer dan opnieuw. Voor problemen met je wachtwoord of registratie kun je terecht bij je accountprovider." if nl else "Check that you entered your full handle, rather than your display name or email address. A custom domain handle also works. If sign-in was cancelled, try again. Contact your account provider for password or registration problems."}</p>
    <p>{'Officiële uitleg: <a href="https://bsky.social/about/faq">Bluesky FAQ</a> · <a href="https://atproto.com/">AT Protocol</a>.' if nl else 'Official guidance: <a href="https://bsky.social/about/faq">Bluesky FAQ</a> · <a href="https://atproto.com/">AT Protocol</a>.'}</p>
  </section>
</main>'''
    return title, desc, body
