extends Node3D

@onready var map: Node3D = $Map
@onready var army_layer: Node2D = $MapOverlay/ArmyLayer
@onready var camera: Camera3D = $Camera3D
@onready var top_hud: PanelContainer = $UI/TopHUD
@onready var panel: PanelContainer = $UI/ProvincePanel
@onready var battle_panel: PanelContainer = $UI/BattlePanel
@onready var siege_panel: PanelContainer = $UI/SiegePanel
@onready var fleet_panel: PanelContainer = $UI/FleetPanel
@onready var diplomacy_panel: PanelContainer = $UI/DiplomacyPanel
@onready var war_peace_panel: PanelContainer = $UI/WarPeacePanel
@onready var country_panel: PanelContainer = $UI/CountryPanel
@onready var trade_panel: PanelContainer = $UI/TradePanel
@onready var event_popup: PanelContainer = $UI/EventPopup
@onready var menu_save_panel: PanelContainer = $UI/MenuSavePanel
@onready var map_mode_bar: PanelContainer = $UI/MapModeBar
@onready var minimap_panel: PanelContainer = $UI/MinimapPanel
@onready var alert_bar: Control = $UI/AlertBar
@onready var outliner_panel: PanelContainer = $UI/OutlinerPanel
@onready var event_log_panel: PanelContainer = $UI/EventLogPanel
@onready var hre_panel: PanelContainer = $UI/HREPanel
@onready var papacy_panel: PanelContainer = $UI/PapacyPanel
@onready var ledger_panel: PanelContainer = $UI/LedgerPanel
@onready var iconic_notice_panel: PanelContainer = $UI/IconicNoticePanel
@onready var loading_screen: Control = $UI/LoadingScreen
var diplo_offer_panel: PanelContainer
var era_selector_panel: PanelContainer
var lobby_options_panel: PanelContainer
var disaster_panel: PanelContainer
var pause_banner: PanelContainer
var _selected_country_before: String = ""

var selected_id := -1
var selected_army_id := -1
var selected_fleet_id := -1


func _ready() -> void:
	var sun: DirectionalLight3D = get_node_or_null("SunLight") as DirectionalLight3D
	if sun != null:
		sun.look_at_from_position(Vector3(0.0, 100.0, 0.0), Vector3(62.0, 26.0, 26.0), Vector3.UP)
	army_layer.bind_3d(map, camera)
	era_selector_panel = load("res://scripts/era_selector_panel.gd").new()
	era_selector_panel.name = "EraSelectorPanel"
	$UI.add_child(era_selector_panel)
	$UI.move_child(era_selector_panel, top_hud.get_index() + 1)
	era_selector_panel.country_focus_requested.connect(_on_country_focus_requested)
	lobby_options_panel = preload("res://scripts/lobby_options_panel.gd").new()
	lobby_options_panel.name = "LobbyOptionsPanel"
	$UI.add_child(lobby_options_panel)
	disaster_panel = preload("res://scripts/disaster_panel.gd").new()
	disaster_panel.name = "DisasterPanel"
	$UI.add_child(disaster_panel)
	$UI.move_child(disaster_panel, event_popup.get_index())
	top_hud.lobby_options_requested.connect(_on_lobby_options_requested)
	alert_bar.open_disaster_requested.connect(_on_open_disaster)
	event_popup.focus_province_requested.connect(_on_focus_province)
	GameState.scenario_date_changed.connect(_on_scenario_date_changed)
	GameState.returned_to_select.connect(_deselect)
	GameState.state_loaded.connect(_deselect)
	get_viewport().size_changed.connect(_fit_bottom_panels)
	top_hud.resized.connect(_fit_bottom_panels)
	_fit_bottom_panels()
	minimap_panel.bind_3d(map, camera)
	minimap_panel.hre_requested.connect(_on_open_hre)
	minimap_panel.papacy_requested.connect(_on_open_papacy)
	minimap_panel.ledger_requested.connect(_on_open_ledger)
	alert_bar.focus_province_requested.connect(_on_focus_province)
	alert_bar.open_war_requested.connect(_on_open_war_panel)
	alert_bar.open_country_tab_requested.connect(_on_open_country_tab)
	alert_bar.open_trade_cot_requested.connect(_on_open_trade_panel)
	diplo_offer_panel = load("res://scripts/diplo_offer_panel.gd").new()
	diplo_offer_panel.name = "DiploOfferPanel"
	$UI.add_child(diplo_offer_panel)
	_create_pause_banner()
	alert_bar.open_diplo_offer_requested.connect(func():
		if diplo_offer_panel != null:
			diplo_offer_panel.show_next_offer()
	)
	outliner_panel.focus_province_requested.connect(_on_focus_province)
	event_log_panel.focus_province_requested.connect(_on_focus_province)
	hre_panel.focus_province_requested.connect(_on_focus_province)
	iconic_notice_panel.focus_province_requested.connect(_on_focus_province)
	camera.tapped.connect(_on_tapped)
	top_hud.war_panel_requested.connect(_on_open_war_panel)
	top_hud.country_panel_requested.connect(_on_open_country_panel)
	top_hud.menu_requested.connect(_on_open_menu)
	map_mode_bar.map_mode_selected.connect(func(m: int):
		map.set_map_mode(m)
		ensure_scene_3d_alive()
	)
	panel.closed.connect(_on_panel_closed)
	panel.play_requested.connect(_on_play_requested)
	panel.select_army_requested.connect(_on_select_army_requested)
	panel.select_fleet_requested.connect(_on_select_fleet_requested)
	panel.diplomacy_requested.connect(_on_diplomacy_requested)
	panel.recruit_requested.connect(_on_recruit_requested)
	panel.build_ship_requested.connect(_on_build_ship_requested)
	panel.colonize_requested.connect(_on_colonize_requested)
	panel.build_building_requested.connect(_on_build_building_requested)
	panel.send_missionary_requested.connect(_on_send_missionary_requested)
	panel.trade_cot_requested.connect(_on_open_trade_panel)
	diplomacy_panel.open_war_requested.connect(_on_open_war_panel)
	fleet_panel.closed.connect(func(): _select_fleet(-1))
	if "--smoke" in OS.get_cmdline_user_args():
		add_child(load("res://tests/smoke_test.gd").new())
	elif "--gallery" in OS.get_cmdline_user_args():
		add_child(load("res://tests/gallery_capture.gd").new())
	elif "--handsoff" in OS.get_cmdline_user_args():
		add_child(load("res://tests/handsoff_sim.gd").new())
	else:
		GameState.state_loaded.connect(func():
			ensure_scene_3d_alive()
			if loading_screen != null:
				loading_screen.show_splash(randi_range(1, 5), "Partida cargada · %s" % GameClock.format_date(), 1.2)
		)


