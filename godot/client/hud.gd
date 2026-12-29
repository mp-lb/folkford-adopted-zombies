class_name Hud
extends CanvasLayer

signal deploy
var stats := Label.new()
var note := Label.new()
var word := Label.new()
var _word_t := 0.0
var _press := ColorRect.new()
var menu := Control.new()
const REVEAL := 0.9  # seconds from black to the full picture
var _curtain := ColorRect.new()  # black in front of the world until its light is ready
var _dark := 1.0
var _title := Label.new()
var _body := Label.new()
var _goal := Label.new()
var _mark := Control.new()  # where the objective is
var _far := Label.new()
var _voice := Label.new()
var _voice_t := 0.0
var _prompt := Label.new()
var _bar := ColorRect.new()
var _shop := VBoxContainer.new()
var _kit: Kit

func _ready() -> void:
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/pressure.gdshader")
	_press.material = pm; _press.visible = false
	_press.set_anchors_preset(Control.PRESET_FULL_RECT)
	_press.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_press)
	var lens := ColorRect.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/lens.gdshader")
	lens.material = m
	lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lens)
	for l: Label in [stats, note]:
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		l.add_theme_constant_override("outline_size", 5)
		add_child(l)
	word.add_theme_font_size_override("font_size", 19)
	word.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	word.add_theme_constant_override("outline_size", 6)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	word.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	word.grow_horizontal = Control.GROW_DIRECTION_BOTH; word.grow_vertical = Control.GROW_DIRECTION_BEGIN
	word.offset_bottom = -70
	add_child(word)
	for d in [[_goal, 20, Color(0.95, 0.93, 0.88)], [_voice, 18, Color(0.66, 0.86, 1.0)], [_prompt, 18, Color(0.95, 0.93, 0.88)], [_far, 14, Color(0.95, 0.62, 0.25)]]:
		var l: Label = d[0]
		l.add_theme_font_size_override("font_size", d[1]); l.add_theme_color_override("font_color", d[2])
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75)); l.add_theme_constant_override("outline_size", 6)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal.set_anchors_preset(Control.PRESET_CENTER_TOP); _goal.offset_top = 36; add_child(_goal)
	_voice.set_anchors_preset(Control.PRESET_CENTER_TOP); _voice.offset_top = 84; add_child(_voice)
	_prompt.set_anchors_preset(Control.PRESET_CENTER); _prompt.offset_top = 170; add_child(_prompt)
	_bar.color = Color(0.95, 0.62, 0.25); _bar.set_anchors_preset(Control.PRESET_CENTER); _bar.offset_top = 202; _bar.offset_bottom = 206; _bar.visible = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_bar)
	var dia := ColorRect.new()
	dia.color = Color(0.95, 0.62, 0.25); dia.size = Vector2(9, 9); dia.pivot_offset = Vector2(4.5, 4.5); dia.position = Vector2(-4.5, -4.5); dia.rotation = PI / 4
	dia.mouse_filter = Control.MOUSE_FILTER_IGNORE; _mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.add_child(dia); _mark.add_child(_far); _far.position = Vector2(-30, 10); _far.custom_minimum_size.x = 60; _mark.visible = false; add_child(_mark)
	stats.position = Vector2(16, 12)
	stats.visible = false
	note.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	note.offset_left = 16; note.offset_top = -36
	_curtain.color = Color.BLACK; _curtain.set_anchors_preset(Control.PRESET_FULL_RECT); _curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_curtain)  # behind the menu, which can be read and clicked meanwhile
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(menu)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.035, 0.04, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.offset_left = 72; box.offset_top = -110
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(box)
	_title.add_theme_font_size_override("font_size", 44)
	_body.add_theme_font_size_override("font_size", 18)
	_body.add_theme_color_override("font_color", Color(0.80, 0.82, 0.82))
	box.add_child(_title); box.add_child(_body)
	_shop.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_shop.offset_left = -470; _shop.offset_right = -72; _shop.offset_top = -190
	_shop.mouse_filter = Control.MOUSE_FILTER_IGNORE; _shop.add_theme_constant_override("separation", 8); _shop.visible = false
	menu.add_child(_shop)
	menu.gui_input.connect(func(e: InputEvent): if e is InputEventMouseButton and e.pressed and e.button_index <= MOUSE_BUTTON_RIGHT: deploy.emit())

