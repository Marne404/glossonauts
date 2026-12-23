// Strahl beim Gießen (scripts/kitchen_fx/giessen.gd). Das Mesh ist ein Rohr der Länge 1 (y = 0 oben bis 1 unten, Radius 1);
// hier wird es auf die Wurfbahn gebogen. Der Node steht an der Öffnung der Flasche, ungedreht.
shader_type spatial;
render_mode cull_back;

uniform vec3 color : source_color = vec3(1.0);
uniform vec3 v0 = vec3(0.0);        // Tempo an der Öffnung
uniform vec3 acc = vec3(0.0, -9.8, 0.0);
uniform float a0 = 0.0;             // Alter der Flüssigkeit am oberen Ende (0 = kommt gerade heraus)
uniform float a1 = 0.0;             // … am unteren Ende
uniform float landed = 0.0;         // 1 = unten angekommen
uniform float radius = 0.008;
uniform float time = 0.0;

void vertex() {
	float s = VERTEX.y;
	float a = mix(a0, a1, s);
	vec3 t = normalize(v0 + acc * a + vec3(0.0, -0.0001, 0.0));
	vec3 side = normalize(cross(t, vec3(0.31, 0.12, 0.94)));
	vec3 up = cross(side, t);
	// oben breiter, fallend dünner, leicht wabernd; das freie Ende ist ein runder Tropfen, das abgerissene läuft spitz zu
	float r = radius * (0.62 + 0.55 * exp(-a * 16.0)) * (1.0 + 0.1 * sin(a * 85.0 - time * 34.0));
	float tip = clamp((1.0 - s) / 0.14, 0.0, 1.0);
	r *= mix(1.35 * sqrt(1.0 - (1.0 - tip) * (1.0 - tip)), 1.0 + 1.5 * pow(1.0 - tip, 3.0), landed);
	r *= mix(1.0, smoothstep(0.0, 0.45, s), step(0.001, a0));
	vec3 n = side * VERTEX.x + up * VERTEX.z;
	VERTEX = v0 * a + 0.5 * acc * a * a + n * r;
	NORMAL = n;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = color * (1.0 - 0.3 * rim);
	ROUGHNESS = 0.12;
	SPECULAR = 0.8;
	EMISSION = color * 0.22;
}
