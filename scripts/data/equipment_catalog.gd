extends RefCounted
## M2 裝備目錄：16 基礎槽 + 第 17 肩掛槽、稀有度、裝備定義（靜態資料）。
## 七實體核心部位承載 14 槽；擴充邏輯層承載 2 槽（無實體模型）；肩掛獨立管理。

const RARITIES := {
	"common": {"name": "普通", "color": "#f2f2f2"},
	"uncommon": {"name": "優良", "color": "#3ddc5a"},
	"rare": {"name": "稀有", "color": "#3d8bff"},
	"epic": {"name": "史詩", "color": "#b04dff"},
	"legendary": {"name": "傳說", "color": "#ff8c1a"},
	"mythic": {"name": "神話", "color": "#ff2a2a"},
}
const RARITY_ORDER := ["common", "uncommon", "rare", "epic", "legendary", "mythic"]

## 機體骨架限制（標準骨架）：總重量 / 總能源上限。
static var FRAME_LIMITS := {
	"standard": {"name": "標準骨架", "max_weight": 120.0, "max_energy": 100.0},
	"heavy": {"name": "重型骨架", "max_weight": 200.0, "max_energy": 160.0},
}

## slot: id, name, type（裝備相容類型）, core（七核心或 expansion）, offset（相對掛載點）, max_size（尺寸級 1=S 2=M 3=L）
const SLOTS := [
	{"id": "slot_head_sensor", "name": "頭部感測", "type": "head_sensor", "core": "head", "offset": Vector3(0, 0.55, 0.1), "max_size": 2},
	{"id": "slot_head_armor", "name": "頭部裝甲", "type": "head_armor", "core": "head", "offset": Vector3(0, 0.28, -0.05), "max_size": 2},
	{"id": "slot_torso_core", "name": "軀幹核心", "type": "torso_core", "core": "torso", "offset": Vector3(0, 0.62, 0.45), "max_size": 2},
	{"id": "slot_torso_armor", "name": "軀幹裝甲", "type": "torso_armor", "core": "torso", "offset": Vector3(0, 0.45, 0.38), "max_size": 3},
	{"id": "slot_weapon_l", "name": "左臂武器", "type": "arm_weapon", "core": "arm_l", "offset": Vector3(-0.25, -1.75, 0.15), "max_size": 2},
	{"id": "slot_weapon_r", "name": "右臂武器", "type": "arm_weapon", "core": "arm_r", "offset": Vector3(0.25, -1.75, 0.15), "max_size": 2},
	{"id": "slot_arm_armor_l", "name": "左臂裝甲", "type": "arm_armor", "core": "arm_l", "offset": Vector3(-0.35, -0.55, 0), "max_size": 2},
	{"id": "slot_arm_armor_r", "name": "右臂裝甲", "type": "arm_armor", "core": "arm_r", "offset": Vector3(0.35, -0.55, 0), "max_size": 2},
	{"id": "slot_shield_l", "name": "左臂護盾", "type": "shield", "core": "arm_l", "offset": Vector3(-0.55, -1.1, 0.25), "max_size": 3},
	{"id": "slot_leg_armor_l", "name": "左腿裝甲", "type": "leg_armor", "core": "leg_l", "offset": Vector3(0, 0.75, 0.32), "max_size": 2},
	{"id": "slot_leg_armor_r", "name": "右腿裝甲", "type": "leg_armor", "core": "leg_r", "offset": Vector3(0, 0.75, 0.32), "max_size": 2},
	{"id": "slot_booster_l", "name": "左腿推進器", "type": "booster", "core": "leg_l", "offset": Vector3(0, 0.35, -0.42), "max_size": 2},
	{"id": "slot_booster_r", "name": "右腿推進器", "type": "booster", "core": "leg_r", "offset": Vector3(0, 0.35, -0.42), "max_size": 2},
	{"id": "slot_backpack_module", "name": "背包模組", "type": "backpack_module", "core": "backpack", "offset": Vector3(0, 0.75, -0.1), "max_size": 3},
	{"id": "slot_expansion_chip", "name": "擴充晶片", "type": "expansion_chip", "core": "expansion", "offset": Vector3.ZERO, "max_size": 1},
	{"id": "slot_expansion_system", "name": "擴充系統", "type": "expansion_system", "core": "expansion", "offset": Vector3.ZERO, "max_size": 2},
	{"id": "slot_shoulder_weapon", "name": "肩掛武器", "type": "shoulder_weapon", "core": "torso", "offset": Vector3(0.75, 1.05, -0.1), "max_size": 3, "requires_unlock": true},
]

