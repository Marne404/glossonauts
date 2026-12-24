// Flüssigkeit, die sich dort ausbreitet, wo der Strahl ankommt (scripts/kitchen_fx/giessen.gd). Flache Scheibe mit Radius 1.
// spiral = 0: Öl läuft als Lache auseinander; 1: Soße legt sich als Spirale und wächst zu einer Fläche zusammen.
shader_type spatial;
render_mode cull_back;

uniform vec4 color : source_color = vec4(1.0);
uniform float spiral = 0.0;
uniform float grow = 0.0;           // 0 bis 1: wie weit
uniform float turns = 1.6;
uniform float start = 0.0;          // Winkel, bei dem die Spirale beginnt
uniform float reach = 0.76;         // so weit außen (Anteil) endet sie
uniform vec2 drop = vec2(0.0);      // hier kommt der Strahl an (Anteil des Radius)
uniform float ripple = 0.0;
uniform float time = 0.0;
uniform float bump = 0.05;
uniform float gloss = 0.5;

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

float field(vec2 p) {
	float r = length(p);
	float a = atan(p.y, p.x);
	float edge = 1.0 + 0.03 * (sin(a * 7.0) * 0.5 + sin(a * 11.0 + 1.0) * 0.35 + sin(a * 4.0 + 2.0) * 0.4);
	if (spiral < 0.5) {
		float g = grow * (1.0 + (1.0 - grow) * 0.3 * (sin(a * 3.0 + 1.0) + 0.6 * sin(a * 5.0)));
		return (min(g, 1.0) - r) * 6.0;
	}
	float f = 1.0 - length(p - drop) / (0.17 * smoothstep(0.0, 0.08, grow) + 0.001);
	float turn = fract((a - start) / 6.2831853);
	for (int n = 0; n < 3; n++) {
		float u = (turn + float(n)) / turns;
		float age = grow - u;
		if (u <= 1.0 && age >= 0.0) {
			float w = 0.14 + 0.3 * smoothstep(0.0, 0.42, age);
			f = max(f, 1.0 - abs(r / edge - reach * sqrt(u)) / w);
		}
	}
	return f;
}

void fragment() {
	float f = field(at);
	if (f <= 0.0) {
		discard;
	}
	// Höhe: runder Rand, dazu Ringe rund um den Strahl
	float d = length(at - drop);
	float h = smoothstep(0.0, 0.5, f) * bump + ripple * 0.009 * sin(d * 34.0 - time * 26.0) * exp(-d * 4.0);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	float s = length(dx) / max(length(dFdx(at)), 0.00001);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * s;
	NORMAL = normalize(abs(det) * NORMAL - grad);
	ALBEDO = color.rgb;
	ALPHA = color.a;
	ROUGHNESS = 0.45 - gloss * 0.45;
	SPECULAR = gloss;
	EMISSION = color.rgb * (spiral > 0.5 ? 0.15 : 0.35);
}
