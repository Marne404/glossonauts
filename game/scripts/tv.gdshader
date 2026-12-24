shader_type spatial;
render_mode unshaded, shadows_disabled;
// Das Bild im Fernseher: 0 aus, 1 Auswahl (drei Filme), 2 Zeichentrick, 3 Komödie, 4 Abenteuer. Das Videospiel liegt davor (tv_game.gdshader).
// Ein einziges Rechteck, alles wird gerechnet (keine Texturen, kaum Kosten auf Tablets). Uhren und Übergänge stellt tv.gd:
// Jeder Film hat eine laufende Uhr t (hüpfen, Wellen) und eine Geschichte story, die sich nach LOOPS (tv.gd) wiederholt.
uniform int now = 0;
uniform int before = 0;
uniform float go = 1.0;          // Übergang von before nach now
uniform float t = 0.0;
uniform float story = 0.0;
uniform float story_old = 0.0;   // Geschichte des Films, der gerade verschwindet
uniform float menu = 9.0;        // Sekunden seit die Auswahl erschienen ist
uniform vec3 hot = vec3(0.0);    // auf diese Karte wird gezeigt

const float AA = 0.0045;
const vec2 FULL = vec2(0.9065, 0.5);

float fill(float d) { return smoothstep(AA, -AA, d); }
float disc(vec2 p, vec2 c, float r) { return fill(length(p - c) - r); }
float ell(vec2 p, vec2 c, vec2 r) { vec2 q = (p - c) / r; return fill((length(q) - 1.0) * min(r.x, r.y)); }
float rbox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float seg(vec2 p, vec2 a, vec2 b, float r) {
	vec2 q = p - a; vec2 d = b - a;
	return fill(length(q - d * clamp(dot(q, d) / dot(d, d), 0.0, 1.0)) - r);
}
vec2 turn(vec2 p, float a) { float c = cos(a); float s = sin(a); return vec2(c * p.x + s * p.y, c * p.y - s * p.x); }
// 0→1→0
float part(float x, float a, float b, float f) { return smoothstep(a, a + f, x) * (1.0 - smoothstep(b - f, b, x)); }
float hash(float n) { return fract(sin(n * 91.7) * 4371.3); }
// Bogen nach unten offen (^) oder oben offen (Lächeln), Mitte c, Radius r, Dicke w
float arc(vec2 p, vec2 c, float r, float w, float up) {
	vec2 q = p - c;
	return fill(abs(length(q) - r) - w) * smoothstep(0.0, AA * 2.0, q.y * up - r * 0.25);
}
float star(vec2 p, vec2 c, float r) {
	vec2 q = p - c;
	float a = atan(q.x, q.y);
	return fill(length(q) - r * (0.72 + 0.28 * cos(a * 5.0)));
}

// ---------------------------------------------------------------- Zeichentrick: der rote Hüpfer und sein Küken

