// Light mask: darkness everywhere except a circle of light.
// PLACEHOLDER: a hard-edged circle. The screen stream owns this file and
// replaces it (soft edge, flicker, amber or warm-white tint).
shader_type canvas_item;

// Circle center and radius in pixels of the masked rect (320x180 screen).
uniform vec2 center = vec2(160.0, 90.0);
uniform float radius = 40.0;
uniform vec2 rect_size = vec2(320.0, 180.0);
uniform vec4 dark_color : source_color = vec4(0.02, 0.03, 0.08, 1.0);

void fragment() {
	float d = distance(UV * rect_size, center);
	COLOR = d < radius ? vec4(0.0) : dark_color;
}
