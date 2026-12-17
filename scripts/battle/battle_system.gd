extends RefCounted
## M3 一般機器人策略戰鬥（純邏輯，可 headless 測試）：
## 隊伍最多 5 台、敵人、回合制（速度排序）、技能（能量/冷卻）、裝備數值影響、
## 史詩以上武器/護盾彈藥消耗與戰後補給（資源不足部分補充）、勝負結算（防重複領獎）。
## 狀態標示：LOCAL 單機；多人副本 M5 之前不冒充連線，AI 隊友為本機 AI。

const Catalog := preload("res://scripts/data/equipment_catalog.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")
const Workshop := preload("res://scripts/workshop/workshop_system.gd") # M4 升級/詞條有效數值

const MAX_TEAM := 5
const GRID_W := 12
const GRID_H := 9
const ATTACK_RANGE := Vector2i(1, 4) # 一般武器射程（格）
const TERRAIN := { # SRW式地形：防禦/迴避修正，水域不可通行
	"plain": {"name": "平原", "def": 0, "eva": 0},
	"forest": {"name": "森林", "def": 10, "eva": 10},
	"mountain": {"name": "山地", "def": 20, "eva": 5},
	"water": {"name": "水域", "def": 0, "eva": 0},
}
const DIALOGUE := {
	"attack": "目標鎖定，全力出擊！", "power_shot": "能量集中，一擊貫穿！",
	"missile_barrage": "全彈發射，覆蓋目標區域！", "repair": "別倒下，修復系統全開！",
	"shield_charge": "護盾展開，擋下這一擊！", "overdrive": "超頻驅動，機體極限解放！",
	"counter": "還沒完，看我的反擊！", "miss": "太快了，被躲開了！", "down": "機體……到極限了……",
}
const RESUPPLY_COST_PER_AMMO := 2 # 本機信用點 / 發

const SKILLS := {
	"power_shot": {"name": "集中射擊", "cost": 30, "cooldown": 2, "mult": 1.8, "ammo_cost": 2, "target": "enemy", "range": Vector2i(1, 5), "desc": "射程1-5 單體 180% 傷害"},
	"missile_barrage": {"name": "飛彈齊射", "cost": 45, "cooldown": 3, "mult": 1.1, "ammo_cost": 3, "target": "all_enemies", "range": Vector2i(3, 6), "desc": "射程3-6 全體敵人 110% 傷害"},
	"shield_charge": {"name": "護盾充能", "cost": 25, "cooldown": 3, "mult": 0.0, "ammo_cost": 0, "target": "self", "range": Vector2i(0, 0), "desc": "獲得護盾吸收"},
	"overdrive": {"name": "超頻驅動", "cost": 20, "cooldown": 3, "mult": 0.0, "ammo_cost": 0, "target": "self", "range": Vector2i(0, 0), "desc": "攻擊提升 2 回合"},
	"repair": {"name": "戰場修復", "cost": 35, "cooldown": 3, "mult": 0.0, "ammo_cost": 0, "target": "ally", "range": Vector2i(0, 3), "desc": "射程0-3 修復友軍 25% 生命"},
}

const ALLY_PRESETS := [
	{"name": "支援機・小幫手", "hp": 260, "atk": 26, "def": 10, "spd": 14, "hit": 10, "eva": 6, "crit": 5, "skills": ["repair", "shield_charge"]},
	{"name": "突擊機・獵犬", "hp": 300, "atk": 38, "def": 8, "spd": 20, "hit": 12, "eva": 10, "crit": 12, "skills": ["power_shot", "overdrive"]},
	{"name": "重裝機・堡壘", "hp": 460, "atk": 30, "def": 22, "spd": 8, "hit": 8, "eva": 2, "crit": 5, "skills": ["shield_charge", "power_shot"]},
	{"name": "狙擊機・鷹眼", "hp": 220, "atk": 48, "def": 6, "spd": 16, "hit": 22, "eva": 8, "crit": 20, "skills": ["power_shot"]},
]

