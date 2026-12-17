extends RefCounted
## M6 巨型機甲系統邏輯（純資料操作，可 headless 測試）：
## 製造流程 LOCKED → ASSEMBLING → ASSEMBLED → ACTIVE，每帳號最多 1 台、獨立 Mech ID、
## 專用模組槽與配置（與一般機器人裝備分開）、第三人稱即時戰鬥的數值判定與結算。
## 規格：第一台機甲材料來自一般機器人副本/工坊，不得要求機甲專屬副本材料。
## 狀態：LOCAL 本機；正式付費/多人機甲副本（M7）PENDING，本機信用點/材料不混入正式帳號。

const Workshop := preload("res://scripts/workshop/workshop_system.gd")

const STATE_LOCKED := "LOCKED"
const STATE_ASSEMBLING := "ASSEMBLING"
const STATE_ASSEMBLED := "ASSEMBLED"
const STATE_ACTIVE := "ACTIVE"
const STATE_NAMES := {
	STATE_LOCKED: "未解鎖", STATE_ASSEMBLING: "組裝中",
	STATE_ASSEMBLED: "已組裝待啟動", STATE_ACTIVE: "已啟動",
}

## 解鎖製造：取得基本藍圖（一般副本路線，本機以信用點代表藍圖取得成本）。
const UNLOCK_COST := {"credits": 150, "materials": {}}
## 組裝總成本：合金/電路板/核心碎片（核心碎片來自 M5 一般副本與工坊購買）。
const ASSEMBLY_COST := {"credits": 200,
	"materials": {"alloy": 40, "circuit": 20, "core_shard": 3}}
const ASSEMBLY_STAGES: Array[String] = ["骨架組裝", "動力核心安裝", "裝甲覆蓋", "武器系統校準"]

## 專用模組槽（與一般機器人 16+1 槽完全分開，獨立配置）。
const MODULE_SLOTS := {
	"core": "動力核心", "armor": "重型裝甲", "weapon_l": "左臂武器",
	"weapon_r": "右臂武器", "booster": "推進器", "sensor": "感測陣列",
}
## 模組目錄：每槽 2 階（基礎款組裝完成即擁有，進階款以材料/信用點製造）。
const MODULES := {
	"core_std": {"slot": "core", "name": "標準聚變核心", "tier": 1,
		"stats": {"hp": 400, "energy": 100, "atk": 0, "def": 0, "speed": 0.0},
		"cost": {"credits": 0, "materials": {}}},
	"core_fusion_x": {"slot": "core", "name": "聚變核心・改", "tier": 2,
		"stats": {"hp": 650, "energy": 150, "atk": 10, "def": 5, "speed": 0.0},
		"cost": {"credits": 500, "materials": {"circuit": 20, "core_shard": 4}}},
	"armor_std": {"slot": "armor", "name": "標準複合裝甲", "tier": 1,
		"stats": {"hp": 600, "energy": 0, "atk": 0, "def": 20, "speed": 0.0},
		"cost": {"credits": 0, "materials": {}}},
	"armor_titan": {"slot": "armor", "name": "鈦合金重裝甲", "tier": 2,
		"stats": {"hp": 1000, "energy": 0, "atk": 0, "def": 38, "speed": -0.4},
		"cost": {"credits": 450, "materials": {"alloy": 50, "core_shard": 2}}},
	"blade_std": {"slot": "weapon_l", "name": "熱能軍刀", "tier": 1,
		"stats": {"hp": 0, "energy": 0, "atk": 55, "def": 0, "speed": 0.0},
		"cost": {"credits": 0, "materials": {}}},
	"blade_plasma": {"slot": "weapon_l", "name": "電漿斬艦刀", "tier": 2,
		"stats": {"hp": 0, "energy": 0, "atk": 95, "def": 0, "speed": 0.0},
		"cost": {"credits": 550, "materials": {"alloy": 30, "core_shard": 4}}},
	"cannon_std": {"slot": "weapon_r", "name": "肩載磁軌炮", "tier": 1,
		"stats": {"hp": 0, "energy": 0, "atk": 45, "def": 0, "speed": 0.0},
		"cost": {"credits": 0, "materials": {}}},
	"cannon_rail_x": {"slot": "weapon_r", "name": "磁軌炮・改", "tier": 2,
		"stats": {"hp": 0, "energy": 0, "atk": 80, "def": 0, "speed": 0.0},
		"cost": {"credits": 550, "materials": {"circuit": 30, "core_shard": 4}}},
	"booster_std": {"slot": "booster", "name": "標準推進器", "tier": 1,
		"stats": {"hp": 0, "energy": 20, "atk": 0, "def": 0, "speed": 5.2},
		"cost": {"credits": 0, "materials": {}}},
	"booster_vector": {"slot": "booster", "name": "向量推進器", "tier": 2,
		"stats": {"hp": 0, "energy": 40, "atk": 0, "def": 0, "speed": 6.8},
		"cost": {"credits": 400, "materials": {"alloy": 25, "circuit": 15}}},
	"sensor_std": {"slot": "sensor", "name": "標準感測陣列", "tier": 1,
		"stats": {"hp": 0, "energy": 10, "atk": 5, "def": 0, "speed": 0.0},
		"cost": {"credits": 0, "materials": {}}},
	"sensor_oracle": {"slot": "sensor", "name": "神諭感測陣列", "tier": 2,
		"stats": {"hp": 0, "energy": 25, "atk": 14, "def": 4, "speed": 0.3},
		"cost": {"credits": 400, "materials": {"circuit": 35, "core_shard": 2}}},
}
const STARTER_MODULES: Array[String] = [
	"core_std", "armor_std", "blade_std", "cannon_std", "booster_std", "sensor_std"]

