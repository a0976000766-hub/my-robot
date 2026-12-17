extends RefCounted
## M7 排行榜（本地 MOCK）：三榜（機甲副本貢獻/一般副本貢獻/機甲勝場分）、賽季、
## 模擬玩家名單明示 MOCK、本機玩家最佳分與名次、分數合理性上限檢查。
## 狀態：MOCK — 無伺服器；正式排行榜須由權威伺服器判定分數（防作弊），CONNECTED PENDING。

const MODE := "MOCK"
const SEASON := "2026-12 賽季（MOCK）"
const CATEGORIES := {
	"mech_dungeon": {"name": "機甲副本貢獻榜", "score_cap": 20000},
	"general_dungeon": {"name": "一般副本貢獻榜", "score_cap": 20000},
	"mech_wins": {"name": "機甲勝場榜", "score_cap": 100000},
}
const MOCK_NAMES := ["模擬・蒼藍騎士", "模擬・夜行者", "模擬・鐵壁阿伯",
	"模擬・櫻花機師", "模擬・深海獵手", "模擬・雷霆小隊長", "模擬・廢土旅人",
	"模擬・星塵工匠"]
const MOCK_MECH_NAMES := ["蒼穹號", "夜梟", "鐵壁", "櫻吹雪", "深淵行者",
	"雷霆", "荒原之心", "星塵"]
const MOCK_SEED_SCORES := {
	"mech_dungeon": [4200, 3850, 3400, 3100, 2750, 2400, 2050, 1700],
	"general_dungeon": [3600, 3300, 2950, 2600, 2300, 1980, 1650, 1320],
	"mech_wins": [12500, 11000, 9600, 8300, 7100, 5900, 4700, 3500],
}

## 確保存檔具備排行榜欄位並種子模擬名單（舊存檔遷移）。
static func ensure_state(data: Dictionary) -> Dictionary:
	if not data.has("leaderboard") or not (data["leaderboard"] is Dictionary):
		data["leaderboard"] = {"season": SEASON, "boards": {}}
	var lb: Dictionary = data["leaderboard"]
	if not lb.has("boards") or not (lb["boards"] is Dictionary):
		lb["boards"] = {}
	for cat in CATEGORIES:
		if not (lb["boards"] as Dictionary).has(cat):
			var entries: Array = []
			var scores: Array = MOCK_SEED_SCORES[cat]
			for i in scores.size():
				entries.append({
					"player_id": "mock_player_%d" % i,
					"name": MOCK_NAMES[i], "mech_name": MOCK_MECH_NAMES[i],
					"score": int(scores[i]), "wins": 12 - i, "runs": 16 - i,
					"mock": true})
			lb["boards"][cat] = entries
	return data

static func _sorted(entries: Array) -> Array:
	var out := entries.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		return int(a["wins"]) > int(b["wins"]))
	return out

## 取得榜單前 n 名（附 rank 與 is_local 標記）。
static func top(data: Dictionary, category: String, n: int = 10) -> Array:
	ensure_state(data)
	if not CATEGORIES.has(category):
		return []
	var entries := _sorted(data["leaderboard"]["boards"][category])
	var local_id := String(data.get("player_id", "player_local_001"))
	var out: Array = []
	for i in mini(n, entries.size()):
		var e: Dictionary = (entries[i] as Dictionary).duplicate()
		e["rank"] = i + 1
		e["is_local"] = String(e["player_id"]) == local_id
		out.append(e)
	return out

## 本機玩家在某榜的名次（未上榜回 0）與最佳分。
static func local_rank(data: Dictionary, category: String) -> Dictionary:
	ensure_state(data)
	if not CATEGORIES.has(category):
		return {"rank": 0, "score": 0, "total": 0}
	var entries := _sorted(data["leaderboard"]["boards"][category])
	var local_id := String(data.get("player_id", "player_local_001"))
	for i in entries.size():
		if String(entries[i]["player_id"]) == local_id:
			return {"rank": i + 1, "score": int(entries[i]["score"]),
				"wins": int(entries[i]["wins"]), "runs": int(entries[i]["runs"]),
				"total": entries.size()}
	return {"rank": 0, "score": 0, "wins": 0, "runs": 0, "total": entries.size()}

## 提交本機分數：保留最佳分、累計場次/勝場；異常分數（負數/超過上限）拒絕（防作弊雛形，
## 正式版由伺服器以戰鬥紀錄重算，不接受客戶端自報）。
static func submit_score(data: Dictionary, category: String, score: int,
		victory: bool) -> Dictionary:
	ensure_state(data)
	if not CATEGORIES.has(category):
		return {"ok": false, "code": "bad_category", "message": "榜單不存在"}
	var cap := int(CATEGORIES[category]["score_cap"])
	if score < 0 or score > cap:
		return {"ok": false, "code": "score_out_of_range",
			"message": "分數異常，已拒絕上榜（正式版由伺服器判定）"}
	var entries: Array = data["leaderboard"]["boards"][category]
	var local_id := String(data.get("player_id", "player_local_001"))
	var mech_name := "巨型機甲"
	if data.has("mech") and data["mech"] is Dictionary:
		mech_name = String(data["mech"].get("name", mech_name))
	var found: Dictionary = {}
	for e in entries:
		if String(e["player_id"]) == local_id:
			found = e
			break
	var is_best := false
	if found.is_empty():
		found = {"player_id": local_id,
			"name": String(data.get("robot_name", "初號機")) + "（你）",
			"mech_name": mech_name, "score": score,
			"wins": 1 if victory else 0, "runs": 1, "mock": false}
		entries.append(found)
		is_best = true
	else:
		found["runs"] = int(found["runs"]) + 1
		if victory:
			found["wins"] = int(found["wins"]) + 1
		found["mech_name"] = mech_name
		if score > int(found["score"]):
			found["score"] = score
			is_best = true
	var r := local_rank(data, category)
	return {"ok": true, "mode": MODE, "category": category,
		"category_name": CATEGORIES[category]["name"],
		"rank": int(r["rank"]), "best_score": int(r["score"]),
		"submitted_score": score, "is_best": is_best,
		"message": "%s：最佳分 %d，目前第 %d 名（MOCK 本地榜）" % [
			CATEGORIES[category]["name"], int(r["score"]), int(r["rank"])]}

## 賽季結算（MOCK）：回傳各榜本機名次後重置模擬名單與本機紀錄，賽季名稱遞增標記。
static func settle_season(data: Dictionary, new_season: String) -> Dictionary:
	ensure_state(data)
	var summary := {}
	for cat in CATEGORIES:
		summary[cat] = local_rank(data, cat)
	data["leaderboard"] = {"season": new_season, "boards": {}}
	ensure_state(data)
	return {"ok": true, "mode": MODE, "summary": summary,
		"season": new_season, "message": "賽季已結算並重置（MOCK）"}
