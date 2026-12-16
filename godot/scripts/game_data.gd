extends Node
## Autoload: carga los datos preprocesados de EU3 (inmutables).

var provinces: Dictionary = {}       # int -> Dictionary
var countries: Dictionary = {}       # tag -> Dictionary
var cultures: Dictionary = {}
var religions: Dictionary = {}
var terrains: Dictionary = {}        # terrain_id -> Dictionary
var units: Dictionary = {}           # unit_id -> Dictionary
var unit_defaults: Dictionary = {}   # tech_group -> {type -> unit_id}
var wars: Array = []                 # guerras activas al inicio
var diplomacy: Dictionary = {}       # historial diplomatico inicial + defines
var diplomacy_history: Dictionary = {} # tratados historicos reales (history/diplomacy/) + gobiernos base
var localisation_es: Dictionary = {}   # localizacion auxiliar limpia UTF-8 en espanol (adjetivos, etc.)
var country_profiles: Dictionary = {}  # perfiles historicos, arquetipos IA y uniformes por pais (common/countries/)
var ai_defines: Dictionary = {}        # constantes autoritativas de IA (common/defines.txt)
var internal_data: Dictionary = {}   # tecnologias, ideas, edificios, religiones, politicas, consejeros
var trade_data: Dictionary = {}      # bienes comerciales, precios, CoTs iniciales y defines
var events: Array = []               # eventos compilados del juego base
var eu4_dhe_events: Array = []
var eu4_historical_flags: Array = []
var eu4_pulses: Dictionary = {}
var eu4_idea_group_events: Dictionary = {}
var eu4_triggered_events: Dictionary = {}
var eu4_disasters: Array = []
var eu4_events_by_id: Dictionary = {}
var eu4_events_by_key: Dictionary = {}
var eu4_disasters_by_key: Dictionary = {}
var eu4_flag_titles: Dictionary = {}
var combat_defines: Dictionary = {}
var authenticity: Dictionary = {}    # clima, HRE, Curia Papal, monarcas y generales del juego base
var meta: Dictionary = {}
var defines: Dictionary = {}
var map_width: int = 0
var map_height: int = 0
var id_bytes: PackedByteArray = PackedByteArray()
var bookmarks_data: Dictionary = {}
var bookmarks: Array = []
var history_timeline: Dictionary = {}
var min_date: Array[int] = [1399, 10, 14]
var max_date: Array[int] = [1821, 1, 1]

const TECH_YEAR_FACTORS := {
	"western": 1.0, "eastern": 0.90, "ottoman": 0.88, "muslim": 0.82,
	"indian": 0.70, "chinese": 0.70, "sub_saharan": 0.35, "new_world": 0.35,
}


func _ready() -> void:
	var data: Variant = _load_json("res://data/bookmarks.json")
	if data is Dictionary:
		bookmarks_data = data
		bookmarks = bookmarks_data.get("bookmarks", [])
		if bookmarks_data.has("start_date"):
			min_date.assign(bookmarks_data["start_date"])
		if bookmarks_data.has("end_date"):
			max_date.assign(bookmarks_data["end_date"])
	var packed: PackedByteArray = FileAccess.get_file_as_bytes("res://data/history_timeline.json.gz")
	if not packed.is_empty():
		var raw: PackedByteArray = packed.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if not raw.is_empty():
			var timeline: Variant = JSON.parse_string(raw.get_string_from_utf8())
			if timeline is Dictionary:
				history_timeline = timeline
	if history_timeline.is_empty():
		push_error("No se pudo leer la cronología histórica.")

	var pj = _load_json("res://data/provinces.json")
	meta = pj["meta"]
	defines = meta.get("defines", {})
	map_width = int(meta["map_width"])
	map_height = int(meta["map_height"])
	for k in pj["provinces"]:
		provinces[int(k)] = pj["provinces"][k]
	countries = _load_json("res://data/countries.json")
	var s = _load_json("res://data/strings.json")
	cultures = s.get("cultures", {})
	religions = s.get("religions", {})
	terrains = _load_json("res://data/terrains.json")
	var uj = _load_json("res://data/units.json")
	units = uj.get("units", {})
	unit_defaults = uj.get("defaults_by_group", {})
	var wj = _load_json("res://data/wars.json")
	if wj is Array:
		wars = wj
	diplomacy = _load_json("res://data/diplomacy.json")
	var dh = _load_json("res://data/diplomacy_history.json")
	if dh is Dictionary:
		diplomacy_history = dh
	var les = _load_json("res://data/localisation_es.json")
	if les is Dictionary:
		localisation_es = les
	var cpj = _load_json("res://data/country_profiles.json")
	if cpj is Dictionary:
		country_profiles = cpj.get("countries", {})
		ai_defines = cpj.get("ai_defines", {})
	internal_data = _load_json("res://data/internal_data.json")
	trade_data = _load_json("res://data/trade_data.json")
	var evj = _load_json("res://data/events.json")
	if evj is Array:
		events = evj
	# Combinar eventos dinasticos/union reales del juego base sin duplicar IDs
	var seen_eids: Dictionary = {}
	for ev_it in events:
		seen_eids[int((ev_it as Dictionary).get("id", -1))] = true
	for dev_it in diplomacy_history.get("dynastic_events", []):
		if dev_it is Dictionary:
			var deid: int = int(dev_it.get("id", -1))
			if deid > 0 and not seen_eids.has(deid):
				events.append(dev_it)
				seen_eids[deid] = true
	_load_eu4_events()
	combat_defines = _load_json("res://data/combat_defines.json")
	var auth_j = _load_json("res://data/authenticity_data.json")
	if auth_j is Dictionary:
		authenticity = auth_j

	var gz := FileAccess.get_file_as_bytes("res://data/province_ids.bin.gz")
	id_bytes = gz.decompress(map_width * map_height * 2, FileAccess.COMPRESSION_GZIP)
	if id_bytes.size() != map_width * map_height * 2:
		push_error("province_ids.bin.gz: tamaño inesperado %d" % id_bytes.size())


