shader_type spatial;
// Erde im Beet, während gegossen wird (missions/garden_can.gd): dunkel, wo das Wasser schon hingekommen ist.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 dry : source_color = vec4(1.0);
uniform vec4 wet : source_color = vec4(0.5);
uniform float from_x = 0.0;   // nasser Streifen quer übers Beet (Welt)
uniform float to_x = 0.0;
uniform float amount = 0.0;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = at.x + 0.05 * sin(at.z * 19.0 + at.x * 7.0) + 0.03 * sin(at.z * 43.0 - at.x * 23.0);
	float w = amount * smoothstep(from_x - 0.13, from_x + 0.03, x) * (1.0 - smoothstep(to_x - 0.03, to_x + 0.13, x));
	ALBEDO = texture(tex, UV).rgb * mix(dry.rgb, wet.rgb, w);
	ROUGHNESS = mix(0.75, 0.64, w);
	SPECULAR = 0.3;
}
