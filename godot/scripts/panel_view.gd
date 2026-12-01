class_name PanelView
extends Control
## A repair panel's illustrated face: drawn in a fixed design space (like the browser build's SVG viewBox), scaled to
## fit, with clickable and draggable regions, and live camera windows onto the real machine.

var vb := Vector2(720, 320)
var painter := Callable()        # func(pv: PanelView) drawing everything on top
var hits := []                   # {kind:"c"/"r", c, r, rect, cb, drag}
var overlay: Control
var shots := []                  # {cont: SubViewportContainer, vp: SubViewport, cam: Camera3D, rect: Rect2}
var _drag = null
var mouse := Vector2.ZERO
var follow_mouse := false     # redraw on every mouse move (for things that follow the hand)
var cv: CanvasItem
var _quality := 1

func _init(size_: Vector2) -> void:
	vb = size_
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(1000, 1000 * vb.y / vb.x)
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	overlay.draw.connect(_paint)
	resized.connect(_layout)

func _ready() -> void:
	add_to_group("render_quality_views")
	apply_quality(int(get_viewport().get_meta("render_quality", 1)))

## Keep repair cameras at display resolution and match the main viewport's MSAA.
## Different MSAA levels cause renderer pipeline recompilation on first opening.
## Full-resolution TAA smooths the live closeups without additional MSAA buffers.
func apply_quality(value: int) -> void:
	_quality = clampi(value, 0, 3)
	for shot in shots:
		var viewport: SubViewport = shot.vp
		viewport.msaa_3d = Viewport.MSAA_2X if _quality == 3 else Viewport.MSAA_DISABLED
		viewport.use_taa = true
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		viewport.mesh_lod_threshold = [8.0, 6.0, 4.0, 2.0][_quality]
		viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE

func sc() -> float: return size.x / vb.x

func refresh() -> void:
	overlay.queue_redraw()
	queue_redraw()

func _layout() -> void:
	var s := sc()
	for sh in shots:
		sh.cont.position = sh.rect.position * s
		sh.cont.size = sh.rect.size * s
	refresh()

func _draw() -> void:
	cv = self
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * sc())
	plate(vb.x - 8, vb.y - 8)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	cv = overlay

func _paint() -> void:
	cv = overlay
	hits.clear()
	overlay.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * sc())
	if painter.is_valid(): painter.call(self)
	overlay.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

## a live view of the world through a camera, placed at rect (design space)
func add_shot(rect: Rect2, px: Vector2i) -> Dictionary:
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.size = px
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	cont.add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	add_child(cont)
	move_child(overlay, -1)
	var sh := {"cont": cont, "vp": vp, "cam": cam, "rect": rect}
	shots.append(sh)
	apply_quality(_quality)
	_layout()
	return sh

## where a world point lands in a shot, in design space
func shot_point(sh: Dictionary, p: Vector3) -> Vector2:
	var cam: Camera3D = sh.cam
	var v: Vector2 = cam.unproject_position(p)
	var vs := Vector2(sh.vp.size)
	return sh.rect.position + v / vs * sh.rect.size

# ---------- input ----------

func hit_circle(c: Vector2, r: float, cb: Callable, drag = null) -> void:
	hits.append({"kind": "c", "c": c, "r": r, "cb": cb, "drag": drag})

func hit_rect(rect: Rect2, cb: Callable, drag = null) -> void:
	hits.append({"kind": "r", "rect": rect, "cb": cb, "drag": drag})

func to_vb(p: Vector2) -> Vector2: return p / sc()

func _find(p: Vector2):
	for i in range(hits.size() - 1, -1, -1):
		var h: Dictionary = hits[i]
		if h.kind == "c" and p.distance_to(h.c) <= h.r: return h
		if h.kind == "r" and (h.rect as Rect2).has_point(p): return h
	return null

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var p := to_vb(e.position)
		if e.pressed:
			var h = _find(p)
			if h == null: return
			if h.drag != null:
				_drag = {"h": h, "p0": p, "moved": false}
				h.drag.down.call(p)
			else: h.cb.call()
			accept_event()
		elif _drag != null:
			var d = _drag; _drag = null
			d.h.drag.up.call(p, d.moved)
			accept_event()
	elif e is InputEventMouseMotion:
		var p := to_vb(e.position)
		mouse = p
		if _drag != null:
			if p.distance_to(_drag.p0) > 4.0: _drag.moved = true
			if _drag.moved: _drag.h.drag.move.call(p)
			mouse_default_cursor_shape = Control.CURSOR_DRAG
		else:
			var h = _find(p)
			mouse_default_cursor_shape = Control.CURSOR_ARROW if h == null else (Control.CURSOR_MOVE if h.drag != null else Control.CURSOR_POINTING_HAND)
		if follow_mouse: refresh()

