shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

#include "res://shaders/atlas_grid.gdshaderinc"

uniform float terrain_mode = 0.0;
uniform sampler2D id_map : filter_nearest, repeat_disable;
uniform sampler2D lut : source_color, filter_nearest, repeat_disable;      // 256x8 RGBA8, modo de mapa
uniform sampler2D occ_lut : source_color, filter_nearest, repeat_disable;  // 256x8 RGBA8, ocupacion
uniform sampler2D ti_lut : filter_nearest, repeat_disable;                 // 256x8 RGBA8, a < 0.5 => TI
uniform sampler2D winter_lut : filter_nearest, repeat_disable;             // 256x8 RGBA8, R = clima, GB = propietario

uniform sampler2D heightmap : filter_linear_mipmap, repeat_disable;
uniform sampler2D water_depth : filter_linear_mipmap, repeat_disable;
uniform sampler2D normalmap : filter_linear_mipmap, repeat_disable;
uniform sampler2D colormap : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D rivers_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D parchment_tile : filter_linear_mipmap, repeat_enable;

uniform vec2 map_size = vec2(5616.0, 2160.0);
uniform float polar_fade_px = 160.0;
uniform int selected_id = -1;
uniform float zoom_detail = 0.5; // 0 = panoramico lejos, 1 = primer plano 3D
uniform float winter_factor = 0.0; // 0.0 en Abr-Oct (mapa 100% identico a Pasada 3), >0 en Nov-Mar

uniform vec4 ti_color : source_color = vec4(0.84, 0.77, 0.63, 1.0);
uniform vec4 ti_edge_color : source_color = vec4(0.91, 0.87, 0.78, 1.0);
uniform vec4 province_border : source_color = vec4(0.169, 0.125, 0.086, 0.68);
uniform vec4 country_border : source_color = vec4(0.133, 0.094, 0.063, 0.96);
uniform vec4 coast_border : source_color = vec4(0.718, 0.675, 0.471, 0.72);
uniform vec4 select_color : source_color = vec4(1.0, 0.90, 0.32, 1.0);

int pid(vec2 p) {
	int mw = max(1, int(map_size.x));
	int px = ((int(floor(p.x)) % mw) + mw) % mw;
	int py = clamp(int(floor(p.y)), 0, max(1, int(map_size.y)) - 1);
	vec2 rg = texelFetch(id_map, ivec2(px, py), 0).rg;
	return int(round(rg.r * 255.0)) + int(round(rg.g * 255.0)) * 256;
}

vec4 lutc(int id) {
	return texelFetch(lut, ivec2(id % 256, id / 256), 0);
}

vec3 province_data(int id) {
	return texelFetch(winter_lut, ivec2(id % 256, id / 256), 0).rgb;
}

vec3 aged_ink(vec3 ink) {
	float lum = dot(ink, vec3(0.299, 0.587, 0.114));
	return mix(ink, vec3(1.09, 1.02, 0.87) * lum, 0.18);
}

vec4 occc(int id) {
	return texelFetch(occ_lut, ivec2(id % 256, id / 256), 0);
}

bool is_ti(int id) {
	return id > 0 && texelFetch(ti_lut, ivec2(id % 256, id / 256), 0).a < 0.5;
}

bool is_sea(int id) {
	return id == 0 || lutc(id).a < 0.17;
}

// Filtro cuadratico separable. Cambian los pesos de forma continua, no
// el recuento de vecinos binarios. Las dos escalas encajan en la costura.
vec3 ti_weights(float t) {
	return vec3(0.5 * (0.5 - t) * (0.5 - t), 0.75 - t * t, 0.5 * (0.5 + t) * (0.5 + t));
}

float ti_filter(vec2 p, float spacing) {
	vec2 cell = floor(p / spacing);
	vec2 t = p / spacing - cell - 0.5;
	vec3 wx = ti_weights(t.x);
	vec3 wy = ti_weights(t.y);
	float sum = 0.0;
	for (int j = 0; j < 3; j++) {
		float row = 0.0;
		for (int i = 0; i < 3; i++) {
			vec2 sample_px = (cell + vec2(float(i), float(j)) - 0.5) * spacing;
			row += is_ti(pid(sample_px)) ? wx[i] : 0.0;
		}
		sum += row * wy[j];
	}
	return sum;
}

