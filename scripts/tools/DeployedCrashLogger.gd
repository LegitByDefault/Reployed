class_name DeployedCrashLogger
extends Node

const LOG_DIR := "user://logs"
const LOG_PATH := "user://logs/deployed_session.log"
const MAX_LOG_BYTES := 262144 # 256 KB rolling cap

static var _initialized: bool = false

func _ready() -> void:
	init_logger()

static func init_logger() -> void:
	if _initialized:
		return
	_initialized = true
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	_rotate_if_needed()
	log_info("SESSION_START", {
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"version": ProjectSettings.get_setting("application/config/version", "dev")
	})

static func _rotate_if_needed() -> void:
	if not FileAccess.file_exists(LOG_PATH):
		return
	var f := FileAccess.open(LOG_PATH, FileAccess.READ)
	if f and f.get_length() > MAX_LOG_BYTES:
		f.close()
		var bak := LOG_PATH + ".bak"
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(LOG_PATH, bak)

static func log_info(tag: String, data: Dictionary = {}) -> void:
	_write_line("INFO", tag, data)

static func log_warn(tag: String, data: Dictionary = {}) -> void:
	_write_line("WARN", tag, data)

static func log_error(tag: String, message: String, data: Dictionary = {}) -> void:
	var payload := data.duplicate()
	payload["msg"] = message
	_write_line("ERROR", tag, payload)

static func _write_line(level: String, tag: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	var mode := FileAccess.READ_WRITE if FileAccess.file_exists(LOG_PATH) else FileAccess.WRITE
	var f := FileAccess.open(LOG_PATH, mode)
	if f == null:
		return
	f.seek_end()
	var ts := Time.get_datetime_string_from_system(true)
	var line := "[%s] [%s] [%s] %s" % [ts, level, tag, JSON.stringify(data)]
	f.store_line(line)
	f.close()

static func read_recent_log(max_lines: int = 80) -> String:
	if not FileAccess.file_exists(LOG_PATH):
		return "No session log found."
	var f := FileAccess.open(LOG_PATH, FileAccess.READ)
	if f == null:
		return "Failed to open log file."
	var lines := f.get_as_text().split("\n", false)
	f.close()
	var start := maxi(0, lines.size() - max_lines)
	return "\n".join(lines.slice(start))
