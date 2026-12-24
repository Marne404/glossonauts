extends Node
## Klänge der Küche: echte Aufnahmen und Jingles aus freien CC0-Paketen (assets/sounds, Quellen in
## assets/CREDITS.md) – Holz beim Ablegen, Messer auf dem Brett, Schranktür, Schublade, Wasserhahn,
## Flasche, Salzstreuer, Schritte, gezupfte Töne bei jeder richtigen Zutat und ein Jingle, wenn das
## Gericht fertig ist.
##
## play("name", Ort): Klänge in der Küche werden mit der Entfernung leiser (ohne Richtung, das klappt
## in jedem Browser). Gibt es mehrere Aufnahmen, wechseln sie sich ab. Ton aus/an merkt sich das Gerät
## (user://settings.cfg).

const SAVE := "user://settings.cfg"
const VOICES := 10
const DIR := "res://assets/sounds/"

## Name → [Dateien, Lautstärke in dB]. Alle Dateien sind auf dieselbe Spitze ausgesteuert,
## die Lautstärke hier bestimmt die Mischung.
const SOUNDS := {
	"pick": [["pick.ogg"], -12.0],
	"put": [["put_1.ogg", "put_2.ogg", "put_3.ogg"], -9.0],
	"chop": [["chop_1.ogg", "chop_2.ogg"], -8.0],
	"door_open": [["door_open_1.ogg", "door_open_2.ogg"], -9.0],
	"door_close": [["door_close_1.ogg", "door_close_2.ogg", "door_close_3.ogg"], -10.0],
	"drawer_open": [["drawer_open.ogg"], -11.0],
	"drawer_close": [["drawer_close.ogg"], -8.0],
	"tap": [["tap.ogg"], -10.0],
	"pour": [["pour_1.ogg", "pour_2.ogg"], -8.0],
	"shake": [["shake.ogg"], -6.0],
	"plop": [["plop_1.ogg", "plop_2.ogg"], -13.0],
	"throw": [["throw.ogg"], -14.0],
	"break": [["break.ogg"], -7.0],
	"good": [["good.ogg"], -14.0],
	"done": [["done.ogg"], -10.0],
	"nope": [["nope.ogg"], -17.0],
	"ui": [["ui.ogg"], -12.0],
	"ring": [["ring.ogg"], -19.0],
	"emote": [["emote.ogg"], -11.0],
	"step": [["step_1.ogg", "step_2.ogg", "step_3.ogg", "step_4.ogg", "step_5.ogg", "step_6.ogg"], -23.0],
}
## Löffeln (Joghurt, Oliven): drei Plopps im Takt der Bewegung
const SCOOP := [0.0, 0.3, 0.58]
const WATER := "water.wav"
const WATER_DB := -25.0

var enabled := true:
	set(v):
		enabled = v
		AudioServer.set_bus_mute(0, not v)
## Von wo aus man hört (die Kamera des Spielers)
var listener: Node3D = null

var _streams := {}
var _volumes := {}
var _last := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _water: AudioStreamPlayer
var _water_goal := 0.0
var _water_now := 0.0
## Brutzeln in der Pfanne: dieselbe Rauschaufnahme, höher abgespielt
var _sizzle: AudioStreamPlayer
var _sizzle_goal := 0.0
var _sizzle_now := 0.0
## Musik aus dem Radio (kurze Schleife, wird beim ersten Einschalten geladen)
const RADIO := "radio_loop.ogg"
var _radio: AudioStreamPlayer
var _radio_goal := 0.0
var _radio_now := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20261219
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	_water = AudioStreamPlayer.new()
	add_child(_water)
	_sizzle = AudioStreamPlayer.new()
	_sizzle.pitch_scale = 2.1
	add_child(_sizzle)
	_radio = AudioStreamPlayer.new()
	add_child(_radio)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		enabled = bool(cfg.get_value("sound", "on", true))
	_load()


## Die Dateien sind klein (zusammen rund 500 KB); geladen wird trotzdem über mehrere Bilder verteilt,
## damit der Start auf Tablets nicht stockt. Solange ein Klang noch fehlt, bleibt er stumm.
func _load() -> void:
	for sound in SOUNDS:
		var list: Array[AudioStream] = []
		for file in SOUNDS[sound][0]:
			var stream := load(DIR + file) as AudioStream
			if stream != null:
				list.append(stream)
		if not list.is_empty():
			_streams[sound] = list
			_volumes[sound] = SOUNDS[sound][1]
		await get_tree().process_frame
	var water := load(DIR + WATER) as AudioStreamWAV
	if water != null:
		# läuft als nahtlose Schleife (Anfang und Ende sind in der Datei überblendet)
		water.loop_mode = AudioStreamWAV.LOOP_FORWARD
		water.loop_begin = 0
		water.loop_end = int(round(water.get_length() * water.mix_rate))
		_water.stream = water
		_sizzle.stream = water


