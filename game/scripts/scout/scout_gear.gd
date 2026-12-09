class_name ScoutGear
extends Node3D
## Platzhalter: Die Wanderausrüstung aus Fern gibt es in der Küche nicht.
func setup(_scout) -> void: pass
func show_temp(_item) -> void: pass
func end_temp() -> void: pass
func squash_temp(_k) -> void: pass
func set_hands_busy(_busy) -> void: pass
func update(_delta) -> void: pass
func held(_side) -> String: return ""
func item_node(_id) -> Node3D: return null
static func grip_of(_id: String) -> String: return "hold"