const BOSS := {"name": "要塞巨獸・泰坦", "max_hp": 2600, "atk": 85, "def": 18,
	"speed": 2.6, "phase2_ratio": 0.5}
const SKILL_ENERGY_COST := 40
const DODGE_ENERGY_COST := 15

## 確保存檔具備 M6 機甲欄位（舊存檔遷移：預設 LOCKED，不影響既有資料）。
static func ensure_state(data: Dictionary) -> Dictionary:
	Workshop.ensure_state(data)
	if not data.has("mech") or not (data["mech"] is Dictionary):
		data["mech"] = {
			"state": STATE_LOCKED, "mech_id": "", "name": "巨型機甲",
			"blueprint": false, "assembly_stage": 0,
			"owned_modules": [], "modules": {},
			"record": {"battles": 0, "wins": 0, "losses": 0},
			"settled_battles": [],
		}
	var mech: Dictionary = data["mech"]
	for key in ["state", "mech_id", "name", "blueprint", "assembly_stage",
			"owned_modules", "modules", "record", "settled_battles"]:
		if not mech.has(key):
			mech[key] = {"state": STATE_LOCKED, "mech_id": "", "name": "巨型機甲",
				"blueprint": false, "assembly_stage": 0, "owned_modules": [],
				"modules": {}, "record": {"battles": 0, "wins": 0, "losses": 0},
				"settled_battles": []}[key]
	return data

static func mech_of(data: Dictionary) -> Dictionary:
	ensure_state(data)
	return data["mech"]

static func state_of(data: Dictionary) -> String:
	return String(mech_of(data)["state"])

# ---- 製造流程狀態機 ----

