shader_type spatial;
render_mode unshaded, shadows_disabled;
// Das Bild im Fernseher: 0 aus, 1 Auswahl (drei Filme), 2 Zeichentrick, 3 Komödie, 4 Abenteuer, 5 Videospiel.
// Ein einziges Rechteck, alles wird gerechnet (keine Texturen, kaum Kosten auf Tablets).
uniform int mode = 0;

float disc(vec2 p, vec2 c, float r) { return smoothstep(r, r - 0.012, length(p - c)); }

vec3 cartoon(vec2 p, float t) {
	vec3 c = mix(vec3(0.55, 0.85, 1.0), vec3(0.2, 0.6, 0.95), p.y + 0.5);
	c = mix(c, vec3(1.0, 0.85, 0.25), disc(p, vec2(0.55, 0.28), 0.13 + 0.01 * sin(t * 3.0)));
	float hill = 0.1 * sin(p.x * 4.0 + t * 0.7) - 0.22;
	c = mix(c, vec3(0.45, 0.78, 0.35), step(p.y, hill));
	vec2 b = vec2(sin(t * 0.9) * 0.5, -0.1 + abs(sin(t * 4.0)) * 0.16);
	c = mix(c, vec3(0.95, 0.4, 0.35), disc(p, b, 0.13));
	c = mix(c, vec3(1.0), disc(p, b + vec2(-0.045, 0.035), 0.036) + disc(p, b + vec2(0.045, 0.035), 0.036));
	c = mix(c, vec3(0.1), disc(p, b + vec2(-0.04, 0.035), 0.017) + disc(p, b + vec2(0.05, 0.035), 0.017));
	return c;
}

vec3 comedy(vec2 p, float t) {
	float a = atan(p.y, p.x) + t * 0.25;
	vec3 c = mix(vec3(0.98, 0.72, 0.3), vec3(0.96, 0.58, 0.25), step(0.0, sin(a * 10.0)));
	vec2 q = p - vec2(0.0, 0.02 * sin(t * 7.0));
	c = mix(c, vec3(1.0, 0.9, 0.35), disc(q, vec2(0.0), 0.32));
	float mouth = disc(q, vec2(0.0, -0.04), 0.2) * step(q.y, -0.05);
	c = mix(c, vec3(0.45, 0.1, 0.12), mouth);
	c = mix(c, vec3(0.1), smoothstep(0.02, 0.0, abs(length(q - vec2(-0.11, 0.07)) - 0.05)) * step(0.07, q.y));
	c = mix(c, vec3(0.1), smoothstep(0.02, 0.0, abs(length(q - vec2(0.11, 0.07)) - 0.05)) * step(0.07, q.y));
	return c;
}

vec3 adventure(vec2 p, float t) {
	vec3 c = mix(vec3(0.99, 0.6, 0.35), vec3(0.35, 0.25, 0.55), p.y + 0.5);
	c = mix(c, vec3(1.0, 0.9, 0.6), disc(p, vec2(-0.35, 0.12), 0.12));
	float far = abs(fract((p.x + t * 0.05) * 1.6) - 0.5) * 0.5 - 0.12;
	c = mix(c, vec3(0.5, 0.33, 0.5), step(p.y, far));
	float near = abs(fract((p.x + t * 0.14) * 2.3) - 0.5) * 0.3 - 0.3;
	c = mix(c, vec3(0.22, 0.17, 0.3), step(p.y, near));
	vec2 s = p - vec2(0.15, 0.08 + 0.03 * sin(t * 1.6));
	c = mix(c, vec3(0.95), step(abs(s.x) * 1.0 + abs(s.y - 0.02) * 1.6, 0.13) * step(0.0, s.y));
	c = mix(c, vec3(0.6, 0.3, 0.18), step(abs(s.x), 0.12 + s.y) * step(-0.06, s.y) * step(s.y, -0.005));
	return c;
}

vec3 game(vec2 p, float t) {
	vec2 g = floor((p + 1.0) * 26.0) / 26.0 - 1.0;
	vec3 c = vec3(0.12, 0.13, 0.28);
	c = mix(c, vec3(0.35, 0.8, 0.45), step(g.y, -0.26));
	float x = fract(t * 0.22) * 2.2 - 1.1;
	float hop = max(0.0, sin(t * 5.0)) * 0.22;
	c = mix(c, vec3(1.0, 0.8, 0.25), step(abs(g.x - x), 0.055) * step(abs(g.y + 0.2 - hop), 0.055));
	for (int i = 0; i < 4; i++) {
		float cx = -0.6 + 0.4 * float(i);
		c = mix(c, vec3(0.95, 0.45, 0.4), step(abs(g.x - cx), 0.04) * step(abs(g.y - 0.12 - 0.03 * sin(t * 4.0 + float(i))), 0.04));
	}
	return c;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.813, -1.0);
	vec3 c = vec3(0.03, 0.035, 0.05) + 0.05 * smoothstep(0.5, 0.0, abs(p.x + p.y * 0.6 - 0.35));
	float t = TIME;
	if (mode == 1) {
		float i = floor(UV.x * 3.0);
		vec2 q = vec2((fract(UV.x * 3.0) - 0.5) * 0.9, (0.5 - UV.y)) ;
		c = i < 0.5 ? cartoon(q, t) : (i < 1.5 ? comedy(q * 1.3, t) : adventure(q, t));
		float edge = step(0.46, abs(fract(UV.x * 3.0) - 0.5)) + step(0.45, abs(UV.y - 0.5));
		c = mix(c * mix(1.0, 0.45, smoothstep(0.66, 0.8, UV.y)), vec3(0.1, 0.12, 0.2), min(edge, 1.0));
	} else if (mode == 2) { c = cartoon(p, t); }
	else if (mode == 3) { c = comedy(p, t); }
	else if (mode == 4) { c = adventure(p, t); }
	else if (mode == 5) { c = game(p, t); }
	ALBEDO = mode == 0 ? c : pow(c, vec3(1.6));
}
