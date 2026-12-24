// Essen in der Pfanne (kitchen_fx/herd.gd): wird mit cook = 0 … 1 langsam gar.
// COLOR = fertige Farbe, CUSTOM0.rgb = rohe Farbe, CUSTOM0.a = Nummer des Stücks (0 … 1: jedes bräunt und zittert etwas anders),
// CUSTOM1.xyz = roher Ort (der Käse schmilzt aus der eckigen Scheibe heraus), CUSTOM1.w = 1: kommt erst spät (Grillstreifen).
shader_type spatial;
render_mode cull_back;

uniform float cook : hint_range(0.0, 1.0) = 0.0;
uniform float melt : hint_range(0.0, 1.0) = 1.0;
uniform float uneven = 0.25;
uniform float shake = 0.0;     // Zittern im heißen Öl (Meter)
uniform float hop = 0.0;       // Hüpfer (Meter)
uniform float gloss = 0.0;
varying vec3 v_col;

vec3 lin(vec3 c) {
	return OUTPUT_IS_SRGB ? c : mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	float id = CUSTOM0.a;
	float c = clamp(cook * (1.0 + uneven) - uneven * fract(id * 7.31), 0.0, 1.0);
	c = mix(c, smoothstep(0.45, 1.0, c), CUSTOM1.w);
	v_col = mix(lin(CUSTOM0.rgb), lin(COLOR.rgb), c);
	VERTEX = mix(CUSTOM1.xyz, VERTEX, melt);
	float a = id * 61.0;
	VERTEX.y += shake * (0.5 + 0.5 * sin(TIME * (17.0 + 9.0 * fract(id * 3.7)) + a)) + hop * (0.45 + 0.55 * fract(id * 5.3));
	VERTEX.x += shake * 0.5 * sin(TIME * 13.0 + a * 1.7);
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = mix(0.7, 0.35, gloss);
	SPECULAR = 0.35;
}
