import math


def mock_power_chart(duration, average, pattern, nl, chart_id):
    """Illustrative samples only; no measurements or random data sources."""
    seconds = sum(int(part) * factor for part, factor in zip(duration.split(':'), (60, 1)))
    values = []
    for i in range(81):
        if pattern == 0:  # Three steady work blocks, with recovery in between.
            value = 250 if 10 <= i < 28 or 34 <= i < 52 or 58 <= i < 76 else 115
            value += 5 * math.sin(i * 1.7)
        elif pattern == 2:  # Easy endurance ride.
            value = 185 + 28 * math.sin(i / 5) + 10 * math.sin(i * 1.8)
        else:  # Race efforts and a finishing sprint.
            value = 210 + 45 * math.sin(i / 2.8) + 24 * math.sin(i * 2.1)
            if i % (16 if pattern == 1 else 23) in (12, 13):
                value += 170
            if i >= 76:
                value += 240
        values.append(value)
    correction = average - sum(values) / len(values)
    values = [round(value + correction) for value in values]
    # All four charts share the same 0–600 W scale.
    points = ' '.join(f'{40 + i * 7:.1f},{136 - value / 5:.1f}' for i, value in enumerate(values))
    grid = ''.join(f'<line x1="40" y1="{y}" x2="600" y2="{y}"/><text x="30" y="{y + 4}" text-anchor="end">{watts}</text>' for y, watts in ((16, 600), (76, 300), (136, 0)))
    label = 'Voorbeeldverloop van het vermogen' if nl else 'Sample power over time'
    minutes = seconds / 60
    time_label = lambda value: f'{value:.0f} min'
    return f'''<figure class="ride-chart">
      <figcaption><span>{"Vermogen" if nl else "Power"} <small>W</small></span><span class="chart-sample">{"Voorbeelddata" if nl else "Sample data"}</span></figcaption>
      <svg viewBox="0 0 620 164" role="img" aria-labelledby="{chart_id}-title {chart_id}-desc">
        <title id="{chart_id}-title">{label}</title>
        <desc id="{chart_id}-desc">{"Fictief vermogensverloop tijdens deze voorbeeldrit. Horizontaal: tijd in minuten. Verticaal: vermogen van 0 tot 600 watt." if nl else "Fictional power during this sample ride. Horizontal: time in minutes. Vertical: power from 0 to 600 watts."}</desc>
        <g class="chart-grid">{grid}</g>
        <polygon class="chart-area" points="40,136 {points} 600,136"/>
        <polyline class="chart-line" points="{points}"/>
        <g class="chart-labels"><text x="40" y="158">0 min</text><text x="320" y="158" text-anchor="middle">{time_label(minutes / 2)}</text><text x="600" y="158" text-anchor="end">{time_label(minutes)}</text></g>
      </svg>
    </figure>'''


