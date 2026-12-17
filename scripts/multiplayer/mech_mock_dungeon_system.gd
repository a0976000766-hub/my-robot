extends RefCounted
## M7 巨型機甲多人副本「本地 MOCK」（純邏輯，可 headless 測試）：
## 2-4 台機甲房間（本機機甲 + 模擬真人機甲 + AI 補位機甲）、Boss 可破壞部位/弱點/三階段、
## 斷線 AI 接管與重連、貢獻加權結算、進階模組材料獎勵、run_id 防重複、排行榜上榜。
## 前置：機甲須已啟動（ACTIVE）。狀態：MOCK — 非正式連線、無伺服器，
## 正式機甲多人 CONNECTED PENDING（Colyseus 主機決策見 docs/M7_OPERATIONS_PLAN.md）。

const Mech:= preload("res://scripts/mech/mech_system.gd")
const Leaderboard:= preload("res://scripts/leaderboard/leaderboard_system.gd")

const MODE:= "MOCK"
const MIN_ROOM:= 2
const MAX_ROOM:= 4
const RECONNECT_WINDOW_SEC:= 300
const BOSS_NAME:= "星骸巨獸・奧米茄"
const SIM_HUMAN_NAMES:= ["模擬機師・阿哲", "模擬機師・小葵", "模擬機師・老貓"]
const AI_FILL_NAMES:= ["AI機甲・哨兵", "AI機甲・堡壘", "AI機甲・獵犬"]
const SEAT_PRESETS:= [
	{"hp": 1150, "atk": 118, "def": 26, "spd": 12, "hit": 16, "eva": 6, "crit": 12},
	{"hp": 980, "atk": 132, "def": 20, "spd": 16, "hit": 20, "eva": 10, "crit": 18},
	{"hp": 1450, "atk": 102, "def": 38, "spd": 8, "hit": 12, "eva": 3, "crit": 6},
]
const PART_DEFS:= {
	"cannon": {"name": "雙肩炮塔", "hp_ratio": 0.16, "weakness": false,
		"desc": "破壞後 Boss 攻擊降低 30%"},
	"shield_gen": {"name": "能量護盾核心", "hp_ratio": 0.14, "weakness": false,
		"desc": "存在時主核心傷害減半，破壞後解除"},
	"core": {"name": "主核心（弱點）", "hp_ratio": 0.22, "weakness": true,
		"desc": "弱點：傷害 150%，破壞造成額外重創"},
}

static func ensure_state(data: Dictionary) -> Dictionary:
	Mech.ensure_state(data)
	Leaderboard.ensure_state(data)
	if not data.has("mech_mock_record"):
		data["mech_mock_record"] = {"runs": 0, "wins": 0, "claimed_run_ids": []}
	return data

