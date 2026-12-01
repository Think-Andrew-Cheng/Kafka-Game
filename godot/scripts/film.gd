class_name Film
extends Node
## One scene of the showcase video, played by the game itself so that it can be recorded:
##
##   Godot --path . --write-movie scene.avi --fixed-fps 30 -- --film=SCENE --quality=3
##
## Nothing here is staged outside the game: each scene sets the story to a point, then "plays" it the way a person
## would. It turns the head, walks, waits for each of the Officer's lines to finish, answers the questions, and does
## the repairs with the same mouse drags a player makes (a drawn cursor stands in for the real one, which a recording
## does not show). A scene opens and closes on black, so the scenes cut together in any order.
## tools/make_video.sh records every scene and joins them. The scenes: open, tour, prep, straps, battery, gears,
## steer, verdict, town, boat.

var G                                   # the game
var scene := ""
var layer: CanvasLayer
var black: ColorRect
var cursor: Polygon2D
var card: VBoxContainer
var fps := 30.0

# ---- the dialogue pilot
var want = null                         # prefixes of the lines to keep (null keeps every line)
var picks := {}                         # prefix of a question -> which answer to give (0 by default)
var beats := {}                         # prefix of a question -> seconds of silence before the (unseen) answer is given
var hold_at := ""                       # do not go on past the line that begins with this
var held := false                       # ... and it has now been spoken to the end
var skip_drawings := false              # the second look at the drawings (BE JUST) is left out
var drop_calls := false                 # leave out what a list of lines does between its lines (the scene does it itself)
var pilot := true
var _hold := 0.0
var _cur = null
var _glance_n := 0
var talk_gaze = "officer"               # where you look while someone speaks ("officer", "" for nothing, or a gaze)

# ---- the view
var gaze = null                         # Vector3: a point. Callable: a moving point. Vector2: (yaw, pitch). null: leave it
var gaze_time := 0.5
var _yv := 0.0
var _pv := 0.0
var _ahead = null                       # while walking with no gaze set: the path a few steps on
var _walk_n := 0                        # (a walk gives way to the next one, or to being placed somewhere else)
var free = null                         # {"xf": Transform3D, "fov": float}: a camera of the film's own
var _soft := 0.0
var _soft_len := 0.0
var _soft_from := Vector3.ZERO
var _mouse := Vector2(960, 620)
var _down := false
var _sheet_was := false
var limit := 170.0                      # seconds a scene may run before it is given up (something did not happen)
var _ran := 0.0

func start(game, which: String) -> void:
	G = game; scene = which
	process_priority = 10
	layer = CanvasLayer.new(); layer.layer = 60; add_child(layer)
	cursor = Polygon2D.new()
	cursor.polygon = PackedVector2Array([Vector2(0, 0), Vector2(0, 21), Vector2(5.5, 16.5), Vector2(9.5, 25), Vector2(13, 23.5), Vector2(9, 15), Vector2(16, 15)])
	cursor.color = Color(0.98, 0.96, 0.9)
	var edge := Line2D.new(); edge.points = cursor.polygon; edge.closed = true; edge.width = 1.6; edge.default_color = Color(0.08, 0.06, 0.05)
	cursor.add_child(edge); cursor.visible = false
	layer.add_child(cursor)
	black = ColorRect.new(); black.color = Color(0, 0, 0, 1); black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	card = VBoxContainer.new(); card.set_anchors_preset(Control.PRESET_FULL_RECT); card.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_theme_constant_override("separation", 22); card.modulate.a = 0.0; card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(card)
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a.begins_with("--filmfps="): fps = float(a.substr(10))
		if a.begins_with("--filmstems="): stems = a.substr(12)
		# --filmaa=msaa: edges smoothed by 4x multisampling alone, with the temporal smoothing off. (Temporal smoothing
		# blends each frame with the last; it smears a face that is moving, which a still screenshot never shows.)
		if a == "--filmaa=msaa":
			var vp := get_viewport()
			vp.use_taa = false; vp.msaa_3d = Viewport.MSAA_4X; vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	Engine.time_scale = 1.0
	# The picture is laid out as a 1280x720 window and drawn at the recording's full size, so words and controls come
	# out half as large again as they would in a 1920x1080 window: a video is watched smaller than a game is played.
	# (A preview recorded at 960x540 is laid out the same way, so it shows the final framing exactly.)
	G.atmos.fixed_output = true
	var win := get_tree().root
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	win.content_scale_size = Vector2i(1280, 720)
	_run.call_deferred()

func _run() -> void:
	for i in 3: await frame()
	if not has_method("_scene_" + scene):
		push_error("no film scene called " + scene); get_tree().quit(); return
	print("[film] scene ", scene)
	# The game's squeak (a 2 kHz chirp) is a reminder and an answer to the hand while playing; in a video it is a beep.
	# Its timer is stopped in game.gd (_squeak_timer); this silences the ones played for a strap, the tear, the wheel.
	G.audio.squeaks = false
	Character.visual_range = 1000.0       # (nobody stands frozen in the distance: a recording has the time to pose them all)
	_stems_setup()
	_sweep()
	await call("_scene_" + scene)
	await fade(1.0, 0.5)
	print("[film] end frame ", Engine.get_process_frames())
	_stems_save()
	await secs(0.15)
	get_tree().quit()

# ------------------------------------------------------------------------------------------- the sound, in two parts
# --filmstems=PATH: besides the movie's own sound track (everything together), the Officer's voice and every other
# sound are kept apart, from the scene's first frame to its last: PATH.voice.wav, PATH.air.wav (the wind, the insects,
# the night, the harbour) and PATH.world.wav (the machine, footsteps, straps, cogs, everything else). With those the
# sound can be mixed again afterwards (the valley quieter, music under the voice) without recording the picture
# again. The game makes all its players on the Master bus except the voice's: here they are moved to buses of their
# own, which play into Master at full level, so the mix itself is unchanged.
var stems := ""
var _stem_rec := {}
var _air := []

func _stems_setup() -> void:
	if stems == "": return
	var world := AudioServer.bus_count
	AudioServer.add_bus(world); AudioServer.set_bus_name(world, "World"); AudioServer.set_bus_send(world, "Master")
	var air := AudioServer.bus_count
	AudioServer.add_bus(air); AudioServer.set_bus_name(air, "Air"); AudioServer.set_bus_send(air, "Master")
	var A: Node = G.audio
	_air = [A.wind, A.cicadas, A.night_p, A.gust_p, A.harbour]
	for b in ["Voice", "World", "Air"]:
		var r := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(b), r)
		_stem_rec[b] = r

