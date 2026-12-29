extends CanvasLayer
## Schermvullend tussenfilmpje van EuroMax: logo-swirl, de linker presentator (of de reporter in de mixed zone) met één of
## meer zinnen, logo-swirl. Wisselt de spreker, dan zit er weer een swirl tussen.
##   play(game, zinnen, klaar, overslaan, van_zwart, sprekers)   false als er geen studio kan zijn (headless, eenvoudige graphics)
##   skip()                                 de Overslaan-knop, of A/B op de controller
##   abort()                                stopt zonder iets op te starten
const PresenterSet := preload("res://euromax/presenters/presenter_set.gd")
const Studio := preload("res://euromax/euromax_studio.gd")
const Style := preload("res://menu_theme.gd")
const FRAME_INTERVAL := 1.0 / 30.0
const PAUSE_S := 0.35

var game: Node3D
var running := false
var speaking := false
var done := Callable()
var skipped := Callable()
var presenters: PresenterSet
var feed: TextureRect
var studio: Studio
var skip_button: Button
var story: Tween
var credit := 0.0
var had_3d_disabled := false

func _init() -> void:
	name = "EuroMaxFilm"
	layer = 21

static func possible(owner_game: Node3D) -> bool:
	return DisplayServer.get_name() != "headless" and owner_game.arena != null and not owner_game.arena.simple_infield

static func seconds_for(line: String) -> float:
	return clampf(float(line.split(" ", false).size()) / 2.6 + 0.9, 2.8, 16.0)

## `from_black`: begin meteen op zwart, bijvoorbeeld na een herhaling. `on_skip` leeg: overslaan doet hetzelfde als klaar.
## `speakers`: per zin 0 (linker presentator), 1 (rechter) of PresenterSet.REPORTER; wat ontbreekt is de linker.
## `cuts`: zinnen waarbij het beeld rechtstreeks van spreker wisselt, zonder logo-swirl (een gesprekje).
func play(owner_game: Node3D, lines: Array[String], on_done: Callable, on_skip := Callable(), from_black := false, speakers: Array = [], cuts: Array = []) -> bool:
	if running or lines.is_empty() or not possible(owner_game): return false
	_clear()
	game = owner_game
	running = true
	done = on_done
	skipped = on_skip
	_build()
	var window: Vector2i = game.get_window().size
	var width := clampi(window.x, 1280, 1920)
	presenters = PresenterSet.new()
	add_child(presenters)
	presenters.build(Vector2i(width, width * 9 / 16), game.get_viewport().msaa_3d)
	had_3d_disabled = game.get_viewport().disable_3d
	story = create_tween()
	if from_black: studio.set_black(1.0)
	else: story.tween_method(studio.set_black, 0.0, 1.0, 0.12)
	story.tween_method(studio.set_amount, 0.0, 1.0, 0.5)
	story.tween_interval(0.25)
	for i in range(lines.size()):
		var speaker: int = speakers[i] if i < speakers.size() else 0
		var change: bool = i > 0 and speaker != (speakers[i - 1] if i - 1 < speakers.size() else 0) and i not in cuts
		if change:
			story.tween_callback(_hush)
			story.tween_method(studio.set_black, 0.0, 1.0, 0.12)
			story.tween_method(studio.set_amount, 0.0, 1.0, 0.5)
			story.tween_interval(0.2)
		story.tween_callback(_say.bind(lines[i], i == 0, speaker, i == 0 or change))
		if i == 0 or change: _veil_out(story)
		var ends: bool = i == lines.size() - 1 or (i + 1 not in cuts and (speakers[i + 1] if i + 1 < speakers.size() else 0) != speaker)
		story.tween_interval(seconds_for(lines[i]) + (0.0 if ends else PAUSE_S))
	story.tween_callback(_hush)
	story.tween_method(studio.set_black, 0.0, 1.0, 0.12)
	story.tween_method(studio.set_amount, 0.0, 1.0, 0.5)
	story.tween_interval(0.2)
	story.tween_callback(_finish.bind(false))
	return true

func _build() -> void:
	var root := Control.new()
	root.name = "Film"
	# Klikken gaan niet door naar het scherm eronder.
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feed = TextureRect.new()
	feed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	feed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.visible = false
	root.add_child(feed)
	feed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	studio = Studio.new()
	root.add_child(studio)
	studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skip_button = Button.new()
	skip_button.theme = Style.create()
	skip_button.text = "SPRINT_SKIP"
	root.add_child(skip_button)
	skip_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	skip_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	skip_button.offset_right = -24
	skip_button.offset_bottom = -10
	skip_button.pressed.connect(skip)
	skip_button.grab_focus.call_deferred()

func _veil_out(tween: Tween) -> void:
	tween.tween_method(studio.set_amount, 1.0, 0.0, 0.5)
	tween.parallel().tween_method(studio.set_black, 1.0, 0.0, 0.4).set_delay(0.15)

func _say(line: String, first: bool, speaker: int, opening: bool) -> void:
	speaking = true
	credit = 0.0
	if first:
		feed.texture = presenters.texture()
		feed.show()
		game.get_viewport().disable_3d = true
	studio.show_studio(line, speaker == PresenterSet.REPORTER)
	presenters.direct(line, seconds_for(line) + (0.35 if opening else 0.0), speaker, opening)

func _hush() -> void:
	if is_instance_valid(presenters): presenters.silence()

func _process(delta: float) -> void:
	if not running or not speaking or not is_instance_valid(presenters): return
	credit += delta
	if credit + 0.000001 < FRAME_INTERVAL: return
	var elapsed := credit
	credit = fposmod(credit + 0.000001, FRAME_INTERVAL)
	presenters.advance(elapsed - credit)

func skip() -> void:
	if running: _finish(true)

func _finish(by_player: bool) -> void:
	if not running: return
	running = false
	var action := skipped if by_player and skipped.is_valid() else done
	_clear()
	if action.is_valid(): action.call()

func abort() -> void:
	if not running: return
	running = false
	_clear()

func _clear() -> void:
	speaking = false
	if story != null and story.is_valid(): story.kill()
	story = null
	if is_instance_valid(presenters):
		presenters.stop()
		if is_instance_valid(game) and game.is_inside_tree(): game.get_viewport().disable_3d = had_3d_disabled
	presenters = null
	for child in get_children():
		remove_child(child)
		child.queue_free()