## All from 0 to 1: lasting wounds, the shock of a fresh hit, and suppression.
func wounds(hurt: float, pain: float, pressure: float) -> void:
	_press.visible = hurt + pain + pressure > 0.02
	var m: ShaderMaterial = _press.material
	m.set_shader_parameter("hurt", clampf(hurt, 0.0, 1.0)); m.set_shader_parameter("pain", pain); m.set_shader_parameter("pressure", pressure)

## Black at once, for a world that is about to be built.
func cover() -> void: _dark = 1.0; _curtain.modulate.a = 1.0; _curtain.visible = true

## Call every frame. The world fades in once it is lit. A long frame counts as a short one, so that loading cannot skip the fade.
func reveal(lit: bool, dt: float) -> void:
	if not lit or _dark <= 0.0: return
	_dark = maxf(_dark - minf(dt, 1.0 / 30.0) / REVEAL, 0.0)
	_curtain.modulate.a = smoothstep(0.0, 1.0, _dark); _curtain.visible = _dark > 0.0

func show_menu(title: String, body: String) -> void:
	_title.text = title; _body.text = body; menu.visible = true; _shop.visible = false

## The list of things supply points buy. Left click takes one, right click puts it back.
func shop(kit: Kit) -> void:
	_kit = kit; _shop.visible = true
	for c in _shop.get_children(): _shop.remove_child(c); c.queue_free()
	var head := Label.new()
	head.add_theme_font_size_override("font_size", 22); head.text = "Supply points: %d" % kit.points
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE; _shop.add_child(head)
	for i in Kit.ITEMS:
		var b := Button.new()
		var n := kit.count(i.id)
		var most: int = i.get("most", 1)
		b.text = "%s%s   %d\n%s" % [i.name, "" if n == 0 else "   taken" if most == 1 else "   taken x%d" % n, i.cost, i.note]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size.y = 54
		b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
		b.add_theme_font_size_override("font_size", 15)
		b.modulate = Color(1.0, 0.78, 0.5) if n else Color.WHITE if kit.room(i) else Color(1, 1, 1, 0.45)
		# A single item is a switch. Dressings count up, and a right click puts one back.
		b.gui_input.connect(func(e: InputEvent):
			if e is not InputEventMouseButton or not e.pressed or e.button_index > 2: return
			b.accept_event()
			if e.button_index == MOUSE_BUTTON_RIGHT or (most == 1 and kit.count(i.id)): kit.sell(i.id)
			else: kit.buy(i.id)
			shop.call_deferred(kit))
		_shop.add_child(b)
	var foot := Label.new()
	foot.add_theme_font_size_override("font_size", 14); foot.modulate.a = 0.7
	foot.text = "Click to take. Right click to put back.\nObjectives and junction boxes earn more."
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE; _shop.add_child(foot)

func goal(text: String, alpha: float) -> void: _goal.text = text; _goal.modulate.a = alpha

## Points at a place, sliding along the edge of the screen when it is out of view.
func mark(cam: Camera3D, at: Vector3, alpha: float) -> void:
	_mark.visible = alpha > 0.01
	if not _mark.visible: return
	_mark.modulate.a = alpha
	var size := cam.get_viewport().get_visible_rect().size
	var v := cam.global_transform.affine_inverse() * at
	var p := cam.unproject_position(at)
	if v.z > -0.1: p = Vector2(size.x if v.x > 0.0 else 0.0, size.y * 0.5)
	_mark.position = p.clamp(Vector2(60, 60), size - Vector2(60, 90))
	_far.text = "%d m" % roundi(cam.global_position.distance_to(at))

## The network's voice, as a caption.
func voice(text: String) -> void: _voice.text = text; _voice_t = 2.5 + text.length() * 0.055

func prompt(text: String, done := 0.0) -> void:
	_prompt.text = text
	_bar.visible = done > 0.0; _bar.offset_left = -90; _bar.offset_right = -90 + 180 * clampf(done, 0.0, 1.0)

## A few words that fade by themselves, for things the player's hands would know.
func say(text: String) -> void: word.text = text; _word_t = 2.4

func _process(dt: float) -> void:
	_word_t = maxf(_word_t - dt, 0.0); _voice_t = maxf(_voice_t - dt, 0.0) if not menu.visible else _voice_t
	_voice.modulate.a = clampf(_voice_t * 2.0, 0.0, 1.0)
	word.modulate.a = clampf(_word_t * 2.0, 0.0, 1.0)
