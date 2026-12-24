// Stoff für lose Kleidung (missions/bedroom_change.gd): weicht dem Kopf aus, folgt den Händen, die daran ziehen, und schwingt beim Drehen.
// Alles im Raum des Meshes; für den Rumpf sind das die Ruhekoordinaten der Figur (Saum ≈ y 0.58, Kragen ≈ y 1.07).
shader_type spatial;
render_mode cull_disabled;

uniform vec3 color : source_color = vec3(1.0);
// Kopf als Kugel (y = oben im Stoff)
uniform vec3 head = vec3(0.0, 50.0, 0.0);
uniform float head_r = 0.3;
// zwei Griffe: Ort und Reichweite, dazu wohin gezogen wird
uniform vec4 grab0 = vec4(0.0, 50.0, 0.0, 0.1);
uniform vec4 grab1 = vec4(0.0, 50.0, 0.0, 0.1);
uniform vec3 pull0 = vec3(0.0);
uniform vec3 pull1 = vec3(0.0);
// der Saum schwingt aus, verdreht sich und schlägt Wellen
uniform float flare = 0.0;
uniform float twist = 0.0;
uniform float wave = 0.0;
uniform float phase = 0.0;
// 1 = Rumpf: heller Latz mit Trägern und Tasche wie an der Figur (scout.gd _build_torso)
uniform float bib = 0.0;
varying vec2 rest;
varying float front;

void vertex() {
	vec3 v = VERTEX;
	float down = clamp((0.98 - v.y) / 0.4, 0.0, 1.0);
	down *= down;
	float a = atan(v.x, -v.z);
	rest = v.xy;
	front = -v.z;
	v.xz *= 1.0 + (flare + wave * sin(a * 5.0 + phase)) * down;
	float t = twist * down;
	v.xz = mat2(vec2(cos(t), -sin(t)), vec2(sin(t), cos(t))) * v.xz;
	vec3 d0 = v - grab0.xyz;
	vec3 d1 = v - grab1.xyz;
	v += pull0 * exp(-dot(d0, d0) / (grab0.w * grab0.w)) + pull1 * exp(-dot(d1, d1) / (grab1.w * grab1.w));
	// waagerecht hinaus bis auf die Kugel: der Stoff beult sich um den Kopf, statt an ihm zu kleben. Von der Mitte des Stoffs aus
	// gerechnet, damit das Halsloch auch bei schrägem Kopf ringsherum liegt; ist der Kopf weit daneben, hört es weich auf
	vec3 h = v - head;
	float side = length(head.xz);
	float need = sqrt(max(head_r * head_r - h.y * h.y, 0.0)) * (1.0 - smoothstep(0.24, 0.36, side));
	if (need > 0.001 && COLOR.g > 0.5) {
		float have = length(v.xz);
		vec2 dir = v.xz / max(have, 0.0001);
		vec2 mid = head.xz * min(1.0, 0.85 * need / max(side, 0.0001));
		float b = dot(dir, mid);
		float out_r = b + sqrt(max(need * need - dot(mid, mid) + b * b, 0.0));
		if (have < out_r) {
			v.xz = dir * out_r;
			NORMAL = normalize(mix(NORMAL, vec3(h.x, h.y * 0.5, h.z) / head_r, 0.5));
		}
	}
	VERTEX = v;
}

void fragment() {
	vec3 c = color * COLOR.r;
	if (bib > 0.5) {
		float th = abs(atan(rest.x, front));
		float y = rest.y;
		float half_w = y > 0.82 ? mix(0.6, 0.45, (y - 0.82) / 0.15) : mix(1.12, 0.6, smoothstep(0.715, 0.82, y));
		float d = max((th - half_w) * 0.24, y - 0.965);
		d = min(d, max(abs(th - mix(0.4, 0.5, (y - 0.94) / 0.1)) * 0.22 - 0.016, abs(y - 1.0) - 0.05));
		float soft = max(fwidth(d), 0.0005);
		float on = 1.0 - smoothstep(-soft, soft, d);
		c = mix(c, mix(color, vec3(1.0), 0.16) * COLOR.r, on);
		// Naht am Rand, dazu die Tasche
		c *= 1.0 - 0.2 * (1.0 - smoothstep(0.002, 0.002 + soft * 1.5, abs(d + 0.004)));
		vec2 q = abs(vec2(rest.x, y - 0.775)) - vec2(0.055, 0.025);
		float k = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.02;
		if (front > 0.0) {
			c = mix(c, color * 0.92, 1.0 - smoothstep(-soft, soft, k));
		}
	}
	ALBEDO = c;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
}
