shader_type canvas_item;

uniform sampler2D mask_tex : filter_linear, repeat_disable;

void fragment() {
	vec4 flag = texture(TEXTURE, UV);
	float m = texture(mask_tex, UV).a;
	// Brillo heraldico sutil curvo estilo escudo de EU3 PC
	float sheen = smoothstep(0.55, 0.05, distance(UV, vec2(0.32, 0.28))) * 0.14;
	float edge_shade = mix(0.84, 1.0, smoothstep(0.0, 0.35, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y))));
	vec3 col = clamp(flag.rgb * edge_shade + vec3(sheen), 0.0, 1.0);
	COLOR = vec4(col, m * COLOR.a);
}
