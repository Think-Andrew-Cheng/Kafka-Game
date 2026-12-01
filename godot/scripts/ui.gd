class_name GameUI
extends CanvasLayer
## A restrained literary interface: parchment, charcoal and aged brass.
## Menus remain separate from the live procedure clock.

signal advance                 # click on the dialogue box
signal chose(i: int)
signal enter_pressed
signal drawings_closed
signal stone_closed
signal puzzle_back_pressed
signal end_stay
signal end_restart
signal resume_pressed
signal preference_changed(key: String, value: Variant)

const GLARE := Color("#fbf8f1")
const INK := Color("#1d1814")
const INK2 := Color("#5b5145")
const RUST := Color("#9a2c1b")
const RUST_LIGHT := Color("#d4b181")
const VEIL := Color(0.055, 0.065, 0.065, 0.95)
const ON_VEIL := Color("#efe7d6")
const ON_VEIL2 := Color("#b8ab94")

var root: Control
var objective: VBoxContainer
var obj_text: Label
var clock_box: VBoxContainer
var clock_label: Label
var tod_label: Label
var cross: Control
var prompt: PanelContainer
var prompt_key: Label
var prompt_text: Label
var caption: PanelContainer
var caption_label: Label
var caption_tw: Tween
var dlg: PanelContainer
var dlg_who: Label
var dlg_line: Label
var dlg_choices: VBoxContainer
var dlg_foot: Label
var title: Control
var enter_btn: Button
var pause: Control
var end: Control
var end_scroll: ScrollContainer
var end_kicker: Label
var end_title: Label
var end_body: Label
var end_list: VBoxContainer
var end_coda: Label
var end_stay_btn: Button
var end_restart_btn: Button
var drawings: Control
var draw_view: Control
var draw_rect: TextureRect
var draw_hint: Label
var draw_zoom: Label
var stone: Control
var flash_rect: ColorRect
var toggles: Label
var puzzle_host: Control
var cross_on := false
var working := false             # a repair's own view is up (the game sets this): the story's words keep out of its way
var title_stack: VBoxContainer
var title_heading: Label
var title_footer: Label
var title_masthead: Label
var title_chapter: Label
var modal: Control
var modal_card: PanelContainer
var modal_scroll: ScrollContainer
var modal_body: VBoxContainer
var modal_heading: Label
var modal_close: Button
var modal_return_focus: Control
var settings_controls := {}
var preferences := {}
var text_scale := 1.0
var last_size := Vector2.ZERO

func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_hud()
	_dialogue()
	_title()
	_pause()
	_end()
	_drawings()
	_stone()
	_modal()
	puzzle_host = Control.new(); puzzle_host.set_anchors_preset(Control.PRESET_FULL_RECT); puzzle_host.visible = false
	root.add_child(puzzle_host)
	flash_rect = ColorRect.new(); flash_rect.color = Color(0.98, 0.94, 0.86, 0.0); flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash_rect)
	_layout()

# ---------- helpers ----------

func lbl(text: String, font: String, size: int, col: Color, parent: Node = null) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", Paint.font(font))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if parent: parent.add_child(l)
	return l

func panel_style(bg: Color, top_border := Color(0, 0, 0, 0), radius := 3, pad := Vector4(20, 16, 20, 14)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x; sb.content_margin_top = pad.y; sb.content_margin_right = pad.z; sb.content_margin_bottom = pad.w
	if top_border.a > 0:
		sb.border_width_top = 2; sb.border_color = top_border
	return sb

func button(text: String, ghost := false, dark := false) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.add_theme_font_override("font", Paint.font("mono_bold"))
	b.add_theme_font_size_override("font_size", 13)
	var n := StyleBoxFlat.new(); n.set_corner_radius_all(2)
	n.content_margin_left = 22; n.content_margin_right = 22; n.content_margin_top = 14; n.content_margin_bottom = 14
	var h := n.duplicate()
	if ghost:
		n.bg_color = Color(0, 0, 0, 0); n.border_color = ON_VEIL2 if dark else INK; n.set_border_width_all(1)
		h.bg_color = INK if not dark else Color(1, 1, 1, 0.08)
		b.add_theme_color_override("font_color", ON_VEIL if dark else INK)
		b.add_theme_color_override("font_hover_color", GLARE)
	else:
		n.bg_color = GLARE if dark else INK
		h.bg_color = RUST_LIGHT if dark else RUST
		b.add_theme_color_override("font_color", INK if dark else GLARE)
		b.add_theme_color_override("font_hover_color", INK if dark else GLARE)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	var focus := StyleBoxFlat.new(); focus.bg_color = Color.TRANSPARENT
	focus.set_border_width_all(2); focus.border_color = RUST_LIGHT; focus.set_expand_margin_all(3)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", n)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b

## HUD text over the bright valley: light type with a soft dark shadow (a pale outline round dark type read as smeared)
func _shadowed(l: Label) -> void:
	var c: Color = l.get_theme_color("font_color")
	if c.is_equal_approx(INK): c = ON_VEIL
	elif c.is_equal_approx(INK2): c = ON_VEIL2
	elif c.is_equal_approx(RUST): c = RUST_LIGHT
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0.025, 0.03, 0.03, 0.95))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("shadow_outline_size", 5)

