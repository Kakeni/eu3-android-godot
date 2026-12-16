extends PanelContainer
## Outliner clasico de EU3 PC en el borde derecho (plegable para pantalla tactil):
## Agrupa tus ejercitos, flotas, asedios activos, construcciones y agentes/mercaderes;
## tocar cualquier elemento centra suavemente la Camera3D en su provincia.

signal focus_province_requested(pid: int)

var _occluded: bool = false
var expanded: bool = false
var toggle_btn: Button
var scroll: ScrollContainer
var list_box: VBoxContainer
var _items_count: int = 0


func _ready() -> void:
	add_to_group("ui_block")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.088, 0.062, 0.93)
	sb.border_width_left = 2; sb.border_width_top = 2; sb.border_width_right = 2; sb.border_width_bottom = 2
	sb.border_color = Color(0.76, 0.61, 0.28, 0.94)
	sb.corner_radius_top_left = 6; sb.corner_radius_top_right = 6; sb.corner_radius_bottom_left = 6; sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 6; sb.content_margin_right = 6; sb.content_margin_top = 5; sb.content_margin_bottom = 6
	add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	add_child(vb)

	toggle_btn = Button.new()
	toggle_btn.text = "Resumen ◂"
	var ic := UIAssets.auth_tex("button_outliner.png")
	if ic != null:
		UIAssets.set_btn_icon(toggle_btn, ic, 22)
	toggle_btn.custom_minimum_size = Vector2(124, 34)
	toggle_btn.add_theme_font_size_override("font_size", 12)
	UIAssets.style_gold_btn(toggle_btn)
	toggle_btn.pressed.connect(toggle_expanded)
	vb.add_child(toggle_btn)

	scroll = ScrollContainer.new()
	scroll.visible = false
	scroll.custom_minimum_size = Vector2(226, 60)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 3)
	scroll.add_child(list_box)

	GameState.game_started.connect(func(_t): refresh())
	GameState.state_loaded.connect(refresh)
	GameState.returned_to_select.connect(func():
		set_expanded(false)
		refresh()
	)
	GameState.armies_changed.connect(_request_refresh)
	GameState.fleets_changed.connect(_request_refresh)
	GameState.sieges_changed.connect(_request_refresh)
	GameState.internal_changed.connect(_request_refresh)
	GameState.trade_changed.connect(_request_refresh)
	GameState.recruitment_changed.connect(_request_refresh)
	set_process(false)

	_apply_layout()
	get_viewport().size_changed.connect(_apply_layout)
	refresh()


func _apply_layout() -> void:
	var win_sz := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var vp := get_viewport_rect().size
	var rpad := 10.0
	var tpad := 138.0
	if win_sz.x > 0 and win_sz.y > 0 and vp.x > 0 and vp.y > 0:
		var sx := vp.x / float(win_sz.x)
		var sy := vp.y / float(win_sz.y)
		rpad = maxf(10.0, float(win_sz.x - (safe.position.x + safe.size.x)) * sx + 6.0)
		tpad = maxf(138.0, float(safe.position.y) * sy + 132.0)
	offset_right = -rpad
	offset_top = tpad
	if expanded:
		offset_left = -rpad - 242.0
		offset_bottom = tpad + 308.0
	else:
		offset_left = -rpad - 138.0
		offset_bottom = tpad + 46.0


func toggle_expanded() -> void:
	set_expanded(not expanded)
	AudioSystem.play_sfx("click")


func fit_above_minimap(top: float) -> void:
	if expanded:
		var limit := clampf(top - 8.0, offset_top + 116.0, 446.0)
		if not is_equal_approx(offset_bottom, limit):
			offset_bottom = limit


func set_expanded(val: bool) -> void:
	expanded = val
	if scroll != null:
		scroll.visible = expanded
	if toggle_btn != null:
		toggle_btn.text = "Resumen ▾" if expanded else "Resumen ◂"
	_apply_layout()
	if expanded:
		refresh()


func _add_section(title: String) -> void:
	var l := Label.new()
	l.text = title
	UIAssets.style_heading(l, 12, UIAssets.COLOR_GOLD_TEXT)
	list_box.add_child(l)


func _add_entry(txt: String, pid: int, icon_tex: Texture2D = null) -> void:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 28)
	b.add_theme_font_size_override("font_size", 11)
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if icon_tex != null:
		UIAssets.set_btn_icon(b, icon_tex, 16)
	UIAssets.style_dark_btn(b)
	b.pressed.connect(func():
		AudioSystem.play_sfx("click")
		if pid > 0:
			focus_province_requested.emit(pid)
	)
	list_box.add_child(b)
	_items_count += 1


func set_occluded(value: bool) -> void:
	if _occluded == value:
		return
	_occluded = value
	refresh()


