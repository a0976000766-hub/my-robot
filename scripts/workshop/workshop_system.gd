extends RefCounted
## M4 背包/製造/拆解/成長/補給（純邏輯，可 headless 測試）：
## 完整背包管理（排序/篩選/鎖定/擴充/批次拆解）、製造配方、拆解回收、
## 裝備升級與隨機詞條（重鑄/詞條鎖定）、補給站（彈藥/維修/買材料）。
## 所有重要交易帶唯一 Transaction ID 防重複執行（冪等）：同一 tx_id 重送不重複扣款/發獎。
## 狀態：LOCAL 本機；正式交易/鑽石由伺服器管理 PENDING，本機信用點/材料不混入正式帳號。

const Catalog := preload("res://scripts/data/equipment_catalog.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")

const MATERIALS := {
	"alloy": {"name": "合金", "buy_price": 5},
	"circuit": {"name": "電路板", "buy_price": 8},
	"core_shard": {"name": "核心碎片", "buy_price": 60},
}
const AMMO_PRICE := 2 # 信用點/發（與 M3 戰後補給一致）
const REPAIR_PRICE := 1 # 信用點/耐久點
const MAX_LEVEL_BONUS := 10 # 裝備可升級至定義等級 +10
const LEVEL_STAT_GAIN := 0.08 # 每升 1 級基礎數值 +8%
const CAPACITY_STEP := 10
const CAPACITY_MAX := 60
const CAPACITY_COST := 400 # 信用點/次擴充

## 稀有度詞條數：普通0/優良1/稀有2/史詩3/傳說4/神話5（規格：稀有度影響詞條數量品質）
const AFFIX_COUNT := {"common": 0, "uncommon": 1, "rare": 2, "epic": 3, "legendary": 4, "mythic": 5}
## 詞條池：數值名 -> 基礎範圍（依稀有度階級放大）
const AFFIX_POOL := {
	"攻擊": [2, 6], "防禦": [2, 6], "命中": [1, 4], "感知": [2, 6],
	"機動": [1, 4], "格擋": [3, 8], "攻速": [1, 4], "能源回復": [1, 3],
}

## 製造配方：產出裝備定義 + 材料/信用點成本
const RECIPES := [
	{"id": "craft_arm_plate", "def_id": "arm_plate", "credits": 40, "materials": {"alloy": 6}},
	{"id": "craft_leg_plate", "def_id": "leg_plate", "credits": 50, "materials": {"alloy": 8}},
	{"id": "craft_booster", "def_id": "booster_basic", "credits": 120, "materials": {"alloy": 10, "circuit": 6}},
	{"id": "craft_sensor_eagle", "def_id": "sensor_eagle", "credits": 200, "materials": {"circuit": 14, "alloy": 4}},
	{"id": "craft_chip", "def_id": "chip_overclock", "credits": 220, "materials": {"circuit": 16}},
	{"id": "craft_beam_rifle", "def_id": "beam_rifle", "credits": 600, "materials": {"alloy": 16, "circuit": 12, "core_shard": 2}},
	{"id": "craft_shield_energy", "def_id": "shield_energy", "credits": 1200, "materials": {"alloy": 12, "circuit": 18, "core_shard": 4}},
]

static func ensure_state(data: Dictionary) -> Dictionary:
	EquipSystem.ensure_state(data)
	if not data.has("credits_local"):
		data["credits_local"] = 500
	if not data.has("materials"):
		data["materials"] = {"alloy": 50, "circuit": 30, "core_shard": 5}
	for m in MATERIALS:
		if not (data["materials"] as Dictionary).has(m):
			data["materials"][m] = 0
	if not data.has("inventory_capacity"):
		data["inventory_capacity"] = EquipSystem.INVENTORY_CAPACITY
	if not data.has("transactions"):
		data["transactions"] = []
	if not data.has("tx_seq"):
		data["tx_seq"] = 0
	return data

# ---- Transaction 防重複（冪等鍵）----

static func _tx_seen(data: Dictionary, tx_id: String) -> bool:
	if tx_id == "":
		return false
	for tx in (data["transactions"] as Array):
		if String(tx.get("id", "")) == tx_id:
			return true
	return false

