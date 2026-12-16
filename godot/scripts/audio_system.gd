extends Node
## Autoload de Audio y Musica original de EU3 (Fase 9).
## Reproduce banda sonora OGG en bucle aleatorio + bus separado de SFX y persiste volumen en user://settings.cfg.

const SETTINGS_PATH := "user://settings.cfg"
const MUSIC_PATHS := [
	"res://audio/music/main_theme.ogg",
	"res://audio/music/choose_your_path.ogg",
	"res://audio/music/court_musik.ogg",
	"res://audio/music/mare_atlanticum.ogg",
	"res://audio/music/emperor_lands.ogg",
	"res://audio/music/song_for_merchants.ogg",
]
const SFX_KEYS := [
	"click", "button", "close", "country_select",
	"army_move", "navy_move", "battle_start", "siege_won",
	"declare_war", "peace_signed", "event_popup",
	"send_merchant", "send_colonist", "build_done", "tech_up", "revolt",
]

var music_volume: float = 0.65
var sfx_volume: float = 0.80
var muted: bool = false

var _music_streams: Array[AudioStream] = []
var _sfx_streams: Dictionary = {} # key -> AudioStream
var _music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _last_track_idx: int = -1
var _app_paused: bool = false
var _headless: bool = false


func _ready() -> void:
	_headless = (DisplayServer.get_name() == "headless")
	_setup_buses()
	_load_streams()
	_setup_players()
	load_settings()
	_apply_volumes()
	_connect_game_signals()
	if not _headless and not _music_streams.is_empty():
		play_next_music()


func _setup_buses() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
	if AudioServer.get_bus_index("SFX") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "SFX")


func _load_stream_safe(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is AudioStream:
			return res
	if FileAccess.file_exists(path):
		var s := AudioStreamOggVorbis.load_from_file(path)
		if s != null:
			return s
	return null


func _load_streams() -> void:
	_music_streams.clear()
	for p in MUSIC_PATHS:
		var st := _load_stream_safe(p)
		if st != null:
			_music_streams.append(st)

	_sfx_streams.clear()
	for k in SFX_KEYS:
		var st := _load_stream_safe("res://audio/sfx/%s.ogg" % k)
		if st != null:
			_sfx_streams[k] = st


func _setup_players() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	for i in 6:
		var sp := AudioStreamPlayer.new()
		sp.bus = "SFX"
		add_child(sp)
		_sfx_players.append(sp)


func _connect_game_signals() -> void:
	if GameState == null:
		return
	GameState.game_started.connect(func(_t): play_sfx("country_select"))
	GameState.army_moved.connect(func(_a, _f, _to): play_sfx("army_move"))
	GameState.battles_changed.connect(func():
		if not GameState.battles.is_empty():
			play_sfx("battle_start")
	)
	GameState.siege_ended.connect(func(_r): play_sfx("siege_won"))
	GameState.player_event_triggered.connect(func(_p): play_sfx("event_popup"))


func get_loaded_music_count() -> int:
	return _music_streams.size()


func get_loaded_sfx_count() -> int:
	return _sfx_streams.size()


func play_next_music() -> void:
	if _headless or _music_streams.is_empty() or _app_paused:
		return
	var n := _music_streams.size()
	var idx := 0 if _last_track_idx == -1 else (randi() % n)
	if _last_track_idx >= 0 and n > 1 and idx == _last_track_idx:
		idx = (idx + 1) % n
	_last_track_idx = idx
	_music_player.stream = _music_streams[idx]
	_music_player.play()


func _on_music_finished() -> void:
	if not _app_paused and not _headless:
		play_next_music()


func play_sfx(key: String) -> void:
	if _headless or muted or _app_paused or sfx_volume <= 0.01:
		return
	if not _sfx_streams.has(key) or _sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	p.stream = _sfx_streams[key]
	p.play()


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()
	save_settings()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_volumes()
	save_settings()


func set_muted(m: bool) -> void:
	muted = m
	_apply_volumes()
	save_settings()


func set_app_paused(p: bool) -> void:
	_app_paused = p
	if _music_player != null:
		_music_player.stream_paused = p
	if p:
		for sp in _sfx_players:
			sp.stop()


func _apply_volumes() -> void:
	var mb := AudioServer.get_bus_index("Music")
	var sb := AudioServer.get_bus_index("SFX")
	if mb >= 0:
		AudioServer.set_bus_mute(mb, muted or music_volume <= 0.005)
		AudioServer.set_bus_volume_db(mb, linear_to_db(maxf(0.001, music_volume)))
	if sb >= 0:
		AudioServer.set_bus_mute(sb, muted or sfx_volume <= 0.005)
		AudioServer.set_bus_volume_db(sb, linear_to_db(maxf(0.001, sfx_volume)))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("game", "autosave_enabled", GameState.autosave_enabled if GameState != null else true)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.65)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.80)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))
	if GameState != null:
		GameState.autosave_enabled = bool(cfg.get_value("game", "autosave_enabled", true))