## every node there is now, and every one made from here on
func _sweep() -> void:
	get_tree().node_added.connect(_on_node)
	var todo: Array[Node] = [get_tree().root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		_on_node(n)
		todo.append_array(n.get_children())

## Controls that belong to playing, not to the story, are kept out of the picture: the "Step back" buttons and the
## repair views' line of keys. (What the views say about the work itself stays.)
var _controls: Array = []

func _on_node(n: Node) -> void:
	if not _stem_rec.is_empty() and (n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D) and n.bus == &"Master":
		n.bus = &"Air" if n in _air else &"World"
	# (hidden the moment they are made, not at the next frame: a repair view makes its panel anew at every step, and
	# each new "Step back (Esc)" and line of keys was in the picture for one frame, the panel jumping as it went)
	if (n is Button and (n.text as String).to_lower().begins_with("step back")) or (n is Label and (n.text as String).begins_with("WASD")):
		_controls.append(n); (n as Control).visible = false
	# (the drawings' row of buttons: closer, further, done)
	if n is Button and (n.text as String).to_lower().begins_with("done looking") and n.get_parent() is Control:
		_controls.append(n.get_parent()); (n.get_parent() as Control).visible = false

## captions that speak to the player about playing, rather than tell the story, are left out of the video too
func is_instruction(text: String) -> bool:
	for k in ["Look at the Bed and use it", "The clock has appeared"]:
		if text.begins_with(k): return true
	return false

func _stems_save() -> void:
	for b in _stem_rec:
		var r: AudioEffectRecord = _stem_rec[b]
		r.set_recording_active(false)
		var w := r.get_recording()
		if w: w.save_to_wav(stems + "." + (b as String).to_lower() + ".wav")
		print("[film] stem ", b, " ", snappedf(w.get_length(), 0.01) if w else "none", " s")

# =====================================================================================================
# small tools
# =====================================================================================================

func frame() -> void: await get_tree().process_frame
func secs(s: float) -> void: await get_tree().create_timer(maxf(s, 0.01)).timeout
func _ease(k: float) -> float: return k * k * (3.0 - 2.0 * k)

func fade(to: float, s: float) -> void:
	var tw := create_tween()
	tw.tween_property(black, "color:a", to, s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished

## the scene proper starts here: everything before it (loading, setting the scene) is cut from the recording
func begin(fade_in := 0.6) -> void:
	for i in 2: await frame()
	print("[film] start frame ", Engine.get_process_frames())
	for r in _stem_rec.values(): (r as AudioEffectRecord).set_recording_active(true)
	await secs(0.15)
	await fade(0.0, fade_in)

## the game as a player has it once the title is gone, with a story scene set by hand
func in_game(hour: float, hud := true) -> void:
	G.ui.title.visible = false; G.started = true
	G.audio.start()
	G._show_hud(hud)
	G.atmos.set_time(hour)
	G.set_stage(G.S.stage)

func place(x: float, z: float, yaw: float, pitch := -0.08) -> void:
	G.player.seated = false; G.player.up = false
	G.player.pos = Vector3(x, 0, z); G.player.yaw = yaw; G.player.pitch = pitch
	_yv = 0.0; _pv = 0.0
	_walk_n += 1; _ahead = null

## words of the film's own, over black or over the picture
func words(lines: Array, s: float, hold_black := true) -> void:
	for c in card.get_children(): c.queue_free()
	for l in lines:
		var lb: Label = G.ui.lbl(l[0], l[1], l[2], l[3] if l.size() > 3 else Color("#efe7d6"), card)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.add_theme_constant_override("line_spacing", 6)
	var tw := create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.9)
	await tw.finished
	await secs(s)
	tw = create_tween()
	tw.tween_property(card, "modulate:a", 0.0, 0.8)
	await tw.finished
	if not hold_black: pass

# ------------------------------------------------------------------------------------------- looking and walking

func _eye() -> Vector3: return G.cam.global_position

func _aim(p: Vector3) -> Vector2:
	var d := p - _eye()
	return Vector2(atan2(-d.x, -d.z), atan2(d.y, maxf(0.05, Vector2(d.x, d.z).length())))

func _damp(cur: float, target: float, vel: float, smooth: float, dt: float) -> Array:
	var omega := 2.0 / maxf(smooth, 0.0001)
	var x := omega * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - target
	var temp := (vel + omega * change) * dt
	return [target + (change + temp) * e, (vel - omega * temp) * e]

## called by the game each frame once it has set its camera
func frame_camera(cam: Camera3D, dt: float) -> void:
	var g = gaze if gaze != null else _ahead
	if g != null and G.started:
		var aim := Vector2.ZERO
		if g is Vector2: aim = g
		elif g is Callable: aim = _aim(g.call())
		else: aim = _aim(g)
		var ry := _damp(G.player.yaw, G.player.yaw + U.wrapa(aim.x - G.player.yaw), _yv, gaze_time, dt)
		var rp := _damp(G.player.pitch, clampf(aim.y, -1.3, 1.3), _pv, gaze_time, dt)
		G.player.yaw = ry[0]; _yv = ry[1]; G.player.pitch = rp[0]; _pv = rp[1]
		# a hand on a mouse is never quite still
		var tt: float = G.t
		cam.rotation = Vector3(G.player.pitch + sin(tt * 0.83) * 0.0022 + sin(tt * 2.1) * 0.0008, G.player.yaw + sin(tt * 0.61 + 1.3) * 0.003 + sin(tt * 1.7) * 0.001, 0)
	if _soft > 0.0:
		_soft -= dt
		cam.position = _soft_from.lerp(cam.position, _ease(clampf(1.0 - _soft / _soft_len, 0.0, 1.0)))
	if free != null:
		cam.global_transform = free.xf; cam.fov = free.get("fov", 62.0)
	elif cam.fov != 62.0: cam.fov = 62.0

## the next jump of the eye (sitting down, standing up) is taken as a movement, not a cut
func soften(s: float) -> void:
	_soft = s; _soft_len = s; _soft_from = _eye()

func look(g, s: float, time := 0.5) -> void:
	gaze = g; gaze_time = time
	await secs(s)

func officer_head() -> Vector3: return G.chars.officer.head_pos() + Vector3(0, -0.1, 0)   # (a little head room)

## walk along the points (x, z), easing off and to a stop, with the game's own head bob and footsteps
func walk(points: Array, speed := 2.2) -> void:
	_walk_n += 1
	var me := _walk_n
	var pts := [Vector2(G.player.pos.x, G.player.pos.z)] + points
	var lens := [0.0]
	for i in range(1, pts.size()): lens.append(lens[i - 1] + (pts[i] as Vector2).distance_to(pts[i - 1]))
	var total: float = lens[lens.size() - 1]
	var at := func(along: float) -> Vector2:
		var q := clampf(along, 0.0, total)
		for i in range(1, pts.size()):
			if q <= lens[i] or i == pts.size() - 1:
				var seg: float = lens[i] - lens[i - 1]
				return (pts[i - 1] as Vector2).lerp(pts[i], 0.0 if seg < 1e-5 else clampf((q - lens[i - 1]) / seg, 0.0, 1.0))
		return pts[pts.size() - 1]
	var s := 0.0; var v := 0.0
	while s < total - 0.01:
		await frame()
		if me != _walk_n: return
		var dt := 1.0 / fps
		v = minf(minf(v + 2.6 * dt, speed), sqrt(2.0 * 2.2 * maxf(total - s, 0.0)) + 0.12)
		s += v * dt
		var p: Vector2 = at.call(s)
		G.player.pos = Vector3(p.x, 0, p.y)
		var b0: float = G.player.bob
		G.player.bob += dt * 9.0 * v / 2.9
		if floor(b0 / PI) != floor(G.player.bob / PI): G._footstep(G.player.pos, 0.8)
		var a: Vector2 = at.call(s + 4.0)
		if a.distance_to(p) > 0.6: _ahead = Vector3(a.x, Terrain.ground_at(a.x, a.y) + 1.5, a.y)
	_ahead = null

# ------------------------------------------------------------------------------------------- the dialogue pilot

## the game passes every list of lines through here: only the wanted ones are spoken
func cut(lines: Array) -> Array:
	if want == null: return lines.duplicate()
	var out := []
	for l in lines:
		if l is Callable:
			if not drop_calls: out.append(l)
			continue
		for w in want:
			if (l.text as String).begins_with(w):
				out.append(l); break
	return out

func _process(dt: float) -> void:
	_ran += dt
	if _ran > limit:
		print("[film] GAVE UP: scene ", scene, " was still running after ", limit, " s (stage ", G.S.stage, ")")
		set_process(false); get_tree().quit(); return
	# The video shows the story, not the controls: no next-step box, no time of day, no crosshair, no key prompts in
	# the walking view. (In the repair views the label under the hand stays: "J. K." is one of them. So does the
	# procedure's own clock.)
	G.ui.toggles.visible = false; G.ui.objective.visible = false; G.ui.tod_label.visible = false; G.ui.cross.visible = false
	if not G.ui.working: G.ui.prompt.visible = false
	for c in _controls:
		if is_instance_valid(c): (c as Control).visible = false
	# (the drawings' own words stay, without the sentence about the mouse)
	var dh: Label = G.ui.draw_hint
	if dh != null and G.ui.drawings.visible:
		var cut_at := dh.text.find(" Drag to move it")
		if cut_at > 0: dh.text = dh.text.substr(0, cut_at)
	cursor.position = _mouse
	_watch("machine", G.S.get("machine", "")); _watch("stage", G.S.get("stage", "")); _watch("work", G.ui.working)
	_watch("drawings", G.ui.drawings.visible); _watch("stone", G.ui.stone.visible); _watch("ended", G.ended)
	_watch("boat", float(G.S.get("inBoat", 0.0)) > 0.0); _watch("vision", G.vision_want > 0.5); _watch("talk", G.D.active)
	if not pilot: return
	var D: Dictionary = G.D
	if not D.active or D.cur == null:
		_hold = 0.0; _cur = null; return
	if not is_same(D.cur, _cur):
		_cur = D.cur; _hold = 0.0; held = false
		cue(("say " if D.cur.who == "officer" else "tell ") + (D.cur.text as String).left(44))
		_line_started(D.cur)
	if D.typing or G.audio.voice_playing(): return
	_hold += dt
	var text: String = D.cur.text
	var need := 0.45 if (D.cur.who == "officer" and G.audio.has_voice(text)) else clampf(text.length() * 0.02 + 0.5, 1.3, 4.6)
	if D.choosing:
		# The player's answers are not shown in the video (Game.finish_typing leaves the list out): a line that ends
		# in a choice is held like any other, a beat longer where the answer matters, and the story goes the way
		# picked for it here.
		var i := 0
		for k in picks:
			if text.begins_with(k): i = picks[k]
		for k in beats:
			if text.begins_with(k): need += beats[k]
		if _hold >= need:
			_hold = 0.0; G.choose(i)
		return
	if hold_at != "" and text.begins_with(hold_at):
		if _hold >= 0.5: held = true
		return
	if _hold >= need:
		_hold = 0.0; G.next()

## A moment of the plot, written to the log as "[film] cue FRAME name": the score is laid out against these
## (tools/make_score.py), so that the music and the levels of the game's own sounds follow the story.
func cue(what: String) -> void:
	print("[film] cue ", Engine.get_process_frames(), " ", what)

var _seen := {}
func _watch(k: String, v) -> void:
	if not _seen.has(k) or _seen[k] != v:
		_seen[k] = v; cue(k + " " + str(v))

## where a player's eyes go as a line begins: to the speaker, and for a moment to whatever he points at
func _line_started(l: Dictionary) -> void:
	if talk_gaze is String and talk_gaze == "": return
	_glance_n += 1
	var me := _glance_n
	var home = Callable(self, "officer_head") if (talk_gaze is String) else talk_gaze
	var ps = l.get("pose", null)
	var key = null
	if ps != null: key = ps.get("at", ps.get("look", null))
	if key is String and key in ["player", "hand"]: key = null
	if G.chars.officer.lying and talk_gaze is String: home = Vector3(0.1, 1.25, 0.3)   # (he is on the Bed)
	if key == null:
		if home != null: gaze = home; gaze_time = 0.55
		return
	var target: Vector3 = G.officer.resolve_at(key)
	var dur: float = ps.get("dur", 6.0)
	if l.who != "officer":
		gaze = target; gaze_time = 0.6
		return
	if home != null: gaze = home; gaze_time = 0.55
	await secs(minf(1.4, dur * 0.2))
	if me != _glance_n: return
	gaze = target; gaze_time = 0.6
	await secs(clampf(dur * 0.4, 1.8, 4.2))
	if me != _glance_n: return
	if home != null: gaze = home; gaze_time = 0.7

func talk_end() -> void:
	while G.D.active: await frame()

func talk_held() -> void:
	while not held: await frame()

## wait for the line that begins with these words to come up
func line(prefix: String) -> void:
	while G.D.cur == null or not (G.D.cur.text as String).begins_with(prefix): await frame()

## speak lines of the story from here (their words must be the story's own, so that the recorded voice is found)
func speak(lines: Array) -> void:
	var keep = want
	want = null
	G.say(lines)
	want = keep
	await talk_end()

# ------------------------------------------------------------------------------------------- the hand

func _send_move(w, m: Vector2) -> void:
	if w is BedWork: w._motion(m)
	else: w.mouse_move(m)

func _send_button(w, m: Vector2, pressed: bool) -> void:
	_down = pressed
	if w is BedWork:
		if pressed: w._press(m)
		else: w._release(m)
	else: w.mouse_button(m, pressed)

## the cursor travels the path (screen points) in s seconds, easing off and to rest
func trace(w, path: Array, s: float, eased := true) -> void:
	var pts := [_mouse] + path
	var lens := [0.0]
	for i in range(1, pts.size()): lens.append(lens[i - 1] + (pts[i] as Vector2).distance_to(pts[i - 1]))
	var total: float = lens[lens.size() - 1]
	var n := maxi(2, int(round(s * fps)))
	for f in n:
		var k := (f + 1.0) / n
		var d := (_ease(k) if eased else k) * total
		var p: Vector2 = pts[pts.size() - 1]
		for i in range(1, pts.size()):
			if d <= lens[i]:
				var seg: float = lens[i] - lens[i - 1]
				p = (pts[i - 1] as Vector2).lerp(pts[i], 0.0 if seg < 1e-5 else (d - lens[i - 1]) / seg)
				break
		_mouse = p
		_send_move(w, p)
		await frame()

func click(w, p: Vector2, travel := 0.5, rest := 0.25) -> void:
	await trace(w, [p], travel)
	await secs(0.12)
	_send_button(w, p, true)
	for i in 3: await frame()
	_send_button(w, p, false)
	await secs(rest)

## press at the first point, carry along the rest, let go; hold keeps it there a while before letting go
func drag(w, path: Array, s: float, travel := 0.45, hold := 0.0, rest := 0.25, eased := true) -> void:
	await trace(w, [path[0]], travel)
	await secs(0.1)
	_send_button(w, path[0], true)
	for i in 2: await frame()
	await trace(w, path.slice(1), s, eased)
	var n := int(hold * fps)
	for i in n:
		_send_move(w, _mouse); await frame()
	_send_button(w, _mouse, false)
	await secs(rest)

func circle(c: Vector2, r: Vector2, a0: float, a1: float, n := 24) -> Array:
	var out := []
	for i in n + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out

## the repair view has opened and its camera has arrived
func work_ready(w) -> void:
	while w == null or not is_instance_valid(w) or not w.running or w.cam == null: await frame()
	w._sim = true
	await secs(0.3)
	while w._cam_tw != null and w._cam_tw.is_valid() and w._cam_tw.is_running(): await frame()   # (its camera is still moving in)
	await secs(0.45)
	if w.hint_l and (w is BedWork or w.hud_side == "bottom"): w.hint_l.add_theme_font_size_override("font_size", 21)
	_mouse = get_viewport().get_visible_rect().size * Vector2(0.5, 0.6)
	cursor.visible = true

func work_over(w) -> void:
	while is_instance_valid(w) and w.running: await frame()
	cursor.visible = false

# ------------------------------------------------------------------------------------------- setting the story

## the preparation, at one of its jobs: the man on the Bed, the Soldier beside him, the Officer at hand
func prep_state(stage: String, strapped: bool) -> void:
	G.S.prep = {"straps": 0}
	G.prep_lay()
	for i in 3: G.app.strap_state(i, ("chain" if i == 2 else "closed") if strapped else "open")
	G.S.prepHarrow = Puzzles.harrow_at(0, 2, 3, -1)
	var p: Dictionary = G.S.prep
	var st := {}
	for d in Puzzles.STRAP_DEFS:
		st[d.id] = {"buckled": true, "hole": d.want, "ok": true, "felt": "one finger"} if strapped else {"buckled": false, "hole": 0, "ok": false, "felt": ""}
	p.st = st
	p.neck = "locked" if strapped else "leather"
	if strapped: p.chained = true
	G.set_stage(stage)

# =====================================================================================================
# the scenes
# =====================================================================================================

const MACHINE := Vector3(0, 2.6, 0.3)
const BED_SIDE := Vector3(0.45, 0.8, 0.66)       # a point on the Bed's own flank (looking at the man reads "look at him")

## the title, the walk down into the valley, the Officer, the cane chair
## (The scenes' hours run from 11:00 to 14:45 in the valley: at full quality its floor is in the cliffs' shadow from
## about 14:40, and the machine's end is better seen in the sun. The teahouse and the boat are at dusk.)
func _scene_open() -> void:
	want = ["It is a remarkable piece of apparatus", "I had a chair brought out", "Of course. The chair first", "The apparatus has three parts"]
	hold_at = "The apparatus has three parts"
	await begin(1.4)
	await secs(3.6)
	await fade(1.0, 0.6)
	G.begin_game()
	gaze = MACHINE; gaze_time = 0.9
	await secs(0.3)
	await fade(0.0, 0.9)
	await secs(1.4)
	var pts := []
	for z in [25.0, 22.0, 19.0, 16.0, 13.0, 10.5]: pts.append(Vector2(Terrain.path_x(z), z))
	pts.append(Vector2(1.1, 8.4)); pts.append(Vector2(1.15, 7.0))
	await walk(pts, 2.4)
	# (the machine stays in view while he walks over, and you turn to him as he arrives: temporal smoothing blurs a
	# face that is moving, and it is the first face in the film)
	gaze = Vector3(0.9, 2.0, 0.6); gaze_time = 0.9
	while not G.D.active: await frame()
	gaze = Callable(self, "officer_head"); gaze_time = 0.7
	await talk_end()                                  # ... "The chair first. Then the machine. Then, if there is time, the man."
	gaze = Vector3(0.4, 0.75, 4.4); gaze_time = 0.6
	await secs(0.7)
	await walk([Vector2(0.62, 5.5)], 1.5)
	await secs(1.2)
	soften(0.9)
	G.act("chair")
	gaze = Vector2(0.0, -0.06); gaze_time = 0.5
	await secs(1.0)
	await talk_held()
	await secs(0.4)

## the Bed, the Harrow and the sentence, and the old Commandant's drawings
func _scene_tour() -> void:
	in_game(11.4)
	G._jump("tour")
	place(-0.3, 3.85, 0.0, -0.1)
	want = ["The man is laid here face down", "The sentence, for this man", "There would be no point in telling him", "Would you care to see the drawings"]
	picks = {"The sentence, for this man": 0}                     # "Does he know his sentence?"
	gaze = Vector3(0.1, 1.1, 0.35); gaze_time = 0.7
	await begin()
	await walk([Vector2(-0.35, 2.6)], 1.5)
	await secs(1.1)
	G.act("bed")
	await talk_end()
	gaze = Vector3(0, 4.5, 0.6); gaze_time = 0.7                  # up at the Designer, a moment only
	await walk([Vector2(-0.45, 3.5)], 1.2)
	await secs(1.3)
	G.act("designer")                                             # (its lines are left out)
	gaze = Vector3(0, 2.15, 0.6); gaze_time = 0.7
	await walk([Vector2(-0.45, 2.9)], 1.2)
	await secs(1.0)
	G.act("harrow")
	while not G.ui.drawings.visible: await frame()
	await _look_at_drawing()

## in the drawings: look closer and closer at one corner, where a castle is hidden
func _look_at_drawing() -> void:
	var ui = G.ui
	await secs(1.3)
	var n := int(4.0 * fps)
	for i in n:
		var vw: float = ui.draw_view.size.x; var vh: float = ui.draw_view.size.y
		var s: float = minf(vw / 900.0, vh / 600.0) * ui.DV.z
		var at := Vector2(ui.DV.x + 116.0 * s, ui.DV.y + 104.0 * s)
		ui.dv_zoom(pow(4.6, 1.0 / n), at)
		await frame()
	# bring the corner to the middle of the view
	var m := int(1.5 * fps)
	var x0: float = ui.DV.x; var y0: float = ui.DV.y
	var s1: float = minf(ui.draw_view.size.x / 900.0, ui.draw_view.size.y / 600.0) * ui.DV.z
	var x1: float = ui.draw_view.size.x * 0.5 - 122.0 * s1; var y1: float = ui.draw_view.size.y * 0.5 - 108.0 * s1
	for i in m:
		var k := _ease((i + 1.0) / m)
		ui.DV.x = lerpf(x0, x1, k); ui.DV.y = lerpf(y0, y1, k); ui.dv_apply()
		await frame()
	await secs(4.0)

## the case against the man and the sentence passed on him; the old days; the Officer's request
func _scene_prep() -> void:
	in_game(12.0)
	G._jump("tour")
	G.S.stage = "trial"; G.S.inspected = {"bed": true, "designer": true, "harrow": true}
	G.chars.officer.position = Vector3(1.35, 0, 2.2)
	place(-0.45, 3.2, -0.55, -0.02)
	want = ["You should know the case", "Last night at two", "The captain came to me an hour ago", "Had I questioned him first",
		"You should have seen an execution in the old days", "Soldier. Prepare him", "You see what I must work with"]
	# ("Without a hearing?": its reply follows on from the line before it by itself, which matters now that the
	# answers are not seen. "I see." -> "I knew you would." would be an answer to nothing.)
	picks = {"The captain came to me an hour ago": 0}
	drop_calls = true                                             # (the vision of the old days is brought on below)
	gaze = Callable(self, "officer_head")
	await begin()
	await secs(0.6)
	G.trial()
	# the old days: the crowd stands on the slopes while he speaks of it, and you look round at them
	await line("You should have seen an execution in the old days")
	talk_gaze = ""; _glance_n += 1
	await secs(1.0)
	G.vision_want = 1.0; G.audio.fanfare()
	await secs(0.8)
	var n := int(8.2 * fps)
	for i in n:
		gaze = Vector2(lerpf(1.75, 0.5, _ease((i + 1.0) / n)), 0.2); gaze_time = 0.9   # (the open slopes to the left of the machine)
		await frame()
	talk_gaze = "officer"; gaze = Callable(self, "officer_head"); gaze_time = 0.8
	await line("Soldier. Prepare him")
	G.vision_want = 0.0
	# the Soldier lays the man on the Bed (and, for the film, waits at its foot, clear of the straps)
	while not G.chars.condemned.lying: await frame()
	_soldier_aside()
	while G.S.stage != "prepStraps": await frame()
	gaze = BED_SIDE; gaze_time = 0.8
	await walk([Vector2(0.75, 2.3)], 1.3)
	await secs(2.0)

func _soldier_aside() -> void:
	G.chars.soldier.position = Vector3(-1.85, 0, 1.45); G.chars.soldier.rotation.y = PI * 0.85
	G.COLLIDE.soldier.x = -1.85; G.COLLIDE.soldier.z = 1.45

## the straps: a wrist, the neck strap that tears (J. K.), then the Soldier's chain
func _scene_straps() -> void:
	in_game(12.6)
	prep_state("prepStraps", false)
	var p: Dictionary = G.S.prep
	for id in ["la", "ra", "rw"]:
		var d0: Dictionary = G.puzzles._def(id)
		p.st[id] = {"buckled": true, "hole": d0.want, "ok": true, "felt": "one finger"}
	G.chars.officer.position = Vector3(2.45, 0, 2.75)
	_soldier_aside()                                  # (beside the man he stood between you and the straps)
	place(0.85, 1.75, 0.3, -0.3)
	want = ["Torn. Of course it is torn"]
	gaze = BED_SIDE; gaze_time = 0.6
	await begin()
	await secs(1.5)
	gaze = null
	G.act("bed")
	while G.puzzles.bed_work == null: await frame()
	var w: BedWork = G.puzzles.bed_work
	await work_ready(w)
	# the left wrist: into the buckle, along to the fifth hole, a finger under it
	var d := G.puzzles._def("lw") as Dictionary
	await drag(w, [w._screen(w._tip("lw")), w._screen(w._buckle("lw"))], 0.8)
	var t0: Vector2 = w._screen(w._tip("lw")); var along: Vector2 = w._pull_dir("lw")
	await drag(w, [t0, t0 + along * BedWork.HOLE_PX * (d.want - 1)], 1.1, 0.4)
	await click(w, w._screen(w._buckle("lw")), 0.45, 1.4)
	print("[film] straps: left wrist ", p.st.lw)
	# the neck: someone has scratched two letters beside the buckle
	var na: Vector2 = w._screen(w._tip("nk")); var nb: Vector2 = w._screen(w._buckle("nk"))
	await trace(w, [na], 0.6)
	await secs(0.15)
	_send_button(w, na, true)
	cue("jk")
	await secs(3.8)                                   # "J. K."
	await trace(w, [nb], 0.8)
	_send_button(w, nb, false)
	print("[film] straps: neck strap ", p.st.nk, " ", p.neck)
	await secs(0.8)
	var nt: Vector2 = w._screen(w._tip("nk")); var nal: Vector2 = w._pull_dir("nk")
	await drag(w, [nt, nt + nal * BedWork.HOLE_PX * 1.25], 0.9, 0.4, 0.0, 0.0)
	print("[film] straps: after the pull ", p.st.nk, " ", p.neck, " closing ", w.closing)
	cue("tear")
	cursor.visible = false
	await work_over(w)                                # it tears
	print("[film] straps: first visit over, stage ", G.S.stage)
	gaze = Callable(self, "officer_head"); gaze_time = 0.5
	while not G.D.active: await frame()
	await talk_end()
	# the Soldier's chain
	while G.S.stage != "prepChain": await frame()
	var keep = want
	want = []
	gaze = func(): return G.chars.soldier.head_pos()
	gaze_time = 0.55
	await secs(1.6)
	G.act("soldier")                                  # (his line is left out: the chain is simply in your hand)
	want = keep
	gaze = BED_SIDE; gaze_time = 0.55
	await secs(1.4)
	gaze = null
	G.act("bed")
	await secs(0.2)
	await work_ready(w)
	var c: Vector2 = w._screen(w._frame("nk").origin)
	var first: Vector2 = c + Vector2(95, 0)
	await trace(w, [w._screen(w.chain_tip)], 0.6)
	await secs(0.1)
	_send_button(w, _mouse, true)
	await trace(w, [first], 0.5)
	# round and round his neck until it is wound twice (the count is the game's: the way the hand came across to
	# the starting point is part of it, so a fixed number of turns fell short at some frame rates)
	# (the hand gathers way and loses it again: it used to go round at one speed from its first frame to its last)
	var ang := 0.0; var wound_for := 0.0
	while p.get("chainStep", "") != "wound" and ang < 360.0 * 4.5:
		wound_for += 1.0 / fps
		ang += 235.0 / fps * U.ss(0.0, 0.4, wound_for + 0.06)
		_mouse = c + Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang))) * Vector2(95, 70)
		_send_move(w, _mouse)
		await frame()
	var ease_off := int(0.4 * fps)
	for i in ease_off:
		ang += 235.0 / fps * (1.0 - U.ss(0.0, 1.0, float(i + 1) / ease_off))
		_mouse = c + Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang))) * Vector2(95, 70)
		_send_move(w, _mouse)
		await frame()
	_send_button(w, _mouse, false)
	print("[film] straps: chain wraps ", p.get("chainWraps", 0.0), " step ", p.get("chainStep", ""))
	await secs(0.5)
	await drag(w, [w._screen(w.chain_tip), w._screen(w.ring_pos)], 0.8)
	print("[film] straps: chain step ", p.get("chainStep", ""))
	await secs(0.3)
	await click(w, w._screen(w.padlock.global_position), 0.5, 0.3)
	cursor.visible = false
	await work_over(w)
	print("[film] straps: neck ", p.neck, " chained ", p.get("chained", false))
	cue("chained")
	gaze = Vector3(0.1, 1.1, 0.3)
	await secs(0.9)