const STAGES := [
	{"name": "廢棄工廠巡邏", "credits": 300, "drop": "arm_plate", "enemies": [
		{"name": "巡邏無人機", "hp": 150, "atk": 20, "def": 4, "spd": 16, "hit": 8, "eva": 8, "crit": 5, "skills": []},
		{"name": "巡邏無人機", "hp": 150, "atk": 20, "def": 4, "spd": 15, "hit": 8, "eva": 8, "crit": 5, "skills": []},
		{"name": "工廠哨兵", "hp": 280, "atk": 28, "def": 12, "spd": 9, "hit": 10, "eva": 3, "crit": 5, "skills": ["power_shot"]},
	]},
	{"name": "沙漠攔截戰", "credits": 550, "drop": "booster_basic", "enemies": [
		{"name": "沙漠獵手", "hp": 240, "atk": 36, "def": 8, "spd": 20, "hit": 14, "eva": 12, "crit": 12, "skills": ["power_shot"]},
		{"name": "沙漠獵手", "hp": 240, "atk": 36, "def": 8, "spd": 19, "hit": 14, "eva": 12, "crit": 12, "skills": ["power_shot"]},
		{"name": "重裝攔截者", "hp": 480, "atk": 40, "def": 20, "spd": 8, "hit": 10, "eva": 2, "crit": 5, "skills": ["shield_charge", "power_shot"]},
		{"name": "電子干擾機", "hp": 200, "atk": 30, "def": 6, "spd": 22, "hit": 16, "eva": 16, "crit": 8, "skills": ["overdrive"]},
	]},
	{"name": "要塞核心守衛", "credits": 900, "drop": "chip_overclock", "enemies": [
		{"name": "要塞守衛", "hp": 520, "atk": 48, "def": 24, "spd": 10, "hit": 14, "eva": 4, "crit": 8, "skills": ["power_shot", "shield_charge"]},
		{"name": "要塞守衛", "hp": 520, "atk": 48, "def": 24, "spd": 9, "hit": 14, "eva": 4, "crit": 8, "skills": ["power_shot", "shield_charge"]},
		{"name": "核心指揮機", "hp": 760, "atk": 58, "def": 18, "spd": 14, "hit": 18, "eva": 8, "crit": 15, "skills": ["missile_barrage", "power_shot", "repair"]},
	]},
]

## 存檔戰鬥欄位（additive，舊存檔自動補齊）。
static func ensure_battle_state(data: Dictionary) -> Dictionary:
	EquipSystem.ensure_state(data)
	if not data.has("credits_local"):
		data["credits_local"] = 500
	if not data.has("battle_record"):
		data["battle_record"] = {"wins": 0, "losses": 0, "claimed_battle_ids": []}
	return data

## 玩家機器人單位：基礎值 + 已裝備數值總和（裝備實際影響戰鬥）。
static func make_player_unit(data: Dictionary) -> Dictionary:
	ensure_battle_state(data)
	var sums := {}
	var weapon_ammo: Array = []
	var shield_ammo: Array = []
	var has_shoulder := false
	var has_chip := false
	for slot_id in (data["equipped"] as Dictionary):
		var inst := EquipSystem.instance_of(data, EquipSystem.equipped_instance(data, slot_id))
		if inst.is_empty():
			continue
		var def := Catalog.def_by_id(String(inst["def_id"]))
		var eff := Workshop.effective_stats(data, String(inst["id"]))
		for k in eff:
			sums[k] = float(sums.get(k, 0.0)) + float(eff[k])
		if int(inst.get("ammo_max", 0)) > 0:
			var entry := {"inst_id": String(inst["id"]), "name": String(def["name"]),
				"ammo": int(inst["ammo"]), "ammo_max": int(inst["ammo_max"])}
			if String(def["type"]) == "shield":
				shield_ammo.append(entry)
			else:
				weapon_ammo.append(entry)
		if slot_id == "slot_shoulder_weapon":
			has_shoulder = true
		if slot_id == "slot_expansion_chip":
			has_chip = true
	var skills: Array = ["power_shot", "shield_charge"]
	if has_shoulder:
		skills.append("missile_barrage")
	if has_chip:
		skills.append("overdrive")
	return _unit({
		"id": "ally_player", "name": String(data.get("robot_name", "初號機")),
		"side": "ally", "ai": false,
		"hp": 320 + int(sums.get("防禦", 0.0)) * 4,
		"atk": 24 + int(sums.get("攻擊", 0.0)),
		"def": 8 + int(sums.get("防禦", 0.0)),
		"spd": 12 + int(sums.get("機動", 0.0)) / 2 + int(sums.get("攻速", 0.0)) / 2,
		"hit": 10 + int(sums.get("命中", 0.0)) + int(sums.get("感知", 0.0)) / 2,
		"eva": 5 + int(sums.get("機動", 0.0)) / 2,
		"crit": 8 + int(sums.get("感知", 0.0)) / 3,
		"block": int(sums.get("格擋", 0.0)),
		"regen": 10 + int(sums.get("能源回復", 0.0)),
		"skills": skills, "weapon_ammo": weapon_ammo, "shield_ammo": shield_ammo,
		"stat_sums": sums,
	})

