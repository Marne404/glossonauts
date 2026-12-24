shader_type spatial;
render_mode cull_disabled;
// Bettzeug beim Bettenmachen (missions/bedroom_makebed.gd), in den Maßen des Bettmodells (Matratze ±1.5, oben 0.5, Kopf bei −z).
// mode 0: Decke (zusammengelegt → entfaltet sich in der Luft → sinkt auf die Matratze → glatt), 1: zerwühltes Laken, 2: nackte Matratze.
// UV2 = Stoffmaß: x quer (±1.9, ab ±1.5 hängt er herunter), y längs. Decke: y < 0 ist der umgeschlagene Rand.
// Am Ende (t groß, mess = 0) liegt der Stoff genau auf der Oberfläche des Modells: danach wird unsichtbar getauscht.
uniform int mode = 0;
uniform sampler2D palette : source_color, filter_linear_mipmap;
uniform vec3 lining : source_color = vec3(0.8, 0.93, 0.96);   // helles Futter, auch am umgeschlagenen Rand
uniform float t = 0.0;          // Sekunden seit dem Entfalten
uniform float tug = 0.0;        // die Figur zieht an der Kante
uniform vec2 mess = vec2(1.0);  // zerwühlt: x = Fläche, y = Kopfende

const float RR = 0.05;
const float FOLD_Z = -0.3;
varying vec3 v_local;
varying float v_deep;          // Faltentäler etwas dunkler, sonst sieht man sie im weichen Licht kaum

vec3 rounded(vec3 q, vec3 lo, vec3 hi, out vec3 n) {
	vec3 c = clamp(q, lo + RR, hi - RR);
	vec3 d = q - c;
	float l = length(d);
	n = l > 1e-5 ? d / l : vec3(0.0, 1.0, 0.0);
	return c + n * RR;
}

// Stoffpunkt auf dem Kasten: jenseits der Kante hängt er herunter. w = halbe Breite, top = Höhe, z0/z1 = Kopf- und Fußende
vec3 drape(vec2 f, float w, float top, float z0, float z1, out vec3 n) {
	float da = max(abs(f.x) - 1.5, 0.0);
	float db = max(max(f.y - z1, z0 - f.y), 0.0);
	vec3 q = vec3(clamp(f.x, -1.5, 1.5) / 1.5 * w, top - max(da, db), clamp(f.y, z0, z1));
	return rounded(q, vec3(-w, -2.0, z0), vec3(w, top, z1), n);
}

float ridge(float x) { return pow(0.5 + 0.5 * cos(2.0 * x), 2.2); }

float creases(vec2 p) {
	float w = 0.35 * sin(p.x * 1.7 + p.y * 1.1);
	return ridge(p.x * 2.1 + p.y * 1.3 + w) * (0.6 + 0.4 * sin(p.y * 2.3 + 1.0))
		+ 0.7 * ridge(p.x * 1.2 - p.y * 2.4 + 1.3 + w) * (0.5 + 0.5 * sin(p.x * 2.6))
		+ 0.35 * ridge(p.x * 4.3 + p.y * 3.1 - w * 2.0);
}

vec3 blanket(vec2 f) {
	float a = f.x;
	float b = f.y;
	float e = max(abs(a) / 1.9, abs(b - 0.85) / 1.35);
	float edge = 1.0 - e * e;
	// in der Luft
	float ox = mix(0.13, 1.0, smoothstep(0.02, 0.4, t));
	float oz = mix(0.13, 1.0, smoothstep(0.1, 0.52, t));
	float high = 1.35 + 0.42 * sin(clamp(t / 0.62, 0.0, 1.0) * PI * 0.62) - 0.75 * smoothstep(0.5, 1.05, t);
	vec3 air = vec3(a * ox * 0.8, high, 0.6 + (b - 0.85) * oz * 0.88);
	air.y += 0.34 * edge * ox * oz - 0.12 * ox * oz;
	air.y += (cos(a * 3.3) * 0.05 * (1.0 - ox) + cos(b * 4.6) * 0.09 * (1.0 - oz)) * smoothstep(0.0, 0.2, t);
	air.y += 0.075 * sin(b * 3.6 - t * 12.0 + a * 1.4) * ox * oz * (0.4 + 0.6 * e);
	// auf dem Bett: erst der Rand, die Mitte trägt noch ein Luftpolster
	vec3 n;
	vec3 lie;
	if (b >= 0.0) {
		lie = drape(vec2(a, FOLD_Z + b), 1.5, 0.5, -9.0, 1.5, n);
	} else {
		// umgeschlagener Rand: steht erst hoch und klappt dann um, von der Seite der Figur (+x) aus
		float s = -b;
		vec2 p = vec2(clamp(s - 0.05, 0.0, 0.4), min(min(s, 0.05), 0.5 - s));
		float cz = clamp(p.x, 0.05, 0.35);
		vec2 d = vec2(p.x - cz, p.y);
		p = vec2(cz, 0.0) + d / max(length(d), 1e-4) * 0.05;
		float x = clamp((t - 1.12 - (1.9 - a) * 0.07) / 0.3, 0.0, 1.6);
		float th = 1.5 * (1.0 - min(x * x, 1.0)) + 0.16 * sin(clamp((x - 1.0) / 0.6, 0.0, 1.0) * PI);
		th *= 1.0 - smoothstep(1.25, 1.6, abs(a));
		p = vec2(p.x * cos(th) - p.y * sin(th), p.x * sin(th) + p.y * cos(th));
		float top = 0.5 + p.y;
		lie = drape(vec2(a + sign(a) * max(abs(a) - 1.5, 0.0) * 0.175, 0.0), 1.5 + p.y, top, -9.0, 9.0, n);
		lie.z = FOLD_Z + p.x;
	}
	float tau = max(t - 0.82, 0.0);
	float r = length(vec2(a, b - 0.9));
	float h = 0.36 * edge * (1.0 - smoothstep(0.8, 1.6, t));
	h += 0.11 * edge * exp(-3.2 * tau) * (0.5 + 0.5 * sin(15.0 * tau - 4.5 * r)) * smoothstep(0.0, 0.1, tau);
	// Falten: die Hand streicht sie von der Figur weg glatt, eine kleine Welle läuft voraus
	float front = 2.3 - 4.9 * smoothstep(1.5, 2.25, t);
	float flat_w = smoothstep(front - 0.15, front + 0.5, a);
	// unter dem umgeklappten Rand bleibt es flach
	float under = mix(1.0, smoothstep(0.4, 0.6, b), smoothstep(1.15, 1.45, t));
	h += 0.095 * creases(vec2(a, b)) * (1.0 - flat_w) * under * smoothstep(0.0, 0.12, b);
	h += 0.1 * under * exp(-pow((a - front + 0.1) / 0.2, 2.0)) * smoothstep(0.02, 0.25, b) * smoothstep(1.5, 1.62, t);
	h += tug * 0.13 * exp(-pow((a - 1.75) / 0.3, 2.0) - pow((b - 0.65) / 0.55, 2.0));
	lie += n * h * step(0.0, b);
	float t0 = 0.5 + 0.2 * (1.0 - e);
	return mix(air, lie, smoothstep(t0, t0 + 0.42, t));
}

