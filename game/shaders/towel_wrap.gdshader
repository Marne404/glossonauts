// Handtuch über dem Kopf: Haube mit Streifen; rub = Drehen beim Rubbeln, fold = zum Päckchen zusammengelegt.
shader_type spatial;
render_mode cull_disabled;
uniform float rub = 0.0;
uniform float fold = 1.0;
uniform float lift = 0.0;
uniform vec3 mid = vec3(0.0, 1.3, 0.0);
uniform vec3 white : source_color = vec3(0.95, 0.96, 0.97);
uniform vec3 blue : source_color = vec3(0.16, 0.52, 0.78);

void vertex() {
	vec3 p = VERTEX;
	float th = UV.x * 6.2832;
	float wrinkle = sin(th * 6.0 + rub * 5.0) * 0.012 * UV.y + abs(rub) * 0.012 * sin(th * 11.0 + UV.y * 9.0);
	p.xz *= 1.0 + wrinkle * 3.0;
	float a = rub * (0.35 - 0.2 * UV.y);
	p.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p.xz;
	p.y += rub * sin(th) * 0.03;
	vec3 q = mid + (p - mid) * vec3(0.5, 0.17, 0.4);
	VERTEX = mix(p, q, fold);
}

void fragment() {
	float s = fract(UV.y * 5.5);
	float line = smoothstep(0.46, 0.5, s) * (1.0 - smoothstep(0.96, 1.0, s));
	ALBEDO = mix(white, blue, line) * (FRONT_FACING ? 1.0 : 0.75);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	EMISSION = ALBEDO * 0.06;
}
