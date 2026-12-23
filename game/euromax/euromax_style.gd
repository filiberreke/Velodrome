extends RefCounted
## EuroMax Cycling: huisstijl van de (fictieve) in-game zender. Afgeleid van assets/commentary/textures/euromax_cycling_logo.png:
## navy vlak, rood blok, gele sterren, witte schuine Inter ExtraBold Italic.
## Contrast met Vélodrome (menu_theme.gd): harde, schuin geknipte vlakken met zachte slagschaduw in plaats van afgeronde kaarten.
const NAVY := Color("182968")
const NAVY_DEEP := Color("0e1a45")
const RED := Color("d61e2d")
const YELLOW := Color("f6c21e")
const WHITE := Color.WHITE
const ICE := Color("e8edf8")
const MUTED := Color("aab6d8")
const BRONZE := Color("c98a52")
const SHADOW := Color(0.02, 0.04, 0.14, 0.55)
const FONT_PATHS := {
	"xb": "res://assets/fonts/Inter-ExtraBoldItalic.otf",
	"sb": "res://assets/fonts/Inter-SemiBoldItalic.otf",
	"m": "res://assets/fonts/Inter-Medium.otf",
}
static var _fonts := {}

## "xb" = ExtraBold Italic (koppen, namen, cijfers), "sb" = SemiBold Italic (labels), "m" = Medium (lopende tekst).
static func font(kind: String, tracking: int = 0) -> Font:
	var key := "%s_%d" % [kind, tracking]
	if _fonts.has(key): return _fonts[key]
	var variation := FontVariation.new()
	variation.base_font = load(FONT_PATHS[kind])
	variation.spacing_glyph = tracking
	_fonts[key] = variation
	return variation

## Achternaam in hoofdletters, voornaam gewoon: "Maia Kereama" wordt "Maia KEREAMA".
static func display_name(full: String) -> String:
	var parts := full.strip_edges().split(" ", false)
	if parts.size() < 2: return full.to_upper()
	return " ".join(parts.slice(0, parts.size() - 1)) + " " + parts[parts.size() - 1].to_upper()

static func surname(full: String) -> String:
	var parts := full.strip_edges().split(" ", false)
	return full.to_upper() if parts.is_empty() else parts[parts.size() - 1].to_upper()

## Decimaalteken volgens taal: 68,9 in het Nederlands, 68.9 in het Engels.
static func decimal(value: float, digits: int = 1) -> String:
	var text := ("%." + str(digits) + "f") % value
	return text.replace(".", ",") if TranslationServer.get_locale().begins_with("nl") else text

static func clock_text(seconds: float) -> String:
	var s := maxf(0.0, seconds)
	var minutes := int(s) / 60
	var rest := s - minutes * 60
	return "%d:%s%s" % [minutes, "0" if rest < 10.0 else "", decimal(rest, 1)]