static func make_ally_unit(index: int) -> Dictionary:
	var p: Dictionary = ALLY_PRESETS[index % ALLY_PRESETS.size()]
	return _unit({"id": "ally_ai_%d" % index, "name": p["name"], "side": "ally", "ai": true,
		"hp": p["hp"], "atk": p["atk"], "def": p["def"], "spd": p["spd"], "hit": p["hit"],
		"eva": p["eva"], "crit": p["crit"], "block": 0, "regen": 14, "skills": (p["skills"] as Array).duplicate()})

static func make_enemy_units(stage_index: int) -> Array:
	var out: Array = []
	var stage: Dictionary = STAGES[clampi(stage_index, 0, STAGES.size() - 1)]
	var i := 0
	for e in stage["enemies"]:
		out.append(_unit({"id": "enemy_%d" % i, "name": e["name"], "side": "enemy", "ai": true,
			"hp": e["hp"], "atk": e["atk"], "def": e["def"], "spd": e["spd"], "hit": e["hit"],
			"eva": e["eva"], "crit": e["crit"], "block": 0, "regen": 14,
			"skills": (e["skills"] as Array).duplicate()}))
		i += 1
	return out

static func _unit(u: Dictionary) -> Dictionary:
	u["max_hp"] = int(u["hp"])
	u["energy"] = 50
	u["max_energy"] = 100
	u["shield"] = 0
	u["defending"] = false
	u["alive"] = true
	u["cooldowns"] = {}
	u["atk_buff_rounds"] = 0
	if not u.has("weapon_ammo"):
		u["weapon_ammo"] = []
	if not u.has("shield_ammo"):
		u["shield_ammo"] = []
	u["pos"] = Vector2i(-1, -1)
	u["move_pts"] = clampi(3 + int(u["spd"]) / 6, 4, 7) # SRW式移動力
	u["moved"] = false
	return u

static func terrain_at(cell: Vector2i) -> String:
	# 固定地形佈局（原創地圖）：森林帶、山地、水域
	if cell.x in [4, 5] and cell.y in [1, 2, 6, 7]:
		return "forest"
	if cell.x == 6 and cell.y in [0, 8]:
		return "mountain"
	if cell.x in [7, 8] and cell.y == 4:
		return "water"
	if cell.x == 3 and cell.y in [0, 8]:
		return "forest"
	return "plain"

static func grid_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

static func in_range(attacker: Dictionary, target: Dictionary, r: Vector2i) -> bool:
	var d := grid_distance(attacker["pos"], target["pos"])
	return d >= r.x and d <= r.y

## 可移動格（BFS，移動力內、水域與佔據格不可停）。
static func reachable_cells(state: Dictionary, u: Dictionary) -> Array:
	var occupied := {}
	for other in state["units"]:
		if other["alive"] and other["id"] != u["id"]:
			occupied[other["pos"]] = true
	var start: Vector2i = u["pos"]
	var dist := {start: 0}
	var queue: Array = [start]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt: Vector2i = cur + dir
			if nxt.x < 0 or nxt.y < 0 or nxt.x >= GRID_W or nxt.y >= GRID_H:
				continue
			if dist.has(nxt) or terrain_at(nxt) == "water":
				continue
			var cost := int(dist[cur]) + (2 if terrain_at(nxt) in ["forest", "mountain"] else 1)
			if cost > int(u["move_pts"]):
				continue
			dist[nxt] = cost
			queue.append(nxt)
	var out: Array = []
	for cell in dist:
		if cell != start and not occupied.has(cell):
			out.append(cell)
	return out