## 建立機甲 MOCK 房間；機甲未啟動拒絕。
static func create_room(data: Dictionary, room_size: int, human_count: int,
		seed_value: int = 0) -> Dictionary:
	ensure_state(data)
	if Mech.state_of(data)!= Mech.STATE_ACTIVE:
		return {"ok": false, "code": "mech_not_active",
			"message": "巨型機甲尚未啟動，無法進入機甲副本（先至巨型機甲機庫完成製造與啟動）"}
	if room_size < MIN_ROOM or room_size > MAX_ROOM:
		return {"ok": false, "code": "room_size", "message": "機甲房間必須 2 到 4 台"}
	if human_count < 1 or human_count > room_size:
		return {"ok": false, "code": "human_count", "message": "模擬真人數必須 1 到房間台數"}
	var rng:= RandomNumberGenerator.new()
	if seed_value!= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	var stats:= Mech.mech_stats(data)
	var seats: Array = []
	seats.append(_seat({
		"seat_id": "seat_0", "player_id": String(data.get("player_id", "player_local_001")),
		"name": String(data["mech"]["name"]) + "（你）", "kind": "local",
		"mech_id": String(data["mech"]["mech_id"]),
		"hp": int(stats["hp"]), "atk": int(stats["atk"]), "def": int(stats["def"]),
		"spd": 10 + int(float(stats["speed"])), "hit": 16, "eva": 6, "crit": 12}))
	var sim_i:= 0
	var ai_i:= 0
	for i in range(1, room_size):
		var preset: Dictionary = SEAT_PRESETS[(i - 1) % SEAT_PRESETS.size()]
		if i < human_count:
			seats.append(_seat({
				"seat_id": "seat_%d" % i, "player_id": "mock_mech_human_%d" % i,
				"name": SIM_HUMAN_NAMES[sim_i % SIM_HUMAN_NAMES.size()],
				"kind": "sim_human", "mech_id": "mock_mech_%d" % i,
				"hp": preset["hp"], "atk": preset["atk"], "def": preset["def"],
				"spd": preset["spd"], "hit": preset["hit"], "eva": preset["eva"],
				"crit": preset["crit"]}))
			sim_i += 1
		else:
			seats.append(_seat({
				"seat_id": "seat_%d" % i, "player_id": "ai_mech_fill_%d" % i,
				"name": AI_FILL_NAMES[ai_i % AI_FILL_NAMES.size()],
				"kind": "ai_fill", "mech_id": "ai_mech_%d" % i,
				"hp": preset["hp"], "atk": preset["atk"], "def": preset["def"],
				"spd": preset["spd"], "hit": preset["hit"], "eva": preset["eva"],
				"crit": preset["crit"]}))
			ai_i += 1
	var boss_hp:= 2400 + 900 * (room_size - 2)
	var parts:= {}
	for part_id in PART_DEFS:
		var pd: Dictionary = PART_DEFS[part_id]
		var part_hp:= int(round(float(boss_hp) * float(pd["hp_ratio"])))
		parts[part_id] = {"id": part_id, "name": pd["name"], "hp": part_hp,
			"max_hp": part_hp, "destroyed": false, "weakness": bool(pd["weakness"])}
	var state:= {
		"ok": true, "mode": MODE,
		"run_id": "mech_mock_run_%d_%d" % [Time.get_ticks_msec(), rng.randi()],
		"room_size": room_size, "human_count": human_count,
		"ai_fill_count": room_size - human_count,
		"seats": seats, "round": 1, "order": [], "turn_index": 0,
		"boss": {"name": BOSS_NAME, "hp": boss_hp, "max_hp": boss_hp,
			"atk": 95 + 10 * room_size, "def": 22, "phase": 1, "parts": parts,
			"summoned": false, "enraged": false},
		"minions": [], "log": [], "finished": false, "result": "", "rng": rng,
	}
	_new_round(state)
	_log(state, "機甲房間建立：%d 台（模擬真人 %d・AI 補位 %d），Boss %s 生命 %d。" % [
		room_size, human_count, room_size - human_count, BOSS_NAME, boss_hp])
	_log(state, "非正式連線：隊友機甲為本機模擬，正式多人待主機決策。")
	return state

static func _seat(s: Dictionary) -> Dictionary:
	s["max_hp"] = int(s["hp"])
	s["energy"] = 60
	s["max_energy"] = 120
	s["shield"] = 0
	s["defending"] = false
	s["alive"] = true
	s["connected"] = true
	s["ai_takeover"] = false
	s["disconnects"] = 0
	s["takeover_rounds"] = 0
	s["contribution"] = {"damage": 0, "taken": 0, "repair": 0, "shield": 0, "parts": 0}
	return s

static func seat_by_id(state: Dictionary, seat_id: String) -> Dictionary:
	for s in state["seats"]:
		if s["seat_id"] == seat_id:
			return s
	return {}

static func alive_seats(state: Dictionary) -> Array:
	var out: Array = []
	for s in state["seats"]:
		if s["alive"]:
			out.append(s)
	return out

static func is_local_controlled(seat: Dictionary) -> bool:
	return String(seat["kind"]) == "local" and bool(seat["connected"]) \
		and not bool(seat["ai_takeover"])

