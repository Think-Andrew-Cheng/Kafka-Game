class_name Puzzles
extends RefCounted
## The preparation: the machine fails four times and the Officer needs your hands.
## 1 the straps (one finger under each; the rotten neck strap tears; the Soldier's chain and padlock replace it),
## 2 the battery crate (main and bank switches, a fuse, loose leads, a dry jar, a crusted terminal),
## 3 the Designer (a missing pinion, a worn cog and its spare, dry bearings, the drawing cranked to its first line),
## 4 the steering (corner screws to level, three marks deep, square over him, and the clamp).
## Logic and text follow the browser build; the panels show the real machine through live cameras.

var G
var host: Control
var card: PanelContainer
var title_l: Label
var steps_box: HFlowContainer
var body: VBoxContainer
var hint_l: Label
var btn_row: HBoxContainer
var tray: HFlowContainer
var pv: PanelView
var result = null
var open := false
var kind := ""
var back_button: Button
var panel_generation := 0
var _main_3d_was_disabled := false
var _auto_count := {}

const RUST_LIGHT := Color("#e2876f")
const ON_VEIL := Color("#efe7d6")
const ON_VEIL2 := Color("#b8ab94")

func _init(game) -> void:
	G = game

static func harrow_at(m: int, xs: int, tx := 0, tz := 0) -> Dictionary:
	return {"y": 2.06 - m * 0.127, "x": xs * 0.085, "tx": tx, "tz": tz}

func P() -> Dictionary: return G.S.prep
func stage() -> String: return G.S.stage
func N_(t: String, pose = null) -> Dictionary: return G.N_(t, pose)
func O_(t: String, pose = null) -> Dictionary: return G.O_(t, pose)

# =====================================================================================================
# the panel shell
# =====================================================================================================

func open_panel(ttl: String, hint: String, vb: Vector2, k: String) -> PanelView:
	if not open: _main_3d_was_disabled = G.get_viewport().disable_3d
	panel_generation += 1
	kind = k
	back_button = null
	host = G.ui.puzzle_host
	for c in host.get_children(): c.queue_free()
	var dim := ColorRect.new(); dim.color = Color(0.025, 0.035, 0.035, 1.0); dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); host.add_child(cc)
	card = PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color("#211b16"); sb.border_width_top = 2; sb.border_color = Color("#9a2c1b")
	sb.content_margin_left = 20; sb.content_margin_right = 20; sb.content_margin_top = 16; sb.content_margin_bottom = 14
	sb.shadow_color = Color(0, 0, 0, 0.45); sb.shadow_size = 30
	card.add_theme_stylebox_override("panel", sb)
	cc.add_child(card)
	var vb_ := VBoxContainer.new(); vb_.add_theme_constant_override("separation", 12); card.add_child(vb_)
	title_l = G.ui.lbl(ttl.to_upper(), "mono_bold", 12, RUST_LIGHT, vb_)
	steps_box = HFlowContainer.new(); steps_box.add_theme_constant_override("h_separation", 14); vb_.add_child(steps_box)
	body = VBoxContainer.new(); vb_.add_child(body)
	pv = PanelView.new(vb)
	var vs: Vector2 = G.get_viewport().get_visible_rect().size
	var w := minf(1040.0, vs.x - 80.0)
	w = minf(w, (vs.y * 0.62) * vb.x / vb.y)
	pv.custom_minimum_size = Vector2(w, w * vb.y / vb.x)
	body.add_child(pv)
	tray = HFlowContainer.new(); tray.add_theme_constant_override("h_separation", 6); tray.add_theme_constant_override("v_separation", 6); body.add_child(tray)
	hint_l = G.ui.lbl(hint, "serif_italic", 16, Color("#ddd2bd"), vb_)
	hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hint_l.custom_minimum_size = Vector2(w, 48)
	btn_row = HBoxContainer.new(); btn_row.alignment = BoxContainer.ALIGNMENT_END; btn_row.add_theme_constant_override("separation", 8); vb_.add_child(btn_row)
	# The opaque repair screen shows live closeups; do not also render the hidden valley.
	# World processing and the procedure clock continue in every viewport.
	G.get_viewport().disable_3d = true
	host.visible = true
	open = true
	result = null
	G._capture(false)
	return pv

func panel_btn(label: String, fn: Callable, ghost := false, front := false) -> Button:
	var b: Button = G.ui.button(label, ghost, true)
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(fn)
	btn_row.add_child(b)
	if label == "Step back": back_button = b
	if front: btn_row.move_child(b, 0)
	return b

func clear_btns() -> void:
	back_button = null
	for c in btn_row.get_children(): c.queue_free()

func hint(t: String) -> void:
	hint_l.text = t

func panel_steps(list: Array) -> void:
	for c in steps_box.get_children(): c.queue_free()
	for st in list:
		var l: Label = G.ui.lbl(("● " if st.done else "○ ") + st.t, "mono", 11, Color("#9fd18a") if st.done else ON_VEIL2, steps_box)

func tray_label(t: String) -> void:
	G.ui.lbl(t, "mono", 12, ON_VEIL2, tray)

func tray_btn(t: String, pressed: bool, fn: Callable, italic := false) -> void:
	var b := Button.new(); b.text = t
	b.add_theme_font_override("font", Paint.font("serif_italic" if italic else "mono"))
	b.add_theme_font_size_override("font_size", 12)
	var n := StyleBoxFlat.new(); n.set_corner_radius_all(2); n.set_border_width_all(1)
	n.content_margin_left = 10; n.content_margin_right = 10; n.content_margin_top = 7; n.content_margin_bottom = 7
	n.bg_color = Color("#b08a3e") if pressed else Color("#3a3026"); n.border_color = Color("#b08a3e") if pressed else Color("#6b5434")
	b.add_theme_stylebox_override("normal", n); b.add_theme_stylebox_override("hover", n); b.add_theme_stylebox_override("pressed", n); b.add_theme_stylebox_override("focus", n)
	b.add_theme_color_override("font_color", Color("#1d1814") if pressed else ON_VEIL)
	b.add_theme_color_override("font_hover_color", Color("#1d1814") if pressed else Color.WHITE)
	b.pressed.connect(fn)
	tray.add_child(b)

func clear_tray() -> void:
	for c in tray.get_children(): c.queue_free()

# Use the visible action so Escape preserves each puzzle's result and cleanup.
func step_back() -> void:
	if bed_work and bed_work.running: bed_work.step_back(); return
	if open and is_instance_valid(back_button) and not back_button.is_queued_for_deletion() and not back_button.disabled:
		back_button.pressed.emit()

func close_panel(r) -> void:
	if not open: return
	open = false
	G.get_viewport().disable_3d = _main_3d_was_disabled
	panel_generation += 1
	host.visible = false
	for c in host.get_children(): c.queue_free()
	G._capture(true)
	result = r

func shutdown() -> void:
	# A scene reload can occur without the player pressing Step back.
	if open and is_instance_valid(G):
		var viewport: Viewport = G.get_viewport()
		if is_instance_valid(viewport): viewport.disable_3d = _main_3d_was_disabled
	open = false
	panel_generation += 1

func wait_panel():
	while open: await G.get_tree().process_frame
	return result

func face(n: String, secs := 3.0) -> void: G.officer.face(n, secs)

func flinch(secs := 1.5) -> void:
	var Cn: Character = G.chars.condemned
	Cn.mood = {"browUp": 1.0, "frown": 1.0, "press": 0.8, "blink": 0.9}
	await G.get_tree().create_timer(secs).timeout
	Cn.mood = {"browUp": 0.7, "frown": 0.4, "blink": 0.4}

func later(secs: float, fn: Callable) -> void:
	var generation := panel_generation
	G.get_tree().create_timer(secs).timeout.connect(func():
		if open and generation == panel_generation and fn.is_valid(): fn.call())

## a camera that sees the machine but not the people standing about (except the man on the Bed)
func shot(rect: Rect2, px: Vector2i, pos: Vector3, look: Vector3, up: Vector3, fov: float, near: float) -> Dictionary:
	var sh := pv.add_shot(rect, px)
	var cam: Camera3D = sh.cam
	cam.fov = fov; cam.near = near; cam.far = 30.0
	cam.cull_mask = 0xFFFFF & ~(1 << 5)
	cam.look_at_from_position(pos, look, up)
	return sh

# =====================================================================================================
# 1 · the straps
# =====================================================================================================

const STRAP_DEFS := [
	{"id": "la", "name": "Left ankle", "part": "foot", "want": 4, "set": 0},
	{"id": "ra", "name": "Right ankle", "part": "foot", "want": 4, "set": 0},
	{"id": "lw", "name": "Left wrist", "part": "hand", "want": 5, "set": 1},
	{"id": "rw", "name": "Right wrist", "part": "hand", "want": 5, "set": 1},
	{"id": "nk", "name": "Neck", "part": "neck", "want": 3, "set": 2},
]
const STRAP_BONES := {"la": ["Bip01 L Foot", "Bip01 L Calf", 0.1], "ra": ["Bip01 R Foot", "Bip01 R Calf", 0.1], "lw": ["Bip01 L Hand", "Bip01 L Forearm", 0.1], "rw": ["Bip01 R Hand", "Bip01 R Forearm", 0.1], "nk": ["Bip01 Neck", "Bip01 Head", 0.3]}

var sp_sel := ""
var sp_closing := false
var sp_shot := {}
var sp_drag = null      # {"what": "tongue"|"finger"|"chain"|"shackle", "p": Vector2, "y0": float, "h0": int}
const BUCKLE_Y := 76.0
const HOLE_STEP := 24.0

## the straps are worked by hand on the Bed itself (bed_work.gd); the drawn panel below stays for the automated
## tests and with --panel2d
var bed_work: BedWork

func _straps_in_world() -> bool:
	# (--autotest --inworld plays the story through the in-world repairs, as a player meets them)
	if "--inworld" in OS.get_cmdline_user_args(): return true
	for a in OS.get_cmdline_user_args():
		if a in ["--autotest", "--panel2d"] or a.begins_with("--pztest="): return false
	return true

func straps_panel():
	if _straps_in_world():
		if bed_work == null or not is_instance_valid(bed_work):
			bed_work = BedWork.new(); bed_work.name = "BedWork"; G.add_child(bed_work); bed_work.setup(G)
		return await bed_work.run()
	var p := P()
	if not p.has("st"):
		var st := {}
		for d in STRAP_DEFS: st[d.id] = {"buckled": false, "hole": 0, "ok": false, "felt": ""}
		p.st = st
	if not p.has("neck"): p.neck = "leather"
	sp_sel = "nk"
	if p.neck != "chain":
		for d in STRAP_DEFS:
			if d.id != "nk" and not p.st[d.id].ok:
				sp_sel = d.id; break
	sp_closing = false; sp_drag = null
	open_panel("The straps", "The Soldier’s chain, with an open padlock on its last link. Drag its end round and round his neck: two turns. Then through the ring on the Bed, then push the padlock shut." if p.neck == "chain" else "The Officer’s rule: one finger under each strap, no more, no less. Choose a strap, pull its loose end up through the buckle to a hole, then slide your finger under it.", Vector2(720, 320), "straps")
	sp_shot = shot(Rect2(14, 34, 596, 271), Vector2i(1192, 542), Vector3(0.03, 3.3, 0), Vector3(0.03, 1.0, 0), Vector3(0, 0, -1), 30.0, 1.55)
	pv.painter = _straps_draw
	_straps_world(); _straps_buttons(); _straps_steps()
	pv.refresh()
	later(0.15, pv.refresh); later(0.6, pv.refresh)
	return await wait_panel()

func _limbs_ok() -> bool:
	for d in STRAP_DEFS:
		if d.id != "nk" and not P().st[d.id].ok: return false
	return true

func _straps_steps() -> void:
	var p := P(); var list := []
	for d in STRAP_DEFS:
		if d.id == "nk":
			list.append({"t": "Neck: chained and locked" if p.neck == "locked" else ("Neck: one finger" if p.neck == "leather" else "Neck: the strap has torn. Chain it."), "done": p.neck == "locked"})
		else: list.append({"t": d.name + ": one finger", "done": p.st[d.id].ok})
	panel_steps(list)

func _straps_world() -> void:
	var p := P(); var st: Dictionary = p.st
	if st.la.buckled or st.ra.buckled: G.app.strap_state(0, "closed")
	if st.lw.buckled or st.rw.buckled: G.app.strap_state(1, "closed")
	if p.neck == "leather" and st.nk.buckled: G.app.strap_state(2, "closed")
	if p.neck in ["torn", "chain"]: G.app.strap_state(2, "torn")
	if p.neck == "locked": G.app.strap_state(2, "chain")

func _strap_point(id: String) -> Vector3:
	var b: Array = STRAP_BONES[id]
	var C: Character = G.chars.condemned
	return C.bone_world(b[0]).lerp(C.bone_world(b[1]), b[2])

func _def(id: String) -> Dictionary:
	for d in STRAP_DEFS:
		if d.id == id: return d
	return STRAP_DEFS[0]

func _straps_check() -> void:
	_straps_steps(); _straps_world(); pv.refresh()
	if not sp_closing and _limbs_ok() and P().neck == "locked":
		sp_closing = true
		hint("Every strap sits right: one finger under each, and the chain locked at his neck. He cannot move now.")
		face("pleased", 4)
		later(1.8, func(): close_panel("done"))

func _straps_buttons() -> void:
	clear_btns()
	var torn: bool = P().neck == "torn"
	panel_btn("Step back", func(): close_panel("torn" if torn else ""), true)

## pulling the strap to a new hole: the rotten neck strap gives way at the second
func _set_hole(s: Dictionary, d: Dictionary, h: int) -> void:
	var p := P()
	h = clampi(h, 1, 7)
	if h == s.hole: return
	s.hole = h; s.ok = false; s.felt = ""
	if d.id == "nk" and h >= 2:
		p.neck = "torn"; s.buckled = false; sp_drag = null; face("wince", 2); G.flash()
		hint("The leather gives with a dry little sound. It has rotted clean through at the buckle.")
		_straps_buttons(); _straps_check()
		later(1.7, func(): close_panel("torn"))
		return
	hint("")

func _feel(s: Dictionary, d: Dictionary) -> void:
	var gap: int = d.want - s.hole
	if gap >= 2:
		s.felt = "loose"; hint("Two fingers slide under it easily. He could twist free at the sixth hour.")
	elif gap == 1:
		s.felt = "loose"; hint("A finger and a half. Still loose.")
	elif gap == 0:
		s.felt = "one finger"; s.ok = true; hint("One finger, just. The Officer nods."); face("pleased", 2.5)
	else:
		s.felt = "too tight"; flinch(); face("stern", 3)
		hint("No room for a finger. His " + d.part + " is going white." if gap == -1 else "The leather bites into him, and he makes a sound. “Not so tight,” the Officer says. “He must feel everything.”")
	_straps_check()

func _straps_draw(v: PanelView) -> void:
	var p := P(); var st: Dictionary = p.st
	v.t_label(Vector2(14, 25), "THE BED, FROM ABOVE")
	v.frame(sp_shot.rect)
	for d in STRAP_DEFS:
		var s: Dictionary = st[d.id]
		var is_sel: bool = sp_sel == d.id
		var q := v.shot_point(sp_shot, _strap_point(d.id))
		var good: bool = s.ok or (d.id == "nk" and p.neck == "locked")
		var ring := Color("#f5e3a0") if is_sel else (Color("#9fd18a") if good else Color(1, 0.94, 0.84, 0.85))
		var r := 21.0 if is_sel else 17.0
		if is_sel: v.cv.draw_circle(q, r, Color(0.96, 0.89, 0.63, 0.12))
		if s.buckled or (d.id == "nk" and p.neck == "locked"): v.cv.draw_arc(q, r, 0, TAU, 40, ring, 3.0 if is_sel else 2.0, true)
		else:
			for k in 12: v.cv.draw_arc(q, r, k * TAU / 12, k * TAU / 12 + TAU / 24, 4, ring, 2.0, true)
		var tag: String = p.neck if (d.id == "nk" and p.neck != "leather") else (s.felt if s.felt != "" else ("hole %d" % s.hole if s.buckled else "open"))
		var up := q.y < 34 + 271 / 2.0
		var ly := q.y - 32 if up else q.y + 40
		var txt: String = d.name.to_lower() + " · " + tag
		var wpx := txt.length() * 6.6 + 14
		var lx := clampf(q.x, 14 + wpx / 2 + 4, 14 + 596 - wpx / 2 - 4)
		v.cv.draw_line(Vector2(q.x, q.y + (-17 if up else 17)), Vector2(lx, ly + (5 if up else -12)), Color(1, 0.94, 0.84, 0.6), 1.0, true)
		v.pill(Vector2(lx, ly), txt, Color(0.16, 0.25, 0.14, 0.92) if good else Color(0.12, 0.09, 0.07, 0.88), Color("#f5e3a0") if is_sel else Color(1, 0.94, 0.84, 0.35), Color("#bfe6a8") if s.ok else ON_VEIL)
		var id: String = d.id
		v.hit_circle(q, 28, func():
			sp_sel = id; sp_drag = null
			if id == "nk" and p.neck == "leather" and not p.get("sawJK", false):
				p.sawJK = true
				hint("Scratched into the leather beside the buckle, small and careful: “J. K.” Someone else has worn this strap.")
			v.refresh())
	var dd: Dictionary = _def(sp_sel)
	v.t_label(Vector2(667, 25), dd.name.to_upper(), Color("#d6c9a8"), 11, HORIZONTAL_ALIGNMENT_CENTER)
	if sp_sel == "nk" and p.neck != "leather": _chain_closeup(v)
	else: _strap_closeup(v, st[sp_sel], dd)

