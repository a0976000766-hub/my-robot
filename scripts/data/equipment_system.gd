extends RefCounted
## M2 裝備系統邏輯（純資料操作，可 headless 測試）：
## 穿脫、相容檢查（槽類型/骨架掛載/尺寸/重量/能源/綁定/肩掛解鎖）、背包與暫存獎勵、綁定與解綁。
## 正式付費/鑽石由伺服器管理（PENDING）；本機僅用 diamonds_local_test 測試值，不得混入正式帳號。

const Catalog := preload("res://scripts/data/equipment_catalog.gd")

const INVENTORY_CAPACITY := 30
const SHOULDER_UNLOCK_COST := 50 # 本機測試鑽石
const UNBIND_COST := 20 # 本機測試鑽石

## 確保存檔具備 M2 欄位（v1 遷移）：裝備實例、背包、已裝備、肩掛解鎖、骨架、暫存獎勵。
static func ensure_state(data: Dictionary) -> Dictionary:
	if not data.has("frame_id"):
		data["frame_id"] = "standard"
	if not data.has("shoulder_unlocked"):
		data["shoulder_unlocked"] = false
	if not data.has("diamonds_local_test"):
		data["diamonds_local_test"] = 100
	if not data.has("pending_rewards"):
		data["pending_rewards"] = []
	if not data.has("equipped"):
		data["equipped"] = {}
	if not data.has("inventory"):
		data["inventory"] = []
	if not data.has("inventory_capacity"):
		data["inventory_capacity"] = INVENTORY_CAPACITY # M4 背包可擴充
	if not data.has("equipment_instances"):
		data["equipment_instances"] = {}
		_seed_starter(data)
	_sync_slots_array(data)
	return data

static func _seed_starter(data: Dictionary) -> void:
	# 起始裝備：部分預裝（3D 同步可見），其餘進背包；含相容檢查示範件（尺寸過大/重型骨架）。
	var starter := [
		"sensor_basic", "core_basic", "rifle_basic", "backpack_radar", # 預裝
		"sensor_eagle", "helm_plate", "core_fusion", "chest_plate", "chest_heavy",
		"beam_rifle", "cannon_huge", "arm_plate", "arm_plate", "shield_basic",
		"shield_energy", "leg_plate", "leg_plate", "booster_basic", "booster_basic",
		"chip_overclock", "sys_cooling", "shoulder_missile", "shoulder_railgun_paid",
	]
	var pre_equip := {
		"sensor_basic": "slot_head_sensor", "core_basic": "slot_torso_core",
		"rifle_basic": "slot_weapon_r", "backpack_radar": "slot_backpack_module",
	}
	var n := 0
	for def_id in starter:
		n += 1
		var inst := make_instance(data, def_id, "eq_%03d" % n)
		if pre_equip.has(def_id) and not (data["equipped"] as Dictionary).has(pre_equip[def_id]):
			(data["equipped"] as Dictionary)[pre_equip[def_id]] = inst["id"]
			_maybe_bind(data, inst)
		else:
			(data["inventory"] as Array).append(inst["id"])

static func make_instance(data: Dictionary, def_id: String, inst_id: String = "") -> Dictionary:
	var def := Catalog.def_by_id(def_id)
	var instances: Dictionary = data["equipment_instances"]
	if inst_id == "":
		var i := instances.size() + 1
		while instances.has("eq_%03d" % i):
			i += 1
		inst_id = "eq_%03d" % i
	var inst := {
		"id": inst_id, "def_id": def_id, "bound_robot_id": "",
		"paid": bool(def.get("paid", false)), "locked": false,
		"affixes": [], "durability": 100,
		"ammo": int(def.get("ammo_max", 0)), "ammo_max": int(def.get("ammo_max", 0)),
	}
	instances[inst_id] = inst
	return inst

static func instance_of(data: Dictionary, inst_id: String) -> Dictionary:
	return (data.get("equipment_instances", {}) as Dictionary).get(inst_id, {})

static func equipped_instance(data: Dictionary, slot_id: String) -> String:
	return String((data.get("equipped", {}) as Dictionary).get(slot_id, ""))

