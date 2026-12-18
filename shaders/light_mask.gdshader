// Light mask: blue-black darkness everywhere except a circle of light.
// The edge is ordered-dithered in screen pixels so it reads as pixel art, the
// circle darkens in bands toward its edge, and the inside takes a faint tint
// (amber for the candle, warm white for the lamp). ui/screen.gd sets every uniform.
shader_type canvas_item;
render_mode unshaded;

// Circle center and radius in pixels of the masked rect (the 320x180 screen).
uniform vec2 center = vec2(156.0, 62.0);
uniform float radius = 0.0;
uniform vec2 rect_size = vec2(320.0, 180.0);
// Width in pixels of the dithered edge.
uniform float softness = 8.0;
// Pixels the radius wobbles by, for a candle flame. 0 is steady.
uniform float flicker = 0.0;
// Wash style: no circle. The whole room shows under an even dim that is a
// little darker toward the right edge. 0 is clear, 1 is fully dark.
uniform bool wash_mode = false;
// Circle style: how much of the room shows outside the circle, 0 (black) to 1.
uniform float ambient = 0.0;
uniform float wash_dark = 0.0;
uniform vec4 dark_color : source_color = vec4(0.02, 0.03, 0.06, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.25, 0.12);

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 px = floor(UV * rect_size);
	int i = int(mod(px.x, 4.0)) + int(mod(px.y, 4.0)) * 4;
	float threshold = (BAYER[i] + 0.5) / 16.0;
	if (wash_mode) {
		float t = floor(TIME * 8.0) / 8.0;
		float level = wash_dark >= 1.0 ? 1.0 : clamp(wash_dark * (0.6 + 0.7 * UV.x) + flicker * 0.012 * sin(t * 13.0), 0.0, 0.9);
		// Eight dithered steps, so the dim reads as pixel art.
		float q = level * 8.0;
		float a = (floor(q) + (fract(q) > threshold ? 1.0 : 0.0)) / 8.0;
		COLOR = vec4(mix(tint.rgb, dark_color.rgb, clamp(a * 4.0, 0.0, 1.0)), max(a, tint.a));
	} else {
		float r = radius;
		if (r > 0.0) {
			// Two slow sines, stepped 8 times a second, so the flame jumps like a sprite.
			float t = floor(TIME * 8.0) / 8.0;
			r = max(r + flicker * (0.6 * sin(t * 13.0) + 0.4 * sin(t * 7.3 + 1.7)), 0.0);
		}
		float d = distance(px + 0.5, center);
		// 0 well inside the circle, 1 past its edge.
		float edge = r <= 0.0 ? 1.0 : clamp((d - (r - softness)) / softness, 0.0, 1.0);
		if (edge > threshold) {
			COLOR = vec4(dark_color.rgb, 1.0 - ambient);
		} else {
			// Darken in three bands from the middle third outward.
			float shade = clamp((d - r * 0.35) / max(r * 0.65, 1.0), 0.0, 1.0);
			shade = floor(shade * 3.0) / 3.0 * 0.45;
			COLOR = vec4(mix(tint.rgb, dark_color.rgb, shade / 0.45), mix(tint.a, 1.0, shade));
		}
	}
}