vec3 cartoon(vec2 p, float s) {
	float beat = t / 0.6;
	float bob = sin(beat * PI);
	vec3 c = mix(vec3(0.86, 0.95, 0.93), vec3(0.32, 0.7, 0.97), clamp(p.y + 0.45, 0.0, 1.0));
	// Sonne mit Gesicht
	vec2 q = turn(p - vec2(0.62, 0.27), bob * 0.12);
	float a = atan(q.y, q.x);
	c = mix(c, vec3(1.0, 0.8, 0.3), fill(length(q) - 0.155 - 0.018 * cos(a * 10.0 + t * 0.8)));
	c = mix(c, vec3(1.0, 0.9, 0.42), disc(q, vec2(0.0), 0.12));
	c = mix(c, vec3(0.5, 0.28, 0.1), max(disc(q, vec2(-0.04, 0.02), 0.013), disc(q, vec2(0.04, 0.02), 0.013)));
	c = mix(c, vec3(0.5, 0.28, 0.1), arc(q, vec2(0.0, 0.0), 0.05, 0.008, -1.0));
	// Regenbogen, wenn der große Sprung kommt
	float rb = part(s, 3.4, 8.6, 0.8);
	float r = length(p - vec2(0.0, -0.42));
	float band = clamp((0.74 - r) / 0.16, 0.0, 1.0);
	vec3 rain = clamp(abs(fract(band * 0.8 + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	c = mix(c, mix(rain, vec3(1.0), 0.35), 0.75 * rb * fill(abs(r - 0.66) - 0.08));
	// Wolken
	for (int i = 0; i < 2; i++) {
		vec2 w = p - vec2(fract(t * 0.022 + 0.45 * float(i) + 0.2) * 2.8 - 1.4, 0.3 - 0.13 * float(i));
		float cl = max(max(ell(w, vec2(0.0), vec2(0.15, 0.045)), disc(w, vec2(-0.045, 0.03), 0.055)), disc(w, vec2(0.04, 0.025), 0.045));
		c = mix(c, vec3(1.0), cl * 0.92);
	}
	c = mix(c, vec3(0.55, 0.82, 0.62), fill(p.y + 0.08 - 0.07 * sin(p.x * 3.1 + t * 0.25)));
	float x = p.x + t * 0.3;
	float hill = -0.215 + 0.03 * sin(x * 2.6);
	c = mix(c, vec3(0.43, 0.77, 0.33), fill(p.y - hill));
	c = mix(c, vec3(0.36, 0.7, 0.29), fill(p.y - hill + 0.1 + 0.02 * sin(x * 7.0)));
	// Blumen ziehen vorbei
	float id = floor(x * 2.4);
	float fx = (id + 0.5 + 0.3 * (hash(id) - 0.5)) / 2.4;
	vec2 f = vec2(x - fx, p.y + 0.36 + 0.05 * hash(id + 3.0));
	f.x -= 0.02 * bob * (f.y + 0.06);
	c = mix(c, vec3(0.2, 0.5, 0.2), fill(rbox(f - vec2(0.0, -0.05), vec2(0.007, 0.06), 0.005)));
	vec3 pet = hash(id + 7.0) > 0.5 ? vec3(1.0, 0.95, 0.98) : vec3(1.0, 0.6, 0.75);
	c = mix(c, pet, fill(length(f - vec2(0.0, 0.02)) - 0.036 - 0.013 * cos(atan(f.y - 0.02, f.x) * 5.0)));
	c = mix(c, vec3(1.0, 0.78, 0.2), disc(f, vec2(0.0, 0.02), 0.016));
	// Küken hinterher, einen halben Takt später; nach dem großen Sprung hopst es auch einmal hoch
	float cx = -0.36 + 0.05 * sin(t * 0.7 - 0.8);
	float up = clamp((s - 6.6) / 0.9, 0.0, 1.0);
	float cy = -0.2 + 0.05 * abs(cos(beat * PI)) + 0.75 * up * (1.0 - up);
	if (length(p - vec2(cx, cy)) < 0.2) {
		q = turn(p - vec2(cx, cy), 0.12 * bob);
		c = mix(c, vec3(1.0, 0.86, 0.3), max(disc(q, vec2(0.0), 0.062), disc(q, vec2(0.012, 0.07), 0.046)));
		c = mix(c, vec3(1.0, 0.72, 0.2), ell(turn(q - vec2(-0.03, 0.0), 0.5 + 0.8 * sin(t * 16.0) * step(0.01, up) * step(up, 0.99)), vec2(0.0), vec2(0.036, 0.02)));
		c = mix(c, vec3(0.98, 0.5, 0.15), ell(q, vec2(0.062, 0.066), vec2(0.022, 0.012)));
		c = mix(c, vec3(0.12), disc(q, vec2(0.028, 0.083), 0.009));
	}
	// der Hüpfer: staucht sich am Boden, streckt sich in der Luft, Salto beim großen Sprung
	float hop = abs(sin(beat * PI));
	float j = clamp((s - 4.2) / 1.5, 0.0, 1.0);
	float air = 4.0 * j * (1.0 - j);
	float hy = -0.13 + 0.09 * hop * (1.0 - smoothstep(0.0, 0.2, air)) + 0.36 * air;
	float sq = mix(mix(0.88, 1.05, smoothstep(0.0, 0.5, hop)), 1.06, smoothstep(0.0, 0.3, air));
	q = p - vec2(0.02 + 0.05 * sin(t * 0.7), hy);
	c = mix(c, vec3(0.2, 0.5, 0.2), 0.35 * ell(p, vec2(0.02 + 0.05 * sin(t * 0.7), -0.262), vec2(0.1 - 0.05 * air, 0.018)));
	if (length(q) < 0.27) {
		q = turn(q, 6.2832 * smoothstep(0.1, 0.9, j)) / vec2(2.0 - sq, sq);
		for (int i = 0; i < 2; i++) {
			float sd = float(i) * 2.0 - 1.0;
			c = mix(c, vec3(0.62, 0.16, 0.2), ell(q, vec2(sd * 0.06, -0.125 + 0.015 * hop), vec2(0.045, 0.024)));
			c = mix(c, vec3(0.88, 0.32, 0.3), seg(q, vec2(sd * 0.115, 0.0), vec2(sd * (0.165 + 0.01 * hop), 0.05 * hop - 0.02 + 0.09 * smoothstep(0.0, 0.3, air)), 0.02));
		}
		c = mix(c, vec3(0.3, 0.62, 0.25), ell(turn(q - vec2(0.012, 0.15), 0.6 - 0.25 * bob), vec2(0.018, 0.0), vec2(0.042, 0.018)));
		c = mix(c, vec3(0.95, 0.38, 0.34), disc(q, vec2(0.0), 0.13));
		c = mix(c, vec3(1.0, 0.55, 0.48), 0.6 * ell(q, vec2(-0.045, 0.07), vec2(0.04, 0.022)));
		float blink = 1.0 - 0.9 * part(fract(t / 3.1), 0.93, 1.0, 0.03);
		for (int i = 0; i < 2; i++) {
			float sd = float(i) * 2.0 - 1.0;
			c = mix(c, vec3(1.0), ell(q, vec2(sd * 0.045 + 0.012, 0.035), vec2(0.033, 0.04 * blink)));
			c = mix(c, vec3(0.1), ell(q, vec2(sd * 0.045 + 0.02, 0.035), vec2(0.016, 0.021 * blink)));
			c = mix(c, vec3(1.0, 0.6, 0.55), disc(q, vec2(sd * 0.088 + 0.008, -0.015), 0.018));
		}
		float joy = smoothstep(0.0, 0.2, air) + part(s, 5.7, 7.4, 0.2);
		c = mix(c, vec3(0.45, 0.08, 0.1), mix(arc(q, vec2(0.012, -0.012), 0.045, 0.008, -1.0), disc(q, vec2(0.012, -0.03), 0.046) * fill(q.y + 0.03), min(joy, 1.0)));
	}
	// Sterne bei der Landung
	float l = clamp((s - 5.65) / 0.8, 0.0, 1.0);
	for (int i = 0; i < 5; i++) {
		float an = 0.35 + 0.61 * float(i);
		c = mix(c, vec3(1.0, 0.88, 0.35), step(0.01, l) * star(p, vec2(0.02, -0.2) + vec2(cos(an), sin(an)) * (0.12 + 0.26 * sqrt(l)), 0.036 * (1.0 - l)));
	}
	return c;
}

// ---------------------------------------------------------------- Komödie: Herr Schnurrbart und die Sahnetorte

vec3 comedy(vec2 p, float s) {
	float a = atan(p.y + 0.05, p.x) + t * 0.12;
	vec3 c = mix(vec3(1.0, 0.76, 0.32), vec3(0.97, 0.6, 0.25), smoothstep(-0.06, 0.06, sin(a * 9.0)));
	c = mix(c, vec3(1.0, 0.86, 0.5), 0.5 * smoothstep(0.75, 0.1, length(p)));
	float hit = smoothstep(3.2, 3.26, s) * (1.0 - smoothstep(5.1, 5.7, s));
	float jolt = part(s, 3.2, 3.6, 0.09);
	float laugh = part(s, 5.6, 9.2, 0.3);
	float ha = abs(sin(s * 11.0)) * laugh;
	vec2 q = p - vec2(-0.05 * jolt, 0.012 * sin(t * 3.2) + 0.022 * ha - 0.03);
	q = turn(q, 0.05 * sin(t * 1.6) + 0.18 * jolt + 0.06 * sin(s * 5.5) * laugh);
	// Blick: hin und her, dann pfeift er und schaut von der Torte weg
	float look = mix(sin(t * 1.3) * 0.6, -1.0, part(s, 1.7, 3.2, 0.3));
	// Schultern, Fliege
	c = mix(c, vec3(0.2, 0.3, 0.5), ell(q, vec2(0.0, -0.5), vec2(0.34, 0.2)));
	c = mix(c, vec3(1.0), fill(rbox(q - vec2(0.0, -0.42), vec2(0.07, 0.14), 0.02)));
	c = mix(c, vec3(0.97, 0.76, 0.6), max(disc(q, vec2(-0.25, 0.0), 0.05), disc(q, vec2(0.25, 0.0), 0.05)));
	c = mix(c, vec3(1.0, 0.82, 0.66), ell(q, vec2(0.0), vec2(0.245, 0.27)));
	vec2 b = turn(q - vec2(0.0, -0.31), 0.2 * sin(t * 6.4) * laugh);
	c = mix(c, vec3(0.86, 0.2, 0.24), fill(max(abs(b.y) - 0.02 - abs(b.x) * 0.45, abs(b.x) - 0.11)));
	c = mix(c, vec3(0.68, 0.12, 0.17), disc(b, vec2(0.0), 0.028));
	// Augen: groß, beim Lachen zugekniffen
	for (int i = 0; i < 2; i++) {
		float sd = float(i) * 2.0 - 1.0;
		vec2 e = vec2(sd * 0.085, 0.075);
		float open = 1.0 - smoothstep(0.3, 0.6, laugh);
		c = mix(c, vec3(1.0), open * ell(q, e, vec2(0.052, 0.062)));
		c = mix(c, vec3(0.12, 0.1, 0.12), open * disc(q, e + vec2(0.022 * look, 0.0), 0.026));
		c = mix(c, vec3(0.3, 0.16, 0.1), (1.0 - open) * arc(q, e - vec2(0.0, 0.03), 0.045, 0.009, 1.0));
		c = mix(c, vec3(0.45, 0.24, 0.12), seg(q, e + vec2(-0.04, 0.085 + sd * 0.008 * look), e + vec2(0.04, 0.085 - sd * 0.008 * look), 0.011));
		c = mix(c, vec3(1.0, 0.62, 0.52), 0.8 * disc(q, vec2(sd * 0.16, -0.03), 0.04));
	}
	// Mund, darüber der wackelnde Schnurrbart
	float grin = 0.05 + 0.05 * ha + 0.03 * laugh;
	c = mix(c, vec3(0.45, 0.1, 0.12), ell(q, vec2(0.0, -0.125), vec2(0.085 + 0.02 * laugh, grin)) * fill(q.y + 0.1));
	c = mix(c, vec3(0.95, 0.45, 0.45), ell(q, vec2(0.0, -0.125 - grin * 0.75), vec2(0.05, grin * 0.45)) * ell(q, vec2(0.0, -0.125), vec2(0.085 + 0.02 * laugh, grin)));
	float tw = 0.1 * sin(t * 5.0) + 0.25 * ha;
	for (int i = 0; i < 2; i++) {
		float sd = float(i) * 2.0 - 1.0;
		vec2 m = turn(vec2(q.x * sd, q.y) - vec2(0.02, -0.065), -0.12 + tw * 0.6);
		c = mix(c, vec3(0.5, 0.27, 0.13), max(ell(m, vec2(0.055, 0.0), vec2(0.07, 0.034)), arc(m, vec2(0.13, 0.045), 0.045, 0.012, -1.0)));
	}
	c = mix(c, vec3(1.0, 0.62, 0.5), disc(q, vec2(0.0, -0.01), 0.042));
	// Sahne im Gesicht, tropft langsam
	float an = atan(q.y, q.x);
	float drip = smoothstep(3.4, 5.2, s) * 0.09;
	float cream = length(q - vec2(0.0, 0.01)) - hit * (0.215 + 0.03 * sin(an * 5.0 + 1.0) + 0.018 * sin(an * 9.0));
	for (int i = 0; i < 3; i++) {
		float dx = -0.12 + 0.12 * float(i);
		cream = min(cream, rbox(q - vec2(dx, -0.16 - drip * (0.6 + 0.4 * hash(float(i)))), vec2(0.032, 0.07 + drip * 0.5) * hit, 0.03 * hit));
	}
	float on = step(0.02, hit);
	c = mix(c, vec3(0.93, 0.87, 0.78), on * fill(cream - 0.012));
	c = mix(c, vec3(1.0, 0.98, 0.93), on * fill(cream));
	float peek = part(s, 3.75, 5.2, 0.12) * (1.0 - 0.95 * part(s, 4.25, 4.4, 0.05));
	for (int i = 0; i < 2; i++) {
		float sd = float(i) * 2.0 - 1.0;
		c = mix(c, vec3(0.12, 0.1, 0.12), step(0.05, peek) * ell(q, vec2(sd * 0.085, 0.075), vec2(0.036, 0.044 * peek)));
		c = mix(c, vec3(1.0), step(0.05, peek) * ell(q, vec2(sd * 0.085 + 0.012, 0.09), vec2(0.011, 0.011 * peek)));
	}
	c = mix(c, vec3(0.93, 0.4, 0.42), ell(q, vec2(0.05 * sin(s * 9.0), -0.13), vec2(0.035, 0.05)) * smoothstep(4.5, 4.7, s) * (1.0 - smoothstep(5.1, 5.3, s)));
	// Melone: fliegt beim Treffer hoch und landet wieder auf dem Kopf
	float h = clamp((s - 3.22) / 2.3, 0.0, 1.0);
	vec2 k = turn(q - vec2(0.0, 0.21 + 0.03 * ha + 1.7 * h * (1.0 - h)), 12.566 * h * step(h, 0.999));
	c = mix(c, vec3(0.24, 0.2, 0.26), max(ell(k, vec2(0.0, 0.03), vec2(0.15, 0.15)) * fill(-k.y), ell(k, vec2(0.0), vec2(0.215, 0.028))));
	c = mix(c, vec3(0.82, 0.22, 0.25), fill(rbox(k - vec2(0.0, 0.04), vec2(0.148, 0.02), 0.004)));
	// die Torte: lugt von rechts herein, wackelt, und dann …
	float come = smoothstep(1.5, 2.1, s);
	float fly = smoothstep(2.85, 3.22, s);
	vec2 at = mix(vec2(1.2, 0.02), vec2(0.72 + 0.02 * sin(s * 14.0) + 0.06 * smoothstep(2.5, 2.85, s), 0.02), come);
	at = mix(at, vec2(0.02, 0.0), fly * fly);
	vec2 u = turn(p - at, 0.12 * sin(s * 9.0) * come);
	float pie = 1.0 - smoothstep(3.2, 3.24, s);
	c = mix(c, mix(vec3(0.8, 0.5, 0.26), vec3(0.9, 0.93, 0.97), step(0.07, u.x)), pie * fill(rbox(u - vec2(0.055, 0.0), vec2(0.04 , 0.155 + 0.02 * step(0.07, u.x)), 0.012)));
	c = mix(c, vec3(1.0, 0.97, 0.91), pie * max(max(disc(u, vec2(-0.01, 0.09), 0.055), disc(u, vec2(-0.01, -0.09), 0.055)), disc(u, vec2(-0.03, 0.0), 0.075)));
	c = mix(c, vec3(0.9, 0.18, 0.22), pie * disc(u, vec2(-0.115, 0.0), 0.028));
	// Spritzer
	float sp = clamp((s - 3.22) / 0.7, 0.0, 1.0);
	for (int i = 0; i < 7; i++) {
		float g = 0.4 + 0.9 * float(i);
		vec2 d = vec2(cos(g), sin(g)) * (0.2 + 0.42 * sqrt(sp)) - vec2(0.0, 0.35 * sp * sp);
		c = mix(c, vec3(1.0, 0.98, 0.93), step(0.01, sp) * disc(p, d, 0.032 * (1.0 - sp)));
	}
	return c;
}

// ---------------------------------------------------------------- Abenteuer: das Schiff und die große Welle

// Höhe des Meeres an der Stelle x (dieselbe Rechnung in tv.gd: sea)
float sea(float x, float s) {
	float d = x - mix(1.7, -1.9, clamp((s - 2.2) / 4.2, 0.0, 1.0));
	return -0.2 + 0.022 * sin(x * 5.0 + t * 1.9) + 0.012 * sin(x * 9.0 - t * 1.3) + 0.36 * exp(-d * d * 7.0);
}

vec3 adventure(vec2 p, float s) {
	float dark = part(s, 2.3, 6.0, 1.0);
	vec3 c = mix(vec3(1.0, 0.72, 0.4), mix(vec3(0.42, 0.32, 0.62), vec3(0.22, 0.24, 0.46), dark), smoothstep(-0.2, 0.5, p.y));
	c = mix(c, vec3(1.0, 0.86, 0.55), disc(p, vec2(-0.5, 0.0), 0.15));
	c += vec3(0.35, 0.18, 0.05) * exp(-length(p - vec2(-0.5, 0.0)) * 4.0) * (1.0 - 0.6 * dark);
	// Wolkenbänder
	for (int i = 0; i < 3; i++) {
		float y = 0.17 + 0.11 * float(i);
		vec2 w = p - vec2(fract(t * 0.013 * (1.0 + float(i)) + 0.37 * float(i)) * 3.0 - 1.5, y);
		c = mix(c, mix(vec3(0.95, 0.62, 0.55), vec3(0.36, 0.34, 0.55), dark), 0.75 * max(ell(w, vec2(0.0), vec2(0.3, 0.022)), ell(w, vec2(0.08, 0.018), vec2(0.16, 0.022))));
	}
	// ferne Berge
	float far = -0.2 + 0.17 * abs(fract((p.x + t * 0.012) * 0.9) - 0.5) * 2.0 - 0.02 * abs(fract(p.x * 4.0 + t * 0.048) - 0.5);
	c = mix(c, vec3(0.55, 0.37, 0.52), fill(p.y - far));
	// Möwen
	for (int i = 0; i < 2; i++) {
		vec2 g = p - vec2(0.42 + 0.17 * float(i) + 0.05 * sin(t * 0.5), 0.3 - 0.07 * float(i) + 0.02 * sin(t * 0.9 + float(i)));
		c = mix(c, vec3(1.0, 0.96, 0.9), fill(abs(g.y - abs(g.x) * (0.5 + 0.35 * sin(t * 6.0 + float(i) * 2.0)) + 0.012) - 0.006) * fill(abs(g.x) - 0.045));
	}
	// Schatzinsel
	float isl = mix(1.6, -1.7, clamp((s - 5.6) / 5.4, 0.0, 1.0));
	isl = mix(isl, 0.56, part(s, 6.2, 10.4, 0.7) * 0.75);
	vec2 q = p - vec2(isl, -0.2);
	c = mix(c, vec3(0.96, 0.8, 0.5), ell(q, vec2(0.0), vec2(0.3, 0.1)));
	vec2 l = q - vec2(0.08 + 0.35 * (q.y - 0.08) * (q.y - 0.08) + 0.04, 0.0);
	c = mix(c, vec3(0.5, 0.3, 0.2), fill(rbox(l - vec2(0.0, 0.18), vec2(0.014, 0.12), 0.01)));
	for (int i = 0; i < 5 && abs(q.x - 0.13) < 0.25; i++) {
		vec2 b = turn(q - vec2(0.13, 0.3), 0.35 + 0.62 * float(i) + 0.06 * sin(t * 2.0 + float(i)));
		c = mix(c, vec3(0.22, 0.5, 0.3), fill(max(abs(b.y + 1.6 * b.x * b.x) - 0.024 * (1.0 - b.x * 5.2), abs(b.x - 0.09) - 0.09)));
	}
	if (abs(q.x + 0.1) < 0.2) {
		vec2 ch = q - vec2(-0.1, 0.11);
		c = mix(c, vec3(1.0, 0.9, 0.45), 0.55 * smoothstep(0.17, 0.02, length(ch - vec2(0.0, 0.03))) * (0.7 + 0.3 * sin(t * 4.0)));
		c = mix(c, vec3(0.55, 0.3, 0.16), fill(rbox(ch, vec2(0.06, 0.035), 0.012)));
		c = mix(c, vec3(1.0, 0.82, 0.3), max(ell(ch, vec2(0.0, 0.036), vec2(0.05, 0.018)), fill(rbox(ch - vec2(0.0, -0.002), vec2(0.011, 0.014), 0.004))));
		c = mix(c, vec3(0.42, 0.22, 0.12), fill(rbox(turn(ch - vec2(-0.05, 0.07), 0.5), vec2(0.05, 0.02), 0.012)));
	}
	// hintere Welle
	c = mix(c, mix(vec3(0.3, 0.45, 0.62), vec3(0.2, 0.3, 0.5), dark), fill(p.y + 0.215 - 0.02 * sin(p.x * 7.0 - t * 1.2) - 0.7 * (sea(p.x + 0.06, s) + 0.2)));
	// das Schiff liegt auf dem Wasser und neigt sich mit der Welle
	float sx = -0.03 + 0.02 * sin(t * 0.6);
	float tilt = atan((sea(sx + 0.1, s) - sea(sx - 0.1, s)) / 0.2) * 0.75;
	q = turn(p - vec2(sx, sea(sx, s) + 0.045), tilt);
	if (length(q - vec2(0.0, 0.15)) < 0.42) {
		float puff = 0.02 * sin(t * 1.7);
		c = mix(c, vec3(0.38, 0.2, 0.14), fill(rbox(q - vec2(0.0, 0.18), vec2(0.011, 0.2), 0.008)));
		c = mix(c, vec3(0.38, 0.2, 0.14), seg(q, vec2(0.18, 0.05), vec2(0.27, 0.1), 0.009));
		// Segel, vom Wind gebläht
		vec2 v = q - vec2(0.01 + (0.045 + puff) * (1.0 - pow(abs(q.y - 0.2) / 0.14, 2.0)), 0.2);
		float sail = fill(rbox(v, vec2(0.125 - 0.12 * (v.y + 0.02) * 0.6, 0.13), 0.02));
		c = mix(c, vec3(1.0, 0.95, 0.84), sail);
		c = mix(c, vec3(0.9, 0.33, 0.28), sail * fill(abs(v.y) - 0.038));
		c = mix(c, vec3(1.0, 0.84, 0.4), sail * star(v, vec2(0.0), 0.045));
		vec2 fl = q - vec2(0.055, 0.385 + 0.012 * sin(q.x * 40.0 - t * 9.0));
		c = mix(c, vec3(0.95, 0.4, 0.3), fill(rbox(fl, vec2(0.05, 0.022), 0.003)));
		// Kapitän: schaut heraus, reißt die Arme hoch, wenn die Insel da ist
		float hey = part(s, 6.6, 9.4, 0.25);
		vec2 cp = q - vec2(-0.155, 0.075 + 0.012 * abs(sin(t * 6.0)) * hey);
		for (int i = 0; i < 2; i++) {
			float sd = float(i) * 2.0 - 1.0;
			c = mix(c, vec3(0.25, 0.4, 0.7), seg(cp, vec2(sd * 0.025, -0.02), vec2(sd * 0.055, mix(-0.045, 0.055, hey) + 0.015 * sin(t * 12.0 + float(i)) * hey), 0.012));
		}
		c = mix(c, vec3(0.25, 0.4, 0.7), ell(cp, vec2(0.0, -0.03), vec2(0.034, 0.04)));
		c = mix(c, vec3(1.0, 0.8, 0.62), disc(cp, vec2(0.0, 0.022), 0.033));
		c = mix(c, vec3(0.12), max(disc(cp, vec2(0.006, 0.024), 0.006), disc(cp, vec2(0.023, 0.024), 0.006)));
		c = mix(c, vec3(0.2, 0.17, 0.26), max(ell(cp, vec2(0.0, 0.05), vec2(0.05, 0.012)), ell(cp, vec2(0.0, 0.058), vec2(0.026, 0.022))));
		// Rumpf
		float hull = fill(max(rbox(q - vec2(0.0, 0.01), vec2(0.23, 0.075), 0.02), abs(q.x) - 0.17 - 0.75 * (q.y + 0.055)));
		c = mix(c, mix(vec3(0.62, 0.34, 0.2), vec3(0.5, 0.26, 0.16), fill(abs(fract(q.y * 28.0) - 0.5) - 0.1)), hull);
		c = mix(c, vec3(0.95, 0.76, 0.36), hull * fill(abs(q.y - 0.068) - 0.012));
		for (int i = 0; i < 3; i++) {
			c = mix(c, vec3(1.0, 0.86, 0.5), hull * disc(q, vec2(-0.09 + 0.09 * float(i), 0.022), 0.017));
		}
	}
	// vorderes Meer mit Schaumkrone und Lichtstreifen
	float y = sea(p.x, s);
	float deep = clamp((y - p.y) * 2.2, 0.0, 1.0);
	vec3 water = mix(mix(vec3(0.26, 0.6, 0.72), vec3(0.18, 0.46, 0.64), dark), vec3(0.1, 0.24, 0.42), deep);
	water += vec3(0.3, 0.2, 0.08) * fill(abs(fract(p.y * 13.0 + 0.3 * sin(p.x * 11.0 + t * 1.5)) - 0.5) - 0.06) * smoothstep(0.55, 0.1, abs(p.x + 0.45));
	c = mix(c, water, fill(p.y - y));
	c = mix(c, vec3(0.94, 0.98, 1.0), fill(abs(p.y - y) - 0.007 - 0.018 * smoothstep(0.05, 0.3, y + 0.2)));
	// Gischt, wenn das Schiff von der Welle herunterrauscht
	float sp = clamp((s - 4.75) / 0.9, 0.0, 1.0);
	for (int i = 0; i < 8; i++) {
		float sd = float(i) - 3.5;
		vec2 d = vec2(sx + sd * (0.05 + 0.07 * sp), sea(sx, s) + 0.02 + (0.95 - 0.1 * abs(sd)) * sp * (1.0 - sp));
		c = mix(c, vec3(0.94, 0.98, 1.0), step(0.01, sp) * disc(p, d, 0.026 * (1.0 - sp * sp)));
	}
	return c;
}

vec3 film(int m, vec2 p, float s) {
	if (m == 2) { return cartoon(p, s); }
	if (m == 3) { return comedy(p, s); }
	if (m == 4) { return adventure(p, s); }
	return vec3(0.0);
}

// ---------------------------------------------------------------- Auswahl: drei Karten; die gewählte wächst zum ganzen Bild

float back(float x) { x = clamp(x, 0.0, 1.0) - 1.0; return 1.0 + 2.4 * x * x * x + 1.4 * x * x; }

// film() steht im Quelltext nur an einer einzigen Stelle: Der Grafiktreiber setzt jeden Aufruf vollständig ein, und mit einem Aufruf je Karte und
// Übergang stand das Laden auf langsamen Geräten viele Sekunden still. Deshalb Schichten: höchstens zwei Bilder liegen an einem Punkt
// übereinander (altes und neues Bild; andere Karten und die gewählte), jede Schicht malt erst ihre Karten und dann ihr Bild.
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.813, -1.0);
	// dunkles Glas mit einem Hauch Spiegelung
	vec3 c = vec3(0.03, 0.035, 0.05) + 0.05 * smoothstep(0.5, 0.0, abs(p.x + p.y * 0.6 - 0.35));
	bool dim = now == 0 || before == 0;
	bool choose = !dim && before == 1 && now < 5 && go < 1.0;   // die gewählte Karte wächst zum ganzen Bild
	int pick = choose ? now - 2 : -1;
	float g = choose ? go : 0.0;
	float grow = smoothstep(0.32, 1.0, g);
	float seen = 1.0 - smoothstep(0.0, 0.4, g);
	int layers = 1;
	float o = now == 0 ? 1.0 - go : go;
	float edge = 0.0;
	vec3 warm = vec3(1.0, 0.6, 0.26);
	vec3 glass = c;
	if (dim) {
		// Einschalten: aus einem warmen Schimmer in der Mitte öffnet sich das Bild; Ausschalten: es zieht sich dorthin zurück
		if (now == 0 && (before == 0 || go >= 1.0)) { layers = 0; }
		else {
			float wide = smoothstep(0.08, 0.75, o);
			vec2 size = FULL * vec2(wide, smoothstep(0.12, 0.9, o)) * 1.08 + 0.012 * smoothstep(0.0, 0.1, o);
			edge = rbox(p, size, min(0.12, min(size.x, size.y)));
			glass += warm * 0.55 * exp(-max(edge, 0.0) * 9.0) * smoothstep(0.0, 0.14, o) * (1.0 - smoothstep(0.6, 1.0, o));
			if (edge >= 0.02) { layers = 0; }
		}
	} else if (go < 1.0) { layers = 2; }
	for (int j = 0; j < layers; j++) {
		int what = choose ? 1 : ((dim ? now == 0 : (go < 1.0 && j == 0)) ? before : now);
		vec3 b = c;
		int m = what;
		vec2 at_film = p;
		float s = what == now ? story : story_old;
		float over = 1.0;
		float shade = 1.0;
		if (what == 1) {
			m = 0;
			if (j == 0 || !choose) {
				b = mix(vec3(0.2, 0.16, 0.32), vec3(0.1, 0.12, 0.26), smoothstep(-0.5, 0.5, p.y));
				b += vec3(0.2, 0.1, 0.04) * smoothstep(1.0, 0.0, length(p * vec2(0.8, 1.2)));
			}
			for (int i = 0; i < 3; i++) {
				// die gewählte Karte zuletzt, sie liegt obenauf
				bool mine = i == pick;
				if (choose && mine != (j == 1)) { continue; }
				float h = i == 0 ? hot.x : (i == 1 ? hot.y : hot.z);
				float pop = back((menu - 0.02 - 0.08 * float(i)) / 0.4);
				float lift = 1.0 + 0.045 * h;
				if (mine) { lift = mix(max(lift, 1.045 + 0.05 * part(g, 0.0, 0.36, 0.16)), 1.0, grow); }
				else { pop *= 0.9 + 0.1 * seen; }
				vec2 at = vec2((float(i) - 1.0) * 0.6, 0.0);
				vec2 size = vec2(0.272, 0.43) * pop * lift;
				float zoom = 0.8 * pop * lift;
				if (mine) { at = mix(at, vec2(0.0), grow); size = mix(size, FULL * 1.03, grow); zoom = mix(zoom, 1.0, grow); }
				vec2 q = p - at;
				float d = rbox(q, max(size, vec2(0.001)), min(0.05, size.x) * (mine ? 1.0 - grow : 1.0));
				if (pop <= 0.02 || d > 0.05) { continue; }
				float see = mine ? 1.0 : seen;
				b = mix(b, vec3(0.03, 0.03, 0.09), 0.5 * see * smoothstep(0.045, 0.0, d));
				float bright = mine ? 1.0 : h;
				b = mix(b, mix(vec3(0.95, 0.9, 0.84), vec3(1.0, 0.8, 0.28), bright), see * (mine ? 1.0 - grow : 1.0) * fill(d - 0.007 - 0.007 * bright));
				if (d < 0.01) {
					m = i + 2;
					at_film = q / max(zoom, 0.05);
					s = mine ? story : 0.0;
					// unten dunkler: dort steht der Name
					shade = mix(1.0, 0.36, smoothstep(-0.15, -0.27, q.y) * (mine ? seen : 1.0));
					over = see * fill(d);
				}
			}
		}
		if (m > 0) { b = mix(b, film(m, at_film, s) * shade, over); }
		c = !choose && j == 1 ? mix(c, b, smoothstep(0.0, 1.0, go)) : b;
	}
	if (dim) {
		if (layers == 0) { c = glass; }
		else {
			c = mix(c * warm + warm * 0.12, c, smoothstep(0.35, 1.0, o));
			c = mix(glass, c * mix(0.75, 1.0, o), smoothstep(0.02, -0.02, edge));
		}
	}
	ALBEDO = now == 0 && go >= 1.0 ? c : pow(max(c, vec3(0.0)), vec3(1.6));
}