static func totals(data: Dictionary) -> Dictionary:
	var weight := 0.0
	var energy := 0.0
	for slot_id in (data.get("equipped", {}) as Dictionary):
		var inst := instance_of(data, equipped_instance(data, slot_id))
		if inst.is_empty():
			continue
		var def := Catalog.def_by_id(String(inst["def_id"]))
		weight += float(def.get("weight", 0.0))
		energy += float(def.get("energy", 0.0))
	var limits: Dictionary = Catalog.FRAME_LIMITS[String(data.get("frame_id", "standard"))]
	return {"weight": weight, "energy": energy,
		"max_weight": float(limits["max_weight"]), "max_energy": float(limits["max_energy"])}

## 相容檢查，回傳 {ok, code, message}；不修改資料。
static func check_equip(data: Dictionary, inst_id: String, slot_id: String) -> Dictionary:
	ensure_state(data)
	var slot := Catalog.slot_by_id(slot_id)
	if slot.is_empty():
		return _err("slot_not_found", "裝備槽不存在")
	var inst := instance_of(data, inst_id)
	if inst.is_empty():
		return _err("instance_not_found", "裝備不存在")
	var def := Catalog.def_by_id(String(inst["def_id"]))
	if def.is_empty():
		return _err("def_not_found", "裝備定義不存在")
	# 同一裝備單一位置：已裝在其他槽不得再裝
	for sid in (data["equipped"] as Dictionary):
		if equipped_instance(data, sid) == inst_id:
			return _err("already_equipped", "裝備已安裝於其他裝備槽")
	if not (data["inventory"] as Array).has(inst_id):
		return _err("not_in_inventory", "裝備不在背包中")
	# 1 槽類型
	if String(def["type"]) != String(slot["type"]):
		return _err("type_mismatch", "裝備類型與裝備槽不符")
	# 第 17 肩掛槽需付費解鎖（綁定 Robot ID）
	if bool(slot.get("requires_unlock", false)) and not bool(data["shoulder_unlocked"]):
		return _err("shoulder_locked", "肩掛武器槽尚未解鎖")
	# 2 骨架及掛載點
	if String(def.get("frame", "standard")) == "heavy" and String(data["frame_id"]) != "heavy":
		return _err("frame_mismatch", "需要重型骨架才能安裝")
	# 3 尺寸
	if int(def.get("size", 1)) > int(slot["max_size"]):
		return _err("size_too_big", "裝備尺寸超過裝備槽上限")
	# 綁定：已綁定其他 Robot 不得安裝（付費裝備永不可轉移）
	var bound := String(inst.get("bound_robot_id", ""))
	if bound != "" and bound != String(data["robot_id"]):
		return _err("bound_other_robot", "裝備已綁定其他機器人")
	# 4/5 重量與能源（扣除同槽舊裝備）
	var t := totals(data)
	var old_id := equipped_instance(data, slot_id)
	var old_weight := 0.0
	var old_energy := 0.0
	if old_id != "":
		var old_def := Catalog.def_by_id(String(instance_of(data, old_id)["def_id"]))
		old_weight = float(old_def.get("weight", 0.0))
		old_energy = float(old_def.get("energy", 0.0))
	if t["weight"] - old_weight + float(def["weight"]) > t["max_weight"]:
		return _err("overweight", "超過骨架重量上限")
	if t["energy"] - old_energy + float(def["energy"]) > t["max_energy"]:
		return _err("over_energy", "超過能源上限")
	return {"ok": true, "code": "ok", "message": "可安裝"}

## 安裝：背包移至裝備欄；同槽舊裝備回背包；史詩以上免費/付費裝備綁定本 Robot。
static func equip(data: Dictionary, inst_id: String, slot_id: String) -> Dictionary:
	var check := check_equip(data, inst_id, slot_id)
	if not check["ok"]:
		return check
	var old_id := equipped_instance(data, slot_id)
	(data["inventory"] as Array).erase(inst_id)
	(data["equipped"] as Dictionary)[slot_id] = inst_id
	if old_id != "":
		(data["inventory"] as Array).append(old_id)
	_maybe_bind(data, instance_of(data, inst_id))
	_sync_slots_array(data)
	return {"ok": true, "code": "ok", "message": "已安裝"}

