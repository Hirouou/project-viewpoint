extends Node
## Sound manager: one-shots (2D or positional) and named loops.

const LOOPS := ["engine", "tracks", "wind", "furnace", "hiss", "alarm", "drone", "front"]

var streams := {}
var takes := {}  # "mg" -> number of recordings mg_1, mg_2...
var _last := {}
var loops := {}
var low: AudioEffectLowPassFilter


func _ready() -> void:
	for n in ["Vozes", "Efeitos", "Fora"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
	AudioServer.set_bus_send(3, "Efeitos")
	# headroom: guns, engine and speech together must stay off the limiter
	AudioServer.set_bus_volume_db(1, -3.5)
	AudioServer.set_bus_volume_db(2, -10.0)
	low = AudioEffectLowPassFilter.new()
	AudioServer.add_bus_effect(3, low)
	# everything dips a little under speech
	var duck := AudioEffectCompressor.new()
	duck.sidechain = "Vozes"
	duck.threshold = -30.0
	duck.ratio = 3.0
	duck.attack_us = 8000.0
	duck.release_ms = 220.0
	AudioServer.add_bus_effect(2, duck)
	# and nothing clips, however many guns are going
	var roof := AudioEffectHardLimiter.new()
	roof.ceiling_db = -0.8
	AudioServer.add_bus_effect(0, roof)
	muffle(20000.0)
	var dir := DirAccess.open("res://audio")
	var names := []
	if dir:
		for f in dir.get_files():
			# exported builds list "x.wav.import"
			var n := f.replace(".import", "")
			if n.ends_with(".wav") and not (n.get_basename() in names):
				names.append(n.get_basename())
	for n in names:
		var s = load("res://audio/%s.wav" % n)
		if s is AudioStreamWAV:
			if n in LOOPS:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_begin = 0
				s.loop_end = int(s.get_length() * s.mix_rate)
			streams[n] = s
			var cut: int = n.rfind("_")
			if cut > 0 and n.substr(cut + 1).is_valid_int():
				var base: String = n.substr(0, cut)
				takes[base] = maxi(takes.get(base, 0), int(n.substr(cut + 1)))
	for n in LOOPS:
		var p := AudioStreamPlayer.new()
		p.stream = streams.get(n)
		p.volume_db = -80
		p.bus = "Efeitos"
		add_child(p)
		loops[n] = p


## Set a loop's volume (linear 0..1) and pitch; starts/stops automatically.
func loop(n: String, vol: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = loops.get(n)
	if p == null or p.stream == null:
		return
	if vol <= 0.01:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = clampf(pitch, 0.3, 3.0)
	if not p.playing:
		p.play()


func stop_loops() -> void:
	for p in loops.values():
		p.stop()


## One of the recordings of a sound, never the same one twice running.
func take(n: String) -> AudioStream:
	var c: int = takes.get(n, 0)
	if c == 0:
		return streams.get(n)
	var i := randi_range(1, c)
	if i == _last.get(n, 0):
		i = i % c + 1
	_last[n] = i
	return streams.get("%s_%d" % [n, i])


func play(n: String, vol := 1.0, pitch := 1.0) -> void:
	var s = take(n)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = linear_to_db(maxf(vol, 0.001))
	p.bus = "Efeitos"
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func play3d(n: String, pos: Vector3, parent: Node, vol := 1.0, pitch := 1.0, max_dist := 120.0) -> void:
	var s = take(n)
	if s == null or parent == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = linear_to_db(maxf(vol, 0.001))
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.max_distance = max_dist
	p.unit_size = 6.0
	p.bus = "Fora"
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


## Cut the highs of everything outside the hull.
func muffle(hz: float) -> void:
	low.cutoff_hz = hz
