extends Node
## Autoload: calendario diario pausable de EU3 con velocidades 1x a 5x.

signal day_passed(year: int, month: int, day: int)
signal month_passed(year: int, month: int)
signal year_passed(year: int)
signal pause_changed(paused: bool)
signal speed_changed(speed: int)

const DAYS_IN_MONTH := [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const MONTH_NAMES := ["", "Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"]
const SPEED_DAYS_PER_SEC := [0.0, 1.0, 2.0, 4.0, 10.0, 0.0] # 5 usa tiempo real de simulación.
const SPEED5_BUDGET_USEC := 9000
const SPEED5_MAX_DAYS_PER_FRAME := 8
const MAX_DAYS_PER_FRAME := 10

var year: int = 1399
var month: int = 10
var day: int = 14
var total_days: int = 0
var paused: bool = true
var speed: int = 1
var _accum: float = 0.0
var _event_pause_active: bool = false
var _was_paused_before_event: bool = false
var last_frame_sim_ms: float = 0.0
var last_frame_days: int = 0
var speed5_max_frame_ms: float = 0.0


func _ready() -> void:
	reset_to_start()


func reset_to_start() -> void:
	var start_str: String = str(GameData.meta.get("start_date", "1399.10.14"))
	var parts := start_str.split(".")
	if parts.size() == 3:
		year = int(parts[0])
		month = int(parts[1])
		day = int(parts[2])
	set_state(year, month, day, 0, 1, true)


func reset_to_date(y: int, m: int, d: int) -> void:
	var date: Array[int] = GameData.clamp_date(y, m, d)
	set_state(date[0], date[1], date[2], 0, 1, true)


func _process(delta: float) -> void:
	last_frame_sim_ms = 0.0
	last_frame_days = 0
	if GameState.mode != GameState.Mode.PLAYING or paused:
		_accum = 0.0
		return
	delta = minf(delta, 0.25)
	var started: int = Time.get_ticks_usec()
	var frame_speed: int = speed
	if frame_speed == 5:
		_accum = 0.0
		# Cada día es indivisible. Reservar el coste del anterior antes de iniciar otro.
		var day_start: int = started
		var peak_cost: int = 0
		while last_frame_days < SPEED5_MAX_DAYS_PER_FRAME and not paused and speed == 5:
			advance_one_day()
			last_frame_days += 1
			var now: int = Time.get_ticks_usec()
			if paused or GameState.mode != GameState.Mode.PLAYING or day == DAYS_IN_MONTH[month]:
				break
			peak_cost = maxi(peak_cost, now - day_start)
			# Evitar que un día barato oculte el coste de los anteriores.
			if now - started + peak_cost + 1000 >= SPEED5_BUDGET_USEC:
				break
			day_start = now
	else:
		_accum += delta * float(SPEED_DAYS_PER_SEC[speed])
		while _accum >= 1.0 - 1.0e-9 and last_frame_days < MAX_DAYS_PER_FRAME and not paused and GameState.mode == GameState.Mode.PLAYING:
			_accum = maxf(0.0, _accum - 1.0)
			advance_one_day()
			last_frame_days += 1
	last_frame_sim_ms = float(Time.get_ticks_usec() - started) / 1000.0
	if frame_speed == 5:
		speed5_max_frame_ms = maxf(speed5_max_frame_ms, last_frame_sim_ms)


func advance_one_day() -> void:
	day += 1
	total_days += 1
	var month_changed := false
	var year_changed := false
	if day > DAYS_IN_MONTH[month]:
		day = 1
		month += 1
		month_changed = true
		if month > 12:
			month = 1
			year += 1
			year_changed = true
	day_passed.emit(year, month, day)
	if month_changed:
		month_passed.emit(year, month)
	if year_changed:
		year_passed.emit(year)


func advance_days(count: int) -> void:
	for i in count:
		advance_one_day()


func set_paused(v: bool) -> void:
	_accum = 0.0
	if GameState.pending_player_event.is_empty():
		_event_pause_active = false
	elif not v:
		return
	if paused == v:
		return
	paused = v
	pause_changed.emit(paused)


func toggle_pause() -> void:
	set_paused(not paused)


func push_event_pause() -> void:
	if _event_pause_active:
		return
	_was_paused_before_event = paused
	set_paused(true)
	_event_pause_active = true


func pop_event_pause() -> void:
	if _event_pause_active and GameState.pending_player_event.is_empty():
		_event_pause_active = false
		set_paused(_was_paused_before_event)


func speed_up() -> void:
	set_speed(speed + 1)


func speed_down() -> void:
	set_speed(maxi(1, speed - 1))


func set_speed(s: int) -> void:
	_accum = 0.0
	if s == 0:
		set_paused(true)
		return
	var clamped := clampi(s, 1, 5)
	if speed == clamped:
		return
	speed = clamped
	speed_changed.emit(speed)


func set_state(y: int, m: int, d: int, t_days: int, spd: int, is_paused: bool = true) -> void:
	year = y
	month = clampi(m, 1, 12)
	day = clampi(d, 1, DAYS_IN_MONTH[month])
	total_days = maxi(0, t_days)
	speed = clampi(spd, 1, 5)
	paused = is_paused or spd == 0
	_accum = 0.0
	_event_pause_active = false
	_was_paused_before_event = false
	last_frame_sim_ms = 0.0
	last_frame_days = 0
	speed5_max_frame_ms = 0.0
	pause_changed.emit(paused)
	speed_changed.emit(speed)


func format_date() -> String:
	var mname: String = MONTH_NAMES[month] if month >= 1 and month <= 12 else str(month)
	return "%d %s %d" % [day, mname, year]
