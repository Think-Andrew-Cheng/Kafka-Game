class_name GameAudio
extends Node
## The sound of the valley, synthesised at start-up like the browser's Web Audio graph: the machine's hum (it drops
## a semitone every hour), cicadas, wind, the worn cog's squeak, the old days' fanfare, cogwheels clanking on sand,
## and the Officer's recorded voice, placed at his head, with a little room around it, driving his lips.

const RATE := 22050
var sound_on := true
var squeaks := true       # (the showcase video is recorded without them: film.gd)
var voice_on := true
var hum: AudioStreamPlayer3D
var cicadas: AudioStreamPlayer
var wind: AudioStreamPlayer
var grind_p: AudioStreamPlayer
var voice: AudioStreamPlayer3D
var voice_index := {}
var squeak_w: AudioStreamWAV
var tear_w: AudioStreamWAV
var clank_w: AudioStreamWAV
var fanfare_w: AudioStreamWAV
# the sounds of working on the machine by hand
var click_w: AudioStreamWAV
var tick_w: AudioStreamWAV
var drip_w: AudioStreamWAV
var pour_w: AudioStreamWAV
var scrub_w: AudioStreamWAV
var zap_w: AudioStreamWAV
var rustle_w: AudioStreamWAV
var voice_bus := 0
var sfx_pool: Array[AudioStreamPlayer] = []
var mouth := 0.0
var steps_sand: Array[AudioStream] = []
var steps_wood: Array[AudioStream] = []
var night_p: AudioStreamPlayer
var gust_p: AudioStreamPlayer
var harbour: AudioStreamPlayer3D
var machine_layers: Array[AudioStreamPlayer3D] = []
var night := 0.0          # set by the game from the sun: 0 by day, 1 at night
var harbour_pos := Vector3(0, -4, 95)
var _gust_t := 6.0
var step_pool: Array[AudioStreamPlayer3D] = []
var step_i := 0

func _ready() -> void:
	_buses()
	var f := FileAccess.open("res://assets/voice/index.json", FileAccess.READ)
	if f: voice_index = JSON.parse_string(f.get_as_text())
	hum = AudioStreamPlayer3D.new()
	hum.stream = _hum_wav(); hum.position = Vector3(0, 2, 0); hum.unit_size = 4.0; hum.max_db = 0.0; hum.volume_db = -10.0
	hum.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(hum)
	# field recordings where we have them (assets/sound, prepared by tools/sound_prep.py), synthesis otherwise
	cicadas = AudioStreamPlayer.new(); cicadas.stream = _rec("cicadas", true, _cicada_wav); cicadas.volume_db = -14.0; add_child(cicadas)
	wind = AudioStreamPlayer.new(); wind.stream = _rec("wind", true, func(): return _noise_loop(0.06, 3.0)); wind.volume_db = -10.0; add_child(wind)
	night_p = AudioStreamPlayer.new(); night_p.stream = _rec("night", true); night_p.volume_db = -80.0; add_child(night_p)
	gust_p = AudioStreamPlayer.new(); gust_p.stream = _rec("wind_gust"); gust_p.volume_db = -14.0; add_child(gust_p)
	grind_p = AudioStreamPlayer.new(); grind_p.stream = _rec("crank", true, func(): return _noise_loop(0.35, 1.0, true)); grind_p.volume_db = -12.0; add_child(grind_p)
	# the machine's own sounds, from where it stands: the electrical hum of its battery and the escapement ticking
	for e in [["machine_hum", -16.0], ["machine_tick", -14.0]]:
		var mp := AudioStreamPlayer3D.new(); mp.stream = _rec(e[0], true); mp.position = Vector3(0, 1.8, 0)
		mp.unit_size = 3.0; mp.max_distance = 45.0; mp.volume_db = e[1]
		mp.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(mp); machine_layers.append(mp)
	harbour = AudioStreamPlayer3D.new(); harbour.stream = _rec("harbour", true); harbour.unit_size = 14.0; harbour.max_distance = 90.0
	harbour.volume_db = -6.0; harbour.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(harbour)
	voice = AudioStreamPlayer3D.new(); voice.bus = "Voice"; voice.unit_size = 3.0; voice.max_db = 3.0; voice.volume_db = 2.0
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(voice)
	squeak_w = _squeak(); clank_w = _clank(); fanfare_w = _fanfare(); tear_w = _tear()
	click_w = _click(false); tick_w = _click(true); drip_w = _drip(); pour_w = _noise_burst(0.75, 900.0, 2600.0, true)
	scrub_w = _noise_burst(0.16, 2200.0, 5200.0, false); zap_w = _zap(); rustle_w = _noise_burst(0.28, 3000.0, 7000.0, false)
	for i in 6:
		var p := AudioStreamPlayer.new(); add_child(p); sfx_pool.append(p)
	for i in 6:
		var rs = _rec("step_sand_%d" % i)
		if rs: steps_sand.append(rs)
	for i in 5:
		var rw = _rec("step_wood_%d" % i)
		if rw: steps_wood.append(rw)
	if steps_sand.is_empty():
		for i in 5: steps_sand.append(_step_wav(i, false))
	if steps_wood.is_empty():
		for i in 5: steps_wood.append(_step_wav(i + 10, true))
	for i in 8:
		var sp := AudioStreamPlayer3D.new(); sp.unit_size = 2.0; sp.max_distance = 30.0
		sp.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(sp); step_pool.append(sp)

