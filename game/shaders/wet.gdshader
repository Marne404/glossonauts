// Nass: liegt als zweite Schicht (material_overlay) genau auf der Form des Dings, von der Kirsche bis zur Melone.
// flow = Wasser läuft vom Strahl aus darüber und teilt sich, wet = nasser Glanz und Tropfen, die langsam trocknen.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, skip_vertex_transform;

uniform float wet = 1.0;
uniform float flow = 0.0;
// Strahl: Ort (x, z) und Höhe, auf der er auftrifft; reach = so weit ist das Wasser schon hinuntergelaufen
uniform vec2 axis = vec2(0.0);
uniform float top = 0.0;
uniform float reach = 0.0;
uniform float time = 0.0;
// Mitte und halbe Größe des Dings (Meter)
uniform vec3 mid = vec3(0.0, 0.05, 0.0);
uniform vec3 half_size = vec3(0.05);
// so viel größer (kleiner) wird das Ding gerade gezeigt (holding.gd, vs): die Tropfen bleiben an ihrem Platz
uniform float shown = 1.0;

varying vec3 wp;
varying vec3 lp;
varying vec3 ln;
varying vec3 r0;
varying vec3 r1;
varying vec3 r2;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = VERTEX * s / shown;
	ln = NORMAL;
	r0 = MODEL_MATRIX[0].xyz / s;
	r1 = MODEL_MATRIX[1].xyz / s;
	r2 = MODEL_MATRIX[2].xyz / s;
	// ein Hauch näher zum Auge (auf dem Bild dieselbe Stelle): kein Flimmern mit dem Ding darunter
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz * 0.997;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (r0 * NORMAL.x + r1 * NORMAL.y + r2 * NORMAL.z));
}

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1130, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash3(vec3(i, 7.0));
	float b = hash3(vec3(i + vec2(1.0, 0.0), 7.0));
	float c = hash3(vec3(i + vec2(0.0, 1.0), 7.0));
	float d = hash3(vec3(i + vec2(1.0, 1.0), 7.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void over(inout vec3 col, inout float a, vec3 c, float k) {
	float o = k + a * (1.0 - k);
	col = (c * k + col * a * (1.0 - k)) / max(o, 0.001);
	a = o;
}

void fragment() {
	// runder Glanz auch auf kantigen Formen; Langes und Krummes behält seine eigenen Flächen
	float slim = min(half_size.x, min(half_size.y, half_size.z)) / max(half_size.x, max(half_size.y, half_size.z));
	vec3 round_n = normalize((lp - mid) / (half_size * half_size));
	vec3 sn = normalize(mix(normalize(ln), round_n, 0.6 * smoothstep(0.35, 0.75, slim)));
	vec3 n = normalize(r0 * sn.x + r1 * sn.y + r2 * sn.z);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 h = normalize(v + normalize(vec3(-0.35, 0.8, 0.45)));
	vec3 col = vec3(0.0);
	float a = 0.0;

	// nass: etwas satter, heller Rand, ein Fensterglanz
	over(col, a, vec3(0.03, 0.02, 0.05), 0.14 * wet);
	over(col, a, vec3(0.80, 0.93, 1.0), pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.6) * 0.55 * wet);
	float nh = max(dot(n, h), 0.0);
	over(col, a, vec3(1.0), (smoothstep(0.972, 0.992, nh) * 0.62 + pow(nh, 14.0) * 0.16) * min(wet * 1.6, 1.0));

	// Tropfen, die hängen bleiben: in jeder Zelle höchstens einer, die kleinen trocknen zuerst
	vec3 q = lp / 0.0125;
	vec3 id = floor(q);
	float h1 = hash3(id + 3.0);
	float r = (0.14 + 0.26 * hash3(id + 11.0)) * smoothstep(0.3, 0.75, wet);
	vec3 c = vec3(0.5) + (vec3(hash3(id + 17.0), hash3(id + 23.0), hash3(id + 29.0)) - 0.5) * 0.2;
	vec3 d = fract(q) - c;
	float dl = length(d);
	if (h1 < 0.55 && r > 0.03) {
		float m = smoothstep(r, r * 0.8, dl);
		vec3 bn = normalize(sn * 0.8 + d / r);
		bn = normalize(r0 * bn.x + r1 * bn.y + r2 * bn.z);
		float lit = dot(bn, normalize(vec3(-0.35, 0.8, 0.45)));
		over(col, a, mix(vec3(0.86, 0.95, 1.0), vec3(0.06, 0.05, 0.12), smoothstep(-0.2, 0.55, lit)), 0.34 * m);
		over(col, a, vec3(1.0), smoothstep(0.93, 0.97, dot(bn, h)) * m * 0.95);
	}

	// fließendes Wasser: vom Strahl aus nach allen Seiten hinunter, in Strähnen
	if (flow > 0.01) {
		vec2 o = wp.xz - axis;
		float od = length(o);
		float down = top - wp.y;
		float wide = 0.02 + max(down, 0.0) * 1.05;
		float cover = smoothstep(wide + 0.022, wide - 0.004, od) * smoothstep(reach + 0.02, reach - 0.01, down + od * 0.3);
		float turn = atan(o.x, o.y);
		float run = (down + od) * 16.0 - time * 7.0;
		float s1 = noise2(vec2(turn * 4.6 + sin(run * 0.35) * 0.4, run * 0.4));
		float s2 = noise2(vec2(turn * 10.0 + 5.0, run));
		float s = smoothstep(0.32, 0.78, s1 * 0.65 + s2 * 0.35);
		float hit = smoothstep(0.03, 0.008, od) * step(down, 0.05);
		float k = cover * flow * smoothstep(-0.9, -0.1, n.y);
		over(col, a, vec3(0.62, 0.84, 1.0), k * (0.1 + 0.34 * s));
		over(col, a, vec3(0.97, 0.99, 1.0), k * max(smoothstep(0.78, 1.0, s) * 0.6, hit * 0.5));
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