## the battery crate, with the requisition slip for K.
func _scene_battery() -> void:
	in_game(13.1)
	prep_state("prepBattery", true)
	var crate: Vector3 = G.app.battery.global_position
	var from := crate + Vector3(crate.x, 0, crate.z).normalized() * 1.9
	G.chars.officer.position = Vector3(-0.9, 0, 1.7); G.chars.officer.rotation.y = -2.2
	place(from.x, from.z, atan2(from.x - crate.x, from.z - crate.z), -0.4)
	gaze = crate + Vector3(0, 0.35, 0); gaze_time = 0.6
	await begin()
	await secs(1.5)
	gaze = null
	G.act("battery")
	await secs(0.2)
	var w = G.puzzles._work("battery")
	await work_ready(w)
	var PZ = G.puzzles
	var p: Dictionary = PZ.P(); var B: Dictionary = PZ.battery_state()
	# (to keep the scene short the Designer's bank is already wired and the crusted terminal already scrubbed; the
	# water, the Bed's two leads and the switches are done here)
	p.canteen = true; B.crust = 0
	for wr in B.wires:
		match wr.id:
			"d+": wr.end = "J2+"
			"d-": wr.end = "J3-"
			"j2": wr.a = "J2-"; wr.b = "J3+"
	PZ.pv.refresh()
	for i in 3: await frame()
	var at := func(q: Vector2) -> Vector2: return w._screen(w._plate(q))
	# the slip tucked under the lid
	cue("slip")
	await click(w, at.call(Vector2(673, 63)), 0.7, 4.8)
	# the main switch open, water into the dry jar
	var mp := Vector2(340, 75)
	var up := Vector2(cos(-1.1), sin(-1.1)) * 42
	await drag(w, [at.call(mp + Vector2(42, 0)), at.call(mp + up)], 0.45, 0.6)
	await drag(w, [at.call(Vector2(240, 416)), at.call(Vector2(470, 270))], 0.9, 0.6, 1.0)
	# the Bed's leads to its jars
	for mv in [["j1", "b", "J1+"], ["b-", "end", "J1-"]]:
		await drag(w, [at.call(w._lug_q(mv[0], mv[1])), at.call(Puzzles.term_pos(mv[2]))], 0.6, 0.4, 0.0, 0.15)
	# the two banks, then the main
	for k in [[70, 158], [650, 158]]:
		var piv := Vector2(k[0] - 20, k[1] - 11)
		await drag(w, [at.call(piv + up), at.call(piv + Vector2(42, 0))], 0.4, 0.4, 0.0, 0.15)
	await drag(w, [at.call(mp + up), at.call(mp + Vector2(42, 0))], 0.45, 0.45)
	var e: Dictionary = PZ.battery_eval(B)
	print("[film] battery: bed v=", e.b.v, " designer v=", e.d.v, " main=", B.main, " jarFull=", p.get("jarFull", false))
	cursor.visible = false
	await work_over(w)
	print("[film] battery result wired=", p.get("wired", false))
	cue("awake")
	gaze = Callable(self, "officer_head"); gaze_time = 0.6
	await speak([G.O_("Listen. You hear it? The Bed is awake.", {"look": "bed", "expr": "delighted", "dur": 4})])
	await secs(0.3)

