shader_type spatial;
// Joghurt beim Umrühren (scripts/kitchen_fx/ruehrbahn.gd): hinter dem Löffel bleibt eine Furche mit weichem Wulst, die nächste
// Runde legt sich darüber, am Ende steht eine Spirale. Der Weg ist bekannt, deshalb reicht je Punkt ein Blick auf die paar
// Runden, die an ihm vorbeikommen. Alles im Vertex-Shader: kostet auf dem Tablet fast nichts.

uniform float start = 0.9;
uniform float sweep = 16.0;
uniform float now = 0.0;       // so viel des Wegs ist geschafft
uniform float in_it = 0.0;     // steckt der Löffel darin?
uniform float peak = 0.0;      // der Zipfel, den er beim Herausziehen stehen lässt
uniform vec3 fresh : source_color = vec3(1.0, 0.992, 0.965);
uniform vec3 stirred : source_color = vec3(0.965, 0.98, 0.92);
uniform vec3 shade : source_color = vec3(0.72, 0.79, 0.68);

varying vec3 tone;

float radius(float p) {
	return mix(0.048, 0.097, smoothstep(0.0, 0.32, p)) - 0.069 * pow(clamp((p - 0.32) / 0.68, 0.0, 1.0), 1.25);
}

vec2 on_path(float p) {
	float a = start + p * sweep;
	return vec2(cos(a), sin(a)) * radius(p);
}

// x = Höhe, y = wie sehr verrührt, z = wie tief in der Furche
vec3 surface(vec2 at) {
	float rho = length(at);
	float a = atan(at.y, at.x);
	float k = rho / 0.132;
	float wave = sin(a - k * TAU * 2.6) * smoothstep(0.03, 0.25, k) * (1.0 - smoothstep(0.85, 1.0, k));
	vec3 s = vec3(0.046 - 0.014 * k * k + 0.0045 * wave, 0.0, 0.25 - 0.25 * sin(a - k * TAU * 2.6 + 0.9));
	float first = mod(a - start, TAU);
	for (int i = 0; i < 4; i++) {
		float p = (first + float(i) * TAU) / sweep;
		if (p > now) {
			break;
		}
		float d = (rho - radius(p)) / 0.0135;
		float side = abs(d) - 1.6;
		float cover = exp(-d * d * 0.3) * smoothstep(0.0, 0.02, now - p);
		vec3 trail = vec3(0.0455 - 0.012 * k * k - 0.0115 * exp(-d * d) + 0.004 * exp(-side * side * 3.0), 1.0, exp(-d * d * 0.8));
		s = mix(s, trail, cover);
	}
	// Bugwelle vor dem Löffel, Mulde um ihn herum
	vec2 tip = on_path(now);
	vec2 ahead = on_path(now + 0.022);
	s.x += in_it * (0.007 * exp(-dot(at - ahead, at - ahead) / 0.0003) - 0.012 * exp(-dot(at - tip, at - tip) / 0.00035));
	float to_end = dot(at - tip, at - tip);
	s.x += peak * (0.017 * exp(-sqrt(to_end) / 0.009) + 0.004 * exp(-to_end / 0.0005));
	// ganz außen bleibt alles, wo es war: dort liegt der Joghurt an der Schüssel
	return s;
}

void vertex() {
	const float STEP = 0.002;
	vec3 s = surface(VERTEX.xz);
	float hx = surface(VERTEX.xz + vec2(STEP, 0.0)).x;
	float hz = surface(VERTEX.xz + vec2(0.0, STEP)).x;
	VERTEX.y = s.x;
	NORMAL = normalize(vec3(s.x - hx, STEP, s.x - hz));
	tone = mix(mix(fresh, stirred, max(s.y, smoothstep(0.5, 1.0, now))), shade, s.z * mix(0.14, 0.5, s.y));
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
}
