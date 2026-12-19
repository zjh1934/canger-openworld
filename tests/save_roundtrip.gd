extends SceneTree

## headless 实跑：验证 ConfigFile 存档的往返与边界钳制。
## CI: godot --headless --path . --script res://tests/save_roundtrip.gd

func _initialize() -> void:
	var purchases: Array[String] = ["Knife", "Pistol"]
	var err := GameSave.save_state(123, 456, Vector3(10.0, 0.77, 20.0), purchases)
	if err != OK:
		printerr("save_state failed: ", error_string(err))
		quit(1)
		return

	var s := GameSave.load_state()
	if s.is_empty():
		printerr("load_state returned empty")
		quit(1)
		return

	if int(s["money"]) != 123 or int(s["total_money"]) != 456:
		printerr("balance/total mismatch after roundtrip")
		quit(1)
		return

	var got: Array = s["purchases"]
	if got.size() != 2 or got[0] != "Knife" or got[1] != "Pistol":
		printerr("purchases lost during roundtrip")
		quit(1)
		return

	var pos: Vector3 = s["position"]
	if not ((pos - Vector3(10.0, 0.77, 20.0)).length() < 0.01):
		printerr("position lost during roundtrip")
		quit(1)
		return

	var clamped := GameSave.clamp_position(Vector3(-9999.0, -50.0, 9999.0))
	if clamped.x < GameSave.BOUNDS_MIN.x or clamped.z > GameSave.BOUNDS_MAX.z or clamped.y < GameSave.BOUNDS_MIN.y:
		printerr("clamp_position did not contain the point")
		quit(1)
		return

	print("save roundtrip ok")
	quit(0)
