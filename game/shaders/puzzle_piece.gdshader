shader_type spatial;
// Ein Puzzleteil: Foto oben, Pappe an Seiten und Rückseite. Aufbau der Punkte: puzzle_board.gd (_piece_mesh).
render_mode specular_disabled;

uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_disable;
// Fugen links, rechts, oben, unten: 0 offen, 1 ganz zu
uniform vec4 join = vec4(0.0);
// Rand in dieser Farbe (gewählt, unter dem Zeiger, von anderen gehalten)
uniform vec4 rim : source_color = vec4(1.0, 1.0, 1.0, 0.0);
// Glanz: einmal über das Teil, einmal über das ganze Bild (1 bzw. −1 = keiner)
uniform float glint = 1.0;
uniform float sweep = -1.0;

varying float shut;
varying vec2 here;

void vertex() {
	shut = UV2.x > 1.5 ? 0.0 : dot(COLOR, join);
	here = VERTEX.xz;
	VERTEX.y += UV2.y * shut;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, UV2.x > 1.5 ? NORMAL.y : 1.0, 0.0), shut));
}

float band(float x, float at, float width) {
	float d = (x - at) / width;
	return exp(-d * d);
}

void fragment() {
	vec3 col;
	float own;
	if (UV2.x > 1.001) {
		// Pappe: Schnittkante hell, Rückseite graublau
		col = mix(vec3(0.60, 0.50, 0.37), vec3(0.36, 0.45, 0.50), step(0.5, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y)));
		own = 0.35;
	} else {
		col = texture(photo, UV).rgb;
		// Rand: ganz außen etwas dunkler, solange die Fuge offen ist
		float edge = smoothstep(0.75, 1.0, UV2.x) * (1.0 - shut);
		col *= 1.0 - 0.28 * edge;
		own = 0.7;
		float g = band(here.x + here.y * 0.6, mix(-0.14, 0.14, glint), 0.022) * sin(clamp(glint, 0.0, 1.0) * PI) * 0.42;
		g += band(UV.x + UV.y * 0.45, mix(-0.25, 1.7, sweep), 0.13) * step(0.0, sweep) * 0.34;
		col = mix(col, vec3(1.0, 0.97, 0.86), g);
		float r = smoothstep(0.1, 0.75, UV2.x) * rim.a * (1.0 - 0.6 * shut);
		col = mix(col, rim.rgb, r);
		own = mix(own, 0.85, r);
	}
	// halb aus sich selbst: bleibt auch bei gelöschtem Licht gut zu erkennen
	ALBEDO = col * (1.0 - own) * 1.3;
	EMISSION = col * own;
	ROUGHNESS = 0.8;
}