static func _tx_begin(data: Dictionary, tx_id: String, type: String) -> Dictionary:
	ensure_state(data)
	if _tx_seen(data, tx_id):
		return {"ok": false, "code": "duplicate_transaction",
			"message": "交易已處理，不重複執行（%s）" % tx_id, "tx_id": tx_id}
	if tx_id == "":
		data["tx_seq"] = int(data["tx_seq"]) + 1
		tx_id = "tx_%06d" % int(data["tx_seq"])
	return {"ok": true, "tx_id": tx_id, "type": type}

static func _tx_commit(data: Dictionary, tx: Dictionary, detail: String) -> void:
	(data["transactions"] as Array).append({
		"id": tx["tx_id"], "type": tx["type"], "detail": detail,
		"player_id": String(data.get("player_id", ""))})

static func _err(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}

static func _can_afford(data: Dictionary, credits: int, materials: Dictionary) -> Dictionary:
	if int(data["credits_local"]) < credits:
		return _err("not_enough_credits", "信用點不足（需 %d，現有 %d）" % [credits, int(data["credits_local"])])
	for m in materials:
		if int(data["materials"].get(m, 0)) < int(materials[m]):
			return _err("not_enough_material", "%s不足（需 %d，現有 %d）" % [
				MATERIALS[m]["name"], int(materials[m]), int(data["materials"].get(m, 0))])
	return {"ok": true}

static func _pay(data: Dictionary, credits: int, materials: Dictionary) -> void:
	data["credits_local"] = int(data["credits_local"]) - credits
	for m in materials:
		data["materials"][m] = int(data["materials"][m]) - int(materials[m])

# ---- 裝備實例成長欄位（additive，舊存檔自動補齊）----

static func inst_level(data: Dictionary, inst_id: String) -> int:
	var inst := EquipSystem.instance_of(data, inst_id)
	if inst.is_empty():
		return 0
	if not inst.has("level"):
		var def := Catalog.def_by_id(String(inst["def_id"]))
		inst["level"] = int(def.get("level", 1))
	return int(inst["level"])

## 有效數值 = 基礎數值 ×(1+8%×升級級數) + 詞條總和。M3 戰鬥改用此值。
static func effective_stats(data: Dictionary, inst_id: String) -> Dictionary:
	var inst := EquipSystem.instance_of(data, inst_id)
	var out := {}
	if inst.is_empty():
		return out
	var def := Catalog.def_by_id(String(inst["def_id"]))
	var bonus := maxi(0, inst_level(data, inst_id) - int(def.get("level", 1)))
	var mult := 1.0 + LEVEL_STAT_GAIN * float(bonus)
	for k in (def.get("stats", {}) as Dictionary):
		out[k] = float(def["stats"][k]) * mult
	for affix in (inst.get("affixes", []) as Array):
		var stat := String(affix.get("stat", ""))
		out[stat] = float(out.get(stat, 0.0)) + float(affix.get("value", 0))
	return out

static func roll_affixes(rarity: String, rng: RandomNumberGenerator) -> Array:
	var count := int(AFFIX_COUNT.get(rarity, 0))
	var rank := Catalog.rarity_rank(rarity)
	var pool: Array = AFFIX_POOL.keys()
	var out: Array = []
	for i in count:
		var stat: String = pool[rng.randi_range(0, pool.size() - 1)]
		var range_v: Array = AFFIX_POOL[stat]
		var lo := int(range_v[0]) + rank
		var hi := int(range_v[1]) + rank * 2
		out.append({"stat": stat, "value": rng.randi_range(lo, hi), "locked": false})
	return out

# ---- 背包管理：查詢/排序/篩選/鎖定/擴充 ----

