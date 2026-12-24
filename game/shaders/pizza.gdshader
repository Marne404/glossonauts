// Die Pizza im Ofen: ein Mesh, das roh und gebacken zugleich kennt (kitchen_fx/ofen_pizza.gd). bake schiebt es dazwischen:
// Der Rand geht auf und bräunt, der Käse zerläuft über die Soße, die Salami wölbt sich. simmer lässt den Käse Blasen werfen.
shader_type spatial;
render_mode cull_back;

uniform float bake = 0.0;
uniform float simmer = 0.0;
uniform float glow = 0.0;      // Schein des Ofens auf der Pizza (sonst sieht man hinter der Scheibe nichts)

varying vec3 tone;
varying float wet;

vec3 linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	// CUSTOM0: Weg bis zur gebackenen Lage, w = ab wann · CUSTOM1: gebackene Farbe, a = Glanz
	// CUSTOM2: gebackene Normale, w = Blase (0 = keine, sonst ihr Takt)
	float b = smoothstep(CUSTOM0.w, CUSTOM0.w + 0.5, bake);
	if (CUSTOM2.w > 0.0) {
		// wölbt sich langsam auf, sinkt schnell zusammen, dann eine Pause
		float t = fract(TIME * (0.45 + 0.25 * fract(CUSTOM2.w * 7.3)) + CUSTOM2.w * 5.0);
		float up = smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.46, 0.6, t));
		VERTEX += CUSTOM0.xyz * up * simmer * smoothstep(0.35, 0.6, bake);
	} else {
		VERTEX += CUSTOM0.xyz * b;
	}
	NORMAL = normalize(mix(NORMAL, CUSTOM2.xyz, b));
	tone = mix(COLOR.rgb, CUSTOM1.rgb, b);
	if (!OUTPUT_IS_SRGB) {
		tone = linear(tone);
	}
	wet = CUSTOM1.a * b;
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = mix(0.7, 0.32, wet);
	SPECULAR = mix(0.35, 0.5, wet);
	EMISSION = tone * glow;
}
