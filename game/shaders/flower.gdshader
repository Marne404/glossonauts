shader_type spatial;
// Blume im Beet, die welken und sich wieder aufrichten kann (flower_bed.gd). Der Stiel biegt sich als Bogen, die Blüte
// bleibt starr am Ende, die Blätter sinken ab. Frische Blumen wiegen sich ein wenig.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform mat4 to_plant;      // Mesh -> Pflanze (y = hoch, Fuß im Ursprung)
uniform mat4 from_plant;
uniform float stem = 0.3;   // bis hier reicht der Stiel (danach die Blüte)
uniform float bend = 0.0;   // so weit neigt sich die Blüte (rad)
uniform float turn = 0.0;   // wohin (rad um y, 0 = +z)
uniform float droop = 0.0;  // Blätter hängen lassen
uniform float tall = 1.0;   // Strecken und Stauchen
uniform float sway = 0.0;
uniform float phase = 0.0;

void vertex() {
	vec3 p = (to_plant * vec4(VERTEX, 1.0)).xyz;
	vec3 n = mat3(to_plant) * NORMAL;
	float a = bend + sin(TIME * 1.7 + phase) * sway;
	float t = turn + sin(TIME * 0.6 + phase) * 0.5 * step(bend, 0.2);
	vec3 dir = vec3(sin(t), 0.0, cos(t));
	// Blätter: außen tiefer
	float leaf = 1.0 - smoothstep(stem * 0.8, stem, p.y);
	p.y = max(p.y - droop * dot(p.xz, p.xz) * leaf * 6.0, min(p.y, 0.012));
	// Mittellinie bis zur Höhe dieses Punktes: unten steif, oben weich
	float s = clamp(p.y / stem, 0.0, 1.0);
	vec2 c = vec2(0.0);
	float ds = s / 6.0;
	for (int i = 0; i < 6; i++) {
		float u = (float(i) + 0.5) * ds;
		float w = a * u * u * (1.6 - 0.6 * u);
		c += vec2(sin(w), cos(w)) * ds * stem;
	}
	float e = a * s * s * (1.6 - 0.6 * s);
	vec3 up = vec3(0.0, cos(e), 0.0) + dir * sin(e);
	vec3 fw = dir * cos(e) - vec3(0.0, sin(e), 0.0);
	float d = dot(p, dir);
	vec3 side = p - vec3(0.0, p.y, 0.0) - dir * d;
	float over = p.y - s * stem;
	float slim = inversesqrt(max(tall, 0.2));
	vec3 q = (vec3(0.0, c.y, 0.0) + dir * c.x) * vec3(1.0, tall, 1.0) + up * over + (fw * d + side) * mix(slim, 1.0, s);
	float nd = dot(n, dir);
	n = up * n.y + fw * nd + (n - vec3(0.0, n.y, 0.0) - dir * nd);
	VERTEX = (from_plant * vec4(q, 1.0)).xyz;
	NORMAL = normalize(mat3(from_plant) * n);
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb * tint.rgb;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}
