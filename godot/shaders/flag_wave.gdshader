shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D flag_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float wave_speed = 4.0;
uniform float wave_amp = 0.075;

void vertex() {
	// UV.x = 0 en el asta (fijo), UV.x = 1 en el extremo libre que ondea
	float flex = UV.x * UV.x;
	float w = sin(TIME * wave_speed - UV.x * 5.2 + UV.y * 1.4) * wave_amp * flex;
	VERTEX.z += w;
}

void fragment() {
	vec3 col = texture(flag_tex, UV).rgb * tint_color.rgb;
	// Pliegues suaves de tela mate sin sobreexposicion blanca
	float fold = 0.80 + 0.09 * sin(UV.x * 10.0 - TIME * wave_speed);
	ALBEDO = col * fold;
	ROUGHNESS = 0.88;
	SPECULAR = 0.08;
}
