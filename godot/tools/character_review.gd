extends SceneTree
## Small deterministic regressions; run without importing the full valley.
var failures := 0
var checks := 0

class ReviewCharacter extends Character:
	var playback := 1.0
	func head_pos() -> Vector3: return position + Vector3(0, 1.65, 0)
	func play(n: String, _fade := 0.45) -> void: cur = n
	func set_speed(v: float) -> void: playback = v

class ReviewAudio extends RefCounted:
	var playing := false
	func voice_playing() -> bool: return playing

class ReviewGame extends Node:
	var chars := {}
	var cam := Camera3D.new()
	var audio := ReviewAudio.new()
	var D := {"active": false, "cur": null, "typing": false}
	var S := {"stage": "tour", "ending": null}
	var COLLIDE := {}
	var BOXES := []
	var t := 0.0
	func talk_anim() -> String: return "talk"
	func idle_anim(_key: String) -> String: return "idle"

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: print("PASS: ", label)
	else: failures += 1; push_error("FAIL: " + label)

func _initialize() -> void: _run.call_deferred()

func _gaze(fps: int) -> Vector2:
	var c := ReviewCharacter.new()
	for i in fps:
		c.look_at_point(Vector3(2, 2.0, 3), 0.85, 0.08, 1.0 / fps)
	var result := Vector2(c.look_yaw, c.look_pitch)
	c.free()
	return result

func _new_game() -> ReviewGame:
	var game := ReviewGame.new()
	root.add_child(game); game.add_child(game.cam)
	game.cam.position = Vector3(20, 1.65, 20)
	var c := ReviewCharacter.new(); game.add_child(c); game.chars.officer = c
	for key in ["officer", "condemned", "soldier", "chair", "wheel", "battery", "oil"]:
		game.COLLIDE[key] = {"x": 0.0, "z": 0.0, "r": 0.0}
	return game

func _run() -> void:
	var reference := _gaze(60)
	for fps in [20, 30, 120, 144]: check(_gaze(fps).distance_to(reference) < 0.00001, "same one-second head response at %d fps" % fps)
	var face := ReviewCharacter.new()
	face.look_yaw = 0.8; face.look_pitch = 0.3
	for i in 30: face.look_rest(-0.2, 0.05, 1.0 / 30.0)
	var rest30 := Vector2(face.look_yaw, face.look_pitch)
	face.look_yaw = 0.8; face.look_pitch = 0.3
	for i in 120: face.look_rest(-0.2, 0.05, 1.0 / 120.0)
	check(rest30.distance_to(Vector2(face.look_yaw, face.look_pitch)) < 0.00001, "resting head response is frame independent")
	var sad := {"frown": 0.7, "smile": 0.0, "browUp": 0.85}
	face._friendly(sad)
	check(sad.smile == 0.0 and sad.frown == 0.7, "sad expression keeps its frown without an added smile")
	face.blink_t = 10; face.blink_phase = 0.01; face.update_face(0.1)
	check(face.blink_phase == 0.0, "blink completes safely after a slow frame")
	face.free()

	for fps in [30, 60, 120]:
		var game := _new_game()
		var ctl := OfficerCtl.new(game); ctl.mode = "rest"
		ctl.q = [{"walk": [0.0, 0.9]}, {"walk": [0.0, 1.8]}, {"walk": [0.0, 3.0]}]
		var c: ReviewCharacter = game.chars.officer
		var lost_stride := false
		var max_speed_error := 0.0
		for frame in 14 * fps:
			var before := Vector2(c.position.x, c.position.z)
			ctl.update(1.0 / fps); game.t += 1.0 / fps
			var distance := before.distance_to(Vector2(c.position.x, c.position.z))
			if not ctl.q.is_empty() and not ctl.walking: lost_stride = true
			if ctl.walking:
				# the feet travel at the clip's speed times its playback times the stride it is stretched to
				max_speed_error = maxf(max_speed_error, absf(c.playback * float(Character.CLIP_MPS.get(c.loco, Character.WALK_MPS)) * c.stride - distance * fps))
			if ctl.q.is_empty(): break
		check(not lost_stride, "no idle frame at path corners at %d fps" % fps)
		check(ctl.q.is_empty() and absf(c.position.z - 3.0) < 0.04, "walk arrives and finishes at %d fps" % fps)
		check(max_speed_error < 0.0001, "walk playback matches measured travel at %d fps" % fps)
		game.free()

	var game := _new_game(); var ctl := OfficerCtl.new(game); ctl.mode = "rest"
	game.D = {"active": true, "cur": {"who": "officer"}, "typing": true}
	ctl.update(1.0 / 60)
	check(ctl.talking, "officer gestures while text is being spoken or revealed")
	game.D.typing = false; ctl.update(1.0 / 60)
	check(not ctl.talking, "officer settles while waiting for the player's response")
	game.audio.playing = true; ctl.update(1.0 / 60)
	check(ctl.talking, "recorded voice continues gestures after text is revealed")
	game.audio.playing = false; game.D.active = false
	game.cam.position = Vector3(1, 1.65, 0)
	var dest := ctl.go_to(1, 0)
	check(dest.distance_to(Vector2(1, 0)) >= 1.299, "walk returns the actual destination after player clearance")
	game.free()

	var atmos := Atmos.new(); root.add_child(atmos)
	atmos.clock_running = false
	for hour in [11.0, 17.5, 22.0]:
		atmos.elapsed = (hour - 11.0) * 3600.0 / 8.0; atmos.update_daylight(0, Vector3(0, 2, 4), Vector3.FORWARD)
		var light_basis := atmos.fill.global_basis
		atmos.update_daylight(0, Vector3(5, 2, 0), Vector3.LEFT)
		check(light_basis.is_equal_approx(atmos.fill.global_basis), "fill stays fixed when camera turns at hour %.1f" % hour)
		check(is_finite(atmos.env.tonemap_exposure) and atmos.fill.light_energy >= 0.0, "valid exposure and fill at hour %.1f" % hour)
	atmos.free()
	print("CHARACTER REVIEW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
