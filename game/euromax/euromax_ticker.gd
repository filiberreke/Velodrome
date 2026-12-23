extends RefCounted
## Standaardteksten van de EuroMax-nieuwsbalk. Alle regels zijn vertaalsleutels met {plaatshouders};
## een regel waarvan de gegevens ontbreken wordt overgeslagen.

static func _line(key: String, ctx: Dictionary) -> String:
	var text := String(TranslationServer.translate(key))
	for name: String in ctx: text = text.replace("{" + name + "}", str(ctx[name]))
	return "" if text.contains("{") else text

## ctx: a, b, ca, cb (naam en landcode), ra, rb (kwalificatieplaats), round, n (manche), sa, sb (stand in de reeks),
## fastest, fastest_t, laps, winner (alleen na het tornooi).
static func lines(ctx: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var played := int(ctx.get("sa", 0)) + int(ctx.get("sb", 0))
	if ctx.has("winner"):
		out.append(_line("EUROMAX_NEWS_WINNER", ctx))
	elif played > 0 and ctx.has("a"):
		out.append(_line("EUROMAX_NEWS_SERIES_SCORE", ctx))
		var trailing_a: bool = int(ctx.sa) < int(ctx.sb)
		out.append(_line("EUROMAX_NEWS_MUST_WIN", {"loser": ctx.a if trailing_a else ctx.b, "next": played + 1}))
	elif ctx.has("a"):
		out.append(_line("EUROMAX_NEWS_BEFORE", ctx))
	if ctx.has("ra"): out.append(_line("EUROMAX_NEWS_SEEDS", ctx))
	if ctx.has("fastest"): out.append(_line("EUROMAX_NEWS_FASTEST", ctx))
	if ctx.has("laps"): out.append(_line("EUROMAX_NEWS_LAPS", ctx))
	out.append(_line("EUROMAX_NEWS_STATION", {}))
	out.append(_line("EUROMAX_NEWS_RADIO", {}))
	var cleaned := PackedStringArray()
	for line in out:
		if not line.is_empty(): cleaned.append(line)
	return cleaned