# ---------- drawing ----------

const BRASS := Color("#c9a23e")
const BRASS_HI := Color("#f6e2a0")
const BRASS_LO := Color("#6e4f18")

func t_label(p: Vector2, text: String, col := Color("#d6c9a8"), size := 11, align := HORIZONTAL_ALIGNMENT_LEFT, font := "mono") -> void:
	var f := Paint.font(font)
	var w := 600.0
	var x := p.x
	if align == HORIZONTAL_ALIGNMENT_CENTER: x -= w / 2
	elif align == HORIZONTAL_ALIGNMENT_RIGHT: x -= w
	cv.draw_string(f, Vector2(x, p.y), text, align, w, size, col)

func plate(w: float, h: float) -> void:
	var r := Rect2(4, 4, w, h)
	cv.draw_rect(r, Color("#3a2e23"))
	for i in 12:
		var k := i / 11.0
		cv.draw_rect(Rect2(4, 4 + h * k * 0.92, w, h * 0.09), Color("#46382b").lerp(Color("#241c15"), k), true)
	cv.draw_rect(r, Color("#6b5434"), false, 2.0)
	cv.draw_rect(Rect2(7, 7, w - 6, h - 6), Color(1, 0.92, 0.78, 0.09), false, 1.0)
	for p in [Vector2(16, 16), Vector2(w - 8, 16), Vector2(16, h - 8), Vector2(w - 8, h - 8)]: screw(p)

func screw(p: Vector2, r := 5.0) -> void:
	brass_disc(p, r)
	cv.draw_line(p - Vector2(r * 0.7, r * 0.3), p + Vector2(r * 0.7, r * 0.3), Color("#4a3416"), 1.3, true)

## a disc shaded like a polished brass boss, lit from the upper left
func brass_disc(c: Vector2, r: float, kind := "") -> void:
	var lo := BRASS_LO; var mid := Color("#d2ab48"); var hi := Color("#fdf0c0")
	match kind:
		"dim": lo = Color("#4f3a16"); mid = Color("#a58446"); hi = Color("#e6cf98")
		"new": lo = Color("#8a6620"); mid = Color("#f0cc62"); hi = Color("#fffbe6")
		"steel": lo = Color("#4c5256"); mid = Color("#9aa1a5"); hi = Color("#f2f5f6")
		"red": lo = Color("#5e1a0e"); mid = Color("#b8432c"); hi = Color("#f19a82")
		"black": lo = Color("#0c0a08"); mid = Color("#2a2622"); hi = Color("#7a7570")
	cv.draw_circle(c, r, lo, true, -1.0, true)
	var steps := 8
	for i in steps:
		var k := float(i + 1) / steps
		cv.draw_circle(c - Vector2(r, r) * 0.25 * k, r * (1.0 - k * 0.75), lo.lerp(mid, minf(1.0, k * 1.6)).lerp(hi, maxf(0.0, k - 0.6) * 2.0), true, -1.0, true)

func shadow_rect(r: Rect2, col: Color, radius := 0.0) -> void:
	cv.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.45))
	cv.draw_rect(r, col)

func frame(r: Rect2) -> void:
	cv.draw_rect(Rect2(r.position - Vector2(3, 3), r.size + Vector2(6, 6)), BRASS, false, 3.0)

func pill(c: Vector2, text: String, fill: Color, stroke: Color, txt_col: Color) -> float:
	var w := text.length() * 6.6 + 14
	var r := Rect2(c.x - w / 2, c.y - 12, w, 17)
	var sb := StyleBoxFlat.new(); sb.bg_color = fill; sb.border_color = stroke; sb.set_border_width_all(1); sb.set_corner_radius_all(8)
	cv.draw_style_box(sb, r)
	t_label(Vector2(c.x, c.y + 1), text, txt_col, 10, HORIZONTAL_ALIGNMENT_CENTER)
	return w

func dragging() -> bool: return _drag != null

## a drag handler from three callables (any may be empty)
static func drag(down := Callable(), move := Callable(), up := Callable()) -> Dictionary:
	return {"down": down if down.is_valid() else func(_p): pass, "move": move if move.is_valid() else func(_p): pass, "up": up if up.is_valid() else func(_p, _m): pass}

## angle of p around c, in degrees
static func ang(c: Vector2, p: Vector2) -> float: return rad_to_deg(atan2(p.y - c.y, p.x - c.x))

static func dang(a: float, b: float) -> float: return fposmod(b - a + 540.0, 360.0) - 180.0