func _load_eu4_events() -> void:
	var dhe: Dictionary = _load_json("res://data/eu4_dhe_events.json")
	var pulses: Dictionary = _load_json("res://data/eu4_pulse_events.json")
	var disasters: Dictionary = _load_json("res://data/eu4_disasters.json")
	eu4_dhe_events = dhe["events"]
	eu4_historical_flags = dhe["historical_flags_by_year"]
	eu4_pulses = pulses["pulses"]
	eu4_idea_group_events = pulses["idea_group_events"]
	eu4_triggered_events = pulses["triggered_events"]
	eu4_disasters = disasters["disasters"]
	# Usar los nombres localizados del catálogo en el resumen de efectos.
	for ev: Dictionary in eu4_dhe_events:
		for option: Dictionary in ev["options"]:
			for effect: Dictionary in option["effects"]:
				if effect["op"] in ["set_country_flag", "set_global_flag", "set_province_flag"]:
					eu4_flag_titles[str(effect["val"])] = ev["title"]
	var all_events: Array = eu4_dhe_events.duplicate()
	for pool: Array in eu4_pulses.values():
		all_events.append_array(pool)
	for group: Dictionary in eu4_idea_group_events.values():
		all_events.append_array(group["events"])
	all_events.append_array(eu4_triggered_events.values())
	for d: Dictionary in eu4_disasters:
		eu4_disasters_by_key[str(d["key"])] = d
		all_events.append(d["start_event"])
		all_events.append_array(d["pulse_events"])
		all_events.append(d["end_event"])
	for ev: Dictionary in all_events:
		eu4_events_by_id[int(ev["id"])] = ev
		eu4_events_by_key[str(ev["key"])] = ev


func _load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(txt)
	if data == null:
		push_error("No se pudo leer " + path)
		return {}
	return data


func date_to_int(y: int, m: int, d: int) -> int:
	return y * 10000 + m * 100 + d


func clamp_date(y: int, m: int, d: int) -> Array[int]:
	m = clampi(m, 1, 12)
	d = clampi(d, 1, int(GameClock.DAYS_IN_MONTH[m]))
	var target: int = date_to_int(y, m, d)
	if target < date_to_int(min_date[0], min_date[1], min_date[2]):
		return min_date.duplicate()
	if target > date_to_int(max_date[0], max_date[1], max_date[2]):
		return max_date.duplicate()
	return [y, m, d]


func get_tech_level_for_year(branch: String, year: int, tech_group: String) -> int:
	var groups: Dictionary = internal_data.get("tech_groups", {})
	var group: Dictionary = groups.get(tech_group, {})
	var start_level: int = int(group.get("start_level", 3))
	if year <= 1399:
		return start_level
	var factor: float = float(TECH_YEAR_FACTORS.get(tech_group, group.get("modifier", 1.0)))
	var effective_year: float = 1399.0 + (year - 1399) * factor
	var level: int = start_level
	for entry: Array in history_timeline.get("tech_by_year", {}).get(branch, []):
		if int(entry[1]) <= effective_year:
			level = maxi(level, int(entry[0]))
	return clampi(level, start_level, 60)


