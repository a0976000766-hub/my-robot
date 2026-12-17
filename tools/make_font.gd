extends SceneTree
## 由子集 TTF 建立 FontFile .tres，印 SAVE_ERR（字型四步之二）。
## 用法：godot --headless --script tools/make_font.gd -- /tmp/myrobot_subset.ttf

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := args[0] if args.size() > 0 else "/tmp/myrobot_subset.ttf"
	var font := FontFile.new()
	font.data = FileAccess.get_file_as_bytes(src)
	var err := ResourceSaver.save(font, "res://assets/fonts/noto_sans_tc.tres")
	print("SAVE_ERR=", err)
	quit(0 if err == OK else 1)
