extends Node
## Nur für Entwicklung (Export „WebDev“): das Spiel läuft unsichtbar in einem Chromium ohne Fenster, und die Prüfskripte
## schicken kleine GDScript-Stücke hinein (Kamera setzen, Zustand herstellen), siehe tools/shot.cjs.
## window.gd(quelltext) führt `func run(k, root)` aus; das Ergebnis steht danach in window.gdOut.

var k: Node
var _cb: JavaScriptObject


func _ready() -> void:
	if str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('empty')||''", true)) == "":
		k = load("res://scenes/kitchen.tscn").instantiate()
		add_child(k)
	_cb = JavaScriptBridge.create_callback(_run)
	JavaScriptBridge.get_interface("window").gd = _cb
	JavaScriptBridge.eval("window.gdReady = 1", true)


func _run(args: Array) -> void:
	var s := GDScript.new()
	s.source_code = "extends RefCounted\n" + str(args[0])
	var out := ""
	if s.reload() != OK:
		out = "ERROR: Skript lässt sich nicht übersetzen"
	else:
		var o: RefCounted = s.new()
		out = str(await o.run(k, get_tree().root))
	JavaScriptBridge.get_interface("window").gdOut = out
