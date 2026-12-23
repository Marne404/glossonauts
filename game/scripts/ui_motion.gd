extends RefCounted
## Eine ruhige Bewegung für alle Fenster und Karten: kommt von der Seite, von der es kommt, weich herein und geht ebenso.
## Bewegt nur das Aussehen (offset_transform, modulate): Lage und Größe des Controls und damit Anker, Container und
## Klickflächen bleiben unberührt. Mitten in der Bewegung umkehren geht jederzeit: es läuft vom jetzigen Stand weiter.

const IN := 0.36
const OUT := 0.2


## Zeigen. from: woher (Pixel), wait: erst nach so vielen Sekunden, small: Größe am Anfang.
static func arrive(c: Control, from := Vector2(0, 26), wait := 0.0, small := 0.96, turn := 0.0) -> Tween:
	var fresh := not c.visible or c.modulate.a < 0.02 or not c.has_meta("motion")
	stop(c)
	c.visible = true
	c.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
	c.offset_transform_enabled = true
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	if fresh:
		c.modulate.a = 0.0
		c.offset_transform_position = from
		c.offset_transform_scale = Vector2.ONE * small
		c.offset_transform_rotation = turn
	var tw := c.create_tween().set_parallel()
	c.set_meta("motion", tw)
	tw.tween_property(c, "modulate:a", 1.0, IN * 0.5).set_delay(wait)
	tw.tween_property(c, "offset_transform_position", Vector2.ZERO, IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(wait)
	tw.tween_property(c, "offset_transform_scale", Vector2.ONE, IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(wait)
	tw.tween_property(c, "offset_transform_rotation", 0.0, IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(wait)
	return tw


## Verstecken: nimmt sofort keine Klicks mehr an, ist nach OUT unsichtbar; dann wird done gerufen.
static func leave(c: Control, to := Vector2(0, 18), done := Callable(), wait := 0.0) -> Tween:
	stop(c)
	c.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	c.offset_transform_enabled = true
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	var tw := c.create_tween().set_parallel()
	c.set_meta("motion", tw)
	tw.tween_property(c, "modulate:a", 0.0, OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN).set_delay(wait)
	tw.tween_property(c, "offset_transform_position", to, OUT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(wait)
	tw.tween_property(c, "offset_transform_scale", Vector2.ONE * 0.97, OUT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(wait)
	tw.chain().tween_callback(func(): c.visible = false)
	if done.is_valid():
		tw.tween_callback(done)
	return tw


## Weiches Ein- und Ausblenden (Abdunkeln hinter einem Fenster)
static func fade(c: CanvasItem, to: float, seconds := 0.24) -> Tween:
	stop(c)
	var tw := c.create_tween()
	c.set_meta("motion", tw)
	tw.tween_property(c, "modulate:a", to, seconds).set_trans(Tween.TRANS_SINE)
	return tw


## Laufende Bewegung anhalten (bleibt, wo sie ist)
static func stop(c: CanvasItem) -> void:
	if c.has_meta("motion"):
		var tw: Tween = c.get_meta("motion")
		if tw != null and tw.is_valid():
			tw.kill()