## LOCKED → 解鎖製造（取得藍圖）。已解鎖/已有機甲不得重複。
static func unlock_manufacturing(data: Dictionary, tx_id: String = "") -> Dictionary:
	ensure_state(data)
	var mech: Dictionary = data["mech"]
	if String(mech["state"]) != STATE_LOCKED:
		return _err("not_locked", "製造功能已解鎖，不得重複解鎖")
	var tx := _tx_begin(data, tx_id, "mech_unlock")
	if not tx["ok"]:
		return tx
	var afford := _can_afford(data, UNLOCK_COST)
	if not afford["ok"]:
		return afford
	_pay(data, UNLOCK_COST)
	mech["blueprint"] = true
	mech["state"] = STATE_ASSEMBLING
	mech["assembly_stage"] = 0
	_tx_commit(data, tx, "解鎖機甲製造（藍圖）")
	return {"ok": true, "code": "ok", "message": "已取得基本藍圖，進入組裝階段",
		"state": mech["state"], "tx_id": tx["tx_id"]}

## ASSEMBLING 內推進組裝：第一步扣除全部材料，逐階段完成至 ASSEMBLED 並建立唯一 Mech ID。
## 每帳號最多 1 台：已有 Mech ID 不得再組裝。
static func advance_assembly(data: Dictionary, tx_id: String = "") -> Dictionary:
	ensure_state(data)
	var mech: Dictionary = data["mech"]
	if String(mech["mech_id"]) != "":
		return _err("mech_already_exists", "每帳號最多擁有一台巨型機甲")
	if String(mech["state"]) != STATE_ASSEMBLING:
		return _err("not_assembling", "目前不在組裝階段（狀態 %s）" % mech["state"])
	if not bool(mech["blueprint"]):
		return _err("no_blueprint", "尚未取得基本藍圖")
	var stage := int(mech["assembly_stage"])
	var tx := _tx_begin(data, tx_id, "mech_assembly")
	if not tx["ok"]:
		return tx
	if stage == 0:
		var afford := _can_afford(data, ASSEMBLY_COST)
		if not afford["ok"]:
			return afford
		_pay(data, ASSEMBLY_COST)
	stage += 1
	mech["assembly_stage"] = stage
	var stage_name := ASSEMBLY_STAGES[mini(stage, ASSEMBLY_STAGES.size()) - 1]
	if stage >= ASSEMBLY_STAGES.size():
		mech["state"] = STATE_ASSEMBLED
		mech["mech_id"] = "mech_%s_001" % String(data.get("player_id", "local"))
		for mid in STARTER_MODULES:
			if not (mech["owned_modules"] as Array).has(mid):
				(mech["owned_modules"] as Array).append(mid)
			(mech["modules"] as Dictionary)[String(MODULES[mid]["slot"])] = mid
		_tx_commit(data, tx, "機甲組裝完成 %s" % mech["mech_id"])
		return {"ok": true, "code": "assembled", "message": "組裝完成，Mech ID 已建立",
			"state": mech["state"], "mech_id": mech["mech_id"], "tx_id": tx["tx_id"]}
	_tx_commit(data, tx, "機甲組裝階段 %s" % stage_name)
	return {"ok": true, "code": "ok",
		"message": "%s 完成（%d/%d）" % [stage_name, stage, ASSEMBLY_STAGES.size()],
		"state": mech["state"], "assembly_stage": stage, "tx_id": tx["tx_id"]}

## ASSEMBLED → ACTIVE 啟動。未組裝完成不得啟動；已啟動不得重複。
static func activate(data: Dictionary, tx_id: String = "") -> Dictionary:
	ensure_state(data)
	var mech: Dictionary = data["mech"]
	if String(mech["state"]) == STATE_ACTIVE:
		return _err("already_active", "機甲已啟動")
	if String(mech["state"]) != STATE_ASSEMBLED:
		return _err("not_assembled", "機甲尚未組裝完成，無法啟動")
	var tx := _tx_begin(data, tx_id, "mech_activate")
	if not tx["ok"]:
		return tx
	mech["state"] = STATE_ACTIVE
	_tx_commit(data, tx, "啟動巨型機甲 %s" % mech["mech_id"])
	return {"ok": true, "code": "ok", "message": "巨型機甲啟動完成",
		"state": mech["state"], "mech_id": mech["mech_id"], "tx_id": tx["tx_id"]}