# ---------- HUD ----------

func _hud() -> void:
	objective = VBoxContainer.new()
	objective.position = Vector2(40, 34); objective.custom_minimum_size = Vector2(360, 0)
	objective.add_theme_constant_override("separation", 4)
	objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eb := lbl("YOUR NEXT STEP", "mono", 11, RUST, objective)
	obj_text = lbl("", "serif_bold", 18, INK, objective)
	obj_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	obj_text.custom_minimum_size = Vector2(360, 0)
	_shadowed(obj_text); _shadowed(eb)
	objective.visible = false
	root.add_child(objective)
	objective.draw.connect(func():
		objective.draw_style_box(panel_style(Color(0.04, 0.05, 0.05, 0.72), Color.TRANSPARENT, 2, Vector4.ZERO), Rect2(Vector2(-16, -12), objective.size + Vector2(32, 24)))
		objective.draw_line(Vector2(-16, -12), Vector2(-16, objective.size.y + 12), RUST_LIGHT, 2))
	objective.resized.connect(objective.queue_redraw)

	clock_box = VBoxContainer.new()
	clock_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock_box.position = Vector2(-340, 16); clock_box.custom_minimum_size = Vector2(320, 0)
	clock_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	clock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ce := lbl("THE PROCEDURE · TWELVE HOURS", "mono", 11, RUST, clock_box); ce.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_label = lbl("12:00:00", "mono_bold", 32, INK, clock_box); clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shadowed(clock_label); _shadowed(ce)
	clock_box.visible = false
	root.add_child(clock_box)

	tod_label = lbl("", "mono", 11, INK2, root)
	tod_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tod_label.position = Vector2(22, -34)
	_shadowed(tod_label)
	tod_label.visible = false

	cross = Control.new()
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.custom_minimum_size = Vector2(12, 12); cross.size = Vector2(12, 12); cross.position = Vector2(-6, -6)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.draw.connect(func():
		var r := 6.0 if cross_on else 4.0
		var c := RUST_LIGHT if cross_on else Color(ON_VEIL, 0.8)
		cross.draw_arc(Vector2(6, 6), r + 1.0, 0, TAU, 32, Color(GLARE, 0.6), 1.0, true)
		cross.draw_arc(Vector2(6, 6), r, 0, TAU, 32, c, 1.6, true))
	cross.visible = false
	root.add_child(cross)

	prompt = PanelContainer.new()
	prompt.add_theme_stylebox_override("panel", panel_style(VEIL, Color(0, 0, 0, 0), 3, Vector4(11, 8, 11, 8)))
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); prompt.add_child(hb)
	prompt_key = lbl("E", "mono_bold", 12, RUST_LIGHT, hb)
	prompt_text = lbl("", "mono", 13, ON_VEIL, hb)
	prompt.visible = false
	root.add_child(prompt)

	caption = PanelContainer.new()
	caption.add_theme_stylebox_override("panel", panel_style(VEIL, Color(0, 0, 0, 0), 3, Vector4(16, 10, 16, 10)))
	caption.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_label = lbl("", "serif_italic", 17, ON_VEIL, caption)
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.custom_minimum_size = Vector2(600, 0)
	caption.modulate.a = 0.0
	caption.visible = false
	root.add_child(caption)

	toggles = lbl("", "mono", 11, INK2, root)
	toggles.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	toggles.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toggles.position = Vector2(-560, -30); toggles.custom_minimum_size = Vector2(540, 0)
	_shadowed(toggles)
	toggles.visible = false

func _process(_dt: float) -> void:
	var vs := root.get_viewport_rect().size
	if vs != last_size: _layout()
	# Wrapped text changes its minimum height after container layout. Shrink again once measured.
	if dlg.visible: dlg.reset_size()
	prompt.position = Vector2((vs.x - prompt.size.x) * 0.5, vs.y * 0.5 + 22)
	# while a line is on screen the caption moves to the top edge, rather than floating mid-screen over the people
	var top_y := (objective.position.y + objective.size.y + 14.0) if objective.visible and objective.modulate.a > 0.0 else 24.0
	# (and during a repair too: its own words have the bottom of the screen)
	caption.position = Vector2((vs.x - caption.size.x) * 0.5, top_y if (dlg.visible or working) else vs.y - caption.size.y - 34.0)
	dlg.position = Vector2((vs.x - dlg.size.x) * 0.5, vs.y - dlg.size.y - 44)
	cross.position = vs * 0.5 - Vector2(6, 6)
	clock_box.position = Vector2(vs.x - 360, 34)
	toggles.position = Vector2(vs.x - 580, vs.y - 30)
	tod_label.position = Vector2(40, vs.y - 30)

