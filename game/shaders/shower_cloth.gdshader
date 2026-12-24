// Duschvorhang, Stoff: Punkte, blaue Borten, und wer dahinter duscht, ist als weicher Schatten zu sehen.
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/shower_curtain.gdshaderinc"

uniform vec3 cloth : source_color = vec3(0.97, 0.965, 0.95);
uniform vec3 dots : source_color = vec3(0.345, 0.651, 0.878);
uniform vec3 metal : source_color = vec3(0.75, 0.78, 0.82);
uniform float edge = 1.33;             // Oberkante des Stoffs
uniform vec4 cap_a[6];                 // Körper dahinter: Kapseln (Welt), a.w = Radius, b.w = Stärke
uniform vec4 cap_b[6];
varying vec3 world;
varying float ring;
varying vec2 at;

void vertex() {
	vec3 n;
	vec3 p = curtain(VERTEX.x, VERTEX.y, n);
	at = VERTEX.xy;
	ring = UV2.x;
	if (ring > 0.5) {
		p.z = 0.0;
		p.xy += UV;
		p.z += VERTEX.z;
	} else {
		NORMAL = n;
	}
	VERTEX = p;
	world = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

float near(vec3 o, vec3 d, vec3 a, vec3 b) {
	vec3 ab = b - a;
	vec3 ao = o - a;
	float e = max(dot(ab, ab), 1e-5);
	float f = dot(ab, ao);
	float c = dot(d, ao);
	float k = dot(d, ab);
	float s = clamp((k * f - c * e) / max(e - k * k, 1e-4), 0.0, 6.0);
	float t = clamp((k * s + f) / e, 0.0, 1.0);
	s = max(dot(d, a + ab * t - o), 0.0);
	return length(o + d * s - a - ab * t);
}

void fragment() {
	if (ring > 0.5) {
		ALBEDO = metal;
		ROUGHNESS = 0.35;
	} else {
		vec2 g = vec2(at.x * full, at.y) / 0.155;
		float row = floor(g.y);
		vec2 q = vec2(fract(g.x + 0.5 * mod(row, 2.0)), fract(g.y)) - 0.5;
		float px = fwidth(at.y / 0.155) + 0.02;
		float dot_ = 1.0 - smoothstep(0.27 - px, 0.27 + px, length(q));
		float hem = smoothstep(edge - 0.05, edge - 0.046, at.y) + 1.0 - smoothstep(0.155, 0.159, at.y);
		if (at.y > edge + 0.1) { dot_ = 0.0; hem = 1.0; }
		dot_ *= step(at.y, edge - 0.06) * step(0.16, at.y);
		vec3 c = mix(cloth, dots, clamp(max(dot_, hem), 0.0, 1.0));
		vec3 d = normalize(world - CAMERA_POSITION_WORLD);
		float sh = 0.0;
		for (int i = 0; i < 6; i++) {
			if (cap_b[i].w > 0.01) {
				float r = cap_a[i].w;
				sh = max(sh, cap_b[i].w * (1.0 - smoothstep(r * 0.72, r * 1.22, near(world, d, cap_a[i].xyz, cap_b[i].xyz))));
			}
		}
		ALBEDO = c * mix(vec3(1.0), vec3(0.55, 0.62, 0.74), sh);
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		EMISSION = ALBEDO * 0.06;
	}
}
