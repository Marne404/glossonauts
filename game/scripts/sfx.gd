extends Node
## Klänge der Küche. Alle werden beim Start selbst erzeugt (keine Dateien): weiche, runde Töne,
## die zu Papier-Oberfläche und Holzküche passen – Plopp beim Nehmen, dumpfes Tock beim Ablegen,
## Messer auf dem Brett, Gluckern, Streuen, Schranktür, Schublade, Glöckchen bei jeder richtigen Zutat
## und eine kleine Melodie, wenn das Gericht fertig ist.
##
## play("name", Ort): Klänge in der Küche werden mit der Entfernung leiser (ohne Richtung, das klappt
## in jedem Browser). Ton aus/an merkt sich das Gerät (user://settings.cfg).

const RATE := 22050
const SAVE := "user://settings.cfg"
const VOICES := 10

var enabled := true:
	set(v):
		enabled = v
		AudioServer.set_bus_mute(0, not v)
## Von wo aus man hört (die Kamera des Spielers)
var listener: Node3D = null

var _streams := {}
var _volumes := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _water: AudioStreamPlayer
var _water_goal := 0.0
var _water_now := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20261219
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	_water = AudioStreamPlayer.new()
	add_child(_water)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		enabled = bool(cfg.get_value("sound", "on", true))
	_build()


func toggle() -> bool:
	enabled = not enabled
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("sound", "on", enabled)
	cfg.save(SAVE)
	return enabled


## at = Ort in der Küche (Vector3.INF: überall gleich laut, z. B. Oberfläche und Erfolg).
func play(sound: String, at := Vector3.INF, pitch_var := 0.06, gain_db := 0.0) -> void:
	if not _streams.has(sound) or not enabled:
		return
	var db: float = _volumes.get(sound, -8.0) + gain_db
	if at != Vector3.INF and listener != null and is_instance_valid(listener):
		# Küche ist klein: in 8 m Entfernung noch gut hörbar, nur etwas leiser
		db -= clampf(listener.global_position.distance_to(at) - 1.5, 0.0, 8.0) * 1.3
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.volume_db = db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_var, pitch_var)
	p.play()


## Wasser läuft (Wasserhahn offen): leises Rauschen, blendet weich ein und aus.
func set_water(on: bool, at := Vector3.INF) -> void:
	_water_goal = 0.0
	if on:
		_water_goal = 1.0
		if at != Vector3.INF and listener != null and is_instance_valid(listener):
			_water_goal = clampf(1.0 - (listener.global_position.distance_to(at) - 1.5) / 9.0, 0.3, 1.0)


func _process(delta: float) -> void:
	_water_now = move_toward(_water_now, _water_goal, delta * 2.5)
	if _water_now <= 0.001 or _water.stream == null or not enabled:
		if _water.playing:
			_water.stop()
		return
	_water.volume_db = _volumes["water"] + linear_to_db(_water_now)
	if not _water.playing:
		_water.play()


# ---------------------------------------------------------------- Klänge bauen