func set_objective(t: String) -> void:
	obj_text.text = t
	# no orphan header: hide the whole objective when there is nothing to do
	objective.modulate.a = 0.0 if t.strip_edges() == "" else 1.0

func set_cross(on: bool) -> void:
	if on != cross_on:
		cross_on = on; cross.queue_redraw()

func show_prompt(text: String) -> void:
	if text == "":
		prompt.visible = false; return
	prompt_text.text = text; prompt.visible = true
	prompt.reset_size()

func show_caption(text: String, secs := 6.0) -> void:
	caption_label.text = text
	caption.visible = true
	caption.reset_size()
	if caption_tw: caption_tw.kill()
	caption_tw = create_tween()
	caption_tw.tween_property(caption, "modulate:a", 1.0, 0.4)
	caption_tw.tween_interval(secs)
	caption_tw.tween_property(caption, "modulate:a", 0.0, 0.7)
	caption_tw.tween_callback(func(): caption.visible = false)

func flash() -> void:
	var tw := create_tween()
	# A dip to warm white. Whoever calls this moves things about behind it 0.3 to 0.35 s later, so by then it has to
	# hide the picture: it used to reach only 0.82, and at that moment about 0.7, and people could be seen jumping
	# from one place to another through it.
	tw.tween_property(flash_rect, "color:a", 0.97, 0.28).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.42)
	tw.tween_property(flash_rect, "color:a", 0.0, 1.0).set_trans(Tween.TRANS_SINE)

# ---------- dialogue ----------

func _dialogue() -> void:
	dlg = PanelContainer.new()
	dlg.add_theme_stylebox_override("panel", panel_style(VEIL, RUST_LIGHT, 2, Vector4(28, 20, 28, 18)))
	dlg.custom_minimum_size = Vector2(800, 0)
	dlg.mouse_filter = Control.MOUSE_FILTER_STOP
	dlg.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: advance.emit())
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); dlg.add_child(vb)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dlg_who = lbl("", "mono_bold", 12, RUST_LIGHT, vb)
	dlg_line = lbl("", "serif", 23, ON_VEIL, vb)
	dlg_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_line.custom_minimum_size = Vector2(744, 58)
	dlg_line.add_theme_constant_override("line_spacing", 5)
	dlg_choices = VBoxContainer.new(); dlg_choices.add_theme_constant_override("separation", 6); vb.add_child(dlg_choices)
	dlg_foot = lbl("SPACE / E   Continue", "mono", 11, ON_VEIL2, vb)
	dlg_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dlg.visible = false
	root.add_child(dlg)

func dlg_show(who: String, name: String) -> void:
	dlg.visible = true
	dlg_who.text = name.to_upper()
	dlg_who.visible = name != ""
	var narr := who == "n"
	dlg_line.add_theme_font_override("font", Paint.font("serif_italic" if narr else "serif"))
	dlg_line.add_theme_color_override("font_color", Color("#ddd2bd") if narr else ON_VEIL)
	dlg_line.text = ""
	_clear_choices()
	dlg_foot.visible = false
	dlg.reset_size()

## remove the choice buttons now (queue_free alone leaves them in place for the rest of the frame, so the box measured
## itself with them and stayed menu-tall for the next line)
func _clear_choices() -> void:
	for c in dlg_choices.get_children():
		dlg_choices.remove_child(c); c.queue_free()
	dlg.reset_size()
	dlg.set_deferred("size", Vector2(dlg.size.x, 0))

func dlg_text(t: String) -> void:
	dlg_line.text = t

func dlg_hide() -> void:
	dlg.visible = false

func dlg_set_choices(list: Array) -> void:
	_clear_choices()
	for i in list.size():
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%d   %s" % [i + 1, list[i]]
		b.add_theme_font_override("font", Paint.font("serif"))
		b.add_theme_font_size_override("font_size", int(19 * text_scale))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_color_override("font_color", ON_VEIL)
		b.add_theme_color_override("font_hover_color", GLARE)
		var n := StyleBoxFlat.new(); n.bg_color = Color(0, 0, 0, 0); n.border_color = Color(236 / 255.0, 227 / 255.0, 209 / 255.0, 0.18); n.set_border_width_all(1); n.set_corner_radius_all(2)
		n.content_margin_left = 12; n.content_margin_right = 12; n.content_margin_top = 9; n.content_margin_bottom = 9
		var h := n.duplicate(); h.bg_color = Color(RUST_LIGHT, 0.12); h.border_color = RUST_LIGHT
		b.add_theme_stylebox_override("normal", n); b.add_theme_stylebox_override("hover", h); b.add_theme_stylebox_override("pressed", h); b.add_theme_stylebox_override("focus", h)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		b.pressed.connect(func(): chose.emit(idx))
		dlg_choices.add_child(b)
	dlg.reset_size()
	if not list.is_empty(): focus_story_control.call_deferred(dlg_choices.get_child(0))