func _create_pause_banner() -> void:
	pause_banner = PanelContainer.new()
	pause_banner.name = "PauseBanner"
	pause_banner.visible = false
	pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(pause_banner)
	pause_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pause_banner.offset_left = -72
	pause_banner.offset_right = 72
	pause_banner.offset_top = 82
	pause_banner.offset_bottom = 120
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#8F5122")
	style.border_color = Color("#D4A54A")
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	pause_banner.add_theme_stylebox_override("panel", style)
	var title := Label.new()
	title.text = "Pausado"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIAssets.style_heading(title, 21, Color("#F7EDD6"))
	pause_banner.add_child(title)


func _hide_all_bottom_panels() -> void:
	lobby_options_panel.hide()
	disaster_panel.hide()
	panel.hide_panel()
	battle_panel.hide_panel()
	siege_panel.hide_panel()
	fleet_panel.hide_panel()
	diplomacy_panel.hide_panel()
	war_peace_panel.hide_panel()
	country_panel.hide_panel()
	trade_panel.hide_panel()
	menu_save_panel.hide_panel()
	hre_panel.hide_panel()
	papacy_panel.hide_panel()
	ledger_panel.hide_panel()
	ensure_scene_3d_alive()


func ensure_scene_3d_alive() -> void:
	var sun: DirectionalLight3D = get_node_or_null("SunLight") as DirectionalLight3D
	if sun != null:
		sun.visible = true
		sun.light_energy = 1.28
	if camera != null:
		camera.current = true
		camera.near = 0.5
		camera.far = 2000.0
		if camera.has_method("_apply_camera_transform"):
			camera._apply_camera_transform()
	if map != null and map.has_method("ensure_3d_persistence"):
		map.ensure_3d_persistence()
	if map != null and map.units_3d != null:
		map.units_3d.visible = true


