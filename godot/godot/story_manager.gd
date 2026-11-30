extends Node
# StoryManager (autoload). One place for: chapters + objectives, save/restart, bilingual
# (hi/en) dialogue with typewriter, skippable cutscenes, and the story UI layer.
# Everything is data driven from res://data/story.json (chapters, cutscenes, lines).
# To add a chapter: add an entry to "chapters". To add a cutscene: add to "cutscenes"
# with steps {focus, dist, height, angle, line, fx}. To add a line: add to "lines" with hi + en.
#
# Node hierarchy this script builds by itself (nothing to hook up by hand):
#   StoryManager (Node, autoload)
#   └─ UI (CanvasLayer, layer 20)
#      ├─ Flash (ColorRect, lightning/glow)       ├─ BarTop / BarBottom (cinematic bars)
#      ├─ Tap (Control, tap to advance)            ├─ Panel (speaker + typewriter text)
#      ├─ Banner (chapter title)                   ├─ Skip / Lang / Sound buttons
#      └─ EndPanel (Free Roam / Naya Safar)
# The game (main.gd) only: registers landmarks, reacts to signals, and reads cam_pos/cam_target
# while cutscene_active is true.

signal chapter_started(id: int, resumed: bool)
signal objective_updated(text: String)
signal cutscene_started(id: String)
signal cutscene_finished(id: String)
signal chapter_completed(id: int)
signal language_changed(lang: String)
signal fx(name: String)
signal restart_requested

const SAVE := "user://story.json"
var data: Dictionary = {}
var lang := "hi"
var chapter := 0
var counter := 0
var flags: Dictionary = {}
var landmarks: Dictionary = {}
var focus_resolver: Callable
var gameplay_cam_pos := Vector3.ZERO
var gameplay_cam_target := Vector3.ZERO

# cutscene state
var cutscene_active := false
var cam_pos := Vector3.ZERO
var cam_target := Vector3.ZERO
var storm := false
var _cs_id := ""
var _steps: Array = []
var _si := 0
var _step_t := 0.0
var _line_total := 0.0
var _typed := 0.0
var _text_len := 0
var _line_id := ""
var _auto_t := 0.0
var _pending_done: Callable
var _flash := 0.0
var _flash_col := Color(1, 1, 1)
var _storm_t := 3.0
var _banner_t := 0.0
var _font: Font

var ui: CanvasLayer
var bar_t: ColorRect
var bar_b: ColorRect
var flash_r: ColorRect
var tap: Control
var panel: PanelContainer
var who_l: Label
var txt_l: Label
var skip_b: Button
var lang_b: Button
var snd_b: Button
var banner_l: Label
var end_p: PanelContainer

func _ready() -> void:
	var f := FileAccess.open("res://data/story.json", FileAccess.READ)
	if f != null:
		var j = JSON.parse_string(f.get_as_text())
		if j is Dictionary:
			data = j
	if ResourceLoader.exists("res://assets/fonts/dev.ttf"):
		var ff := FontFile.new()
		ff.data = FileAccess.get_file_as_bytes("res://assets/fonts/dev.ttf")
		_font = ff
		var fb: Array = ThemeDB.fallback_font.fallbacks.duplicate()
		fb.append(ff)
		ThemeDB.fallback_font.fallbacks = fb
	load_game()
	_build_ui()

# ---------- helpers ----------
func tr_(d: Variant) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d)

func chapter_def(id: int) -> Dictionary:
	for c in data.get("chapters", []):
		if int(c.id) == id:
			return c
	return {}

func chapter_title() -> String:
	return tr_(chapter_def(chapter).get("title", ""))

func objective_text() -> String:
	var c := chapter_def(chapter)
	if c.is_empty():
		return ""
	var need: int = int(c.get("need", 1))
	var s := tr_(c.get("objective", ""))
	if need > 1:
		s += "  %d/%d" % [counter, need]
	return s