func _request_refresh() -> void:
	if expanded:
		set_process(true)


func _process(_delta: float) -> void:
	set_process(false)
	if expanded:
		refresh()


func refresh() -> void:
	visible = not _occluded and GameState.mode == GameState.Mode.PLAYING and GameState.player_tag != ""
	if not visible or list_box == null or not expanded:
		return
	for ch: Node in list_box.get_children():
		list_box.remove_child(ch)
		ch.queue_free()
	_items_count = 0
	var tag := GameState.player_tag

	# 1) Asedios activos
	var sieges_shown := false
	for spid_v in GameState.sieges:
		var sg: Dictionary = GameState.sieges[spid_v]
		if str(sg.get("besieger_tag", "")) == tag or str(sg.get("defender_tag", "")) == tag:
			if not sieges_shown:
				_add_section("ASEDIOS ACTIVOS")
				sieges_shown = true
			var spid := int(spid_v)
			var pn := str(GameData.provinces.get(spid, {}).get("name", ""))
			var pct := GameState.siege_sys.get_siege_progress_pct(sg)
			_add_entry("%s (%d%%)" % [pn, pct], spid, UIAssets.auth_tex("outliner_siege.png"))

	# 2) Ejercitos propios
	var armies_shown := false
	for aid_v in GameState.armies:
		var a: Dictionary = GameState.armies[aid_v]
		if str(a.get("owner", "")) != tag:
			continue
		if not armies_shown:
			_add_section("EJÉRCITOS")
			armies_shown = true
		var pid: int = int(a.get("province_id", -1))
		var carrier: Dictionary = GameState.fleets.get(int(a.get("embarked_fleet_id", -1)), {})
		if not carrier.is_empty():
			var port: int = int(carrier.get("docked_province", -1))
			pid = port if port > 0 else int(carrier["province_id"])
		var pn: String = str(GameData.provinces.get(pid, {}).get("name", ""))
		if not carrier.is_empty():
			pn = "A bordo · " + pn
		var tr := int(a.get("troops", 0))
		var t_str := "%.1fk" % (float(tr) / 1000.0) if tr >= 1000 else str(tr)
		_add_entry("%s · %s" % [t_str, pn], pid, UIAssets.icon("manpower"))

	# 3) Flotas propias
	var fleets_shown := false
	for fid_v in GameState.fleets:
		var fl: Dictionary = GameState.fleets[fid_v]
		if str(fl.get("owner", "")) != tag:
			continue
		if not fleets_shown:
			_add_section("FLOTAS")
			fleets_shown = true
		var loc := int(fl["docked_province"]) if int(fl["docked_province"]) > 0 else int(fl["province_id"])
		var pn := str(GameData.provinces.get(loc, {}).get("name", ""))
		_add_entry("⚓ %d barcos · %s" % [int(fl.get("ship_count", 0)), pn], loc, UIAssets.icon("unit_big_ship"))

	# 4) Edificios y reclutamiento en curso
	var build_shown := false
	for pid_v in GameState.building_queue:
		var bq: Dictionary = GameState.building_queue[pid_v]
		if str(bq.get("owner", "")) != tag:
			continue
		if not build_shown:
			_add_section("CONSTRUCCIÓN")
			build_shown = true
		var pid := int(pid_v)
		var rem := maxi(1, int(bq.get("days_total", 360)) - int(bq.get("days_elapsed", 0)))
		_add_entry("%s (%dd)" % [str(GameData.provinces.get(pid, {}).get("name", "")), rem], pid, UIAssets.icon("hammer"))

	# 5) Mercaderes en Centros de Comercio y Misioneros
	var ag_shown := false
	for cid_v in GameState.cots:
		var cot: Dictionary = GameState.cots[cid_v]
		var m_cnt := int((cot.get("merchants", {}) as Dictionary).get(tag, 0))
		if m_cnt > 0:
			if not ag_shown:
				_add_section("AGENTES Y COMERCIO")
				ag_shown = true
			var cid := int(cid_v)
			_add_entry("%s (%d merc.)" % [str(GameData.provinces.get(cid, {}).get("name", "")), m_cnt], cid, UIAssets.icon("merchant"))
	for pid_v in GameState.missionaries_active:
		var mi: Dictionary = GameState.missionaries_active[pid_v]
		if str(mi.get("owner", "")) == tag:
			if not ag_shown:
				_add_section("AGENTES Y COMERCIO")
				ag_shown = true
			var pid := int(pid_v)
			_add_entry("Misionero: %s" % str(GameData.provinces.get(pid, {}).get("name", "")), pid, UIAssets.icon("missionary"))


func get_item_count() -> int:
	return _items_count