static func rename_mech(data: Dictionary, new_name: String) -> Dictionary:
	ensure_state(data)
	var trimmed := new_name.strip_edges()
	if trimmed == "":
		return _err("empty_name", "機甲名稱不可為空")
	data["mech"]["name"] = trimmed
	return {"ok": true, "code": "ok", "message": "機甲已改名（Mech ID 不變）"}

# ---- 專用模組 ----

## 製造進階模組（ASSEMBLED/ACTIVE 後）；已擁有不得重複製造。
static func craft_module(data: Dictionary, module_id: String, tx_id: String = "") -> Dictionary:
	ensure_state(data)
	var mech: Dictionary = data["mech"]
	if not MODULES.has(module_id):
		return _err("module_not_found", "模組不存在")
	if String(mech["state"]) not in [STATE_ASSEMBLED, STATE_ACTIVE]:
		return _err("mech_not_ready", "機甲組裝完成後才能製造專用模組")
	if (mech["owned_modules"] as Array).has(module_id):
		return _err("already_owned", "已擁有此模組")
	var tx := _tx_begin(data, tx_id, "mech_module_craft")
	if not tx["ok"]:
		return tx
	var cost: Dictionary = MODULES[module_id]["cost"]
	var afford := _can_afford(data, cost)
	if not afford["ok"]:
		return afford
	_pay(data, cost)
	(mech["owned_modules"] as Array).append(module_id)
	_tx_commit(data, tx, "製造機甲模組 %s" % MODULES[module_id]["name"])
	return {"ok": true, "code": "ok", "message": "模組製造完成：%s" % MODULES[module_id]["name"],
		"tx_id": tx["tx_id"]}

## 安裝模組至專用槽（同槽舊模組保留在擁有清單，可換回）。
static func equip_module(data: Dictionary, module_id: String) -> Dictionary:
	ensure_state(data)
	var mech: Dictionary = data["mech"]
	if not MODULES.has(module_id):
		return _err("module_not_found", "模組不存在")
	if not (mech["owned_modules"] as Array).has(module_id):
		return _err("not_owned", "尚未擁有此模組")
	var slot := String(MODULES[module_id]["slot"])
	(mech["modules"] as Dictionary)[slot] = module_id
	return {"ok": true, "code": "ok", "slot": slot,
		"message": "已安裝 %s 至%s" % [MODULES[module_id]["name"], MODULE_SLOTS[slot]]}

## 機甲總數值（模組加總）；未組裝回傳零值。
static func mech_stats(data: Dictionary) -> Dictionary:
	ensure_state(data)
	var stats := {"hp": 0, "energy": 0, "atk": 0, "def": 0, "speed": 0.0}
	for slot in (data["mech"]["modules"] as Dictionary):
		var mid := String(data["mech"]["modules"][slot])
		if MODULES.has(mid):
			for k in stats:
				stats[k] = stats[k] + MODULES[mid]["stats"][k]
	return stats

# ---- 第三人稱即時戰鬥數值判定（場景負責移動/演出，本層負責傷害/階段/結算）----

## 建立戰鬥狀態；僅 ACTIVE 可出擊。battle_id 供結算防重複。
static func create_battle(data: Dictionary, seed_value: int = 0) -> Dictionary:
	ensure_state(data)
	if String(data["mech"]["state"]) != STATE_ACTIVE:
		return _err("mech_not_active", "機甲尚未啟動，無法出擊")
	var stats := mech_stats(data)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	var record: Dictionary = data["mech"]["record"]
	return {"ok": true,
		"battle_id": "mech_battle_%04d_%d" % [int(record["battles"]) + 1, rng.randi_range(1000, 9999)],
		"player": {"hp": int(stats["hp"]), "max_hp": int(stats["hp"]),
			"energy": int(stats["energy"]), "max_energy": int(stats["energy"]),
			"atk": int(stats["atk"]), "def": int(stats["def"]),
			"speed": float(stats["speed"])},
		"boss": {"name": BOSS["name"], "hp": int(BOSS["max_hp"]),
			"max_hp": int(BOSS["max_hp"]), "atk": int(BOSS["atk"]),
			"def": int(BOSS["def"]), "speed": float(BOSS["speed"]), "phase": 1},
		"finished": false, "victory": false, "rng_seed": rng.seed}