func _leather(v: PanelView, y0: float, y1: float) -> void:
	if y1 <= y0: return
	v.cv.draw_rect(Rect2(649, y0 + 2, 38, y1 - y0), Color(0, 0, 0, 0.35))
	v.cv.draw_rect(Rect2(648, y0, 38, y1 - y0), Color("#6a4527"))
	v.cv.draw_rect(Rect2(648, y0, 6, y1 - y0), Color("#3e2614")); v.cv.draw_rect(Rect2(680, y0, 6, y1 - y0), Color("#3e2614"))
	v.cv.draw_rect(Rect2(660, y0, 10, y1 - y0), Color(1, 0.85, 0.6, 0.07))
	var yy := y0 + 4
	while yy < y1 - 4:
		for x in [653, 681]: v.cv.draw_line(Vector2(x, yy), Vector2(x, minf(yy + 3, y1)), Color(0.94, 0.84, 0.67, 0.45), 1.1)
		yy += 6

func _buckle(v: PanelView, y: float, closed: bool) -> void:
	v.cv.draw_rect(Rect2(640, y - 14, 54, 28), Color(0, 0, 0, 0.4), false, 7.0)
	v.cv.draw_rect(Rect2(640, y - 15, 54, 28), Color("#c9a23e"), false, 5.0)
	v.cv.draw_rect(Rect2(641, y - 14, 52, 3), Color("#f6e2a0"))
	if closed: v.cv.draw_line(Vector2(667, y - 15), Vector2(667, y + 1), Color("#e9cf86"), 3.0, true)

func _strap_closeup(v: PanelView, s: Dictionary, d: Dictionary) -> void:
	var tongue := Vector2(667, 40)
	if not s.buckled:
		# the strap comes up from the bed; its loose end lies short of the buckle
		var end_y: float = sp_drag.p.y if (sp_drag != null and sp_drag.what == "tongue") else 230.0
		end_y = clampf(end_y, BUCKLE_Y - 6, 292)
		_buckle(v, BUCKLE_Y, false)
		_leather(v, end_y, 300)
		for h in range(1, 8):
			var cy := end_y + 18 + (h - 1) * HOLE_STEP
			if cy < 296: v.cv.draw_circle(Vector2(667, cy), 5.0, Color("#160d06"))
		tongue = Vector2(667, end_y)
		v.brass_disc(tongue, 9)
		v.cv.draw_arc(tongue, 12, 0, TAU, 24, Color(1, 0.94, 0.84, 0.5), 1.2, true)
		v.hit_circle(tongue, 18, func(): pass, PanelView.drag(
			func(q): sp_drag = {"what": "tongue", "p": q}; hint("Pull it up through the buckle."),
			func(q):
				if sp_drag != null: sp_drag.p = q
				v.refresh(),
			func(q, _m):
				sp_drag = null
				if q.y < BUCKLE_Y + 14:
					s.buckled = true; s.hole = 1; s.felt = ""
					hint("You pull the strap over and through the buckle. Now pull its end to a hole, and feel.")
					_straps_world(); _straps_check()
				v.refresh()))
	else:
		# buckled: the strap runs up through the buckle; pulling the free end moves it hole by hole
		var off := 0.0
		if sp_drag != null and sp_drag.what == "tongue": off = clampf((sp_drag.p.y - sp_drag.y0) + (s.hole - sp_drag.h0) * HOLE_STEP, -HOLE_STEP, HOLE_STEP)
		_leather(v, 34, 300)
		for h in range(1, 8):
			var cy: float = BUCKLE_Y + (h - s.hole) * HOLE_STEP + off
			if cy > 38 and cy < 296:
				v.cv.draw_circle(Vector2(667, cy), 5.5, Color("#160d06"))
				v.cv.draw_arc(Vector2(667, cy), 5.5, 0, TAU, 16, Color(1, 0.88, 0.72, 0.28), 1.5, true)
		_buckle(v, BUCKLE_Y, true)
		var tab := Vector2(667, 42 + off * 0.0)
		v.cv.draw_rect(Rect2(652, 30, 30, 14), Color("#3e2614"))
		v.brass_disc(tab, 7)
		v.t_label(Vector2(667, 20 + 300), "hole %d" % s.hole, Color("#d6c9a8"), 10, HORIZONTAL_ALIGNMENT_CENTER)
		v.hit_rect(Rect2(644, 26, 46, 40), func(): pass, PanelView.drag(
			func(q): sp_drag = {"what": "tongue", "p": q, "y0": q.y, "h0": s.hole},
			func(q):
				if sp_drag == null: return
				sp_drag.p = q
				var want: int = sp_drag.h0 + roundi((sp_drag.y0 - q.y) / HOLE_STEP)
				if want != s.hole: _set_hole(s, d, want)
				v.refresh(),
			func(_q, _m): sp_drag = null; v.refresh()))
		if sp_sel == "nk":
			v.cv.draw_set_transform(Vector2(680, 290) * v.sc(), -PI / 2, Vector2.ONE * v.sc())
			v.cv.draw_string(Paint.font("serif_italic"), Vector2.ZERO, "J. K.", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.94, 0.89, 0.77, 0.6))
			v.cv.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * v.sc())
	# your finger: slide it under the strap, just below the buckle
	var fp := Vector2(626, 284)
	if sp_drag != null and sp_drag.what == "finger": fp = sp_drag.p
	var sb := StyleBoxFlat.new(); sb.bg_color = Color("#d9a882"); sb.set_corner_radius_all(7); sb.border_color = Color("#8a5a3c"); sb.set_border_width_all(1)
	v.cv.draw_style_box(sb, Rect2(fp.x - 7, fp.y - 16, 14, 30))
	v.cv.draw_rect(Rect2(fp.x - 4, fp.y - 14, 8, 7), Color("#efd2bd"))
	v.t_label(Vector2(626, 304), "finger", Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_CENTER)
	v.hit_circle(fp, 18, func(): pass, PanelView.drag(
		func(q): sp_drag = {"what": "finger", "p": q},
		func(q):
				if sp_drag != null: sp_drag.p = q
				v.refresh(),
		func(q, _m):
			sp_drag = null
			if absf(q.x - 667) < 26 and q.y > BUCKLE_Y and q.y < BUCKLE_Y + 120:
				if not s.buckled: hint("There is nothing to feel yet: buckle it first.")
				else: _feel(s, d)
			v.refresh()))

## a chain drawn as links: alternate long and short strokes along the path, every link with a dark outline
func _draw_links(v: PanelView, path: PackedVector2Array, link := 9.0) -> void:
	var acc := 0.0
	for i in path.size() - 1:
		var a := path[i]; var b := path[i + 1]
		var seg := a.distance_to(b)
		var face := int(acc / link) % 2 == 0
		if face:
			v.cv.draw_line(a, b, Color("#2a2622"), 6.5, true)
			v.cv.draw_line(a, b, Color(0.72, 0.74, 0.76), 4.0, true)
		else:
			v.cv.draw_line(a, b, Color("#2a2622"), 3.8, true)
			v.cv.draw_line(a, b, Color(0.5, 0.52, 0.55), 2.0, true)
		acc += seg

func _chain_closeup(v: PanelView) -> void:
	var p := P()
	var step: String = p.get("chainStep", "")
	var wraps: float = p.get("chainWraps", 0.0)          # turns wound so far, 0 .. 2
	var neck_t := Vector2(667, 66); var ring_t := Vector2(667, 160); var coil := Vector2(667, 292)
	# the neck, and the iron ring on the Bed
	v.cv.draw_arc(neck_t, 18, 0, TAU, 32, Color(0.9, 0.75, 0.6, 0.35), 8.0, true)
	v.cv.draw_arc(ring_t, 11, 0, TAU, 24, Color("#2a2622"), 6.0, true); v.cv.draw_arc(ring_t, 11, 0, TAU, 24, Color(0.55, 0.53, 0.5), 3.0, true)
	v.t_label(ring_t + Vector2(26, 4), "RING", Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_CENTER)
	# what to do next, right where you do it: a dotted circle round the neck with an arrow, and the turn count
	if step == "":
		var guide := Color(0.94, 0.86, 0.66, 0.55)
		for k in 24:
			if k % 2 == 0: v.cv.draw_arc(neck_t, 30, k * TAU / 24, (k + 1) * TAU / 24, 4, guide, 1.5, true)
		var tip := neck_t + Vector2(30, 0)
		v.cv.draw_line(tip, tip + Vector2(-5, -7), guide, 1.5, true); v.cv.draw_line(tip, tip + Vector2(5, -7), guide, 1.5, true)
	if step == "" and p.neck != "locked":
		v.t_label(neck_t + Vector2(-10, 48), "TURNS %d/2" % int(wraps), Color("#e2d2a8"), 9, HORIZONTAL_ALIGNMENT_CENTER)
	# the turns already wound: rings of links round the neck, the newest one partial
	var done_turns := 2.0 if step != "" or p.neck == "locked" else wraps
	for k in 2:
		var amount := clampf(done_turns - k, 0.0, 1.0)
		if amount <= 0.0: continue
		var r := 21.0 + k * 4.5
		var arc := PackedVector2Array()
		var n := int(40 * amount) + 2
		for i in n:
			var t := -PI / 2 + float(i) / (n - 1) * TAU * amount
			arc.append(neck_t + Vector2(cos(t), sin(t) * 0.8) * r)
		_draw_links(v, arc, 7.0)
	var end_p := coil
	if step == "wound": end_p = neck_t + Vector2(0, 26)
	elif step == "threaded" or p.neck == "locked": end_p = ring_t
	if sp_drag != null and sp_drag.what == "chain": end_p = sp_drag.p
	# the slack chain from the coil on the sand up to its end
	# up the right-hand side of the panel, clear of the turn count and the padlock
	var pts := [coil, Vector2(694, 250)]
	if done_turns > 0.0 or (sp_drag != null and sp_drag.what == "chain"): pts.append(Vector2(694, 120)); pts.append(neck_t + Vector2(24, 18))
	pts.append(end_p)
	var path3 := U.catmull(pts.map(func(q): return Vector3(q.x, q.y, 0)), 30)
	var path := PackedVector2Array()
	for q in path3: path.append(Vector2(q.x, q.y))
	_draw_links(v, path)
	for k in 5: v.cv.draw_arc(coil + Vector2(0, 4), 8 + k * 2.5, 0, TAU, 20, Color(0.55, 0.57, 0.6, 0.8), 2.0, true)
	if p.neck != "locked" and step != "threaded":
		v.brass_disc(end_p, 7, "steel")
		v.hit_circle(end_p, 16, func(): pass, PanelView.drag(
			func(q): sp_drag = {"what": "chain", "p": q, "a": PanelView.ang(neck_t, q)},
			func(q):
				if sp_drag != null:
					# winding: carry the end round the neck; the angle swept becomes turns of chain
					var d: float = q.distance_to(neck_t)
					if step == "" and d > 16 and d < 70:
						var a1: float = PanelView.ang(neck_t, q)
						var swept: float = absf(PanelView.dang(sp_drag.a, a1)) / 360.0
						var before := int(p.get("chainWraps", 0.0))
						p.chainWraps = minf(2.0, p.get("chainWraps", 0.0) + swept)
						if int(p.chainWraps) > before:
							G.audio.clank(0.5)
							hint("One turn round his neck. Once more." if int(p.chainWraps) == 1 else "Twice round. It is heavier than leather, and colder. Now through the ring on the Bed.")
							if p.chainWraps >= 2.0: p.chainStep = "wound"; step = "wound"
						sp_drag.a = a1
					sp_drag.p = q
				v.refresh(),
			func(q, _m):
				sp_drag = null
				if q.distance_to(ring_t) < 22:
					if step == "wound":
						p.chainStep = "threaded"; G.audio.clank(0.6); hint("You thread the last link through the iron ring on the Bed. Now push the padlock shut.")
					else: hint("Wind it round his neck first: drag the end round in circles, twice.")
				elif step == "" and p.get("chainWraps", 0.0) < 0.25:
					hint("Carry the end round his neck in a circle, as if winding a scarf. Twice.")
				v.refresh()))
	# the padlock on the last link
	var lock_c := Vector2(667, 214)
	var shackle_down: bool = p.neck == "locked"
	var sh_y := lock_c.y - (2.0 if shackle_down else 12.0)
	if sp_drag != null and sp_drag.what == "shackle": sh_y = clampf(sp_drag.p.y, lock_c.y - 12, lock_c.y - 2)
	var arc := PackedVector2Array()
	for a in 13: arc.append(Vector2(667 + cos(PI + a / 12.0 * PI) * 10, sh_y - 8 + sin(PI + a / 12.0 * PI) * 10))
	v.cv.draw_polyline(arc, Color(0.7, 0.72, 0.74), 4.0, true)
	v.cv.draw_line(Vector2(657, sh_y - 8), Vector2(657, lock_c.y), Color(0.7, 0.72, 0.74), 4.0)
	v.cv.draw_line(Vector2(677, sh_y - 8), Vector2(677, sh_y + 2), Color(0.7, 0.72, 0.74), 4.0)
	v.shadow_rect(Rect2(651, lock_c.y, 32, 26), Color("#d2ab48"))
	v.cv.draw_circle(lock_c + Vector2(0, 11), 3, Color("#2a1a0e")); v.cv.draw_rect(Rect2(666, lock_c.y + 12, 2, 7), Color("#2a1a0e"))
	if p.neck != "locked":
		v.hit_rect(Rect2(648, sh_y - 22, 38, 28), func(): pass, PanelView.drag(
			func(q): sp_drag = {"what": "shackle", "p": q},
			func(q):
				if sp_drag != null: sp_drag.p = q
				v.refresh(),
			func(q, _m):
				sp_drag = null
				if q.y > lock_c.y - 6:
					if p.get("chainStep", "") != "threaded":
						hint("Through the ring first, or it locks around nothing." if p.get("chainStep", "") == "wound" else "There is nothing to lock yet.")
					else:
						p.neck = "locked"; hint("The padlock snaps shut. The Soldier pockets the key without looking at you.")
						_straps_buttons(); _straps_check()
				v.refresh()))

func prep_bed() -> bool:
	var st := stage()
	if st in ["prepStraps", "prepChain2"]:
		var r = await straps_panel()
		if r == "done": P().chained = true
		elif r == "torn" and stage() == "prepStraps":
			G.say([
				O_("Torn. Of course it is torn. I have written to the new Commandant about the straps as well. Nothing comes.", {"arm": "point", "at": "bed", "expr": "disappointed", "dur": 7}),
				O_("The Soldier’s chain. Take it from him. It will do.", {"arm": "point", "at": "soldier", "expr": "stern", "dur": 4}),
			], func(): G.set_stage("prepChain"))
		return true
	if st == "prepChain":
		G.say([N_("The torn strap hangs from the buckle. You need something to put in its place.")]); return true
	return false

func prep_soldier() -> bool:
	var st := stage()
	if st == "prepChain":
		P().neck = "chain"; G.set_stage("prepChain2")
		G.say([N_("You hold out your hand. The Soldier lets the heavy chain go without a word, as if glad to be rid of it. A padlock hangs open on its last link.")])
		return true
	if st == "prepWater":
		P().canteen = true
		if P().has("bat"): P().bat.tool = "canteen"
		G.set_stage("prepBattery")
		G.say([N_("You point to his canteen. He unhooks it and hands it over, then wipes his mouth, as if he has only now remembered how thirsty he is.")])
		return true
	return false

# =====================================================================================================
# 2 · the battery crate
# =====================================================================================================

const JX := [130, 250, 470, 590]
const TY := 190
const TERMS := ["J0+", "J0-", "J1+", "J1-", "J2+", "J2-", "J3+", "J3-"]
const BANK_NAME := {"b": "Bed", "d": "Designer"}

static func term_pos(id: String) -> Vector2:
	var j := int(id[1])
	return Vector2(JX[j] + (-24 if id[2] == "+" else 24), TY)