## up the ladder: the Designer's gears, with the apple core and the thing that is not a cog
func _scene_gears() -> void:
	in_game(13.6)
	prep_state("prepGears", true)
	var p: Dictionary = G.S.prep
	p.wired = true; p.oil = 3; p.gtool = "oil"; p.spare = true
	p.dry = {"B": false, "R": true}
	G.player.up = true; G.player.yaw = 0.62; G.player.pitch = -0.75
	G.chars.officer.position = Vector3(2.2, 0, 1.6)
	var face := Vector3(0, 4.45, 0.62)
	gaze = face; gaze_time = 0.7
	talk_gaze = ""
	await begin()
	await secs(1.6)
	gaze = null
	G.act("designer")
	await secs(0.2)
	var w = G.puzzles._work("gears")
	await work_ready(w)
	var PZ = G.puzzles
	var ledge: Dictionary = w._ledge_layout()
	cue("apple")
	await click(w, w._screen(ledge["apple"]), 0.7, 3.8)
	cue("odradek")
	await click(w, w._screen(ledge["spool"]), 0.4, 4.8)
	# the pinion onto the empty axle; the new cog in place of the worn one
	await drag(w, [w._screen(ledge["cog:g8"]), w._screen(w._plate(w._axle("B")))], 0.8)
	ledge = w._ledge_layout()
	await drag(w, [w._screen(ledge["cog:s18"]), w._screen(w._plate(w._axle("A")))], 0.9)
	# the oil can over the dry bearing
	ledge = w._ledge_layout()
	await drag(w, [w._screen(ledge["oil"] + Vector3(0, 0.04, 0)), w._screen(w._plate(w._axle("R")))], 0.8, 0.45, 1.5)
	# the drawing onto the drum
	ledge = w._ledge_layout()
	await drag(w, [w._screen(ledge["drawing"]), w._screen(w._plate(Vector2(540, 165)))], 0.8)
	# the crank, round by its handle until the red mark stands under the pointer
	var Dx: Vector2 = w._axle("D")
	var a0: float = p.spin.D
	var h0: Vector2 = w._screen(w._plate(Dx + Vector2(cos(deg_to_rad(a0)), sin(deg_to_rad(a0))) * 58))
	await trace(w, [h0], 0.5)
	_send_button(w, h0, true)
	var turned := 0.0; var cranked := 0.0
	while turned < 1100.0:
		cranked += 1.0 / fps
		turned += 210.0 / fps * U.ss(0.0, 0.45, cranked + 0.06)        # (the crank is got going, not flung)
		var a := deg_to_rad(a0 + turned)
		_mouse = w._screen(w._plate(Dx + Vector2(cos(a), sin(a)) * 58))
		_send_move(w, _mouse)
		await frame()
		if turned > 120.0 and PZ._aligned(): break
	_send_button(w, _mouse, false)
	print("[film] crank turned ", turned, " aligned ", PZ._aligned(), " meshes ", PZ._meshes().ok, " A ", p.ax.A, " B ", p.ax.B, " dry ", p.dry, " clipped ", p.get("clipped", false))
	await secs(0.5)
	# the engaging lever, right down
	var lt: Vector2 = PZ.LEVER + Vector2(cos(deg_to_rad(-60.0)), sin(deg_to_rad(-60.0))) * 52
	await drag(w, [w._screen(w._plate(lt)), w._screen(w._plate(PZ.LEVER + Vector2(52, 20)))], 0.5, 0.5)
	cursor.visible = false
	await work_over(w)
	print("[film] gears ", p.get("gears", ""))
	cue("turns")
	gaze = face; gaze_time = 0.7                                  # the Designer's face, turning, while he calls up
	await speak([G.O_("It turns! Listen to it. Like the old days.", {"look": "designer", "expr": "rapture", "dur": 4})])
	await secs(0.4)

