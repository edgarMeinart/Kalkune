class_name WorksOutline
extends MeshInstance3D
## The outline of a piece that does not stand yet: its foot on the ground, its height as thin edges, green or red. One draw call.

const GREEN := Color(0.35, 1.0, 0.45)
const RED := Color(1.0, 0.22, 0.14)
const EDGE := 0.025

var _paint := new_paint()


static func new_paint() -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	out.vertex_color_use_as_albedo = true
	out.cull_mode = BaseMaterial3D.CULL_DISABLED
	out.disable_fog = true
	return out


func _init() -> void:
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func paint(good: bool, alpha := 1.0) -> void:
	_paint.albedo_color = Color(GREEN if good else RED, alpha)


## `ground` = the heights at `WorksLayout.ground_places`, against the place of the piece.
func shape(kind: Dictionary, pose: Transform3D, ground: PackedFloat32Array) -> void:
	transform = pose
	var half := WorksLayout.half_of(kind)
	var side := WorksLayout.THICK / 2.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last: Array[Vector3] = []
	var n := roundi(2.0 * half / WorksLayout.REACH)
	for i in n + 1:
		var s := lerpf(-half, half, float(i) / n)
		var line := WorksLayout.on_line(kind, s)
		var y := WorksLayout.ground_at(ground, half, s) + 0.03
		var now: Array[Vector3] = []
		for z: float in [-side, side]:
			for h: float in [0.0, WorksLayout.top_of(kind, s)]:
				var p := line * Vector3(0, 0, z)
				now.append(Vector3(p.x, y + h, p.z))
		if last:
			_quad(tool, last[0], now[0], now[2], last[2], 0.42)
			for f: int in [0, 2]:
				_quad(tool, last[f], now[f], now[f + 1], last[f + 1], 0.10)
				for h: int in 2:
					_quad(tool, last[f + h], now[f + h], now[f + h] + Vector3.UP * EDGE, last[f + h] + Vector3.UP * EDGE, 0.95)
		if i == 0 or i == n:
			var wide := line.basis.x * EDGE
			for f: int in [0, 2]:
				_quad(tool, now[f], now[f] + wide, now[f + 1] + wide, now[f + 1], 0.95)
			for h: int in 2:
				_quad(tool, now[h], now[2 + h], now[2 + h] + Vector3.UP * EDGE, now[h] + Vector3.UP * EDGE, 0.95)
			_quad(tool, now[0], now[2], now[3], now[1], 0.10)
		last = now
	mesh = tool.commit()


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, alpha: float) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		tool.set_color(Color(1, 1, 1, alpha))
		tool.add_vertex(p)
