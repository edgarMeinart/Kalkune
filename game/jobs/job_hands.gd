class_name JobHands
extends WorkView
## The own hands at the work with a tool: the gun goes down, the hands bring the thing and press it to its place until the work is done.


func bring(thing: Node3D) -> void:
	begin(null)
	if thing:
		for m: Node in [thing] + thing.find_children("*", "GeometryInstance3D", true, false):
			if m is GeometryInstance3D:
				m.layers = GunModels.LAYER_OWN
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		thing.visible = false
		_hands.add_child(thing)
		_sack = thing
	works = true
