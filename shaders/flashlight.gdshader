shader_type canvas_item;

uniform vec2 centro = vec2(0.5);
uniform float radio = 150.0;
uniform float oscuridad_centro = 0.0;

void fragment() {
	float distancia = length((UV - centro) / SCREEN_PIXEL_SIZE);
	float borde = smoothstep(radio * 0.7, radio, distancia);
	COLOR = vec4(0.0, 0.0, 0.0, mix(oscuridad_centro, 1.0, borde));
}
