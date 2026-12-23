extends Node

var env: Node
var level := 3
var _t := 0.0
var _frames := 0
var _bad := 0
var _warm := 3.0

func _ready() -> void:
	_apply()

func _process(delta: float) -> void:
	if level == 0:
		return
	_warm -= delta
	if _warm > 0.0:
		return
	_t += delta
	_frames += 1
	if _t < 2.0:
		return
	var fps := _frames / _t
	_t = 0.0
	_frames = 0
	_bad = _bad + 1 if fps < 40.0 else 0
	if _bad >= 2:
		_bad = 0
		level -= 1
		_warm = 3.0
		_apply()

## Von vorn messen (nach etwas, das einmalig ruckelt)
func settle() -> void:
	_warm = 3.0
	_t = 0.0
	_frames = 0
	_bad = 0


## FXAA gibt es im Browser (Compatibility-Renderer) nicht; dort nur eine Warnung in der Konsole.
func _fxaa(vp: Viewport) -> void:
	if not OS.has_feature("web"):
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _apply() -> void:
	var vp := get_viewport()
	match level:
		3:
			vp.msaa_3d = Viewport.MSAA_4X if not OS.has_feature("web") else Viewport.MSAA_2X
		2:
			vp.msaa_3d = Viewport.MSAA_2X
			_fxaa(vp)
		1:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			_fxaa(vp)
		0:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_scale = 0.8
	var scene := get_tree().current_scene
	if scene == null:
		return
	var we := scene.find_children("*", "WorldEnvironment", true, false)
	for w in we:
		var e: Environment = w.environment
		if e:
			e.ssao_enabled = level >= 2 and not OS.has_feature("web")
			e.glow_enabled = level >= 1
	for l in get_tree().current_scene.find_children("*", "Light3D", true, false):
		if l is OmniLight3D and level < 2:
			l.shadow_enabled = false
		if l is DirectionalLight3D:
			l.shadow_blur = 1.5 if level >= 2 else 0.5
