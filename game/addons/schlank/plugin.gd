@tool
extends EditorPlugin
var _slim := preload("res://addons/schlank/schlank.gd").new()

func _enter_tree() -> void:
	add_export_plugin(_slim)


func _exit_tree() -> void:
	remove_export_plugin(_slim)
