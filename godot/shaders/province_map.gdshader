shader_type canvas_item;

uniform sampler2D id_map : filter_nearest, repeat_disable;
uniform sampler2D lut : filter_nearest, repeat_disable;     // 256x8 RGBA8, owner
uniform sampler2D occ_lut : filter_nearest, repeat_disable; // 256x8 RGBA8, alfa > 0.5 => ocupada
uniform sampler2D ti_lut : filter_nearest, repeat_disable;  // 256x8 RGBA8, alfa < 0.5 => Terra Incognita
uniform vec2 map_size = vec2(5616.0, 2160.0);
uniform int selected_id = -1;
uniform vec4 sea_color : source_color = vec4(0.17, 0.33, 0.55, 1.0);
uniform vec4 ti_color : source_color = vec4(0.84, 0.79, 0.68, 1.0);
uniform vec4 province_border : source_color = vec4(0.0, 0.0, 0.0, 0.35);
uniform vec4 country_border : source_color = vec4(0.0, 0.0, 0.0, 0.85);
uniform vec4 select_color : source_color = vec4(1.0, 0.95, 0.4, 1.0);
uniform float border_px = 1.0;

int pid(vec2 p) {
	ivec2 c = clamp(ivec2(floor(p)), ivec2(0), ivec2(map_size) - ivec2(1));
	vec2 rg = texelFetch(id_map, c, 0).rg;
	return int(round(rg.r * 255.0)) + int(round(rg.g * 255.0)) * 256;
}

vec4 lutc(int id) {
	return texelFetch(lut, ivec2(id % 256, id / 256), 0);
}

vec4 occc(int id) {
	return texelFetch(occ_lut, ivec2(id % 256, id / 256), 0);
}

bool is_ti(int id) {
	return id > 0 && texelFetch(ti_lut, ivec2(id % 256, id / 256), 0).a < 0.5;
}

vec4 base_color(int id) {
	vec4 l = lutc(id);
	if (id == 0 || l.a < 0.17) {
		return sea_color;
	}
	return vec4(l.rgb, 1.0);
}

bool is_sea(int id) {
	return id == 0 || lutc(id).a < 0.17;
}

void fragment() {
	vec2 p = UV * map_size;
	vec2 d = max(fwidth(p) * border_px, vec2(0.001));
	int id = pid(p);
	bool ti = is_ti(id);
	vec4 base = ti ? ti_color : base_color(id);
	vec4 col = base;

	if (ti) {
		// Textura sutil de pergamino para Terra Incognita
		float wave = sin(p.x * 0.04) * cos(p.y * 0.04) * 0.03;
		col.rgb += vec3(wave);
	} else {
		// Franjas diagonales de ocupacion si controller != owner
		vec4 occ = occc(id);
		if (occ.a > 0.5 && !is_sea(id)) {
			float stripe_w = max(6.0, d.x * 5.0);
			float stripe = fract((p.x + p.y) / stripe_w);
			if (stripe < 0.45) {
				col.rgb = mix(occ.rgb, vec3(0.05), 0.12);
			}
		}
	}

	int nb[4];
	nb[0] = pid(p + vec2(d.x, 0.0));
	nb[1] = pid(p - vec2(d.x, 0.0));
	nb[2] = pid(p + vec2(0.0, d.y));
	nb[3] = pid(p - vec2(0.0, d.y));

	// Borde de provincia / pais / frontera de Terra Incognita
	float border = 0.0;
	float strong = 0.0;
	for (int i = 0; i < 4; i++) {
		if (nb[i] != id) {
			bool nti = is_ti(nb[i]);
			if (ti && nti) {
				continue;
			}
			border = 1.0;
			if (ti != nti) {
				strong = 1.0;
			} else {
				vec4 o = base_color(nb[i]);
				if (!is_sea(id) && !is_sea(nb[i]) && distance(o.rgb, base.rgb) > 0.01) {
					strong = 1.0;
				}
			}
		}
	}
	if (border > 0.5) {
		vec4 bc = strong > 0.5 ? country_border : province_border;
		col.rgb = mix(col.rgb, bc.rgb, bc.a);
	}

	// Resaltado de la provincia seleccionada
	if (selected_id > 0) {
		if (id == selected_id) {
			col.rgb = mix(col.rgb, vec3(1.0), 0.3 + 0.1 * sin(TIME * 4.0));
		}
		vec2 d2 = d * 2.0;
		int e[4];
		e[0] = pid(p + vec2(d2.x, 0.0));
		e[1] = pid(p - vec2(d2.x, 0.0));
		e[2] = pid(p + vec2(0.0, d2.y));
		e[3] = pid(p - vec2(0.0, d2.y));
		bool edge = false;
		for (int i = 0; i < 4; i++) {
			if ((id == selected_id) != (e[i] == selected_id)) {
				edge = true;
			}
		}
		if (edge) {
			col.rgb = select_color.rgb;
		}
	}
	COLOR = vec4(col.rgb, 1.0);
}
