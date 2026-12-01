class_name GaitTest
extends Node
## A look at how the characters move (run with --gaittest=officer|followers|stroll|turn[,PREFIX]).
## It walks the Officer round a few corners, or leads the Soldier and the freed man up the path, watches them from
## the side with its own camera, saves a frame every 0.12 s (with a PREFIX), and measures what the eye objects to:
## how far a sole slides along the ground while it is on it (the ball of the foot; the heel, before the ball is
## down), how long the toes stay in the air once the heel is down, how far a foot floats above or sinks into a slope,
## and how far the feet glide when someone turns on the spot.
## --gaitslide lists every slip; --gaitfeet puts the camera down by their feet (a frame every 0.05 s).
## Without a PREFIX it needs no window: Godot --headless --fixed-fps 60 --path . -- --gaittest=officer

var G: Node
var who := "officer"
var prefix := ""
var cam: Camera3D
var subjects: Array = []          # Character
var t := 0.0
var shot_t := 0.0
var shot_n := 0
var side := Vector3(1, 0, 0)
var samples := {}                 # character key -> Array of {t, root, yaw, L, R (ankle world), hl, hr (ankle above root)}
var length := 14.0
var _lead_z := 7.0
var feet_cam := false
var look_h := 0.22           # --gaitfeet=0.8 looks at that height instead (his tunic's skirt)

func start(game: Node, spec: String) -> void:
	G = game
	var parts := spec.split(",")
	who = parts[0]; prefix = parts[1] if parts.size() > 1 else ""
	Character.track_feet = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gaitfeet"):
			feet_cam = true
			if a.contains("="): look_h = float(a.get_slice("=", 1))
	cam = Camera3D.new(); cam.fov = 38; cam.near = 0.05; cam.far = 400; add_child(cam)
	cam.attributes = G.cam.attributes
	await get_tree().create_timer(1.0).timeout
	if who == "officer":
		G.S.stage = "begun"; G.officer.follow = null; G.officer.mode = "stand"
		G.chars.officer.position = Vector3(-1.2, 0, 4.4); G.chars.officer.rotation.y = PI / 2
		G.player.seated = false; G.player.pos = Vector3(0.5, 0, 12.0)
		subjects = [G.chars.officer]
		# out along the front of the machine, a square corner, a sharp reversal, and back
		G.officer.q = [{"walk": [3.4, 4.4]}, {"walk": [3.4, 6.6]}, {"wait": 1e9}]
		get_tree().create_timer(5.2).timeout.connect(func(): G.officer.q = [{"walk": [-1.4, 6.2]}, {"wait": 1e9}])
		length = 11.5
	elif who == "turn":
		# he stands; you step round to his side, then right behind him, then to his other side: he turns to face you
		G.S.stage = "begun"; G.officer.follow = null; G.officer.mode = "stand"; G.officer.q = []
		G.chars.officer.position = Vector3(0.5, 0, 6.5); G.chars.officer.rotation.y = 0.0
		G.player.seated = false; G.player.pos = Vector3(0.5, 0, 9.5)
		subjects = [G.chars.officer]
		# (to his left, back in front of him, to his right, and round behind: a quarter turn each way, then a long one)
		for e in [[1.0, Vector3(3.5, 0, 6.5)], [4.0, Vector3(0.5, 0, 9.5)], [7.0, Vector3(-2.5, 0, 6.5)], [10.0, Vector3(1.2, 0, 3.6)]]:
			var to: Vector3 = e[1]
			get_tree().create_timer(e[0]).timeout.connect(func(): G.player.pos = to)
		length = 13.5
	else:
		G.S.followers = true; G.S.unchained = true; G.S.stage = "town"; G.S.townOpen = true
		G.officer.mode = "stand"; G.chars.officer.position = Vector3(6, 0, -6)
		G.player.seated = false; G.player.pos = Vector3(Terrain.path_x(7.0), 0, 7.0)
		G.chars.soldier.position = Vector3(G.player.pos.x - 1.2, 0, 5.2); G.chars.condemned.position = Vector3(G.player.pos.x - 0.4, 0, 4.2)
		G.trail.clear(); G.trail.append(G.player.pos)
		subjects = [G.chars.soldier, G.chars.condemned]
		length = 15.0 if who == "followers" else 13.0
	for c in subjects: samples[c.key] = []
	cam.make_current()
	set_process(true)

func _ready() -> void: set_process(false)