def ride_timeline(lang):
    nl = lang == "nl"
    rides = [
        ("2026-12-11T18:30:00+01:00", "11 dec · 18:30", "training", "ERG · Sweet spot", "Gent", "45:00", "24,8", "212", "142"),
        ("2026-12-10T19:00:00+01:00", "10 dec · 19:00", "race", "Puntenkoers" if nl else "Points race", "Roubaix", "32:18", "25,0", "238", "158"),
        ("2026-12-09T17:15:00+01:00", "9 dec · 17:15", "training", "Vrije training" if nl else "Free ride", "Gent", "38:42", "22,6", "186", "134"),
        ("2026-12-07T10:00:00+01:00", "7 dec · 10:00", "race", "Scratch", "Roubaix", "14:36", "10,0", "264", "165"),
    ]
    cards = []
    for index, (started, date, kind, title, venue, duration, distance, power, heart) in enumerate(rides):
        metrics = [("Afstand" if nl else "Distance", distance if nl else distance.replace(',', '.'), "km"),
                   ("Duur" if nl else "Duration", duration, ""),
                   ("Gem. vermogen" if nl else "Avg. power", power, "W"),
                   ("Gem. hartslag" if nl else "Avg. heart rate", heart, "bpm")]
        stats = ''.join(f'<div><dt>{label}</dt><dd>{value} <span>{unit}</span></dd></div>' for label, value, unit in metrics)
        category = ("Wedstrijd" if nl else "Race") if kind == "race" else "Training"
        venue_image = 'gent' if venue == 'Gent' else 'roubaix'
        venue_detail = ('Overdekt' if nl else 'Indoor') if venue == 'Gent' else ('Buitenpiste' if nl else 'Outdoor track')
        chart = mock_power_chart(duration, int(power), index, nl, f'ride-{index}')
        cards.append(f'''<article class="ride-card" data-ride data-kind="{kind}" data-started="{started}">
          <div class="ride-card-top"><span class="ride-kind">{category}</span><span class="mock-chip">{"Voorbeeldrit" if nl else "Sample ride"}</span></div>
          <div class="ride-heading"><div class="ride-title"><p class="meta"><time datetime="{started}">{date}</time></p><h3>{title}</h3>
            <p class="ride-location"><span aria-hidden="true">↗</span> {venue} <span>· {venue_detail}</span></p></div>
            <img class="ride-venue" src="../../assets/img/venues/{venue_image}.jpg" width="640" height="360" loading="lazy" decoding="async" alt="{'De piste van' if nl else 'The track at'} {venue}">
          </div>
          <dl class="ride-metrics">{stats}</dl>{chart}
        </article>''')
    return f'''<section data-timeline hidden aria-labelledby="rides-title">
      <div class="timeline-toolbar"><h2 id="rides-title">{"Ritten" if nl else "Rides"}</h2>
        <button class="btn" type="button" data-ride-refresh>{"Ritten vernieuwen" if nl else "Refresh rides"}</button>
      </div>
      <p data-ride-status role="status" aria-live="polite"></p>
      <button class="btn primary" type="button" data-ride-access hidden>{"Leestoegang geven" if nl else "Grant read access"}</button>
      <div class="timeline-notice" data-ride-sample-notice hidden><strong>{"Voorbeeldtijdlijn" if nl else "Sample timeline"}</strong>
      <p>{"Deze vier ritten zijn fictief en horen niet bij je account." if nl else "These four rides are fictional and do not belong to your account."}</p></div>
      <div class="timeline-toolbar" data-ride-toolbar hidden>
        <label>{"Toon" if nl else "Show"} <select data-ride-filter><option value="all">{"Alle ritten" if nl else "All rides"}</option><option value="race">{"Wedstrijden" if nl else "Races"}</option><option value="training">Training</option></select></label>
        <label>{"Volgorde" if nl else "Order"} <select data-ride-sort><option value="newest">{"Nieuwste eerst" if nl else "Newest first"}</option><option value="oldest">{"Oudste eerst" if nl else "Oldest first"}</option></select></label>
      </div>
      <p data-ride-filter-empty role="status" hidden></p>
      <div class="ride-list" data-ride-list></div>
      <template data-ride-samples>{''.join(cards)}</template>
      <template data-ride-template>
        <article class="ride-card" data-ride>
          <div class="ride-card-top"><span class="ride-kind" data-card-kind></span></div>
          <div class="ride-heading"><div class="ride-title"><p class="meta"><time></time></p>
            <h3></h3><p class="ride-location" hidden></p></div>
            <img class="ride-venue" width="640" height="360" loading="lazy" decoding="async" alt="" hidden>
          </div>
          <dl class="ride-metrics"></dl>
        </article>
      </template>
    </section>'''


def community_page(lang, private_url):
    nl = lang == "nl"
    heading = "Pelotontijdlijn" if nl else "Community timeline"
    description = ("Bekijk ritten die Vélodrome-spelers openbaar hebben gedeeld." if nl else
                   "See the rides Vélodrome players have shared publicly.")
    return heading + " – Vélodrome", description, f'''<main class="wrap page timeline-page" id="main" data-community>
  <header class="pagehead">
    <h1>{heading}</h1>
    <p class="lede">{description}</p>
    <a class="btn" href="{private_url}">{"Naar je eigen ritten" if nl else "Go to your own rides"}</a>
  </header>
  <section aria-labelledby="community-rides">
    <div class="timeline-toolbar">
      <h2 id="community-rides">{"Recente ritten" if nl else "Recent rides"}</h2>
      <button class="btn" type="button" data-community-refresh hidden>{"Vernieuwen" if nl else "Refresh"}</button>
    </div>
    <p data-community-status role="status" aria-live="polite"></p>
    <div class="ride-list" data-community-rides></div>
    <p class="actions"><button class="btn" type="button" data-community-more hidden>{"Toon oudere ritten" if nl else "Show older rides"}</button></p>
  </section>
  <template data-community-card>
    <article class="ride-card">
      <div class="ride-card-top"><span class="ride-kind"></span></div>
      <div class="ride-heading"><div class="ride-title">
        <p class="meta"><time></time></p>
        <h3></h3>
        <p class="ride-location" hidden></p>
        <p class="meta community-rider"></p>
      </div></div>
      <dl class="ride-metrics"></dl>
    </article>
  </template>
  <noscript><p>{"Schakel JavaScript in om de openbare ritten te bekijken." if nl else "Enable JavaScript to see the public rides."}</p></noscript>
</main>'''