## the brass wheel: depth, square, clamp. Then it begins.
func _scene_steer() -> void:
	in_game(14.0)
	prep_state("prepHarrow", true)
	var p: Dictionary = G.S.prep
	p.wired = true; p.gears = "done"; G.S.cogFixed = true
	p.m = 0; p.xs = 2; p.tx = 1; p.tz = -1; p.clamp = false       # (one corner screw is still to turn: the others are level)
	G.chars.officer.position = Vector3(1.1, 0, 2.6)
	place(2.55, 0.75, 1.9, -0.15)
	gaze = Vector3(1.85, 1.15, 1.0); gaze_time = 0.6
	want = ["The Harrow settles", "Twelve hours. It begins now"]
	await begin()
	await secs(1.5)
	gaze = null
	G.act("wheel")
	await secs(0.2)
	var w = G.puzzles._work("steer")
	await work_ready(w)
	# the last corner screw, a quarter turn: the bubble sits level
	var c: Vector2 = w._world_screen((w.screws["1,-1"] as Node3D).global_position)
	await drag(w, [c + Vector2(0, -4)] + circle(c, Vector2(40, 40), -90, 15, 14), 0.8, 0.5, 0.0, 0.6)
	await drag(w, [w._world_screen(w.knob.global_position), w._world_screen(w.plate.global_transform * Vector3(0.06, 0.02, 0.016))], 0.8, 0.5)
	var wc: Vector2 = w._world_screen(w._wheel().global_position); var r: float = w._wheel_rim_px()
	await drag(w, circle(wc, Vector2(r, r), -90, 50, 28), 1.5, 0.5, 0.0, 0.7)
	await drag(w, circle(wc, Vector2(r, r), 0, -60, 14), 0.8, 0.4, 0.0, 0.4)
	await drag(w, [w._world_screen(w._clamp_tip()), w._world_screen(w.plate.global_transform * Vector3(-0.02, -0.04, 0.022))], 0.6, 0.5)
	print("[film] steer m=", p.m, " xs=", p.xs, " tx=", p.tx, " tz=", p.tz, " clamp=", p.clamp)
	cursor.visible = false
	await work_over(w)
	print("[film] steer steered=", p.get("steered", false))
	cue("steered")
	gaze = Callable(self, "officer_head"); gaze_time = 0.6
	await secs(0.3)
	G.finish_prep(true)
	await secs(0.5)
	await talk_end()
	gaze = Vector3(0.0, 1.5, 0.3); gaze_time = 0.9
	await walk([Vector2(1.9, 3.3), Vector2(0.9, 4.3)], 1.3)
	await secs(2.6)