static func _new_round(state: Dictionary) -> void:
	var order: Array = []
	for s in alive_seats(state):
		order.append(String(s["seat_id"]))
	order.sort_custom(func(a: String, b: String) -> bool:
		return int(seat_by_id(state, a)["spd"]) > int(seat_by_id(state, b)["spd"]))
	state["order"] = order
	state["turn_index"] = 0
	for s in alive_seats(state):
		s["defending"] = false
		s["energy"] = mini(int(s["max_energy"]), int(s["energy"]) + 16)

static func current_seat(state: Dictionary) -> Dictionary:
	if state["finished"]:
		return {}
	while int(state["turn_index"]) < (state["order"] as Array).size():
		var s:= seat_by_id(state, String(state["order"][int(state["turn_index"])]))
		if not s.is_empty() and s["alive"]:
			return s
		state["turn_index"] = int(state["turn_index"]) + 1
	return {}

static func player_action(state: Dictionary, action: Dictionary) -> Dictionary:
	var s:= current_seat(state)
	if s.is_empty() or not is_local_controlled(s):
		return {"ok": false, "code": "not_player_turn",
			"message": "現在不是你的回合（或你已斷線由 AI 接管）"}
	return _do_action(state, s, action)

static func run_ai_turns(state: Dictionary) -> void:
	var guard:= 0
	while not state["finished"] and guard < 600:
		guard += 1
		var s:= current_seat(state)
		if s.is_empty():
			_boss_turn(state)
			if not state["finished"]:
				state["round"] = int(state["round"]) + 1
				_new_round(state)
				_log(state, "— 第 %d 回合 —" % int(state["round"]))
			continue
		if is_local_controlled(s):
			return
		if bool(s["ai_takeover"]):
			s["takeover_rounds"] = int(s["takeover_rounds"]) + 1
		_do_action(state, s, _ai_choose(state, s))
		state["turn_index"] = int(state["turn_index"]) + 1
		_check_end(state)

static func advance_after_player(state: Dictionary) -> void:
	state["turn_index"] = int(state["turn_index"]) + 1
	if _check_end(state):
		return
	run_ai_turns(state)

static func simulate_disconnect(state: Dictionary, seat_id: String) -> Dictionary:
	var s:= seat_by_id(state, seat_id)
	if s.is_empty():
		return {"ok": false, "code": "seat_not_found", "message": "座位不存在"}
	if String(s["kind"]) == "ai_fill":
		return {"ok": false, "code": "ai_fill_no_disconnect", "message": "AI 補位不會斷線"}
	if not bool(s["connected"]):
		return {"ok": false, "code": "already_disconnected", "message": "已是斷線狀態"}
	s["connected"] = false
	s["ai_takeover"] = true
	s["disconnects"] = int(s["disconnects"]) + 1
	_log(state, "%s 斷線，AI 接管機甲（座位保留 %d 秒，房間不解散）。" % [
		s["name"], RECONNECT_WINDOW_SEC])
	return {"ok": true, "message": "%s 已斷線，AI 接管中" % s["name"]}

static func reconnect(state: Dictionary, seat_id: String) -> Dictionary:
	var s:= seat_by_id(state, seat_id)
	if s.is_empty():
		return {"ok": false, "code": "seat_not_found", "message": "座位不存在"}
	if bool(s["connected"]):
		return {"ok": false, "code": "already_connected", "message": "已是連線狀態"}
	s["connected"] = true
	s["ai_takeover"] = false
	_log(state, "%s 重連成功，恢復機甲控制並同步狀態。" % s["name"])
	return {"ok": true, "message": "%s 已重連" % s["name"], "snapshot": snapshot(state)}

static func _ai_choose(state: Dictionary, s: Dictionary) -> Dictionary:
	for f in alive_seats(state):
		if float(f["hp"]) < float(f["max_hp"]) * 0.35 and int(s["energy"]) >= 40:
			return {"type": "repair", "target_id": f["seat_id"]}
	var parts: Dictionary = state["boss"]["parts"]
	for part_id in ["shield_gen", "cannon", "core"]:
		if not bool(parts[part_id]["destroyed"]):
			if int(s["energy"]) >= 35 and part_id == "core":
				return {"type": "power_shot", "target_id": "part:core"}
			return {"type": "attack", "target_id": "part:" + part_id}
	return {"type": "attack", "target_id": "part:core"}

