extends RefCounted

const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const Style := preload("res://menu_theme.gd")

static func fill(container: Node, tournament: Dictionary) -> void:
	if tournament.is_empty(): return
	if not tournament.standings.is_empty():
		_line(container, _tr("SPRINT_CLASSIFICATION"), true)
		for i in tournament.standings.size():
			var rider: Dictionary = tournament.entrants[tournament.standings[i]]
			_line(container, "%2d  %s" % [i + 1, _name(rider)], i < 3)
	if not tournament.qualification.is_empty():
		_line(container, _tr("SPRINT_QUALIFICATION"), true)
		for row: Dictionary in tournament.qualification:
			var rider: Dictionary = tournament.entrants[row.id]
			var text := "%2d  %s  ·  %.3f s" % [row.seed, _name(rider), float(row.ms) / 1000.0]
			if row.bye: text += "  ·  " + _tr("SPRINT_BYE")
			_line(container, text)
		var round_id := ""
		for duel: Dictionary in tournament.duels.values():
			if duel.round != round_id:
				round_id = duel.round
				_line(container, _tr("SPRINT_ROUND_" + round_id.to_upper()), true)
			var riders := Bracket.riders(duel, tournament.duels, tournament.seeds)
			var names: Array[String] = []
			for i in riders.size():
				names.append(_name(tournament.entrants[riders[i]]) if not riders[i].is_empty() else String(duel.sources[i]))
			_line(container, "%s  ·  %s  %d–%d  %s" % [duel.id, names[0], duel.score[0], duel.score[1], names[1]])
			for i in duel.heats.size():
				var item: Dictionary = duel.heats[i]
				_line(container, "     %s %d  ·  %s  ·  %s  ·  %.3f s" % [_tr("SPRINT_HEAT"), i + 1,
					tournament.entrants[item.winner].name, _tr("SPRINT_METHOD_" + String(item.method).to_upper()), item.seconds])

static func _name(rider: Dictionary) -> String:
	return "%s (%s)" % [rider.name, _tr("COUNTRY_" + String(rider.country).to_upper())] if TranslationServer.translate("COUNTRY_" + String(rider.country).to_upper()) != "COUNTRY_" + String(rider.country).to_upper() else String(rider.name)

static func _line(container: Node, value: String, heading: bool = false) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 22 if heading else 17)
	if heading: label.add_theme_color_override("font_color", Style.BLUE)
	container.add_child(label)

static func _tr(key: String) -> String:
	return TranslationServer.translate(key)
