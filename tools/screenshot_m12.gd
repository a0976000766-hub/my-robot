extends SceneTree
## M12 工坊場景截圖（xvfb + opengl3）：等角視角機庫全景。
func _init() -> void:
    _run.call_deferred()
func _run() -> void:
    var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
    root.add_child(inst)
    for i in 30:
        await process_frame
    inst._yaw = 0.72
    inst._pitch = 0.6
    inst._zoom = 13.5
    inst._update_camera()
    for i in 25:
        await process_frame
    var img := root.get_texture().get_image()
    img.save_png("res://docs/m12_screenshot.png")
    print("SCREENSHOT_SAVED ", img.get_size())
    quit(0)