static func _do_action(state: Dictionary, s: Dictionary, action: Dictionary) -> Dictionary:
	var type := String(action.get("type", "attack"))
	var target_id := String(action.get("target_id", ""))
	match type:
		"defend":
			s["defending"] = true
			s["energy"] = mini(int(s["max_energy"]), int(s["energy"]) + 24)
			_log(state, "%s 採取防禦姿態。" % s["name"])
			return {"ok": true, "message": "防禦"}
		"shield":
			if int(s["energy"]) < 30:
				return {"ok": false, "code": "not_enough_energy", "message": "能量不足"}
			s["energy"] = int(s["energy"]) - 30
			var gain := 90 + int(s["def"]) * 2
			s["shield"] = int(s["shield"]) + gain
			s["contribution"]["shield"] = int(s["contribution"]["shield"]) + gain
			_log(state, "%s 能量護盾 +%d。" % [s["name"], gain])
			return {"ok": true, "message": "能量護盾"}
		"repair":
			if int(s["energy"]) < 40:
				return {"ok": false, "code": "not_enough_energy", "message": "能量不足"}
			var t := seat_by_id(state, target_id)
			if t.is_empty() or not t["alive"]:
				t = s
			s["energy"] = int(s["energy"]) - 40
			var heal := int(float(t["max_hp"]) * 0.25)
			var actual: int = mini(heal, int(t["max_hp"]) - int(t["hp"]))
			t["hp"] = int(t["hp"]) + actual
			s["contribution"]["repair"] = int(s["contribution"]["repair"]) + actual
			_log(state, "%s 緊急維修 %s，生命 +%d。" % [s["name"], t["name"], actual])
			return {"ok": true, "message": "緊急維修"}
		"attack", "power_shot":
			var mult := 1.0
			if type == "power_shot":
				if int(s["energy"]) < 35:
					return {"ok": false, "code": "not_enough_energy", "message": "能量不足"}
				s["energy"] = int(s["energy"]) - 35
				mult = 1.8
			else:
				s["energy"] = mini(int(s["max_energy"]), int(s["energy"]) + 12)
			if target_id.begins_with("part:"):
				return _strike_part(state, s, target_id.trim_prefix("part:"), mult)
			return _strike_minion(state, s, target_id, mult)
	return {"ok": false, "code": "bad_action", "message": "未知行動"}

static func _roll_damage(state: Dictionary, s: Dictionary, target_def: int,
		target_eva: int, mult: float) -> int:
	var rng: RandomNumberGenerator = state["rng"]
	var hit_chance := clampf(0.88 + float(int(s["hit"]) - target_eva) * 0.01, 0.55, 0.98)
	if rng.randf() > hit_chance:
		return 0
	var dmg := float(s["atk"]) * mult * 100.0 / (100.0 + float(target_def) * 2.0)
	dmg *= rng.randf_range(0.9, 1.1)
	if rng.randf() * 100.0 < float(s["crit"]):
		dmg *= 1.5
	return maxi(1, int(round(dmg)))