static func unequip(data: Dictionary, slot_id: String) -> Dictionary:
	ensure_state(data)
	var inst_id := equipped_instance(data, slot_id)
	if inst_id == "":
		return _err("slot_empty", "裝備槽為空")
	if (data["inventory"] as Array).size() >= int(data["inventory_capacity"]):
		return _err("inventory_full", "背包已滿，無法拆下")
	(data["equipped"] as Dictionary).erase(slot_id)
	(data["inventory"] as Array).append(inst_id)
	_sync_slots_array(data)
	return {"ok": true, "code": "ok", "message": "已拆下回背包"}

## 背包滿載不遺失獎勵：進暫存區，整理後領取。
static func grant_instance(data: Dictionary, def_id: String) -> Dictionary:
	ensure_state(data)
	var inst := make_instance(data, def_id)
	if (data["inventory"] as Array).size() >= int(data["inventory_capacity"]):
		(data["pending_rewards"] as Array).append(inst["id"])
		return {"ok": true, "code": "pending", "message": "背包已滿，獎勵暫存", "instance_id": inst["id"]}
	(data["inventory"] as Array).append(inst["id"])
	return {"ok": true, "code": "ok", "message": "已放入背包", "instance_id": inst["id"]}

static func claim_pending(data: Dictionary) -> Dictionary:
	ensure_state(data)
	var moved := 0
	while not (data["pending_rewards"] as Array).is_empty() \
			and (data["inventory"] as Array).size() < int(data["inventory_capacity"]):
		(data["inventory"] as Array).append((data["pending_rewards"] as Array).pop_front())
		moved += 1
	return {"ok": true, "code": "ok", "message": "領取暫存獎勵 %d 件" % moved, "moved": moved}

## 解鎖第 17 肩掛槽（每台最多一次，綁定 Robot；本機測試鑽石）。
static func unlock_shoulder(data: Dictionary) -> Dictionary:
	ensure_state(data)
	if bool(data["shoulder_unlocked"]):
		return _err("already_unlocked", "肩掛武器槽已解鎖")
	if int(data["diamonds_local_test"]) < SHOULDER_UNLOCK_COST:
		return _err("not_enough_diamonds", "本機測試鑽石不足")
	data["diamonds_local_test"] = int(data["diamonds_local_test"]) - SHOULDER_UNLOCK_COST
	data["shoulder_unlocked"] = true
	return {"ok": true, "code": "ok", "message": "肩掛武器槽已解鎖"}

## 解除免費裝備綁定（消耗鑽石保留紀錄）；付費裝備不可解除/轉移。
static func unbind(data: Dictionary, inst_id: String) -> Dictionary:
	ensure_state(data)
	var inst := instance_of(data, inst_id)
	if inst.is_empty():
		return _err("instance_not_found", "裝備不存在")
	if bool(inst.get("paid", false)):
		return _err("paid_cannot_unbind", "付費裝備綁定不可解除")
	if String(inst.get("bound_robot_id", "")) == "":
		return _err("not_bound", "裝備未綁定")
	if int(data["diamonds_local_test"]) < UNBIND_COST:
		return _err("not_enough_diamonds", "本機測試鑽石不足")
	data["diamonds_local_test"] = int(data["diamonds_local_test"]) - UNBIND_COST
	inst["bound_robot_id"] = ""
	if not data.has("unbind_log"):
		data["unbind_log"] = []
	(data["unbind_log"] as Array).append({"instance_id": inst_id, "cost": UNBIND_COST})
	return {"ok": true, "code": "ok", "message": "已解除綁定"}

static func _maybe_bind(data: Dictionary, inst: Dictionary) -> void:
	if inst.is_empty() or String(inst.get("bound_robot_id", "")) != "":
		return
	var def := Catalog.def_by_id(String(inst["def_id"]))
	if bool(inst.get("paid", false)) or Catalog.is_epic_plus(String(def.get("rarity", "common"))):
		inst["bound_robot_id"] = String(data["robot_id"])

## 同步 M1 的 slots 陣列表示（17 槽），供舊存檔/測試相容。
static func _sync_slots_array(data: Dictionary) -> void:
	var slots: Array = []
	for s in Catalog.SLOTS:
		slots.append({"slot_id": s["id"], "equipment_id": equipped_instance(data, s["id"])})
	data["slots"] = slots

static func _err(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}
