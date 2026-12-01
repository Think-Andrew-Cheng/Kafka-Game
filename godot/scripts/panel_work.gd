class_name PanelWork
extends Node3D
## The shared part of doing a repair with your hands in the world (the Designer, the battery crate, the steering).
## The puzzle's own panel in puzzles.gd is opened as usual, so its rules, words, steps, buttons and results all stay
## where they are; this keeps the panel out of sight (still laid out, so its coordinates hold), moves a camera to
## stand at the machine, shows the panel's words and buttons in a small strip at the foot of the screen, and carries
## the mouse onto a plane in the world measured in the panel's own units. A subclass builds the machine (_build),
## follows the state each frame (_sync), says where to stand (_view), and handles the mouse (mouse_button/mouse_move).

const ON_VEIL := Color("#efe7d6")
const RUST_LIGHT := Color("#e2876f")

var G: Node
var PZ
var gen := -1
var running := false
var title := "THE MACHINE"
var hud_side := "bottom"         # where the strip of words sits: "bottom", or "left"/"right" when the work fills the view
var px_m := 0.0018               # metres per panel unit
var centre_px := Vector2.ZERO    # the panel point at the rig's origin
var rig: Node3D
var cam: Camera3D
var _prev_cam: Camera3D
var _cam_tw: Tween
var _host_filter := Control.MOUSE_FILTER_STOP
var keep_models := false         # the work's models stay until the camera has stepped back (see _finish)
var show_people := false         # a wide view keeps the Officer and the Soldier in it (a close one sets them aside)
var _down := false
var _sim := false                # a self-test is driving: the real mouse must not disturb it
var mats := {}
# the HUD
var hud: CanvasLayer
var hint_l: Label
var steps_l: RichTextLabel
var btn_box: HBoxContainer
var _btn_sig := ""

func setup(game: Node) -> void:
	G = game; PZ = game.puzzles
	mats = {
		"brass": Mats.get_mat("brass"), "bright": Mats.get_mat("brass_bright"), "gold": Mats.get_mat("gold"),
		"steel": Mats.get_mat("steel"), "iron": Mats.get_mat("iron_plain"), "wood": Mats.get_mat("wood"),
		"card": Mats.col(0xe9e0cc, 0.9), "red": Mats.col(0x9a2c1b, 0.5), "plate": Mats.col(0xd8c07f, 0.55, 0.1),
	}
	var glow := StandardMaterial3D.new(); glow.albedo_color = Color(1.0, 0.75, 0.3); glow.emission_enabled = true
	glow.emission = Color(1.0, 0.7, 0.25); glow.emission_energy_multiplier = 1.4
	mats.glow = glow
	_setup()

# ------------------------------------------------------------------------------------- for the subclass to fill in

func _setup() -> void: pass
func _build() -> void: pass
func _sync() -> void: pass
func _cleanup() -> void: pass
## where the camera ends up, and what it looks at, in the rig's frame
func _view() -> Array: return [Vector3(0, 0, 1.5), Vector3.ZERO]

# ------------------------------------------------------------------------------------------------- the lifecycle

## called by a puzzle panel right after it opens: take over its view and its input
func attach() -> void:
	if running: _finish()
	settle_return()                  # (the last job's models are cleared away before this one's are built)
	gen = PZ.panel_generation
	running = true; _down = false
	_hide_panel()
	_build()
	_enter_view()
	_hud_build()
	set_process(true)

func _hide_panel() -> void:
	var host: Control = G.ui.puzzle_host
	_host_filter = host.mouse_filter
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in host.get_children():
		if c is ColorRect: c.visible = false               # the dim backdrop
		elif c is Control:
			# the card keeps its size (the rules draw and test in its coordinates) but sits far off to the side
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.offset_left += 8000; c.offset_right += 8000
	G.get_viewport().disable_3d = false