func province_at(x: int, y: int) -> int:
	if y < 0 or y >= map_height or map_width <= 0:
		return 0
	var wx := posmod(x, map_width)
	var i := 2 * (y * map_width + wx)
	return id_bytes[i] + id_bytes[i + 1] * 256


func wrap_x_px(x: float) -> float:
	if map_width <= 0:
		return x
	return wrapf(x, 0.0, float(map_width))


func wrap_px(p: Vector2) -> Vector2:
	return Vector2(wrap_x_px(p.x), clampf(p.y, 0.0, float(maxi(0, map_height - 1))))


func wrapped_delta_x(from_x: float, to_x: float) -> float:
	if map_width <= 0:
		return to_x - from_x
	var mw := float(map_width)
	return wrapf((to_x - from_x) + mw * 0.5, 0.0, mw) - mw * 0.5


func wrapped_delta_px(from_px: Vector2, to_px: Vector2) -> Vector2:
	return Vector2(wrapped_delta_x(from_px.x, to_px.x), to_px.y - from_px.y)


func wrapped_distance_px(a: Vector2, b: Vector2) -> float:
	return wrapped_delta_px(a, b).length()


func wrapped_lerp_px(a: Vector2, b: Vector2, t: float) -> Vector2:
	var d := wrapped_delta_px(a, b)
	return Vector2(wrap_x_px(a.x + d.x * t), a.y + d.y * t)


func country_name(tag: String) -> String:
	if countries.has(tag):
		return countries[tag]["name"]
	return tag


func country_names(tags: Array) -> String:
	var names: PackedStringArray = []
	for tag: String in tags:
		names.append(country_name(tag))
	return ", ".join(names)


func country_adjective(tag: String) -> String:
	var adjs: Dictionary = localisation_es.get("adjectives", {})
	if adjs.has(tag) and str(adjs[tag]) != "":
		return str(adjs[tag])
	return country_name(tag)


func culture_name(k: String) -> String:
	return cultures.get(k, k)


func religion_name(k: String) -> String:
	return religions.get(k, k)


func get_land_neighbors(pid: int) -> Array[int]:
	var res: Array[int] = []
	if not provinces.has(pid):
		return res
	for n in provinces[pid].get("neighbors", []):
		var nid := int(n)
		if provinces.has(nid) and provinces[nid].get("type", "") == "land":
			res.append(nid)
	return res


func is_land_neighbor(a: int, b: int) -> bool:
	if not provinces.has(a) or not provinces.has(b):
		return false
	if provinces[b].get("type", "") != "land":
		return false
	for n in provinces[a].get("neighbors", []):
		if int(n) == b:
			return true
	return false


func province_centroid(pid: int) -> Vector2:
	if not provinces.has(pid):
		return Vector2.ZERO
	var cc: Array = provinces[pid].get("centroid", [0.0, 0.0])
	return Vector2(float(cc[0]), float(cc[1]))


func get_unit(unit_id: String) -> Dictionary:
	if units.has(unit_id):
		return units[unit_id]
	return {
		"id": unit_id, "name": unit_id, "type": "infantry", "unit_type": "western",
		"maneuver": 1, "offensive_morale": 1, "defensive_morale": 1,
		"offensive_fire": 0, "defensive_fire": 0, "offensive_shock": 0, "defensive_shock": 0,
	}


func get_province_climate(pid: int) -> String:
	var cl_map: Dictionary = authenticity.get("climate", {})
	var k := str(pid)
	if cl_map.has(k):
		return str(cl_map[k])
	if provinces.has(pid):
		return str(provinces[pid].get("climate", "temperate"))
	return "temperate"


func get_leader_name(tag: String, seed_val: int = 0) -> String:
	var pools: Dictionary = authenticity.get("leader_names", {})
	if pools.has(tag):
		var arr: Array = pools[tag]
		if not arr.is_empty():
			return str(arr[absi(seed_val) % arr.size()])
	var fallback := ["de Córdoba", "de Alba", "von Wallenstein", "de Turenne", "Condé", "Marlborough", "Suvorov", "Sobieski"]
	return fallback[absi(seed_val) % fallback.size()]