static func _strike_part(state: Dictionary, s: Dictionary, part_id: String,
		mult: float) -> Dictionary:
	var boss: Dictionary = state["boss"]
	var parts: Dictionary = boss["parts"]
	if not parts.has(part_id):
		return {"ok": false, "code": "part_not_found", "message": "部位不存在"}
	var part: Dictionary = parts[part_id]
	if bool(part["destroyed"]) and part_id != "core":
		return {"ok": false, "code": "part_destroyed", "message": "該部位已破壞"}
	var dmg := _roll_damage(state, s, int(boss["def"]), 4, mult)
	if dmg == 0:
		_log(state, "%s 攻擊 %s，被閃避！" % [s["name"], part["name"]])
		return {"ok": true, "message": "未命中", "damage": 0}
	var boss_dmg := dmg
	if part_id == "core":
		boss_dmg = int(round(float(dmg) * 1.5))
		if not bool(parts["shield_gen"]["destroyed"]):
			boss_dmg = int(round(float(boss_dmg) * 0.5))
	part["hp"] = maxi(0, int(part["hp"]) - dmg)
	boss["hp"] = maxi(0, int(boss["hp"]) - boss_dmg)
	s["contribution"]["damage"] = int(s["contribution"]["damage"]) + boss_dmg
	_log(state, "%s 攻擊 %s，造成 %d 傷害（Boss 剩餘 %d/%d）。" % [
		s["name"], part["name"], boss_dmg, int(boss["hp"]), int(boss["max_hp"])])
	if int(part["hp"]) <= 0 and not bool(part["destroyed"]):
		part["destroyed"] = true
		s["contribution"]["parts"] = int(s["contribution"]["parts"]) + 1
		_log(state, "★ %s 破壞了 %s！%s" % [s["name"], part["name"],
			PART_DEFS[part_id]["desc"]])
		if part_id == "core":
			var extra := int(round(float(boss["max_hp"]) * 0.12))
			boss["hp"] = maxi(0, int(boss["hp"]) - extra)
			s["contribution"]["damage"] = int(s["contribution"]["damage"]) + extra
			_log(state, "主核心重創，Boss 額外損失 %d 生命。" % extra)
	_update_phase(state)
	_check_end(state)
	return {"ok": true, "message": "攻擊" + String(part["name"]), "damage": boss_dmg}

static func _strike_minion(state: Dictionary, s: Dictionary, minion_id: String,
		mult: float) -> Dictionary:
	for m in state["minions"]:
		if m["id"] == minion_id and m["alive"]:
			var dmg := _roll_damage(state, s, int(m["def"]), int(m["eva"]), mult)
			if dmg == 0:
				_log(state, "%s 攻擊 %s，被閃避！" % [s["name"], m["name"]])
				return {"ok": true, "message": "未命中", "damage": 0}
			m["hp"] = maxi(0, int(m["hp"]) - dmg)
			s["contribution"]["damage"] = int(s["contribution"]["damage"]) + dmg
			_log(state, "%s 攻擊 %s，造成 %d 傷害。" % [s["name"], m["name"], dmg])
			if int(m["hp"]) <= 0:
				m["alive"] = false
				_log(state, "%s 被擊破！" % m["name"])
			return {"ok": true, "message": "攻擊小怪", "damage": dmg}
	return {"ok": false, "code": "target_invalid", "message": "目標無效"}

static func _update_phase(state: Dictionary) -> void:
	var boss: Dictionary = state["boss"]
	if int(boss["hp"]) <= 0:
		return
	var ratio := float(boss["hp"]) / float(boss["max_hp"])
	if int(boss["phase"]) == 1 and ratio <= 0.70:
		boss["phase"] = 2
		_log(state, "⚠ Boss 進入階段 2（生命 70%）：召喚重型護衛機，雙炮齊射！")
		if not bool(boss["summoned"]):
			boss["summoned"] = true
			for i in 2:
				var hp := 320 + 40 * int(state["room_size"])
				(state["minions"] as Array).append({
					"id": "minion_%d" % i, "name": "重型護衛機 %d" % (i + 1),
					"hp": hp, "max_hp": hp, "atk": 42, "def": 14, "eva": 8,
					"alive": true})
	if int(boss["phase"]) == 2 and ratio <= 0.35:
		boss["phase"] = 3
		boss["enraged"] = true
		_log(state, "⚠ Boss 進入階段 3（生命 35%）：狂暴！全體星骸炮擊，攻擊提升 30%！")

static func _boss_atk(state: Dictionary) -> int:
	var boss: Dictionary = state["boss"]
	var atk := float(boss["atk"])
	if bool(boss["parts"]["cannon"]["destroyed"]):
		atk *= 0.70
	if bool(boss["enraged"]):
		atk *= 1.3
	return int(round(atk))

