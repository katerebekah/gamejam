shader_type canvas_item;
// Shows what the light search draws only inside the light circle, fading at its edge.

uniform vec2 center = vec2(160.0, 66.0);
uniform float radius = 28.0;

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float d = distance(world, center);
	COLOR.a *= 1.0 - smoothstep(radius * 0.6, radius, d);
}
