@tool
extends EditorExportPlugin
## Lässt beim Export weg, was das Spiel nicht lädt: Von den Modellpaketen (vor allem BloxBits, 18 MB) kommt nur ein kleiner Teil vor.
## Nötig ist ein Modell, wenn sein Name in einem Skript steht ("farm/basket", K + "apple.glb"), dazu alles, was es selbst braucht (Texturen).
## Der Ersatz in Items.pick("farm/basket", H + "kalathi.glb") fällt weg, wenn es das BloxBits-Modell gibt und er sonst nirgends steht.
## Neue Modelle müssen nirgends eingetragen werden. Nur Namen, die erst im Spiel zusammengesetzt werden, würde das hier nicht finden:
## Ordner mit solchen Namen (Kartenbilder, Klänge, Puzzle, assets/kitchen) gehen immer ganz mit.

const FOLDERS := ["bloxbits", "extra", "furniture", "house", "kaykit", "kenney", "kfurn", "nature", "restaurant"]
const A := "res://assets/"

var _need := {}
var _left := 0
var _bytes := 0


func _get_name() -> String:
	return "Schlank"


func _supports_platform(_platform: EditorExportPlatform) -> bool:
	return true


## Web: web_shader.js kommt in den Kopf der Seite, vor das Spiel
func _get_export_options_overrides(platform: EditorExportPlatform) -> Dictionary:
	if not platform is EditorExportPlatformWeb:
		return {}
	return {"html/head_include": "<script>\n" + FileAccess.get_file_as_string("res://addons/schlank/web_shader.js") + "</script>"}


func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	_need = needed()
	_left = 0
	_bytes = 0


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if _need.is_empty() or not path.begins_with(A) or not path.get_slice("/", 3) in FOLDERS or _need.has(path):
		return
	_left += 1
	_bytes += FileAccess.get_file_as_bytes(path).size()
	skip()


func _export_end() -> void:
	print("Schlank: %d ungenutzte Dateien weggelassen (%.1f MB)" % [_left, _bytes / 1048576.0])


## Alle Dateien aus FOLDERS, die gebraucht werden
static func needed() -> Dictionary:
	var words := {}       # jedes Wort aus einem Text in Anführungszeichen
	var paths := {}       # "farm/basket"
	var text := ""
	for f in _files("res://scripts", ["gd"]) + _files("res://scenes", ["tscn"]):
		text += FileAccess.get_file_as_string(f) + "\n"
	var pick := RegEx.create_from_string("pick\\(\\s*\"([^\"]+)\",\\s*[A-Z]+ \\+ \"([^\"]+)\"\\)")
	var spare := {}
	for m in pick.search_all(text):
		if FileAccess.file_exists(A + "bloxbits/" + m.get_string(1) + ".scn"):
			spare[m.get_string()] = m.get_string(1)
	for s in spare:
		text = text.replace(s, "pick(\"%s\")" % spare[s])
	for m in RegEx.create_from_string("\"([^\"\\n]*)\"").search_all(text):
		var s := m.get_string(1)
		paths[s.trim_prefix(A + "bloxbits/").get_basename()] = true   # mit und ohne Endung: "rpg/key_common.scn"
		paths[s.get_file().get_basename()] = true
		if s.ends_with("/"):
			words[s] = true
	var need := {}
	for folder in FOLDERS:
		for f in _files(A + folder, []):
			var name: String = f.get_file().get_basename()
			if folder == "bloxbits":
				var pack: String = f.get_base_dir().get_file()
				if paths.has(pack + "/" + name) or (words.has(pack + "/") and paths.has(name)):
					_add(f, need)
			elif paths.has(name) and f.get_extension() != "import":
				_add(f, need)
	return need


static func _add(path: String, need: Dictionary) -> void:
	if need.has(path):
		return
	need[path] = true
	for d in ResourceLoader.get_dependencies(path):
		var at := d.get_slice("::", d.get_slice_count("::") - 1) if "::" in d else d
		if at.begins_with("uid://"):
			at = ResourceUID.get_id_path(ResourceUID.text_to_id(at))
		if at.begins_with("res://"):
			_add(at, need)


static func _files(dir: String, only: Array) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if (only.is_empty() or f.get_extension() in only) and f.get_extension() not in ["import", "uid"]:
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out += _files(dir + "/" + d, only)
	return out
