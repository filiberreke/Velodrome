extends VBoxContainer
## The rows of a derny or free training: speed steps, laps or the segments outside.
const Style := preload("res://ride_analysis_theme.gd")
const Report := preload("res://piste_report.gd")
const Catalog := preload("res://performance_catalog.gd")
const Analysis := preload("res://ride_analysis.gd")
const Madison := preload("res://madison_training.gd")
const GOOD := Color("16804c")
const STEP_COLUMNS := [["DERNY_STEP_SPEED", 100], ["MENU_DURATION", 76], ["PERFORMANCE_POWER", 100], ["PERFORMANCE_HEART_RATE", 96], ["PERFORMANCE_CADENCE", 92], ["DERNY_IN_WHEEL", 92], ["DERNY_GAP", 88], ["", 34]]
const LAP_COLUMNS := [["RIDES_LAP", 150], ["HISTORY_DURATION", 100], ["PISTE_TO_AVERAGE", 120], ["PERFORMANCE_SPEED", 110], ["PERFORMANCE_POWER", 100], ["PERFORMANCE_HEART_RATE", 100]]
const SEGMENT_COLUMNS := [["TOUR_SEGMENT", 330], ["TOUR_COLUMN_TIME", 110], ["PERFORMANCE_POWER", 110], ["PERFORMANCE_RANK", 90]]
const EXCHANGE_COLUMNS := [["MADISON_ATTEMPT", 80], ["MADISON_ROLE", 130], ["MADISON_RESULT", 110], ["Score", 90], ["MADISON_REASON_FOR_FAILURE", 760, "left"]]
var columns: Array = []

func clear() -> void:
	add_theme_constant_override("separation", 4)
	for child in get_children():
		remove_child(child)
		child.queue_free()

func show_steps(steps: Array) -> void:
	_begin(STEP_COLUMNS)
	for step in steps:
		var seconds := float(step.end_s)-float(step.start_s)
		var row := _row([tr("PERFORMANCE_KMH_WHOLE") % step.kmh, Catalog.clock(seconds), _value(step, "power_w", "PERFORMANCE_WATTS"),
			_value(step, "heart_rate_bpm", "PERFORMANCE_BPM"), _value(step, "cadence_rpm", "PERFORMANCE_RPM"),
			"%.0f%%" % (100.0*step.wheel_s/seconds) if seconds > 0 else "—", "%.1f m" % step.gap_m if step.has("gap_m") else "—", "✓" if step.done else ""])
		row.get_child(7).add_theme_color_override("font_color", GOOD)
		row.get_child(7).add_theme_font_override("font", Style.strong())

func show_laps(laps: Array, stats: Dictionary) -> void:
	_begin(LAP_COLUMNS)
	for i in range(laps.size()):
		var lap: Dictionary = laps[i]
		var track: bool = not lap.get("tour", false)
		var difference := "%+.2f" % (float(lap.seconds)-stats.average) if track and i > 0 and stats.has("average") else "—"
		var name := str(i+1) if track else tr("TOUR_LEG_"+str(lap.leg).to_upper() if lap.has("leg") else "TOUR_LAP") % (i+1)
		var row := _row([name, Catalog.record_value("finish_seconds", float(lap.seconds)), difference,
			_value(lap, "game_speed_kmh", "PERFORMANCE_KMH") if track else "—", _value(lap, "power_w", "PERFORMANCE_WATTS"), _value(lap, "heart_rate_bpm", "PERFORMANCE_BPM")])
		if i == stats.get("fastest_index", -1):
			for cell in row.get_children():
				cell.add_theme_color_override("font_color", GOOD)
				cell.add_theme_font_override("font", Style.strong())

## Climbs and cobbles outside the stadium.
func show_segments(sectors: Array) -> void:
	var ranking = load("res://venues/roubaix/tour/tour_ranking.gd")
	_begin(SEGMENT_COLUMNS)
	for sector in sectors:
		_row([ranking.NAMES[sector.key] if ranking.NAMES.has(sector.key) else tr(ranking.Hud.LEGS.get(sector.key, sector.key)), Catalog.record_value("finish_seconds", float(sector.seconds)),
			_value(sector, "watts", "PERFORMANCE_WATTS"), str(int(sector.place)) if int(sector.get("place", 0)) > 0 else "—"])

## Every attempt of a relay training.
func show_exchanges(exchanges: Array) -> void:
	_begin(EXCHANGE_COLUMNS)
	for stored in exchanges:
		var exchange: Dictionary = Madison._display_exchange(stored)
		var success: bool = exchange.get("success", false)
		_row([str(int(exchange.get("number", 0))), tr({"Uitgaand":"MADISON_OUTGOING", "Inkomend":"MADISON_INCOMING"}.get(exchange.get("role", ""), "—")),
			tr("MADISON_SUCCESSFUL" if success else "MADISON_FAILED"), "%d/100" % int(exchange.get("score", 0)), str(exchange.get("reason", ""))])

static func _value(row: Dictionary, key: String, format: String) -> String:
	return String(TranslationServer.translate(format)) % float(row[key]) if Analysis.number(row.get(key)) else "—"

func _begin(wanted: Array) -> void:
	clear()
	columns = wanted
	_row(columns.map(func(column): return tr(column[0]).to_upper() if not column[0].is_empty() else ""), true)
	add_child(Style.divider())

func _row(values: Array, header: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	for i in range(values.size()):
		var cell := Label.new()
		cell.text = values[i]
		cell.custom_minimum_size = Vector2(columns[i][1], 0 if header else 26)
		cell.clip_text = true
		cell.add_theme_font_size_override("font_size", 13 if header else 17)
		cell.add_theme_color_override("font_color", Style.MUTED if header else Style.INK)
		cell.add_theme_font_override("font", Style.strong() if header else Style.numbers())
		if i > 0 and columns[i].size() < 3: cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(cell)
	return row