static func _boss_turn(state: Dictionary) -> void:
	if state["finished"] or _check_end(state):
		return
	var targets := alive_seats(state)
	if targets.is_empty():
		_check_end(state)
		return
	targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["hp"]) < int(b["hp"]))
	var phase := int(state["boss"]["phase"])
	if phase == 1:
		_boss_hit(state, targets[0], 1.0)
	elif phase == 2:
		_log(state, "Boss 雙炮齊射！")
		_boss_hit(state, targets[0], 0.85)
		if targets.size() > 1:
			_boss_hit(state, targets[1], 0.85)
	else:
		_log(state, "Boss 狂暴全體星骸炮擊！")
		for t in alive_seats(state):
			_boss_hit(state, t, 0.6)
	for m in state["minions"]:
		if m["alive"] and not alive_seats(state).is_empty():
			var alive := alive_seats(state)
			alive.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["hp"]) < int(b["hp"]))
			_minion_hit(state, m, alive[0])
	_check_end(state)

static func _boss_hit(state: Dictionary, t: Dictionary, mult: float) -> void:
	var rng: RandomNumberGenerator = state["rng"]
	if rng.randf() > clampf(0.88 - float(int(t["eva"])) * 0.008, 0.6, 0.95):
		_log(state, "Boss 攻擊 %s，被閃避！" % t["name"])
		return
	var dmg := float(_boss_atk(state)) * mult * 100.0 / (100.0 + float(t["def"]) * 2.0)
	dmg *= rng.randf_range(0.9, 1.1)
	if bool(t["defending"]):
		dmg *= 0.5
	_apply_damage(state, t, maxi(1, int(round(dmg))), "Boss")

static func _minion_hit(state: Dictionary, m: Dictionary, t: Dictionary) -> void:
	var dmg := float(m["atk"]) * 100.0 / (100.0 + float(t["def"]) * 2.0)
	if bool(t["defending"]):
		dmg *= 0.5
	_apply_damage(state, t, maxi(1, int(round(dmg))), String(m["name"]))

static func _apply_damage(state: Dictionary, t: Dictionary, dmg: int, source: String) -> void:
	var final := dmg
	if int(t["shield"]) > 0:
		var absorbed: int = mini(int(t["shield"]), final)
		t["shield"] = int(t["shield"]) - absorbed
		final -= absorbed
	t["hp"] = maxi(0, int(t["hp"]) - final)
	t["contribution"]["taken"] = int(t["contribution"]["taken"]) + final
	_log(state, "%s 對 %s 造成 %d 傷害（剩餘 %d/%d）。" % [
		source, t["name"], final, int(t["hp"]), int(t["max_hp"])])
	if int(t["hp"]) <= 0 and t["alive"]:
		t["alive"] = false
		_log(state, "%s 被擊破！" % t["name"])

static func _check_end(state: Dictionary) -> bool:
	if state["finished"]:
		return true
	if int(state["boss"]["hp"]) <= 0:
		state["finished"] = true
		state["result"] = "victory"
		_log(state, "勝利！Boss %s 被擊破（MOCK）。" % BOSS_NAME)
		return true
	if alive_seats(state).is_empty():
		state["finished"] = true
		state["result"] = "defeat"
		_log(state, "敗北，全隊機甲癱瘓（MOCK）。")
		return true
	return false

## 貢獻加權：傷害 + 承傷×0.5 + 維修 + 護盾×0.5 + 破部位×250 − 接管回合×30
static func contribution_score(seat: Dictionary) -> int:
	var c: Dictionary = seat["contribution"]
	var score := float(c["damage"]) + float(c["taken"]) * 0.5 + float(c["repair"]) \
		+ float(c["shield"]) * 0.5 + float(c["parts"]) * 250.0 \
		- float(seat["takeover_rounds"]) * 30.0
	return maxi(0, int(round(score)))