## 移動（不結束回合，每回合一次）。
static func move_unit(state: Dictionary, u: Dictionary, cell: Vector2i) -> Dictionary:
	if bool(u.get("moved", false)):
		return {"ok": false, "code": "already_moved", "message": "本回合已移動"}
	if not reachable_cells(state, u).has(cell):
		return {"ok": false, "code": "unreachable", "message": "無法移動到該格"}
	u["pos"] = cell
	u["moved"] = true
	_log(state, "%s 移動到 (%d,%d) %s。" % [u["name"], cell.x, cell.y, TERRAIN[terrain_at(cell)]["name"]])
	return {"ok": true, "message": "移動"}

static func _event(state: Dictionary, actor: Dictionary, target: Dictionary, kind: String, damage: int, crit := false, miss := false) -> void:
	(state["events"] as Array).append({"actor_id": actor["id"], "target_id": target["id"],
		"kind": kind, "damage": damage, "crit": crit, "miss": miss,
		"dialogue": DIALOGUE.get(kind, ""), "actor_name": actor["name"], "target_name": target["name"]})

## 開始戰鬥：隊伍 1..5 台、敵人至少 1。seed 固定可重現（測試用）。
static func start_battle(allies: Array, enemies: Array, stage_index: int, seed_value: int = 0) -> Dictionary:
	if allies.is_empty() or allies.size() > MAX_TEAM:
		return {"ok": false, "code": "team_size", "message": "隊伍必須 1 到 5 台機器人"}
	if enemies.is_empty():
		return {"ok": false, "code": "no_enemy", "message": "沒有敵人"}
	var rng := RandomNumberGenerator.new()
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	for i in allies.size():
		allies[i]["pos"] = Vector2i(2, clampi(4 + (i - allies.size() / 2) * 2, 0, GRID_H - 1))
	for i in enemies.size():
		enemies[i]["pos"] = Vector2i(5, clampi(4 + (i - enemies.size() / 2) * 2, 0, GRID_H - 1))
	var units: Array = []
	units.append_array(allies)
	units.append_array(enemies)
	var state := {
		"ok": true, "battle_id": "battle_%d_%d" % [Time.get_ticks_msec(), rng.randi()],
		"stage_index": stage_index, "round": 1, "units": units, "order": [],
		"turn_index": 0, "log": [], "finished": false, "result": "",
		"ammo_used": {}, "rng": rng, "events": [],
	}
	_new_round(state)
	_log(state, "戰鬥開始：%s（我方 %d 台對敵方 %d 台）" % [
		STAGES[clampi(stage_index, 0, STAGES.size() - 1)]["name"], allies.size(), enemies.size()])
	return state

static func _new_round(state: Dictionary) -> void:
	var alive: Array = []
	for u in state["units"]:
		if u["alive"]:
			alive.append(u)
	alive.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["spd"]) > int(b["spd"]))
	state["order"] = alive
	state["turn_index"] = 0
	for u in alive:
		u["defending"] = false
		u["moved"] = false
		u["energy"] = mini(int(u["max_energy"]), int(u["energy"]) + int(u["regen"]))
		if int(u["atk_buff_rounds"]) > 0:
			u["atk_buff_rounds"] = int(u["atk_buff_rounds"]) - 1
		for sid in (u["cooldowns"] as Dictionary).keys():
			u["cooldowns"][sid] = maxi(0, int(u["cooldowns"][sid]) - 1)

static func current_unit(state: Dictionary) -> Dictionary:
	if state["finished"]:
		return {}
	while int(state["turn_index"]) < (state["order"] as Array).size():
		var u: Dictionary = state["order"][int(state["turn_index"])]
		if u["alive"]:
			return u
		state["turn_index"] = int(state["turn_index"]) + 1
	return {}

static func unit_by_id(state: Dictionary, unit_id: String) -> Dictionary:
	for u in state["units"]:
		if u["id"] == unit_id:
			return u
	return {}