func dlg_foot_show() -> void:
	dlg_foot.visible = true

# ---------- title ----------

const CREDITS := "Characters and animations: Microsoft Rocketbox Avatar Library, © Microsoft Corporation, MIT License.\nHeads: Epic Games MetaHuman.\nClothing, via Sketchfab, adapted: \"Long Tunic Police Uniform\" by Mathew Randall (CC BY-SA 4.0); \"Linen shirt - Scan - low poly\" by Tijerín Art Studio (CC BY 4.0); \"a set of Victorian clothes\" by deymar (CC BY 4.0).\nThe Officer's voice: generated with Kokoro (Apache 2.0).\nField recordings: the SSE Library at the Internet Archive (CC0); Radio Aporee recordists Piotrek Zyla and zizhengliu (public domain); DavidDelon via Wikimedia Commons (public domain); footsteps by Kenney and by Fantozzi on OpenGameArt (CC0).\nSand, rock, plaster, tile and plank textures, scanned boulders and cliffs, props and the desert sky: Poly Haven (CC0).\nBuilt with Godot Engine."

## A live landscape, a compact masthead, and a clear first action.
func _title() -> void:
	title = Control.new(); title.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(title)
	var bg := TextureRect.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, 0.35, 0.68, 1.0])
	g.colors = PackedColorArray([Color(0.035, 0.045, 0.045, 0.97), Color(0.035, 0.045, 0.045, 0.88), Color(0.035, 0.045, 0.045, 0.35), Color(0.035, 0.045, 0.045, 0.12)])
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.width = 512; gt.height = 4
	gt.fill_from = Vector2.ZERO; gt.fill_to = Vector2.RIGHT
	bg.texture = gt; bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; title.add_child(bg)
	title_masthead = lbl("THE APPARATUS     /     AN INTERACTIVE ADAPTATION", "mono", 11, ON_VEIL2, title)
	title_chapter = lbl("A VISIT TO THE COLONY\nAFTER FRANZ KAFKA", "mono", 11, ON_VEIL2, title)
	title_chapter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_chapter.add_theme_constant_override("line_spacing", 6)
	title_stack = VBoxContainer.new(); title_stack.add_theme_constant_override("separation", 16); title.add_child(title_stack)
	lbl("FRANZ KAFKA  /  1914", "mono", 12, RUST_LIGHT, title_stack)
	title_heading = lbl("In the\nPenal Colony", "display", 90, ON_VEIL, title_stack)
	title_heading.add_theme_constant_override("line_spacing", -14)
	_rule(title_stack)
	var deck := lbl("A visitor. An officer. A machine.\nAnd a judgment that cannot remain unspoken.", "serif_italic", 19, ON_VEIL2, title_stack)
	deck.add_theme_constant_override("line_spacing", 5)
	var gap := Control.new(); gap.custom_minimum_size.y = 10; title_stack.add_child(gap)
	enter_btn = _menu_button("Preparing the valley…", title_stack)
	enter_btn.disabled = true
	enter_btn.pressed.connect(func(): enter_pressed.emit())
	var links := HBoxContainer.new(); links.add_theme_constant_override("separation", 10); title_stack.add_child(links)
	for entry in [["Settings", "settings"], ["How to play", "guide"], ["Credits", "credits"]]:
		var b := button(entry[0], true, true); b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func(): open_menu(entry[1])); links.add_child(b)
	title_footer = lbl("TAKE YOUR TIME. LOOK CLOSELY.\nOnce the procedure begins, its clock never stops.", "mono", 11, ON_VEIL2, title)
	title_footer.add_theme_constant_override("line_spacing", 7)

func _rule(parent: Node) -> void:
	var rule := ColorRect.new(); rule.color = Color(RUST_LIGHT, 0.65)
	rule.custom_minimum_size = Vector2(72, 1); rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE; parent.add_child(rule)

func _menu_button(text: String, parent: Node) -> Button:
	var b := button(text, true, true); b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", Paint.font("serif")); b.add_theme_font_size_override("font_size", 24)
	b.custom_minimum_size.y = 58
	var normal := panel_style(Color(0.83, 0.69, 0.5, 0.08), Color.TRANSPARENT, 2, Vector4(20, 12, 20, 12))
	normal.set_border_width_all(1); normal.border_color = Color(RUST_LIGHT, 0.45)
	var hover := normal.duplicate() as StyleBoxFlat; hover.bg_color = Color(RUST_LIGHT, 0.17); hover.border_color = RUST_LIGHT
	b.add_theme_stylebox_override("normal", normal); b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_disabled_color", ON_VEIL2)
	parent.add_child(b)
	return b