func battery_state() -> Dictionary:
	var p := P()
	if not p.has("bat"):
		p.bat = {"main": true, "sw": {"b": false, "d": false}, "fuse": true, "spares": 3, "crust": 3, "tool": "hand", "opened": false,
			"wires": [
				{"id": "b+", "lead": "b", "pol": "+", "color": Color("#b5452e"), "anchor": Vector2(12, 226), "end": "J0+"},
				{"id": "b-", "lead": "b", "pol": "-", "color": Color("#1d1915"), "anchor": Vector2(12, 262), "end": Vector2(66, 366)},
				{"id": "d+", "lead": "d", "pol": "+", "color": Color("#b5452e"), "anchor": Vector2(708, 226), "end": "J3-"},
				{"id": "d-", "lead": "d", "pol": "-", "color": Color("#1d1915"), "anchor": Vector2(708, 262), "end": Vector2(654, 366)},
				{"id": "j1", "color": Color("#b87333"), "a": "J0-", "b": "J1-"},
				{"id": "j2", "color": Color("#b87333"), "a": Vector2(318, 370), "b": Vector2(402, 370)},
			]}
	return p.bat

static func wire_ends(w: Dictionary) -> Array: return ["end"] if w.has("lead") else ["a", "b"]
static func on_term(v) -> bool: return v is String

func battery_eval(B: Dictionary) -> Dictionary:
	var p := P()
	var dry := func(j: int) -> bool: return j == 2 and not p.get("jarFull", false)
	var dead := func(t: String) -> bool: return t == "J1+" and B.crust > 0
	var short := false
	for w in B.wires:
		if not w.has("lead") and on_term(w.a) and on_term(w.b) and w.a[1] == w.b[1]: short = true
	var bank := func(x: String) -> Dictionary:
		var lp: Dictionary = {}; var lm: Dictionary = {}
		for w in B.wires:
			if w.id == x + "+": lp = w
			if w.id == x + "-": lm = w
		if not on_term(lp.end) or not on_term(lm.end): return {"v": 0, "open": true, "jars": []}
		var node: String = lp.end
		var v := 0
		var used := {}
		var jars := []
		for k in 6:
			var j := int(node[1])
			var other := "J%d%s" % [j, "-" if node[2] == "+" else "+"]
			if dead.call(node) or dead.call(other) or dry.call(j): return {"v": 0, "open": true, "jars": jars}
			v += 1 if node[2] == "+" else -1
			jars.append(j)
			if other == lm.end: return {"v": v, "open": false, "jars": jars}
			var nxt = null
			for w in B.wires:
				if not w.has("lead") and not used.has(w.id) and on_term(w.a) and on_term(w.b) and (w.a == other or w.b == other):
					nxt = w; break
			if nxt == null: return {"v": 0, "open": true, "jars": jars}
			used[nxt.id] = true
			node = nxt.b if nxt.a == other else nxt.a
		return {"v": 0, "open": true, "jars": jars}
	var b: Dictionary = bank.call("b")
	var d: Dictionary = bank.call("d")
	var clash := false
	for j in b.jars:
		if j in d.jars and not b.open and not d.open: clash = true
	if clash:
		b.v = 0; d.v = 0
	var live := func(x: String) -> bool: return B.main and B.fuse and B.sw[x]
	return {"short": short, "clash": clash, "b": b, "d": d, "rb": b.v if live.call("b") else 0, "rd": d.v if live.call("d") else 0}

var bp_sel = null      # {w, k}: a wire end picked up by clicking, waiting for a terminal
var bp_done := false
var bp_dragging = null # a wire end following the hand
var bp_knife = null    # {"id", "a"}: a switch blade being thrown
var bp_item = null     # {"what": "rag"|"canteen"|"fuse"|"spare", "p", "rub", "last"}

func battery_panel():
	var p := P(); var B := battery_state()
	bp_sel = null; bp_done = false; bp_dragging = null; bp_knife = null; bp_item = null
	if not B.has("fuse_out"): B.fuse_out = false
	open_panel("The battery crate", "Etched inside the lid: “Each bank, two jars. + to −. The Bed’s leads to the Bed’s jars, the Designer’s to the Designer’s.”" + (" The main switch is closed." if B.main else "") + " Throw the switches by their handles; drag the leads onto the terminals.", Vector2(720, 440), "battery")
	pv.painter = _battery_draw
	_battery_steps()
	panel_btn("Step back", func(): close_panel(""), true)
	pv.refresh()
	if _straps_in_world(): _work("battery").attach()
	return await wait_panel()

func _battery_steps() -> void:
	var p := P(); var B := battery_state(); var e := battery_eval(B)
	panel_steps([
		{"t": "Open the main switch", "done": not B.main or (B.opened and B.sw.b and B.sw.d)},
		{"t": "Fill the dry jar", "done": p.get("jarFull", false)},
		{"t": "Clean the crusted terminal", "done": B.crust <= 0},
		{"t": "Wire the Bed bank", "done": e.b.v == 2},
		{"t": "Wire the Designer bank", "done": e.d.v == 2},
		{"t": "Main, Bed and Designer switches on", "done": B.main and B.fuse and B.sw.b and B.sw.d and e.b.v == 2 and e.d.v == 2},
	])

func _shock() -> void:
	G.flash(); face("stern", 3); G.audio.zap(0.8)
	hint("A jolt runs up your arm and your fingers go numb. “The main switch!” the Officer shouts. “The main switch first, or it will cook us both.”")

func _battery_status() -> Dictionary:
	var B := battery_state(); var e := battery_eval(B)
	_battery_steps()
	if bp_done: return e
	if not B.fuse:
		hint("The fuse is burnt black. Pull it out of its holder, and press in a spare from the clip inside the lid." if not B.fuse_out else "The holder is empty. A spare from the clip inside the lid."); return e
	if B.main and B.fuse and B.sw.b and B.sw.d and e.b.v == 2 and e.d.v == 2:
		bp_done = true
		hint("Both needles stand in the red. Under the cotton wool the Bed begins to hum, and far overhead the Designer ticks.")
		face("delighted", 4); later(2.2, func(): close_panel("wired")); _battery_steps(); return e
	if not B.main: return e
	var msgs := []
	if e.clash: msgs.append("Both needles twitch and fall back: the Bed and the Designer are drawing on the same jar.")
	for x in ["b", "d"]:
		if not B.sw[x] or e.clash: continue
		var v: int = e[x].v; var n: String = BANK_NAME[x]
		if v == 0: msgs.append("The %s needle does not stir. Its circuit is open somewhere." % n)
		elif v < 0: msgs.append("The %s needle kicks backwards. Its leads are the wrong way round." % n)
		elif v == 1: msgs.append("The %s needle lifts and stops short of the red. One jar is not enough." % n)
		elif v > 2: msgs.append("The %s needle slams past the red and something smells of hot cotton. Too many jars." % n)
		else: msgs.append("The %s needle stands in the red." % n)
	if not msgs.is_empty(): hint(" ".join(msgs))
	else: hint("The main switch is closed and the crate is live. The Bed and Designer switches are still open.")
	return e

func _end_pos(v) -> Vector2: return term_pos(v) if on_term(v) else v

func _wire_pts(w: Dictionary) -> PackedVector2Array:
	var p1: Vector2; var p2: Vector2
	if w.has("lead"):
		p1 = w.anchor; p2 = _end_pos(w.end)
	else:
		p1 = _end_pos(w.a); p2 = _end_pos(w.b)
	if bp_dragging != null and is_same(bp_dragging.w, w):
		if w.has("lead"): p2 = bp_dragging.p
		elif bp_dragging.k == "a": p1 = bp_dragging.p
		else: p2 = bp_dragging.p
	var up := p1.y < 200 and p2.y < 200
	var loose := p1.y > 300 and p2.y > 300
	var dy := (-55 - absf(p2.x - p1.x) * 0.06) if up else (14.0 if loose else 40.0)
	var c1 := Vector2(p1.x + (70 if p1.x < 360 else -70), p1.y) if w.has("lead") else Vector2(p1.x, p1.y + dy)
	var c2 := Vector2(p2.x, p2.y + dy)
	var pts := PackedVector2Array()
	for i in 25:
		var u := i / 24.0
		var a := p1.lerp(c1, u); var b := c1.lerp(c2, u); var c := c2.lerp(p2, u)
		pts.append(a.lerp(b, u).lerp(b.lerp(c, u), u))
	return pts

func _occupied(t: String, w: Dictionary, k: String) -> bool:
	for o in battery_state().wires:
		for kk in wire_ends(o):
			if o[kk] is String and o[kk] == t and not (is_same(o, w) and kk == k): return true
	return false

func _place_end(w: Dictionary, k: String, t: String) -> void:
	if _occupied(t, w, k):
		hint("There is already a lead on that terminal. One to a terminal."); G.audio.click(0.3, 0.7)
		if on_term(w[k]): return
		w[k] = Vector2(term_pos(t).x, 368); return
	w[k] = t; hint("You screw the lead down tight."); G.audio.tick(1.0, 0.8)

func _gauge(v: PanelView, cx: float, label: String, val: float) -> void:
	var c := Vector2(cx, 104)
	var pts := PackedVector2Array([c])
	for i in 33: pts.append(c + Vector2(-cos(i / 32.0 * PI), -sin(i / 32.0 * PI)) * 70)
	v.cv.draw_colored_polygon(pts, Color("#c9a23e"))
	var face_ := PackedVector2Array([c + Vector2(0, -4)])
	for i in 33: face_.append(c + Vector2(0, -4) + Vector2(-cos(i / 32.0 * PI), -sin(i / 32.0 * PI)) * 62)
	v.cv.draw_colored_polygon(face_, Color("#f2ead4"))
	var cc := Vector2(cx, 100)
	for i in 21:
		var a := -1.3 + i / 20.0 * 2.5
		var big := i % 5 == 0
		v.cv.draw_line(cc + Vector2(sin(a), -cos(a)) * 56, cc + Vector2(sin(a), -cos(a)) * (46.0 if big else 51.0), Color("#2a1d12"), 1.8 if big else 1.0, true)
	var arc := PackedVector2Array()
	for i in 11: arc.append(cc + Vector2(sin(lerpf(0.5, 0.95, i / 10.0)), -cos(lerpf(0.5, 0.95, i / 10.0))) * 56)
	v.cv.draw_polyline(arc, Color("#a02a17"), 7.0, true)
	v.t_label(Vector2(cx, 68), "Galvanometer", Color("#3a2a1c"), 9, HORIZONTAL_ALIGNMENT_CENTER, "serif_italic")
	var a2 := clampf(-1.0 + val * 1.68, -1.3, 1.2)
	v.cv.draw_line(cc, cc + Vector2(sin(a2), -cos(a2)) * 54, Color("#1a120b"), 2.4, true)
	v.brass_disc(cc, 6)
	v.t_label(Vector2(cx, 124), label, Color("#d6c9a8"), 11, HORIZONTAL_ALIGNMENT_CENTER)

## a knife switch: grab its black handle and throw it down (closed) or up (open)
func _knife(v: PanelView, id: String, x: float, y: float, closed: bool, label: String, toggle: Callable) -> void:
	v.shadow_rect(Rect2(x - 32, y - 9, 64, 18), Color("#2c2a28"))
	v.cv.draw_rect(Rect2(x - 24, y - 16, 8, 10), Color("#c9a23e")); v.cv.draw_rect(Rect2(x + 16, y - 16, 8, 10), Color("#c9a23e"))
	var piv := Vector2(x - 20, y - 11)
	var a := 0.0 if closed else -1.1
	if bp_knife != null and bp_knife.id == id: a = bp_knife.a
	var tip := piv + Vector2(cos(a), sin(a)) * 42
	v.cv.draw_line(piv, tip, Color("#4a2a10"), 7.0, true)
	v.cv.draw_line(piv, tip, Color("#d98a52"), 4.5, true)
	v.brass_disc(piv, 3.5)
	v.brass_disc(tip, 6, "black")
	v.t_label(Vector2(x, y - 30), label + (" · ON" if closed else " · OFF"), Color("#d6c9a8"), 10, HORIZONTAL_ALIGNMENT_CENTER)
	v.hit_circle(tip, 14, func(): hint("Take the handle and throw it."), PanelView.drag(
		func(q): bp_knife = {"id": id, "a": a},
		func(q):
			bp_knife.a = clampf(atan2(q.y - piv.y, q.x - piv.x), -1.15, 0.0); v.refresh(),
		func(_q, moved):
			var want: bool = bp_knife.a > -0.55
			bp_knife = null
			if moved and want != closed:
				G.audio.click(1.0, 0.85); toggle.call()
			elif not moved: hint("Take the handle and throw it.")
			v.refresh()))

func _fuse_glass(v: PanelView, c: Vector2, good: bool) -> void:
	v.cv.draw_rect(Rect2(c.x - 20, c.y - 8, 40, 16), Color(0.88, 0.92, 0.93, 0.55) if good else Color(0.16, 0.12, 0.09, 0.9))
	if good:
		var zz := PackedVector2Array()
		for i in 17: zz.append(Vector2(c.x - 18 + i * 2.25, c.y + (-2.5 if i % 4 == 1 else (2.5 if i % 4 == 3 else 0.0))))
		v.cv.draw_polyline(zz, Color("#9aa1a5"), 1.2, true)
	else: v.cv.draw_line(c + Vector2(-16, -4), c + Vector2(16, 4), Color(0, 0, 0, 0.6), 4.0, true)
	v.cv.draw_rect(Rect2(c.x - 26, c.y - 9, 6, 18), Color("#c9a23e")); v.cv.draw_rect(Rect2(c.x + 20, c.y - 9, 6, 18), Color("#c9a23e"))

