extends Node
## Blick im Startmenü: eine eigene Kamera steht etwas höher und schräg in der Küche und atmet langsam. Geht das Menü zu,
## fliegt sie in einem weichen Bogen in die Augen des Spielers; steuern kann man dabei schon (das Ziel ist seine echte Kamera).
## Hängt nur an hud.menu.visible: egal, wer das Menü öffnet oder schließt.

const EYE := Vector3(1.35, 2.05, 3.35)
const LOOK := Vector3(-1.15, 0.85, -2.4)
const FOV := 62.0
const TIME := 1.15

var k: Node3D
var cam: Camera3D
var _t := 0.0
## 1 = Menüblick, 0 = Augen des Spielers
var _w := 1.0
var _from := Transform3D()
var _from_fov := FOV
var _was_menu := true


func _init(kitchen: Node3D) -> void:
	k = kitchen


func _ready() -> void:
	# nach Spieler und Küche: deren Kamera steht dann schon richtig
	process_priority = 100
	cam = Camera3D.new()
	cam.near = 0.03
	cam.fov = FOV
	add_child(cam)
	cam.global_transform = _pose()
	cam.current = true


func _pose() -> Transform3D:
	var eye := EYE + Vector3(sin(_t * 0.23) * 0.16, sin(_t * 0.31) * 0.05, cos(_t * 0.19) * 0.08)
	return Transform3D(Basis.looking_at(LOOK - eye), eye)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)   # ein Ruckler beim Start überspringt die Bewegung nicht
	_t += delta
	var eyes: Camera3D = k.player.camera
	var menu: bool = k.hud.menu.visible
	if menu != _was_menu:
		_was_menu = menu
		if menu:
			# zurück ins Menü (Verbindung weg): nur aus der Küche, sonst flöge die Kamera durch Wände
			if not eyes.current or k.house.here != "kitchen":
				return
			_from = eyes.global_transform
			_from_fov = eyes.fov
			_w = 0.0
			cam.current = true
		elif cam.current:
			_from = cam.global_transform
			_from_fov = cam.fov
			_w = 1.0
	if not cam.current:
		return
	if menu:
		_w = minf(_w + delta / TIME, 1.0)
		var e := _ease(_w)
		cam.global_transform = _from.interpolate_with(_pose(), e) if e < 1.0 else _pose()
		cam.fov = lerpf(_from_fov, FOV, e)
		return
	_w = maxf(_w - delta / TIME, 0.0)
	var e := _ease(1.0 - _w)
	cam.global_transform = _from.interpolate_with(eyes.global_transform, e)
	cam.fov = lerpf(_from_fov, eyes.fov, e)
	if _w <= 0.0:
		eyes.current = true


## Weich an beiden Enden, ohne Ruck beim Anfahren und Ankommen
static func _ease(t: float) -> float:
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