func _process(_delta: float) -> void:
	var playing: bool = GameState.mode == GameState.Mode.PLAYING
	var modal: bool = event_popup.visible or diplo_offer_panel.visible or menu_save_panel.visible \
			or hre_panel.visible or papacy_panel.visible or ledger_panel.visible or disaster_panel.visible \
			or lobby_options_panel.visible or loading_screen.visible
	pause_banner.visible = playing and GameClock.paused and not modal
	if pause_banner.visible:
		var banner_y: float = maxf(82.0, top_hud.get_global_rect().end.y + 6.0)
		if alert_bar.visible and alert_bar.row.get_global_rect().end.x >= pause_banner.position.x:
			banner_y = maxf(banner_y, alert_bar.row.get_global_rect().end.y + 4.0)
		pause_banner.position.y = banner_y
	outliner_panel.set_occluded(
		country_panel.visible or diplomacy_panel.visible or trade_panel.visible or event_popup.visible
		or ledger_panel.visible or hre_panel.visible or papacy_panel.visible or menu_save_panel.visible
		or war_peace_panel.visible or disaster_panel.visible or lobby_options_panel.visible
		or diplo_offer_panel.visible
	)
	var bottom_open := panel.visible or battle_panel.visible or siege_panel.visible \
			or fleet_panel.visible or diplomacy_panel.visible or war_peace_panel.visible \
			or country_panel.visible or trade_panel.visible
	var bottom_top: float = get_viewport().get_visible_rect().end.y
	if bottom_open:
		for bottom: Control in [panel, battle_panel, siege_panel, fleet_panel, diplomacy_panel, war_peace_panel, country_panel, trade_panel]:
			if bottom.visible:
				bottom_top = minf(bottom_top, bottom.get_global_rect().position.y)
	if minimap_panel != null:
		minimap_panel.fit_above_panels(bottom_top)
		var limit: float = minimap_panel.position.y if minimap_panel.visible else bottom_top
		outliner_panel.fit_above_minimap(limit)
		# Si ni siquiera cabe el encabezado del resumen, conservar la lista a su lado.
		if minimap_panel.visible and outliner_panel.visible and minimap_panel.get_rect().intersects(outliner_panel.get_rect()):
			minimap_panel.position.x = outliner_panel.position.x - minimap_panel.size.x - 8.0
	if event_log_panel != null:
		event_log_panel.visible = playing and not bottom_open and not modal
	if GameState.mode == GameState.Mode.COUNTRY_SELECT:
		era_selector_panel.visible = not (menu_save_panel.visible or hre_panel.visible or papacy_panel.visible or ledger_panel.visible)
		if era_selector_panel.visible:
			var top_bottom: float = top_hud.get_global_rect().end.y
			era_selector_panel.fit_between(top_bottom, bottom_top)
			if lobby_options_panel.visible:
				_fit_lobby_options(top_bottom, bottom_top)


func _fit_bottom_panels() -> void:
	var window: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if window.x <= 0 or window.y <= 0 or not safe.has_area():
		return
	var left: float = maxf(0.0, safe.position.x * vp.x / window.x)
	var right: float = maxf(0.0, (window.x - safe.end.x) * vp.x / window.x)
	var bottom: float = maxf(0.0, (window.y - safe.end.y) * vp.y / window.y)
	map_mode_bar.offset_right = -10.0 - right
	map_mode_bar.offset_left = map_mode_bar.offset_right - 502.0
	map_mode_bar.offset_top = maxf(80.0, top_hud.get_global_rect().end.y + 6.0)
	map_mode_bar.offset_bottom = map_mode_bar.offset_top + 52.0
	for bar: Control in [panel, battle_panel, siege_panel, fleet_panel, diplomacy_panel, war_peace_panel, country_panel, trade_panel]:
		bar.offset_left = left
		bar.offset_right = -right
		# El panel provincial ya incluye el margen inferior en su contenedor.
		if bar != panel:
			bar.offset_bottom = -bottom
			bar.offset_top = -bottom - bar.get_combined_minimum_size().y


func _fit_lobby_options(top_y: float, bottom_y: float) -> void:
	var top_opt: float = top_y
	if map_mode_bar != null and map_mode_bar.visible:
		top_opt = maxf(top_y, map_mode_bar.get_global_rect().end.y)
	var left: float = era_selector_panel.get_global_rect().end.x
	var right: float = get_viewport().get_visible_rect().end.x
	if minimap_panel.visible:
		var minimap: Rect2 = minimap_panel.get_global_rect()
		# Usar el espacio lateral si permite las cinco opciones en una fila.
		if minimap.position.x - left >= 614.0:
			right = minimap.position.x
		else:
			bottom_y = minf(bottom_y, minimap.position.y)
	lobby_options_panel.fit_bounds(left, top_opt, bottom_y, right)


func _on_lobby_options_requested() -> void:
	if GameState.mode != GameState.Mode.COUNTRY_SELECT:
		return
	if lobby_options_panel.visible:
		lobby_options_panel.hide()
		return
	_hide_all_bottom_panels()
	era_selector_panel.show()
	lobby_options_panel.show_panel()
	_fit_lobby_options(top_hud.get_global_rect().end.y, get_viewport().get_visible_rect().end.y)