## filter: {type, min_rarity, sort: rarity|level|name, only_unlocked}
static func query_inventory(data: Dictionary, filter: Dictionary = {}) -> Array:
	ensure_state(data)
	var out: Array = []
	var type_f := String(filter.get("type", ""))
	var min_rank := Catalog.rarity_rank(String(filter.get("min_rarity", "common")))
	for inst_id in (data["inventory"] as Array):
		var inst := EquipSystem.instance_of(data, inst_id)
		if inst.is_empty():
			continue
		var def := Catalog.def_by_id(String(inst["def_id"]))
		if type_f != "" and String(def["type"]) != type_f:
			continue
		if Catalog.rarity_rank(String(def["rarity"])) < min_rank:
			continue
		if bool(filter.get("only_unlocked", false)) and bool(inst.get("locked", false)):
			continue
		out.append(inst_id)
	var sort_by := String(filter.get("sort", "rarity"))
	out.sort_custom(func(a: String, b: String) -> bool:
		var da := Catalog.def_by_id(String(EquipSystem.instance_of(data, a)["def_id"]))
		var db := Catalog.def_by_id(String(EquipSystem.instance_of(data, b)["def_id"]))
		match sort_by:
			"level":
				if inst_level(data, a) != inst_level(data, b):
					return inst_level(data, a) > inst_level(data, b)
			"name":
				if String(da["name"]) != String(db["name"]):
					return String(da["name"]) < String(db["name"])
			_:
				var ra := Catalog.rarity_rank(String(da["rarity"]))
				var rb := Catalog.rarity_rank(String(db["rarity"]))
				if ra != rb:
					return ra > rb
		return a < b)
	return out

static func toggle_lock(data: Dictionary, inst_id: String) -> Dictionary:
	ensure_state(data)
	var inst := EquipSystem.instance_of(data, inst_id)
	if inst.is_empty():
		return _err("instance_not_found", "裝備不存在")
	inst["locked"] = not bool(inst.get("locked", false))
	return {"ok": true, "locked": bool(inst["locked"]),
		"message": "已鎖定（不可拆解）" if bool(inst["locked"]) else "已解除鎖定"}

static func expand_capacity(data: Dictionary, tx_id: String = "") -> Dictionary:
	var tx := _tx_begin(data, tx_id, "expand_capacity")
	if not tx["ok"]:
		return tx
	if int(data["inventory_capacity"]) >= CAPACITY_MAX:
		return _err("capacity_max", "背包容量已達上限 %d" % CAPACITY_MAX)
	var afford := _can_afford(data, CAPACITY_COST, {})
	if not afford["ok"]:
		return afford
	_pay(data, CAPACITY_COST, {})
	data["inventory_capacity"] = mini(CAPACITY_MAX, int(data["inventory_capacity"]) + CAPACITY_STEP)
	_tx_commit(data, tx, "背包擴充至 %d" % int(data["inventory_capacity"]))
	return {"ok": true, "tx_id": tx["tx_id"], "capacity": int(data["inventory_capacity"]),
		"message": "背包容量擴充至 %d" % int(data["inventory_capacity"])}

# ---- 製造 ----

static func recipe_by_id(recipe_id: String) -> Dictionary:
	for r in RECIPES:
		if r["id"] == recipe_id:
			return r
	return {}

static func craft(data: Dictionary, recipe_id: String, tx_id: String = "",
		seed_value: int = 0) -> Dictionary:
	var tx := _tx_begin(data, tx_id, "craft")
	if not tx["ok"]:
		return tx
	var recipe := recipe_by_id(recipe_id)
	if recipe.is_empty():
		return _err("recipe_not_found", "配方不存在")
	var afford := _can_afford(data, int(recipe["credits"]), recipe["materials"])
	if not afford["ok"]:
		return afford
	_pay(data, int(recipe["credits"]), recipe["materials"])
	var rng := RandomNumberGenerator.new()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	var def := Catalog.def_by_id(String(recipe["def_id"]))
	var grant := EquipSystem.grant_instance(data, String(recipe["def_id"]))
	var inst := EquipSystem.instance_of(data, String(grant["instance_id"]))
	inst["level"] = int(def.get("level", 1))
	inst["affixes"] = roll_affixes(String(def["rarity"]), rng)
	_tx_commit(data, tx, "製造 %s" % def["name"])
	return {"ok": true, "tx_id": tx["tx_id"], "instance_id": grant["instance_id"],
		"affixes": (inst["affixes"] as Array).size(),
		"message": "製造完成：%s（%s）" % [def["name"], grant["message"]]}

