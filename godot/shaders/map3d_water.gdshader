shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://shaders/atlas_grid.gdshaderinc"

uniform float terrain_mode = 0.0;
uniform sampler2D id_map : filter_nearest, repeat_disable;
uniform sampler2D water_depth : filter_linear_mipmap, repeat_disable;    // R=shallow, G=shelf_tint, B=foam
uniform sampler2D water_normal : filter_linear_mipmap, repeat_enable;    // map/terrain/water.png
uniform sampler2D parchment_tile : filter_linear_mipmap, repeat_enable;

uniform vec2 map_size = vec2(5616.0, 2160.0);
uniform int selected_id = -1;
uniform float zoom_detail = 0.5;

uniform vec4 deep_color : source_color = vec4(0.263, 0.447, 0.580, 1.0);
uniform vec4 mid_color : source_color = vec4(0.268, 0.483, 0.616, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.298, 0.549, 0.659, 1.0);
uniform vec4 foam_color : source_color = vec4(0.81, 0.83, 0.73, 1.0);
uniform vec4 select_color : source_color = vec4(1.0, 0.90, 0.35, 1.0);

int pid(vec2 p) {
	int mw = max(1, int(map_size.x));
	int px = ((int(floor(p.x)) % mw) + mw) % mw;
	int py = clamp(int(floor(p.y)), 0, max(1, int(map_size.y)) - 1);
	vec2 rg = texelFetch(id_map, ivec2(px, py), 0).rg;
	return int(round(rg.r * 255.0)) + int(round(rg.g * 255.0)) * 256;
}

void fragment() {
	vec2 p = UV * map_size;
	float atlas_blend = 1.0 - smoothstep(0.08, 0.46, zoom_detail);
	float grid_line = atlas_grid(UV);
	vec3 wd = texture(water_depth, UV).rgb;
	float shallow = wd.r;
	float shelf = wd.g;
	float foam_mask = wd.b;

	// Degradado de profundidad: alta mar azul profundo -> azul medio -> turquesa costero
	vec3 wcol = mix(deep_color.rgb, mid_color.rgb, smoothstep(0.04, 0.52, shallow));
	wcol = mix(wcol, shallow_color.rgb, smoothstep(0.45, 0.95, shallow));
	// Variacion natural de plataforma marina desde colormap_water.dds
	wcol *= mix(0.96, 1.08, shelf);

	// Doble capa de ondas animadas con water_normal.png
	vec2 uv1 = UV * vec2(145.0, 56.0) + vec2(TIME * 0.014, TIME * 0.008);
	vec2 uv2 = UV * vec2(230.0, 89.0) + vec2(-TIME * 0.011, TIME * 0.016);
	vec3 n1 = texture(water_normal, uv1).rgb * 2.0 - 1.0;
	vec3 n2 = texture(water_normal, uv2).rgb * 2.0 - 1.0;
	vec2 wave_xy = (n1.xy + n2.xy) * 0.5;
	float wave_amp = mix(0.22, 0.53, zoom_detail) * (1.0 - 0.92 * atlas_blend);
	vec3 world_n = normalize(vec3(wave_xy.x * wave_amp, 1.0, wave_xy.y * wave_amp));

	// Espuma sutil animada a lo largo de costas e islas
	float surf_wave = 0.5 + 0.5 * sin(foam_mask * 20.0 - TIME * 2.1 + wave_xy.x * 5.0);
	float surf = smoothstep(0.32, 0.94, foam_mask) * mix(0.22, 0.50, surf_wave);
	float shore_rim = smoothstep(0.76, 0.99, foam_mask) * 0.26;
	vec3 foam = mix(foam_color.rgb, vec3(0.718, 0.675, 0.471), terrain_mode * 0.48);
	wcol = mix(wcol, foam, clamp(surf * 0.36 + shore_rim, 0.0, 0.48));

	float grain = texture(parchment_tile, UV * vec2(34.0, 13.0)).r;
	vec3 slate = vec3(0.306, 0.431, 0.557) * clamp(1.0 + (grain - 0.61) * 1.4, 0.86, 1.12);
	wcol = mix(wcol, slate, atlas_blend * 0.82);
	wcol *= 1.0 - 0.21 * grid_line * atlas_blend;

	// Divisiones sutiles de zonas maritimas + resaltado si se selecciona zona maritima
	int id = pid(p);
	vec2 d = vec2(
		length(vec2(dFdx(p.x), dFdy(p.x))),
		length(vec2(dFdx(p.y), dFdy(p.y)))
	);
	float r_pix = clamp(max(d.x, d.y) * 0.95, 0.6, 2.2);
	int nb0 = pid(p + vec2(r_pix, 0.0));
	int nb1 = pid(p - vec2(r_pix, 0.0));
	int nb2 = pid(p + vec2(0.0, r_pix));
	int nb3 = pid(p - vec2(0.0, r_pix));
	if (nb0 != id || nb1 != id || nb2 != id || nb3 != id) {
		wcol = mix(wcol, vec3(0.12, 0.23, 0.30), (1.0 - atlas_blend) * (1.0 - shallow) * 0.32);
	}
	if (selected_id > 0 && id == selected_id) {
		wcol = mix(wcol, select_color.rgb, 0.16 + 0.06 * sin(TIME * 4.0));
	}
	if (selected_id > 0) {
		float r2 = r_pix * 2.0;
		bool edge = ((id == selected_id) != (pid(p + vec2(r2, 0.0)) == selected_id))
				|| ((id == selected_id) != (pid(p - vec2(r2, 0.0)) == selected_id))
				|| ((id == selected_id) != (pid(p + vec2(0.0, r2)) == selected_id))
				|| ((id == selected_id) != (pid(p - vec2(0.0, r2)) == selected_id));
		if (edge) {
			wcol = select_color.rgb;
		}
	}

	vec3 view_n = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	// Fresnel sutil del cielo sobre el oceano en angulos inclinados (sin deslumbramiento en vista cenital)
	float fresnel = pow(1.0 - clamp(dot(view_n, VIEW), 0.0, 1.0), 3.6);
	wcol = mix(wcol, vec3(0.36, 0.58, 0.74), fresnel * mix(0.10, 0.26, zoom_detail));

	// Compensar la suma de luz ambiental y direccional en Compatibility.
	ALBEDO = wcol * vec3(0.64, 0.66, 0.70);
	ROUGHNESS = mix(0.52, 0.26, zoom_detail) + shallow * 0.10 + surf * 0.14;
	SPECULAR = mix(0.12, 0.26, zoom_detail) * (1.0 - atlas_blend);
	METALLIC = 0.03;
	NORMAL = view_n;
}
