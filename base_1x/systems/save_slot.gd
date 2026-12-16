extends RefCounted

const Campaign = preload("res://systems/campaign.gd")
const SLOT := "user://tres_costas_v1.json"

static func write(game: Campaign, path := SLOT) -> Error:
	if game.player.is_empty():
		return ERR_UNCONFIGURED
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(game.snapshot(), "", true, true))
	file.flush()
	var status := file.get_error()
	file.close()
	if status != OK:
		return status
	# Retain the preceding valid state if the application stops during replacement.
	if FileAccess.file_exists(path) and read(Campaign.new(), path, false):
		status = DirAccess.rename_absolute(path, path + ".bak")
		if status != OK:
			return status
	return DirAccess.rename_absolute(path + ".tmp", path)

static func read(game: Campaign, path := SLOT, try_backup := true) -> bool:
	for candidate in ([path, path + ".bak"] if try_backup else [path]):
		if FileAccess.file_exists(candidate):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(candidate))
			if parsed is Dictionary and game.restore(parsed):
				return true
	return false