# ---- 拆解回收 ----

## 回收量：依稀有度階級與等級；付費/鎖定/已裝備不可拆解。
static func dismantle_yield(data: Dictionary, inst_id: String) -> Dictionary:
	var inst := EquipSystem.instance_of(data, inst_id)
	var def := Catalog.def_by_id(String(inst.get("def_id", "")))
	var rank := Catalog.rarity_rank(String(def.get("rarity", "common")))
	var level := inst_level(data, inst_id)
	var out := {"credits": 10 + rank * 15 + level * 2,
		"materials": {"alloy": 2 + rank * 2 + level / 3, "circuit": rank + level / 4}}
	if rank >= Catalog.rarity_rank("epic"):
		out["materials"]["core_shard"] = rank - 2
	return out

static func _dismantle_check(data: Dictionary, inst_id: String) -> Dictionary:
	var inst := EquipSystem.instance_of(data, inst_id)
	if inst.is_empty():
		return _err("instance_not_found", "裝備不存在")
	if bool(inst.get("paid", false)):
		return _err("paid_cannot_dismantle", "付費裝備不可拆解")
	if bool(inst.get("locked", false)):
		return _err("locked", "裝備已鎖定，先解除鎖定")
	for slot_id in (data["equipped"] as Dictionary):
		if EquipSystem.equipped_instance(data, slot_id) == inst_id:
			return _err("equipped", "裝備安裝中，先拆下再拆解")
	if not (data["inventory"] as Array).has(inst_id):
		return _err("not_in_inventory", "裝備不在背包中")
	return {"ok": true}

static func dismantle(data: Dictionary, inst_id: String, tx_id: String = "") -> Dictionary:
	var tx := _tx_begin(data, tx_id, "dismantle")
	if not tx["ok"]:
		return tx
	var check := _dismantle_check(data, inst_id)
	if not check["ok"]:
		return check
	var y := dismantle_yield(data, inst_id)
	var def := Catalog.def_by_id(String(EquipSystem.instance_of(data, inst_id)["def_id"]))
	(data["inventory"] as Array).erase(inst_id)
	(data["equipment_instances"] as Dictionary).erase(inst_id)
	data["credits_local"] = int(data["credits_local"]) + int(y["credits"])
	for m in (y["materials"] as Dictionary):
		data["materials"][m] = int(data["materials"].get(m, 0)) + int(y["materials"][m])
	_tx_commit(data, tx, "拆解 %s" % def["name"])
	return {"ok": true, "tx_id": tx["tx_id"], "yield": y,
		"message": "拆解 %s，回收信用點 %d" % [def["name"], int(y["credits"])]}

## 批次拆解：稀有度 <= max_rarity 的未鎖定非付費背包裝備，一筆交易防重複。
static func dismantle_batch(data: Dictionary, max_rarity: String = "rare",
		tx_id: String = "") -> Dictionary:
	var tx := _tx_begin(data, tx_id, "dismantle_batch")
	if not tx["ok"]:
		return tx
	var max_rank := Catalog.rarity_rank(max_rarity)
	var targets: Array = []
	for inst_id in (data["inventory"] as Array).duplicate():
		var inst := EquipSystem.instance_of(data, inst_id)
		if inst.is_empty() or bool(inst.get("paid", false)) or bool(inst.get("locked", false)):
			continue
		var def := Catalog.def_by_id(String(inst["def_id"]))
		if Catalog.rarity_rank(String(def["rarity"])) <= max_rank:
			targets.append(inst_id)
	var total_credits := 0
	var total_materials := {}
	for inst_id in targets:
		var y := dismantle_yield(data, inst_id)
		total_credits += int(y["credits"])
		for m in (y["materials"] as Dictionary):
			total_materials[m] = int(total_materials.get(m, 0)) + int(y["materials"][m])
		(data["inventory"] as Array).erase(inst_id)
		(data["equipment_instances"] as Dictionary).erase(inst_id)
	data["credits_local"] = int(data["credits_local"]) + total_credits
	for m in total_materials:
		data["materials"][m] = int(data["materials"].get(m, 0)) + int(total_materials[m])
	_tx_commit(data, tx, "批次拆解 %d 件" % targets.size())
	return {"ok": true, "tx_id": tx["tx_id"], "count": targets.size(),
		"credits": total_credits, "materials": total_materials,
		"message": "批次拆解 %d 件，回收信用點 %d" % [targets.size(), total_credits]}

