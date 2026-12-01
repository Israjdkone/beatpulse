shader_type canvas_item;

uniform vec4 slider_border_color : source_color = vec4(1.0);
uniform vec4 slider_track_color : source_color = vec4(0.2, 0.5, 0.9, 1.0);
uniform float track_alpha = 0.18;
uniform float global_alpha = 0.0;
uniform sampler2D slider_body_texture : source_color;
uniform bool use_slider_body_texture = false;

void fragment() {
	vec4 masks = texture(TEXTURE, UV);
	float outer_mask = clamp(masks.r, 0.0, 1.0);
	float inner_mask = clamp(masks.g, 0.0, outer_mask);
	float inner_coverage = inner_mask / max(outer_mask, 0.0001);
	vec4 skin_texture = vec4(1.0);
	if (use_slider_body_texture) {
		skin_texture = texture(slider_body_texture, UV);
	}
	vec3 track_color = slider_track_color.rgb * skin_texture.rgb;
	float track_opacity = track_alpha * slider_track_color.a * skin_texture.a;
	float output_alpha = mix(slider_border_color.a, track_opacity, inner_coverage);
	vec3 output_color = mix(slider_border_color.rgb, track_color, inner_coverage);
	COLOR = vec4(output_color, output_alpha * outer_mask * global_alpha);
}
