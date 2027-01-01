class_name LifeRadioSet
extends LifeThing
## A radio on a bench or on a chopping block. Who switches it on draws the dead there (the server decides), a bullet breaks it.

const UP := 0.1

var _voice: Voice
var _scale: MeshInstance3D
var _glow: ShaderMaterial
var _set: Node3D
var _wire: MeshInstance3D


func make() -> void:
	_set = Node3D.new()
	add_child(_set)
	if row.get("on", "") == "block":
		mesh("block").position = Vector3(0, -0.44, 0)
	mesh("radio", _set)
	_wire = mesh("radio_antenna", _set)
	_wire.rotation.z = -0.35
	_scale = mesh("radio_dial", _set)
	_glow = life.models.glowing("radio_dial")
	_scale.material_override = _glow
	solid("wood", [box(Vector3(0.28, 0.2, 0.1), Vector3(0, 0.1, 0))])
	_show()


func _show() -> void:
	if _glow:
		_glow.set_shader_parameter("glow", Vector3(1.0, 0.62, 0.24) * (0.9 if state == 1 else 0.0))
	_set.rotation = Vector3(-PI / 2.0, 0.4, 0) if state == 2 else Vector3.ZERO
	_set.position.y = 0.045 if state == 2 else 0.0
	_wire.visible = state != 2
	if state == 1 and _voice == null:
		_voice = loop("life_radio_loop")
	elif state != 1 and _voice:
		_voice.stop(0.15)
		_voice = null


func change(to: int, from: Vector3, by: int) -> void:
	super(to, from, by)
	if to < 2:
		play("life_radio_click")
	else:
		var fx := world.module(&"fx")
		if fx:
			fx.electric(global_position + Vector3(0, UP, 0), Vector3.UP, 0.5)
	_show()


func _process(_delta: float) -> void:
	if state == 1 and _voice == null and Engine.get_process_frames() % 30 == 0:      # the sounds can come after the radio
		_show()


func _exit_tree() -> void:
	if _voice:
		_voice.stop(0.2)
		_voice = null


func usable(from: Vector3, to: Vector3) -> Dictionary:
	var d := aimed(from, to, UP, 0.2)
	if d < 0.0 or state == 2:
		return {}
	return {"dist": d, "parts": [{"icon": "radio", "cls": "ban" if state else ""}], "text": I18n.text("life.radio.off" if state else "life.radio.on"), "use": func() -> void: life.send({"t": "luse", "i": id})}
