// Bettdecke im Schlafzimmer (missions/bedroom_sleepy.gd): ein Gitter, das sich im Vertex-Shader über Bett und Figur legt.
// UV.x = Weg quer über das Bett (−1 … 1, die Enden hängen an den Seiten herunter), UV.y = 0 am Fußende … 1 oberer Saum.
// Alle Orte in Raumkoordinaten des Schlafzimmers.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 color : source_color = vec3(0.47, 0.73, 0.9);
uniform vec3 band_color : source_color = vec3(0.8, 0.93, 0.96);
// Mitte, halbe Breite, Fußende, Höhe der Matratze, Überhang an den Seiten
uniform float mid = -0.9;
uniform float half_w = 1.245;
uniform float foot = 1.5;
uniform float top = 0.422;
uniform float hang = 0.3;
// oberer Saum: zugedeckt / auf ihrer Seite zurückgeschlagen
uniform float hem = 2.92;
uniform float hem_back = 1.93;
uniform float fold = 0.0;     // 1 = auf ihrer Seite ganz zurückgeschlagen
uniform float body = 0.0;     // 1 = es liegt jemand darunter
uniform float breath = 0.0;
uniform float moon = 0.0;

varying float v_band;
varying vec2 v_xz;

// Weg a über eine Kante (Rundung r) bei h: x = wie weit, y = wie tief
vec2 edge(float a, float h) {
	const float r = 0.07;
	float t = a - (h - r);
	if (t <= 0.0) return vec2(a, 0.0);
	float arc = r * 1.5708;
	if (t < arc) return vec2(h - r + r * sin(t / r), r * (1.0 - cos(t / r)));
	return vec2(h, r + t - arc);
}

float bump(vec2 p, vec2 at, vec2 w, float up) {
	vec2 d = (p - at) / w;
	return up * exp(-pow(dot(d, d), 1.7));
}

// So hoch liegt die Decke über der Matratze, wo die Figur ist (Füße, Knie, Hüfte, Bauch und Brust)
float over(vec2 p) {
	float a = bump(p, vec2(-0.29, 2.17), vec2(0.31, 0.25), 0.40);
	float b = bump(p, vec2(-0.36, 2.4), vec2(0.23, 0.27), 0.52);
	float c = bump(p, vec2(-0.27, 2.45), vec2(0.3, 0.32), 0.33);
	float d = bump(p, vec2(-0.29, 2.84), vec2(0.37, 0.4), 0.5 + breath);
	a *= a; b *= b; c *= c; d *= d;
	return sqrt(sqrt(a * a + b * b + c * c + d * d));
}

vec3 place(vec2 uv, out float band) {
	float s = uv.x * (half_w + hang - 0.04);
	vec2 e = edge(abs(s), half_w);
	float x = mid + sign(s) * e.x;
	// der Saum: auf ihrer Seite zurückgeschlagen, zur anderen hin läuft er schräg aus
	float side = smoothstep(-1.35, -0.75, x);
	float back = fold * side;
	float end = mix(hem, hem_back, back);
	float len = hang - 0.04 + end - foot;
	float q = uv.y * len;
	vec2 f = edge(len - q, end - foot);
	float z = end - f.x;
	float drop = max(e.y, f.y);
	float to_hem = len - q;
	// umgeschlagener Rand, vorn abgerundet
	band = smoothstep(0.27, 0.235, to_hem * mix(1.0, 1.6, back));
	float lie = 1.0 - smoothstep(0.0, 0.08, drop);
	float y = top - drop + 0.035 * band * lie - 0.085 * lie * pow(1.0 - smoothstep(0.0, 0.05, to_hem), 2.0);
	// zusammengeschoben wirft sie dicke Falten
	y += lie * back * (0.075 + 0.04 * sin(q * 38.0 + x * 3.0) + 0.02 * sin(x * 9.0 + q * 11.0)) * smoothstep(0.0, 0.2, z - foot);
	// glatt gezogen nur ganz leichte Wellen
	y += lie * (1.0 - back) * 0.006 * (sin(x * 7.0 + z * 3.0) + sin(z * 9.0 - x * 4.0));
	y += lie * body * over(vec2(x, z));
	// die Seiten fallen nicht wie ein Brett
	x += sign(s) * smoothstep(0.05, 0.25, e.y) * 0.014 * sin(z * 14.0);
	return vec3(x, y, z);
}

void vertex() {
	float b;
	float skip;
	vec3 p = place(UV, b);
	vec3 du = place(UV + vec2(0.006, 0.0), skip) - place(UV - vec2(0.006, 0.0), skip);
	vec3 dv = place(UV + vec2(0.0, 0.006), skip) - place(UV - vec2(0.0, 0.006), skip);
	VERTEX = p;
	NORMAL = normalize(cross(dv, du));
	v_band = b;
	v_xz = p.xz;
}

void fragment() {
	vec3 c = mix(color, band_color, smoothstep(0.35, 0.65, v_band));
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	EMISSION = c * (0.05 + 0.10 * moon) * mix(vec3(1.0), vec3(0.6, 0.78, 1.25), moon);
}