func _process(dt: float) -> void:
	t += dt
	_frames += 1
	if t > length - 5.0: _late_frames += 1
	if who == "stroll":
		# you stroll up the path, stop, and after a while step round to one side of them: they walk, come to a stop
		# behind you, and turn to face you
		if t < 5.5: _lead_z += 1.35 * dt
		var here := Vector3(Terrain.path_x(_lead_z), 0, _lead_z)
		if t > 9.5: here = Vector3(Terrain.path_x(_lead_z - 2.4) + 3.2, 0, _lead_z - 2.4)
		G.player.pos = here; G.player.yaw = PI
	if who == "followers":
		# you walk up the path at your usual pace for a while, stop, then walk on: they follow, on rising ground
		var walking := t < 6.0 or (t > 9.0 and t < 12.5)
		if walking: _lead_z += 2.9 * dt
		G.player.pos = Vector3(Terrain.path_x(_lead_z), 0, _lead_z)
		G.player.yaw = PI
	# the camera stands off to one side of them and turns to follow
	var mid := Vector3.ZERO
	for c in subjects: mid += (c as Character).global_position
	mid /= subjects.size()
	# the Officer is watched from one spot out in front of the machine; the followers from beside the path
	var cp := Vector3(1.0, 0, 11.2) if who == "officer" else (Vector3(3.6, 0, 10.2) if who == "turn" else mid + Vector3(-4.6, 0, 1.2) if who == "stroll" else mid + Vector3(4.6, 0, 1.2))
	cp.y = Terrain.ground_at(cp.x, cp.z) + 1.25
	cam.global_position = cam.global_position.lerp(cp, minf(1.0, dt * 4.0)) if t > 0.2 else cp
	cam.look_at(mid + Vector3(0, 0.95, 0), Vector3.UP)
	if feet_cam:
		# --gaitfeet: down by the ground beside them, on their feet (a frame every twentieth of a second)
		cam.fov = 30
		cam.global_position = Vector3(mid.x, Terrain.ground_at(mid.x, mid.z + 2.6) + look_h + 0.08, mid.z + 2.6)
		cam.look_at(mid + Vector3(0, look_h, 0), Vector3.UP)
	for c in subjects:
		var ch: Character = c
		var root := ch.global_position
		if ch.shown_feet.is_empty() or t < 0.4: continue      # (the first frames still hold the feet from before they were put here)
		var l: Vector3 = ch.shown_feet.L; var r: Vector3 = ch.shown_feet.R
		samples[ch.key].append({"t": t, "root": root, "yaw": ch.rotation.y, "L": l, "R": r, "Lt": ch.shown_feet.Lt, "Rt": ch.shown_feet.Rt, "Lh": ch.shown_feet.Lx * _heel(ch, "L"), "Rh": ch.shown_feet.Rx * _heel(ch, "R"), "walk": ch.is_walking(), "clip": ch.cur,
				"held": {"L": ch._feet.L.get("on", "") != "" or ch._feet.L.get("locked", false), "R": ch._feet.R.get("on", "") != "" or ch._feet.R.get("locked", false)}, "off": {"L": (ch._feet.L.off as Vector3).length(), "R": (ch._feet.R.off as Vector3).length()},
				"stride": ch.stride, "rate": ch.anim.speed_scale, "pace": ch.pace, "at": ch.anim.current_animation_position, "playing": ch.anim.current_animation})
	shot_t -= dt
	if prefix != "" and shot_t <= 0.0 and shot_n < 110 and DisplayServer.get_name() != "headless":
		shot_t = 0.05 if feet_cam else 0.12
		get_viewport().get_texture().get_image().save_png("%s%s_%03d.png" % [prefix, who, shot_n]); shot_n += 1
	if t >= length:
		set_process(false)
		_report()
		get_tree().quit()

## in a foot bone's own frame, the point of the heel that meets the ground: under the ankle and a little behind it
var _heels := {}
func _heel(ch: Character, sd: String) -> Vector3:
	var id := ch.key + sd
	if not _heels.has(id):
		var fr := ch.skel.get_bone_global_rest(ch.bones["Bip01 %s Foot" % sd])
		var toe := ch.skel.get_bone_global_rest(ch.bones["Bip01 %s Toe0" % sd]).origin
		var ahead := Vector3(toe.x - fr.origin.x, 0, toe.z - fr.origin.z).normalized()
		_heels[id] = fr.basis.inverse() * (Vector3(fr.origin.x, 0.0, fr.origin.z) - ahead * 0.035 / Character.SCALE - fr.origin)
	return _heels[id]

var _frames := 0
var _late_frames := 0