func place_name(k: String) -> String:
	return tr_(data.get("places", {}).get(k, k))

func busy() -> bool:
	return cutscene_active

func over_ui(p: Vector2) -> bool:
	for b in [lang_b, snd_b, skip_b]:
		if b != null and b.is_visible_in_tree() and b.get_global_rect().has_point(p):
			return true
	if end_p != null and end_p.visible:
		return true
	return false

func has_flag(k: String) -> bool:
	return flags.get(k, false)

func set_flag(k: String, v := true) -> void:
	flags[k] = v
	save_game()

# ---------- chapters ----------
func start_game() -> void:
	# Called once by main after the world is built. Resumes the saved chapter or begins Adhyay 1.
	if chapter <= 0:
		start_chapter(1)
	else:
		start_chapter(chapter, true, counter)

func start_chapter(id: int, resumed := false, keep_counter := 0) -> void:
	chapter = id
	counter = keep_counter
	save_game()
	chapter_started.emit(id, resumed)
	objective_updated.emit(objective_text())
	if not resumed:
		_banner_t = 3.5
		banner_l.text = chapter_title()

func add_progress(n := 1) -> void:
	var need: int = int(chapter_def(chapter).get("need", 1))
	counter = min(need, counter + n)
	save_game()
	objective_updated.emit(objective_text())
	if counter >= need:
		complete_chapter()

func complete_chapter() -> void:
	chapter_completed.emit(chapter)

# ---------- save ----------
func save_game() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"chapter": chapter, "counter": counter, "flags": flags, "lang": lang,
			"vol": VoiceManager.vol if has_node("/root/VoiceManager") else {}, "muted": VoiceManager.muted if has_node("/root/VoiceManager") else false}))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var f := FileAccess.open(SAVE, FileAccess.READ)
	var j = JSON.parse_string(f.get_as_text())
	if j is Dictionary:
		chapter = int(j.get("chapter", 0))
		counter = int(j.get("counter", 0))
		flags = j.get("flags", {})
		lang = str(j.get("lang", "hi"))
		if has_node("/root/VoiceManager"):
			VoiceManager.muted = bool(j.get("muted", false))

func new_journey() -> void:
	chapter = 0
	counter = 0
	flags = {}
	save_game()
	restart_requested.emit()

# ---------- language ----------
func set_language(l: String) -> void:
	lang = l
	lang_b.text = "EN" if lang == "hi" else "हिं"
	save_game()
	language_changed.emit(lang)
	objective_updated.emit(objective_text())
	if cutscene_active:
		_show_line(_line_id, false)

# ---------- cutscenes ----------
func play_cutscene(id: String, done := Callable()) -> void:
	var cs: Dictionary = data.get("cutscenes", {}).get(id, {})
	if cs.is_empty() or cutscene_active:
		if done.is_valid():
			done.call()
		return
	_cs_id = id
	_steps = cs.steps
	_si = 0
	_pending_done = done
	cutscene_active = true
	cam_pos = gameplay_cam_pos
	cam_target = gameplay_cam_target
	bar_t.visible = true
	bar_b.visible = true
	tap.visible = true
	skip_b.visible = true
	cutscene_started.emit(id)
	_begin_step()

func _focus_point(name: String) -> Vector3:
	if focus_resolver.is_valid():
		var v = focus_resolver.call(name)
		if v is Vector3:
			return v
	return landmarks.get(name, Vector3.ZERO)

func _begin_step() -> void:
	var st: Dictionary = _steps[_si]
	_step_t = 0.0
	var fxn := str(st.get("fx", ""))
	if fxn != "":
		_do_fx(fxn)
	_show_line(str(st.get("line", "")), true)

