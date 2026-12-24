// Seifenblase: fast unsichtbar in der Mitte, schillernder Rand, ein Lichtfleck.
shader_type spatial;
render_mode unshaded, shadows_disabled;

void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = smoothstep(0.35, 1.0, f);
	vec3 rainbow = 0.72 + 0.28 * cos(6.28 * (f * 1.1 + NORMAL.y * 0.35 + vec3(0.0, 0.33, 0.67)));
	float spot = smoothstep(0.90, 0.95, dot(NORMAL, normalize(vec3(-0.45, 0.55, 0.7))));
	ALBEDO = mix(rainbow, vec3(1.0), spot);
	ALPHA = clamp(0.20 + 0.78 * edge + spot, 0.0, 0.97);
}