## 玩家攻擊判定：kind = melee（近戰）/ ranged（射擊）/ skill（技能，耗能量）。
## 回傳實際傷害；Boss 血量歸零即勝利。
static func player_strike(state: Dictionary, kind: String) -> Dictionary:
	if bool(state.get("finished", true)):
		return _err("battle_finished", "戰鬥已結束")
	var player: Dictionary = state["player"]
	var boss: Dictionary = state["boss"]
	var mult := 1.0
	match kind:
		"melee":
			mult = 1.0
		"ranged":
			mult = 0.75
		"skill":
			if int(player["energy"]) < SKILL_ENERGY_COST:
				return _err("not_enough_energy", "能量不足，無法施放技能")
			player["energy"] = int(player["energy"]) - SKILL_ENERGY_COST
			mult = 2.2
		_:
			return _err("bad_kind", "未知攻擊類型")
	var raw := int(round(float(player["atk"]) * mult))
	var dmg := maxi(1, raw - int(boss["def"]))
	boss["hp"] = maxi(0, int(boss["hp"]) - dmg)
	var phase_changed := _update_boss_phase(state)
	if int(boss["hp"]) <= 0:
		state["finished"] = true
		state["victory"] = true
	return {"ok": true, "damage": dmg, "boss_hp": int(boss["hp"]),
		"phase_changed": phase_changed, "finished": bool(state["finished"]),
		"victory": bool(state["victory"])}

## Boss 攻擊判定：kind = melee / ranged / slam（階段2 全體震擊）。
## dodging=true 時傷害大幅降低（閃避成功）。
static func boss_strike(state: Dictionary, kind: String, dodging: bool = false) -> Dictionary:
	if bool(state.get("finished", true)):
		return _err("battle_finished", "戰鬥已結束")
	var player: Dictionary = state["player"]
	var boss: Dictionary = state["boss"]
	var mult := 1.0
	match kind:
		"melee":
			mult = 1.0
		"ranged":
			mult = 0.7
		"slam":
			if int(boss["phase"]) < 2:
				return _err("phase_locked", "Boss 尚未進入階段 2")
			mult = 1.5
		_:
			return _err("bad_kind", "未知攻擊類型")
	if int(boss["phase"]) >= 2:
		mult *= 1.25 # 階段 2 狂暴增傷
	var raw := int(round(float(boss["atk"]) * mult))
	var dmg := maxi(1, raw - int(player["def"]))
	if dodging:
		dmg = maxi(0, int(round(float(dmg) * 0.15)))
	player["hp"] = maxi(0, int(player["hp"]) - dmg)
	if int(player["hp"]) <= 0:
		state["finished"] = true
		state["victory"] = false
	return {"ok": true, "damage": dmg, "player_hp": int(player["hp"]),
		"finished": bool(state["finished"]), "victory": bool(state["victory"])}

## 能量回復（場景每秒呼叫）與閃避耗能。
static func regen_energy(state: Dictionary, amount: float) -> void:
	if bool(state.get("finished", true)):
		return
	var player: Dictionary = state["player"]
	player["energy"] = mini(int(player["max_energy"]),
		int(player["energy"]) + int(round(amount)))

static func try_dodge(state: Dictionary) -> Dictionary:
	if bool(state.get("finished", true)):
		return _err("battle_finished", "戰鬥已結束")
	var player: Dictionary = state["player"]
	if int(player["energy"]) < DODGE_ENERGY_COST:
		return _err("not_enough_energy", "能量不足，無法閃避")
	player["energy"] = int(player["energy"]) - DODGE_ENERGY_COST
	return {"ok": true, "code": "ok", "message": "閃避"}

