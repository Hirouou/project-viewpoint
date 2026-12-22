extends Node
## Sound manager: one-shots (2D or positional) and named loops.

const LOOPS := ["engine", "tracks", "wind", "furnace", "hiss", "alarm", "drone"]

var streams := {}
var loops := {}
var low: AudioEffectLowPassFilter


func _ready() -> void:
	AudioServer.add_bus()
	AudioServer.set_bus_name(1, "Fora")
	low = AudioEffectLowPassFilter.new()
	AudioServer.add_bus_effect(1, low)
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
	for n in LOOPS:
		var p := AudioStreamPlayer.new()
		p.stream = streams.get(n)
		p.volume_db = -80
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


func play(n: String, vol := 1.0, pitch := 1.0) -> void:
	var s = streams.get(n)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = linear_to_db(maxf(vol, 0.001))
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func play3d(n: String, pos: Vector3, parent: Node, vol := 1.0, pitch := 1.0, max_dist := 120.0) -> void:
	var s = streams.get(n)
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
