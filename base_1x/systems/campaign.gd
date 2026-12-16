extends RefCounted

const Atlas = preload("res://data/atlas.gd")
const START := "1453-05-30"
const END := "1792-12-31"
const BRANCHES := ["Gobierno", "Producción", "Comercio", "Tierra", "Armada"]
const RATE := [1.0, 2.5, 5.0, 12.0, 25.0]
const MONTHS := ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
const WORKSHOP_COST := 50
const DAY_SECONDS := 86400

var player := ""
var date := Time.get_unix_time_from_datetime_string(START)
var last_date := Time.get_unix_time_from_datetime_string(END)
var paused := true
var speed := 1
var remainder := 0.0
var accounts := {}
var workshops := {} # Province -> completion month, using year * 12 + month.

func _init() -> void:
	for tag: String in Atlas.COUNTRIES:
		accounts[tag] = {"gold":65.0, "mint":0, "focus":1, "levels":[1,1,1,1,1],
			"progress":[0.0,0.0,0.0,0.0,0.0], "inflation":0.0}

func date_text() -> String:
	var d := Time.get_date_dict_from_unix_time(date)
	return "%d %s %d" % [d.day, MONTHS[d.month - 1], d.year]

func month_number() -> int:
	var d := Time.get_date_dict_from_unix_time(date)
	return d.year * 12 + d.month

func annual_base(tag: String) -> int:
	var value := 0
	for id: String in Atlas.LAND:
		if Atlas.LAND[id][1] == tag:
			value += Atlas.LAND[id][2]
			if workshops.has(id) and int(workshops[id]) <= month_number():
				value += 2
	return value

func workshop_price() -> int:
	return ceili(WORKSHOP_COST * (1.0 + float(accounts[player].inflation) / 100.0))

func build_workshop(id: String) -> bool:
	if player.is_empty() or not Atlas.LAND.has(id) or Atlas.LAND[id][1] != player or workshops.has(id):
		return false
	var account: Dictionary = accounts[player]
	var cost := workshop_price()
	if account.gold < cost or account.levels[1] < 1:
		return false
	account.gold -= cost
	workshops[id] = month_number() + 12
	return true

func advance(delta: float) -> bool:
	if player.is_empty() or paused or date >= last_date:
		return false
	remainder += delta * float(RATE[speed - 1])
	var changed := false
	while remainder >= 1.0 and date < last_date:
		remainder -= 1.0
		date += DAY_SECONDS
		changed = true
		var d := Time.get_date_dict_from_unix_time(date)
		if d.day == 1:
			settle_month(d.month == 1)
	if date == last_date:
		paused = true
	return changed

func settle_month(new_year: bool) -> void:
	for tag: String in accounts:
		var a: Dictionary = accounts[tag]
		var base := annual_base(tag)
		var income := base / 12.0
		var share := float(a.mint) / 100.0
		a.gold += income * share
		a.inflation += share / 12.0
		if new_year:
			a.gold += base
		var branch := int(a.focus)
		a.progress[branch] += income * (1.0 - share)
		var threshold := 20.0 * float(a.levels[branch])
		if a.progress[branch] >= threshold:
			a.progress[branch] -= threshold
			a.levels[branch] += 1

func snapshot() -> Dictionary:
	return {"version":1, "player":player, "date":date, "speed":speed,
		"accounts":accounts.duplicate(true), "workshops":workshops.duplicate()}

static func whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floor(value) and value >= minimum and value <= maximum

static func balance(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= 0

func restore(s: Dictionary) -> bool:
	if s.get("version") != 1 or not Atlas.COUNTRIES.has(s.get("player")):
		return false
	var start := Time.get_unix_time_from_datetime_string(START)
	if not whole(s.get("date"), start, last_date) or (int(s.date) - start) % DAY_SECONDS != 0 or not whole(s.get("speed"), 1, 5):
		return false
	if not s.get("accounts") is Dictionary or s.accounts.size() != Atlas.COUNTRIES.size() or not s.get("workshops") is Dictionary:
		return false
	for tag: String in Atlas.COUNTRIES:
		var a: Variant = s.accounts.get(tag)
		if not a is Dictionary or not balance(a.get("gold")) or not balance(a.get("inflation")):
			return false
		if not whole(a.get("mint"), 0, 100) or not whole(a.get("focus"), 0, 4):
			return false
		if not a.get("levels") is Array or not a.get("progress") is Array or a.levels.size() != 5 or a.progress.size() != 5:
			return false
		for i in 5:
			if not whole(a.levels[i], 1, 10000) or not balance(a.progress[i]):
				return false
	for id in s.workshops:
		if not Atlas.LAND.has(id) or not whole(s.workshops[id], 1453 * 12 + 5, 1793 * 12 + 12):
			return false
	player = s.player
	date = int(s.date)
	speed = int(s.speed)
	accounts = s.accounts.duplicate(true)
	workshops = s.workshops.duplicate()
	paused = true
	remainder = 0.0
	return true