func _show_line(id: String, start_voice: bool) -> void:
	_line_id = id
	var ln: Dictionary = data.get("lines", {}).get(id, {})
	who_l.text = tr_(ln.get("who", ""))
	var s := tr_(ln)
	txt_l.text = s
	_text_len = s.length()
	if start_voice:
		_typed = 0.0
		_line_total = VoiceManager.play_line(id, lang, _text_len)
		_auto_t = 0.0
	else:
		_typed = _text_len
	panel.visible = true

func _do_fx(n: String) -> void:
	if n == "storm":
		storm = true
	elif n == "clear":
		storm = false
	elif n == "lightning":
		_flash = 1.0
		_flash_col = Color(0.85, 0.9, 1.0)
		VoiceManager.sfx("thunder")
	elif n == "glow":
		_flash = 0.8
		_flash_col = Color(1.0, 0.85, 0.4)
		VoiceManager.sfx("chime")
	fx.emit(n)

func _advance() -> void:
	if not cutscene_active:
		return
	if _typed < _text_len:
		_typed = _text_len
		return
	_si += 1
	if _si >= _steps.size():
		_finish()
	else:
		_begin_step()

func skip() -> void:
	if cutscene_active:
		# run remaining fx so state (storm on/off) stays consistent, then end
		for i in range(_si + 1, _steps.size()):
			var fxn := str(_steps[i].get("fx", ""))
			if fxn in ["storm", "clear"]:
				_do_fx(fxn)
		_finish()

func _finish() -> void:
	cutscene_active = false
	VoiceManager.stop_voice()
	panel.visible = false
	bar_t.visible = false
	bar_b.visible = false
	tap.visible = false
	skip_b.visible = false
	var id := _cs_id
	var cb := _pending_done
	_pending_done = Callable()
	cutscene_finished.emit(id)
	if cb.is_valid():
		cb.call()

# ---------- ending choice ----------
func show_end_choice() -> void:
	end_p.visible = true

# ---------- per frame ----------
func _process(dt: float) -> void:
	if cutscene_active:
		_step_t += dt
		var st: Dictionary = _steps[_si]
		var fp := _focus_point(str(st.get("focus", "hero")))
		var a: float = float(st.get("angle", 0.0)) + _step_t * 0.12
		var d: float = float(st.get("dist", 15.0))
		var tpos := fp + Vector3(sin(a) * d, float(st.get("height", 6.0)), cos(a) * d)
		cam_pos = cam_pos.lerp(tpos, min(1.0, dt * 1.6))
		cam_target = cam_target.lerp(fp + Vector3(0, 2.5, 0), min(1.0, dt * 2.5))
		if _typed < _text_len:
			_typed = min(float(_text_len), _typed + dt * 34.0)
		else:
			_auto_t += dt
			if _auto_t > max(0.0, _line_total - _text_len / 34.0) + 1.0:
				_advance()
				if not cutscene_active:
					return
		txt_l.visible_characters = int(_typed)
	if storm:
		_storm_t -= dt
		if _storm_t <= 0.0:
			_storm_t = randf_range(3.0, 8.0)
			_flash = 0.7
			_flash_col = Color(0.85, 0.9, 1.0)
			VoiceManager.sfx("thunder")
	_flash = max(0.0, _flash - dt * 2.2)
	flash_r.color = Color(_flash_col.r, _flash_col.g, _flash_col.b, _flash * 0.5)
	if _banner_t > 0.0:
		_banner_t -= dt
		banner_l.modulate.a = clamp(_banner_t, 0.0, 1.0)
		banner_l.visible = _banner_t > 0.0 and not cutscene_active