func _finish() -> void:
	if not running: return
	running = false
	set_process(false)
	G.ui.puzzle_host.mouse_filter = _host_filter
	if _cam_tw: _cam_tw.kill()
	# The camera outlives the view by half a second, on its way back. With `keep_models` so do the models: where
	# the world's own stand-in is plainer (the battery crate), swapping under a camera a metre away showed, so they
	# change once it has arrived. Elsewhere they go at once (the Designer's ledge would hang in the air as the view
	# swings down past it, and the ladder is better back before you reach it than after).
	var old_rig := rig; rig = null
	var swap := func() -> void:
		_cleanup()
		if old_rig and is_instance_valid(old_rig): old_rig.queue_free()
	if keep_models: glide_back(cam, _prev_cam, G, swap)
	else: swap.call(); glide_back(cam, _prev_cam, G)
	cam = null
	if hud: hud.queue_free(); hud = null
	G.ui.show_prompt("")
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

# ---------------------------------------------------------------------------------- the way back out of a work view
const RETURN_SECS := 0.5         # for a step back of a metre or so; a longer way takes a little longer
const RETURN_FAR := 9.0          # further off than this it would be a flight through the scenery: cut instead
static var _ret_cam: Camera3D        # a work camera on its way back to the eye it was taken from
static var _ret_to: Camera3D
static var _ret_tw: Tween
static var _ret_done := Callable()   # what the view left to be done on arrival (its models giving way to the world's)

## Hands the view back by moving it, not by cutting: the work camera glides to wherever the player's own camera is
## by then (he can already look and walk), and gives way to it on arrival. If anything else takes the view in the
## meantime it simply gets out of the way.
static func glide_back(work_cam: Camera3D, to: Camera3D, host: Node, on_done := Callable()) -> void:
	settle_return()
	if work_cam == null or not is_instance_valid(work_cam):
		if on_done.is_valid(): on_done.call()
		return
	var to_ok: bool = to != null and is_instance_valid(to) and to.is_inside_tree()
	var far: float = work_cam.global_position.distance_to(to.global_position) if to_ok else 0.0
	if not to_ok or not work_cam.current or not host.is_inside_tree() or far > RETURN_FAR:
		if to_ok and work_cam.current: to.make_current()
		work_cam.queue_free()
		if on_done.is_valid(): on_done.call()
		return
	_ret_done = on_done
	var start := work_cam.global_transform; var fov0 := work_cam.fov
	work_cam.reparent(host); work_cam.global_transform = start; work_cam.make_current()
	_ret_cam = work_cam; _ret_to = to
	var step := func(k: float) -> void:
		if _ret_cam == null or not is_instance_valid(_ret_cam) or not is_instance_valid(_ret_to) or not _ret_cam.current:
			settle_return(); return
		_ret_cam.global_transform = start.interpolate_with(_ret_to.global_transform, k)
		_ret_cam.fov = lerpf(fov0, _ret_to.fov, k)
		if k > 0.5: _ret_cam.cull_mask = _ret_to.cull_mask       # the people set aside for the close work come back
	_ret_tw = host.get_tree().create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_ret_tw.tween_method(step, 0.0, 1.0, clampf(RETURN_SECS + 0.08 * (far - 1.5), RETURN_SECS, 0.9))
	_ret_tw.tween_callback(settle_return)

## ends a glide at once (a new work view opening, or the glide arriving)
static func settle_return() -> void:
	var c := _ret_cam; var to := _ret_to; var tw := _ret_tw; var done := _ret_done
	_ret_cam = null; _ret_to = null; _ret_tw = null; _ret_done = Callable()
	if tw and tw.is_valid(): tw.kill()
	if c and is_instance_valid(c):
		if c.current and to and is_instance_valid(to): to.make_current()
		c.queue_free()
	if done.is_valid(): done.call()

## keeps the view's width whatever the window's shape: a squarer window sees more above and below, never less across
static func fit_fov(c: Camera3D, base := 44.0) -> void:
	var size := c.get_viewport().get_visible_rect().size
	if size.y <= 0.0: return
	c.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(base) * 0.5) * (16.0 / 9.0) / minf(size.x / size.y, 16.0 / 9.0)))

