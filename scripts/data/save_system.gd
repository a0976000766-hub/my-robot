extends RefCounted
## 本機存檔：JSON + 版本欄。M5 後由伺服器管理正式資產，本機僅 LOCAL。

const EquipSystem := preload("res://scripts/data/equipment_system.gd")

const SAVE_VERSION := 2 # M2：裝備實例/背包/已裝備/肩掛解鎖（v1 自動遷移）
const DEFAULT_PATH := "user://save.json"
const PART_IDS: Array[String] = ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r", "backpack"]
const SLOT_COUNT := 17 # 16 基礎槽 + 第 17 肩掛槽（M2 實作裝備）

static func default_data() -> Dictionary:
	var colors := {}
	for pid in PART_IDS:
		colors[pid] = ""
	var slots: Array = []
	for i in SLOT_COUNT:
		slots.append({"slot_id": "slot_%02d" % (i + 1), "equipment_id": ""})
	return EquipSystem.ensure_state({
		"save_version": SAVE_VERSION,
		"player_id": "player_local_001",
		"robot_id": "robot_local_001",
		"robot_name": "初號機",
		"hangar_capacity": 1,
		"part_colors": colors,
		"slots": slots,
		"camera_yaw": 0.6,
		"camera_zoom": 7.5,
	})

static func save_data(data: Dictionary, path: String = DEFAULT_PATH) -> Error:
	data["save_version"] = SAVE_VERSION
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		return ERR_CANT_OPEN
	if dir.file_exists(path.get_file()):
		dir.remove(path.get_file())
	return dir.rename(tmp.get_file(), path.get_file())

static func load_data(path: String = DEFAULT_PATH) -> Dictionary:
	var data := default_data()
	if not FileAccess.file_exists(path):
		return data
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for key in parsed:
			data[key] = parsed[key]
	# 版本遷移：v1 無裝備欄位，ensure_state 補齊並種子起始裝備；不得只靠時間戳覆蓋。
	EquipSystem.ensure_state(data)
	data["save_version"] = SAVE_VERSION
	return data