func get_default_unit_id(tech_group: String, reg_type: String) -> String:
	var grp := tech_group if tech_group != "" else "western"
	if unit_defaults.has(grp) and unit_defaults[grp].has(reg_type):
		return str(unit_defaults[grp][reg_type])
	if unit_defaults.has("western") and unit_defaults["western"].has(reg_type):
		return str(unit_defaults["western"][reg_type])
	return "western_medieval_infantry" if reg_type == "infantry" else "western_medieval_knights"


func get_province_terrain(pid: int) -> Dictionary:
	var tid: String = str(provinces.get(pid, {}).get("terrain", "plains"))
	if terrains.has(tid):
		return terrains[tid]
	return {"id": tid, "name": "Terreno desconocido", "defence": 0, "movement_cost": 1.0, "attrition": 0, "supply_limit": 4}


func get_terrain_defence(pid: int) -> int:
	return int(get_province_terrain(pid).get("defence", 0))


func get_sea_neighbors(pid: int) -> Array[int]:
	var res: Array[int] = []
	if not provinces.has(pid):
		return res
	for n in provinces[pid].get("neighbors", []):
		var nid := int(n)
		if provinces.has(nid) and provinces[nid].get("type", "") == "sea":
			res.append(nid)
	return res


func is_sea_neighbor(a: int, b: int) -> bool:
	if not provinces.has(a) or not provinces.has(b):
		return false
	if provinces[b].get("type", "") != "sea":
		return false
	for n in provinces[a].get("neighbors", []):
		if int(n) == b:
			return true
	return false


func is_coastal(pid: int) -> bool:
	return bool(provinces.get(pid, {}).get("is_coastal", false))


func is_open_sea(pid: int) -> bool:
	return bool(provinces.get(pid, {}).get("is_open_sea", false))


func province_port_pos(pid: int) -> Vector2:
	if not provinces.has(pid):
		return Vector2.ZERO
	var pp = provinces[pid].get("port_pos")
	if pp is Array and pp.size() >= 2:
		return Vector2(float(pp[0]), float(pp[1]))
	return province_centroid(pid)


func get_default_ship_id(ship_type: String) -> String:
	match ship_type:
		"big_ship":
			return "carrack" if units.has("carrack") else "early_carrack"
		"light_ship":
			return "barque" if units.has("barque") else "caravel"
		"galley":
			return "galley"
		_:
			return "cog"


func get_country_government(tag: String) -> String:
	var cgovs: Dictionary = diplomacy_history.get("country_governments", {})
	if cgovs.has(tag):
		return str(cgovs[tag])
	return str(countries.get(tag, {}).get("government", "feudal_monarchy"))


func get_government_info(gov_id: String) -> Dictionary:
	var govs: Dictionary = diplomacy_history.get("governments", {})
	if govs.has(gov_id):
		return govs[gov_id]
	var is_rep: bool = ("republic" in gov_id) or (gov_id == "bureaucratic_despotism")
	var is_mon: bool = (not is_rep) and (gov_id != "theocratic_government") and (gov_id != "papal_government")
	return {
		"id": gov_id,
		"monarchy": is_mon,
		"republic": is_rep,
		"royal_marriage": is_mon or (gov_id == "noble_republic"),
	}


func get_religion_group(rel_id: String) -> String:
	var rels: Dictionary = internal_data.get("religions", {})
	if rels.has(rel_id):
		return str((rels[rel_id] as Dictionary).get("group", ""))
	if rel_id in ["catholic", "orthodox", "protestant", "reformed"]:
		return "christian"
	if rel_id in ["sunni", "shiite"]:
		return "muslim"
	return rel_id


func get_country_profile(tag: String) -> Dictionary:
	if country_profiles.has(tag):
		return country_profiles[tag]
	return {
		"tag": tag,
		"graphical_culture": "latingfx",
		"color": [140, 120, 90],
		"historical_ideas": [],
		"historical_units": [],
		"archetype": "balanced",
		"historical_goals": ["regional_stability"],
		"uniform_primary": [132, 114, 88],
		"uniform_secondary": [216, 208, 194],
		"uniform_trim": [212, 178, 66],
		"uniform_style": "default",
		"is_hre_elector": false,
		"is_hre_member": false,
	}


func get_ai_define(key: String, default_val: float = 0.0) -> float:
	return float(ai_defines.get(key, default_val))