func toggle() -> bool:
	enabled = not enabled
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("sound", "on", enabled)
	cfg.save(SAVE)
	return enabled


## at = Ort in der Küche (Vector3.INF: überall gleich laut, z. B. Oberfläche und Erfolg). pitch = Tonhöhe (2 = eine Oktave höher).
func play(sound: String, at := Vector3.INF, pitch_var := 0.06, gain_db := 0.0, pitch := 1.0) -> void:
	if sound == "scoop":
		for wait: float in SCOOP:
			if wait <= 0.0:
				play("plop", at, 0.1, gain_db)
			else:
				get_tree().create_timer(wait).timeout.connect(play.bind("plop", at, 0.1, gain_db))
		return
	if not _streams.has(sound) or not enabled:
		return
	var list: Array = _streams[sound]
	# nicht zweimal hintereinander dieselbe Aufnahme
	var pick := _rng.randi() % list.size()
	if list.size() > 1 and pick == _last.get(sound, -1):
		pick = (pick + 1) % list.size()
	_last[sound] = pick
	var db: float = _volumes.get(sound, -8.0) + gain_db
	if at != Vector3.INF and listener != null and is_instance_valid(listener):
		# Küche ist klein: in 8 m Entfernung noch gut hörbar, nur etwas leiser
		db -= clampf(listener.global_position.distance_to(at) - 1.5, 0.0, 8.0) * 1.3
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = list[pick]
	p.volume_db = db
	p.pitch_scale = pitch + _rng.randf_range(-pitch_var, pitch_var)
	p.play()


## Wasser läuft (Wasserhahn offen): leises Rauschen, blendet weich ein und aus.
func set_water(on: bool, at := Vector3.INF) -> void:
	_water_goal = 0.0
	if on:
		_water_goal = 1.0
		if at != Vector3.INF and listener != null and is_instance_valid(listener):
			_water_goal = clampf(1.0 - (listener.global_position.distance_to(at) - 1.5) / 9.0, 0.3, 1.0)


## Es brutzelt in der Pfanne (Herd an): blendet weich ein und aus.
func set_sizzle(on: bool, at := Vector3.INF, strength := 1.0) -> void:
	_sizzle_goal = 0.0
	if on:
		_sizzle_goal = strength
		if at != Vector3.INF and listener != null and is_instance_valid(listener):
			_sizzle_goal *= clampf(1.0 - (listener.global_position.distance_to(at) - 1.5) / 9.0, 0.3, 1.0)


## Das Radio spielt: in seinem Raum gut hörbar, nebenan leise.
func set_radio(on: bool, at: Vector3) -> void:
	_radio_goal = 0.0
	if on and listener != null and is_instance_valid(listener):
		if _radio.stream == null:
			var music := load(DIR + RADIO) as AudioStreamOggVorbis
			if music != null:
				music.loop = true
				_radio.stream = music
		_radio_goal = clampf(1.0 - (listener.global_position.distance_to(at) - 2.0) / 9.0, 0.06, 1.0)


## Stelle in der Radiomusik (s); −1 = sie läuft gerade nicht (aus, Ton aus)
func radio_pos() -> float:
	return _radio.get_playback_position() if _radio.playing else -1.0


func _process(delta: float) -> void:
	_radio_now = _fade(_radio, _radio_now, _radio_goal, -15.0, delta)
	_water_now = _fade(_water, _water_now, _water_goal, WATER_DB, delta)
	_sizzle_now = _fade(_sizzle, _sizzle_now, _sizzle_goal, WATER_DB + 3.0, delta)


func _fade(p: AudioStreamPlayer, now: float, goal: float, db: float, delta: float) -> float:
	now = move_toward(now, goal, delta * 2.5)
	if now <= 0.001 or p.stream == null or not enabled:
		if p.playing:
			p.stop()
		return now
	p.volume_db = db + linear_to_db(now)
	if not p.playing:
		p.play()
	return now
