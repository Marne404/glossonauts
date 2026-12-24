extends Node3D
## Uhr beim Garen, für Herd und Ofen: ein Ring, der sich füllt, darin die Sekunden, darüber „Περίμενε…“; fertig = grün mit Häkchen.
## Steht immer gleich groß im Bild. Aufruf jedes Bild: show_at(); pop() = Hüpfer, wenn es fertig ist.

const World := preload("res://scripts/world.gd")
const UI := preload("res://scripts/ui_theme.gd")

## So viele Bildpunkte oben gehören den Knöpfen
const TOP := 54.0
## Halbmesser im Bild (je Meter Abstand)
var radius := 0.15
var _size := 0.0
var _pop := 9.0
var _time := 0.0
var _disc: MeshInstance3D
var _mat: ShaderMaterial
var _number: Label3D
var _word: Label3D


func pop() -> void:
	_pop = 0.0


func show_at(delta: float, at: Vector3, progress: float, seconds: int, shown: bool, cooked := false) -> void:
	_time += delta
	_size = move_toward(_size, 1.0 if shown else 0.0, delta * (4.5 if shown else 7.0))
	if _disc == null:
		if not shown:
			return
		_build()
	_disc.visible = _size > 0.0
	_number.visible = _size > 0.6 and shown and not cooked
	_word.visible = _number.visible
	if not _disc.visible:
		return
	_pop += delta
	var s := _size * _size * (3.0 - 2.0 * _size)
	if _pop < 0.7:
		s *= 1.0 + 0.45 * exp(-6.0 * _pop) * cos(_pop * 15.0)
	elif cooked:
		s *= 0.86 + 0.03 * sin(_time * 3.0)
	_mat.set_shader_parameter("size", radius * s)
	_mat.set_shader_parameter("progress", progress)
	_mat.set_shader_parameter("ready", 1.0 if cooked else 0.0)
	if shown:
		global_position = _in_view(at)
		var left := str(maxi(seconds, 1))
		if _number.text != left:
			_number.text = left


## Schaut man von nahem nach unten, rutscht sie so weit herunter, dass Ring und Wort unter den Knöpfen am oberen Rand bleiben.
func _in_view(at: Vector3) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(at):
		return at
	var local := cam.to_local(at)
	var view := get_viewport().get_visible_rect().size.y
	var top := local.y - local.z * radius * 0.9
	var edge := -local.z * tan(deg_to_rad(cam.fov) * 0.5) * (1.0 - 2.0 * TOP / view)
	return at - cam.global_basis.y * clampf(top - edge, 0.0, 0.3)


## Platz auf dem Bildschirm samt „Περίμενε…“ (leer, wenn sie nicht zu sehen ist): dort steht kein anderes Wort (wort.gd)
func area(cam: Camera3D) -> Rect2:
	if _disc == null or not _disc.visible or cam.is_position_behind(global_position):
		return Rect2()
	var r := radius * 0.25 * get_viewport().get_visible_rect().size.y / tan(deg_to_rad(cam.fov) * 0.5)
	return Rect2(cam.unproject_position(global_position) - Vector2(1.7, 1.8) * r, Vector2(3.4, 2.8) * r)


func _build() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/cook_clock.gdshader")
	_mat.render_priority = -2
	_disc = MeshInstance3D.new()
	_disc.mesh = QuadMesh.new()
	_disc.material_override = _mat
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disc)
	var k := radius / 0.15
	_number = World.label(self, "", Vector3.ZERO, 0.0012 * k)
	_word = World.label(self, "Περίμενε…", Vector3.ZERO, 0.0009 * k)
	_word.offset = Vector2(0, 122)
	for l: Label3D in [_number, _word]:
		l.no_depth_test = true
		l.fixed_size = true
		l.modulate = UI.SUN_LIGHT
	_number.modulate = UI.CREAM