func _on_open_disaster() -> void:
	if disaster_panel.visible:
		disaster_panel.hide()
	else:
		_hide_all_bottom_panels()
		disaster_panel.show_panel()


func _on_country_focus_requested(tag: String) -> void:
	if GameState.mode != GameState.Mode.COUNTRY_SELECT or not GameState.countries.has(tag):
		return
	var capital: int = int(GameState.countries[tag].get("capital", 0))
	if capital <= 0 or str(GameState.provinces.get(capital, {}).get("owner", "")) != tag:
		return
	_hide_all_bottom_panels()
	_on_focus_province(capital)
	_show_selected_province(capital)


func _show_selected_province(pid: int) -> void:
	selected_id = pid
	_selected_country_before = str(GameState.provinces.get(pid, {}).get("owner", ""))
	map.set_selected(pid)
	panel.show_province(pid)


func _on_scenario_date_changed(_y: int, _m: int, _d: int) -> void:
	if selected_id > 0:
		var owner: String = str(GameState.provinces.get(selected_id, {}).get("owner", ""))
		if owner == "" or not GameState.countries.has(owner) or not GameState.countries.has(_selected_country_before):
			_deselect()
		else:
			_show_selected_province(selected_id)
	ensure_scene_3d_alive()


func _on_focus_province(pid: int) -> void:
	if pid > 0 and GameData.provinces.has(pid):
		camera.focus_map_px(GameData.province_centroid(pid), maxf(camera.zoom_level, 2.8))


func _on_open_country_tab(tab_idx: int) -> void:
	_hide_all_bottom_panels()
	country_panel.show_panel(tab_idx)


func _on_open_hre() -> void:
	if hre_panel.visible:
		hre_panel.hide_panel()
	else:
		_hide_all_bottom_panels()
		hre_panel.show_panel()


func _on_open_papacy() -> void:
	if papacy_panel.visible:
		papacy_panel.hide_panel()
	else:
		_hide_all_bottom_panels()
		papacy_panel.show_panel()


func _on_open_ledger() -> void:
	if ledger_panel.visible:
		ledger_panel.hide_panel()
	else:
		_hide_all_bottom_panels()
		ledger_panel.show_panel(0)


func _on_play_requested(tag: String) -> void:
	if GameState.start_game(tag) and selected_id > 0:
		panel.show_province(selected_id)


func _on_diplomacy_requested(target_tag: String) -> void:
	_hide_all_bottom_panels()
	diplomacy_panel.show_country(target_tag)


func _on_open_war_panel(war_id: int) -> void:
	_hide_all_bottom_panels()
	war_peace_panel.show_war(war_id)


func _on_open_country_panel() -> void:
	if country_panel.visible:
		country_panel.hide_panel()
	else:
		_hide_all_bottom_panels()
		country_panel.show_panel(0)


func _on_open_trade_panel(cot_pid: int) -> void:
	_hide_all_bottom_panels()
	trade_panel.show_cot(cot_pid)


func _on_open_menu() -> void:
	if menu_save_panel.visible:
		menu_save_panel.hide_panel()
	else:
		_hide_all_bottom_panels()
		menu_save_panel.open_menu()


func _on_build_building_requested(pid: int, building_id: String) -> void:
	if bool(GameState.tech_sys.start_building(GameState, pid, building_id).get("ok", false)) and selected_id == pid:
		panel.show_province(pid)


func _on_send_missionary_requested(pid: int) -> void:
	if bool(GameState.tech_sys.send_missionary(GameState, pid).get("ok", false)) and selected_id == pid:
		panel.show_province(pid)


func _on_recruit_requested(pid: int, reg_type: String) -> void:
	if GameState.recruit_sys.start_recruitment(GameState, pid, reg_type) and selected_id == pid:
		panel.show_province(pid)


func _on_build_ship_requested(pid: int, ship_type: String) -> void:
	if GameState.naval_sys.start_ship_build(GameState, pid, ship_type) and selected_id == pid:
		panel.show_province(pid)


func _on_colonize_requested(pid: int) -> void:
	if GameState.colonial_sys.send_colonist(GameState, GameState.player_tag, pid) and selected_id == pid:
		AudioSystem.play_sfx("send_colonist")
		panel.show_province(pid)


func _on_select_army_requested(army_id: int) -> void:
	fleet_panel.hide_panel()
	_select_army(army_id)


