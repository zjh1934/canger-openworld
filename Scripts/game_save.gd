class_name GameSave extends Resource

## 玩家存档助手。
##
## 上游把存档写进 res://save.tres，但导出后 res:// 是打包进 PCK 的只读路径，
## 手机上根本存不住；而且 .tres 可内嵌 GDScript 子资源，从玩家可写目录
## load() 它会执行 _init()。因此改用 ConfigFile + user://（导出后唯一可写位置）。
## 见 Godot ConfigFile / ResourceSaver 文档与存档系统实践。

const SAVE_PATH := "user://save.cfg"
const SAVE_VERSION := 1
const SECTION := "Save"

## 世界边界（scenes/Main.tscn 的 World Borders），读档时把落点钳回场内。
const BOUNDS_MIN := Vector3(-15.0, 0.5, -5.0)
const BOUNDS_MAX := Vector3(280.0, 5.0, 205.0)
const BOUNDS_MARGIN := 2.0

static func save_state(money: int, total_money: int, position: Vector3, purchases: Array[String]) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, "version", SAVE_VERSION)
	# money 是余额，total_money 是累计收入；两者语义不同，必须分别存。
	cfg.set_value(SECTION, "money", money)
	cfg.set_value(SECTION, "total_money", total_money)
	cfg.set_value(SECTION, "position", position)
	cfg.set_value(SECTION, "purchases", purchases)
	return cfg.save(SAVE_PATH)

static func load_state() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK: return {}
	if int(cfg.get_value(SECTION, "version", 0)) != SAVE_VERSION: return {}

	var pos = cfg.get_value(SECTION, "position", null)
	var safe_pos = clamp_position(pos) if pos is Vector3 else null

	var purchases: Array[String] = []
	var raw = cfg.get_value(SECTION, "purchases", [])
	if raw is Array:
		for x in raw:
			if x is String: purchases.append(x)

	return {
		"money": int(cfg.get_value(SECTION, "money", 0)),
		"total_money": int(cfg.get_value(SECTION, "total_money", 0)),
		"position": safe_pos,
		"purchases": purchases,
	}

static func clamp_position(pos: Vector3) -> Vector3:
	var lo := BOUNDS_MIN + Vector3(BOUNDS_MARGIN, 0.0, BOUNDS_MARGIN)
	var hi := BOUNDS_MAX - Vector3(BOUNDS_MARGIN, 0.0, BOUNDS_MARGIN)
	return Vector3(clampf(pos.x, lo.x, hi.x), clampf(pos.y, lo.y, hi.y), clampf(pos.z, lo.z, hi.z))