func start() -> void:
	hum.play(); cicadas.play(); wind.play()
	for p in [night_p, harbour] + machine_layers:
		if p.stream: p.play()

## a prepared recording, or `fallback` when the file is missing; loops are set to repeat
func _rec(name: String, looped := false, fallback := Callable()) -> AudioStream:
	var path := "res://assets/sound/%s.ogg" % name
	if not ResourceLoader.exists(path): return fallback.call() if fallback.is_valid() else null
	var st: AudioStreamOggVorbis = load(path)
	if looped: st = st.duplicate(); st.loop = true
	return st

func _buses() -> void:
	voice_bus = AudioServer.bus_count
	AudioServer.add_bus(voice_bus)
	AudioServer.set_bus_name(voice_bus, "Voice")
	AudioServer.set_bus_send(voice_bus, "Master")
	var eq := AudioEffectEQ6.new()
	eq.set_band_gain_db(1, 1.5)   # a little warmth around 170Hz, as the browser build had
	AudioServer.add_bus_effect(voice_bus, eq)
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.35; rv.damping = 0.6; rv.wet = 0.12; rv.dry = 1.0; rv.spread = 0.6; rv.predelay_msec = 15.0
	AudioServer.add_bus_effect(voice_bus, rv)

func set_sound(on: bool) -> void:
	sound_on = on
	AudioServer.set_bus_mute(0, not on)

# ---------- synthesis ----------