func _on_select_fleet_requested(fleet_id: int) -> void:
	_hide_all_bottom_panels()
	_select_fleet(fleet_id)
	fleet_panel.show_fleet(fleet_id)


func _select_army(army_id: int) -> void:
	selected_army_id = army_id
	if army_id > 0:
		selected_fleet_id = -1
	army_layer.set_selected_army(army_id)
	if map.units_3d != null:
		map.units_3d.set_selected_army(army_id)


func _select_fleet(fleet_id: int) -> void:
	selected_fleet_id = fleet_id
	if fleet_id > 0:
		selected_army_id = -1
	army_layer.set_selected_fleet(fleet_id)
	if map.units_3d != null:
		map.units_3d.set_selected_fleet(fleet_id)


func _on_tapped(screen_pos: Vector2) -> void:
	var id: int = map.pick_screen(camera, screen_pos)

	if GameState.mode == GameState.Mode.PLAYING:
		if selected_fleet_id > 0:
			if id > 0 and GameState.naval_sys.order_move_fleet(GameState, selected_fleet_id, id):
				fleet_panel.show_fleet(selected_fleet_id)
				return
			if id > 0 and not GameState.is_visually_discovered(GameState.player_tag, id):
				return
			_select_fleet(-1)
			fleet_panel.hide_panel()

		if selected_army_id > 0:
			if id > 0 and GameState.army_sys.order_move(GameState, selected_army_id, id):
				if selected_id > 0 and GameState.is_visually_discovered(GameState.player_tag, selected_id):
					panel.show_province(selected_id)
				return
			if id > 0 and not GameState.is_visually_discovered(GameState.player_tag, id):
				return
			_select_army(-1)

		var z: float = camera.get_zoom_scalar()
		var bpid: int = army_layer.pick_battle_at(screen_pos, z)
		if bpid > 0:
			_hide_all_bottom_panels()
			selected_id = bpid
			map.set_selected(bpid)
			battle_panel.show_battle(bpid)
			return

		var spid: int = army_layer.pick_siege_at(screen_pos, z)
		if spid > 0:
			_hide_all_bottom_panels()
			selected_id = spid
			map.set_selected(spid)
			siege_panel.show_siege(spid)
			return

		var fid: int = army_layer.pick_player_fleet_at(screen_pos, z)
		if fid > 0:
			_hide_all_bottom_panels()
			_select_fleet(fid)
			fleet_panel.show_fleet(fid)
			return

		var aid: int = army_layer.pick_player_army_at(screen_pos, z)
		if aid > 0:
			_hide_all_bottom_panels()
			_select_army(aid)
			var apid := int(GameState.armies[aid].get("province_id", -1))
			if apid > 0:
				selected_id = apid
				map.set_selected(apid)
				panel.show_province(apid)
			return

	_hide_all_bottom_panels()
	if id == 0 or id == selected_id:
		_deselect()
		return
	_show_selected_province(id)


func _deselect() -> void:
	_selected_country_before = ""
	selected_id = -1
	_select_army(-1)
	_select_fleet(-1)
	map.set_selected(-1)
	_hide_all_bottom_panels()


func _on_panel_closed() -> void:
	_selected_country_before = ""
	selected_id = -1
	_select_army(-1)
	_select_fleet(-1)
	map.set_selected(-1)


func _has_any_closable_panel_open() -> bool:
	return lobby_options_panel.visible or disaster_panel.visible or menu_save_panel.visible or country_panel.visible or trade_panel.visible \
			or hre_panel.visible or papacy_panel.visible or ledger_panel.visible \
			or diplomacy_panel.visible or war_peace_panel.visible \
			or battle_panel.visible or siege_panel.visible \
			or fleet_panel.visible or panel.visible


func handle_back_request() -> void:
	if event_popup.visible:
		return
	if _has_any_closable_panel_open():
		AudioSystem.play_sfx("close")
		_deselect()
	else:
		_on_open_menu()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			handle_back_request()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if is_instance_valid(camera):
				camera.cancel_gesture()
			if GameState != null and GameState.mode == GameState.Mode.PLAYING:
				GameClock.set_paused(true)
				if what == NOTIFICATION_APPLICATION_PAUSED and GameState.is_ironman():
					GameState.save_sys.save_game(GameState, GameState.ironman_slot)
			if AudioSystem != null:
				AudioSystem.set_app_paused(true)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			if GameClock != null:
				GameClock._accum = 0.0
			if AudioSystem != null:
				AudioSystem.set_app_paused(false)
			ensure_scene_3d_alive()