func _layout() -> void:
	if not title_stack: return
	var vs := root.get_viewport_rect().size; last_size = vs
	var compact := vs.y < 780 or vs.x < 1100
	var margin := 36.0 if compact else 72.0
	var width := clampf(vs.x * 0.42, 430.0, 640.0)
	title_stack.position = Vector2(margin, maxf(78.0, vs.y * (0.15 if compact else 0.18)))
	title_stack.custom_minimum_size.x = width; title_stack.size.x = width
	title_stack.add_theme_constant_override("separation", 10 if compact else 16)
	title_heading.add_theme_font_size_override("font_size", 58 if compact else 90)
	title_stack.reset_size(); title_stack.size = Vector2(width, 0)
	title_masthead.position = Vector2(margin, 32)
	title_chapter.position = Vector2(vs.x - 320 - margin, 30); title_chapter.size.x = 320
	title_chapter.visible = vs.x >= 1100
	title_footer.position = Vector2(margin, vs.y - 66)
	var dw := minf(920.0, vs.x - 80)
	dlg.custom_minimum_size.x = dw; dlg.size.x = dw
	dlg_line.custom_minimum_size.x = dw - 56
	caption_label.custom_minimum_size.x = minf(660, vs.x - 112)
	if modal_card:
		var mw := minf(720, vs.x - 64)
		modal_card.custom_minimum_size = Vector2(mw, 0); modal_card.size.x = mw
		modal_scroll.custom_minimum_size = Vector2(mw - 64, minf(440, vs.y - 270))
		modal_scroll.size.x = mw - 64
	if end_scroll:
		end_scroll.custom_minimum_size = Vector2(minf(720, vs.x - 64), minf(730, vs.y - 96))
	if draw_view:
		draw_view.custom_minimum_size = Vector2(minf(1100, vs.x - 64), minf(700, vs.y - 170))
		draw_hint.custom_minimum_size.x = minf(1000, vs.x - 64)

# Timers can reveal dialogue while settings are open; keep focus on the top sheet.
func focus_story_control(control: Control) -> void:
	if not modal.visible and not pause.visible and is_instance_valid(control) and control.is_visible_in_tree():
		control.grab_focus()

func title_ready() -> void:
	enter_btn.text = "Enter the valley     →"; enter_btn.disabled = false
	if title.visible and not modal.visible: focus_story_control.call_deferred(enter_btn)

# ---------- pause, end ----------

func _pause() -> void:
	pause = ColorRect.new(); pause.color = Color(0.025, 0.035, 0.035, 0.88); pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); pause.add_child(cc)
	var vb := VBoxContainer.new(); vb.custom_minimum_size.x = 430; vb.add_theme_constant_override("separation", 16); cc.add_child(vb)
	lbl("IN THE PENAL COLONY", "mono", 12, RUST_LIGHT, vb)
	lbl("A moment apart", "display", 54, ON_VEIL, vb)
	_rule(vb)
	var note := lbl("The world continues while you are away.\nOnce begun, the procedure clock keeps running.", "serif", 17, ON_VEIL2, vb)
	note.add_theme_constant_override("line_spacing", 5)
	var resume := _menu_button("Return to the valley     →", vb)
	resume.pressed.connect(func(): resume_pressed.emit())
	var options := button("Settings", true, true); vb.add_child(options); options.pressed.connect(func(): open_menu("settings"))
	var guide := button("How to play", true, true); vb.add_child(guide); guide.pressed.connect(func(): open_menu("guide"))
	lbl("ESC   Return", "mono", 11, ON_VEIL2, vb)
	pause.visibility_changed.connect(func():
		if pause.visible: resume.grab_focus())
	pause.visible = false
	root.add_child(pause)

func _end() -> void:
	# the end card: the last frame of the valley stays visible behind a dark wash, like the title
	end = ColorRect.new(); (end as ColorRect).color = Color(0.06, 0.045, 0.035, 0.86); end.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); end.add_child(cc)
	end_scroll = ScrollContainer.new(); end_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; cc.add_child(end_scroll)
	var vb := VBoxContainer.new(); vb.custom_minimum_size = Vector2(640, 0); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 16); end_scroll.add_child(vb)
	end_kicker = lbl("", "mono", 12, RUST_LIGHT, vb)
	end_title = lbl("", "display", 64, ON_VEIL, vb); end_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_title.custom_minimum_size = Vector2(640, 0)
	var rule := ColorRect.new(); rule.color = RUST; rule.custom_minimum_size = Vector2(64, 2); rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; vb.add_child(rule)
	end_body = lbl("", "serif", 18, ON_VEIL, vb); end_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_body.custom_minimum_size = Vector2(640, 0)
	end_list = VBoxContainer.new(); end_list.add_theme_constant_override("separation", 4); vb.add_child(end_list)
	end_coda = lbl("", "mono", 12, RUST_LIGHT, vb)
	end_coda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_coda.custom_minimum_size.x = 640
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 8); vb.add_child(sp)
	end_stay_btn = _menu_button("Return to the valley", vb); end_stay_btn.pressed.connect(func(): end_stay.emit())
	end_restart_btn = _menu_button("Begin again", vb); end_restart_btn.pressed.connect(func(): end_restart.emit())
	end.visible = false
	root.add_child(end)