# ---------- UI build ----------
func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 20
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _font != null:
		root.theme = Theme.new()
		root.theme.default_font = _font
	ui.add_child(root)
	flash_r = ColorRect.new()
	flash_r.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_r.color = Color(1, 1, 1, 0)
	root.add_child(flash_r)
	bar_t = ColorRect.new()
	bar_t.color = Color(0, 0, 0, 0.92)
	bar_t.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar_t.custom_minimum_size = Vector2(0, 56)
	bar_t.size = Vector2(0, 56)
	bar_t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_t.visible = false
	root.add_child(bar_t)
	bar_b = ColorRect.new()
	bar_b.color = Color(0, 0, 0, 0.92)
	bar_b.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_b.custom_minimum_size = Vector2(0, 40)
	bar_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_b.visible = false
	root.add_child(bar_b)
	tap = Control.new()
	tap.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap.mouse_filter = Control.MOUSE_FILTER_STOP
	tap.visible = false
	tap.gui_input.connect(_tap_input)
	root.add_child(tap)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.anchor_top = 1.0
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = -170
	panel.offset_bottom = -48
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.08, 0.82)
	sb.border_color = Color(1, 0.8, 0.45, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	panel.visible = false
	root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)
	who_l = Label.new()
	who_l.add_theme_font_size_override("font_size", 20)
	who_l.add_theme_color_override("font_color", Color(1, 0.8, 0.4))
	who_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(who_l)
	txt_l = Label.new()
	txt_l.add_theme_font_size_override("font_size", 24)
	txt_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt_l.custom_minimum_size = Vector2(700, 0)
	txt_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(txt_l)
	banner_l = Label.new()
	banner_l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_l.anchor_left = 0.0
	banner_l.anchor_right = 1.0
	banner_l.offset_top = 110
	banner_l.offset_bottom = 170
	banner_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_l.add_theme_font_size_override("font_size", 38)
	banner_l.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	banner_l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	banner_l.add_theme_constant_override("outline_size", 8)
	banner_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_l.visible = false
	root.add_child(banner_l)
	skip_b = _mkbtn(root, "SKIP >>", 110, 40)
	skip_b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip_b.offset_left = -130
	skip_b.offset_right = -20
	skip_b.offset_top = 8
	skip_b.offset_bottom = 48
	skip_b.visible = false
	skip_b.pressed.connect(skip)
	lang_b = _mkbtn(root, "EN" if lang == "hi" else "हिं", 64, 36)
	lang_b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lang_b.offset_left = -230
	lang_b.offset_right = -166
	lang_b.offset_top = 66
	lang_b.offset_bottom = 102
	lang_b.pressed.connect(func(): set_language("en" if lang == "hi" else "hi"))
	snd_b = _mkbtn(root, "SOUND", 84, 36)
	snd_b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	snd_b.offset_left = -158
	snd_b.offset_right = -74
	snd_b.offset_top = 66
	snd_b.offset_bottom = 102
	snd_b.pressed.connect(_toggle_sound)
	end_p = PanelContainer.new()
	end_p.set_anchors_preset(Control.PRESET_CENTER)
	end_p.offset_left = -220
	end_p.offset_right = 220
	end_p.offset_top = -90
	end_p.offset_bottom = 90
	end_p.visible = false
	end_p.add_theme_stylebox_override("panel", sb)
	root.add_child(end_p)
	var ev := VBoxContainer.new()
	end_p.add_child(ev)
	var et := Label.new()
	et.text = "YUGANT VIJAY"
	et.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	et.add_theme_font_size_override("font_size", 32)
	et.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	ev.add_child(et)
	var b1 := Button.new()
	b1.text = "Free Roam"
	b1.custom_minimum_size = Vector2(0, 48)
	b1.pressed.connect(func(): end_p.visible = false)
	ev.add_child(b1)
	var b2 := Button.new()
	b2.text = "Naya Safar"
	b2.custom_minimum_size = Vector2(0, 48)
	b2.pressed.connect(func(): end_p.visible = false; new_journey())
	ev.add_child(b2)

func _mkbtn(root: Control, t: String, w: float, h: float) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 16)
	root.add_child(b)
	return b

func _toggle_sound() -> void:
	VoiceManager.set_muted(not VoiceManager.muted)
	snd_b.text = "MUTED" if VoiceManager.muted else "SOUND"
	save_game()

func _tap_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		_advance()