# ---- 成長：升級 / 詞條重鑄與鎖定 ----

static func upgrade_cost(data: Dictionary, inst_id: String) -> Dictionary:
	var inst := EquipSystem.instance_of(data, inst_id)
	var def := Catalog.def_by_id(String(inst.get("def_id", "")))
	var rank := Catalog.rarity_rank(String(def.get("rarity", "common")))
	var level := inst_level(data, inst_id)
	return {"credits": 30 + level * 10 + rank * 20,
		"materials": {"alloy": 3 + level / 2, "circuit": 1 + rank}}

static func upgrade(data: Dictionary, inst_id: String, tx_id: String = "") -> Dictionary:
	var tx := _tx_begin(data, tx_id, "upgrade")
	if not tx["ok"]:
		return tx
	var inst := EquipSystem.instance_of(data, inst_id)
	if inst.is_empty():
		return _err("instance_not_found", "裝備不存在")
	var def := Catalog.def_by_id(String(inst["def_id"]))
	var level := inst_level(data, inst_id)
	if level >= int(def.get("level", 1)) + MAX_LEVEL_BONUS:
		return _err("level_max", "已達最高等級 Lv%d" % level)
	var cost := upgrade_cost(data, inst_id)
	var afford := _can_afford(data, int(cost["credits"]), cost["materials"])
	if not afford["ok"]:
		return afford
	_pay(data, int(cost["credits"]), cost["materials"])
	inst["level"] = level + 1
	_tx_commit(data, tx, "升級 %s 至 Lv%d" % [def["name"], level + 1])
	return {"ok": true, "tx_id": tx["tx_id"], "level": level + 1,
		"message": "%s 升級至 Lv%d" % [def["name"], level + 1]}

static func toggle_affix_lock(data: Dictionary, inst_id: String, index: int) -> Dictionary:
	ensure_state(data)
	var inst := EquipSystem.instance_of(data, inst_id)
	if inst.is_empty():
		return _err("instance_not_found", "裝備不存在")
	var affixes: Array = inst.get("affixes", [])
	if index < 0 or index >= affixes.size():
		return _err("affix_not_found", "詞條不存在")
	affixes[index]["locked"] = not bool(affixes[index].get("locked", false))
	return {"ok": true, "locked": bool(affixes[index]["locked"]),
		"message": "詞條已鎖定（重鑄保留）" if bool(affixes[index]["locked"]) else "詞條已解除鎖定"}

## 重鑄：未鎖定詞條重新隨機（同稀有度數量），鎖定詞條保留；無詞條裝備先依稀有度生成。
static func reroll_affixes(data: Dictionary, inst_id: String, tx_id: String = "",
		seed_value: int = 0) -> Dictionary:
	var tx := _tx_begin(data, tx_id, "reroll_affixes")
	if not tx["ok"]:
		return tx
	var inst := EquipSystem.instance_of(data, inst_id)
	if inst.is_empty():
		return _err("instance_not_found", "裝備不存在")
	var def := Catalog.def_by_id(String(inst["def_id"]))
	var count := int(AFFIX_COUNT.get(String(def["rarity"]), 0))
	if count == 0:
		return _err("no_affixes", "普通裝備沒有詞條")
	var cost_credits := 50 + Catalog.rarity_rank(String(def["rarity"])) * 40
	var afford := _can_afford(data, cost_credits, {"circuit": 3})
	if not afford["ok"]:
		return afford
	_pay(data, cost_credits, {"circuit": 3})
	var rng := RandomNumberGenerator.new()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	var old: Array = inst.get("affixes", [])
	var fresh := roll_affixes(String(def["rarity"]), rng)
	var out: Array = []
	for i in count:
		if i < old.size() and bool(old[i].get("locked", false)):
			out.append(old[i])
		else:
			out.append(fresh[i])
	inst["affixes"] = out
	_tx_commit(data, tx, "重鑄 %s 詞條" % def["name"])
	return {"ok": true, "tx_id": tx["tx_id"], "affixes": out,
		"message": "%s 詞條重鑄完成" % def["name"]}

