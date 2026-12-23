// Haare (scout_hair.gd): wie scout.gdshader; COLOR.r = Helligkeit der einzelnen Strähne (0.5 = unverändert), wet = nass und glänzend.
shader_type spatial;
render_mode cull_back;

uniform vec3 color : source_color = vec3(0.5);
uniform float shade = 1.0;
uniform float wet = 0.0;
uniform bool per_lock = false;

void fragment() {
	vec3 c = color * shade * (per_lock ? 0.7 + 0.6 * COLOR.r : 1.0);
	ALBEDO = c;
	ROUGHNESS = mix(0.75, 0.25, wet);
	SPECULAR = mix(0.3, 0.6, wet);
	EMISSION = c * 0.08;
}