static func _update_boss_phase(state: Dictionary) -> bool:
	var boss: Dictionary = state["boss"]
	if int(boss["phase"]) == 1 and int(boss["hp"]) > 0 \
			and float(boss["hp"]) <= float(boss["max_hp"]) * float(BOSS["phase2_ratio"]):
		boss["phase"] = 2
		return true
	return false

## 結算：勝利獎勵信用點/材料/核心碎片（進階模組材料），敗北少量信用點。
## battle_id 防重複領獎；戰績記錄於機甲 record。
static func settle_battle(data: Dictionary, state: Dictionary) -> Dictionary:
	ensure_state(data)
	if not bool(state.get("finished", false)):
		return _err("battle_not_finished", "戰鬥尚未結束")
	var battle_id := String(state.get("battle_id", ""))
	var mech: Dictionary = data["mech"]
	if (mech["settled_battles"] as Array).has(battle_id):
		return _err("duplicate_reward", "本場獎勵已領取，不重複發放")
	(mech["settled_battles"] as Array).append(battle_id)
	var victory := bool(state["victory"])
	var credits := 600 if victory else 80
	var materials := {"alloy": 25, "circuit": 15, "core_shard": 3} if victory \
		else {"alloy": 5, "circuit": 0, "core_shard": 0}
	data["credits_local"] = int(data["credits_local"]) + credits
	for m in materials:
		data["materials"][m] = int(data["materials"].get(m, 0)) + int(materials[m])
	var record: Dictionary = mech["record"]
	record["battles"] = int(record["battles"]) + 1
	if victory:
		record["wins"] = int(record["wins"]) + 1
	else:
		record["losses"] = int(record["losses"]) + 1
	return {"ok": true, "victory": victory, "credits": credits, "materials": materials,
		"message": "勝利！獲得信用點 %d、合金 %d、電路板 %d、核心碎片 %d" % [
			credits, materials["alloy"], materials["circuit"], materials["core_shard"]]
			if victory else "敗北，獲得信用點 %d、合金 %d" % [credits, materials["alloy"]]}

# ---- 成本與交易（與 M4 共用 transactions 冪等紀錄）----

static func _can_afford(data: Dictionary, cost: Dictionary) -> Dictionary:
	if int(data["credits_local"]) < int(cost.get("credits", 0)):
		return _err("not_enough_credits", "信用點不足（需 %d，現有 %d）" % [
			int(cost["credits"]), int(data["credits_local"])])
	for m in (cost.get("materials", {}) as Dictionary):
		var need := int(cost["materials"][m])
		var have := int(data["materials"].get(m, 0))
		if have < need:
			return _err("not_enough_materials", "%s不足（需 %d，現有 %d）" % [
				Workshop.MATERIALS[m]["name"], need, have])
	return {"ok": true}

static func _pay(data: Dictionary, cost: Dictionary) -> void:
	data["credits_local"] = int(data["credits_local"]) - int(cost.get("credits", 0))
	for m in (cost.get("materials", {}) as Dictionary):
		data["materials"][m] = int(data["materials"].get(m, 0)) - int(cost["materials"][m])

static func _tx_begin(data: Dictionary, tx_id: String, type: String) -> Dictionary:
	Workshop.ensure_state(data)
	if tx_id != "":
		for tx in (data["transactions"] as Array):
			if String(tx.get("id", "")) == tx_id:
				return {"ok": false, "code": "duplicate_transaction",
					"message": "交易已處理，不重複執行（%s）" % tx_id, "tx_id": tx_id}
	if tx_id == "":
		data["tx_seq"] = int(data["tx_seq"]) + 1
		tx_id = "tx_%06d" % int(data["tx_seq"])
	return {"ok": true, "tx_id": tx_id, "type": type}

static func _tx_commit(data: Dictionary, tx: Dictionary, detail: String) -> void:
	(data["transactions"] as Array).append(
		{"id": tx["tx_id"], "type": tx["type"], "detail": detail})

static func _err(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}
