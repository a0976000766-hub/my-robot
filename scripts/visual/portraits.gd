extends RefCounted
## M11 原創動畫風立繪：主角機/駕駛員/友軍機/敵指揮機，戰鬥對話框與機庫共用。
const Data := preload("res://scripts/visual/portraits_data.gd")
static var _cache: Dictionary = {}

const NAMES := {"hero": "主角機立繪", "pilot": "駕駛員立繪", "ally": "友軍機立繪", "enemy": "敵指揮機立繪"}

static func texture(portrait_id: String) -> Texture2D:
	if _cache.has(portrait_id):
		return _cache[portrait_id]
	if not Data.DATA.has(portrait_id):
		return null
	var img := Image.new()
	var err := img.load_webp_from_buffer(Marshalls.base64_to_raw(String(Data.DATA[portrait_id])))
	if err != OK:
		push_warning("立繪解碼失敗: " + portrait_id)
		return null
	var tex := ImageTexture.create_from_image(img)
	_cache[portrait_id] = tex
	return tex

static func portrait_id_for_unit(unit: Dictionary) -> String:
	if String(unit.get("side", "")) == "enemy":
		return "enemy"
	if String(unit.get("id", "")) == "ally_player":
		return "pilot"
	return "ally"

static func make_rect(portrait_id: String, size: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "Portrait_" + portrait_id
	rect.texture = texture(portrait_id)
	rect.custom_minimum_size = size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
