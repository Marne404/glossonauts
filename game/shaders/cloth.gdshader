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

void vertex() {
	vec3 v = VERTEX;
	float down = clamp((0.98 - v.y) / 0.4, 0.0, 1.0);
	down *= down;
	float a = atan(v.x, -v.z);
	v.xz *= 1.0 + (flare + wave * sin(a * 5.0 + phase)) * down;
	float t = twist * down;
	v.xz = mat2(vec2(cos(t), -sin(t)), vec2(sin(t), cos(t))) * v.xz;
	vec3 d0 = v - grab0.xyz;
	vec3 d1 = v - grab1.xyz;
	v += pull0 * exp(-dot(d0, d0) / (grab0.w * grab0.w)) + pull1 * exp(-dot(d1, d1) / (grab1.w * grab1.w));
	// waagerecht hinaus bis auf die Kugel: der Stoff beult sich um den Kopf, statt an ihm zu kleben
	vec3 h = v - head;
	float need = sqrt(max(head_r * head_r - h.y * h.y, 0.0));
	float have = length(h.xz);
	if (have < need) {
		v.xz = head.xz + h.xz / max(have, 0.001) * need;
		NORMAL = normalize(mix(NORMAL, vec3(h.x, h.y * 0.5, h.z) / head_r, 0.5));
	}
	VERTEX = v;
}

void fragment() {
	ALBEDO = color * COLOR.r;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
}