vec3 sheet(vec2 f) {
	vec3 n;
	float m = mix(mess.y, mess.x, smoothstep(-0.7, 0.1, f.y));
	// verrutscht, zusammengeschoben und verdreht
	vec2 g = f * vec2(0.74, 0.72) + vec2(0.16 + 0.12 * sin(f.y * 1.9 + 0.6), -0.12 + 0.12 * sin(f.x * 1.6));
	g = mat2(vec2(0.978, 0.208), vec2(-0.208, 0.978)) * g;
	vec2 p = mix(f, g, m);
	vec3 q = drape(p, 1.488, 0.496, -1.188, 1.488, n);
	float rim = min(min(1.9 - abs(f.x), 1.9 - f.y), f.y + 1.6);
	return q + n * m * (0.012 + 0.17 * creases(f * 1.15 + 0.4) * smoothstep(-0.05, 0.35, rim));
}

vec3 cloth(vec2 f) { return mode == 0 ? blanket(f) : sheet(f); }

void vertex() {
	if (mode != 2) {
		vec2 f = UV2;
		vec3 p = cloth(f);
		vec3 du = cloth(f + vec2(0.012, 0.0)) - cloth(f - vec2(0.012, 0.0));
		// am Umschlag nicht über den Knick hinweg messen
		float s = (mode == 0 && f.y < 0.0) ? min(-f.y, 0.012) : 0.012;
		vec3 dv = cloth(f + vec2(0.0, s)) - cloth(f - vec2(0.0, 0.012));
		vec3 n = cross(dv, du);
		float l = length(n);
		VERTEX = p;
		NORMAL = l > 1e-7 ? n / l : vec3(0.0, 1.0, 0.0);
	}
	v_local = VERTEX;
	v_deep = 0.0;
	if (mode == 0) {
		float front = 2.3 - 4.9 * smoothstep(1.5, 2.25, t);
		v_deep = (1.0 - min(creases(UV2), 1.0)) * (1.0 - smoothstep(front - 0.15, front + 0.5, UV2.x)) * smoothstep(0.6, 1.0, t) * smoothstep(0.0, 0.5, UV2.y);
	} else if (mode == 1) {
		v_deep = (1.0 - min(creases(UV2 * 1.15 + 0.4) * 1.2, 1.0)) * mix(mess.y, mess.x, smoothstep(-0.7, 0.1, UV2.y));
	}
}

void fragment() {
	if (mode == 2) {
		float x = abs(fract(v_local.x * 3.2) - 0.5);
		float w = fwidth(v_local.x * 3.2) + 0.01;
		float thin = abs(x - 0.32);
		float line = max(smoothstep(0.13 + w, 0.13 - w, x), 0.8 * smoothstep(0.03 + w, 0.03 - w, thin));
		ALBEDO = mix(vec3(0.86, 0.80, 0.68), vec3(0.36, 0.50, 0.66), line * 0.85);
	} else {
		bool inside = mode == 0 && !FRONT_FACING;
		ALBEDO = (inside ? lining : texture(palette, UV).rgb) * (1.0 - vec3(0.24, 0.18, 0.12) * v_deep);
		ROUGHNESS = inside ? 0.75 : 0.5;
	}
}
