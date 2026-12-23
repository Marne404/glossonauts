shader_type spatial;
render_mode unshaded, shadows_disabled;
// Das Spiel auf dem Fernseher, wenn die Konsole an ist: ein kleines Autorennen (eigene Zeichnung, ein Rechteck, keine Texturen).
// Solange niemand spielt, läuft das Startbild (go = 0): das Auto fährt gemütlich, ein großer Startknopf pulsiert. Beim Spielen
// (go = 1) kommt alles aus missions/living_games.gd, damit Bild und Figur zusammenpassen.
uniform float boot = 0.0;                  // 0 aus … 1 an (room.gd)
uniform float iris = 1.0;                  // Kreisblende zwischen Startbild und Rennen
uniform float go = 0.0;
uniform float pos = 0.0;                   // gefahrene Strecke
uniform float bend = 0.0;                  // Kurve: −1 links … 1 rechts
uniform float turn = 0.0;                  // so weit hat sich die Landschaft gedreht
uniform float car = 0.0;                   // Spur des Autos −1 … 1
uniform float lean = 0.0;
uniform float hop = 0.0;
uniform vec2 star = vec2(-9.0, 0.0);       // Entfernung und Spur des nächsten Sterns
uniform float arch = -9.0;                 // Entfernung des Zielbogens
uniform float lights = 0.0;                // Startampel: 1–3 rot, 4 grün
uniform float pips = 0.0;                  // gesammelte Sterne
uniform float pip_pop = 0.0;
uniform float ping = 1.0;                  // 0…1 Ring beim Einsammeln
uniform float party = 0.0;                 // Sekunden seit dem Ziel (0 = keine Feier)

const float HOR = 0.09;                    // Horizont
const float NEAR = 0.59;                   // unterer Bildrand unter dem Horizont
const float STEP = 1.2;                    // Strecke je Entfernung
const float AA = 0.006;            // Kantenglättung

float fill(float d) { return smoothstep(AA, -AA, d); }
float disc(vec2 p, float r) { return fill(length(p) - r); }
float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return fill(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r);
}
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

// runder fünfzackiger Stern
float star5(vec2 p, float r) {
	float a = mod(atan(p.x, p.y) + 0.6283, 1.2566) - 0.6283;
	vec2 q = length(p) * vec2(cos(a), abs(sin(a)));
	vec2 tip = vec2(r, 0.0);
	vec2 dent = vec2(0.809, 0.588) * r * 0.56;
	vec2 e = dent - tip;
	vec2 w = q - tip;
	return fill(dot(w, normalize(vec2(e.y, -e.x))));
}

// Straßenmitte und halbe Breite; u = 1 vorn … 0 am Horizont
float mid(float u, float b, float c) { float f = 1.0 - u; return b * 0.85 * f * f * f - c * 0.26 * u; }
float half_w(float u) { return 0.74 * u + 0.012; }

vec3 kart(vec3 c, vec2 q, float t, float tilt) {
	c = mix(c, c * 0.62, disc(vec2(q.x, (q.y + 0.1) * 3.6), 0.2));
	float cs = cos(tilt), sn = sin(tilt);
	q = vec2(cs * q.x + sn * q.y, -sn * q.x + cs * q.y);
	vec2 m = vec2(abs(q.x), q.y);
	c = mix(c, vec3(0.16, 0.17, 0.24), rbox(m - vec2(0.155, -0.052), vec2(0.042, 0.062), 0.022));
	// die Figur am Steuer: gelber Kopf, lila Pulli
	c = mix(c, vec3(0.45, 0.27, 0.68), rbox(q - vec2(0.0, 0.068), vec2(0.075, 0.05), 0.03));
	c = mix(c, vec3(0.99, 0.79, 0.16), disc(q - vec2(0.0, 0.142), 0.068));
	c = mix(c, vec3(1.0, 0.89, 0.42), disc(q - vec2(-0.02, 0.165), 0.028));
	c = mix(c, vec3(0.93, 0.27, 0.24), rbox(q - vec2(0.0, 0.0), vec2(0.15, 0.062), 0.04));
	c = mix(c, vec3(1.0, 0.45, 0.36), rbox(q - vec2(0.0, 0.035), vec2(0.128, 0.013), 0.012));
	c = mix(c, vec3(0.99, 0.95, 0.86), rbox(q - vec2(0.0, -0.018), vec2(0.05, 0.026), 0.012));
	c = mix(c, vec3(1.0, 0.83, 0.3), disc(m - vec2(0.108, -0.008), 0.02));
	c = mix(c, vec3(0.3, 0.32, 0.42), rbox(q - vec2(0.0, -0.066), vec2(0.13, 0.014), 0.012));
	return c;
}

