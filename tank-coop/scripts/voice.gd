class_name Voice
extends Node
## Crew and radio speech. Story lines queue up; barks only fill silence.

const NAMES := {"cap": "CAPITÃO AMARO", "mot": "BETO", "ati": "CAIO", "fog": "ANA", "rad": "RÁDIO", "mar": "MARTELO", "big": "BIGORNA", "sol": "SOLDADO"}
const COLORS := {"cap": Color(1.0, 0.78, 0.38), "mot": Color(0.62, 0.80, 0.55), "ati": Color(0.95, 0.52, 0.36), "fog": Color(0.92, 0.66, 0.62), "rad": Color(0.55, 0.78, 0.92), "mar": Color(0.72, 0.82, 0.52), "big": Color(0.72, 0.82, 0.52), "sol": Color(0.80, 0.80, 0.72)}

var queue := []  # [who, text]
var now := []  # [who, text, seconds left, story]
var gap := 0.0
var _p: AudioStreamPlayer
static var _cache := {}


func _ready() -> void:
	_p = AudioStreamPlayer.new()
	_p.volume_db = 3.0
	_p.bus = "Vozes"
	add_child(_p)


static func stream(who: String, text: String) -> AudioStream:
	var id := (who + "|" + text).md5_text().substr(0, 10)
	if not _cache.has(id):
		var f := "res://audio/voz/%s.ogg" % id
		_cache[id] = load(f) if ResourceLoader.exists(f) else null
	return _cache[id]


static func length(who: String, text: String) -> float:
	var s := stream(who, text)
	return s.get_length() if s else 0.8 + text.length() * 0.06


static func clean(text: String) -> String:
	return text.trim_prefix("!").trim_prefix("~")


func say(who: String, text: String) -> void:
	queue.append([who, text])


## A reaction. Dropped when somebody is already talking, unless urgent, and
## never on top of the story.
func bark(who: String, text: String, urgent := false) -> void:
	if not queue.is_empty() or (not now.is_empty() and (now[3] or not urgent)):
		return
	_start(who, text, false)


func _start(who: String, text: String, story: bool) -> void:
	now = [who, text, length(who, text), story]
	_p.stream = stream(who, text)
	if _p.stream:
		_p.play()


func hush() -> void:
	queue.clear()
	now = []
	_p.stop()


func story_done() -> bool:
	return queue.is_empty() and (now.is_empty() or not now[3])


func quiet() -> bool:
	return queue.is_empty() and now.is_empty()


func _process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	if not now.is_empty():
		now[2] -= dt
		if now[2] <= 0.0:
			now = []
			gap = 0.22
	elif not queue.is_empty():
		gap -= dt
		if gap <= 0.0:
			var l: Array = queue.pop_front()
			_start(l[0], l[1], true)
