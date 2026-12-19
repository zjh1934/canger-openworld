extends Node

## 设置真相来源。存档后的设置必须「立即生效」，而不只是写进文件等下次启动。
signal settings_changed

const SETTINGS_PATH = "user://settings.cfg"
const MASTER_BUS := "Master"

var shadows_enabled: bool = true
var use_sky_shader: bool = false
var master_volume: float = 1.0

func _ready():
	load_settings()
	apply_master_volume()

func load_settings():
	var config = ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		shadows_enabled = config.get_value("Video", "shadows_enabled", true)
		use_sky_shader = config.get_value("Video", "use_sky_shader", false)
		master_volume = clampf(float(config.get_value("Audio", "master_volume", 1.0)), 0.0, 1.0)
	else:
		# Defaults for mobile: shadow on for the realistic lighting path,
		# can be switched off in the in-game options menu for low-end devices.
		shadows_enabled = true
		use_sky_shader = false
		master_volume = 1.0

func save_settings():
	master_volume = clampf(master_volume, 0.0, 1.0)
	var config = ConfigFile.new()
	config.set_value("Video", "shadows_enabled", shadows_enabled)
	config.set_value("Video", "use_sky_shader", use_sky_shader)
	config.set_value("Audio", "master_volume", master_volume)
	config.save(SETTINGS_PATH)
	apply_master_volume()
	settings_changed.emit()

## 音量滑块是线性 0..1，音频总线用 dB。linear_to_db(0) 为 -inf，
## 因此钳到 0.001（-60dB）并对 0 显式静音。见 Godot 音频总线文档。
func apply_master_volume() -> void:
	var idx := AudioServer.get_bus_index(MASTER_BUS)
	if idx < 0: return
	var v := clampf(master_volume, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))