## 裝備定義：shape 為程序化 3D 造型代號；ammo_max>0 者為史詩以上武器/護盾補給（與本體分離）。
const DEFS := {
	"sensor_basic": {"name": "基礎感測器", "type": "head_sensor", "rarity": "common", "level": 1, "weight": 2.0, "energy": 3.0, "size": 1, "frame": "standard", "shape": "sensor", "color": "#9fd8ff", "stats": {"感知": 5}},
	"sensor_eagle": {"name": "鷹眼感測陣列", "type": "head_sensor", "rarity": "rare", "level": 5, "weight": 3.0, "energy": 8.0, "size": 2, "frame": "standard", "shape": "sensor", "color": "#3d8bff", "stats": {"感知": 18, "命中": 6}},
	"helm_plate": {"name": "複合頭盔裝甲", "type": "head_armor", "rarity": "uncommon", "level": 3, "weight": 5.0, "energy": 0.0, "size": 2, "frame": "standard", "shape": "plate", "color": "#7a8a99", "stats": {"防禦": 8}},
	"core_basic": {"name": "基礎動力核心", "type": "torso_core", "rarity": "common", "level": 1, "weight": 8.0, "energy": -20.0, "size": 2, "frame": "standard", "shape": "core", "color": "#ffd23d", "stats": {"能源回復": 4}},
	"core_fusion": {"name": "聚變核心", "type": "torso_core", "rarity": "epic", "level": 10, "weight": 10.0, "energy": -45.0, "size": 2, "frame": "standard", "shape": "core", "color": "#b04dff", "stats": {"能源回復": 14}},
	"chest_plate": {"name": "胸甲強化板", "type": "torso_armor", "rarity": "uncommon", "level": 3, "weight": 12.0, "energy": 0.0, "size": 3, "frame": "standard", "shape": "plate_big", "color": "#4a6a8a", "stats": {"防禦": 16}},
	"chest_heavy": {"name": "重型反應裝甲", "type": "torso_armor", "rarity": "rare", "level": 8, "weight": 30.0, "energy": 5.0, "size": 3, "frame": "heavy", "shape": "plate_big", "color": "#5a4a6a", "stats": {"防禦": 40}},
	"rifle_basic": {"name": "制式步槍", "type": "arm_weapon", "rarity": "common", "level": 1, "weight": 6.0, "energy": 4.0, "size": 2, "frame": "standard", "shape": "rifle", "color": "#3a3f47", "stats": {"攻擊": 12}},
	"beam_rifle": {"name": "光束步槍", "type": "arm_weapon", "rarity": "epic", "level": 10, "weight": 7.0, "energy": 18.0, "size": 2, "frame": "standard", "shape": "rifle", "color": "#b04dff", "ammo_max": 30, "stats": {"攻擊": 42}},
	"cannon_huge": {"name": "巨型攻城炮", "type": "arm_weapon", "rarity": "rare", "level": 8, "weight": 45.0, "energy": 25.0, "size": 3, "frame": "standard", "shape": "cannon", "color": "#8a5a2a", "stats": {"攻擊": 65}},
	"arm_plate": {"name": "前臂裝甲", "type": "arm_armor", "rarity": "common", "level": 1, "weight": 4.0, "energy": 0.0, "size": 2, "frame": "standard", "shape": "plate", "color": "#6a7a8a", "stats": {"防禦": 6}},
	"shield_basic": {"name": "合金護盾", "type": "shield", "rarity": "uncommon", "level": 3, "weight": 10.0, "energy": 2.0, "size": 3, "frame": "standard", "shape": "shield", "color": "#2a7a9a", "stats": {"格擋": 20}},
	"shield_energy": {"name": "能量護盾發生器", "type": "shield", "rarity": "legendary", "level": 15, "weight": 8.0, "energy": 30.0, "size": 2, "frame": "standard", "shape": "shield", "color": "#ff8c1a", "ammo_max": 50, "stats": {"格擋": 60}},
	"leg_plate": {"name": "腿部裝甲", "type": "leg_armor", "rarity": "common", "level": 1, "weight": 5.0, "energy": 0.0, "size": 2, "frame": "standard", "shape": "plate", "color": "#5a6a7a", "stats": {"防禦": 7}},
	"booster_basic": {"name": "噴射推進器", "type": "booster", "rarity": "uncommon", "level": 3, "weight": 6.0, "energy": 10.0, "size": 2, "frame": "standard", "shape": "booster", "color": "#e07a2a", "stats": {"機動": 10}},
	"backpack_radar": {"name": "戰術雷達模組", "type": "backpack_module", "rarity": "rare", "level": 5, "weight": 7.0, "energy": 9.0, "size": 2, "frame": "standard", "shape": "module", "color": "#2a9a7a", "stats": {"感知": 14}},
	"chip_overclock": {"name": "超頻晶片", "type": "expansion_chip", "rarity": "rare", "level": 5, "weight": 0.5, "energy": 6.0, "size": 1, "frame": "standard", "shape": "none", "color": "#3d8bff", "stats": {"攻速": 8}},
	"sys_cooling": {"name": "液冷散熱系統", "type": "expansion_system", "rarity": "uncommon", "level": 3, "weight": 4.0, "energy": 5.0, "size": 2, "frame": "standard", "shape": "none", "color": "#3ddc5a", "stats": {"散熱": 12}},
	"shoulder_missile": {"name": "肩掛飛彈艙", "type": "shoulder_weapon", "rarity": "epic", "level": 12, "weight": 16.0, "energy": 14.0, "size": 3, "frame": "standard", "shape": "missile_pod", "color": "#b04dff", "ammo_max": 24, "stats": {"攻擊": 55}},
	"shoulder_railgun_paid": {"name": "付費磁軌炮", "type": "shoulder_weapon", "rarity": "mythic", "level": 20, "weight": 18.0, "energy": 28.0, "size": 3, "frame": "standard", "shape": "cannon", "color": "#ff2a2a", "ammo_max": 16, "paid": true, "stats": {"攻擊": 95}},
}

static func slot_by_id(slot_id: String) -> Dictionary:
	for s in SLOTS:
		if s["id"] == slot_id:
			return s
	return {}

static func def_by_id(def_id: String) -> Dictionary:
	return DEFS.get(def_id, {})

static func rarity_rank(rarity: String) -> int:
	return RARITY_ORDER.find(rarity)

static func is_epic_plus(rarity: String) -> bool:
	return rarity_rank(rarity) >= rarity_rank("epic")