vec3 race(vec2 p, float t) {
	float s = go > 0.5 ? pos : t * 1.5;
	float b = go > 0.5 ? bend : sin(t * 0.35) * 0.55;
	float tr = go > 0.5 ? turn : -cos(t * 0.35) * 0.25;
	float c0 = go > 0.5 ? car : 0.0;
	vec3 c;
	if (p.y > HOR) {
		float h = (p.y - HOR) / (0.5 - HOR);
		c = mix(vec3(0.99, 0.93, 0.78), vec3(0.36, 0.74, 0.96), smoothstep(0.0, 0.85, h));
		vec2 sun = vec2(p.x - 0.55, p.y - 0.3);
		c = mix(c, vec3(1.0, 0.95, 0.7), 0.5 * disc(sun, 0.125));
		c = mix(c, vec3(1.0, 0.87, 0.36), disc(sun, 0.09));
		float cx = p.x + tr * 0.35 + t * 0.012;
		float id = floor(cx / 0.62);
		vec2 q = vec2((fract(cx / 0.62) - 0.5) * 0.62, p.y - 0.36 - 0.05 * hash(id));
		c = mix(c, vec3(1.0), 0.92 * max(max(disc(q, 0.05), disc(q - vec2(0.065, -0.012), 0.036)), max(disc(q + vec2(0.06, 0.012), 0.036), rbox(q + vec2(0.0, 0.03), vec2(0.1, 0.018), 0.018))));
		float far = 0.055 + 0.045 * sin((p.x + tr * 0.6) * 5.0) + 0.02 * sin((p.x + tr * 0.6) * 11.0);
		c = mix(c, vec3(0.5, 0.76, 0.76), fill(p.y - HOR - far));
		float near = 0.022 + 0.024 * sin((p.x + tr) * 8.0 + 1.0);
		c = mix(c, vec3(0.38, 0.7, 0.42), fill(p.y - HOR - near));
	} else {
		float d = max(HOR - p.y, 0.0012);
		float u = d / NEAR;
		float z = 1.0 / u;
		float rx = (p.x - mid(u, b, c0)) / half_w(u);
		float far = smoothstep(4.5, 11.0, z);
		float ph = (z * STEP + s) * 0.5;
		float band = mix(smoothstep(0.46, 0.54, abs(fract(ph) - 0.5) * 2.0), 0.5, far);
		c = mix(vec3(0.42, 0.75, 0.36), vec3(0.5, 0.82, 0.41), band);
		float w = AA / half_w(u);
		float ax = abs(rx);
		c = mix(c, mix(vec3(0.95, 0.3, 0.28), vec3(0.99, 0.97, 0.93), mix(smoothstep(0.42, 0.58, abs(fract(ph * 2.0) - 0.5) * 2.0), 0.5, far)), smoothstep(1.13 + w, 1.13 - w, ax));
		c = mix(c, mix(vec3(0.42, 0.43, 0.53), vec3(0.45, 0.46, 0.56), band), smoothstep(1.0 + w, 1.0 - w, ax));
		float dash = smoothstep(0.035 + w, 0.035 - w, ax) * mix(smoothstep(0.45, 0.55, abs(fract(ph) - 0.5) * 2.0), 0.5, far);
		c = mix(c, vec3(0.98, 0.96, 0.9), dash * 0.9);
	}
	// Bäume am Rand, von hinten nach vorn
	float gap = 2.2;
	float first = floor(s / gap);
	for (int i = 5; i >= 0; i--) {
		float n = first + float(i) + 1.0;
		float z = (n * gap - s) / STEP + 0.35;
		if (z < 0.6) continue;
		float u = 1.0 / z;
		float side = mod(n, 2.0) * 2.0 - 1.0;
		vec2 q = (p - vec2(mid(u, b, c0) + side * half_w(u) * (1.42 + 0.3 * hash(n)), HOR - NEAR * u)) / u;
		if (abs(q.x) > 0.36 || q.y < -0.1 || q.y > 0.95) continue;
		float show = smoothstep(11.0, 8.5, z);
		c = mix(c, c * 0.75, show * disc(vec2(q.x, q.y * 3.5), 0.2));
		c = mix(c, vec3(0.55, 0.36, 0.23), show * rbox(q - vec2(0.0, 0.16), vec2(0.045, 0.18), 0.03));
		vec3 leaf = hash(n + 7.0) > 0.35 ? vec3(0.22, 0.6, 0.34) : vec3(0.95, 0.62, 0.3);
		float crown = max(disc(q - vec2(0.0, 0.5), 0.24), max(disc(q - vec2(0.13, 0.4), 0.17), disc(q - vec2(-0.14, 0.41), 0.17)));
		c = mix(c, leaf, show * crown);
		c = mix(c, leaf * 1.18 + 0.04, show * disc(q - vec2(-0.05, 0.57), 0.13));
	}
	// Zielbogen
	if (arch > 0.75) {
		float u = 1.0 / arch;
		vec2 q = (p - vec2(mid(u, b, c0), HOR - NEAR * u)) / u;
		float m = abs(q.x);
		if (m < 1.0 && q.y < 1.15) {
			float show = smoothstep(14.0, 11.0, arch);
			c = mix(c, vec3(0.96, 0.62, 0.2), show * rbox(vec2(m - 0.84, q.y - 0.45), vec2(0.045, 0.47), 0.03));
			float sq = mod(floor(q.x / 0.1) + floor(q.y / 0.1), 2.0);
			c = mix(c, mix(vec3(0.98), vec3(0.17, 0.18, 0.26), sq), show * rbox(q - vec2(0.0, 0.95), vec2(0.92, 0.1), 0.03));
		}
	}
	// Stern auf der Fahrbahn
	if (star.x > 1.0) {
		float u = 1.0 / star.x;
		vec2 q = (p - vec2(mid(u, b, c0) + star.y * 0.5 * half_w(u), HOR - NEAR * u)) / u;
		if (abs(q.x) < 0.3 && abs(q.y - 0.15) < 0.35) {
			float show = smoothstep(9.0, 7.0, star.x);
			c = mix(c, c * 0.7, show * disc(vec2(q.x, q.y * 3.5), 0.1));
			q.y -= 0.2 + 0.025 * sin(t * 6.0);
			q.x /= 0.72 + 0.28 * cos(t * 5.0);
			c = mix(c, vec3(0.93, 0.55, 0.12), show * star5(q, 0.17));
			c = mix(c, vec3(1.0, 0.86, 0.25), show * star5(q, 0.13));
		}
	}
	// das eigene Auto
	float cu = 0.72;
	vec2 at = vec2(mid(cu, b, c0) + c0 * 0.5 * half_w(cu), HOR - NEAR * cu + 0.13 + 0.004 * sin(s * 9.0) + hop);
	if (go < 0.5) at.y -= 0.4 * (1.0 - smoothstep(0.45, 0.85, boot));
	c = kart(c, (p - at) / 1.12, t, -lean * 0.2);
	if (ping < 1.0) {
		float r = 0.1 + 0.26 * ping;
		vec2 q = p - at - vec2(0.0, 0.05);
		float a = (fract(atan(q.y, q.x) / 6.2832 * 8.0) - 0.5) * 6.2832 / 8.0;
		c = mix(c, vec3(1.0, 0.9, 0.4), disc(length(q) * vec2(cos(a), sin(a)) - vec2(r, 0.0), 0.024 * (1.0 - ping)));
	}
	return c;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.813, -1.0);
	vec3 dark = vec3(0.03, 0.035, 0.05);
	float open = min(iris, smoothstep(0.12, 0.62, boot)) * 1.08;
	vec3 c = dark;
	float t = TIME;
	if (length(p) < open + 0.03) {
		c = race(p, t);
		if (go < 0.5) {
			// Startknopf
			float k = smoothstep(0.7, 1.0, boot);
			k = max(k * (1.0 + 0.35 * sin(k * 3.1416)) * (1.0 + 0.045 * sin(t * 4.0)), 0.001);
			vec2 q = (p - vec2(0.0, 0.2)) / k;
			c = mix(c, c * 0.7, 0.6 * disc(q + vec2(0.0, 0.018), 0.19));
			c = mix(c, vec3(1.0, 0.98, 0.93), disc(q, 0.185));
			c = mix(c, vec3(0.98, 0.52, 0.2), disc(q, 0.158));
			vec2 a = q + vec2(0.012, 0.0);
			float tri = max(-a.x - 0.05, dot(vec2(a.x, abs(a.y)), vec2(0.5, 0.866)) - 0.05);
			c = mix(c, vec3(1.0, 0.98, 0.93), fill(tri - 0.016));
		} else {
			// gesammelte Sterne
			float id = clamp(floor((p.x + 0.86) / 0.115), 0.0, 4.0);
			vec2 q = p - vec2(-0.8025 + 0.115 * id, 0.405);
			q /= id == pips - 1.0 ? 1.0 + 0.5 * pip_pop : 1.0;
			c = mix(c, vec3(0.16, 0.2, 0.36), 0.8 * rbox(p - vec2(-0.572, 0.402), vec2(0.31, 0.066), 0.06));
			c = mix(c, vec3(0.36, 0.42, 0.6), star5(q, 0.05));
			c = mix(c, vec3(1.0, 0.86, 0.25), step(id, pips - 0.5) * star5(q, 0.05));
			if (lights > 0.0) {
				float up = smoothstep(0.0, 0.6, lights) * (1.0 - smoothstep(4.5, 5.0, lights));
				vec2 b = p - vec2(0.0, 0.3 + 0.4 * (1.0 - up));
				c = mix(c, vec3(0.15, 0.17, 0.27), rbox(b, vec2(0.25, 0.09), 0.05));
				float n = clamp(floor((b.x + 0.225) / 0.15), 0.0, 2.0);
				vec2 l = b - vec2(-0.15 + 0.15 * n, 0.0);
				vec3 lit = lights >= 4.0 ? vec3(0.35, 0.92, 0.45) : (n < floor(lights) ? vec3(0.98, 0.32, 0.28) : vec3(0.3, 0.33, 0.45));
				c = mix(c, lit, disc(l, 0.054));
			}
			if (party > 0.0) {
				// Ziel: großer Stern und Papierschnipsel
				float k = smoothstep(0.0, 0.3, party) * (1.0 + 0.5 * exp(-party * 4.0) * sin(party * 14.0)) * (1.0 - smoothstep(2.2, 2.5, party));
				if (k > 0.01) {
					float a = 0.16 * sin(party * 4.0);
					vec2 s = (mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * (p - vec2(0.0, 0.2))) / k;
					c = mix(c, vec3(0.93, 0.5, 0.1), star5(s, 0.25));
					c = mix(c, vec3(1.0, 0.86, 0.25), star5(s, 0.215));
					vec2 m = vec2(abs(s.x), s.y);
					c = mix(c, vec3(0.3, 0.18, 0.1), disc(m - vec2(0.042, 0.018), 0.014));
					c = mix(c, vec3(0.3, 0.18, 0.1), fill(abs(length(s - vec2(0.0, -0.012)) - 0.036) - 0.006) * step(s.y, -0.022));
				}
				float col = floor((p.x + 1.0) / 0.1);
				float y = p.y + party * (0.42 + 0.3 * hash(col)) - 0.5 + 0.5 * hash(col + 3.0);
				float row = floor(y / 0.24);
				vec2 f = vec2(fract((p.x + 1.0) / 0.1) - 0.5, (fract(y / 0.24) - 0.5) * 2.4);
				float r = hash(col * 7.0 + row);
				float spin = party * (3.0 + 4.0 * r) + r * 6.0;
				f = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * f;
				float bit = smoothstep(0.03, -0.03, max(abs(f.x) - 0.2, abs(f.y) - 0.11)) * step(row, -0.5) * (1.0 - smoothstep(1.9, 2.5, party));
				c = mix(c, r < 0.33 ? vec3(0.98, 0.4, 0.4) : (r < 0.66 ? vec3(0.3, 0.65, 0.98) : vec3(1.0, 0.85, 0.3)), bit);
			}
		}
		c = mix(dark, c, smoothstep(open + 0.02, open, length(p)));
	}
	ALBEDO = pow(c, vec3(1.75));
}
