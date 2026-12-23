// Kissen, das nachgibt: Kopf und Hand (Kugeln) drücken eine passende Mulde hinein. Maße in Metern, Ursprung = Mitte des Kissens.
shader_type spatial;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 size = vec3(0.74);
uniform vec4 head = vec4(0.0, 9.0, 0.0, 0.28);
uniform vec4 hand = vec4(0.0, 9.0, 0.0, 0.07);
uniform float bulge = 0.0;

void press(inout vec3 p, inout vec3 n, vec4 s, float soft) {
	vec2 d = p.xz - s.xz;
	float r2 = s.w * s.w - dot(d, d);
	if (r2 <= 0.0) {
		return;
	}
	float y = s.y - sqrt(r2);
	// weicher Rand statt einer Kante
	float h = clamp(0.5 + 0.5 * (p.y - y) / soft, 0.0, 1.0);
	p.y = max(mix(p.y, y, h) - soft * h * (1.0 - h), -0.09 * size.y);
	n = normalize(mix(n, vec3(-d.x, s.y - y, -d.y) / s.w, h * 0.85));
}

void vertex() {
	vec3 p = VERTEX * size;
	vec3 n = normalize(NORMAL / size);
	// was unter dem Kopf weicht, quillt am Rand heraus
	p.xz *= 1.0 + bulge * 0.7;
	if (VERTEX.y > -0.02) {
		press(p, n, head, 0.03);
		press(p, n, hand, 0.03);
	}
	VERTEX = p;
	NORMAL = n;
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 0.6;
}
