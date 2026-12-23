// Etwas, das gerade geschnitten wird: alles rechts von `hi` (und links von `lo`) ist weg, und wo man hineinsähe, liegt eine
// Schnittfläche. Die gibt es nicht als Mesh: Man sieht dort die Innenseite der Schale, und für jeden ihrer Punkte wird
// gerechnet, wo der Blick durch die Schnittebene geht. Maße: x längs, Unterseite bei y = 0 (siehe kitchen_fx/schneiden.gd).
shader_type spatial;
render_mode cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float vertex_colour = 0.0;
uniform float vertex_srgb = 1.0;
uniform float rough = 0.7;
uniform float spec = 0.35;
uniform mat4 to_item;            // vom Mesh in die Maße des liegenden Dings
uniform mat4 from_item;
uniform float lo = -10.0;
uniform float hi = 10.0;
uniform vec2 half_size = vec2(0.05);   // halbe Höhe, halbe Tiefe
uniform vec3 flesh : source_color = vec3(1.0);
uniform vec3 core : source_color = vec3(1.0);
uniform vec3 rim : source_color = vec3(1.0);
uniform vec3 seed : source_color = vec3(1.0);
uniform int kind = 0;            // 0 glatt, 1 Kerne im Ring, 2 Melone, 3 Zwiebelringe, 4 hohl

varying vec3 at;
varying vec3 eye;
varying vec3 side;

void vertex() {
	at = (to_item * vec4(VERTEX, 1.0)).xyz;
	eye = (to_item * inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	side = normalize((MODELVIEW_MATRIX * from_item * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	if (!OUTPUT_IS_SRGB && vertex_colour > 0.5 && vertex_srgb > 0.5) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	if (at.x > hi || at.x < lo) {
		discard;
	}
	ROUGHNESS = rough;
	SPECULAR = spec;
	if (FRONT_FACING) {
		ALBEDO = albedo.rgb * texture(albedo_tex, UV).rgb * mix(vec3(1.0), COLOR.rgb, vertex_colour);
	} else {
		float plane = eye.x > hi ? hi : lo;
		float t = clamp((plane - eye.x) / (at.x - eye.x + 1e-5), 0.0, 1.0);
		vec3 p = mix(eye, at, t);
		vec2 q = vec2(p.y - half_size.x, p.z) / half_size;
		float r = length(q);
		float a = atan(q.x, q.y);
		vec3 c = mix(core, flesh, smoothstep(0.3, 0.6, r));
		if (kind == 1) {
			float s = abs(fract(a * 1.2732) - 0.5);
			c = mix(c, seed, (1.0 - smoothstep(0.1, 0.2, s)) * (1.0 - smoothstep(0.1, 0.17, abs(r - 0.45))));
		} else if (kind == 2) {
			float ring = r > 0.52 ? 0.68 : 0.36;
			float s = abs(fract(a * (r > 0.52 ? 1.5915 : 0.9549) + ring) - 0.5);
			c = mix(c, seed, (1.0 - smoothstep(0.09, 0.13, s)) * (1.0 - smoothstep(0.045, 0.07, abs(r - ring))));
		} else if (kind == 3) {
			c = mix(c, rim, 0.55 * smoothstep(0.72, 0.95, abs(sin(r * 14.0))));
		} else if (kind == 4) {
			c = mix(seed, flesh, smoothstep(0.7, 0.76, r));
		}
		ALBEDO = mix(c, rim, smoothstep(0.86, 0.93, r) * float(kind != 0 && kind != 4));
		NORMAL = eye.x > hi ? side : -side;
		ROUGHNESS = 0.5;
	}
}
