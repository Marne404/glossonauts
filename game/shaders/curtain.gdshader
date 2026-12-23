shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Vorhänge am Gartenfenster (house_window.gd): hängen in Falten, bei offenem Fenster bläht der Wind sie in den Raum.
// UV.x = außen → innen, UV.y = oben → unten, COLOR.r = linke (0) oder rechte (1) Bahn; −z zeigt in den Raum.
uniform float wind = 0.0;
uniform vec4 cloth : source_color = vec4(0.97, 0.95, 0.9, 1.0);
uniform vec4 band : source_color = vec4(0.25, 0.52, 0.78, 1.0);
varying vec3 v_n;

void vertex() {
	float s = COLOR.r * 2.0 - 1.0;
	float u = UV.x;
	float v = UV.y;
	float t = TIME;
	float ph = u * 28.3;
	float deep = 0.022 + 0.016 * v;
	float big = wind * (0.36 + 0.09 * sin(t * 1.7 + s * 0.8) + 0.05 * sin(t * 2.9 + s * 2.0));
	float bow = v * v * (1.0 - 0.25 * v);
	float wave = wind * v * 0.035 * sin(t * 5.0 - v * 6.5 + u * 2.6 + s);
	VERTEX.z += sin(ph) * deep - big * bow + wave + 0.006 * v * sin(t * 0.9 + s);
	VERTEX.y += big * bow * 0.42;
	VERTEX.x -= s * u * v * wind * (0.05 + 0.05 * sin(t * 1.3 + s));
	// Steigung der Fläche z(x, y)
	float dx = cos(ph) * 28.3 * deep / (-s * 0.42);
	float dy = big * v * 0.95 + wind * 0.12 * cos(t * 5.0 - v * 6.5 + u * 2.6 + s);
	v_n = (MODELVIEW_MATRIX * vec4(normalize(vec3(dx * 0.45, dy, -1.0)), 0.0)).xyz;
}

void fragment() {
	float b = smoothstep(0.852, 0.858, UV.y) - smoothstep(0.892, 0.898, UV.y) + smoothstep(0.912, 0.918, UV.y) - smoothstep(0.932, 0.938, UV.y);
	ALBEDO = mix(cloth.rgb, band.rgb, clamp(b, 0.0, 1.0));
	vec3 n = normalize(v_n);
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	EMISSION = ALBEDO * 0.1;
}