# ---- 補給站：彈藥 / 維修 / 買材料（信用點不足部分補充，永不為負）----

static func supply_status(data: Dictionary) -> Dictionary:
	ensure_state(data)
	var ammo_missing := 0
	var repair_missing := 0
	for inst_id in (data["equipment_instances"] as Dictionary):
		var inst := EquipSystem.instance_of(data, inst_id)
		ammo_missing += maxi(0, int(inst.get("ammo_max", 0)) - int(inst.get("ammo", 0)))
		repair_missing += maxi(0, 100 - int(inst.get("durability", 100)))
	return {"ammo_missing": ammo_missing, "ammo_cost": ammo_missing * AMMO_PRICE,
		"repair_missing": repair_missing, "repair_cost": repair_missing * REPAIR_PRICE,
		"credits": int(data["credits_local"])}

static func resupply_ammo(data: Dictionary, tx_id: String = "") -> Dictionary:
	var tx := _tx_begin(data, tx_id, "resupply_ammo")
	if not tx["ok"]:
		return tx
	var budget := int(data["credits_local"]) / AMMO_PRICE
	var filled := 0
	for inst_id in (data["equipment_instances"] as Dictionary):
		if budget <= 0:
			break
		var inst := EquipSystem.instance_of(data, inst_id)
		var missing := maxi(0, int(inst.get("ammo_max", 0)) - int(inst.get("ammo", 0)))
		var take: int = mini(missing, budget)
		if take > 0:
			inst["ammo"] = int(inst["ammo"]) + take
			budget -= take
			filled += take
	var cost := filled * AMMO_PRICE
	data["credits_local"] = int(data["credits_local"]) - cost
	_tx_commit(data, tx, "補給彈藥 %d 發" % filled)
	return {"ok": true, "tx_id": tx["tx_id"], "filled": filled, "cost": cost,
		"message": "補給彈藥 %d 發，花費 %d 信用點" % [filled, cost]}

static func repair_all(data: Dictionary, tx_id: String = "") -> Dictionary:
	var tx := _tx_begin(data, tx_id, "repair_all")
	if not tx["ok"]:
		return tx
	var budget := int(data["credits_local"]) / REPAIR_PRICE
	var repaired := 0
	for inst_id in (data["equipment_instances"] as Dictionary):
		if budget <= 0:
			break
		var inst := EquipSystem.instance_of(data, inst_id)
		var missing := maxi(0, 100 - int(inst.get("durability", 100)))
		var take: int = mini(missing, budget)
		if take > 0:
			inst["durability"] = int(inst.get("durability", 100)) + take
			budget -= take
			repaired += take
	var cost := repaired * REPAIR_PRICE
	data["credits_local"] = int(data["credits_local"]) - cost
	_tx_commit(data, tx, "維修耐久 %d 點" % repaired)
	return {"ok": true, "tx_id": tx["tx_id"], "repaired": repaired, "cost": cost,
		"message": "維修耐久 %d 點，花費 %d 信用點" % [repaired, cost]}

static func buy_material(data: Dictionary, material_id: String, amount: int,
		tx_id: String = "") -> Dictionary:
	var tx := _tx_begin(data, tx_id, "buy_material")
	if not tx["ok"]:
		return tx
	if not MATERIALS.has(material_id) or amount <= 0:
		return _err("invalid_material", "材料或數量無效")
	var cost := int(MATERIALS[material_id]["buy_price"]) * amount
	var afford := _can_afford(data, cost, {})
	if not afford["ok"]:
		return afford
	_pay(data, cost, {})
	data["materials"][material_id] = int(data["materials"][material_id]) + amount
	_tx_commit(data, tx, "購買 %s x%d" % [MATERIALS[material_id]["name"], amount])
	return {"ok": true, "tx_id": tx["tx_id"], "cost": cost,
		"message": "購買 %s x%d，花費 %d 信用點" % [MATERIALS[material_id]["name"], amount, cost]}