func _process(_dt: float) -> void:
	if not running: return
	if not PZ.open or PZ.panel_generation != gen:
		_finish(); return
	if cam and _lens_k >= 1.0: fit_fov(cam)
	_sync()
	_hud_sync()

func _enter_view() -> void:
	settle_return()                                 # (a camera still gliding back from the last job is not the player's eye)
	_prev_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new(); cam.near = 0.04; cam.far = 300.0
	if not show_people: cam.cull_mask = 0xFFFFF & ~(1 << 5)       # the people standing about would be in the way
	add_child(cam); fit_fov(cam)
	# (the lens narrows as the camera glides in: set at once, the picture jumped 18 degrees closer on the first frame)
	var lens_to := cam.fov; var lens_from: float = _prev_cam.fov if _prev_cam else cam.fov
	cam.fov = lens_from; _lens_k = 0.0
	if _prev_cam: cam.attributes = _prev_cam.attributes; cam.compositor = _prev_cam.compositor
	var v := _view()
	var to_pos: Vector3 = rig.global_transform * (v[0] as Vector3)
	var to_look: Vector3 = rig.global_transform * (v[1] as Vector3)
	var from: Vector3 = _prev_cam.global_position if _prev_cam else to_pos
	var look_from: Vector3 = from + (-_prev_cam.global_basis.z if _prev_cam else (to_look - to_pos).normalized())
	cam.look_at_from_position(from, look_from); cam.make_current()
	_cam_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_tw.tween_method(func(k: float):
		_lens_k = k
		if cam:
			cam.look_at_from_position(from.lerp(to_pos, k), look_from.lerp(to_look, k)); cam.fov = lerpf(lens_from, lens_to, k), 0.0, 1.0, 0.9)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

var _lens_k := 1.0

# ------------------------------------------------------------------------------------------------ coordinates

## a panel point on the working plane, in the rig's frame
func _plate(q: Vector2, dz := 0.0) -> Vector3:
	return Vector3((q.x - centre_px.x) * px_m, -(q.y - centre_px.y) * px_m, dz)

## a panel point placed at another depth, slid along the line of sight so that it still shows where the panel has it
## (things mounted behind or in front of the working plane line up with it on screen)
func _plate_seen(q: Vector2, dz: float) -> Vector3:
	var eye: Vector3 = _view()[0]
	var on := _plate(q)
	var t := (dz - eye.z) / (on.z - eye.z)
	return eye + (on - eye) * t

func _screen(local: Vector3) -> Vector2:
	return cam.unproject_position(rig.global_transform * local) if cam and rig else Vector2(-1e5, -1e5)

## the mouse, carried onto the working plane, in panel units
func _to_panel(m: Vector2) -> Vector2:
	var o := cam.project_ray_origin(m); var d := cam.project_ray_normal(m)
	var inv := rig.global_transform.affine_inverse()
	var ol := inv * o; var dl := inv.basis * d
	if absf(dl.z) < 1e-5: return centre_px
	var p := ol + dl * (-ol.z / dl.z)
	return Vector2(p.x / px_m + centre_px.x, -p.y / px_m + centre_px.y)

# -------------------------------------------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if not running or cam == null: return
	if _sim: return
	if e is InputEventMouseMotion: mouse_move(e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT: mouse_button(e.position, e.pressed)

## by default the mouse goes straight to the hidden panel, at the point under it on the working plane
func mouse_button(m: Vector2, pressed: bool) -> void:
	if pressed: _down = true
	elif not _down: return
	else: _down = false
	PZ._ev_button(_to_panel(m), pressed)

func mouse_move(m: Vector2) -> void:
	PZ._ev_move(_to_panel(m))
	if not _down: _hover(m)

func _hover(_m: Vector2) -> void: pass

func _prompt(label: String) -> void:
	G.ui.show_prompt(label)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if label != "" else Input.CURSOR_ARROW)

# --------------------------------------------------------------------------------------------- building helpers