func _battery_draw(v: PanelView) -> void:
	var p := P(); var B := battery_state(); var e := battery_eval(B)
	_gauge(v, 150, "BED", e.rb / 2.0); _gauge(v, 570, "DESIGNER", e.rd / 2.0)
	_knife(v, "main", 360, 86, B.main, "MAIN", func():
		if bp_done: return
		if not B.main and battery_eval(B).short and B.fuse:
			B.main = true; B.fuse = false; G.flash(); G.audio.zap(1.3); G.audio.squeak(0.6); face("wince", 2.5)
			hint("A crack and a fat blue spark: a jumper runs straight across one jar, plus to its own minus. The fuse has blown.")
			v.refresh(); _battery_steps(); return
		B.main = not B.main
		if not B.main: B.opened = true
		v.refresh()
		if not B.main: hint("You pull the main switch open. Now the wires can be touched."); _battery_steps()
		else: _battery_status())
	_knife(v, "b", 70, 158, B.sw.b, "BED", func():
		if bp_done: return
		B.sw.b = not B.sw.b; v.refresh(); _battery_status())
	_knife(v, "d", 650, 158, B.sw.d, "DESIGN.", func():
		if bp_done: return
		B.sw.d = not B.sw.d; v.refresh(); _battery_status())
	# the fuse holder: pull a burnt fuse out, push a spare in
	var holder := Vector2(360, 128)
	v.shadow_rect(Rect2(324, 116, 72, 24), Color("#1e1915"))
	for x0 in [328, 380]: v.cv.draw_rect(Rect2(x0, 118, 12, 20), Color("#8a6a2a"))
	if not B.fuse_out:
		var fc := holder
		if bp_item != null and bp_item.what == "fuse": fc = bp_item.p
		_fuse_glass(v, fc, B.fuse)
		v.hit_circle(fc, 20, func(): pass, PanelView.drag(
			func(q):
				if B.main: _shock(); return
				bp_item = {"what": "fuse", "p": q},
			func(q):
				if bp_item == null: return
				bp_item.p = q; v.refresh(),
			func(q, _m):
				if bp_item == null: return
				bp_item = null
				if q.distance_to(holder) > 34:
					if B.fuse: hint("A glass fuse, sound for now. You press it back.")
					else:
						B.fuse_out = true; G.audio.click(0.5, 1.3); hint("You work the burnt fuse out of its clips. It is black inside, and smells of it.")
				v.refresh(); _battery_steps()))
	v.t_label(Vector2(360, 156), "FUSE", Color("#d6c9a8"), 10, HORIZONTAL_ALIGNMENT_CENTER)
	# the clip of spares inside the lid
	var clip := Vector2(272, 44)
	v.shadow_rect(Rect2(clip.x - 34, clip.y - 16, 68, 34), Color("#2a221b"))
	v.t_label(clip + Vector2(0, 30), "SPARES · %d" % B.spares, Color("#d6c9a8"), 9, HORIZONTAL_ALIGNMENT_CENTER)
	for i in B.spares:
		var sc_ := clip + Vector2(-18 + i * 18, 0)
		if bp_item != null and bp_item.what == "spare" and i == B.spares - 1: sc_ = bp_item.p
		v.cv.draw_rect(Rect2(sc_.x - 5, sc_.y - 12, 10, 24), Color(0.88, 0.92, 0.93, 0.7))
		v.cv.draw_rect(Rect2(sc_.x - 6, sc_.y - 13, 12, 5), Color("#c9a23e")); v.cv.draw_rect(Rect2(sc_.x - 6, sc_.y + 8, 12, 5), Color("#c9a23e"))
	v.hit_rect(Rect2(clip.x - 36, clip.y - 18, 72, 38), func():
		if B.spares == 0:
			B.spares = 1; face("disappointed", 3)
			hint("The clip is empty. The Officer, without a word, takes one more fuse from his breast pocket and hands it to you.")
			v.refresh(), PanelView.drag(
		func(q):
			if B.spares <= 0:
				B.spares = 1; face("disappointed", 3)
				hint("The clip is empty. The Officer, without a word, takes one more fuse from his breast pocket and hands it to you.")
			bp_item = {"what": "spare", "p": q},
		func(q):
			if bp_item == null: return
			bp_item.p = q; v.refresh(),
		func(q, _m):
			bp_item = null
			if q.distance_to(holder) < 34:
				if B.main: _shock()
				elif B.fuse_out:
					B.fuse = true; B.fuse_out = false; B.spares -= 1; G.audio.click(0.7, 1.2)
					hint("You press the spare home. It seats with a small click.")
				elif not B.fuse: hint("Pull the burnt one out first.")
				else: hint("There is a sound fuse in the holder already.")
			v.refresh(); _battery_steps(); _battery_status()))
	# a requisition slip, tucked under the lid
	v.cv.draw_set_transform((Vector2(672, 64)) * v.sc(), 0.1, Vector2.ONE * v.sc())
	v.cv.draw_rect(Rect2(-26, -36, 52, 68), Color("#e9dfc6")); v.cv.draw_rect(Rect2(-26, -36, 52, 68), Color("#8a7458"), false, 1.0)
	for i in 6: v.cv.draw_line(Vector2(-20, -24 + i * 8), Vector2(18 - (i % 3) * 6, -24 + i * 8), Color(0.17, 0.125, 0.086, 0.45), 1.2)
	for c in [Vector2(-10, 18), Vector2(8, 12), Vector2(-4, 6)]: v.cv.draw_arc(c, 7, 0, TAU, 20, Color(0.6, 0.17, 0.1, 0.55), 1.6, true)
	v.cv.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * v.sc())
	v.hit_rect(Rect2(644, 26, 58, 74), func(): hint("A requisition slip for four new jars, tucked under the lid. Forwarded from the Second Office to the Fourth, returned to the Second, and stamped “Under consideration” three times, each stamp a different red. It is addressed to K., Land Surveyor. Nobody here knows who that is."))
	# the two banks
	v.cv.draw_rect(Rect2(356, 176, 8, 170), Color("#5a4028"))
	for bt in [[190, "BED BANK"], [530, "DESIGNER BANK"]]:
		v.shadow_rect(Rect2(bt[0] - 54, 345, 108, 16), Color("#c9a23e"))
		v.t_label(Vector2(bt[0], 357), bt[1], Color("#3a2810"), 10, HORIZONTAL_ALIGNMENT_CENTER)
	for j in 4:
		var x: float = JX[j]
		var is_dry: bool = j == 2 and not p.get("jarFull", false)
		v.cv.draw_rect(Rect2(x - 48, 334, 96, 8), Color(0, 0, 0, 0.45))
		var jar := StyleBoxFlat.new(); jar.bg_color = Color(0.75, 0.84, 0.76, 0.1); jar.border_color = Color(0.84, 0.91, 0.84, 0.75); jar.set_border_width_all(2); jar.set_corner_radius_all(12)
		v.cv.draw_style_box(jar, Rect2(x - 44, 202, 88, 134))
		if not is_dry:
			var acid := StyleBoxFlat.new(); acid.bg_color = Color(0.3, 0.55, 0.5, 0.85); acid.set_corner_radius_all(9)
			v.cv.draw_style_box(acid, Rect2(x - 41, 224, 82, 109))
			v.cv.draw_line(Vector2(x - 40, 224), Vector2(x + 40, 224), Color(0.86, 0.96, 0.9, 0.7), 1.5)
		else:
			for k in 8: v.cv.draw_circle(Vector2(x - 30 + (k * 23) % 60, 318 + (k % 3) * 5), 2 + k % 3, Color(0.92, 0.9, 0.84, 0.6))
		for px in [x - 24, x + 24]:
			v.cv.draw_rect(Rect2(px - 6, TY + 8, 12, 132), Color("#d8d3c6") if is_dry else Color("#77736c"))
			for k in 6: v.cv.draw_line(Vector2(px - 5, TY + 24 + k * 20), Vector2(px + 5, TY + 24 + k * 20), Color(0, 0, 0, 0.25), 1.0)
		v.cv.draw_rect(Rect2(x - 46, 196, 92, 12), Color("#241a12"))
		v.cv.draw_rect(Rect2(x - 40, 210, 8, 120), Color(1, 1, 1, 0.12))
		if is_dry:
			v.t_label(Vector2(x, 282), "DRY", ON_VEIL, 14, HORIZONTAL_ALIGNMENT_CENTER)
			v.hit_rect(Rect2(x - 44, 210, 88, 126), func():
				if p.get("canteen", false): hint("Tip the Soldier’s canteen into it.")
				else: close_panel("dry"))
	# wires
	for w in B.wires:
		var pts := _wire_pts(w)
		var sh := PackedVector2Array()
		for q in pts: sh.append(q + Vector2(0, 3))
		v.cv.draw_polyline(sh, Color(0, 0, 0, 0.45), 9.0, true)
		v.cv.draw_polyline(pts, w.color, 6.5, true)
		var hl := PackedVector2Array()
		for q in pts: hl.append(q + Vector2(-1, -1.5))
		v.cv.draw_polyline(hl, Color(1, 0.94, 0.86, 0.28), 1.8, true)
		if w.has("lead"):
			v.cv.draw_rect(Rect2(w.anchor.x - 9, w.anchor.y - 8, 18, 16), Color("#c9a23e"))
			v.cv.draw_circle(w.anchor, 3, Color("#2a1a0e"))
	for t in TERMS:
		var tp := term_pos(t)
		var plus: bool = t[2] == "+"
		v.brass_disc(tp + Vector2(0, 2), 14)
		v.brass_disc(tp, 10.5, "red" if plus else "black")
		v.t_label(tp + Vector2(0, 5), "+" if plus else "−", Color.WHITE, 14, HORIZONTAL_ALIGNMENT_CENTER)
		if t == "J1+" and B.crust > 0:
			for k in 7: v.cv.draw_circle(tp + Vector2(-9 + (k * 7) % 18, -8 + (k * 5) % 16), 3 + (k % 3) * 1.5, Color(0.95, 0.93, 0.89, 0.25 + B.crust * 0.2))
		var tt: String = t
		v.hit_circle(tp, 12, func(): _term_click(tt))
	# wire ends: drag them onto terminals (or click one, then click its terminal)
	for w in B.wires:
		for k in wire_ends(w):
			var ww: Dictionary = w; var kk: String = k
			var pos: Vector2 = _end_pos(w[k]) + (Vector2(0, -14) if on_term(w[k]) else Vector2.ZERO)
			if bp_dragging != null and is_same(bp_dragging.w, w) and bp_dragging.k == k: pos = bp_dragging.p
			var is_sel: bool = bp_sel != null and is_same(bp_sel.w, w) and bp_sel.k == k
			v.brass_disc(pos, 8.5)
			v.cv.draw_arc(pos, 8.5, 0, TAU, 24, Color("#f5e3a0") if is_sel else w.color, 4.0 if is_sel else 3.0, true)
			v.hit_circle(pos, 11, func(): pass, PanelView.drag(
				func(_p):
					if bp_done: return
					if B.main: _shock(),
				func(q: Vector2):
					if bp_done or B.main: return
					bp_dragging = {"w": ww, "k": kk, "p": Vector2(clampf(q.x, 14, 706), clampf(q.y, 14, 380))}
					v.refresh(),
				func(q: Vector2, moved: bool):
					if bp_done or B.main:
						bp_dragging = null; return
					bp_dragging = null
					if not moved:
						var was: bool = bp_sel != null and is_same(bp_sel.w, ww) and bp_sel.k == kk
						bp_sel = null if was else {"w": ww, "k": kk}
						hint("Now touch it to the terminal it should go to." if bp_sel != null else "")
						v.refresh(); return
					var best = null; var bd := 26.0
					for t in TERMS:
						var dd := term_pos(t).distance_to(q)
						if dd < bd: bd = dd; best = t
					if best != null: _place_end(ww, kk, best)
					else: ww[kk] = Vector2(clampf(q.x, 14, 706), clampf(q.y, 14, 380))
					v.refresh(); _battery_status()))
	# what you have to hand: the Officer's rag, the Soldier's canteen
	v.cv.draw_rect(Rect2(12, 398, 696, 36), Color(0, 0, 0, 0.22))
	v.t_label(Vector2(22, 421), "TO HAND", Color("#b8ab94"), 9)
	var spots := {"rag": Vector2(140, 416), "canteen": Vector2(240, 416)}
	if p.get("rag", false): _tool_item(v, "rag", spots.rag)
	if p.get("canteen", false) and not p.get("jarFull", false): _tool_item(v, "canteen", spots.canteen)
	if not p.get("rag", false) and not p.get("canteen", false): v.t_label(Vector2(90, 421), "nothing but your hands", Color(0.72, 0.67, 0.58, 0.6), 10)

func _tool_item(v: PanelView, what: String, home: Vector2) -> void:
	var p := P(); var B := battery_state()
	var c := home
	if bp_item != null and bp_item.what == what: c = bp_item.p
	if what == "rag":
		var pts := PackedVector2Array([c + Vector2(-16, -10), c + Vector2(12, -14), c + Vector2(18, 6), c + Vector2(2, 14), c + Vector2(-18, 8)])
		v.cv.draw_colored_polygon(pts, Color("#b9ad94"))
		v.cv.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#6d6250"), 1.0, true)
		v.cv.draw_line(c + Vector2(-10, -4), c + Vector2(10, 2), Color(0.3, 0.25, 0.15, 0.5), 2.0)
	else:
		v.cv.draw_circle(c + Vector2(0, 2), 13, Color("#556048"))
		v.cv.draw_arc(c + Vector2(0, 2), 13, 0, TAU, 24, Color("#2c3324"), 1.5, true)
		v.cv.draw_rect(Rect2(c.x - 3, c.y - 16, 6, 7), Color("#8a8a80"))
	v.t_label(home + Vector2(0, 30), "rag" if what == "rag" else "canteen", Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_CENTER)
	v.hit_circle(c, 20, func(): pass, PanelView.drag(
		func(q): bp_item = {"what": what, "p": q, "rub": 0.0, "last": q},
		func(q):
			if bp_item == null: return
			if what == "rag" and B.crust > 0 and q.distance_to(term_pos("J1+")) < 22:
				var rubbed: float = q.distance_to(bp_item.last)
				if int((bp_item.rub + rubbed) / 40.0) != int(bp_item.rub / 40.0): G.audio.scrub(0.7)
				bp_item.rub += rubbed
				if bp_item.rub > 140.0:
					bp_item.rub = 0.0; B.crust -= 1; G.audio.scrub(1.2)
					hint("You scrub. White salt flakes away. More." if B.crust else "The brass shows through, bright as the day it was made.")
					_battery_status()
			bp_item.last = q; bp_item.p = q; v.refresh(),
		func(q, _m):
			bp_item = null
			if what == "canteen":
				var jx: float = JX[2]
				if absf(q.x - jx) < 50 and q.y > 180 and q.y < 340:
					p.jarFull = true; G.audio.pour(1.0)
					hint("You tip the Soldier’s water into the jar. It hisses, and the salt on the plates darkens.")
					_battery_status()
			elif what == "rag" and q.distance_to(term_pos("J1+")) < 30 and B.crust > 0:
				hint("Rub it back and forth over the terminal. Hard.")
			v.refresh()))

func _term_click(t: String) -> void:
	var p := P(); var B := battery_state()
	if bp_done: return
	if t == "J1+" and B.crust > 0 and bp_sel == null:
		if p.get("rag", false): hint("Crusted thick with white salt. Scrub it with the rag."); return
		hint("This terminal is crusted thick with white salt. Nothing will pass through it. You need something to scrub it with.")
		var has := false
		for c in btn_row.get_children():
			if c.has_meta("rag"): has = true
		if not has:
			var b := panel_btn("Ask the Officer for something to scrub with", func(): close_panel("rag"), false, true)
			b.set_meta("rag", true)
		return
	if bp_sel != null:
		if B.main: _shock(); bp_sel = null; pv.refresh(); return
		_place_end(bp_sel.w, bp_sel.k, t); bp_sel = null; pv.refresh(); _battery_status()

func prep_battery() -> bool:
	var st := stage()
	if st != "prepBattery" and st != "prepWater": return false
	var r = await battery_panel()
	if r == "wired": P().wired = true
	elif r == "rag":
		await G.say_p([
			N_("He pulls the rag from his pocket, the one he was wiping his hands on when you arrived. It is stiff with oil."),
			O_("My rag. The salt eats everything on this island. Scrub until you see brass.", {"look": "player", "expr": "pleased", "dur": 5}),
		])
		P().rag = true
		if P().has("bat"): P().bat.tool = "rag"
		await G.wait(300); prep_battery()
	elif r == "dry" and st == "prepBattery":
		G.say([O_("Dry? Then it wants water. Any water. The Soldier has a canteen.", {"arm": "point", "at": "soldier", "expr": "worried", "dur": 5})], func(): G.set_stage("prepWater"))
	return true

# =====================================================================================================
# 3 · the Designer
# =====================================================================================================

const AX := {"D": {"x": 110, "y": 200, "t": 12}, "A": {"x": 230, "y": 200}, "B": {"x": 297, "y": 120}, "R": {"x": 384, "y": 161, "t": 16}}
const GT := {"w18": 18, "s18": 18, "g8": 8, "g10": 10, "g14": 14, "g22": 22}
const MARK := 45.0
var gp_closing := false
var gp_anim := 0
var gp_drag = null      # {"what": "cog"|"oil"|"drawing"|"crank"|"lever", "id", "from", "p", "last", "jerk", "noted"}
const SHELF_Y := 362.0
const LEVER := Vector2(596, 236)

func _teeth(k: String) -> int:
	if AX[k].has("t"): return AX[k].t
	var a = P().ax[k]
	return GT[a] if a != null else 0

func _meshes() -> Dictionary:
	for pair in [["D", "A"], ["A", "B"], ["B", "R"]]:
		var a: String = pair[0]; var b: String = pair[1]
		var ta := _teeth(a); var tb := _teeth(b)
		if ta == 0 or tb == 0: return {"ok": false, "msg": "The drive turns, but nothing reaches the drum. An axle is empty."}
		var dist := Vector2(AX[a].x - AX[b].x, AX[a].y - AX[b].y).length()
		var need := 4.0 * (ta + tb)
		if absf(dist - need) > 3:
			return {"ok": false, "msg": ("The " + ("drum" if b == "R" else "%d-tooth cog" % tb) + " fouls its neighbour: too big, it will not seat.") if dist < need else ("The %d-tooth cog is too small: its teeth do not reach." % tb)}
	return {"ok": true}

func _mark_ang() -> float: return fposmod(P().spin.R + MARK, 360.0)
func _off() -> float: return fposmod(_mark_ang() + 90.0 + 540.0, 360.0) - 180.0
func _aligned() -> bool: return absf(_off()) <= 11.3
func _snap() -> void:
	if _aligned(): P().spin.R -= _off()

func _gear_steps() -> void:
	var p := P(); var m := _meshes()
	var dry := false
	for k in p.dry: if p.dry[k]: dry = true
	panel_steps([
		{"t": "Fit a pinion on the empty axle", "done": p.ax.B != null and (m.ok or p.ax.A == "w18")},
		{"t": "Replace the worn cog", "done": p.ax.A == "s18"},
		{"t": "Oil the dry bearings", "done": not dry},
		{"t": "Lay the drawing on the drum", "done": p.get("clipped", false)},
		{"t": "Crank the drum to its first line", "done": p.get("clipped", false) and _aligned()},
		{"t": "Pull the engaging lever", "done": gp_closing},
	])