func _wav(data: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray(); bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.stereo = false; w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = data.size()
	return w

## three detuned oscillators through a low-pass, with a 6.5Hz tremor: the machine idling
func _hum_wav() -> AudioStreamWAV:
	var n := RATE * 2
	var d := PackedFloat32Array(); d.resize(n)
	var lp := 0.0
	var k := 1.0 - exp(-TAU * 240.0 / RATE)
	# The loop is made twice over and the second pass kept: the low-pass starts from nothing, so the first pass's
	# opening samples do not follow on from its last ones, and the loop ticked each time it came round (every 2 s).
	for j in n * 2:
		var i := j % n
		var t := float(i) / RATE
		var saw := fmod(t * 55.0, 1.0) * 2.0 - 1.0
		var tri := absf(fmod(t * 110.0, 1.0) * 4.0 - 2.0) - 1.0   # 110 rather than 110.7 so the loop closes
		var s := saw * 0.5 + tri * 0.35 + sin(TAU * 82.5 * t) * 0.4
		lp += (s - lp) * k
		if j >= n: d[i] = lp * (0.75 + 0.25 * sin(TAU * 6.5 * t)) * 0.8
	return _wav(d, true)

func _cicada_wav() -> AudioStreamWAV:
	var n := RATE * 3
	var d := PackedFloat32Array(); d.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var b1 := 0.0; var b2 := 0.0
	var f := 2.0 * sin(PI * 5200.0 / RATE)
	var q := 1.0 / 7.0
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf() * 2.0 - 1.0
		# state-variable band-pass around 5.2kHz
		var hp := x - b2 - q * b1
		b1 += f * hp; b2 += f * b1
		var env := 0.55 + 0.45 * sin(TAU * 23.0 * t)
		var swell := 0.7 + 0.3 * sin(TAU * t / 3.0)
		d[i] = b1 * env * swell * 0.6
	return _wav(d, true)

func _noise_loop(cut: float, secs: float, band := false) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var d := PackedFloat32Array(); d.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var lp := 0.0; var lp2 := 0.0
	for i in n:
		var x := rng.randf() * 2.0 - 1.0
		lp += (x - lp) * cut
		lp2 += (lp - lp2) * cut
		var t := float(i) / n
		var s := (lp - lp2 * 0.8) if band else lp2
		d[i] = s * (2.5 if band else 3.0) * (0.75 + 0.25 * sin(TAU * t * (1.0 if band else 2.0)))
	# cross-fade the ends so the loop is seamless
	var fade := mini(2000, n / 4)
	for i in fade:
		var a := float(i) / fade
		d[i] = d[i] * a + d[n - fade + i] * (1.0 - a)
	d.resize(n - fade)
	return _wav(d, true)

func _squeak() -> AudioStreamWAV:
	var n := int(RATE * 0.3)
	var d := PackedFloat32Array(); d.resize(n)
	var ph := 0.0; var b1 := 0.0; var b2 := 0.0
	var f := 2.0 * sin(PI * 1900.0 / RATE)
	for i in n:
		var t := float(i) / RATE
		var fr := lerpf(1650.0, 2150.0, minf(t / 0.22, 1.0))
		ph += fr / RATE
		var sq := 1.0 if fmod(ph, 1.0) < 0.5 else -1.0
		var hp := sq - b2 - 0.25 * b1
		b1 += f * hp; b2 += f * b1
		var env := minf(t / 0.04, 1.0) * maxf(0.0, 1.0 - maxf(0.0, t - 0.04) / 0.22)
		d[i] = b1 * env * 0.35
	return _wav(d)

## Leather giving way: the neck strap, rotten at the buckle, tears through.
## (Its first sound was a third of a second of sparse crackle: in the video it stood 4 dB over the valley's own noise,
## a rustle one could miss. This one lasts a second and a half and has the parts such a thing has.)
##   0.00 - 0.46 s  the strain: the leather creaks as it is drawn tight, tick after tick, closer together
##   0.46 - 0.96 s  the tear: fibres part, a few, then all of them; a dry tearing that swells, with the drag of
##                  what has not parted yet under it
##   0.96 s         it goes: a crack, and the thump of the strap let go
##   1.13 s         the loose end drops on the felt
## Nothing in it holds a pitch (no rung metal, no whistle): every part is noise, shaped. The creaks are bursts of
## noise through a narrow resonance placed anew for each; the tear is noise in two bands with something under them.
func _tear() -> AudioStreamWAV:
	const T_RIP := 0.46; const T_SNAP := 0.96
	var n := int(RATE * 1.5)
	var d := PackedFloat32Array(); d.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 7731
	# 1. the creaks: each a short burst of noise rung through a resonance of its own
	var t := 0.03
	while t < T_RIP + 0.14:
		var k := clampf(t / T_RIP, 0.0, 1.0)
		var w := TAU * lerpf(330.0, 620.0, k) * rng.randf_range(0.7, 1.45) / RATE
		var r := 0.972
		var amp := lerpf(0.07, 0.3, k) * rng.randf_range(0.55, 1.0) * (1.0 - r) * 5.0
		var decay := rng.randf_range(0.007, 0.016)
		var y1 := 0.0; var y2 := 0.0
		var i0 := int(t * RATE)
		for j in int(0.09 * RATE):
			if i0 + j >= n: break
			var u := float(j) / RATE
			var y := rng.randf_range(-1.0, 1.0) * exp(-u / decay) + 2.0 * r * cos(w) * y1 - r * r * y2
			y2 = y1; y1 = y
			d[i0 + j] += y * amp
		t += lerpf(0.08, 0.021, k) * rng.randf_range(0.55, 1.5)
	# 2. the tear
	var e_fast := 0.0; var e_slow := 0.0
	var a1 := 0.0; var a2 := 0.0; var b1 := 0.0; var b2 := 0.0; var c1 := 0.0; var c2 := 0.0
	var f1 := 2.0 * sin(PI * 1400.0 / RATE); var f2 := 2.0 * sin(PI * 2500.0 / RATE); var f3 := 2.0 * sin(PI * 720.0 / RATE)
	var low := 0.0; var top1 := 0.0; var top2 := 0.0
	var i_rip := int((T_RIP - 0.05) * RATE); var i_snap := int(T_SNAP * RATE)
	for i in range(i_rip, mini(n, i_snap + int(0.1 * RATE))):
		var p := clampf(float(i - i_rip) / float(i_snap - i_rip), 0.0, 1.0)
		if i < i_snap and rng.randf() < lerpf(70.0, 800.0, p * p) / RATE:
			var amp := -log(maxf(rng.randf(), 1e-4)) * 0.42 * lerpf(0.4, 1.0, p)
			if rng.randf() < 0.65: e_fast = maxf(e_fast, amp)
			else: e_slow = maxf(e_slow, amp * 0.8)
		e_fast *= exp(-1.0 / (RATE * 0.0022)); e_slow *= exp(-1.0 / (RATE * 0.008))
		var drag := (p * sqrt(p) * 0.22) if i < i_snap else 0.0
		var x := rng.randf_range(-1.0, 1.0) * (e_fast + e_slow + drag)
		var h1 := x - a2 - 0.8 * a1; a1 += f1 * h1; a2 += f1 * a1
		var h2 := x - b2 - 0.7 * b1; b1 += f2 * h2; b2 += f2 * b1
		var h3 := x - c2 - 1.1 * c1; c1 += f3 * h3; c2 += f3 * c1
		low += (x - low) * 0.12
		# (leather is duller than paper: what is over 4 kHz is taken down, twice)
		top1 += (a1 * 0.55 + b1 * 0.3 + c1 * 0.5 + low * 0.7 - top1) * 0.62
		top2 += (top1 - top2) * 0.62
		d[i] += top2 * 1.5
	# 3. it goes: the crack, and the strap let go
	var lp := 0.0; var slap := 0.0
	for i in range(i_snap, n):
		var u := float(i - i_snap) / RATE
		var hiss := rng.randf_range(-1.0, 1.0)
		slap += (hiss - slap) * 0.2                                                  # (noise under about 800 Hz)
		var crack := hiss * 1.5 * exp(-u / 0.004) + slap * 2.4 * exp(-u / 0.028)
		var thump := (sin(TAU * 150.0 * u) * exp(-u / 0.032) * 0.5 + sin(TAU * 236.0 * u) * exp(-u / 0.02) * 0.35) * minf(u / 0.002, 1.0)
		d[i] += crack + thump
		# 4. the loose end drops on the felt
		var v := u - 0.17
		if v > 0.0:
			lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.14
			d[i] += (sin(TAU * 96.0 * v) * exp(-v / 0.04) * 0.22 + lp * exp(-v / 0.035) * 1.5) * minf(v / 0.003, 1.0)
	var peak := 0.001
	for i in n:
		d[i] = tanh(d[i] * 1.1)
		peak = maxf(peak, absf(d[i]))
	for i in n: d[i] *= 0.97 / peak * minf(float(n - i) / (RATE * 0.02), 1.0)
	return _wav(d)

func _clank() -> AudioStreamWAV:
	var n := int(RATE * 1.0)
	var d := PackedFloat32Array(); d.resize(n)
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		var fs := [870.0, 1340.0, 2210.0, 3120.0]
		for j in 4:
			s += sin(TAU * fs[j] * t) * exp(-t * (6.0 + j * 2.0)) / (j + 1)
		d[i] = s * 0.5
	return _wav(d)

func _fanfare() -> AudioStreamWAV:
	var n := int(RATE * 8.2)
	var d := PackedFloat32Array(); d.resize(n)
	var lp := 0.0
	var k := 1.0 - exp(-TAU * 1100.0 / RATE)
	var fr := [261.6, 329.6, 392.0, 523.2]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for j in 4:
			if t > j * 0.15:
				var f2: float = fr[j] * pow(2.0, (j - 1.5) * 6.0 / 1200.0)
				s += fmod(t * f2, 1.0) * 2.0 - 1.0
		lp += (s * 0.25 - lp) * k
		var env := minf(t / 1.6, 1.0) * (1.0 if t < 4.5 else maxf(0.0, 1.0 - (t - 4.5) / 3.5))
		d[i] = lp * env * 0.55
	return _wav(d)

## a footstep: on sand, a soft crunch of grains with a dull heel; on boards, a hollow knock
func _step_wav(seed: int, wood: bool) -> AudioStreamWAV:
	var n := int(RATE * (0.22 if wood else 0.18))
	var d := PackedFloat32Array(); d.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 100 + seed
	var b1 := 0.0; var b2 := 0.0
	var fc := (900.0 if wood else 2400.0) * (0.85 + rng.randf() * 0.3)
	var f := 2.0 * sin(PI * fc / RATE)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := rng.randf() * 2.0 - 1.0
		# grains: the noise comes in tiny bursts
		var grit := 1.0 if wood else (0.4 + 0.6 * float(rng.randf() < 0.35))
		var hp := x * grit - b2 - 0.5 * b1
		b1 += f * hp; b2 += f * b1
		lp += (x - lp) * 0.05
		var env := minf(t / 0.006, 1.0) * exp(-t * (28.0 if wood else 22.0))
		var heel := sin(TAU * (95.0 if wood else 70.0) * t) * exp(-t * (40.0 if wood else 60.0)) * (0.9 if wood else 0.5)
		d[i] = (b1 * (0.35 if wood else 0.55) + lp * 0.6 + heel) * env
	return _wav(d)

func step(pos: Vector3, vol := 1.0, wood := false) -> void:
	if not sound_on: return
	var p := step_pool[step_i % step_pool.size()]; step_i += 1
	var arr := steps_wood if wood else steps_sand
	p.stream = arr[randi() % arr.size()]
	p.global_position = pos
	p.volume_db = linear_to_db(clampf(vol, 0.01, 2.0)) - 4.0
	p.pitch_scale = 0.9 + randf() * 0.2
	p.play()

func _sfx(w: AudioStreamWAV, vol_db: float, pitch := 1.0) -> void:
	if not sound_on: return
	for p in sfx_pool:
		if not p.playing:
			p.stream = w; p.volume_db = vol_db; p.pitch_scale = pitch; p.play(); return

# ---------- the sounds of working on the machine by hand ----------

func _db(vol: float, trim: float) -> float: return linear_to_db(clampf(vol, 0.01, 2.0)) + trim

## a switch thrown, a lever pulled, a fuse pressed home: a hard contact with a little weight behind it
func click(vol := 1.0, pitch := 1.0) -> void: _sfx(click_w, _db(vol, -9.0), pitch * (0.95 + randf() * 0.1))
## one tooth of a ratchet: the wheel coming to a mark, a screw's quarter turn, the crank's cogs passing
func tick(vol := 1.0, pitch := 1.0) -> void: _sfx(tick_w, _db(vol, -13.0), pitch * (0.93 + randf() * 0.14))
## a drop of oil
func drip(vol := 1.0) -> void: _sfx(drip_w, _db(vol, -12.0), 0.9 + randf() * 0.25)
## water tipped into a jar
func pour(vol := 1.0) -> void: _sfx(pour_w, _db(vol, -11.0))
## a rag dragged across crusted brass
func scrub(vol := 1.0) -> void: _sfx(scrub_w, _db(vol, -15.0), 0.85 + randf() * 0.3)
## a spark across a contact
func zap(vol := 1.0) -> void: _sfx(zap_w, _db(vol, -8.0), 0.9 + randf() * 0.2)
## paper
func rustle(vol := 1.0) -> void: _sfx(rustle_w, _db(vol, -16.0), 0.9 + randf() * 0.2)

## a short hard contact: a burst of noise through a ringing band-pass, over a low thump (lighter and higher for a tick)
func _click(light: bool) -> AudioStreamWAV:
	var n := int(RATE * (0.05 if light else 0.11))
	var d := PackedFloat32Array(); d.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 41 if light else 42
	var b1 := 0.0; var b2 := 0.0
	var f := 2.0 * sin(PI * (3400.0 if light else 1900.0) / RATE)
	for i in n:
		var t := float(i) / RATE
		var x := (rng.randf() * 2.0 - 1.0) * exp(-t * (260.0 if light else 140.0))
		var hp := x - b2 - 0.18 * b1
		b1 += f * hp; b2 += f * b1
		var thump := 0.0 if light else sin(TAU * 140.0 * t) * exp(-t * 55.0) * 0.7
		d[i] = (b1 * 0.9 + thump) * minf(t / 0.0008, 1.0)
	return _wav(d)

## a drop: a short tone that falls and then lifts as it lands
func _drip() -> AudioStreamWAV:
	var n := int(RATE * 0.12)
	var d := PackedFloat32Array(); d.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var fr := 620.0 + 900.0 * smoothstep(0.02, 0.09, t) - 220.0 * minf(t / 0.02, 1.0)
		ph += fr / RATE
		d[i] = sin(TAU * ph) * minf(t / 0.004, 1.0) * exp(-t * 34.0) * 0.6
	return _wav(d)

## noise through a band-pass, swelling and dying away: water pouring (with a gurgle), a scrub, a rustle
func _noise_burst(secs: float, lo: float, hi: float, gurgle: bool) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var d := PackedFloat32Array(); d.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = int(lo)
	var b1 := 0.0; var b2 := 0.0
	for i in n:
		var t := float(i) / RATE; var u := t / secs
		var fc := lerpf(lo, hi, 0.5 + 0.5 * sin(t * (38.0 if gurgle else 9.0)))
		# (the filter is run twice a sample: at this sample rate it is only stable up to about 3.5 kHz otherwise,
		# and the rag and the paper sit above that; they came out as clipped hiss)
		var f := 2.0 * sin(PI * fc / (RATE * 2.0))
		var x := rng.randf() * 2.0 - 1.0
		for _k in 2:
			var hp := x - b2 - 0.5 * b1
			b1 += f * hp; b2 += f * b1
		var env := sin(PI * clampf(u, 0.0, 1.0)) if not gurgle else minf(u / 0.12, 1.0) * (1.0 - smoothstep(0.7, 1.0, u)) * (0.7 + 0.3 * sin(t * 61.0))
		d[i] = b1 * env
	var peak := 0.001
	for v in d: peak = maxf(peak, absf(v))
	for i in n: d[i] *= 0.75 / peak
	return _wav(d)

## a spark: a crack of noise over a harsh buzz at the mains' pitch
func _zap() -> AudioStreamWAV:
	var n := int(RATE * 0.3)
	var d := PackedFloat32Array(); d.resize(n)
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	for i in n:
		var t := float(i) / RATE
		var crack := (rng.randf() * 2.0 - 1.0) * exp(-t * 55.0)
		var buzz := (1.0 if fmod(t * 100.0, 1.0) < 0.5 else -1.0) * exp(-t * 14.0) * (0.5 + 0.5 * float(rng.randf() < 0.6))
		d[i] = (crack * 0.8 + buzz * 0.35) * minf(t / 0.001, 1.0)
	return _wav(d)

func tear(vol := 1.0) -> void:
	_sfx(tear_w, linear_to_db(clampf(vol, 0.01, 2.0)) - 3.0)
func squeak(vol := 1.0) -> void:
	if squeaks: _sfx(squeak_w, linear_to_db(clampf(vol, 0.01, 2.0)) - 8.0)
func clank(vol := 1.0) -> void:
	_sfx(clank_w, linear_to_db(clampf(vol, 0.01, 2.0)) - 10.0)
func fanfare() -> void: _sfx(fanfare_w, -8.0)
func grind(on: bool) -> void:
	if on and not grind_p.playing: grind_p.play()
	elif not on: grind_p.stop()

# ---------- voice ----------

func has_voice(text: String) -> bool:
	return voice_index.has(text)

## plays the line's recording if there is one; returns its length in seconds (0 if none)
func speak(text: String) -> float:
	stop_voice()
	if not voice_on or not voice_index.has(text): return 0.0
	var s: AudioStream = load("res://assets/voice/" + voice_index[text])
	if s == null: return 0.0
	voice.stream = s
	voice.play()
	return s.get_length()

func stop_voice() -> void:
	voice.stop()

func voice_playing() -> bool:
	return voice.playing

func update(dt: float, officer_head: Vector3, cam_pos: Vector3, running: bool, broken: bool, hour: int) -> void:
	voice.global_position = officer_head
	# the mouth follows the loudness of the voice bus
	var amp := 0.0
	if voice.playing:
		var db := maxf(AudioServer.get_bus_peak_volume_left_db(voice_bus, 0), AudioServer.get_bus_peak_volume_right_db(voice_bus, 0))
		amp = clampf((db_to_linear(db) - 0.02) * 2.6, 0.0, 1.0)
	# Quick articulation, softer release; stable on both 30 Hz and 120 Hz displays.
	mouth = lerpf(mouth, amp, 1.0 - exp(-dt * (32.0 if amp > mouth else 18.0)))
	var d := cam_pos.distance_to(Vector3(0, 2, 0))
	hum.volume_db = -80.0 if broken else linear_to_db((0.1 if running else 0.05) * 3.0 + (0.38 if running else 0.22) * 3.0 / (1.0 + d * 0.3)) - 6.0
	hum.pitch_scale = pow(2.0, -float(hour if running else 0) / 12.0)
	# day into night: the cicadas fall silent and the crickets take over; the wind drops a little
	var day := 1.0 - night
	cicadas.volume_db = linear_to_db(maxf(day, 0.001)) - 14.0
	if night_p.stream: night_p.volume_db = linear_to_db(maxf(night, 0.001)) - 10.0
	wind.volume_db = -10.0 - night * 4.0
	# now and then a gust comes down the valley
	_gust_t -= dt
	if _gust_t <= 0.0 and gust_p.stream:
		_gust_t = 14.0 + randf() * 22.0
		gust_p.pitch_scale = 0.85 + randf() * 0.3; gust_p.volume_db = -16.0 + randf() * 5.0; gust_p.play()
	harbour.global_position = harbour_pos
	for mp in machine_layers:
		var is_hum := mp == machine_layers[0]
		mp.volume_db = -80.0 if broken or (not running and not is_hum) else (-14.0 if not is_hum else (-16.0 if running else -24.0))
		mp.pitch_scale = hum.pitch_scale