## 結算：僅真人座位計獎勵、AI 補位不計；run_id 防重複；貢獻分上機甲副本排行榜。
static func settle(data: Dictionary, state: Dictionary) -> Dictionary:
	ensure_state(data)
	if not state["finished"]:
		return {"ok": false, "code": "not_finished", "message": "副本尚未結束"}
	var record: Dictionary = data["mech_mock_record"]
	if (record["claimed_run_ids"] as Array).has(state["run_id"]):
		return {"ok": false, "code": "duplicate_reward",
			"message": "本場獎勵已領取，不重複發獎（%s）" % state["run_id"]}
	(record["claimed_run_ids"] as Array).append(state["run_id"])
	record["runs"] = int(record["runs"]) + 1
	var victory := String(state["result"]) == "victory"
	if victory:
		record["wins"] = int(record["wins"]) + 1
	var table: Array = []
	var human_total := 0
	for s in state["seats"]:
		var score := contribution_score(s)
		if String(s["kind"]) != "ai_fill":
			human_total += score
		table.append({"seat_id": s["seat_id"], "name": s["name"], "kind": s["kind"],
			"score": score, "reward_eligible": String(s["kind"]) != "ai_fill",
			"takeover_rounds": int(s["takeover_rounds"])})
	var local_score := contribution_score(seat_by_id(state, "seat_0"))
	var share := 0.0
	if human_total > 0:
		share = float(local_score) / float(human_total)
	var room_size := int(state["room_size"])
	var credits := 0
	var materials := {"alloy": 0, "circuit": 0, "core_shard": 0}
	if victory:
		var base := 1200 + 300 * room_size
		credits = int(round(float(base) * (0.5 + 0.5 * share * float(int(state["human_count"])))))
		credits = maxi(int(round(float(base) * 0.5)), credits)
		materials = {"alloy": 30 + 5 * room_size, "circuit": 20 + 4 * room_size,
			"core_shard": 5}
	else:
		credits = 200 + 40 * room_size
	data["credits_local"] = int(data["credits_local"]) + credits
	for m in materials:
		data["materials"][m] = int(data["materials"][m]) + int(materials[m])
	var board := Leaderboard.submit_score(data, "mech_dungeon", local_score, victory)
	return {"ok": true, "mode": MODE, "victory": victory, "credits": credits,
		"materials": materials, "contribution_table": table,
		"local_score": local_score, "local_share": share,
		"leaderboard": board, "credits_left": int(data["credits_local"]),
		"runs": int(record["runs"]), "wins": int(record["wins"]),
		"run_id": state["run_id"]}

## 與未來 Colyseus 共用的狀態快照格式（JSON 安全，不含 rng）。
static func snapshot(state: Dictionary) -> Dictionary:
	var seats: Array = []
	for s in state["seats"]:
		seats.append({"seat_id": s["seat_id"], "player_id": s["player_id"],
			"mech_id": s["mech_id"], "name": s["name"], "kind": s["kind"],
			"hp": int(s["hp"]), "max_hp": int(s["max_hp"]),
			"energy": int(s["energy"]), "connected": bool(s["connected"]),
			"ai_takeover": bool(s["ai_takeover"]), "alive": bool(s["alive"]),
			"score": contribution_score(s)})
	var parts: Array = []
	for part_id in state["boss"]["parts"]:
		var p: Dictionary = state["boss"]["parts"][part_id]
		parts.append({"id": part_id, "hp": int(p["hp"]), "max_hp": int(p["max_hp"]),
			"destroyed": bool(p["destroyed"])})
	return {"mode": MODE, "run_id": state["run_id"],
		"room_size": int(state["room_size"]), "round": int(state["round"]),
		"seats": seats,
		"boss": {"name": state["boss"]["name"], "hp": int(state["boss"]["hp"]),
			"max_hp": int(state["boss"]["max_hp"]),
			"phase": int(state["boss"]["phase"]), "parts": parts},
		"finished": bool(state["finished"]), "result": String(state["result"])}

static func _log(state: Dictionary, text: String) -> void:
	(state["log"] as Array).append(text)
