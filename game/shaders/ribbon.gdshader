shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Weiche Bänder entlang einer Kurve (Luftzug, warme Luft): NORMAL = Richtung der Kurve, UV.x = Weg 0..1, UV.y = quer,
// COLOR.r = Verzögerung. Das Band dreht sich immer zur Kamera und zieht als kurzes, überall weiches Stück die Kurve entlang.
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.5);
uniform float clock = 0.0;
uniform float amount = 0.0;
uniform float width = 0.06;
uniform float piece = 0.35;

varying float near;

void vertex() {
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	near = smoothstep(0.5, 1.7, length(p));
	vec3 side = cross(along, normalize(p));
	p += side / max(length(side), 0.25) * (UV.y - 0.5) * width;
	POSITION = PROJECTION_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float run = clock - COLOR.r;
	float head = fract(run) * (1.0 + piece);
	float x = (head - UV.x) / piece;
	float a = smoothstep(0.0, 0.42, x) * (1.0 - smoothstep(0.42, 1.0, x)) * step(0.0, run);
	float q = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * amount * near * a * q * q * (3.0 - 2.0 * q);
}