static func alive_units(state: Dictionary, side: String) -> Array:
	var out: Array = []
	for u in state["units"]:
		if u["side"] == side and u["alive"]:
			out.append(u)
	return out

## 玩家行動：action {type: move/attack/skill/defend, skill_id, target_id, cell}
static func player_action(state: Dictionary, action: Dictionary) -> Dictionary:
	var u := current_unit(state)
	if u.is_empty() or bool(u["ai"]):
		return {"ok": false, "code": "not_player_turn", "message": "現在不是玩家回合"}
	if String(action.get("type", "")) == "move":
		return move_unit(state, u, action.get("cell", Vector2i(-1, -1)))
	return _do_action(state, u, action)

## 連續執行 AI 回合直到玩家回合或戰鬥結束。
static func run_ai_turns(state: Dictionary) -> void:
	var guard := 0
	while not state["finished"] and guard < 200:
		guard += 1
		var u := current_unit(state)
		if u.is_empty():
			_advance_round(state)
			continue
		if not bool(u["ai"]):
			return
		var choice := _ai_choose(state, u)
		_ai_move(state, u, choice)
		var res := _do_action(state, u, choice)
		if not res["ok"]: # 射程外等情況改防禦，避免卡死
			_do_action(state, u, {"type": "defend"})
		_after_turn(state)

static func _advance_round(state: Dictionary) -> void:
	if _check_end(state):
		return
	state["round"] = int(state["round"]) + 1
	_new_round(state)
	_log(state, "— 第 %d 回合 —" % int(state["round"]))

static func _after_turn(state: Dictionary) -> void:
	state["turn_index"] = int(state["turn_index"]) + 1
	if _check_end(state):
		return
	if current_unit(state).is_empty():
		_advance_round(state)

## 玩家行動後呼叫：推進回合並跑 AI。
static func advance_after_player(state: Dictionary) -> void:
	_after_turn(state)
	if not state["finished"]:
		run_ai_turns(state)

static func _check_end(state: Dictionary) -> bool:
	if state["finished"]:
		return true
	if alive_units(state, "enemy").is_empty():
		state["finished"] = true
		state["result"] = "victory"
		_log(state, "勝利！敵方全數擊破。")
		return true
	if alive_units(state, "ally").is_empty():
		state["finished"] = true
		state["result"] = "defeat"
		_log(state, "敗北，我方全數癱瘓。")
		return true
	return false

## AI 移動：往目標靠近到武器射程內，優先地形加成格。
static func _ai_move(state: Dictionary, u: Dictionary, choice: Dictionary) -> void:
	if String(choice.get("type", "")) == "defend":
		return
	var target := unit_by_id(state, String(choice.get("target_id", "")))
	if target.is_empty() or target["id"] == u["id"]:
		var foes := alive_units(state, "ally" if u["side"] == "enemy" else "enemy")
		if foes.is_empty():
			return
		target = _weakest(foes)
	var r := ATTACK_RANGE
	if String(choice.get("type", "")) == "skill":
		r = SKILLS[String(choice["skill_id"])]["range"]
	if in_range(u, target, r):
		return
	var best: Vector2i = u["pos"]
	var best_score := 9999
	for cell in reachable_cells(state, u):
		var d := grid_distance(cell, target["pos"])
		var score := absi(d - clampi(d, r.x, r.y)) * 10 + d
		score -= int(TERRAIN[terrain_at(cell)]["def"]) / 5
		if score < best_score:
			best_score = score
			best = cell
	if best != (u["pos"] as Vector2i):
		move_unit(state, u, best)