func gear_panel():
	var p := P()
	if not p.has("ax"): p.ax = {"A": "w18", "B": null}
	if not p.has("tray"): p.tray = ["g10", "g8", "g22", "g14"]
	if not p.has("dry"): p.dry = {"B": true, "R": true}
	if not p.has("spin"): p.spin = {"D": 0.0, "A": 0.0, "B": 0.0, "R": 0.0}
	if p.get("spare", false) and not p.get("gotSpare", false):
		p.tray.append("s18"); p.gotSpare = true
	gp_closing = false; gp_drag = null
	open_panel("The Designer, front panel", "The new cog is bright as a coin. Lift the worn one off its axle and fit the new one." if p.get("spare", false) else "The drive turns the drum through two cogs. One axle is empty: its pinion has dropped into the tray. A gear only turns its neighbour if their teeth just meet. Drag cogs on and off the axles; turn the crank by its handle.", Vector2(640, 400), "gears")
	pv.painter = _gear_draw
	_gear_steps()
	panel_btn("Step back", func(): gp_anim += 1; close_panel(""), true)
	pv.refresh()
	if _straps_in_world(): _work("gears").attach()
	return await wait_panel()

## the Designer, the battery crate and the steering are worked by hand on the machine itself (designer_work.gd,
## battery_work.gd, steer_work.gd), each driving its panel here unseen
var works := {}
func _work(k: String) -> PanelWork:
	var w = works.get(k)
	if w == null or not is_instance_valid(w):
		w = {"gears": DesignerWork, "battery": BatteryWork, "steer": SteerWork}[k].new()
		w.name = k.capitalize() + "WorkView"; G.add_child(w); w.setup(G); works[k] = w
	return w

func _designer() -> PanelWork: return _work("gears")

## a repair is being done on the machine itself: its own camera is showing and its own words are up
func working_in_world() -> bool:
	if bed_work and is_instance_valid(bed_work) and bed_work.running: return true
	for k in works:
		var w = works[k]
		if w and is_instance_valid(w) and w.running: return true
	return false

func _gear_path(n: int, missing := []) -> PackedVector2Array:
	var r := n * 4.0; var ro := r + 6; var ri := r - 6; var w := TAU / n
	var pts := PackedVector2Array()
	for i in n:
		var a0 := i * w
		var R := ri if i in missing else ro
		for q in [[ri, a0], [R, a0 + w * 0.18], [R, a0 + w * 0.5], [ri, a0 + w * 0.68]]:
			pts.append(Vector2(cos(q[1]), sin(q[1])) * q[0])
	return pts

## a cog drawn anywhere at any scale
func _draw_cog(v: PanelView, c: Vector2, n: int, id, rot: float, sc := 1.0, dim := false) -> void:
	var prof := _gear_path(n, [2, 3, 4] if id == "w18" else [])
	var xf := PackedVector2Array(); var sh := PackedVector2Array()
	for q in prof:
		xf.append(c + q.rotated(rot) * sc); sh.append(c + q.rotated(rot) * sc + Vector2(0, 2.5))
	v.cv.draw_colored_polygon(sh, Color(0, 0, 0, 0.5))
	var fill := Color("#f0cc62") if id == "s18" else (Color("#a58446") if (dim or id == "w18") else Color("#d2ab48"))
	v.cv.draw_colored_polygon(xf, fill)
	xf.append(xf[0]); v.cv.draw_polyline(xf, Color("#4a3412"), 1.6 * maxf(sc, 0.6), true)
	v.cv.draw_arc(c, (n * 4 - 9) * sc, 0, TAU, 48, Color(0.24, 0.16, 0.04, 0.35), 1.5, true)
	if n >= 12:
		for h in 5:
			var ah := h / 5.0 * TAU + rot
			v.cv.draw_circle(c + Vector2(cos(ah), sin(ah)) * n * 2.3 * sc, n * 0.75 * sc, Color("#2a2119"))
	v.brass_disc(c, maxf(7, n * 1.3) * sc)
	if id == "w18":
		for d in 12:
			var ad := d / 12.0 * TAU
			v.cv.draw_arc(c, n * 2.6 * sc, ad, ad + 0.15, 3, Color(0.16, 0.1, 0.04, 0.35), 6.0 * sc)

func _gear_draw(v: PanelView) -> void:
	var p := P()
	for i in range(1, 6):
		v.screw(Vector2(16 + i * 99, 16), 3.5); v.screw(Vector2(16 + i * 99, 304), 3.5)
	if p.get("clipped", false):
		v.shadow_rect(Rect2(470, 70, 140, 190), Color("#efe6d2"))
		for i in 9:
			var pts := PackedVector2Array()
			for s in 21:
				var u := s / 20.0
				pts.append(Vector2(482 + u * 114, 92 + i * 18 + sin(u * TAU) * 4))
			v.cv.draw_polyline(pts, Color(0.17, 0.125, 0.086, 0.55), 1.4, true)
		v.cv.draw_line(Vector2(448, 161), Vector2(470, 165), Color("#6d6a62"), 3.0)
	for k in ["D", "A", "B", "R"]:
		var a: Dictionary = AX[k]
		var c := Vector2(a.x, a.y)
		var n := _teeth(k)
		var id = null if AX[k].has("t") else p.ax[k]
		var lifted: bool = gp_drag != null and gp_drag.what == "cog" and gp_drag.get("from", "") == k
		if n > 0 and not lifted:
			_draw_cog(v, c, n, id, deg_to_rad(p.spin[k]), 1.0, k == "R")
			if k == "R":
				var am := deg_to_rad(MARK + p.spin[k])
				v.cv.draw_line(c, c + Vector2(cos(am), sin(am)) * 60, Color("#9a2c1b"), 5.0, true)
		if p.dry.get(k, false):
			for rr in range(16, 8, -2): v.cv.draw_arc(c, rr, 0, TAU, 24, Color(0.71, 0.34, 0.12, 0.3), 2.0, true)
			v.cv.draw_circle(c, 5, Color("#7a3c18"))
		else: v.brass_disc(c, 5, "steel")
		if gp_drag != null and gp_drag.what == "oil" and gp_drag.get("over", "") == k: continue
		var lbl: String = "DRIVE" if k == "D" else ("DRUM" if k == "R" else ("%dt" % n if n > 0 and not lifted else "empty"))
		v.t_label(Vector2(a.x, a.y + (-52 if k == "B" else 92)), lbl, Color("#cbbf9f"), 12, HORIZONTAL_ALIGNMENT_CENTER)
		var kk: String = k
		if (k == "A" or k == "B") and n > 0:
			# lift a cog off its axle
			v.hit_circle(c, n * 4.0, func(): pass, PanelView.drag(
				func(q):
					gp_drag = {"what": "cog", "id": p.ax[kk], "from": kk, "p": q}; G.audio.tick(0.6, 0.8),
				func(q): gp_drag.p = q; v.refresh(),
				func(q, moved):
					var d = gp_drag; gp_drag = null
					if moved: _drop_cog(d.id, d.from, q)
					else: hint("Drag it off the axle to lift it.")
					v.refresh()))
		elif k == "R" or k == "D":
			v.hit_circle(c, 30, func(): hint("The drum, with its red mark for the first line." if kk == "R" else "The drive. It turns when the Bed turns, or when you crank it."))
	v.cv.draw_colored_polygon(PackedVector2Array([Vector2(384, 82), Vector2(375, 68), Vector2(393, 68)]), Color("#efe7d6"))
	v.t_label(Vector2(384, 60), "FIRST LINE", Color("#cbbf9f"), 10, HORIZONTAL_ALIGNMENT_CENTER)
	# the crank on the drive: take the handle and turn it round
	var D := Vector2(AX.D.x, AX.D.y)
	var ca := deg_to_rad(p.spin.D)
	var hp := D + Vector2(cos(ca), sin(ca)) * 58
	v.cv.draw_line(D, hp, Color(0, 0, 0, 0.4), 9.0, true); v.cv.draw_line(D, hp, Color("#6d6a62"), 6.0, true)
	v.cv.draw_circle(hp, 10, Color("#3e2c1c")); v.cv.draw_circle(hp - Vector2(3, 3), 5, Color("#7a5a3a"))
	v.hit_circle(hp, 16, func(): pass, PanelView.drag(
		func(q): gp_drag = {"what": "crank", "last": PanelView.ang(D, q), "jerk": 0.0, "noted": false},
		func(q):
			# a turn is only believed a sensible way out from the axle and in hand-sized steps (never a leap of the cursor)
			var a := PanelView.ang(D, q)
			var turned: float = PanelView.dang(gp_drag.last, a)
			var out: float = q.distance_to(D)
			if out > 14.0 and out < 220.0 and absf(turned) <= 60.0: _crank_delta(turned)
			gp_drag.last = a; v.refresh(),
		func(_q, moved):
			gp_drag = null
			if moved: _crank_release()
			else: hint("Take the handle and turn it round.")
			v.refresh()))
	# the engaging lever
	var la := deg_to_rad(-60.0)
	if gp_drag != null and gp_drag.what == "lever": la = deg_to_rad(gp_drag.a)
	elif gp_closing: la = deg_to_rad(20.0)
	var lt := LEVER + Vector2(cos(la), sin(la)) * 52
	v.shadow_rect(Rect2(LEVER.x - 12, LEVER.y - 10, 24, 20), Color("#2a221b"))
	v.cv.draw_line(LEVER, lt, Color("#d9c38a"), 7.0, true)
	v.brass_disc(lt, 8, "black")
	v.t_label(LEVER + Vector2(0, 40), "ENGAGE", Color("#cbbf9f"), 10, HORIZONTAL_ALIGNMENT_CENTER)
	v.hit_circle(lt, 16, func(): pass, PanelView.drag(
		func(q): gp_drag = {"what": "lever", "a": -60.0},
		func(q): gp_drag.a = clampf(rad_to_deg(atan2(q.y - LEVER.y, q.x - LEVER.x)), -60.0, 20.0); v.refresh(),
		func(_q, _m):
			var pulled: bool = gp_drag.a > 0.0
			gp_drag = null
			if pulled: _engage()
			else: hint("Pull the lever right down.")
			v.refresh()))
	# the tray: loose cogs, the oil can, the drawing, and two things that are not cogs
	v.cv.draw_rect(Rect2(12, 322, 616, 72), Color(0.05, 0.04, 0.03, 0.55))
	v.t_label(Vector2(22, 336), "TRAY", Color("#b8ab94"), 9)
	var x := 60.0
	for g in p.tray:
		var gid: String = g
		var home := Vector2(x, SHELF_Y + 4)
		x += 64
		if gp_drag != null and gp_drag.what == "cog" and gp_drag.get("from", "") == "tray" and gp_drag.id == gid: continue
		_draw_cog(v, home, GT[g], gid, 0.0, 0.32)
		v.t_label(home + Vector2(0, 32), "%d%s" % [GT[g], " worn" if g == "w18" else (" new" if g == "s18" else "")], Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_CENTER)
		v.hit_circle(home, 24, func(): pass, PanelView.drag(
			func(q):
				gp_drag = {"what": "cog", "id": gid, "from": "tray", "p": q}; G.audio.tick(0.5, 1.2),
			func(q): gp_drag.p = q; v.refresh(),
			func(q, _m):
				var d = gp_drag; gp_drag = null
				_drop_cog(d.id, "tray", q); v.refresh()))
	# oddities
	var apple := Vector2(x + 6, SHELF_Y + 2); x += 52
	v.cv.draw_circle(apple, 9, Color("#6b4a2a")); v.cv.draw_circle(apple + Vector2(-2, -2), 4, Color("#8a6640")); v.cv.draw_line(apple + Vector2(0, -9), apple + Vector2(2, -14), Color("#3a2a1a"), 2.0)
	v.hit_circle(apple, 14, func(): hint("A small dried apple core, wedged in the corner of the tray, shrivelled hard as wood. It has been here a long time. Nobody has thought to remove it."))
	var spool := Vector2(x + 6, SHELF_Y + 2); x += 56
	var star := PackedVector2Array()
	for i in 10: star.append(spool + Vector2(cos(i / 10.0 * TAU - PI / 2), sin(i / 10.0 * TAU - PI / 2)) * (13.0 if i % 2 == 0 else 6.0))
	v.cv.draw_colored_polygon(star, Color("#8a7a62")); v.cv.draw_line(spool + Vector2(-12, 6), spool + Vector2(12, -6), Color("#5a4a36"), 2.5)
	v.hit_circle(spool, 15, func(): hint("A flat, star-shaped spool wound with old, knotted bits of thread, a little crossbar through its middle. It fits no axle and belongs to no machine. When you touch it, it laughs: a sound like dry leaves."))
	_draw_oil(v)
	if not p.get("clipped", false):
		var dh := Vector2(590, SHELF_Y)
		var dc := dh
		if gp_drag != null and gp_drag.what == "drawing": dc = gp_drag.p
		v.shadow_rect(Rect2(dc.x - 14, dc.y - 18, 28, 36), Color("#efe6d2"))
		for i in 4: v.cv.draw_line(dc + Vector2(-9, -10 + i * 7), dc + Vector2(9, -12 + i * 7), Color(0.17, 0.125, 0.086, 0.55), 1.0)
		v.t_label(dh + Vector2(0, 32), "drawing", Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_CENTER)
		if gp_drag == null or gp_drag.what != "drawing":
			v.hit_circle(dh, 20, func(): pass, PanelView.drag(
				func(q): gp_drag = {"what": "drawing", "p": q},
				func(q): gp_drag.p = q; v.refresh(),
				func(q, _m):
					gp_drag = null
					if q.distance_to(Vector2(AX.R.x, AX.R.y)) < 80 or Rect2(450, 60, 170, 210).has_point(q):
						p.clipped = true; G.audio.rustle(1.0)
						hint("You clip the old Commandant’s drawing around the drum. The paper is soft as cloth. Now the drum must be cranked round to its first line.")
						_gear_steps()
					v.refresh()))
	# whatever is in your hand follows it
	if gp_drag != null and gp_drag.what == "cog": _draw_cog(v, gp_drag.p, GT[gp_drag.id], gp_drag.id, 0.0, 0.9)

# ---------- the oil can: carry it over a dry bearing and hold it there; the oil runs down the spout ----------

const OIL_HOME := Vector2(530, SHELF_Y)
const OIL_SPOUT := Vector2(29, -17)      # the spout's tip, from the can's centre
const OIL_TILT := 0.95
const POUR_SECS := 0.9
const OIL_HELD := 1.4                    # the can drawn larger once it is in your hand

func _bearing_under(q: Vector2) -> String:
	var best := ""; var bd := 46.0
	for k in ["B", "R", "A", "D"]:
		var d := q.distance_to(Vector2(AX[k].x, AX[k].y))
		if d < bd: bd = d; best = k
	return best

func _any_dry() -> bool:
	for k in P().dry: if P().dry[k]: return true
	return false

## a machinist's oiler: a squat cone of tin with a long thin spout and a thumb-loop handle at the back
func _draw_can(v: PanelView, at: Vector2, tilt: float, level: float, scale := 1.0, ghost := false) -> void:
	var c_tin := Color("#5d6a4a"); var c_light := Color("#76835e"); var c_dark := Color("#46503a"); var c_handle := Color("#2c3024")
	var c_spout := Color("#a3a9ab"); var c_shadow := Color(0, 0, 0, 0.4)
	if ghost:
		# only an outline of where it belongs, like a shape painted on a tool board
		c_tin = Color(0.72, 0.67, 0.58, 0.16); c_light = c_tin; c_dark = Color(0.72, 0.67, 0.58, 0.28); c_handle = c_dark
		c_spout = c_dark; c_shadow = Color(0, 0, 0, 0)
	v.cv.draw_set_transform(at * v.sc(), tilt, Vector2.ONE * v.sc() * scale)
	v.cv.draw_arc(Vector2(-15, 3), 7, PI * 0.55, PI * 1.5, 14, c_handle, 3.5, true)                  # the handle
	var body := PackedVector2Array([Vector2(-14, 14), Vector2(14, 14), Vector2(7, -5), Vector2(-7, -5)])
	var sh := PackedVector2Array()
	for q in body: sh.append(q + Vector2(1.5, 2.5))
	v.cv.draw_colored_polygon(sh, c_shadow)
	v.cv.draw_colored_polygon(body, c_tin)
	if not ghost:
		v.cv.draw_colored_polygon(PackedVector2Array([Vector2(-14, 14), Vector2(-7, -5), Vector2(-3, -5), Vector2(-7, 14)]), c_light)
	v.cv.draw_rect(Rect2(-15, 11, 30, 4), c_dark)                                                    # the base rim
	if not ghost:
		# a slot in the tin shows how much oil is left
		v.cv.draw_rect(Rect2(1, -1, 5, 12), Color("#1b1a14"))
		if level > 0.0: v.cv.draw_rect(Rect2(1, 11 - 12 * level, 5, 12 * level), Color("#c8932c"))
	else:
		var outline := body.duplicate(); outline.append(body[0])
		v.cv.draw_polyline(outline, Color(0.72, 0.67, 0.58, 0.45), 1.2, true)
	v.cv.draw_circle(Vector2(0, -6), 5, c_dark)                                                      # the cap
	v.cv.draw_line(Vector2(2, -8), OIL_SPOUT, c_shadow, 4.5, true)
	v.cv.draw_line(Vector2(2, -8), OIL_SPOUT, c_spout, 2.6, true)
	v.cv.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * v.sc())

