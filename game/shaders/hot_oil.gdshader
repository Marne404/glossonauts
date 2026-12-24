// Öl in der Pfanne (kitchen_fx/herd.gd): kalt ein ruhiger Spiegel, heiß schimmert es und wirft kleine Bläschen, die wachsen und platzen.
shader_type spatial;
render_mode cull_back;

uniform vec3 color : source_color = vec3(1.0, 0.76, 0.1);
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float busy : hint_range(0.0, 1.0) = 0.0;   // liegt etwas darin, sprudelt es viel mehr
varying vec3 v_x;
varying vec3 v_z;

void vertex() {
	v_x = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_z = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

vec3 rnd(vec2 p) {
	return fract(sin(vec3(dot(p, vec2(12.7, 31.1)), dot(p, vec2(26.9, 18.3)), dot(p, vec2(41.9, 28.9)))) * 4375.85);
}

// x = Haut des Bläschens, y = Glanzpunkt
vec2 bubbles(vec2 p, float cells, float seed, float amount) {
	vec2 g = p * cells;
	vec2 cell = floor(g);
	vec3 r = rnd(cell + seed);
	float t = TIME * (0.7 + 0.8 * r.y) + r.x * 9.0;
	vec3 q = rnd(cell + seed + floor(t) * 3.7);
	t = fract(t);
	float on = step(1.0 - amount, q.z);
	float size = 0.4 * sqrt(t) * (0.6 + 0.4 * r.z);
	vec2 d = fract(g) - 0.5 - (q.xy - 0.5) * 0.18;
	float l = length(d);
	float alive = on * (1.0 - smoothstep(0.93, 1.0, t));
	float skin = smoothstep(size + 0.05, size, l) * mix(0.35, 1.0, smoothstep(size * 0.45, size * 0.95, l));
	float spot = smoothstep(0.12, 0.05, length(d - vec2(-0.32, -0.36) * size)) * smoothstep(0.12, 0.22, size);
	return vec2(skin, spot) * alive;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = TIME;
	vec2 n = vec2(sin(p.x * 9.0 + t * 2.3) + sin(p.y * 13.0 - t * 3.1 + p.x * 5.0), sin(p.y * 8.0 + t * 1.9) + cos(p.x * 12.0 + t * 2.7)) * 0.09 * heat;
	n += p * 0.3 * smoothstep(0.86, 1.0, r);
	NORMAL = normalize(cross(v_z, v_x) + v_x * n.x + v_z * n.y);
	float amount = heat * mix(0.16, 0.85, busy) * smoothstep(0.0, 0.5, r + 0.25 * busy);
	vec2 b = max(bubbles(p, 8.0, 3.0, amount), bubbles(p + 0.37, 13.0, 17.0, amount));
	ALBEDO = mix(color, vec3(1.0, 0.93, 0.66), clamp(b.x * 0.6 + b.y, 0.0, 1.0));
	EMISSION = color * 0.42 + vec3(1.0, 0.9, 0.6) * b.y * 0.3;
	ROUGHNESS = mix(0.06, 0.2, b.x);
	SPECULAR = 0.75;
	ALPHA = (0.78 + 0.1 * smoothstep(0.8, 1.0, r) + 0.12 * b.x) * (1.0 - smoothstep(0.985, 1.0, r));
}