## the verdict, and what the Officer does about it
func _scene_verdict() -> void:
	in_game(14.3)
	G._jump("begun")
	place(0.7, 5.0, 0.25, -0.05)
	# What leads to his end is kept, so that it is an end and not a turn: his plea (the new Commandant will use your
	# word against the machine; he asks you to speak for it), your answer (shown as a line of the story,
	# since the video does not show your choices), his silence and his smile, the man unstrapped, the sentence he
	# means for himself (BE JUST), and his setting the machine to write it.
	want = ["The new Commandant means to end all this", "He will call your answer the judgment of the world", "Help me. Say that you saw justice done here",
		"So. You have seen it working", "For a while the Officer says nothing", "Then the time has come",
		"He goes to the Bed and loosens the straps", "You are free.", "Be just. That is what it says", "Then I will set it myself",
		"He reaches up into the Designer", "Then he takes off his jacket", "He lies down on the Bed", "The machine is still", "The Officer’s face is as it was in life"]
	skip_drawings = true
	beats = {"So. You have seen it working": 4.4}                 # (your answer, in a line of the story)
	gaze = Vector3(0, 1.6, 0.3); gaze_time = 0.8
	await begin()
	await secs(1.3)
	gaze = Callable(self, "officer_head")
	await walk([Vector2(1.6, 3.2)], 1.5)
	await secs(1.0)
	G.act("officer")
	await line("So. You have seen it working")
	await secs(0.5)
	while G.D.typing or G.audio.voice_playing(): await frame()
	G.caption("You tell him plainly: you are opposed to this procedure, and tomorrow you will say so.", 4.4)
	while G.S.stage != "ending": await frame()
	# from here the scene decides where to look. Step back to where all of it can be seen: the man he frees, the
	# sand where the jacket will lie, the Bed
	talk_gaze = ""
	gaze = Callable(self, "officer_head"); gaze_time = 0.6
	walk([Vector2(2.2, 3.9), Vector2(2.75, 4.5)], 1.5)
	await line("He goes to the Bed and loosens the straps")
	gaze = func(): return G.chars.condemned.head_pos()
	gaze_time = 0.8
	await line("You are free.")
	gaze = Callable(self, "officer_head"); gaze_time = 0.6
	await secs(1.4)
	gaze = func(): return G.chars.condemned.head_pos()
	await secs(2.4)
	gaze = Callable(self, "officer_head")
	await line("He reaches up into the Designer")
	gaze = Vector3(0.6, 4.1, 0.6); gaze_time = 0.9                # the Designer, as he sets it for himself
	await secs(3.2)
	gaze = Callable(self, "officer_head"); gaze_time = 0.8
	await line("Then he takes off his jacket")
	await secs(2.6)                                               # him, in his shirt
	gaze = Vector3(1.75, 0.12, 2.05); gaze_time = 0.7             # the jacket, folded on the sand
	await secs(3.0)
	gaze = Callable(self, "officer_head"); gaze_time = 0.7
	await line("He lies down on the Bed")
	gaze = Vector3(0.25, 1.25, 0.2); gaze_time = 0.8
	while G.S.machine != "running": await frame()
	gaze = Vector3(0, 2.3, 0.3); gaze_time = 1.0
	await walk([Vector2(1.6, 5.3), Vector2(0.55, 5.7)], 1.3)
	while G.S.machine != "breaking": await frame()
	gaze = Vector3(0, 4.3, 0.6); gaze_time = 0.9                  # the Designer shudders; the cogs work loose
	await secs(4.4)
	gaze = Vector3(0.3, 0.45, 2.7); gaze_time = 1.1               # ... and roll across the sand
	await secs(3.0)
	gaze = Vector3(0, 1.6, 0.3); gaze_time = 1.0                  # the Harrow, down on him
	while G.S.machine != "dead": await frame()
	gaze = func(): return G.chars.officer.head_pos()
	gaze_time = 0.9
	await walk([Vector2(1.7, 4.2), Vector2(2.15, 2.75)], 1.2)
	while not G.D.active: await frame()
	await talk_end()
	await secs(1.7)