func _draw_oil(v: PanelView) -> void:
	var p := P()
	var holding: bool = gp_drag != null and gp_drag.what == "oil"
	var tsec := U.now_ms() / 1000.0
	# the dry bearings: rust in them, marked; picked out while the can is in your hand
	for k in p.dry:
		if not p.dry[k]: continue
		var c := Vector2(AX[k].x, AX[k].y)
		if holding:
			var pulse := 0.5 + 0.5 * sin(tsec * 6.0)
			v.cv.draw_arc(c, 19 + pulse * 3, 0, TAU, 32, Color(0.96, 0.75, 0.35, 0.5 + 0.4 * pulse), 2.5, true)
		v.cv.draw_rect(Rect2(c.x - 17, c.y + 20, 34, 15), Color(0.1, 0.07, 0.05, 0.85))
		v.t_label(c + Vector2(0, 31), "DRY", RUST_LIGHT, 10, HORIZONTAL_ALIGNMENT_CENTER)
	if not p.has("oil"):
		# where it will go, and where it is
		if _any_dry():
			var o := OIL_HOME
			_draw_can(v, o, 0.0, 0.0, 1.0, true)
			v.t_label(o + Vector2(0, 32), "on the sand", Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_CENTER)
			v.hit_circle(o, 20, func(): hint("The oil can is down on the sand, by the brass wheel. Climb down and fetch it."))
		return
	var level := clampf(p.oil / 3.0, 0.0, 1.0)
	if not holding:
		_draw_can(v, OIL_HOME, 0.0, level)
		v.t_label(OIL_HOME + Vector2(0, 32), "oil can", Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_CENTER)
		v.hit_circle(OIL_HOME, 22, func(): pass, PanelView.drag(
			func(q):
				gp_drag = {"what": "oil", "p": q, "over": "", "pour": 0.0, "poured": false}
				if _any_dry(): hint("Carry it over a bearing marked DRY and hold it there.")
				_pour_loop(),
			func(q): _oil_move(q); v.refresh(),
			func(_q, _m):
				var d = gp_drag; gp_drag = null
				if d != null and not d.poured and _any_dry():
					hint("Hold the can over a bearing marked DRY, and keep it there while the oil runs down the spout.")
				v.refresh()))
		return
	# in your hand: over a bearing it tips, spout above it; elsewhere it follows the cursor upright
	var k: String = gp_drag.over
	if k == "":
		_draw_can(v, gp_drag.p, -0.15, level, OIL_HELD)
		return
	var bc := Vector2(AX[k].x, AX[k].y)
	var tip := bc + Vector2(0, -30)
	_draw_can(v, tip - (OIL_SPOUT * OIL_HELD).rotated(OIL_TILT), OIL_TILT, level, OIL_HELD)
	var pouring: bool = p.dry.get(k, false) and p.oil > 0
	if pouring:
		for i in 3:
			var ph := fposmod(tsec * 2.6 + i / 3.0, 1.0)
			var dp := tip.lerp(bc + Vector2(0, -4), ph)
			v.cv.draw_circle(dp, 4.8, Color(0.1, 0.06, 0.02, 0.6)); v.cv.draw_circle(dp, 3.8, Color("#e8ac3c"))
			v.cv.draw_circle(dp + Vector2(-1.2, -1.2), 1.2, Color(1, 0.93, 0.7, 0.9))
		# how far the bearing has filled: a dark well, a bright ring of oil creeping round it, a glint
		v.cv.draw_arc(bc, 14, 0, TAU, 36, Color(0.08, 0.05, 0.03, 0.85), 9.0, true)
		v.cv.draw_arc(bc, 14, -PI / 2, -PI / 2 + TAU * gp_drag.pour, 36, Color("#f2b444"), 6.5, true)
		var ga: float = -PI / 2 + TAU * gp_drag.pour
		v.cv.draw_circle(bc + Vector2(cos(ga), sin(ga)) * 14, 3.4, Color(1, 0.92, 0.66))

func _oil_move(q: Vector2) -> void:
	var p := P()
	gp_drag.p = q
	var k := _bearing_under(q)
	if k == gp_drag.over: return
	gp_drag.over = k; gp_drag.pour = 0.0
	if k == "": return
	if p.dry.get(k, false): hint("Hold it there. The oil runs slowly down the spout.")
	else: hint("That bearing is clean and bright already. It needs no oil.")

## while the can is held over a dry bearing, the oil runs in; a full bearing takes one of the can's three drops
func _pour_loop() -> void:
	var gen := panel_generation
	var last := U.now_ms()
	while open and gen == panel_generation and gp_drag != null and gp_drag.what == "oil":
		await G.get_tree().process_frame
		if gp_drag == null or gp_drag.what != "oil": break
		var now := U.now_ms(); var dt := (now - last) / 1000.0; last = now
		var k: String = gp_drag.over
		if k != "" and P().dry.get(k, false):
			var before: float = gp_drag.pour
			gp_drag.pour += dt / POUR_SECS
			if int(gp_drag.pour * 3.0) != int(before * 3.0) or before == 0.0: G.audio.drip(0.8)
			if gp_drag.pour >= 1.0:
				gp_drag.pour = 0.0; gp_drag.poured = true; _oil(k)
		pv.refresh()
	if open and gen == panel_generation: pv.refresh()

func _drop_cog(id: String, from: String, q: Vector2) -> void:
	var p := P()
	var target := ""
	for k in ["A", "B"]:
		if q.distance_to(Vector2(AX[k].x, AX[k].y)) < 48: target = k
	if from != "tray": p.ax[from] = null
	else: p.tray.erase(id)
	if target == "":
		p.tray.append(id); hint(""); G.audio.click(0.35, 1.3)      # set back down on the ledge
	else:
		var cur = p.ax[target]
		if cur != null: p.tray.append(cur)
		p.ax[target] = id
		G.audio.clank(0.28); G.audio.tick(0.8, 0.7)                # brass onto its axle
		var m := _meshes()
		hint("You slide it onto the axle." + ("" if m.ok else " " + m.msg) if p.ax.A != "w18" or target != "A" else "")
	_gear_steps()

func _oil(k: String) -> void:
	var p := P()
	if p.oil <= 0:
		var any_dry := false
		for kk in p.dry: if p.dry[kk]: any_dry = true
		if any_dry:
			p.oil = 1; face("disappointed", 3)
			hint("The can is empty. From below, the Officer passes up a tiny phial without a word: his last drop. There is no more on the island.")
		else: hint("The can is empty.")
		return
	if not p.dry.get(k, false): return
	p.oil -= 1
	p.dry[k] = false; G.audio.drip(1.0)
	hint("The oil sinks into the dry bearing, and the rust ring darkens and shines." + (" One bearing still dry." if _any_dry() else " Both bearings run wet now. Try the crank."))
	_gear_steps()

func _turn(deg: float) -> void:
	var s: Dictionary = P().spin
	s.D += deg; s.A -= deg * 12.0 / maxi(_teeth("A"), 1); s.B += deg * 12.0 / maxi(_teeth("B"), 1); s.R -= deg * 12.0 / 16.0

## turning the crank by hand
func _crank_delta(d: float) -> void:
	var p := P()
	if gp_closing or gp_drag == null: return
	var m := _meshes()
	if not m.ok:
		p.spin.D += d; _crank_tick(d, 36.0, 0.3, 1.4)       # (running free: light and quick)
		if not gp_drag.noted: gp_drag.noted = true; hint("The crank turns the drive, and nothing else. " + m.msg)
		return
	if p.ax.A == "w18":
		gp_drag.jerk += d
		if absf(gp_drag.jerk) < 8.0: p.spin.D += d
		elif not gp_drag.noted:
			gp_drag.noted = true; G.audio.squeak(0.8); hint("The crank jerks against something and stops. Missing teeth.")
		return
	_turn(d)
	var dry := false
	for k in p.dry: if p.dry[k]: dry = true
	_crank_tick(d, 22.0, 0.6, 0.85 if dry else 1.0)      # (the whole train turning: heavier, and lower while it runs dry)
	if dry and not gp_drag.noted:
		gp_drag.noted = true; G.audio.squeak(0.5); hint("Stiff. Something grinds as it turns: the bearings marked DRY." + ("" if P().has("oil") else " The oil can is down on the sand, by the brass wheel."))

## the cogs' teeth passing as the crank goes round: one tick for every `per` degrees
func _crank_tick(d: float, per: float, vol: float, pitch: float) -> void:
	if gp_drag == null: return
	var was: float = gp_drag.get("ticked", 0.0)
	gp_drag["ticked"] = was + absf(d)
	if int((was + absf(d)) / per) != int(was / per): G.audio.tick(vol, pitch)

func _crank_release() -> void:
	var p := P()
	_snap(); _gear_steps()
	if p.get("clipped", false) and _aligned(): hint("The red mark stands under the pointer: the first line.")

func _animate(rate: float, secs: float, after := Callable()) -> void:
	gp_anim += 1
	var me := gp_anim
	var t0 := U.now_ms()
	while true:
		await G.get_tree().process_frame
		if me != gp_anim or not open: return
		var e := (U.now_ms() - t0) / 1000.0
		var k := minf(1.0, e / 0.5)
		_turn(rate * k); pv.refresh()
		if e >= secs:
			if after.is_valid(): after.call()
			return

func _engage() -> void:
	var p := P()
	if gp_closing: return
	G.audio.click(1.0, 0.7)
	gp_anim += 1
	var m := _meshes()
	if not m.ok:
		hint(m.msg); face("disappointed", 3); return
	if p.ax.A == "w18":
		_animate(1.4, 0.45); G.audio.squeak(1.2); face("wince", 2.4)
		hint("It turns a quarter of a revolution, shrieks, and stops dead. Three teeth are sheared clean off the big cog.")
		if not p.get("spare", false):
			var has := false
			for c in btn_row.get_children(): if c.has_meta("call"): has = true
			if not has:
				var b := panel_btn("Call down to the Officer", func(): close_panel("callDown"), false, true)
				b.set_meta("call", true)
		return
	var dry := false
	for k in p.dry: if p.dry[k]: dry = true
	if dry:
		_animate(0.6, 1.2); G.audio.squeak(1.0); face("worried", 3)
		hint("The train turns, slowly, groaning, and slows to a stop. The bearings marked DRY have rust in them." + (" The oil can is down on the sand, by the brass wheel." if not p.has("oil") else " Carry the oil can over each one and hold it there."))
		return
	if not p.get("clipped", false):
		_animate(3.0, 1.4); hint("The train turns, smooth and quiet, but the drum turns empty. The drawing!"); return
	if not _aligned():
		face("stern", 3)
		hint("“From the first line!” the Officer calls up. “Always from the first line, or the sentence begins in the middle.” Crank the drum until its red mark meets the pointer.")
		return
	gp_closing = true; _gear_steps()
	_animate(3.0, 2.4, func(): close_panel("done"))
	later(2.9, func(): close_panel("done"))
	hint("The whole train turns, smooth and silent, and the drum carries the drawing round from its first line. Below, the Officer laughs out loud.")

func handkerchief() -> void:
	await G.say_p([
		N_("You call down: three teeth are gone from the big cog."),
		O_("Three teeth. I knew it. I have asked eleven times. Wait.", {"look": "player", "expr": "disappointed", "dur": 5}),
		N_("He climbs halfway up the ladder and holds something up to you: one of the ladies’ handkerchiefs from his collar, knotted. Inside, wrapped like a relic, is a new brass cog."),
		O_("I have kept it a year, for an emergency. This is an emergency.", {"look": "player", "expr": "proud", "dur": 5}),
	])
	P().spare = true
	await G.wait(300); prep_designer()

func prep_designer() -> bool:
	if stage() != "prepGears": return false
	if not G.player.up:
		G.say([N_("The Designer’s panel is three metres over your head. The ladder.")]); return true
	var r = await gear_panel()
	if r == "done":
		P().gears = "done"; G.S.cogFixed = true
	elif r == "callDown": handkerchief()
	return true

func prep_oil() -> bool:
	if stage() != "prepGears": return false
	var p := P()
	if p.has("oil"):
		G.say([N_("You already have it.")]); return true
	p.oil = 3; p.gtool = "oil"
	G.say([N_("You pick up the oil can. It is nearly empty: three drops, perhaps. There is no more on the island.")])
	return true

# =====================================================================================================
# 4 · the steering
# =====================================================================================================

var st_closing := false
var st_top := {}
var st_side := {}
var st_drag = null      # {"what": "wheel"|"carriage"|"screw"|"clamp", ...}
var st_wheel_ang := 0.0
const WHEEL_C := Vector2(563, 372)
const TRACK_Y := 372.0

func _level() -> bool: return P().tx == 0 and P().tz == 0

func _steer_steps() -> void:
	var p := P()
	panel_steps([
		{"t": "Level it with the corner screws", "done": _level()},
		{"t": "Lower it to three marks", "done": p.m == 3},
		{"t": "Bring it square over him", "done": p.xs == 0},
		{"t": "Tighten the clamp", "done": p.clamp and _level() and p.m == 3 and p.xs == 0},
	])

func _push() -> void:
	var p := P()
	# (only where it should be: the game leads the Harrow there, see _machine. It used to be put there on the spot.)
	G.S.prepHarrow = harrow_at(p.m, p.xs, p.tx, p.tz)

func _locked() -> bool:
	if P().clamp:
		hint("The clamp is tight. Nothing will move until you loosen it."); return true
	return false

func steer_panel():
	var p := P()
	if not p.has("m"):
		p.m = 0; p.xs = 2; p.tx = 3; p.tz = -1; p.clamp = false
	st_closing = false; st_drag = null
	open_panel("The brass wheel", "The drawing’s margin, in the old Commandant’s hand: “Nadeln — drei Striche.” Needles: three marks. Twist the corner screws to level the Harrow, turn the wheel to set the depth, slide the carriage square over him, and throw the clamp.", Vector2(716, 430), "steer")
	var in_world := _straps_in_world()
	if not in_world:
		st_top = shot(Rect2(14, 34, 300, 214), Vector2i(600, 428), Vector3(0.03, 4.6, 0), Vector3(0.03, 1.0, 0), Vector3(0, 0, -1), 34.0, 2.85)
		st_side = shot(Rect2(420, 34, 286, 214), Vector2i(572, 428), Vector3(0, 1.5, 2.7), Vector3(0, 1.5, 0), Vector3.UP, 30.0, 0.5)
		pv.painter = _steer_draw
	_push(); _steer_steps()
	panel_btn("Step back", func(): close_panel(""), true)
	pv.refresh(); later(0.2, pv.refresh)
	if in_world: _work("steer").attach()
	return await wait_panel()

func _move(dm: int, dx: int) -> void:
	var p := P()
	if st_closing or _locked(): return
	var m0: int = p.m; var x0: int = p.xs
	p.m = clampi(p.m + dm, 0, 5); p.xs = clampi(p.xs + dx, -3, 3)
	if p.m == m0 and p.xs == x0: return
	_push()
	G.audio.tick(0.9, 0.9 if dm != 0 else 1.25)
	G.app.wheel.rotation.x += (dm if dm != 0 else dx) * 0.7
	hint("")
	if p.m >= 4:
		flinch(1.6); face("stern", 3)
		hint("The needles prick. The man jerks against the straps. “Gently!” the Officer hisses. “The writing has not begun.”")
	pv.refresh(); _steer_steps()

## throwing the clamp is the last thing: it holds the Harrow wherever it is
func _clamp_thrown() -> void:
	var p := P()
	_steer_steps()
	if not _level(): hint("The clamp holds it, crooked. Look at the bubble: one side hangs lower and would write deeper. Loosen it and level it."); return
	if p.m < 3: hint("The clamp holds it in the air above him. The Officer shakes his head: lower. Loosen the clamp."); return
	if p.m > 3: hint("Too deep, and held there. Loosen the clamp and lift it."); return
	if p.xs != 0: hint("The Harrow would write on the cotton wool as much as on him. Loosen the clamp and bring it square."); return
	st_closing = true
	hint("Level, three marks, square over him, clamped. The needle points rest on his skin, every one of them, and go no further.")
	face("delighted", 4); later(1.7, func(): close_panel("set"))