static func _ai_choose(state: Dictionary, u: Dictionary) -> Dictionary:
	var foes := alive_units(state, "ally" if u["side"] == "enemy" else "enemy")
	var friends := alive_units(state, u["side"])
	# 修復：友軍有人低於 40% 且可用
	if (u["skills"] as Array).has("repair") and _skill_ready(u, "repair"):
		for f in friends:
			if float(f["hp"]) < float(f["max_hp"]) * 0.4:
				return {"type": "skill", "skill_id": "repair", "target_id": f["id"]}
	if (u["skills"] as Array).has("missile_barrage") and _skill_ready(u, "missile_barrage") and foes.size() >= 2:
		return {"type": "skill", "skill_id": "missile_barrage", "target_id": ""}
	if (u["skills"] as Array).has("power_shot") and _skill_ready(u, "power_shot"):
		return {"type": "skill", "skill_id": "power_shot", "target_id": _weakest(foes)["id"]}
	if float(u["hp"]) < float(u["max_hp"]) * 0.25 and (u["skills"] as Array).has("shield_charge") and _skill_ready(u, "shield_charge"):
		return {"type": "skill", "skill_id": "shield_charge", "target_id": u["id"]}
	return {"type": "attack", "target_id": _weakest(foes)["id"]}

static func _weakest(units: Array) -> Dictionary:
	var best: Dictionary = units[0]
	for u in units:
		if int(u["hp"]) < int(best["hp"]):
			best = u
	return best

static func _skill_ready(u: Dictionary, skill_id: String) -> bool:
	var s: Dictionary = SKILLS[skill_id]
	return int(u["energy"]) >= int(s["cost"]) and int((u["cooldowns"] as Dictionary).get(skill_id, 0)) <= 0

static func _do_action(state: Dictionary, u: Dictionary, action: Dictionary) -> Dictionary:
	var type := String(action.get("type", "attack"))
	if type == "defend":
		u["defending"] = true
		u["energy"] = mini(int(u["max_energy"]), int(u["energy"]) + 20)
		_log(state, "%s 採取防禦姿態，能量回復。" % u["name"])
		return {"ok": true, "message": "防禦"}
	if type == "skill":
		var skill_id := String(action.get("skill_id", ""))
		if not SKILLS.has(skill_id) or not (u["skills"] as Array).has(skill_id):
			return {"ok": false, "code": "skill_not_owned", "message": "沒有這個技能"}
		var s: Dictionary = SKILLS[skill_id]
		if String(s["target"]) == "enemy":
			var vt := unit_by_id(state, String(action.get("target_id", "")))
			if vt.is_empty() or not vt["alive"] or vt["side"] == u["side"]:
				return {"ok": false, "code": "target_invalid", "message": "目標無效"}
		if int(u["energy"]) < int(s["cost"]):
			return {"ok": false, "code": "not_enough_energy", "message": "能量不足"}
		if int((u["cooldowns"] as Dictionary).get(skill_id, 0)) > 0:
			return {"ok": false, "code": "skill_cooldown", "message": "技能冷卻中"}
		if String(s["target"]) == "enemy" and not in_range(u, unit_by_id(state, String(action.get("target_id", ""))), s["range"]):
			return {"ok": false, "code": "out_of_range", "message": "目標在射程外（射程 %d-%d），請先移動" % [s["range"].x, s["range"].y]}
		u["energy"] = int(u["energy"]) - int(s["cost"])
		u["cooldowns"][skill_id] = int(s["cooldown"]) + 1
		match skill_id:
			"shield_charge":
				var gain := 60 + int(u["def"]) * 2
				u["shield"] = int(u["shield"]) + gain
				_log(state, "%s 使用護盾充能，護盾 +%d。" % [u["name"], gain])
				_event(state, u, u, "shield_charge", gain)
			"overdrive":
				u["atk_buff_rounds"] = 3
				_log(state, "%s 超頻驅動，攻擊提升！" % u["name"])
				_event(state, u, u, "overdrive", 0)
			"repair":
				var t := unit_by_id(state, String(action.get("target_id", u["id"])))
				if t.is_empty() or not t["alive"]:
					t = u
				var heal := int(float(t["max_hp"]) * 0.25)
				t["hp"] = mini(int(t["max_hp"]), int(t["hp"]) + heal)
				_log(state, "%s 修復 %s，生命 +%d。" % [u["name"], t["name"], heal])
				_event(state, u, t, "repair", heal)
			"missile_barrage":
				_consume_ammo(state, u, int(s["ammo_cost"]))
				_log(state, "%s 飛彈齊射！" % u["name"])
				for foe in alive_units(state, "enemy" if u["side"] == "ally" else "ally"):
					if in_range(u, foe, s["range"]):
						_strike(state, u, foe, float(s["mult"]), "missile_barrage")
			"power_shot":
				_consume_ammo(state, u, int(s["ammo_cost"]))
				var t2 := unit_by_id(state, String(action.get("target_id", "")))
				_log(state, "%s 集中射擊 %s！" % [u["name"], t2["name"]])
				_strike(state, u, t2, float(s["mult"]), "power_shot")
		return {"ok": true, "message": String(s["name"])}
	# 一般攻擊
	var target := unit_by_id(state, String(action.get("target_id", "")))
	if target.is_empty() or not target["alive"] or target["side"] == u["side"]:
		return {"ok": false, "code": "target_invalid", "message": "目標無效"}
	if not in_range(u, target, ATTACK_RANGE):
		return {"ok": false, "code": "out_of_range", "message": "目標在射程外（射程 %d-%d），請先移動" % [ATTACK_RANGE.x, ATTACK_RANGE.y]}
	var mult := 1.0
	if not (u["weapon_ammo"] as Array).is_empty():
		if _consume_ammo(state, u, 1) == 0:
			mult = 0.5
			_log(state, "%s 史詩武器彈藥耗盡，改用基礎火力。" % u["name"])
	u["energy"] = mini(int(u["max_energy"]), int(u["energy"]) + 10)
	_strike(state, u, target, mult, "attack")
	return {"ok": true, "message": "攻擊"}