func show_end(kicker: String, ttl: String, body: String, items: Array, coda: String, can_stay: bool) -> void:
	pause.visible = false; close_menu(); end_scroll.scroll_vertical = 0
	end_kicker.text = kicker.to_upper(); end_title.text = ttl; end_body.text = body; end_coda.text = coda.to_upper()
	for c in end_list.get_children(): c.queue_free()
	for it in items:
		var l := lbl("— " + it, "serif", 15, ON_VEIL2, end_list); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(620, 0)
	end_stay_btn.visible = can_stay
	end.visible = true
	focus_story_control.call_deferred(end_stay_btn if can_stay else end_restart_btn)

# ---------- the drawings ----------

var DV := {"z": 1.0, "x": 0.0, "y": 0.0, "max": 1.0, "found": {}}
var draw_ctx = null
var _pan = null
const FINDS := [
	{"x": 846, "y": 440, "r": 60, "text": "In the margin, in a tiny careful hand, sideways: “Nadeln — drei Striche.” Needles: three marks."},
	{"x": 120, "y": 548, "r": 30, "text": "A brown thumbprint in the corner, old and faded. Someone held this sheet with dirty hands, many times."},
	{"x": 796, "y": 557, "r": 34, "text": "Initials, very small: “d. a. K.” Der alte Kommandant. The old Commandant."},
	{"x": 116, "y": 104, "r": 44, "text": "In the far corner, faint as a watermark: a castle on a hill. Someone has drawn a road toward it, and just before it arrives, the road bends away."},
]

func _drawings() -> void:
	drawings = ColorRect.new(); (drawings as ColorRect).color = Color(24 / 255.0, 19 / 255.0, 15 / 255.0, 0.85); drawings.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new(); vb.set_anchors_preset(Control.PRESET_FULL_RECT); vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 16); drawings.add_child(vb)
	var cc := CenterContainer.new(); vb.add_child(cc)
	draw_view = Control.new(); draw_view.clip_contents = true; draw_view.custom_minimum_size = Vector2(1100, 700)
	draw_view.mouse_default_cursor_shape = Control.CURSOR_DRAG
	cc.add_child(draw_view)
	var bgp := ColorRect.new(); bgp.color = Color("#1a1511"); bgp.set_anchors_preset(Control.PRESET_FULL_RECT); bgp.mouse_filter = Control.MOUSE_FILTER_IGNORE; draw_view.add_child(bgp)
	draw_rect = TextureRect.new(); draw_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; draw_rect.stretch_mode = TextureRect.STRETCH_SCALE
	draw_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	draw_view.add_child(draw_rect)
	draw_view.gui_input.connect(_draw_input)
	draw_hint = lbl("", "serif_italic", 18, ON_VEIL, vb)
	draw_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; draw_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	draw_hint.custom_minimum_size = Vector2(1000, 28)
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.add_theme_constant_override("separation", 10); vb.add_child(row)
	var bo := button("−", true, true); bo.pressed.connect(func(): dv_zoom(1.0 / 1.4)); row.add_child(bo)
	draw_zoom = lbl("1.0×", "mono", 12, ON_VEIL2, row); draw_zoom.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bi := button("+", true, true); bi.pressed.connect(func(): dv_zoom(1.4)); row.add_child(bi)
	var bd := button("Done looking", false, true); bd.pressed.connect(func(): drawings_closed.emit()); row.add_child(bd)
	drawings.visible = false
	root.add_child(drawings)

func open_drawings(tex: Texture2D, ctx) -> void:
	draw_ctx = ctx
	draw_rect.texture = tex
	DV = {"z": 1.0, "x": 0.0, "y": 0.0, "max": 1.0, "found": {}}
	drawings.visible = true
	dv_apply.call_deferred()

