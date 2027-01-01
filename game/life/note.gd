class_name LifeNote
extends LifeThing
## A letter, a photograph or a school book that somebody left. Who reads it has it in his list (`LifeNotePage.found`).

const MODELS := {"letter": "letter", "photo": "photo", "book": "notebook"}


func make() -> void:
	var n := mesh(MODELS[row.sort])
	n.rotation.x = -PI / 2.0 if life.models.mesh(MODELS[row.sort]).get_aabb().size.y > 0.06 else 0.0
	var hit := world.ray(position + Vector3(0, 0.35, 0), position - Vector3(0, 0.9, 0), Site.LAYER_WORLD | 128)
	if hit:
		position = hit.position + hit.normal * 0.004


func usable(from: Vector3, to: Vector3) -> Dictionary:
	var d := aimed(from, to, 0.03, 0.22)
	return {} if d < 0.0 else {"dist": d - 0.15, "parts": [{"icon": "eye"}], "text": I18n.text("life.read.%s" % row.sort), "use": func() -> void:
		play("life_paper")
		life.page.show_note(row)}
