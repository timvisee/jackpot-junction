// The supporter pack's Prism trail, GAME.md 10.8, see PrismRibbon: the band a spot across the
// ribbon falls in picks its color, bands[0] at the left of the way the kart goes, and its light
// fades with how far back toward the tail it lies, as an older stretch is; the two outer bands
// fainter by edge, and the whole as strong as the ribbon's color's alpha. Added over the felt,
// unlit. The engine's trail lays its first texture coordinate along it, 0 at the head, and its
// second across it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 bands[6];
uniform float edge;

void fragment() {
	int band = clamp(int(UV.y * 6.0), 0, 5);
	float outer = band == 0 || band == 5 ? edge : 1.0;
	ALBEDO = bands[band];
	ALPHA = COLOR.a * outer * pow(1.0 - clamp(UV.x, 0.0, 1.0), 1.4);
}
