// Schaum aus vielen Kugeln in einem Mesh: jede wächst und vergeht für sich.
// UV.xy, UV2.x = Mitte der Kugel, UV2.y = wann sie dran ist (0 zuerst da und zuletzt weg)
shader_type spatial;
uniform float grow = 0.0;
uniform float sag = 0.0;          // rutscht beim Abspülen nach unten
uniform float clock = 0.0;
uniform float knead = 0.0;        // wird durchgeknetet
uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	vec3 c = vec3(UV, UV2.x);
	float s = smoothstep(0.0, 1.0, grow * 1.7 - UV2.y * 0.7);
	s *= 1.0 + 0.05 * sin(clock * 2.4 + UV2.y * 37.0);
	vec3 move = vec3(sin(clock * 15.0 + UV2.y * 9.0), sin(clock * 12.0 + UV2.y * 21.0), cos(clock * 15.0 + UV2.y * 5.0)) * 0.014 * knead;
	VERTEX = c + (VERTEX - c) * s + move - vec3(0.0, sag * (0.05 + 0.09 * fract(UV2.y * 7.3)), 0.0);
}

void fragment() {
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = mix(vec3(0.72, 0.83, 0.95), vec3(0.97), smoothstep(0.1, 0.75, up)) * tint;
	ROUGHNESS = 0.55;
	SPECULAR = 0.25;
	EMISSION = ALBEDO * (0.10 + 0.10 * rim);
}