## Über mehrere Bilder verteilt, damit der Start (vor allem auf Tablets) nicht stockt.
## Solange ein Klang noch nicht fertig ist, bleibt er einfach stumm.
func _build() -> void:
	# Nehmen: heller Plopp nach oben
	_add("pick", _mix([_sweep(0.09, 500, 900, 0.024, 0.6)]), -9.0)
	await get_tree().process_frame
	# Ablegen: dumpfes Tock nach unten, mit kurzem Aufsetzen
	_add("put", _mix([_sweep(0.12, 230, 105, 0.032, 0.75), _noise(0.02, 0.006, 0.5, 0.35)]), -8.0)
	await get_tree().process_frame
	# Messer auf dem Brett: Klack (Holz) und kurzer Schnitt
	_add("chop", _mix([_sweep(0.07, 210, 120, 0.02, 0.7), _sweep(0.04, 820, 640, 0.009, 0.4),
		_noise(0.03, 0.007, 0.85, 0.45)]), -6.0)
	await get_tree().process_frame
	# Schranktür und Kühlschrank: weiches Klicken auf, sattes Tock zu
	_add("door_open", _mix([_sweep(0.06, 380, 300, 0.014, 0.5), _noise(0.03, 0.008, 0.6, 0.25),
		_delay(_sweep(0.1, 170, 130, 0.03, 0.35), 0.05)]), -9.0)
	await get_tree().process_frame
	_add("door_close", _mix([_sweep(0.14, 150, 85, 0.036, 0.85), _noise(0.03, 0.007, 0.4, 0.4)]), -7.0)
	await get_tree().process_frame
	# Schublade: Rollen und Anschlag
	_add("drawer", _mix([_swell(0.24, 0.3, 0.3), _delay(_sweep(0.1, 190, 110, 0.026, 0.6), 0.2),
		_delay(_noise(0.02, 0.006, 0.5, 0.3), 0.2)]), -9.0)
	await get_tree().process_frame
	# Wasserhahn: Hebel
	_add("tap", _mix([_sweep(0.05, 900, 700, 0.012, 0.4), _noise(0.02, 0.006, 0.8, 0.2)]), -10.0)
	await get_tree().process_frame
	# Gießen: Gluckern (Öl, Essig, Soße)
	var glug: Array = [_swell(0.85, 0.5, 0.12)]
	for i in 6:
		glug.append(_delay(_sweep(0.1, 300 + i * 22, 620 + i * 30, 0.03, 0.42), 0.04 + i * 0.135))
	_add("pour", _mix(glug), -9.0)
	await get_tree().process_frame
	# Streuen: viermal kurz schütteln (passt zur Bewegung des Streuers)
	var shake: Array = []
	for i in 4:
		shake.append(_delay(_noise(0.07, 0.022, 0.95, 0.5), i * 0.22))
		shake.append(_delay(_noise(0.05, 0.016, 0.9, 0.3), i * 0.22 + 0.11))
	_add("shake", _mix(shake), -11.0)
	await get_tree().process_frame
	# Löffeln (Joghurt, Oliven): zwei weiche Plopps
	_add("scoop", _mix([_sweep(0.1, 340, 170, 0.026, 0.6), _delay(_sweep(0.1, 300, 150, 0.026, 0.5), 0.3),
		_delay(_sweep(0.1, 360, 180, 0.026, 0.5), 0.58)]), -8.0)
	await get_tree().process_frame
	# Etwas landet im Gefäß
	_add("plop", _mix([_sweep(0.12, 460, 240, 0.03, 0.7), _noise(0.03, 0.01, 0.5, 0.2)]), -8.0)
	await get_tree().process_frame
	# Richtige Zutat: zwei Glöckchen aufwärts
	_add("good", _mix([_bell(0.5, 1046.5, 0.13, 0.5), _delay(_bell(0.6, 1318.5, 0.17, 0.55), 0.09)]), -10.0)
	await get_tree().process_frame
	# Gericht fertig: kleine Melodie aufwärts und ein Schlussklang
	var win: Array = []
	var notes := [784.0, 1046.5, 1318.5, 1568.0, 2093.0]
	for i in notes.size():
		win.append(_delay(_bell(0.7, notes[i], 0.2, 0.42), i * 0.11))
	for f in [1046.5, 1318.5, 1568.0]:
		win.append(_delay(_bell(1.3, f, 0.42, 0.26), 0.62))
	_add("done", _mix(win), -8.0)
	await get_tree().process_frame
	# Geht nicht: zwei weiche tiefe Töne abwärts (freundlich, kein Buzzer)
	_add("nope", _mix([_soft(0.11, 311.0, 0.04, 0.5), _delay(_soft(0.16, 247.0, 0.06, 0.5), 0.1)]), -10.0)
	await get_tree().process_frame
	# Knopf auf dem Bildschirm
	_add("ui", _mix([_sweep(0.05, 720, 980, 0.012, 0.45)]), -13.0)
	await get_tree().process_frame
	# Emote
	_add("emote", _mix([_sweep(0.07, 620, 980, 0.02, 0.45), _delay(_sweep(0.08, 780, 1240, 0.024, 0.45), 0.08)]), -11.0)
	await get_tree().process_frame
	# Schritt: ganz leises, dumpfes Tappen
	_add("step", _mix([_sweep(0.07, 120, 70, 0.018, 0.6), _noise(0.035, 0.01, 0.12, 0.5)]), -19.0)
	await get_tree().process_frame
	# Wasser: Rauschen in einer Schleife
	_add("water", _water_loop(1.4), -19.0, true)
	_water.stream = _streams["water"]