## what is left standing after the Officer's end, as the story has it when you turn to leave
func _aftermath() -> void:
	G._jump("begun")
	var Of: Character = G.chars.officer; var Cn: Character = G.chars.condemned
	G.app.straps_reset(); G.S.prepHarrow = null
	G.S.unchained = true
	G.stand_up(Cn, -0.95, 1.35, PI * 0.95); Cn.play("idle", 0.2); Cn.stripped = true; Cn.mood = {"smile": 0.4, "browUp": 0.2}
	G.COLLIDE.condemned.x = -0.95; G.COLLIDE.condemned.z = 1.35; G.COLLIDE.condemned.r = 0.42
	G.strip_officer()
	G.lay_on_bed(Of); Of.mood = {}; Of.blink_t = 1e9; G.COLLIDE.officer.r = 0.0
	G.officer.mode = "stand"; G.officer.follow = null
	G.S.silentRun = true; G.S.machine = "dead"; G.ui.clock_box.visible = false
	for e in G.app.gears.filter(func(x): return x.front): G.loosen(e)
	for i in 9: G.spare_cog()
	G.S.ending = "town"; G.S.townOpen = true; G.S.followers = true
	# what the visitor has done by now, for the end card's account of it
	G.S.inspected = {"bed": true, "designer": true, "harrow": true}; G.S.looked = "closer"
	G.S.verdict = "opposed"; G.S.verdictAsked = true
	G.set_stage("town")