## 消耗史詩以上武器彈藥，回傳實際消耗數並記錄供結算補給。
static func _consume_ammo(state: Dictionary, u: Dictionary, amount: int) -> int:
	var used := 0
	for entry in (u["weapon_ammo"] as Array):
		if used >= amount:
			break
		var take: int = mini(amount - used, int(entry["ammo"]))
		if take > 0:
			entry["ammo"] = int(entry["ammo"]) - take
			used += take
			var inst_id := String(entry["inst_id"])
			state["ammo_used"][inst_id] = int(state["ammo_used"].get(inst_id, 0)) + take
	return used

static func _strike(state: Dictionary, attacker: Dictionary, target: Dictionary, mult: float, kind := "attack", is_counter := false) -> void:
	var rng: RandomNumberGenerator = state["rng"]
	var terr: Dictionary = TERRAIN[terrain_at(target["pos"])]
	var hit_chance := clampf(0.85 + float(int(attacker["hit"]) - int(target["eva"]) - int(terr["eva"])) * 0.01, 0.5, 0.98)
	if rng.randf() > hit_chance:
		_log(state, "%s 攻擊 %s，被閃避！" % [attacker["name"], target["name"]])
		_event(state, attacker, target, "miss", 0, false, true)
		_counter(state, attacker, target, kind, is_counter)
		return
	var atk := float(attacker["atk"]) * mult
	if int(attacker["atk_buff_rounds"]) > 0:
		atk *= 1.3
	var dmg := atk * 100.0 / (100.0 + float(target["def"]) * 2.0 + float(terr["def"]))
	dmg *= rng.randf_range(0.9, 1.1)
	var crit := rng.randf() * 100.0 < float(attacker["crit"])
	if crit:
		dmg *= 1.5
	# 護盾格擋（史詩護盾消耗彈藥；耗盡格擋減半）
	var block := float(target.get("block", 0))
	if block > 0.0:
		var shield_entries: Array = target.get("shield_ammo", [])
		if not shield_entries.is_empty():
			var consumed := 0
			for entry in shield_entries:
				if int(entry["ammo"]) > 0:
					entry["ammo"] = int(entry["ammo"]) - 1
					var inst_id := String(entry["inst_id"])
					state["ammo_used"][inst_id] = int(state["ammo_used"].get(inst_id, 0)) + 1
					consumed = 1
					break
			if consumed == 0:
				block *= 0.5
		dmg *= clampf(1.0 - block / 200.0, 0.4, 1.0)
	if bool(target["defending"]):
		dmg *= 0.5
	var final := maxi(1, int(round(dmg)))
	# 護盾吸收
	if int(target["shield"]) > 0:
		var absorbed: int = mini(int(target["shield"]), final)
		target["shield"] = int(target["shield"]) - absorbed
		final -= absorbed
	target["hp"] = maxi(0, int(target["hp"]) - final)
	_log(state, "%s 對 %s 造成 %d 傷害%s（剩餘 %d/%d）" % [
		attacker["name"], target["name"], final, "（暴擊）" if crit else "",
		int(target["hp"]), int(target["max_hp"])])
	_event(state, attacker, target, "counter" if is_counter else kind, final, crit)
	if int(target["hp"]) <= 0:
		target["alive"] = false
		_log(state, "%s 被擊破！" % target["name"])
	else:
		_counter(state, attacker, target, kind, is_counter)