func _draw_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				if e.double_click: dv_zoom(1.8, e.position)
				_pan = {"p": e.position, "x0": DV.x, "y0": DV.y}
			else: _pan = null
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: dv_zoom(1.18, e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dv_zoom(1.0 / 1.18, e.position)
	elif e is InputEventMouseMotion and _pan != null:
		DV.x = _pan.x0 + e.position.x - _pan.p.x; DV.y = _pan.y0 + e.position.y - _pan.p.y
		dv_apply()

func dv_apply() -> void:
	var vw := draw_view.size.x; var vh := draw_view.size.y
	var base := minf(vw / 900.0, vh / 600.0)
	var s: float = base * DV.z
	DV.x = clampf(DV.x, minf(0, vw - 900 * s) - vw * 0.35, maxf(0, vw - 900 * s) + vw * 0.35)
	DV.y = clampf(DV.y, minf(0, vh - 600 * s) - vh * 0.35, maxf(0, vh - 600 * s) + vh * 0.35)
	if DV.z <= 1.0:
		DV.x = (vw - 900 * s) / 2; DV.y = (vh - 600 * s) / 2
	draw_rect.position = Vector2(DV.x, DV.y); draw_rect.size = Vector2(900 * s, 600 * s)
	draw_zoom.text = "%.1f×" % DV.z
	var cx: float = (vw / 2 - DV.x) / s; var cy: float = (vh / 2 - DV.y) / s
	var x0: float = -DV.x / s; var x1: float = (vw - DV.x) / s; var y0: float = -DV.y / s; var y1: float = (vh - DV.y) / s
	if DV.z >= 3.0:
		var best = null; var bd := INF
		for f in FINDS:
			if f.x > x0 - 6 and f.x < x1 + 6 and f.y > y0 - 6 and f.y < y1 + 6:
				var d := Vector2(cx - f.x, cy - f.y).length()
				if d < bd: bd = d; best = f
		if best != null:
			DV.found[best.text] = true; draw_hint.text = best.text; return
	if DV.z >= 2.2: draw_hint.text = draw_ctx.closer if draw_ctx else "Up close the lines only multiply. Flourish on flourish. You cannot find a single letter."
	else: draw_hint.text = draw_ctx.hint if draw_ctx else "The old Commandant’s drawing. The sentence is in there somewhere. Drag to move it, scroll or use + and − to look closer."

func dv_zoom(f: float, at = null) -> void:
	var vw := draw_view.size.x; var vh := draw_view.size.y
	var base := minf(vw / 900.0, vh / 600.0)
	var p: Vector2 = at if at != null else Vector2(vw / 2, vh / 2)
	var s0: float = base * DV.z
	var z1 := clampf(DV.z * f, 1.0, 6.0)
	var s1 := base * z1
	var ix: float = (p.x - DV.x) / s0; var iy: float = (p.y - DV.y) / s0
	DV.z = z1; DV.x = p.x - ix * s1; DV.y = p.y - iy * s1; DV.max = maxf(DV.max, z1)
	dv_apply()

# ---------- the stone ----------

func _stone() -> void:
	stone = ColorRect.new(); (stone as ColorRect).color = Color(24 / 255.0, 19 / 255.0, 15 / 255.0, 0.86); stone.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new(); vb.set_anchors_preset(Control.PRESET_FULL_RECT); vb.alignment = BoxContainer.ALIGNMENT_CENTER; vb.add_theme_constant_override("separation", 18)
	stone.add_child(vb)
	var cc := CenterContainer.new(); vb.add_child(cc)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color("#7c766c"); sb.set_corner_radius_all(3)
	sb.content_margin_left = 38; sb.content_margin_right = 38; sb.content_margin_top = 34; sb.content_margin_bottom = 34
	sb.shadow_color = Color(0, 0, 0, 0.45); sb.shadow_size = 24
	card.add_theme_stylebox_override("panel", sb)
	cc.add_child(card)
	var t := lbl("HERE RESTS THE OLD COMMANDANT. HIS FOLLOWERS, WHO MAY NO LONGER BEAR A NAME, DUG THIS GRAVE AND SET THIS STONE. IT IS PROPHESIED THAT AFTER A CERTAIN NUMBER OF YEARS THE COMMANDANT WILL RISE AGAIN AND LEAD HIS FOLLOWERS OUT OF THIS HOUSE TO RECONQUER THE COLONY. HAVE FAITH AND WAIT!", "serif_bold", 14, Color("#2b2722"), card)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.custom_minimum_size = Vector2(500, 0); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("line_spacing", 8)
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_CENTER; vb.add_child(row)
	var b := button("Step back", false, true); b.pressed.connect(func(): stone_closed.emit()); row.add_child(b)
	stone.visible = false
	root.add_child(stone)

func any_sheet_open() -> bool:
	return drawings.visible or stone.visible or end.visible or puzzle_host.visible or title.visible or pause.visible or modal.visible

# ---------- shared settings / guide / credits overlay ----------

func _modal() -> void:
	modal = ColorRect.new(); (modal as ColorRect).color = Color(0.02, 0.03, 0.03, 0.94)
	modal.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(modal)
	var center := CenterContainer.new(); center.set_anchors_preset(Control.PRESET_FULL_RECT); modal.add_child(center)
	modal_card = PanelContainer.new(); center.add_child(modal_card)
	modal_card.add_theme_stylebox_override("panel", panel_style(Color("#171d1d"), RUST_LIGHT, 3, Vector4(32, 26, 32, 26)))
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 20); modal_card.add_child(vb)
	lbl("THE APPARATUS", "mono", 11, RUST_LIGHT, vb)
	modal_heading = lbl("Settings", "display", 42, ON_VEIL, vb)
	modal_scroll = ScrollContainer.new(); modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(modal_scroll)
	modal_body = VBoxContainer.new(); modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 16); modal_scroll.add_child(modal_body)
	modal_close = button("Back   /   Esc", true, true); vb.add_child(modal_close); modal_close.pressed.connect(close_menu)
	modal.visible = false