func _add(sound: String, data: PackedFloat32Array, db: float, loop := false) -> void:
	var peak := 0.001
	for v in data:
		peak = maxf(peak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	var k := 0.9 / peak
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i] * k, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	_streams[sound] = w
	_volumes[sound] = db


func _mix(parts: Array) -> PackedFloat32Array:
	var n := 0
	for p in parts:
		n = maxi(n, (p as PackedFloat32Array).size())
	var out := PackedFloat32Array()
	out.resize(n)
	for p in parts:
		var a := p as PackedFloat32Array
		for i in a.size():
			out[i] += a[i]
	return out


func _delay(a: PackedFloat32Array, seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	out.append_array(a)
	return out


## Sinuston, der von f0 nach f1 gleitet und mit der Zeitkonstante tau ausklingt.
func _sweep(seconds: float, f0: float, f1: float, tau: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f0, f1, float(i) / n)
		phase += TAU * f / RATE
		var env := minf(t / 0.003, 1.0) * exp(-t / tau) * minf((seconds - t) / 0.004, 1.0)
		out[i] = sin(phase) * env * amp
	return out


## Glöckchen: Grundton mit zwei leisen Obertönen, klingt lange aus.
func _bell(seconds: float, f: float, tau: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.004, 1.0) * exp(-t / tau) * minf((seconds - t) / 0.02, 1.0)
		var v := sin(TAU * f * t) + 0.32 * sin(TAU * f * 2.0 * t) * exp(-t / (tau * 0.5)) \
			+ 0.14 * sin(TAU * f * 3.01 * t) * exp(-t / (tau * 0.3))
		out[i] = v * env * amp
	return out


## Weicher, runder Ton (Sinus mit etwas Terz), für „geht nicht“.
func _soft(seconds: float, f: float, tau: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.008, 1.0) * exp(-t / tau) * minf((seconds - t) / 0.01, 1.0)
		out[i] = (sin(TAU * f * t) + 0.25 * sin(TAU * f * 2.0 * t)) * env * amp
	return out


## Kurzes Rauschen. bright 0..1: dumpf (Aufsetzen) bis hell (Salz, Schnitt).
func _noise(seconds: float, tau: float, bright: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var k := lerpf(0.06, 0.9, bright)
	for i in n:
		var t := float(i) / RATE
		var white := _rng.randf_range(-1.0, 1.0)
		low += (white - low) * k
		var v := lerpf(low, white - low, bright * bright)
		out[i] = v * minf(t / 0.002, 1.0) * exp(-t / tau) * minf((seconds - t) / 0.004, 1.0) * amp
	return out


## Rauschen, das an- und abschwillt (Schublade rollt, Flüssigkeit fließt).
func _swell(seconds: float, bright: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var k := lerpf(0.05, 0.6, bright)
	for i in n:
		var x := float(i) / n
		low += (_rng.randf_range(-1.0, 1.0) - low) * k
		out[i] = low * sin(x * PI) * amp
	return out


## Wasserrauschen als nahtlose Schleife (Anfang und Ende überblendet).
func _water_loop(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var fade := int(0.15 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var low := 0.0
	var lower := 0.0
	for i in n + fade:
		var white := _rng.randf_range(-1.0, 1.0)
		low += (white - low) * 0.35
		lower += (white - lower) * 0.03
		var t := float(i) / RATE
		raw[i] = (low - lower) * (0.8 + 0.2 * sin(TAU * 3.1 * t) * sin(TAU * 0.7 * t))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = raw[i]
	for i in fade:
		var x := float(i) / fade
		out[i] = raw[i] * x + raw[n + i] * (1.0 - x)
	return out