func _steer_draw(v: PanelView) -> void:
	var p := P()
	var h: Node3D = G.app.harrow
	v.t_label(Vector2(14, 25), "FROM ABOVE · CORNER SCREWS")
	v.frame(st_top.rect)
	var sq: bool = p.xs == 0
	var corners := []
	for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		corners.append({"sx": c[0], "sz": c[1], "p": v.shot_point(st_top, h.to_global(Vector3(c[0] * 1.03, -0.14, c[1] * 0.47)))})
	var field := []
	for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]: field.append(v.shot_point(st_top, h.to_global(Vector3(c[0] * 0.94, -0.14, c[1] * 0.38))))
	var poly := PackedVector2Array()
	for c in corners: poly.append(c.p)
	v.cv.draw_colored_polygon(poly, Color(0.78, 0.88, 0.92, 0.12))
	poly.append(poly[0])
	v.cv.draw_polyline(poly, Color("#9fd18a") if sq else Color("#ffb08f"), 2.5, true)
	var fp := PackedVector2Array(field); fp.append(field[0])
	v.cv.draw_polyline(fp, Color(0.92, 0.94, 0.96, 0.55), 1.0, true)
	for i in range(1, 9):
		var tt := i / 9.0
		v.cv.draw_line(field[0].lerp(field[1], tt), field[3].lerp(field[2], tt), Color(0.92, 0.94, 0.96, 0.35), 0.8)
	v.t_label(Vector2(22, 34 + 214 - 8), "HARROW: SQUARE OVER HIM" if sq else ("HARROW: TOWARD HIS " + ("HEAD" if p.xs > 0 else "FEET")), Color.WHITE, 10)
	# corner screws: take one and twist it; a quarter turn either way raises or lowers that corner
	for c in corners:
		var cp := Vector2(clampf(c.p.x, 30, 298), clampf(c.p.y, 52, 230))
		var sa := 0.0
		if st_drag != null and st_drag.what == "screw" and st_drag.sx == c.sx and st_drag.sz == c.sz: sa = deg_to_rad(st_drag.acc)
		v.brass_disc(cp, 11)
		v.cv.draw_line(cp - Vector2(cos(sa), sin(sa)) * 7, cp + Vector2(cos(sa), sin(sa)) * 7, Color("#4a3416"), 2.0, true)
		v.cv.draw_arc(cp, 15, -0.6, 0.6, 8, Color(1, 0.94, 0.84, 0.45), 1.2, true)
		v.cv.draw_arc(cp, 15, PI - 0.6, PI + 0.6, 8, Color(1, 0.94, 0.84, 0.45), 1.2, true)
		var sx: int = c.sx; var sz: int = c.sz
		v.hit_circle(cp, 16, func(): pass, PanelView.drag(
			func(q):
				if st_closing or _locked(): return
				st_drag = {"what": "screw", "sx": sx, "sz": sz, "last": PanelView.ang(cp, q), "acc": 0.0, "done": 0},
			func(q):
				if st_drag == null: return
				var a := PanelView.ang(cp, q)
				st_drag.acc += PanelView.dang(st_drag.last, a); st_drag.last = a
				var steps: int = int(st_drag.acc / 90.0) - st_drag.done
				if steps != 0:
					st_drag.done += steps
					var d := signi(steps)
					for i in absi(steps):
						p.tx = clampi(p.tx - d * sx, -4, 4); p.tz = clampi(p.tz - d * sz, -4, 4)
					_push()
					hint("The bubble settles in the middle of the ring. Level." if _level() else "You turn the screw. The bubble creeps.")
					_steer_steps()
				v.refresh(),
			func(_q, moved):
				st_drag = null
				if not moved: hint("Take the screw and twist it.")
				v.refresh()))
	# the spirit level
	v.t_label(Vector2(370, 25), "LEVEL", Color("#d6c9a8"), 11, HORIZONTAL_ALIGNMENT_CENTER)
	v.brass_disc(Vector2(370, 96), 44)
	v.cv.draw_circle(Vector2(370, 96), 37, Color("#bcd39c"))
	v.cv.draw_circle(Vector2(366, 92), 28, Color("#d6e6bc"))
	v.cv.draw_arc(Vector2(370, 96), 11, 0, TAU, 24, Color("#4a3416"), 1.6, true)
	for a in [0, 90, 180, 270]:
		var ar := deg_to_rad(a)
		v.cv.draw_line(Vector2(370, 96) + Vector2(cos(ar), sin(ar)) * 30, Vector2(370, 96) + Vector2(cos(ar), sin(ar)) * 36, Color("#4a3416"), 1.4)
	var bub := Vector2(370 - p.tx * 8, 96 - p.tz * 8)
	v.cv.draw_circle(bub, 9, Color(1, 1, 1, 0.8)); v.cv.draw_circle(bub - Vector2(3, 3), 4, Color.WHITE)
	# the clamp lever: throw it to tight, or back to loose
	v.t_label(Vector2(370, 196), "CLAMP", Color("#d6c9a8"), 11, HORIZONTAL_ALIGNMENT_CENTER)
	var piv := Vector2(370, 248)
	v.shadow_rect(Rect2(342, 236, 56, 30), Color("#5a4028"))
	v.brass_disc(piv, 8, "steel")
	var ca := deg_to_rad(0.0 if p.clamp else -55.0)
	if st_drag != null and st_drag.what == "clamp": ca = deg_to_rad(st_drag.a)
	var tip := piv + Vector2(cos(ca), sin(ca)) * 50
	v.cv.draw_line(piv, tip, Color("#d9c38a"), 7.0, true)
	v.brass_disc(tip, 7, "black")
	v.t_label(Vector2(370, 288), "TIGHT" if p.clamp else "LOOSE", Color("#9fd18a") if p.clamp else RUST_LIGHT, 10, HORIZONTAL_ALIGNMENT_CENTER)
	v.hit_circle(tip, 15, func(): pass, PanelView.drag(
		func(q):
			if st_closing: return
			st_drag = {"what": "clamp", "a": rad_to_deg(ca)},
		func(q):
			if st_drag == null: return
			st_drag.a = clampf(rad_to_deg(atan2(q.y - piv.y, q.x - piv.x)), -55.0, 0.0); v.refresh(),
		func(_q, moved):
			if st_drag == null: return
			var tight: bool = st_drag.a > -27.0
			st_drag = null
			if not moved: hint("Take the lever and throw it."); return
			if tight != p.clamp:
				p.clamp = tight
				if tight:
					hint("You throw the clamp lever. The Harrow is held fast."); _clamp_thrown()
				else: hint("You loosen the clamp. The Harrow can move again.")
			v.refresh(); _steer_steps()))
	# the side view, with the depth marks scratched beside it
	v.t_label(Vector2(420, 25), "FROM THE SIDE · DEPTH")
	v.frame(st_side.rect)
	for k in 7:
		var y := v.shot_point(st_side, Vector3(1.0, 1.72 - k * 0.127, 0)).y
		if y < 32 or y > 250: continue
		var red := k == 3
		v.cv.draw_line(Vector2(706 - (26 if red else 16), y), Vector2(704, y), Color("#e2553a") if red else Color(1, 0.94, 0.84, 0.8), 2.5 if red else 1.5)
		v.cv.draw_rect(Rect2(706 - 42, y - 7, 14, 14), Color("#7a1f10") if red else Color(0.08, 0.06, 0.04, 0.82))
		v.t_label(Vector2(706 - 35, y + 4), str(k), Color("#ffd2c4") if red else ON_VEIL, 10, HORIZONTAL_ALIGNMENT_CENTER)
	v.t_label(Vector2(420, 34 + 214 + 22), "needles at mark %d%s" % [p.m, " · on his skin" if p.m == 3 else (" · above him" if p.m < 3 else " · in him")])
	# the carriage: slide it toward his feet or his head
	v.t_label(Vector2(24, 336), "CARRIAGE", Color("#d6c9a8"), 10)
	v.cv.draw_rect(Rect2(40, TRACK_Y - 4, 260, 8), Color("#2a221b"))
	for i in range(-3, 4):
		var tx := 170.0 + i * 36
		v.cv.draw_line(Vector2(tx, TRACK_Y - 10), Vector2(tx, TRACK_Y + 10), Color("#9fd18a") if i == 0 else Color(1, 0.94, 0.84, 0.4), 2.0 if i == 0 else 1.0)
	v.t_label(Vector2(40, TRACK_Y + 30), "feet", Color("#b8ab94"), 9); v.t_label(Vector2(300, TRACK_Y + 30), "head", Color("#b8ab94"), 9, HORIZONTAL_ALIGNMENT_RIGHT)
	var kx: float = 170.0 + p.xs * 36.0
	if st_drag != null and st_drag.what == "carriage": kx = clampf(st_drag.x, 62, 278)
	v.shadow_rect(Rect2(kx - 16, TRACK_Y - 14, 32, 28), Color("#c9a23e"))
	v.cv.draw_line(Vector2(kx, TRACK_Y - 10), Vector2(kx, TRACK_Y + 10), Color("#4a3416"), 2.0)
	v.hit_rect(Rect2(kx - 20, TRACK_Y - 18, 40, 36), func(): pass, PanelView.drag(
		func(q):
			if st_closing or _locked(): return
			st_drag = {"what": "carriage", "x": q.x},
		func(q):
			if st_drag == null: return
			st_drag.x = q.x
			var want := clampi(roundi((q.x - 170.0) / 36.0), -3, 3)
			if want != p.xs: _move(0, want - p.xs)
			v.refresh(),
		func(_q, _m): st_drag = null; v.refresh()))
	# the brass wheel itself: turn it clockwise to lower, back to lift
	v.t_label(Vector2(WHEEL_C.x - 70, 336), "THE WHEEL", Color("#d6c9a8"), 10)
	var wa := deg_to_rad(st_wheel_ang)
	v.cv.draw_arc(WHEEL_C, 40, 0, TAU, 48, Color(0, 0, 0, 0.4), 9.0, true)
	v.cv.draw_arc(WHEEL_C, 38, 0, TAU, 48, Color("#c9a23e"), 7.0, true)
	v.cv.draw_arc(WHEEL_C, 38, -2.2, -1.0, 12, Color("#f6e2a0"), 2.0, true)
	for i in 4:
		var a := wa + i * PI / 4
		v.cv.draw_line(WHEEL_C - Vector2(cos(a), sin(a)) * 36, WHEEL_C + Vector2(cos(a), sin(a)) * 36, Color("#a88a3a"), 3.0, true)
	for i in 8:
		var a := wa + i * TAU / 8
		v.brass_disc(WHEEL_C + Vector2(cos(a), sin(a)) * 40, 4.5)
	v.brass_disc(WHEEL_C, 7, "steel")
	v.hit_circle(WHEEL_C, 48, func(): pass, PanelView.drag(
		func(q):
			if st_closing or _locked(): return
			st_drag = {"what": "wheel", "last": PanelView.ang(WHEEL_C, q), "acc": 0.0, "done": 0},
		func(q):
			if st_drag == null: return
			var a := PanelView.ang(WHEEL_C, q)
			var d := PanelView.dang(st_drag.last, a)
			st_drag.last = a; st_drag.acc += d; st_wheel_ang += d
			var steps: int = int(st_drag.acc / 45.0) - st_drag.done
			if steps != 0:
				st_drag.done += steps
				for i in absi(steps): _move(signi(steps), 0)
			v.refresh(),
		func(_q, moved):
			st_drag = null
			if not moved: hint("Take the wheel by its rim and turn it."); return
			# let go at the right depth with the clamp open, and it slips a mark: that is why it wandered
			if p.m == 3 and _level() and p.xs == 0 and not p.clamp and not p.get("slipped", false):
				p.slipped = true; p.m = 4; _push(); flinch(1.6); face("stern", 3)
				hint("As you let go of the wheel the Harrow slips a mark, and the needles prick his back. The clamp. That is why it wandered off in the first place.")
				_steer_steps()
			v.refresh()))

func prep_wheel() -> bool:
	if stage() != "prepHarrow": return false
	var r = await steer_panel()
	if r == "set": P().steered = true
	return true

# =====================================================================================================
# hooks for the game
# =====================================================================================================

func handle(k: String) -> bool:
	if not stage().begins_with("prep"): return false
	match k:
		"bed": return _starts(prep_bed, ["prepStraps", "prepChain2", "prepChain"])
		"soldier": return _starts(prep_soldier, ["prepChain", "prepWater"])
		"battery": return _starts(prep_battery, ["prepBattery", "prepWater"])
		"designer": return _starts(prep_designer, ["prepGears"])
		"wheel": return _starts(prep_wheel, ["prepHarrow"])
		"oil": return _starts(prep_oil, ["prepGears"])
		"officer": return true
	return false

## run a preparation step if it applies at this stage (the step itself may open a panel and wait)
func _starts(fn: Callable, stages: Array) -> bool:
	if not stage() in stages: return false
	fn.call()
	return true

func label(k):
	var st := stage()
	if not st.begins_with("prep"): return null
	if k == "bed" and st == "prepStraps": return "Fasten the straps"
	if k == "bed" and st == "prepChain2": return "Put the chain on him"
	if k == "oil" and st == "prepGears": return "Take the oil can" if not P().has("oil") else "Oil can"
	if k == "soldier" and st == "prepChain": return "Take the Soldier’s chain"
	if k == "soldier" and st == "prepWater": return "Ask for the Soldier’s canteen"
	if k == "battery" and st in ["prepBattery", "prepWater"]: return "Open the battery crate"
	if k == "designer" and st == "prepGears": return "Open the Designer" if G.player.up else "The Designer (up the ladder)"
	if k == "wheel" and st == "prepHarrow": return "Steer the Harrow"
	if k == "officer": return ""
	return null

func run_preparation() -> void:
	await G.say_p([O_("One finger under each strap. No more, no less. He must not twist free at the sixth hour, and he must not lose the feeling in his hands before it.", {"arm": "point", "at": "bed", "expr": "stern", "dur": 9})])
	G.set_stage("prepStraps"); G.caption("Look at the Bed and use it to fasten the straps.", 5)
	while not P().get("chained", false): await G.get_tree().create_timer(0.12).timeout
	await G.say_p([
		N_("The Officer pushes the felt stub into the man’s mouth. He gags once, then lies still.", {"look": "bed"}),
		O_("Good. Now we wake the Bed.", {"arm": "point", "at": "bed", "expr": "pleased", "dur": 3.5}),
		N_("He throws the lever at the foot of the Bed. Nothing. Not a hum.", {"look": "bed"}),
		O_("Nothing. It is the battery again. It is always the battery.", {"arm": "point", "at": "battery", "expr": "disappointed", "dur": 5}),
	])
	G.set_stage("prepBattery")
	while not P().get("wired", false): await G.get_tree().create_timer(0.12).timeout
	await G.say_p([
		O_("Listen. You hear it? The Bed is awake.", {"look": "bed", "expr": "delighted", "dur": 4}),
		N_("He sets the Designer going. It turns half a revolution, shrieks, and stops dead.", {"look": "designer", "expr": "wince", "dur": 2.4, "squeak": true, "after": "disappointed"}),
		O_("Jammed. Up the ladder, please. My knees are not what they were, and someone must watch the battery. Take the drawing. It clips onto the drum.", {"arm": "point", "at": "ladder", "expr": "worried", "dur": 8}),
	])
	G.set_stage("prepClimb")
	while not G.player.up: await G.get_tree().create_timer(0.12).timeout
	await G.wait(500)
	await G.say_p([N_("From the top of the ladder you look straight down through the glass of the Harrow onto the man’s bare back. The needles hang a hand’s breadth above him, crooked, too far toward his head. He is breathing very fast.")])
	G.set_stage("prepGears")
	while P().get("gears", "") != "done": await G.get_tree().create_timer(0.12).timeout
	await G.say_p([
		O_("It turns! Listen to it. Like the old days.", {"look": "designer", "expr": "rapture", "dur": 4}),
		O_("One more thing. The Harrow has wandered off true again: the clamp was never tightened. Come down. Level it, set the depth, square it over him, and clamp it. Gently.", {"arm": "point", "at": "wheel", "expr": "pleased", "dur": 9}),
	])
	G.set_stage("prepHarrow")
	while not P().get("steered", false): await G.get_tree().create_timer(0.12).timeout

# ---------- autopilot ----------

## the autotest walks the preparation through its detours (the torn strap, the dry jar, the worn cog) before solving
func autosolve() -> void:
	var p := P()
	# the straps on the Bed itself have no panel to close: the same shortcuts, ended the way the work view ends
	if bed_work and is_instance_valid(bed_work) and bed_work.running:
		print("[auto] solving straps on the Bed, neck ", p.neck)
		if p.neck == "leather":
			for d in STRAP_DEFS:
				if d.id != "nk": p.st[d.id] = {"buckled": true, "hole": d.want, "ok": true, "felt": "one finger"}
			p.st.nk.buckled = true; p.st.nk.hole = 1
			p.neck = "torn"; bed_work._finish("torn")
		else:
			p.neck = "locked"; bed_work._finish("done")
		return
	print("[auto] solving ", kind)
	var n: int = _auto_count.get(kind, 0)
	_auto_count[kind] = n + 1
	match kind:
		"straps":
			if p.neck == "leather":
				for d in STRAP_DEFS:
					if d.id != "nk":
						p.st[d.id] = {"buckled": true, "hole": d.want, "ok": true, "felt": "one finger"}
				p.st.nk.buckled = true; p.st.nk.hole = 1
				close_panel("torn"); p.neck = "torn"
			else:
				p.neck = "locked"; _straps_world(); close_panel("done")
		"battery":
			if not p.get("jarFull", false) and not p.get("canteen", false): close_panel("dry")
			elif not p.get("jarFull", false): p.jarFull = true; close_panel("")
			else: close_panel("wired")
		"gears":
			if not p.get("spare", false): close_panel("callDown")
			else: close_panel("done")
		"steer":
			p.m = 3; p.xs = 0; p.tx = 0; p.tz = 0; p.clamp = true; _push(); close_panel("set")

