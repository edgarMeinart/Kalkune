class_name NestShots
extends VehicleGuns
## The bullets of the machine guns in the nests: the flight, the hits and the effects are those of the guns of a BTR, with the numbers of a 12.7 mm round.

const W := 103                    ## on the server, and in `vehicle_guns` of game/audio/mix.json
const NSV := 2                    ## its place in `GUNS`
const LOOK := 1.8                 ## m: the flash

var sand_cm := 45.0


func _init(module: Node) -> void:
	super(module)
	name = "nest_shots"
	_seq = 1 << 25                # other numbers than the guns of the vehicles
	if GUNS.size() == NSV:
		GUNS.append(Gun.new(["nsv", 95.0, 0.08, 50, 6.0, 1800.0, 845.0, 0.0005, 0.8, 0.0016, 3.0, 0.6]))


func rules(def: Dictionary) -> void:
	for key: String in ["dmg", "cd", "mag", "reload", "range"]:
		GUNS[NSV].set(key, def[key])
	sand_cm = def.sand


## A round of the own gun out of `muzzle`: to the place that the sights show. Returns its number and its way.
func own(eye: Transform3D, muzzle: Vector3) -> Array:
	var look := -eye.basis.z
	var start := eye.origin + look * 1.9      # past the shield and the sacks
	var far := maxf(3.0, 1.9 + _reach(start, look, FAR, -1))
	var way := muzzle.direction_to(eye.origin + look * far)
	var side := way.cross(Vector3.UP).normalized()
	way = way.rotated(side, lift(NSV, maxf(20.0, far)))
	var r := GUNS[NSV].spread * sqrt(randf())
	var a := randf() * TAU
	way = (way + side * r * cos(a) + Vector3.UP * r * sin(a)).normalized()
	_seq += 1
	_add(true, _seq, vehicles.me, NSV, muzzle, way, -1)
	return [_seq, way]


func on_shot(ev: Dictionary) -> void:
	_add(false, int(ev.s), int(ev.id), NSV, VehicleKind.vec(ev.o), VehicleKind.vec(ev.d), -1)


## A bullet that only flies.
func show_one(id: int, muzzle: Vector3, way: Vector3) -> void:
	_seq += 1
	_add(false, _seq, id, NSV, muzzle, way, -1)


func on_land(ev: Dictionary) -> void:
	super(ev.merged({"w": FIRST + NSV}, true))


func _through_sand(b: Bullet, way: Vector3, hit: Dictionary) -> bool:
	if b.sand < 0.0:
		b.sand = sand_cm
	return super(b, way, hit)