## SRW式反擊：被攻擊方存活且攻擊者在反擊射程內時反擊一次（飛彈齊射不觸發）。
static func _counter(state: Dictionary, attacker: Dictionary, target: Dictionary, kind: String, is_counter: bool) -> void:
	if is_counter or kind == "missile_barrage" or not target["alive"] or not attacker["alive"]:
		return
	if in_range(target, attacker, ATTACK_RANGE):
		_log(state, "%s 反擊！" % target["name"])
		_strike(state, target, attacker, 0.7, "counter", true)

## 勝負結算：獎勵、掉落、彈藥消耗與補給（信用點不足部分補充）、戰績；同一 battle_id 只結算一次。
static func settle(data: Dictionary, state: Dictionary) -> Dictionary:
	ensure_battle_state(data)
	if not state["finished"]:
		return {"ok": false, "code": "not_finished", "message": "戰鬥尚未結束"}
	var record: Dictionary = data["battle_record"]
	if (record["claimed_battle_ids"] as Array).has(state["battle_id"]):
		return {"ok": false, "code": "already_claimed", "message": "本場獎勵已領取"}
	(record["claimed_battle_ids"] as Array).append(state["battle_id"])
	var stage: Dictionary = STAGES[clampi(int(state["stage_index"]), 0, STAGES.size() - 1)]
	var victory := String(state["result"]) == "victory"
	var credits := int(stage["credits"]) if victory else int(stage["credits"]) / 5
	data["credits_local"] = int(data["credits_local"]) + credits
	if victory:
		record["wins"] = int(record["wins"]) + 1
	else:
		record["losses"] = int(record["losses"]) + 1
	var drop_message := ""
	if victory:
		var grant := EquipSystem.grant_instance(data, String(stage["drop"]))
		var def := Catalog.def_by_id(String(stage["drop"]))
		drop_message = "掉落：%s（%s）" % [def["name"], grant["message"]]
	# 彈藥：先扣除實際消耗，再以信用點補充（不足部分補充，永不為負、裝備不消失）
	var resupply_lines: Array[String] = []
	var total_resupplied := 0
	var total_cost := 0
	for inst_id in (state["ammo_used"] as Dictionary):
		var inst := EquipSystem.instance_of(data, inst_id)
		if inst.is_empty():
			continue
		var used := int(state["ammo_used"][inst_id])
		inst["ammo"] = maxi(0, int(inst["ammo"]) - used)
		var affordable: int = int(data["credits_local"]) / RESUPPLY_COST_PER_AMMO
		var refill: int = mini(used, affordable)
		refill = mini(refill, int(inst["ammo_max"]) - int(inst["ammo"]))
		if refill > 0:
			inst["ammo"] = int(inst["ammo"]) + refill
			data["credits_local"] = int(data["credits_local"]) - refill * RESUPPLY_COST_PER_AMMO
			total_resupplied += refill
			total_cost += refill * RESUPPLY_COST_PER_AMMO
		var def2 := Catalog.def_by_id(String(inst["def_id"]))
		resupply_lines.append("%s 消耗 %d、補充 %d（現有 %d/%d）" % [
			def2["name"], used, refill, int(inst["ammo"]), int(inst["ammo_max"])])
	return {"ok": true, "victory": victory, "credits": credits, "drop": drop_message,
		"resupply_lines": resupply_lines, "resupplied": total_resupplied,
		"resupply_cost": total_cost, "credits_left": int(data["credits_local"]),
		"wins": int(record["wins"]), "losses": int(record["losses"])}

static func _log(state: Dictionary, text: String) -> void:
	(state["log"] as Array).append(text)