## leaving the valley with the two men behind you; the teahouse, and the stone under the table
func _scene_town() -> void:
	in_game(14.7)
	_aftermath()
	place(0.8, 5.4, 0.2, -0.1)
	G.trail.clear(); G.trail.append(G.player.pos)
	want = ["You ask after the old Commandant", "Underneath, a plain, low stone"]
	talk_gaze = ""
	gaze = Vector3(0, 1.6, 0.3); gaze_time = 0.8
	G.audio.set_sound(false)                                      # (the cogs land out of sight, and silently)
	await secs(7.0)
	G.audio.set_sound(true)
	await begin()
	G.caption("The Soldier and the condemned man stand waiting. When you start up the path, they follow.", 5)
	await secs(2.4)
	gaze = null
	var pts := [Vector2(0.9, 8.0)]
	for z in [10.5, 13.0, 16.0, 19.0, 22.0, 25.0]: pts.append(Vector2(Terrain.path_x(z), z))
	walk(pts, 2.4)
	await secs(4.0)
	gaze = func(): return G.chars.soldier.head_pos()             # a look back over the shoulder
	gaze_time = 0.6
	await secs(2.3)
	await fade(1.0, 0.6)
	# ---- the teahouse
	var tx := Terrain.tea_x(); var tz := Terrain.TEA_Z
	G.atmos.set_time(17.2)
	place(tx + 6.4, tz - 0.6, PI / 2, -0.05)
	G.trail.clear(); G.trail.append(G.player.pos)
	G.chars.soldier.position = Vector3(tx + 8.4, 0, tz - 1.4); G.chars.condemned.position = Vector3(tx + 9.4, 0, tz + 0.2)
	gaze = Vector3(tx + 0.5, Terrain.TEA_Y + 1.3, tz - 0.6); gaze_time = 0.8
	await secs(0.5)
	await fade(0.0, 0.7)
	await walk([Vector2(tx + 2.5, tz - 1.0)], 1.5)
	gaze = func(): return G.chars.w3.head_pos()
	await secs(1.2)
	G.act("workers")
	await talk_end()
	gaze = Vector3(tx - 2.2, Terrain.TEA_Y + 0.7, tz + 2.4); gaze_time = 0.8
	await walk([Vector2(tx + 2.65, tz + 1.2), Vector2(tx + 0.3, tz + 1.25), Vector2(tx - 0.9, tz + 2.0)], 1.5)   # (between the tables)
	await secs(0.8)
	# (the stone's inscription half as large again: it is the point of the scene, and its letters are small)
	var slab := G.ui.stone.get_child(0) as Control
	slab.pivot_offset = slab.size * 0.5; slab.scale = Vector2(1.45, 1.45)
	G.act("grave")
	while not G.ui.stone.visible: await frame()
	await secs(7.8)

## the pier, the boat, and the two men at the edge of the boards
func _scene_boat() -> void:
	in_game(17.75)
	_aftermath()
	G.S.readGrave = true
	G.set_stage("harbour")
	var px: float = G.colony.px
	place(px + 0.1, 81.5, PI, -0.06)
	G.chars.soldier.position = Vector3(px - 0.4, 0, 74.0); G.chars.condemned.position = Vector3(px + 0.4, 0, 72.6)
	G.trail.clear(); G.trail.append(G.player.pos)
	want = ["The boatman will row you out", "Footsteps on the boards behind you", "You lift it and let them see it"]
	talk_gaze = ""
	gaze = Vector3(px + 1.2, -2.6, 93.0); gaze_time = 0.9
	G.audio.set_sound(false)
	await secs(3.0)
	G.audio.set_sound(true)
	await begin(1.2)
	await walk([Vector2(px + 0.15, 90.4)], 2.0)
	gaze = func(): return G.chars.w1.head_pos()
	gaze_time = 0.6
	await secs(1.4)
	G.act("boat")
	while not G.S.inBoat: await frame()
	gaze = Vector2(PI, -0.05); gaze_time = 0.6                    # in the boat, facing the boatman and the steamer
	await line("Footsteps on the boards behind you")
	gaze = Vector3(px, -2.2, 94.4); gaze_time = 0.9               # round to the pier, where they come running
	while not G.ended: await frame()
	await secs(7.6)
	await fade(1.0, 1.2)
	G.ui.end.visible = false
	await words([
		["IN THE PENAL COLONY", "serif", 60],
		["THE APPARATUS", "mono", 18, Color("#d4b181")],
		["after Franz Kafka, 1914", "serif_italic", 20, Color("#b8ab94")],
	], 3.0)

## (a test, not part of the video) the Officer walks toward you and speaks: to compare the smoothing settings
func _scene_aatest() -> void:
	in_game(11.2)
	G._jump("tour")
	G.chars.officer.position = Vector3(2.2, 0, 1.0)
	place(1.15, 7.0, 0.1, -0.05)
	gaze = Callable(self, "officer_head")
	await begin(0.3)
	G.officer.go_to(1.3, 5.2)
	await secs(5.0)
	await speak([G.O_("The chair, please. I have arranged the angles.", {"arm": "point", "at": "chair", "expr": "pleased", "dur": 4.5})])