var _last_auto := ""
func auto_step() -> void:
	var sig := "%s up=%s oil=%s open=%s" % [stage(), G.player.up, P().has("oil"), open]
	if sig != _last_auto: print("[auto] step ", sig); _last_auto = sig
	match stage():
		"prepStraps", "prepChain2": G.act("bed")
		"prepChain", "prepWater": G.act("soldier")
		"prepBattery": G.act("battery")
		"prepClimb":
			if not G.player.up: G.act("ladder")
		"prepGears":
			if not P().has("oil"): G.act("oil")
			elif not G.player.up: G.act("ladder")
			else: G.act("designer")
		"prepHarrow":
			if G.player.up: G.act("ladder")
			else: G.act("wheel")

# ---------- simulated hands, for testing the panels (run with --pztest=NAME) ----------

func _ev_button(p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT; e.pressed = pressed; e.position = p * pv.sc()
	pv._gui_input(e)

func _ev_move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new(); e.position = p * pv.sc()
	pv._gui_input(e)

func sim_click(p: Vector2) -> void:
	await G.get_tree().process_frame
	_ev_button(p, true); _ev_button(p, false)
	await G.get_tree().process_frame

func sim_drag(path: Array) -> void:
	await G.get_tree().process_frame
	_ev_button(path[0], true)
	for i in range(1, path.size()):
		var a: Vector2 = path[i - 1]; var b: Vector2 = path[i]
		for k in 6:
			_ev_move(a.lerp(b, (k + 1) / 6.0))
			pv.overlay.queue_redraw()
			await G.get_tree().process_frame
	_ev_button(path[path.size() - 1], false)
	await G.get_tree().process_frame

## --pzshot=PREFIX: save the screen at chosen moments of a panel test (run windowed, off-screen)
func pz_shot(name: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pzshot=") and DisplayServer.get_name() != "headless":
			for i in 3: await G.get_tree().process_frame
			G.get_viewport().get_texture().get_image().save_png(a.substr(9) + name + ".png"); print("[pz] saved ", name)

## a drag that stops at its end and holds still for some seconds before letting go
func sim_hold(path: Array, secs: float, shot := "") -> void:
	await G.get_tree().process_frame
	_ev_button(path[0], true)
	for i in range(1, path.size()):
		var a: Vector2 = path[i - 1]; var b: Vector2 = path[i]
		for k in 6:
			_ev_move(a.lerp(b, (k + 1) / 6.0))
			await G.get_tree().process_frame
	if shot != "":
		await G.get_tree().create_timer(secs * 0.5).timeout
		await pz_shot(shot)
		await G.get_tree().create_timer(secs * 0.5).timeout
	else: await G.get_tree().create_timer(secs).timeout
	_ev_button(path[path.size() - 1], false)
	await G.get_tree().process_frame

## --realcheck=KIND[,PREFIX]: real input events through the window, with the normal HUD on: can each work view be
## reached and left as a player would?
func _real_mouse(vp: Viewport, path: Array) -> void:
	var tree: SceneTree = G.get_tree()
	var press := func(at: Vector2, down: bool):
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = at; e.global_position = at
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		vp.push_input(e)
	press.call(path[0], true)
	await tree.process_frame
	for i in range(1, path.size()):
		var a: Vector2 = path[i - 1]; var b: Vector2 = path[i]
		for k in 8:
			var e := InputEventMouseMotion.new(); e.position = a.lerp(b, (k + 1) / 8.0); e.global_position = e.position; e.button_mask = MOUSE_BUTTON_MASK_LEFT
			vp.push_input(e); await tree.process_frame
	press.call(path[path.size() - 1], false)
	await tree.process_frame

func real_check(which: String, prefix: String) -> void:
	# stand where a player would be standing to start this job (the jump leaves him at the valley's mouth)
	match which:
		"straps": G.player.pos = Vector3(0.35, 0, 2.05); G.player.yaw = 0.12; G.player.pitch = -0.3
		"steer": G.player.pos = Vector3(2.3, 0, 0.5); G.player.yaw = 1.9; G.player.pitch = -0.15
		"gears": G.player.yaw = 0.62; G.player.pitch = -1.1
		"battery":
			var crate: Vector3 = G.app.battery.global_position
			var from := crate + Vector3(crate.x, 0, crate.z).normalized() * 1.7
			G.player.pos = Vector3(from.x, 0, from.z); G.player.yaw = atan2(from.x - crate.x, from.z - crate.z); G.player.pitch = -0.45
	var tree: SceneTree = G.get_tree(); var vp: Viewport = G.get_viewport()
	await tree.create_timer(2.2).timeout
	var shot_ := func(n: String):
		if prefix == "": return
		for i in 3: await tree.process_frame
		vp.get_texture().get_image().save_png(prefix + which + "_" + n + ".png")
	var p := P(); var w; var points := {}; var box: Rect2
	if which == "straps":
		w = bed_work
		for id in w.straps: points["end " + id] = w._screen(w._tip(id)); points["buckle " + id] = w._screen(w._buckle(id))
	else:
		w = _work(which)
		if which == "gears":
			for k in ["D", "A", "B", "R"]: points["axle " + k] = w._screen(w._plate(w._axle(k)))
			points["crank"] = w._screen(w._plate(w._axle("D") + Vector2(cos(deg_to_rad(p.spin.D)), sin(deg_to_rad(p.spin.D))) * 58))
			points["lever"] = w._screen(w._plate(LEVER + Vector2(cos(deg_to_rad(-60.0)), sin(deg_to_rad(-60.0))) * 52))
			var ll: Dictionary = w._ledge_layout()
			for it in ll: points[it] = w._screen(ll[it])
		elif which == "battery":
			for k in [["main", 360, 86], ["bed", 70, 158], ["des", 650, 158]]: points["switch " + k[0]] = w._at(Vector2(k[1] - 20, k[2] - 11) + Vector2(42, 0))
			for t in TERMS: points[t] = w._at(term_pos(t))
			for wi in battery_state().wires:
				for kk in wire_ends(wi): points["end " + wi.id + ":" + kk] = w._at(w._lug_q(wi.id, kk))
			points["rag"] = w._at(Vector2(140, 416)); points["canteen"] = w._at(Vector2(240, 416))
			points["fuse"] = w._at(Vector2(360, 128)); points["spares"] = w._at(Vector2(272, 44)); points["slip"] = w._at(Vector2(672, 64))
		else:
			for key in w.screws: points["screw " + key] = w._world_screen(w.screws[key].global_position)
			points["wheel"] = w._world_screen(G.app.wheel.global_position); points["clamp"] = w._world_screen(w._clamp_tip()); points["carriage"] = w._world_screen(w.knob.global_position)
	box = (w.hud.get_child(0) as Control).get_global_rect()
	var vis: Rect2 = vp.get_visible_rect()
	var bad := []
	for n in points:
		var q: Vector2 = points[n]
		if not vis.has_point(q): bad.append(n + " off-screen")
		elif box.has_point(q): bad.append(n + " under the text panel")
	print("[real] ", which, " view ", vis.size, " text panel ", box, " controls ", points.size(), " blocked: ", bad)
	for who in ["officer", "soldier"]:
		var ch: Character = G.chars[who]
		var head: Vector3 = ch.bone_world("Bip01 Head"); var feet: Vector3 = ch.global_position
		var cam3: Camera3D = vp.get_camera_3d()
		print("[real] ", who, " at ", feet.snapped(Vector3.ONE * 0.01), " head on screen ", cam3.unproject_position(head).round(), " feet ", cam3.unproject_position(feet).round(), " behind ", cam3.is_position_behind(head), " dist ", snappedf(cam3.global_position.distance_to(head), 0.1))
	print("[real] work camera current: ", vp.get_camera_3d() == w.cam, " mouse visible: ", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, " fps ", Engine.get_frames_per_second())
	await shot_.call("1")
	# a real drag on the first step of each repair
	match which:
		"straps":
			await _real_mouse(vp, [points["end la"], points["buckle la"]])
			print("[real] la buckled: ", p.st.la.buckled)
		"gears":
			await _real_mouse(vp, [points["cog:g8"], points["axle B"]])
			print("[real] B cog: ", p.ax.B)
		"battery":
			var mp := Vector2(340, 75)
			await _real_mouse(vp, [points["switch main"], w._at(mp + Vector2(cos(-1.1), sin(-1.1)) * 42)])
			print("[real] main closed: ", battery_state().main)
		"steer":
			var c: Vector2 = points["wheel"]; var r: float = w._wheel_rim_px()
			await _real_mouse(vp, w._circle(c, r, -90, 50, 14))
			print("[real] mark: ", p.m)
			# dragged straight across the hub, then flung off the window: no marks should be lost or gained
			var before: int = p.m
			await _real_mouse(vp, [c + Vector2(0, -r), c + Vector2(0, r), Vector2(-800, -500), c + Vector2(r, 0)])
			print("[real] marks moved by dragging across the hub: ", p.m - before, " (want 0)")
	await shot_.call("2")
	# Esc: back out exactly as a player would
	var k := InputEventKey.new(); k.physical_keycode = KEY_ESCAPE; k.keycode = KEY_ESCAPE; k.pressed = true
	vp.push_input(k)
	var k2: InputEventKey = k.duplicate(); k2.pressed = false; vp.push_input(k2)
	await tree.create_timer(0.28).timeout
	print("[real] gliding back: ", PanelWork._ret_cam != null and vp.get_camera_3d() == PanelWork._ret_cam)
	await shot_.call("2b")
	await tree.create_timer(0.75).timeout
	print("[real] after Esc: still working ", w.running, ", host shown ", G.ui.puzzle_host.visible, ", game camera current ", vp.get_camera_3d() == G.cam, ", 3D on ", not vp.disable_3d, ", mouse captured ", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, ", ladder ", G.app.ladder.visible, ", crate ", G.app.battery.visible)
	await shot_.call("3")
	tree.quit()

func circle_path(c: Vector2, r: float, a0: float, a1: float, n := 24) -> Array:
	var out := []
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out

func pztest(which: String) -> void:
	await G.get_tree().create_timer(1.0).timeout
	var p := P()
	match which:
		"straps":
			var C := Vector2(667, 0)
			for id in ["la", "ra", "lw", "rw"]:
				sp_sel = id; pv.refresh(); await G.get_tree().process_frame
				await sim_drag([Vector2(667, 230), Vector2(667, 120), Vector2(667, 70)])
				var want: int = _def(id).want
				await sim_drag([Vector2(667, 46), Vector2(667, 46 - (want - 1) * HOLE_STEP - 2)])
				await sim_drag([Vector2(626, 292), Vector2(667, 110)])
				print("[pz] ", id, " ", p.st[id])
			sp_sel = "nk"; pv.refresh(); await G.get_tree().process_frame
			await sim_drag([Vector2(667, 230), Vector2(667, 70)])
			await sim_drag([Vector2(667, 46), Vector2(667, 46 - HOLE_STEP - 4)])
			print("[pz] neck after pulling: ", p.neck, " result=", result)
		"chain":
			p.neck = "chain"; sp_sel = "nk"; pv.refresh(); await G.get_tree().process_frame
			await sim_drag([Vector2(667, 292), Vector2(667, 106), Vector2(667.0, 106.0), Vector2(660.1, 105.4), Vector2(653.3, 103.6), Vector2(647.0, 100.6), Vector2(641.3, 96.6), Vector2(636.4, 91.7), Vector2(632.4, 86.0), Vector2(629.4, 79.7), Vector2(627.6, 72.9), Vector2(627.0, 66.0), Vector2(627.6, 59.1), Vector2(629.4, 52.3), Vector2(632.4, 46.0), Vector2(636.4, 40.3), Vector2(641.3, 35.4), Vector2(647.0, 31.4), Vector2(653.3, 28.4), Vector2(660.1, 26.6), Vector2(667.0, 26.0), Vector2(673.9, 26.6), Vector2(680.7, 28.4), Vector2(687.0, 31.4), Vector2(692.7, 35.4), Vector2(697.6, 40.3), Vector2(701.6, 46.0), Vector2(704.6, 52.3), Vector2(706.4, 59.1), Vector2(707.0, 66.0), Vector2(706.4, 72.9), Vector2(704.6, 79.7), Vector2(701.6, 86.0), Vector2(697.6, 91.7), Vector2(692.7, 96.6), Vector2(687.0, 100.6), Vector2(680.7, 103.6), Vector2(673.9, 105.4), Vector2(667.0, 106.0), Vector2(660.1, 105.4), Vector2(653.3, 103.6), Vector2(647.0, 100.6), Vector2(641.3, 96.6), Vector2(636.4, 91.7), Vector2(632.4, 86.0), Vector2(629.4, 79.7), Vector2(627.6, 72.9), Vector2(627.0, 66.0), Vector2(627.6, 59.1), Vector2(629.4, 52.3), Vector2(632.4, 46.0), Vector2(636.4, 40.3), Vector2(641.3, 35.4), Vector2(647.0, 31.4), Vector2(653.3, 28.4), Vector2(660.1, 26.6), Vector2(667.0, 26.0), Vector2(673.9, 26.6), Vector2(680.7, 28.4), Vector2(687.0, 31.4), Vector2(692.7, 35.4), Vector2(697.6, 40.3), Vector2(701.6, 46.0), Vector2(704.6, 52.3), Vector2(706.4, 59.1), Vector2(707.0, 66.0), Vector2(706.4, 72.9), Vector2(704.6, 79.7), Vector2(701.6, 86.0), Vector2(697.6, 91.7), Vector2(692.7, 96.6), Vector2(687.0, 100.6), Vector2(680.7, 103.6), Vector2(673.9, 105.4), Vector2(667.0, 106.0), Vector2(660.1, 105.4), Vector2(653.3, 103.6)])
			print("[pz] chain: turns=", snappedf(p.get("chainWraps", 0.0), 0.01), " step=", p.get("chainStep", ""))
			await sim_drag([Vector2(667, 92), Vector2(667, 160)])
			await sim_drag([Vector2(667, 200), Vector2(667, 214)])
			print("[pz] chain: step=", p.get("chainStep", ""), " neck=", p.neck)
		"battery":
			var B := battery_state()
			await sim_drag([Vector2(382, 75), Vector2(360, 40), Vector2(345, 50)])   # throw MAIN open (handle tip at angle 0 → up)
			print("[pz] main=", B.main, " opened=", B.opened)
			await sim_drag([Vector2(66, 352), Vector2(226, 200)])      # Bed - lead onto J0-? (it is occupied by a jumper)
			print("[pz] b- end=", B.wires[1].end, " hint=", hint_l.text)
		"gears":
			await sim_drag([Vector2(60, SHELF_Y + 4), Vector2(297, 120)])   # first tray cog (10t) onto the empty axle B
			print("[pz] ax=", p.ax, " meshes=", _meshes())
			var D := Vector2(AX.D.x, AX.D.y)
			await sim_drag(circle_path(D, 58, 0, 200))
			print("[pz] spin=", p.spin, " hint=", hint_l.text)
			await sim_drag([LEVER + Vector2(cos(deg_to_rad(-60)), sin(deg_to_rad(-60))) * 52, LEVER + Vector2(52, 20)])
			print("[pz] engage hint=", hint_l.text)
			await pz_shot("oil_0_without")
			p.oil = 3; pv.refresh()
			await pz_shot("oil_1_in_tray")
			for k in ["B", "R"]:
				var bc := Vector2(AX[k].x, AX[k].y)
				await sim_hold([OIL_HOME, bc + Vector2(6, -4)], 1.2, "oil_2_pour_" + k)
				print("[pz] oiled ", k, ": dry=", p.dry, " oil=", p.oil, " hint=", hint_l.text)
			await sim_hold([OIL_HOME, Vector2(AX.A.x, AX.A.y)], 0.6)
			print("[pz] over a clean bearing: oil=", p.oil, " hint=", hint_l.text)
			await pz_shot("oil_3_done")
		"steer":
			await sim_drag(circle_path(WHEEL_C, 38, -90, 60))
			print("[pz] m=", p.m, " hint=", hint_l.text)
			await sim_drag([Vector2(170 + 2 * 36, TRACK_Y), Vector2(170, TRACK_Y)])
			print("[pz] xs=", p.xs)
	G.get_tree().quit()
