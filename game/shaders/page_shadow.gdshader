shader_type canvas_item;
// Weicher Schatten des aufgestellten Blatts auf den Seiten darunter (grammar_book.gd)
uniform vec2 size = vec2(1096.0, 600.0);
uniform float shift = 0.0;    // Mitte der Fläche (Pixel vom Buchrücken)
uniform float edge = 0.0;     // Außenkante des Blatts (Pixel vom Buchrücken, rechts positiv)
uniform float high = 0.0;     // wie hoch sie steht (Pixel)
varying vec2 at;

void vertex() {
	at = (UV - vec2(0.5)) * size;
	at.x += shift;
}

void fragment() {
	float soft = 14.0 + high * 0.35;
	float reach = edge + high * 0.3;
	float a = min(reach, 0.0) - 8.0;
	float b = max(reach, 0.0) + 8.0;
	float m = smoothstep(a - soft, a + soft, at.x) * (1.0 - smoothstep(b - soft, b + soft, at.x));
	float strength = 0.34 * smoothstep(0.0, 90.0, high) * (1.0 - 0.45 * smoothstep(200.0, 560.0, high));
	COLOR = vec4(0.13, 0.12, 0.05, m * strength * COLOR.a);
}
