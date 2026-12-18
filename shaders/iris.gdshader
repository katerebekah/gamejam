// Room transition: blue-black everywhere outside a circle, with a dithered
// edge, like a lamp's light closing in. ui/screen.gd tweens the radius.
shader_type canvas_item;
render_mode unshaded;

uniform vec2 center = vec2(160.0, 90.0);
uniform float radius = 200.0;
uniform vec2 rect_size = vec2(320.0, 180.0);
uniform float softness = 10.0;
uniform vec4 dark_color : source_color = vec4(0.02, 0.03, 0.06, 1.0);

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 px = floor(UV * rect_size);
	float d = distance(px + 0.5, center);
	float edge = radius <= 0.0 ? 1.0 : clamp((d - (radius - softness)) / softness, 0.0, 1.0);
	int i = int(mod(px.x, 4.0)) + int(mod(px.y, 4.0)) * 4;
	COLOR = edge > (BAYER[i] + 0.5) / 16.0 ? dark_color : vec4(0.0);
}
