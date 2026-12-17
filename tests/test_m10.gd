extends SceneTree
## M10 SRW式格子戰鬥測試
const Battle := preload("res://scripts/battle/battle_system.gd")
const Stage := preload("res://scripts/battle/battle_stage3d.gd")
var fail := 0
func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fail += 1
func _init() -> void:
	var data := {"robot_name": "測試機", "equipped": {}, "instances": {}, "backpack": [], "stash": []}
	var allies: Array = [Battle.make_player_unit(data), Battle.make_ally_unit(0)]
	var enemies := Battle.make_enemy_units(0)
	var st := Battle.start_battle(allies, enemies, 0, 12345)
	check(st["ok"], "start")
	check((allies[0]["pos"] as Vector2i).x == 2 and (enemies[0]["pos"] as Vector2i).x == 5, "grid positions")
	check(Battle.terrain_at(Vector2i(4,1)) == "forest" and Battle.terrain_at(Vector2i(7,4)) == "water", "terrain")
	var reach := Battle.reachable_cells(st, allies[0])
	check(reach.size() > 5 and not reach.has(Vector2i(7,4)), "reachable no water")
	var cur := Battle.current_unit(st)
	# 移動測試（找玩家回合或直接 move_unit）
	var before: Vector2i = allies[0]["pos"]
	var mv := Battle.move_unit(st, allies[0], reach[0])
	check(mv["ok"] and allies[0]["pos"] != before, "move once")
	check(not Battle.move_unit(st, allies[0], before)["ok"], "move twice rejected")
	allies[0]["pos"] = before; allies[0]["moved"] = false
	# 射程外拒絕
	enemies[0]["pos"] = Vector2i(11, 0)
	check(not Battle.in_range(allies[0], enemies[0], Battle.ATTACK_RANGE), "out of range")
	enemies[0]["pos"] = Vector2i(5, 2)
	# 完整戰鬥至結束（AI移動+反擊不卡死）
	var guard := 0
	while not st["finished"] and guard < 300:
		guard += 1
		Battle.run_ai_turns(st)
		if st["finished"]: break
		var c := Battle.current_unit(st)
		if c.is_empty(): break
		var foes := Battle.alive_units(st, "enemy")
		if foes.is_empty(): break
		# 玩家先移動靠近再攻擊
		if not Battle.in_range(c, foes[0], Battle.ATTACK_RANGE):
			var best: Vector2i = c["pos"]; var bs := 9999
			for cell in Battle.reachable_cells(st, c):
				var d := Battle.grid_distance(cell, foes[0]["pos"])
				if d < bs: bs = d; best = cell
			Battle.player_action(st, {"type": "move", "cell": best})
		var r := Battle.player_action(st, {"type": "attack", "target_id": foes[0]["id"]})
		if not r["ok"]:
			Battle.player_action(st, {"type": "defend"})
		Battle.advance_after_player(st)
	check(st["finished"], "battle finishes guard=%d" % guard)
	check((st["events"] as Array).size() > 0, "cutin events recorded")
	var ev: Dictionary = st["events"][0]
	check(ev.has("dialogue") and ev.has("damage"), "event dialogue+damage")
	# 舞台格子+高亮+特寫
	var stage = Stage.new()
	root.add_child(stage)
	var st2 := Battle.start_battle([Battle.make_player_unit(data)], Battle.make_enemy_units(0), 0, 7)
	stage.setup(st2)
	check(stage.unit_count() == 4, "stage units")
	stage.show_highlights([Vector2i(1,1), Vector2i(2,2)], Color.BLUE)
	check(stage.highlight_count() == 2, "highlights")
	stage.clear_highlights()
	check(stage.highlight_count() == 0, "clear highlights")
	stage.play_cutin("ally_player", "enemy_0", 123, "attack")
	check(true, "cutin no crash")
	# 字型
	var font = load("res://assets/fonts/noto_sans_tc.tres")
	var missing := []
	for ch in "格子地圖移動射程森林山地水域目標鎖定全力出擊反擊特寫":
		if not font.has_char(ch.unicode_at(0)): missing.append(ch)
	check(missing.is_empty(), "font has_char %s" % str(missing))
	print("TEST_RESULT fail=", fail)
	quit(fail)
