// Duschwasser: jeder Tropfen fällt für sich (alles auf der Grafikkarte). Beim Aufdrehen kommt die Front von oben, beim
// Zudrehen fallen die letzten zu Ende. Auf dem Kopf der Figur (head) endet der Fall.
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform float clock = 0.0;
uniform float since_on = 0.0;
uniform float since_off = 9.0;
uniform vec4 head = vec4(0.0, -9.0, 0.0, 0.0);   // im Raum dieses Nodes, w = Radius
uniform float height = 1.8;                       // so tief fallen sie
uniform float fall = 0.46;
uniform vec3 aim = vec3(0.0);                      // dorthin zielt die Brause
varying float light;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;              // Winkel, Radius, Phase, Größe
	float s = fract(clock / fall + c.z);
	float age = s * fall;
	float a = c.x * 6.2832;
	float drop = s * (0.6 + 0.4 * s);
	float r = c.y * mix(0.06, 0.30, drop);
	vec3 p = vec3(cos(a) * r, -height * drop, sin(a) * r);
	p += aim * (1.0 - exp(-7.0 * drop));
	float on = step(age, since_on) * step(since_off, age);
	vec2 h = p.xz - head.xz;
	float dome = head.w * head.w - dot(h, h);
	if (dome > 0.0 && p.y < head.y + sqrt(dome)) on = 0.0;
	float size = on * mix(0.7, 1.2, c.w);
	light = NORMAL.y * 0.5 + 0.5;
	VERTEX = p + VERTEX * vec3(size, size * mix(0.8, 1.5, s), size);
}

void fragment() {
	ALBEDO = mix(vec3(0.42, 0.74, 0.95), vec3(0.9, 0.98, 1.0), light);
	ALPHA = 0.85;
}