func _report() -> void:
	# (the last five seconds, once the game's own resolution control has settled)
	print("[gait] frame rate: %.0f a second over the whole run, %.0f over its last five seconds; 3D render scale %.2f" % [_frames / maxf(t, 0.01), _late_frames / 5.0, get_viewport().scaling_3d_scale])
	for key in samples:
		var s: Array = samples[key]
		if s.size() < 10: continue
		# the ankle's height above the ground when the foot is flat on level sand: the lowest it reaches
		var legs: bool = (G.chars[key] as Character).legs_on
		var base := {"L": 1e9, "R": 1e9, "Lt": 1e9, "Rt": 1e9, "Lh": 1e9, "Rh": 1e9}
		for e in s:
			for f in ["L", "R", "Lt", "Rt", "Lh", "Rh"]:
				var p: Vector3 = e[f]
				base[f] = minf(base[f], p.y - (Terrain.ground_at(p.x, p.z) if legs else e.root.y))
		var chd: Character = G.chars[key]
		print("[gait] %s: legs_on %s, rest ankle height %.3f, lowest ankle above footing L %.3f R %.3f, leg %.3f, locks made %d, let go early %d" % [key, str(chd.legs_on), chd._ankle_h, base.L, base.R, chd._leg_len, chd.dbg_locks, chd.dbg_breaks], " why [left behind, twisted, out of reach] ", chd.dbg_why)
		if OS.get_cmdline_user_args().has("--gaitdump"):
			for i in range(120, mini(150, s.size())):
				var e: Dictionary = s[i]
				print("[dump] ", key, " t %.3f root %s L %s R %s walk %s" % [e.t, str((e.root as Vector3).snapped(Vector3.ONE * 0.001)), str((e.L as Vector3).snapped(Vector3.ONE * 0.001)), str((e.R as Vector3).snapped(Vector3.ONE * 0.001)), str(e.walk)])
		var clips := {}
		for e in s: clips[e.clip] = clips.get(e.clip, 0) + 1
		if who == "stroll":
			var at9 = null
			for e in s: if e.t <= 9.4: at9 = e
			if at9 != null: print("[gait] ", key, " standing %.2f m behind you once stopped" % Vector2(at9.root.x - Terrain.path_x(_lead_z), at9.root.z - _lead_z).length())
		print("[gait] ", key, " clips used (frames): ", clips)
		var walked := 0.0; var slide := 0.0; var planted_time := 0.0
		var turn_glide := 0.0; var turned := 0.0
		var hover_max := 0.0; var sink_max := 0.0; var hover_sum := 0.0; var hover_n := 0
		var toe_slide := 0.0         # the ball of the foot (the toe joint), while it is on the ground: heel up or not
		var heel_slide := 0.0        # the heel, while it is on the ground and the ball of the foot is not (he has just put it down)
		var toe_up_sum := 0.0; var toe_up_n := 0; var toe_up_max := 0.0      # how far the ball is off the ground while the ankle is down
		var step_times := []
		var where := {}              # clip and whether the legs had hold of the foot -> metres slid
		var dump := OS.get_cmdline_user_args().has("--gaitslide")
		var was_down := {"L": false, "R": false}
		for i in range(1, s.size()):
			var a: Dictionary = s[i - 1]; var b: Dictionary = s[i]
			var moved := Vector2(b.root.x - a.root.x, b.root.z - a.root.z).length()
			walked += moved
			var dyaw := absf(wrapf(b.yaw - a.yaw, -PI, PI))
			var on_spot: bool = moved < 0.0008
			if on_spot: turned += dyaw
			for f in ["L", "R"]:
				var pa: Vector3 = a[f]; var pb: Vector3 = b[f]
				# planted: within 2 cm of its lowest height above the character's own footing, in both frames
				var down_a: bool = (pa.y - (Terrain.ground_at(pa.x, pa.z) if legs else a.root.y)) < base[f] + 0.02
				var down_b: bool = (pb.y - (Terrain.ground_at(pb.x, pb.z) if legs else b.root.y)) < base[f] + 0.02
				var d := Vector2(pb.x - pa.x, pb.z - pa.z).length()
				if down_a and down_b:
					planted_time += b.t - a.t
					if on_spot: turn_glide += d
					else: slide += d
					var off: float = (pb.y - Terrain.ground_at(pb.x, pb.z)) - base[f]
					hover_max = maxf(hover_max, off); sink_max = maxf(sink_max, -off)
					hover_sum += absf(off); hover_n += 1
				# the ball of the foot: down while within 1.5 cm of its lowest
				var ta: Vector3 = a[f + "t"]; var tb: Vector3 = b[f + "t"]
				var tdown_a: bool = (ta.y - (Terrain.ground_at(ta.x, ta.z) if legs else a.root.y)) < base[f + "t"] + 0.015
				var tdown_b: bool = (tb.y - (Terrain.ground_at(tb.x, tb.z) if legs else b.root.y)) < base[f + "t"] + 0.015
				if down_a and down_b and b.walk:
					var up: float = (tb.y - Terrain.ground_at(tb.x, tb.z)) - base[f + "t"]
					toe_up_sum += up; toe_up_n += 1; toe_up_max = maxf(toe_up_max, up)
				var td := Vector2(tb.x - ta.x, tb.z - ta.z).length()
				# (anything passing at over 2 m/s is a foot swinging by just clear of the ground, not one sliding on it)
				var fast: float = 2.0 * (b.t - a.t)
				if tdown_a and tdown_b and not on_spot and td < fast:
					toe_slide += td
					var kind := "%s, ball %s" % [b.clip, "held" if b.held[f] and a.held[f] else ("just caught" if b.held[f] else ("just let go" if a.held[f] else "not held"))]
					where[kind] = where.get(kind, 0.0) + td
					if dump and td > 0.002: print("[toe] %s t %.2f %s %.1f cm  %s  playing %s at %.2f  ankle %.1f cm up  held %s" % [key, b.t, f, td * 100.0, b.clip, b.playing, b.at, (pb.y - Terrain.ground_at(pb.x, pb.z) - base[f]) * 100.0, str(b.held[f])])
				var ha: Vector3 = a[f + "h"]; var hb: Vector3 = b[f + "h"]
				# the heel: down while within 1 cm of its lowest
				var hdown_a: bool = (ha.y - (Terrain.ground_at(ha.x, ha.z) if legs else a.root.y)) < base[f + "h"] + 0.01
				var hdown_b: bool = (hb.y - (Terrain.ground_at(hb.x, hb.z) if legs else b.root.y)) < base[f + "h"] + 0.01
				var hd := Vector2(hb.x - ha.x, hb.z - ha.z).length()
				if hdown_a and hdown_b and not (tdown_a and tdown_b) and not on_spot and hd < fast:
					heel_slide += hd
					var kind := "%s, heel %s" % [b.clip, "held" if b.held[f] and a.held[f] else ("just caught" if b.held[f] else ("just let go" if a.held[f] else "not held"))]
					where[kind] = where.get(kind, 0.0) + hd
					if dump and hd > 0.002: print("[heel] %s t %.2f %s %.1f cm  %s  playing %s at %.2f  ball %.1f cm up  held %s" % [key, b.t, f, hd * 100.0, b.clip, b.playing, b.at, (tb.y - Terrain.ground_at(tb.x, tb.z) - base[f + "t"]) * 100.0, str(b.held[f])])
				if down_b and not was_down[f] and b.walk: step_times.append(b.t)
				was_down[f] = down_b
		var cadence := 0.0
		if step_times.size() > 3: cadence = (step_times.size() - 1) / maxf(step_times[step_times.size() - 1] - step_times[0], 0.01)
		print("[gait] %s: walked %.1f m; ankles, while low, moved %.2f m (%.1f cm per metre walked); steps per second %.1f; on slopes a planted foot floats up to %.0f cm, sinks up to %.0f cm (average off the ground line %.1f cm); turning on the spot %.0f deg, feet glided %.2f m" % [
			key, walked, slide, slide / maxf(walked, 0.01) * 100.0, cadence, hover_max * 100.0, sink_max * 100.0, hover_sum / maxf(hover_n, 1) * 100.0, rad_to_deg(turned), turn_glide])
		print("[gait] %s: SOLES on the ground slid %.2f m (%.1f cm per metre walked): the ball of the foot %.2f m, the heel before the ball is down %.2f m; walking with the ankle down, the ball is %.1f cm off the ground on average, %.1f at most" % [key, toe_slide + heel_slide, (toe_slide + heel_slide) / maxf(walked, 0.01) * 100.0, toe_slide, heel_slide, toe_up_sum / maxf(toe_up_n, 1) * 100.0, toe_up_max * 100.0])
		# where the sliding was: by the clip playing and whether the legs had hold of the foot (--gaitslide lists every slip)
		var kinds := where.keys(); kinds.sort_custom(func(x, y): return where[x] > where[y])
		var parts := PackedStringArray()
		for kd in kinds: if where[kd] >= 0.005: parts.append("%s %.0f cm" % [kd, where[kd] * 100.0])
		if not parts.is_empty(): print("[gait] %s slid: %s" % [key, "; ".join(parts)])
