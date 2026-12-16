shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D flag_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 cloth : source_color;
uniform bool round_shield;
uniform bool trim;
varying flat float heraldry;

void vertex() {
	// Mallas no indexadas. Superficie 0: manga (144 vertices), luego escudo.
	// Superficie 3: cruz (72) o disco (90), luego el puno de la manga.
	int trim_count = round_shield ? 90 : 72;
	heraldry = (trim ? VERTEX_ID < trim_count : VERTEX_ID >= 144) ? 1.0 : 0.0;
	vec3 local = VERTEX - vec3(-0.14, -0.32, 0.15);
	UV = round_shield ? vec2(VERTEX.z - 0.16, -VERTEX.y - 0.30) / 0.42
		: vec2(dot(local.xz, vec2(0.315, 0.949)) / 0.28, -local.y / 0.41);
	UV += vec2(0.5);
}

void fragment() {
	ALBEDO = mix(cloth.rgb * COLOR.rgb, texture(flag_tex, UV).rgb, heraldry);
	ROUGHNESS = mix(0.82, 0.48, heraldry);
}