func open_menu(section: String) -> void:
	modal_return_focus = root.get_viewport().gui_get_focus_owner()
	for child in modal_body.get_children(): modal_body.remove_child(child); child.queue_free()
	settings_controls.clear()
	modal_heading.text = {"settings": "Make yourself comfortable", "guide": "How to play", "credits": "The people behind the colony"}[section]
	modal_heading.add_theme_font_size_override("font_size", 34 if section == "credits" else 38)
	match section:
		"settings":
			_setting("quality", "Visual quality", ["Low", "Medium", "High", "Ultra"])
			_setting("sound", "Sound", ["Off", "On"])
			_setting("voice", "Spoken dialogue", ["Off", "On"])
			_setting("fullscreen", "Display", ["Windowed", "Fullscreen"])
			_setting("large_text", "Dialogue size", ["Standard", "Large"])
			_setting("steady_camera", "Camera movement", ["Natural", "Steady"])
			_setting("sensitivity", "Mouse sensitivity", ["Low", "Medium", "High"])
			_paragraph("Changes are saved automatically. Medium balances detail and performance. Steady removes walking bob and heat shimmer.", 14)
		"guide":
			_paragraph("You are a visitor to the colony. Listen, inspect the apparatus, and decide how far you are willing to take part.", 19)
			for pair in [["W A S D / ARROWS", "Walk"], ["MOUSE", "Look around"], ["SHIFT", "Walk faster"], ["E / CLICK", "Inspect or interact"], ["SPACE / ENTER", "Continue dialogue"], ["1 – 3", "Choose a reply"], ["ESC", "Open or close the menu"], ["M / V", "Toggle sound / voice"]]:
				var row := HBoxContainer.new(); modal_body.add_child(row)
				var key := lbl(pair[0], "mono", 12, RUST_LIGHT, row); key.custom_minimum_size.x = 260
				lbl(pair[1], "serif", 18, ON_VEIL, row)
			_rule(modal_body)
			_paragraph("Follow the quiet point of light to your next task. Work the machine by dragging its parts. Drawings can be panned and zoomed. Once the procedure starts, menus and dialogue do not stop its clock.", 17)
		"credits":
			_paragraph("Based on In the Penal Colony by Franz Kafka.\nAn interactive adaptation of the 1914 story.", 20)
			_rule(modal_body)
			_paragraph(CREDITS, 16)
	modal.visible = true; modal.move_to_front(); modal_scroll.scroll_vertical = 0
	_layout(); modal_close.grab_focus()

func _paragraph(text: String, font_size: int) -> void:
	var label := lbl(text, "serif", font_size, ON_VEIL2, modal_body)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; label.add_theme_constant_override("line_spacing", 5)

func _setting(key: String, caption_text: String, options: Array) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); modal_body.add_child(row)
	var label := lbl(caption_text, "serif", 18, ON_VEIL, row)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var value: Variant = preferences.get(key, 1 if key in ["quality", "sound", "voice", "sensitivity"] else 0)
	var selected := int(value)
	var b := button(options[selected], true, true); b.custom_minimum_size = Vector2(190, 44)
	b.text = options[selected] + "   ›"; row.add_child(b); settings_controls[key] = b
	b.pressed.connect(func():
		var current := (int(preferences.get(key, selected)) + 1) % options.size()
		preferences[key] = current; b.text = options[current] + "   ›"
		preference_changed.emit(key, current))

func sync_preferences(values: Dictionary) -> void:
	preferences = values.duplicate()
	text_scale = 1.22 if int(preferences.get("large_text", 0)) == 1 else 1.0
	dlg_line.add_theme_font_size_override("font_size", int(23 * text_scale))
	caption_label.add_theme_font_size_override("font_size", int(18 * text_scale))
	for choice in dlg_choices.get_children(): choice.add_theme_font_size_override("font_size", int(19 * text_scale))

func close_menu() -> void:
	modal.visible = false
	if is_instance_valid(modal_return_focus) and modal_return_focus.is_visible_in_tree(): modal_return_focus.grab_focus()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if modal.visible:
			close_menu(); get_viewport().set_input_as_handled()
		elif pause.visible:
			resume_pressed.emit(); get_viewport().set_input_as_handled()
		elif puzzle_host.visible:
			puzzle_back_pressed.emit(); get_viewport().set_input_as_handled()
		elif drawings.visible:
			drawings_closed.emit(); get_viewport().set_input_as_handled()
		elif stone.visible:
			stone_closed.emit(); get_viewport().set_input_as_handled()
