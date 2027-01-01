class_name LifeGasBottle
extends LifeThing
## A bottle of propane at a wall. The first bullet makes a flame at its valve, some seconds later it bursts: time to run, or to lure the dead
## there. The server has the damage.

const VALVE := Vector3(0, 0.93, 0)

var _whole: MeshInstance3D
var _burst: MeshInstance3D
var _body: StaticBody3D
var _voice: Voice
var _light: Object
var _puff := 0.0


func make() -> void:
	_whole = mesh("gas_bottle")
	_burst = mesh("gas_bottle_burst")
	_body = solid("metal", [post(0.15, 0.96, Vector3.ZERO)])
	_show()


func _show() -> void:
	_whole.visible = state != 2
	_burst.visible = state == 2
	_body.collision_layer = Site.LAYER_WORLD if state != 2 else 0
	if state == 1 and _light == null:
		_voice = loop("life_gas_hiss_loop")
		var fx := world.module(&"fx")
		_light = fx.flash(global_position + VALVE, "flame", 0.8) if fx else null
	elif state != 1:
		_calm()


func _calm() -> void:
	if _voice:
		_voice.stop(0.1)
	_voice = null
	if _light:
		_light.end()
	_light = null


func _exit_tree() -> void:
	_calm()


func change(to: int, from: Vector3, by: int) -> void:
	super(to, from, by)
	_show()
	if to == 2:
		bang(world, global_position, by == world.module(&"net").my_id)


func _process(delta: float) -> void:
	if state != 1:
		return
	_puff -= delta
	var fx := world.module(&"fx")
	if _puff > 0.0 or fx == null:
		return
	_puff = 0.045
	var way := (Vector3(0.55, 1.0, 0.2) + Vector3(randf_range(-0.1, 0.1), 0, randf_range(-0.1, 0.1))).normalized()
	fx.roll(global_position + VALVE, way * 4.2, 0.28, 0.07, 0.42, 1.0, -1.0, 1.0, 0.0, 1.0)
	if randf() < 0.3:
		fx.embers(global_position + VALVE + way * 0.5, 1)


## The burst at the foot `at`. `mine` = this page tells the server of the panes and lamps.
static func bang(game: World, at: Vector3, mine: bool) -> void:
	var middle := at + Vector3(0, 0.6, 0)
	var fx := game.module(&"fx")
	if fx:
		fx.blast(middle, &"car", "concrete", Vector3.UP)
		fx.flash(middle + Vector3(0, 0.5, 0), "c4", 0.55)
	var audio := game.module(&"audio")
	if audio:
		audio.blast("gas" if audio._t.blasts.has("gas") else "grenade", middle)
	var combat := game.module(&"weapons") as Combat
	if combat:
		combat._break_list({"g": combat._panes(middle, 7.0)}.merged(combat._break_round(middle, 4.0, 0.0, mine)), middle)
		combat._shove(middle, 5.0, mine)
	var destruction := game.module(&"destruction")
	if destruction:
		destruction.quake(middle, 1.1)