func _m(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.position = pos
	(parent if parent else rig).add_child(mi)
	return mi

## a small engraved brass plate with a name on it
func _plate_label(t: String, pos: Vector3, parent: Node = null) -> void:
	_m(U.box(0.0145 * t.length() + 0.03, 0.03, 0.004), mats.plate, pos, parent)
	var l := Label3D.new(); l.text = t; l.font = Paint.font("mono"); l.font_size = 32; l.pixel_size = 0.00062
	l.modulate = Color(0.13, 0.09, 0.04); l.outline_size = 0; l.position = pos + Vector3(0, 0, 0.0025)
	(parent if parent else rig).add_child(l)

## a card tied on with thread, a word on it in red pencil
func _card_tag(word: String, pos: Vector3, parent: Node = null) -> Node3D:
	var tag := Node3D.new(); (parent if parent else rig).add_child(tag); tag.position = pos
	_m(U.cyl(0.0009, 0.0009, 0.026, 4), mats.card, Vector3(0, -0.013, 0), tag)
	_m(U.box(0.05, 0.026, 0.0015), mats.card, Vector3(0, -0.038, 0), tag)
	var tl := Label3D.new(); tl.text = word; tl.font = Paint.font("serif_italic"); tl.font_size = 48; tl.pixel_size = 0.00042
	tl.modulate = Color(0.6, 0.12, 0.06); tl.position = Vector3(0, -0.038, 0.0012); tl.double_sided = false
	tag.add_child(tl); tag.rotation.z = 0.12
	return tag

## a flat shape with thickness, cut from a polygon in the XY plane
func _extrude(poly: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := Geometry2D.triangulate_polygon(poly)
	if tri.is_empty(): tri = Geometry2D.triangulate_polygon(_reversed(poly))
	for face in [1.0, -1.0]:
		var z: float = depth * 0.5 * face
		var nrm := Vector3(0, 0, face)
		for i in range(0, tri.size(), 3):
			var a := Vector3(poly[tri[i]].x, poly[tri[i]].y, z); var b := Vector3(poly[tri[i + 1]].x, poly[tri[i + 1]].y, z); var c := Vector3(poly[tri[i + 2]].x, poly[tri[i + 2]].y, z)
			_tri(st, a, b, c, nrm)
	var n := poly.size()
	for i in n:
		var p0 := poly[i]; var p1 := poly[(i + 1) % n]
		var side := Vector3(p1.y - p0.y, -(p1.x - p0.x), 0).normalized()
		var mid := (p0 + p1) * 0.5
		if Vector2(side.x, side.y).dot(mid) < 0.0: side = -side
		var a := Vector3(p0.x, p0.y, depth * 0.5); var b := Vector3(p1.x, p1.y, depth * 0.5)
		var c := Vector3(p1.x, p1.y, -depth * 0.5); var d := Vector3(p0.x, p0.y, -depth * 0.5)
		_tri(st, a, b, c, side); _tri(st, a, c, d, side)
	st.generate_tangents()
	return st.commit()

func _reversed(p: PackedVector2Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in range(p.size() - 1, -1, -1): r.append(p[i])
	return r

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var order := [a, b, c]
	if (b - a).cross(c - a).dot(n) > 0.0: order = [a, c, b]
	for v in order:
		st.set_normal(n); st.set_uv(Vector2(v.x, v.y) * 8.0); st.add_vertex(v)

# ----------------------------------------------------------------------------------------------------- the HUD

func _hud_build() -> void:
	hud = CanvasLayer.new(); hud.layer = 5; add_child(hud)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", G.ui.panel_style(Color(0.06, 0.045, 0.035, 0.84), Color("#9a2c1b"), 3, Vector4(20, 12, 20, 12)))
	var w := 920.0 if hud_side == "bottom" else 330.0
	if hud_side == "right":
		box.anchor_left = 1.0; box.anchor_right = 1.0; box.anchor_top = 0.0; box.anchor_bottom = 0.0
		box.offset_left = -w - 58; box.offset_right = -18; box.offset_top = 18; box.offset_bottom = 120
		box.grow_vertical = Control.GROW_DIRECTION_END
	elif hud_side == "left":
		box.anchor_left = 0.0; box.anchor_right = 0.0; box.anchor_top = 0.0; box.anchor_bottom = 0.0
		box.offset_left = 18; box.offset_right = w + 58; box.offset_top = 18; box.offset_bottom = 120
		box.grow_vertical = Control.GROW_DIRECTION_END
	else:
		box.anchor_left = 0.5; box.anchor_right = 0.5; box.anchor_top = 1.0; box.anchor_bottom = 1.0
		box.offset_left = -480; box.offset_right = 480; box.offset_top = -176; box.offset_bottom = -18
		box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.add_child(box)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 6); box.add_child(vb)
	var top: BoxContainer = HBoxContainer.new() if hud_side == "bottom" else VBoxContainer.new(); vb.add_child(top)
	var t: Label = G.ui.lbl(title, "mono", 12, RUST_LIGHT, top)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_box = HBoxContainer.new(); btn_box.add_theme_constant_override("separation", 8); top.add_child(btn_box)
	hint_l = G.ui.lbl("", "serif_italic", 18, ON_VEIL, vb)
	hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hint_l.custom_minimum_size = Vector2(w, 0)
	steps_l = RichTextLabel.new(); steps_l.bbcode_enabled = true; steps_l.fit_content = true; steps_l.scroll_active = false
	steps_l.custom_minimum_size = Vector2(w, 0); steps_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steps_l.add_theme_font_override("normal_font", Paint.font("mono")); steps_l.add_theme_font_size_override("normal_font_size", 12)
	vb.add_child(steps_l)
	_btn_sig = ""

## the hidden panel's words, steps and buttons, shown here
func _hud_sync() -> void:
	if not hud: return
	if PZ.hint_l and hint_l.text != PZ.hint_l.text:
		hint_l.text = PZ.hint_l.text
		hint_l.visible = hint_l.text != ""        # no empty gap when there is nothing to say
	if PZ.steps_box:
		var parts := []
		for c in PZ.steps_box.get_children():
			if c is Label and not c.is_queued_for_deletion():
				var done: bool = (c as Label).text.begins_with("●")
				parts.append("[color=#%s]%s[/color]" % ["9fd18a" if done else "b8ab94", (c as Label).text.replace(" ", "\u00A0")])
		var txt := ("     " if hud_side == "bottom" else "\n").join(parts)
		if steps_l.text != txt: steps_l.text = txt
	if PZ.btn_row:
		var live := []
		for c in PZ.btn_row.get_children():
			if c is Button and not c.is_queued_for_deletion(): live.append(c)
		var sig := ""
		for b in live: sig += (b as Button).text + "|"
		if sig != _btn_sig:
			_btn_sig = sig
			for c in btn_box.get_children(): c.queue_free()
			for b in live:
				var src: Button = b
				var mine: Button = G.ui._menu_button("Step back  (Esc)" if src.text.to_lower() == "step back" else src.text, btn_box)
				mine.add_theme_font_size_override("font_size", 16)
				mine.pressed.connect(func(): if is_instance_valid(src): src.pressed.emit())

# --------------------------------------------------------------------------------------------------- testing

func _snap(prefix: String, name: String) -> void:
	if prefix == "" or DisplayServer.get_name() == "headless": return
	for i in 3: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(prefix + name + ".png"); print("[work] saved ", prefix + name)

## a press, a drag along the path (screen points), an optional hold, and a release
func _drag(path: Array, hold := 0.0) -> void:
	var tree := get_tree()
	mouse_button(path[0], true)
	for i in range(1, path.size()):
		var a: Vector2 = path[i - 1]; var b: Vector2 = path[i]
		for k in 8:
			mouse_move(a.lerp(b, (k + 1) / 8.0)); await tree.process_frame
	if hold > 0.0:
		var t0 := Time.get_ticks_msec()
		while (Time.get_ticks_msec() - t0) / 1000.0 < hold:
			mouse_move(path[path.size() - 1]); await tree.process_frame
	mouse_button(path[path.size() - 1], false)
	await tree.process_frame

func _wait_running() -> void:
	_sim = true
	while not running: await get_tree().process_frame
	await get_tree().create_timer(1.3).timeout
