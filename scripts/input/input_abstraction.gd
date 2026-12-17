extends RefCounted
## Input Abstraction Layer：觸控/滑鼠/鍵盤統一轉成遊戲指令。
## 指令格式：{"type": "rotate", "delta": Vector2} / {"type": "zoom", "factor": float}

var _dragging := false
var _touches: Dictionary = {} # index -> Vector2
var _pinch_dist := 0.0

func handle_event(event: InputEvent) -> Array[Dictionary]:
	var cmds: Array[Dictionary] = []
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cmds.append({"type": "zoom", "factor": 0.9})
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cmds.append({"type": "zoom", "factor": 1.1})
	elif event is InputEventMouseMotion and _dragging:
		cmds.append({"type": "rotate", "delta": (event as InputEventMouseMotion).relative})
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		_pinch_dist = _current_pinch()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			var d := _current_pinch()
			if _pinch_dist > 0.0 and d > 0.0:
				cmds.append({"type": "zoom", "factor": _pinch_dist / d})
			_pinch_dist = d
		else:
			cmds.append({"type": "rotate", "delta": sd.relative})
	elif event is InputEventKey and (event as InputEventKey).pressed:
		match (event as InputEventKey).keycode:
			KEY_LEFT, KEY_A:
				cmds.append({"type": "rotate", "delta": Vector2(-24, 0)})
			KEY_RIGHT, KEY_D:
				cmds.append({"type": "rotate", "delta": Vector2(24, 0)})
			KEY_UP, KEY_W:
				cmds.append({"type": "zoom", "factor": 0.92})
			KEY_DOWN, KEY_S:
				cmds.append({"type": "zoom", "factor": 1.08})
	return cmds

func _current_pinch() -> float:
	if _touches.size() < 2:
		return 0.0
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)

func is_dragging() -> bool:
	return _dragging or _touches.size() == 1