void fragment() {
	vec2 p = UV * map_size;
	float atlas_blend = 1.0 - smoothstep(0.08, 0.46, zoom_detail);
	float grid_line = atlas_grid(UV);
	vec2 d = fwidth(p);
	bool terrain = terrain_mode >= 0.5;
	int id = pid(p);
	float outside_px = max(-p.y, p.y - map_size.y);
	bool self_sea = outside_px > 0.0 || is_sea(id);

	// Grano de pergamino cartografico (map_overlay_tile.dds)
	float parch_a = texture(parchment_tile, UV * vec2(34.0, 13.0)).r;
	float parch_b = texture(parchment_tile, UV * vec2(11.0, 4.2) + vec2(0.37, 0.19)).r;
	float grain = clamp(0.5 + (mix(parch_a, parch_b, 0.45) - 0.61) * 5.0, 0.0, 1.0);

	// Contorno fino y halo amplio perturbados por el grano de pergamino.
	vec2 cloud_px = p + (vec2(parch_a, parch_b) - 0.5) * 5.0;
	float ti_raw = mix(ti_filter(cloud_px, 6.0), ti_filter(cloud_px, 12.0), 0.62);
	float ti_blend = smoothstep(0.025, 0.975, ti_raw);
	if (outside_px > 0.0) {
		ti_blend *= 1.0 - smoothstep(0.0, polar_fade_px, outside_px);
	}
	if (self_sea && ti_blend < 0.12) {
		// Cobertura gradual del agua animada sin pasar todo el terreno
		// a la cola transparente ni perder la escritura de profundidad.
		float threshold = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
		if (ti_blend <= threshold * 0.12) {
			discard;
		}
	}

	vec2 ti_offs[8];
	ti_offs[0] = vec2(1.0, 0.0);
	ti_offs[1] = vec2(-1.0, 0.0);
	ti_offs[2] = vec2(0.0, 1.0);
	ti_offs[3] = vec2(0.0, -1.0);
	ti_offs[4] = vec2(0.707, 0.707);
	ti_offs[5] = vec2(-0.707, 0.707);
	ti_offs[6] = vec2(0.707, -0.707);
	ti_offs[7] = vec2(-0.707, -0.707);

	vec4 l = lutc(id);
	float h_val = texture(heightmap, UV).r;
	vec3 nat = texture(colormap, UV).rgb;
	vec3 nm = texture(normalmap, UV).rgb;
	vec3 world_n = normalize(vec3(nm.r * 2.0 - 1.0, max(nm.b * 2.0 - 1.0, 0.12), nm.g * 2.0 - 1.0));

	// Sombreado sutil de pendiente (hillshade adicional para claridad en modo politico)
	vec3 sun_dir = normalize(vec3(-0.62, 0.74, -0.26));
	float ndl = clamp(dot(world_n, sun_dir), 0.0, 1.0);
	float hill_shade = mix(0.65, 1.15, ndl);
	float slope = clamp(1.0 - world_n.y, 0.0, 1.0);

	vec3 info = province_data(id);
	vec3 col = nat;
	if (self_sea) {
		float shallow = texture(water_depth, UV).r * (1.0 - smoothstep(0.0, 20.0, outside_px));
		col = mix(vec3(0.263, 0.447, 0.580), vec3(0.298, 0.549, 0.659), shallow);
		col = mix(col, vec3(0.306, 0.431, 0.557), atlas_blend * 0.82);
	} else {
		float nat_lum = dot(nat, vec3(0.299, 0.587, 0.114));
		float lum_mod = clamp(0.61 + nat_lum * 0.68, 0.70, 1.10);
		if (l.a < 0.45) {
			col = mix(nat * 0.72, l.rgb * lum_mod, 0.42);
		} else if (terrain) {
			vec3 pasture = mix(vec3(0.431, 0.475, 0.231), l.rgb, smoothstep(0.24, 0.56, nat_lum));
			float grass = smoothstep(-0.07, 0.03, nat.g - nat.r) * (1.0 - smoothstep(0.48, 0.72, h_val));
			col = mix(nat, pasture * lum_mod, 0.15 + 0.66 * grass);
			// El canal R vale uno tierra adentro y baja en la franja litoral.
			float sand = 1.0 - smoothstep(0.93, 0.998, texture(water_depth, UV).r);
			col = mix(col, coast_border.rgb, sand * 0.78);
		} else if (l.a < 0.80) {
			col = mix(nat, l.rgb * lum_mod, 0.14);
		} else {
			col = mix(aged_ink(l.rgb) * lum_mod, nat, 0.025 + 0.046 * zoom_detail);
		}
		float snow_peak = smoothstep(0.56, 0.82, h_val) * smoothstep(0.05, 0.30, slope + 0.08);
		col = mix(col, vec3(0.867, 0.886, 0.898), snow_peak * (terrain ? 0.82 : 0.52));
		col *= hill_shade * mix(0.78, 1.22, grain);
		// Compensar la exposicion filmica del escenario sobre los tonos medios.
		col *= terrain ? 0.80 : 0.88;

		// Capa estacional limpia de nieve invernal (SOLO Nov-Mar; winter_factor == 0.0 el resto del ano)
		if (winter_factor > 0.001) {
			float clim_w = info.r;
			// Respaldo alpino/latitudinal suave para cumbres frias
			float alpine_w = smoothstep(0.36, 0.72, h_val) * 0.85 * (1.0 - smoothstep(0.14, 0.46, UV.y));
			float w_base = max(clim_w, alpine_w);
			if (w_base > 0.01) {
				float snow_cov = clamp(w_base * winter_factor * mix(0.78, 1.18, parch_a), 0.0, 0.84);
				vec3 snow_col = vec3(0.867, 0.886, 0.898) * mix(0.84, 1.08, ndl);
				col = mix(col, snow_col, snow_cov * (terrain ? 0.86 : 0.56));
			}
		}

		vec3 paper = vec3(0.831, 0.769, 0.608) * mix(0.82, 1.15, grain);
		col = mix(col, paper, atlas_blend * 0.125);

		// Ambos periodos dividen el ancho del mundo. La fase no depende de la perspectiva.
		vec4 occ = occc(id);
		if (occ.a > 0.5) {
			float phase = (p.x + p.y) / 9.0;
			float aa = clamp((d.x + d.y) / 18.0, 0.012, 0.18);
			float near_stripe = 1.0 - smoothstep(0.22 - aa, 0.22 + aa, abs(fract(phase) - 0.5));
			float far_stripe = 1.0 - smoothstep(0.22 - aa * 0.5, 0.22 + aa * 0.5, abs(fract(phase * 0.5) - 0.5));
			float mask = mix(near_stripe, far_stripe, smoothstep(1.1, 1.7, max(d.x, d.y)));
			col = mix(col, aged_ink(occ.rgb) * lum_mod * hill_shade * 0.88, mask * 0.95);
		}
	}
	col *= 1.0 - 0.19 * grid_line * atlas_blend;

	// Rios vivos anti-aliased con trazo elegante y reflejo especular sutil
	float riv_raw = texture(rivers_mask, UV).r;
	// La máscara ya viene dilatada. Atenuar sus bordes al acercar la cámara.
	if (riv_raw > 0.32 && !self_sea && zoom_detail > 0.25) {
		vec2 texel = 1.0 / vec2(textureSize(rivers_mask, 0));
		float across_x = min(textureLod(rivers_mask, UV + vec2(texel.x, 0.0), 0.0).r, textureLod(rivers_mask, UV - vec2(texel.x, 0.0), 0.0).r);
		float across_y = min(textureLod(rivers_mask, UV + vec2(0.0, texel.y), 0.0).r, textureLod(rivers_mask, UV - vec2(0.0, texel.y), 0.0).r);
		riv_raw = mix(riv_raw, min(riv_raw, min(across_x, across_y)), 0.42 * smoothstep(0.25, 0.8, zoom_detail));
	}
	float riv_bank = smoothstep(0.32, 0.52, riv_raw) * (1.0 - smoothstep(0.52, 0.72, riv_raw));
	float riv_core = smoothstep(0.50, 0.84, riv_raw);
	vec3 river_col = vec3(0.325, 0.584, 0.722) * 0.86;
	float river_active = (!self_sea && ti_blend < 0.65) ? mix(0.32, 0.93, zoom_detail) * (terrain ? 1.0 : 0.75) : 0.0;
	col = mix(col, vec3(0.192, 0.318, 0.392), riv_bank * 0.50 * river_active);
	col = mix(col, river_col, riv_core * river_active);

	// Fronteras de provincias y paises
	float r_pix = clamp(max(d.x, d.y) * 0.75, 0.29, 2.35);
	float prov_hits = 0.0;
	float country_hits = 0.0;
	float coast_hits = 0.0;
	float inner_nat_hits = 0.0;
	float r_glow = mix(8.0, 6.0, atlas_blend);

	if (!self_sea && ti_blend < 0.85) {
		for (int i = 0; i < 8; i++) {
			int nid = pid(p + ti_offs[i] * r_pix);
			if (nid != id) {
				if (is_sea(nid)) {
					coast_hits += 1.0;
				} else {
					if (province_data(nid).gb != info.gb) {
						country_hits += 1.0;
					} else {
						prov_hits += 1.0;
					}
				}
			}
			if (!terrain && l.a > 0.80) {
				int nid2 = pid(p + ti_offs[i] * r_glow);
				if (nid2 != id && !is_sea(nid2) && province_data(nid2).gb != info.gb) {
					inner_nat_hits += 1.0;
				}
			}
		}
		float glow_f = smoothstep(0.0, 3.0, inner_nat_hits);
		vec3 rich_edge = col * 0.65;
		col = mix(col, rich_edge, glow_f);

		// Borde interno fino de provincia
		float pf = clamp(prov_hits / 3.0, 0.0, 1.0);
		if (pf > 0.01) {
			col = mix(col, terrain ? vec3(0.220, 0.165, 0.110) : province_border.rgb, province_border.a * pf * mix(0.30, 1.0, zoom_detail));
		}

		// Contorno costero limpio con leve borde arenoso/tinta
		float cf = clamp(coast_hits / 3.0, 0.0, 1.0);
		if (cf > 0.01) {
			col = mix(col, coast_border.rgb, coast_border.a * cf);
		}

		// Frontera internacional oscura y nitida
		float nf = clamp(country_hits / 2.6, 0.0, 1.0);
		if (nf > 0.01) {
			col = mix(col, terrain ? vec3(0.353, 0.129, 0.094) : country_border.rgb, country_border.a * nf);
		}
	}

	// Resaltado de provincia seleccionada (dorado calido con borde pulsante)
	if (selected_id > 0 && !self_sea && ti_blend < 0.75) {
		if (id == selected_id) {
			float pulse = 0.20 + 0.08 * sin(TIME * 4.0);
			col = mix(col, select_color.rgb, pulse);
		}
		float r_sel = clamp(max(d.x, d.y) * 1.9, 1.2, 4.0);
		float sel_edge = 0.0;
		for (int i = 0; i < 8; i++) {
			int sid = pid(p + ti_offs[i] * r_sel);
			if ((id == selected_id) != (sid == selected_id)) {
				sel_edge += 1.0;
			}
		}
		if (sel_edge > 0.5) {
			col = mix(col, select_color.rgb, clamp(sel_edge / 2.5, 0.0, 1.0));
		}
	}

	// Capa de Terra Incognita estilo pergamino cartografico antiguo con transicion nubosa
	if (ti_blend > 0.005) {
		// Rejilla cartografica sutil (meridianos y paralelos) sobre el pergamino
		vec3 parch_col = ti_color.rgb * mix(0.84, 1.12, grain);
		parch_col = mix(parch_col, parch_col * 0.80, grid_line * mix(0.24, 0.90, atlas_blend));
		// Nube/borde difuminado en la transicion de lo descubierto
		float cloud_rim = sin(ti_blend * 3.14159265);
		parch_col = mix(parch_col, ti_edge_color.rgb * mix(0.92, 1.08, parch_a), cloud_rim * 0.45);
		col = mix(col, parch_col, ti_blend);
	}
	// hill_shade ya aplica las normales. Evitar iluminar dos veces la tinta y el papel.
	ALBEDO = col;
}
