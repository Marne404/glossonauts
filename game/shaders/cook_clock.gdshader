// Uhr über der Pfanne (kitchen_fx/garuhr.gd): der Ring füllt sich; ist es fertig, wird sie grün und zeigt ein Häkchen. Immer gleich groß im Bild.
shader_type spatial;
render_mode unshaded, depth_test_disabled, shadows_disabled, cull_disabled, fog_disabled;

uniform vec4 ink : source_color = vec4(0.13, 0.19, 0.12, 1.0);
uniform vec4 cream : source_color = vec4(1.0, 0.98, 0.94, 1.0);
uniform vec4 sun : source_color = vec4(0.95, 0.76, 0.19, 1.0);
uniform vec4 leaf : source_color = vec4(0.36, 0.66, 0.26, 1.0);
uniform float size = 0.15;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float ready : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	vec4 at = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float s = -at.z * size;
	MODELVIEW_MATRIX = mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), at);
}

float line(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -1.0);
	float r = length(p);
	float w = max(fwidth(p.x), 0.001) * 1.2;
	vec3 col = mix(ink.rgb, leaf.rgb, ready);
	float band = smoothstep(0.17 + w, 0.17 - w, abs(r - 0.69));
	float a = fract(atan(p.x, p.y) / TAU + 1.0);
	float fw = w / max(r * TAU, 0.1);
	float full = smoothstep(progress + fw, progress - fw, a) * step(0.001, progress);
	vec2 tip = vec2(sin(progress * TAU), cos(progress * TAU)) * 0.69;
	full = max(full, smoothstep(0.17 + w, 0.17 - w, min(length(p - tip), length(p - vec2(0.0, 0.69)))) * step(0.02, progress));
	vec3 ring = mix(mix(ink.rgb, cream.rgb, 0.16), sun.rgb, full);
	col = mix(col, ring, band * (1.0 - ready));
	float tick = min(line(p, vec2(-0.4, 0.02), vec2(-0.1, -0.3)), line(p, vec2(-0.1, -0.3), vec2(0.42, 0.34)));
	col = mix(col, cream.rgb, smoothstep(0.12 + w, 0.12 - w, tick) * ready);
	col = mix(col, cream.rgb, smoothstep(0.88 - w, 0.88 + w, r) * ready);
	ALBEDO = col;
	ALPHA = smoothstep(0.98, 0.98 - 2.0 * w, r);
}
