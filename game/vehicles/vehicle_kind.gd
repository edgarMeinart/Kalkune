class_name VehicleKind
extends RefCounted
## The numbers in which the kinds of vehicles differ: 0 = Moskvich-2140 SL, 1 = BTR-80, and the rows of `ROWS`. No number of one kind stands in the
## common code. A new kind = a row of `ROWS`, its file in `CarModel.FILES`, and the row with the same number in `KINDS` of cars.rs of the server. All places are in the frame of the vehicle: forward −Z, up +Y, right +X, the origin on the ground midway
## between the first and the last axle.

## A firing port with the seat behind it.
class Port:
	var at: Vector3                    ## the middle of its ball
	var eye: Vector3                   ## before the plate: what the shooter sees through the glass
	var middle: float                  ## rad against the front of the hull, + = left: the middle of its angle, and half of it
	var half: float
	var pitch: Vector2                 ## how far the gun goes down and up

	## The way of a look (yaw against the hull, pitch) that the ball allows.
	func held(yaw: float, up: float) -> Vector2:
		return Vector2(clampf(yaw, middle - half, middle + half), clampf(up, pitch.x, pitch.y))

const BTR := 1
const G := 9.81
const NIBBLE := 0.03                   ## m of suspension length for 1 in a frame of the BTR
const BTR_MASS := 13600.0
const CAR_MASS := 1100.0
## A zombie before a vehicle, as the server (`Contact` in cars.rs). Below FALL_MIN (m/s) it is only pushed, from RUN_MIN it is hurt.
const FALL_MIN := 2.0
const RUN_MIN := 4.2
const ROLL_MIN := 1.5                  ## m/s: from here the BTR rolls over all but a boss, forward and back
enum Fall { DOWN, FOLD, BONNET, SPIN, WHEEL, THROW }
## m/s that a body costs the car: from this speed so many
const BODY_LOSS: Array[Vector2] = [Vector2(16.0, 2.6), Vector2(9.0, 2.0), Vector2(RUN_MIN, 1.4), Vector2(FALL_MIN, 0.6)]

## The ports of the BTR-80, by seat: x, y, z of the ball and the angle of the gun from the front of the hull to the right, how far it
## goes down and up (degrees).
## Places: the model (`PORTS` of blender/build_btr.py). Angles: figure 5.31 of the Soviet manual. `PORTS` in cars.rs of the server is the
## same table. The ports in the right cheek and in the left door have no seat of the game behind them.
const PORTS: Dictionary[int, Array] = {
	1: [0.663, 1.591, -2.926, -10.0, 30.0, -15.0, 35.0],
	3: [1.169, 1.562, -1.195, 25.0, 60.0, -20.0, 30.0],
	4: [-1.169, 1.562, -1.195, -68.0, -28.0, -20.0, 30.0],
	5: [1.148, 1.590, -0.478, 55.0, 90.0, -20.0, 30.0],
	6: [-1.148, 1.590, -0.478, -95.0, -45.0, -20.0, 30.0],
	7: [1.215, 1.501, 0.031, 55.0, 85.0, -20.0, 30.0],
}
const PORT_BACK := 1.10                ## m: the seat of the shooter behind the ball
const PORT_HIPS := 1.0

var id: int
var hp: float
var half: Vector3                      ## the box, as the server
var box_y: float
var box_z: float
var wheels: Array[Vector2]             ## x, z
var connect_y: float
var rest: float
var radius: float
var radii: Array[float]                ## of each wheel when they differ, else []
var flat_radius: float
var wheel_w: float
var stops_at_steps := false            ## a slow wheel does not climb a high curb. The BTR does: it must also get out of a deep pit
var mass: float
var com: Vector3
var inertia: Vector3
var anti_roll: float                   ## N for each m of the difference of the two suspension lengths of an axle
var lean_h := 0.0                      ## m: the turn tips a high hull with this arm (its wheels push almost without one)
var stiffness: float
var compression: float
var relaxation: float
var travel: float
var most_force: float
var steer_by: Array[float]             ## the part of the steering angle of each wheel
var drives: Array[float]               ## the part of the force of each wheel; [] = all with contact, locked differentials
var driven: Array[int]
var brakes: Array[float]               ## N
var handbrake: float
var hand: Array[bool]
var hand_side: float                   ## the part of the side grip that the wheels keep with the handbrake: the tail slides
var parked: float
var parks: Array[bool]
var flat_drag: float                   ## N: a flat tyre brakes its wheel, so the car pulls to its side
var flat_slip: float
var flat_side: float
var flat_pull: float                   ## rad of steering at 10 m/s and more
var cd_a: float
var roll_n := 0.0                      ## N, or `roll` = a part of the weight for each surface
var roll: Dictionary[String, float]
var roll_else := 0.0
var slip: float                        ## the grip of a tyre on dry asphalt
var wet: float
var grip: Dictionary[String, float]
var grip_else: float
var engine: Drive.Motor
var loops: Array[Array]                ## [sound, the engine speed of the recording]
var bands: Array[Vector2]              ## rpm: two neighbours mix only here
var sounds: Dictionary[String, String]
var sphere: float                      ## m: round the vehicle, for the bullets
# deep water: the cabin is `cabin_h` high with its middle at `cabin_y`. The closed car floats (`lift` × its weight), the water
# fills it, and then it sinks (`lift_full`). The lift never fits a level at which the water stops: a deep car fills to the end
var swims: bool
var cabin_y: float
var cabin_h: float
var lift: float
var lift_full: float
var nose: float                        ## the part of the lift in front: the engine pulls the nose down
var floats: Array[Vector2]
var drag: Vector2                      ## of the water: 1/m of the speed, 1/s for 1 m of water
var jet_force := 0.0
var jet_turn := 0.0
var jet_back := 0.0
var floor_y: float
var doors_of: Array[Array]             ## the doors of each seat
var hit_dv: float                      ## m/s in one step: a crash
var body_h: float                      ## m: so high a wheel climbs over a body that lies
var shove: float                       ## kJ: the engine pushes over what needs less (things.gd); it costs only the weight of the thing …
var shove_loss := INF                  ## m/s: … and no more than this
var armour: bool
var clips := -1                        ## those of the dead on it, at its doors and under it: 0 = of the Moskvich, 1 = of the BTR, −1 = its form fits none
var crushes := Vector2.ZERO            ## from this speed (m/s) it rolls over all but a boss, with at least this damage
var things := Vector4.ZERO             ## half width, half length, the lowest and the highest y of what it knocks down (things.gd)
var bumper_y := 0.5                    ## m: here it pushes what lies loose
var near_r := 6.0                      ## m: a player this near can touch it
var high := 1.5                        ## m: of its box for who stands beside it
var rattles := false                   ## the boards of a platform
var smoky := false                     ## a diesel: it smokes, and its wheels throw up dust
var hull_floor := 0.28                 ## m: the hulls start here: a bump of the road meets the wheels, not the sills
var hull_cuts := Vector2(-0.9, 1.4)    ## z: between the nose, the cabin and the tail
var engine_box := AABB(Vector3(-0.40, 0.30, -1.70), Vector3(0.80, 0.55, 0.90))      ## for a bullet: the engine bay and the fuel tank
var tank_box := AABB(Vector3(-0.55, 0.20, 1.35), Vector3(0.90, 0.25, 0.50))
var seat_pane: Array[int] = []         ## the pane beside each seat that its player can lower, −1 = none
var seat_names: Array[String] = []
var enter := "car.enter"              ## the text of the use key
var plan: Array[Rect2] = []            ## the seats from above in the units of VehiclePlan.AREA; [] = those of the Moskvich
var flames: float
var push: float                        ## the part of a blast that moves it
var lifts: float                       ## m/s: the wreck jumps
var wreck_turn: float
var hulls: Array[PackedVector3Array]
var plates: Array[PackedVector3Array]  ## more hulls for the players: the wheels of the BTR
var bumper := AABB()
var seats: Array[Vector3]
var seat_yaw: Array[float]
var eyes: Array[Vector3]
var leans: Dictionary[int, Vector3]
var ports: Dictionary[int, Port]       ## by seat
var exits: Array[Vector3]              ## [] = `exit_l`, `exit_r`
var exit_l: Vector3
var exit_r: Vector3
var lamp_at: Vector3
var engine_at: Vector3
var fuel_at: Vector3
var exhaust: Array[Vector3]
var turret_at: Vector3
var guns_at: Vector3
var muzzles: Array[Vector3]
var sight_at: Vector3
var eject_at: Vector3
var eject_way: Vector3
var meta: Dictionary


static func _car_engine() -> Drive.Motor:
	var e := Drive.Motor.new()
	e.torque = [Vector2(800, 70), Vector2(1500, 88), Vector2(2500, 100), Vector2(3600, 108), Vector2(4500, 104), Vector2(5200, 96), Vector2(5800, 91), Vector2(6200, 80)]
	e.idle = 800
	e.cutoff = 6300
	e.gears = [3.39, 3.49, 2.04, 1.33, 1.00]
	e.names = ["R", "1", "2", "3", "4"]
	e.final = 4.22
	e.eff = 0.88
	e.radius = 0.30
	e.engine_brake = 25
	e.reverse_max = 25 / 3.6
	e.up = [Vector2.ZERO, Vector2(2600, 5400), Vector2(2500, 5100), Vector2(2500, 4500)]
	e.down = [Vector2.ZERO, Vector2.ZERO, Vector2(1200, 2000), Vector2(1350, 2300), Vector2(1400, 2400)]
	e.margin = 1.15
	e.shift = 0.3
	e.bite = 0.15
	e.hold = 1.0
	e.hold_braking = 0.45
	e.clutch = 1700
	e.rev = Vector2(8000, 6500)
	e.foot = Vector2(7, 12)
	e.wheelbase = 2.4
	e.lock = 0.52
	e.turn_grip = 0.55
	e.steer_s = 0.4
	e.steer_back = 1.6
	return e


## The diesel V8 KamAZ-7403, its 5 gears, and the low range of the transfer case as a crawler gear.
static func _btr_engine() -> Drive.Motor:
	var e := Drive.Motor.new()
	e.torque = [Vector2(600, 480), Vector2(1000, 660), Vector2(1500, 785), Vector2(1900, 780), Vector2(2300, 740), Vector2(2600, 700)]
	e.idle = 650
	e.cutoff = 2720
	e.gears = [7.38, 14.1, 7.82, 4.03, 2.50, 1.53, 1.00]
	e.names = ["R", "L", "1", "2", "3", "4", "5"]
	e.first = 2
	e.final = 6.86
	e.eff = 0.85
	e.radius = 0.56
	e.engine_brake = 190
	e.reverse_max = 11 / 3.6
	e.up = [Vector2.ZERO, Vector2.ZERO, Vector2(1900, 2450), Vector2(1750, 2450), Vector2(1700, 2450), Vector2(1700, 2450)]
	e.down = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(850, 1150), Vector2(950, 1350), Vector2(950, 1400), Vector2(1000, 1450)]
	e.kick = 2350
	e.margin = 1.03
	e.shift = 0.45
	e.bite = 0.25
	e.hold = 1.1
	e.hold_braking = 0.5
	e.clutch = 1000
	e.mass = BTR_MASS
	e.rev = Vector2(2600, 1700)
	e.foot = Vector2(3.2, 6)          # the air brakes come on and let go with a delay
	e.wheelbase = 3.7                 # from the first axle to the middle of the two rear ones: these do not steer
	e.lock = 0.38
	e.turn_grip = 0.42
	e.steer_s = 0.65
	e.steer_back = 1.5
	return e


## What differs from the Moskvich, by kind. `engine`: of its motor; `trees`: see `trees_of`. The numbers of the real vehicles, with the middle of the mass a little
## lower than it is.
const ROWS: Dictionary[int, Dictionary] = {
	# MTZ-80: the diesel D-240 (55 kW, 290 N m), 6 of its 18 gears, 34 km/h. Rear wheels of 1.57 m, the drive only on them; it goes through mud and over a
	# ploughed field as on a road, and the nose of iron pushes what stands in the way
	2: {
		"hp": 1000, "half": Vector3(1.0, 1.24, 1.95), "box_y": 1.24, "box_z": 0.15, "mass": 3400, "com": Vector3(0, 0.66, 0.25), "inertia": Vector3(4690, 4400, 1750), "anti_roll": 60000,
		"wheels": [Vector2(-0.70, -1.185), Vector2(0.70, -1.185), Vector2(-0.785, 1.185), Vector2(0.785, 1.185)], "radius": 0.46, "flat_radius": 0.37, "radii": [0.46, 0.46, 0.785, 0.785], "wheel_w": 0.30,
		"connect_y": 0.46 + 0.10, "rest": 0.16, "stiffness": 40, "compression": 4.2, "relaxation": 6.0, "travel": 0.12, "most_force": 36000, "stops_at_steps": false,
		"brakes": [2500, 2500, 9500, 9500], "handbrake": 9000, "parked": 9000, "flat_drag": 1800, "flat_slip": 0.6, "flat_side": 0.7, "cd_a": 2.1, "roll_n": 0.0,
		"roll": {"asphalt": 0.025, "tile": 0.025, "plaster": 0.025, "brick": 0.025, "metal": 0.025, "wood": 0.03, "soft": 0.05, "grass": 0.045}, "roll_else": 0.045,
		"slip": 1.05, "wet": 0.92, "grip": {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.7, "wood": 0.75, "soft": 0.95, "grass": 0.95}, "grip_else": 0.95,
		"engine": {"torque": [Vector2(600, 190), Vector2(1000, 265), Vector2(1400, 290), Vector2(1800, 275), Vector2(2200, 240), Vector2(2260, 160)], "idle": 700, "cutoff": 2320,
			"gears": [8.1, 10.8, 7.2, 5.0, 3.43, 2.5, 1.91], "names": ["R", "1", "2", "3", "4", "5", "6"], "first": 2, "final": 10.0, "eff": 0.85, "radius": 0.785, "engine_brake": 70, "reverse_max": 8 / 3.6,
			"up": [Vector2.ZERO, Vector2(1500, 2250), Vector2(1500, 2250), Vector2(1500, 2250), Vector2(1500, 2200), Vector2(1550, 2200)],
			"down": [Vector2.ZERO, Vector2.ZERO, Vector2(850, 1250), Vector2(900, 1300), Vector2(900, 1300), Vector2(950, 1400), Vector2(1000, 1450)],
			"kick": 2150, "margin": 1.06, "shift": 0.5, "bite": 0.3, "hold": 1.2, "clutch": 500, "mass": 3400, "rev": Vector2(2200, 1500), "foot": Vector2(3.5, 6), "wheelbase": 2.37, "lock": 0.62, "turn_grip": 0.36, "steer_s": 0.8, "steer_back": 1.4},
		"loops": [["tractor_idle", 700.0], ["tractor_low", 1300.0], ["tractor_high", 2000.0]], "bands": [Vector2(850, 1100), Vector2(1500, 1800)],
		"sounds": {"start": "tractor_start", "stop": "tractor_stop", "open": "tractor_door_open", "close": "tractor_door_close", "horn": "tractor_horn", "skid": "car_skid", "crash": "car_crash"},
		"sphere": 3.2, "cabin_y": 1.5, "cabin_h": 1.3, "lift": 1.1, "lift_full": 0.3, "floats": [Vector2(-0.8, -1.4), Vector2(0.8, -1.4), Vector2(-0.8, 1.4), Vector2(0.8, 1.4)], "drag": Vector2(0.4, 1.5), "floor_y": 0.95,
		"doors_of": [["door_FL"], ["door_FR"]], "seat_pane": [-1, -1], "seat_names": ["seat.0", "seat.1"], "enter": "tractor.enter", "hit_dv": 2.2, "body_h": 0.1, "shove": 40, "flames": 1.4, "push": 0.4, "lifts": 3, "wreck_turn": 1900,
		"clips": -1, "crushes": Vector2(1.2, 110.0), "things": Vector4(1.02, 1.95, 0.25, 1.5), "bumper_y": 0.75, "near_r": 6.0, "high": 2.3, "smoky": true, "hull_floor": 0.50, "hull_cuts": Vector2(-0.35, 1.2),
		"trees": {"arm": 0.8, "soft": 2.0, "pull": 22000.0, "keep": 0.6, "half": Vector2(1.02, 1.95)},
	},
	# VAZ-2106: 1.6 l, 55 kW, 150 km/h
	3: {
		"hp": 560, "half": Vector3(0.81, 0.72, 2.08), "box_y": 0.74, "box_z": 0.19, "mass": 1045, "inertia": Vector3(1700, 1715, 405), "wheels": [Vector2(-0.68, -1.212), Vector2(0.68, -1.212), Vector2(-0.66, 1.212), Vector2(0.66, 1.212)],
		"radius": 0.295, "flat_radius": 0.235, "connect_y": 0.405, "cd_a": 0.5 * 1.2 * 0.54 * 1.9, "roll_n": 155, "most_force": 11500,
		"engine": {"torque": [Vector2(800, 78), Vector2(1500, 100), Vector2(2500, 113), Vector2(3000, 116), Vector2(4000, 112), Vector2(5000, 104), Vector2(5500, 96), Vector2(6200, 82)], "idle": 850, "cutoff": 6400,
			"gears": [3.34, 3.24, 1.98, 1.29, 1.00], "final": 4.1, "radius": 0.295, "wheelbase": 2.424},
		"loops": [["vaz_idle", 850.0], ["vaz_low", 2400.0], ["vaz_high", 4600.0]], "bands": [Vector2(1050, 1650), Vector2(2800, 3400)],
		"sounds": {"start": "vaz_start", "open": "vaz_door_open", "close": "vaz_door_close", "horn": "vaz_horn", "skid": "car_skid", "crash": "car_crash"},
		"things": Vector4(0.85, 2.12, 0.1, 1.42),
	},
	# UAZ-452: 2.4 l, 55 kW, 167 N m, all 4 wheels, 95 km/h
	4: {
		"hp": 750, "half": Vector3(0.97, 1.03, 2.18), "box_y": 1.05, "mass": 1760, "com": Vector3(0, 0.55, -0.1), "inertia": Vector3(2910, 3000, 755), "anti_roll": 42000,
		"wheels": [Vector2(-0.7225, -1.15), Vector2(0.7225, -1.15), Vector2(-0.7225, 1.15), Vector2(0.7225, 1.15)], "radius": 0.385, "flat_radius": 0.31, "wheel_w": 0.21, "connect_y": 0.495, "most_force": 19000, "stops_at_steps": false,
		"drives": [0.25, 0.25, 0.25, 0.25], "driven": [0, 1, 2, 3], "brakes": [5200, 5200, 3600, 3600], "handbrake": 4800, "parked": 4200, "flat_drag": 1400, "flat_slip": 0.5, "flat_side": 0.6, "cd_a": 1.25, "roll_n": 300,
		"slip": 1.1, "wet": 0.85, "grip": {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.7, "wood": 0.7, "soft": 0.82, "grass": 0.84},
		"engine": {"torque": [Vector2(700, 135), Vector2(1500, 158), Vector2(2300, 167), Vector2(3000, 160), Vector2(3700, 140), Vector2(4200, 115)], "idle": 750, "cutoff": 4300, "gears": [5.22, 4.12, 2.64, 1.58, 1.00], "final": 5.125,
			"radius": 0.385, "engine_brake": 34, "up": [Vector2.ZERO, Vector2(1900, 3800), Vector2(1800, 3700), Vector2(1800, 3400)], "down": [Vector2.ZERO, Vector2.ZERO, Vector2(950, 1500), Vector2(1000, 1600), Vector2(1050, 1700)],
			"clutch": 1100, "rev": Vector2(5500, 4200), "wheelbase": 2.3, "lock": 0.5, "turn_grip": 0.45, "steer_s": 0.55},
		"loops": [["uaz_idle", 750.0], ["uaz_low", 1900.0], ["uaz_high", 3300.0]], "bands": [Vector2(950, 1300), Vector2(2300, 2800)],
		"sounds": {"start": "uaz_start", "open": "uaz_door_open", "close": "uaz_door_close", "horn": "uaz_horn", "skid": "car_skid", "crash": "car_crash"},
		"sphere": 2.8, "cabin_y": 1.25, "cabin_h": 1.4, "lift": 1.9, "lift_full": 0.45, "floats": [Vector2(-0.75, -1.6), Vector2(0.75, -1.6), Vector2(-0.75, 1.6), Vector2(0.75, 1.6)], "floor_y": 0.72,
		"doors_of": [["door_FL"], ["door_FR"], ["door_RR"], ["door_RR"], ["door_RR"], ["door_RR"]], "seat_pane": [2, 3, -1, -1, -1, -1], "seat_names": ["seat.0", "seat.1", "seat.back", "seat.back", "seat.back", "seat.back"], "enter": "van.enter",
		"shove": 8, "push": 0.7, "lifts": 4.5, "wreck_turn": 1000, "clips": -1, "things": Vector4(1.0, 2.2, 0.2, 2.0), "bumper_y": 0.6, "high": 2.0, "hull_floor": 0.42, "hull_cuts": Vector2(-1.0, 1.0),
		"trees": {"arm": 0.6, "soft": 4.0, "pull": 9000.0, "keep": 0.45, "half": Vector2(1.0, 2.2)},
	},
	# GAZ-53: the V8 ZMZ-53 (85 kW, 284 N m), 85 km/h, people on the platform
	5: {
		"hp": 950, "half": Vector3(1.17, 1.1, 3.28), "box_y": 1.1, "box_z": 0.55, "mass": 3200, "com": Vector3(0, 0.68, 0.2), "inertia": Vector3(10100, 10660, 2100), "anti_roll": 70000,
		"wheels": [Vector2(-0.815, -1.85), Vector2(0.815, -1.85), Vector2(-0.845, 1.85), Vector2(0.845, 1.85)], "radius": 0.47, "flat_radius": 0.38, "wheel_w": 0.30, "connect_y": 0.58, "most_force": 34000, "stops_at_steps": false,
		"brakes": [9000, 9000, 7500, 7500], "handbrake": 8000, "parked": 7500, "flat_drag": 1700, "flat_slip": 0.6, "flat_side": 0.7, "cd_a": 2.6, "roll_n": 560,
		"slip": 1.05, "wet": 0.85, "grip": {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.7, "wood": 0.7, "soft": 0.7, "grass": 0.7},
		"engine": {"torque": [Vector2(600, 210), Vector2(1200, 265), Vector2(2000, 284), Vector2(2500, 280), Vector2(3200, 255), Vector2(3500, 215)], "idle": 600, "cutoff": 3550, "gears": [7.77, 6.55, 3.09, 1.71, 1.00], "final": 6.83,
			"radius": 0.47, "engine_brake": 75, "reverse_max": 12 / 3.6, "up": [Vector2.ZERO, Vector2(2000, 3150), Vector2(1900, 3100), Vector2(1900, 3000)], "down": [Vector2.ZERO, Vector2.ZERO, Vector2(750, 1250), Vector2(850, 1450), Vector2(900, 1500)],
			"kick": 2900, "margin": 1.08, "shift": 0.45, "bite": 0.25, "clutch": 900, "mass": 3200, "rev": Vector2(3800, 2800), "foot": Vector2(4, 7), "wheelbase": 3.7, "lock": 0.55, "turn_grip": 0.38, "steer_s": 0.7, "steer_back": 1.5},
		"loops": [["gaz_idle", 600.0], ["gaz_low", 1600.0], ["gaz_high", 2800.0]], "bands": [Vector2(800, 1100), Vector2(1950, 2400)],
		"sounds": {"start": "gaz_start", "stop": "gaz_stop", "open": "gaz_door_open", "close": "gaz_door_close", "horn": "gaz_horn", "skid": "car_skid", "crash": "car_crash"},
		"sphere": 3.9, "cabin_y": 1.5, "cabin_h": 1.3, "lift": 1.6, "lift_full": 0.4, "floats": [Vector2(-0.9, -1.9), Vector2(0.9, -1.9), Vector2(-0.9, 2.4), Vector2(0.9, 2.4)], "drag": Vector2(0.45, 1.5), "floor_y": 0.95,
		"doors_of": [["door_FL"], ["door_FR"], [], [], [], []], "seat_pane": [2, 3, -1, -1, -1, -1], "seat_names": ["seat.0", "seat.1", "seat.bed", "seat.bed", "seat.bed", "seat.bed"], "enter": "lorry.enter", "rattles": true,
		"seat_yaw": [0, 0, -PI / 2.0, -PI / 2.0, PI / 2.0, PI / 2.0], "hit_dv": 2.5, "body_h": 0.1, "shove": 15, "flames": 1.5, "push": 0.4, "lifts": 3, "wreck_turn": 2500, "clips": -1, "things": Vector4(1.22, 3.24, 0.3, 2.1), "bumper_y": 0.65, "near_r": 6.5,
		"high": 2.1, "hull_floor": 0.55, "hull_cuts": Vector2(-0.95, 0.15), "trees": {"arm": 0.7, "soft": 2.5, "pull": 16000.0, "keep": 0.55, "half": Vector2(1.22, 3.24)},
	},
	# VAZ-2107: 1.45 l, 53 kW, 150 km/h
	6: {
		"hp": 560, "half": Vector3(0.82, 0.72, 2.08), "box_y": 0.72, "box_z": 0.2, "mass": 1030, "inertia": Vector3(1663, 1716, 409),
		"wheels": [Vector2(-0.6825, -1.212), Vector2(0.6825, -1.212), Vector2(-0.6605, 1.212), Vector2(0.6605, 1.212)], "radius": 0.288, "flat_radius": 0.228, "connect_y": 0.398, "cd_a": 0.5 * 1.2 * 0.53 * 1.9, "roll_n": 151, "most_force": 11200,
		"engine": {"torque": [Vector2(800, 74), Vector2(1500, 95), Vector2(2500, 102), Vector2(3400, 104), Vector2(4500, 101), Vector2(5600, 90), Vector2(6200, 76)], "idle": 850, "cutoff": 6400, "gears": [3.53, 3.67, 2.10, 1.36, 1.00], "final": 3.9, "radius": 0.288, "wheelbase": 2.424},
		"loops": [["vaz_idle", 850.0], ["vaz_low", 2400.0], ["vaz_high", 4600.0]], "bands": [Vector2(1050, 1650), Vector2(2800, 3400)],
		"sounds": {"start": "vaz_start", "open": "vaz_door_open", "close": "vaz_door_close", "horn": "vaz_horn", "skid": "car_skid", "crash": "car_crash"},
		"things": Vector4(0.86, 2.3, 0.1, 1.42),
	},
	# VAZ-2121 Niva: 1.6 l, 55 kW, all 4 wheels, 130 km/h
	7: {
		"hp": 620, "half": Vector3(0.84, 0.82, 1.87), "box_y": 0.82, "box_z": 0.05, "mass": 1150, "inertia": Vector3(1562, 1611, 492),
		"wheels": [Vector2(-0.715, -1.1), Vector2(0.715, -1.1), Vector2(-0.7, 1.1), Vector2(0.7, 1.1)], "radius": 0.343, "flat_radius": 0.283, "connect_y": 0.453, "cd_a": 0.5 * 1.2 * 0.54 * 2.2, "roll_n": 169, "most_force": 12500,
		"com": Vector3(0, 0.44, -0.1), "stops_at_steps": false, "drives": [0.25, 0.25, 0.25, 0.25], "driven": [0, 1, 2, 3], "wheel_w": 0.175,
		"grip": {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.7, "wood": 0.7, "soft": 0.80, "grass": 0.80}, "doors_of": [["door_FL"], ["door_FR"], ["door_FL"], ["door_FR"], ["door_FR"]], "seat_pane": [2, 3, -1, -1, -1], "clips": -1, "shove": 7, "hull_floor": 0.36, "hull_cuts": Vector2(-0.65, 1.3),
		"engine": {"torque": [Vector2(800, 84), Vector2(1500, 103), Vector2(2500, 113), Vector2(3400, 116), Vector2(4200, 111), Vector2(5000, 102), Vector2(5400, 97), Vector2(6000, 86)], "idle": 850, "cutoff": 6200, "gears": [4.01, 3.89, 2.38, 1.55, 1.20], "final": 4.3, "radius": 0.343, "wheelbase": 2.2},
		"loops": [["vaz_idle", 850.0], ["vaz_low", 2400.0], ["vaz_high", 4600.0]], "bands": [Vector2(1050, 1650), Vector2(2800, 3400)],
		"sounds": {"start": "vaz_start", "open": "vaz_door_open", "close": "vaz_door_close", "horn": "vaz_horn", "skid": "car_skid", "crash": "car_crash"},
		"things": Vector4(0.88, 1.94, 0.1, 1.6),
	},
	# GAZ-24 Volga: 2.45 l, 70 kW, 186 N m, 145 km/h
	8: {
		"hp": 680, "half": Vector3(0.9, 0.745, 2.37), "box_y": 0.75, "box_z": 0.21, "mass": 1420, "inertia": Vector3(2878, 3042, 602),
		"wheels": [Vector2(-0.738, -1.4), Vector2(0.738, -1.4), Vector2(-0.71, 1.4), Vector2(0.71, 1.4)], "radius": 0.334, "flat_radius": 0.274, "connect_y": 0.444, "cd_a": 0.5 * 1.2 * 0.48 * 2.1, "roll_n": 209, "most_force": 15500,
		"brakes": [4700, 4700, 2500, 2500], "handbrake": 3800, "parked": 3200, "clips": -1, "hull_cuts": Vector2(-0.85, 1.35),
		"engine": {"torque": [Vector2(600, 140), Vector2(1200, 170), Vector2(2400, 186), Vector2(3200, 178), Vector2(4000, 160), Vector2(4500, 148), Vector2(4900, 122)], "idle": 650, "cutoff": 5000, "gears": [3.54, 3.50, 2.26, 1.45, 1.00], "final": 4.1,
			"up": [Vector2.ZERO, Vector2(2100, 4300), Vector2(2000, 4200), Vector2(2000, 3900)], "down": [Vector2.ZERO, Vector2.ZERO, Vector2(1000, 1600), Vector2(1050, 1800), Vector2(1100, 1900)], "clutch": 1300, "rev": Vector2(6500, 5000), "steer_s": 0.5, "radius": 0.334, "wheelbase": 2.8},
		"loops": [["uaz_idle", 750.0], ["uaz_low", 1900.0], ["uaz_high", 3300.0]], "bands": [Vector2(950, 1300), Vector2(2300, 2800)],
		"sounds": {"start": "uaz_start", "open": "uaz_door_open", "close": "uaz_door_close", "horn": "uaz_horn", "skid": "car_skid", "crash": "car_crash"},
		"things": Vector4(0.94, 2.49, 0.1, 1.45),
	},
	# RAF-2203 Latvija: the engine of the Volga between the front seats, 120 km/h
	9: {
		"hp": 720, "half": Vector3(1.02, 0.89, 2.49), "box_y": 1.08, "box_z": 0.0, "mass": 1750, "inertia": Vector3(4079, 4224, 1069),
		"wheels": [Vector2(-0.737, -1.315), Vector2(0.737, -1.315), Vector2(-0.71, 1.315), Vector2(0.71, 1.315)], "radius": 0.342, "flat_radius": 0.282, "connect_y": 0.452, "cd_a": 0.5 * 1.2 * 0.48 * 3.1, "roll_n": 257, "most_force": 19100,
		"com": Vector3(0, 0.52, -0.1), "anti_roll": 42000, "brakes": [5200, 5200, 3400, 3400], "handbrake": 4600, "parked": 4000, "wheel_w": 0.185, "cabin_y": 1.25, "cabin_h": 1.35, "lift": 1.9, "lift_full": 0.45, "floats": [Vector2(-0.8, -1.8), Vector2(0.8, -1.8), Vector2(-0.8, 1.8), Vector2(0.8, 1.8)], "floor_y": 0.5,
		"doors_of": [["door_FL"], ["door_FR"], ["door_RR"], ["door_RR"], ["door_RR"]], "seat_pane": [2, 3, -1, -1, -1], "seat_names": ["seat.0", "seat.1", "seat.back", "seat.back", "seat.back"],
		"sphere": 2.9, "clips": -1, "shove": 8, "push": 0.7, "lifts": 4.5, "wreck_turn": 1000, "bumper_y": 0.55, "high": 2.0, "hull_floor": 0.36, "hull_cuts": Vector2(-1.2, 1.0),
		"trees": {"arm": 0.6, "soft": 4.0, "pull": 7000.0, "keep": 0.45, "half": Vector2(1.04, 2.52)},
		"engine": {"torque": [Vector2(600, 140), Vector2(1200, 170), Vector2(2400, 186), Vector2(3200, 178), Vector2(4000, 160), Vector2(4500, 148), Vector2(4900, 122)], "idle": 650, "cutoff": 5000, "gears": [3.54, 3.50, 2.26, 1.45, 1.00], "final": 3.9,
			"up": [Vector2.ZERO, Vector2(2100, 4300), Vector2(2000, 4200), Vector2(2000, 3900)], "down": [Vector2.ZERO, Vector2.ZERO, Vector2(1000, 1600), Vector2(1050, 1800), Vector2(1100, 1900)], "clutch": 1300, "rev": Vector2(6500, 5000), "steer_s": 0.5, "radius": 0.342, "wheelbase": 2.63},
		"loops": [["uaz_idle", 750.0], ["uaz_low", 1900.0], ["uaz_high", 3300.0]], "bands": [Vector2(950, 1300), Vector2(2300, 2800)],
		"sounds": {"start": "uaz_start", "open": "uaz_door_open", "close": "uaz_door_close", "horn": "uaz_horn", "skid": "car_skid", "crash": "car_crash"},
		"things": Vector4(1.06, 2.53, 0.1, 1.93),
	},
	# Audi 80 B3: 1.8 l, 66 kW, the front wheels, 180 km/h
	10: {
		"hp": 580, "half": Vector3(0.85, 0.7, 2.2), "box_y": 0.7, "box_z": 0.12, "mass": 1030, "inertia": Vector3(1837, 1947, 396),
		"wheels": [Vector2(-0.7055, -1.273), Vector2(0.7055, -1.273), Vector2(-0.7155, 1.273), Vector2(0.7155, 1.273)], "radius": 0.3, "flat_radius": 0.24, "connect_y": 0.41, "cd_a": 0.5 * 1.2 * 0.31 * 1.95, "roll_n": 154, "most_force": 11400,
		"com": Vector3(0, 0.32, -0.25), "drives": [0.5, 0.5, 0, 0], "driven": [0, 1], "clips": -1, "hull_cuts": Vector2(-0.95, 1.35),
		"engine": {"torque": [Vector2(850, 105), Vector2(1500, 128), Vector2(2500, 138), Vector2(3350, 142), Vector2(4200, 137), Vector2(5200, 124), Vector2(5800, 108), Vector2(6200, 90)], "idle": 850, "cutoff": 6300, "gears": [3.50, 3.55, 2.11, 1.30, 0.94, 0.79], "names": ["R", "1", "2", "3", "4", "5"], "final": 4.11,
			"up": [Vector2.ZERO, Vector2(2600, 5400), Vector2(2500, 5200), Vector2(2500, 5000), Vector2(2600, 4800)], "down": [Vector2.ZERO, Vector2.ZERO, Vector2(1200, 2000), Vector2(1350, 2300), Vector2(1400, 2500), Vector2(1500, 2600)], "radius": 0.3, "wheelbase": 2.546},
		"things": Vector4(0.89, 2.35, 0.1, 1.35),
	},
	# VW Golf II: 1.6 l, 51 kW, the front wheels, 160 km/h
	11: {
		"hp": 540, "half": Vector3(0.84, 0.71, 2.0), "box_y": 0.71, "box_z": -0.06, "mass": 890, "inertia": Vector3(1356, 1443, 346),
		"wheels": [Vector2(-0.7135, -1.2375), Vector2(0.7135, -1.2375), Vector2(-0.711, 1.2375), Vector2(0.711, 1.2375)], "radius": 0.288, "flat_radius": 0.228, "connect_y": 0.398, "cd_a": 0.5 * 1.2 * 0.35 * 1.9, "roll_n": 135, "most_force": 10000,
		"com": Vector3(0, 0.33, -0.2), "drives": [0.5, 0.5, 0, 0], "driven": [0, 1], "clips": -1, "hull_cuts": Vector2(-0.85, 1.35),
		"engine": {"torque": [Vector2(850, 86), Vector2(1500, 106), Vector2(2700, 118), Vector2(3600, 114), Vector2(4500, 105), Vector2(5200, 94), Vector2(5800, 80), Vector2(6200, 68)], "idle": 850, "cutoff": 6300, "gears": [3.17, 3.455, 1.944, 1.286, 0.909, 0.745], "names": ["R", "1", "2", "3", "4", "5"], "final": 3.667,
			"up": [Vector2.ZERO, Vector2(2600, 5300), Vector2(2500, 5000), Vector2(2500, 4700), Vector2(2600, 4600)], "down": [Vector2.ZERO, Vector2.ZERO, Vector2(1200, 2000), Vector2(1350, 2300), Vector2(1400, 2500), Vector2(1500, 2600)], "radius": 0.288, "wheelbase": 2.475},
		"things": Vector4(0.88, 2.1, 0.1, 1.37),
	},
}


## A car, a tractor or a lorry: the numbers of the Moskvich, and those of `ROWS` over them. `places` = the empties of its file, `shell` = the points of its bullet
## shell, `has` = its doors.
static func car(number: int, places: Dictionary[String, Vector3], shell: PackedVector3Array, has: Array[String]) -> VehicleKind:
	var k := VehicleKind.new()
	k.id = number
	k.hp = 600
	k.half = Vector3(0.80, 0.78, 2.10)
	k.box_y = 0.78
	k.wheels = [Vector2(-0.6235, -1.20), Vector2(0.6235, -1.20), Vector2(-0.6185, 1.20), Vector2(0.6185, 1.20)]
	k.connect_y = 0.41
	k.rest = 0.22
	k.radius = 0.30
	k.flat_radius = 0.24
	k.wheel_w = 0.17
	k.stops_at_steps = true
	k.mass = 1100
	# lower than the real 0.50 m, and with anti-roll bars: else a camber change of a road at speed rolls the car over
	k.com = Vector3(0, 0.32, -0.15)
	k.inertia = Vector3(1797, 1810, 426)
	k.anti_roll = 26000
	# the force cap (about 4 × the static load of a wheel) and the damping keep a bump at speed from launching the car
	k.stiffness = 22
	k.compression = 3.0
	k.relaxation = 4.5
	k.travel = 0.18
	k.most_force = 12000
	k.steer_by = [1, 1, 0, 0]
	k.drives = [0, 0, 0.5, 0.5]
	k.driven = [2, 3]
	k.brakes = [3700, 3700, 1900, 1900]
	k.handbrake = 3000
	k.hand = [false, false, true, true]
	k.hand_side = 0.06
	k.parked = 2500
	k.parks = [false, false, true, true]
	k.flat_drag = 1200
	k.flat_slip = 0.35
	k.flat_side = 0.5
	k.flat_pull = 0.0011
	k.cd_a = 0.5 * 1.2 * 0.55 * 1.95
	k.roll_n = 162
	k.slip = 1.2
	k.wet = 0.8
	k.grip = {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.7, "wood": 0.7, "soft": 0.6, "grass": 0.55}
	k.grip_else = 0.9
	k.engine = _car_engine()
	k.loops = [["car_idle", 800.0], ["car_low", 2400.0], ["car_rev", 4800.0]]
	k.bands = [Vector2(1000, 1600), Vector2(2700, 3300)]
	k.sounds = {"start": "car_start", "open": "car_door_open", "close": "car_door_close", "horn": "car_horn", "skid": "car_skid", "crash": "car_crash"}
	k.sphere = 2.4
	k.clips = 0
	k.cabin_y = 0.82
	k.cabin_h = 1.10
	k.lift = 2.2
	k.lift_full = 0.5
	k.nose = 0.88
	k.floats = [Vector2(-0.6, -1.5), Vector2(0.6, -1.5), Vector2(-0.6, 1.5), Vector2(0.6, 1.5)]
	k.drag = Vector2(0.68, 1.5)
	k.floor_y = 0.24
	k.doors_of = [["door_FL"], ["door_FR"], ["door_RL"], ["door_RL"], ["door_RR"]]
	k.seat_pane = [2, 3, 4, -1, 5]
	k.seat_names = ["seat.0", "seat.1", "seat.2", "seat.3", "seat.4"]
	k.things = Vector4(0.84, 2.14, 0.1, 1.45)
	k.hit_dv = 3.0
	k.body_h = 0.15
	k.shove = 5                           # each light fence, a sign, a bin; no brick, no concrete, no lamp post
	k.flames = 1
	k.push = 1
	k.lifts = 6
	k.wreck_turn = 600
	k._take(ROWS.get(number, {}))
	for s in 16:
		if not places.has("seat_%d" % s):
			break
		k.seats.append(places["seat_%d" % s])
		k.eyes.append(places["eye_%d" % s])
		if places.has("lean_%d" % s):
			k.leans[s] = places["lean_%d" % s]
		if places.has("exit_%d" % s):
			k.exits.resize(s + 1)
			k.exits[s] = places["exit_%d" % s]
	k.seat_yaw.resize(k.seats.size())
	if number != 0:
		var wide := 27.0 if k.seats.size() <= 2 else 21.0
		for p in k.seats:
			k.plan.append(Rect2(65.0 + 58.0 * p.x / k.half.x - wide / 2.0, 125.0 + 105.0 * (p.z - k.box_z) / k.half.z - 14.0, wide, 28.0))
	for list: Array in k.doors_of:
		list.assign(list.filter(func(title: String) -> bool: return title in has))
	k.exit_l = places.exit_L
	k.exit_r = places.exit_R
	k.lamp_at = places.light_front
	k.engine_at = places.engine
	k.fuel_at = places.fuel
	k.exhaust = [places.exhaust]
	if number != 0:
		k.engine_box = AABB(k.engine_at - Vector3(0.4, 0.35, 0.45), Vector3(0.8, 0.7, 0.9))
		k.tank_box = AABB(k.fuel_at - Vector3(0.3, 0.2, 0.3), Vector3(0.6, 0.4, 0.6))
	# three hulls of the shell above the wheels: nose, cabin, tail
	k.hulls = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var seen: Dictionary[Vector3i, bool] = {}
	for p in shell:
		var cell := Vector3i((p * 25.0).round())
		if p.y < k.hull_floor or seen.has(cell):
			continue
		seen[cell] = true
		k.hulls[0 if p.z < k.hull_cuts.x else 1 if p.z <= k.hull_cuts.y else 2].append(p)
	return k


# the values of a row of `ROWS`: an array keeps the type of its elements
func _take(row: Dictionary) -> void:
	for title: String in row:
		if title in ["trees", "engine"]:
			continue
		var had: Variant = get(title)
		if had is Array:
			(had as Array).assign(row[title])
		else:
			set(title, row[title])
	if row.has("engine"):
		for title: String in row.engine:
			var had: Variant = engine.get(title)
			if had is Array:
				(had as Array).assign(row.engine[title])
			else:
				engine.set(title, row.engine[title])


## The BTR-80 from btr_meta.json (blender/build_btr.py). Wheels: FL FR 2L 2R 3L 3R RL RR; seats: 0 driver, 1 commander, 2 gunner,
## 3..7 troops.
static func btr(m: Dictionary) -> VehicleKind:
	var k := VehicleKind.new()
	var r: float = m.wheel.radius
	var ride := 8 * NIBBLE               # m: standing (the nibble 8)
	k.id = 1
	k.hp = 1500
	k.meta = m
	var box := AABB()
	for h: Array in m.hulls:
		var points := PackedVector3Array()
		for p: Array in h:
			points.append(vec(p))
			box = AABB(points[0], Vector3.ZERO) if k.hulls.is_empty() and points.size() == 1 else box.expand(points[-1])
		k.hulls.append(points)
	k.half = box.size / 2.0
	k.box_y = box.get_center().y
	k.box_z = box.get_center().z
	# the players also stand against the wheels: a plate over the 4 wheels of each side
	for side in 2:
		var x: float = m.wheel.positions[side][0]
		var near: float = m.wheel.positions[side][2] - 0.8 * r
		var far: float = m.wheel.positions[6 + side][2] + 0.8 * r
		var plate := PackedVector3Array()
		for i in 8:
			plate.append(Vector3(x + (0.5 if i & 1 else -0.5) * m.wheel.width, 2.0 * r if i & 2 else 0.12, far if i & 4 else near))
		k.plates.append(plate)
	for p: Array in m.wheel.positions:
		k.wheels.append(Vector2(p[0], p[2]))
	k.connect_y = r + ride
	k.rest = 0.42
	k.radius = r
	k.flat_radius = r - 0.07
	k.wheel_w = m.wheel.width
	k.mass = BTR_MASS
	k.com = Vector3(0, 0.80, 0)
	k.inertia = Vector3(68000, 75000, 14500)
	k.stiffness = 0.935 * G / (8.0 * (k.rest - ride))
	k.compression = 0.95
	k.relaxation = 1.35
	k.travel = 0.40
	k.most_force = 68000
	k.anti_roll = 30000
	k.lean_h = 0.55
	k.steer_by = [1, 1, 0.62, 0.62, 0, 0, 0, 0]
	k.driven = [0, 1, 2, 3, 4, 5, 6, 7]
	k.hand = [false, false, false, false, true, true, true, true]
	k.hand_side = 0.45
	for i in 8:
		k.brakes.append(9600.0)
		k.parks.append(true)
	k.handbrake = 9000
	k.parked = 13000
	k.flat_drag = 1100
	k.flat_slip = 0.8
	k.flat_side = 0.85
	k.flat_pull = 0.0004
	k.cd_a = 3.3
	k.slip = 1.1
	k.wet = 0.88
	# big lugged tyres with the air let down: more grip on the ground than a car; 80 km/h on the road, about 60 off it
	k.grip = {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.75, "wood": 0.75, "soft": 0.8, "grass": 0.86}
	k.grip_else = 0.85
	k.roll = {"asphalt": 0.022, "tile": 0.022, "plaster": 0.022, "brick": 0.022, "metal": 0.022, "wood": 0.03, "soft": 0.055, "grass": 0.051}
	k.roll_else = 0.045
	k.engine = _btr_engine()
	k.loops = [["btr_idle", 680.0], ["btr_low", 1260.0], ["btr_high", 1680.0]]
	k.bands = [Vector2(850, 1050), Vector2(1400, 1600)]
	k.sounds = {"start": "btr_start", "stop": "btr_stop", "open": "hatch_open", "close": "hatch_close", "horn": "car_horn", "skid": "car_skid", "crash": "car_crash"}
	k.sphere = 4.6
	k.clips = 1
	k.crushes = Vector2(ROLL_MIN, 350.0)
	k.things = Vector4(1.5, 3.9, 0.35, 2.0)
	k.bumper_y = 0.9
	k.near_r = 6.2
	k.high = 2.4
	k.smoky = true
	k.enter = "btr.enter"
	k.seat_names = ["seat.0", "btr.commander", "btr.gunner", "btr.troop1", "btr.troop2", "btr.troop3", "btr.troop4", "btr.troop5"]
	k.swims = true
	k.cabin_y = 1.25
	k.cabin_h = 1.55
	k.lift = 1.62
	k.lift_full = 1.62
	k.nose = 1
	for x: float in [-1.05, 1.05]:
		for z: float in [-2.9, 0.0, 2.9]:
			k.floats.append(Vector2(x, z))
	k.drag = Vector2(0.13, 0.03)
	k.jet_force = BTR_MASS * 0.89
	k.jet_turn = 0.42
	k.jet_back = 0.6
	k.floor_y = 0.56
	k.doors_of = [["hatch_driver"], ["hatch_commander"]]
	for s in range(2, 8):
		var side := "L" if m.seats[s][0] < 0 else "R"
		k.doors_of.append(["door_%s_up" % side, "door_%s_down" % side])
	k.hit_dv = 0.18                       # a car that it rams hardly slows it
	k.shove = INF
	k.body_h = 0.1
	k.shove_loss = 0.1
	k.armour = true
	k.flames = 2
	k.push = 0.1
	k.lifts = 1.2
	k.wreck_turn = 5000
	# what a car meets: an upright box, only for cars. On the sloped nose it would ride up onto the roof
	k.bumper = AABB(Vector3(-1.36, 0.22, box.position.z + 0.25), Vector3(2.72, 1.08, box.size.z - 0.4))
	for s in 8:
		k.seats.append(vec(m.seats[s]))
		k.seat_yaw.append(atan2(-m.looks[s][0], -m.looks[s][2]))
		# the two at the front lean to their windows: they see more of the road
		k.eyes.append(vec(m.eyes[s]) - Vector3(0, 0, 0.2 if s < 2 else 0.0))
		k.exits.append(vec(m.exits[s]))
	for s in PORTS:
		var row := PORTS[s]
		var port := Port.new()
		port.at = Vector3(row[0], row[1], row[2])
		port.eye = port.at + (Vector3(0, 0.105, -0.058) if s == 1 else Vector3(0.096 * signf(row[0]), 0.073, 0))      # along the normal of the plate
		port.middle = -deg_to_rad((row[3] + row[4]) / 2.0)
		port.half = deg_to_rad((row[4] - row[3]) / 2.0)
		port.pitch = Vector2(deg_to_rad(row[5]), deg_to_rad(row[6]))
		k.ports[s] = port
	# the smoke and the fire come out of the engine deck
	k.engine_at = Vector3(m.points.engine[0], 1.95, m.points.engine[2])
	k.fuel_at = vec(m.points.fuel)
	for p: Array in m.points.exhaust:
		k.exhaust.append(vec(p))
	k.lamp_at = Vector3(0, 1.3, box.position.z - 7.0)
	k.turret_at = vec(m.turret.origin)
	k.guns_at = vec(m.guns.origin)
	k.muzzles = [vec(m.guns.muzzle_kpvt), vec(m.guns.muzzle_pkt)]
	k.sight_at = vec(m.guns.sight)
	k.eject_at = vec(m.guns.eject)
	k.eject_way = vec(m.guns.ejectDir)
	return k




static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## m/s that it loses when it knocks down a zombie at `speed`; `heavy`: 1, of a fat one or a boss more.
func body_loss(speed: float, heavy: float) -> float:
	if armour:
		return 0.0
	for row in BODY_LOSS:
		if speed > row.x:
			return row.y * heavy * minf(1.0, CAR_MASS / mass)
	return 0.0


## The damage of the zombie that it hits at `speed`.
func crush(speed: float, boss: bool, under_wheel: bool) -> float:
	var plain := clampf((speed - RUN_MIN) * 13.5, 0.0, 225.0)
	if boss:
		return plain
	if crushes and speed >= crushes.x:
		return maxf(plain, crushes.y)
	if armour:
		return 0.0
	return maxf(plain, 120.0) if under_wheel and speed >= 6.0 else plain


## What the body does; `side`: its place on the bumper, −1 left to 1 right.
static func fall_of(speed: float, side: float, under_wheel: bool) -> Fall:
	if under_wheel:
		return Fall.WHEEL
	if speed <= RUN_MIN:
		return Fall.DOWN
	if absf(side) > 0.6:
		return Fall.SPIN
	return Fall.THROW if speed > 16.0 else Fall.BONNET if speed > 9.0 else Fall.FOLD


## The velocity of a body that a vehicle with the velocity `way` hit.
static func launch(fall: Fall, way: Vector3, side: float) -> Vector3:
	match fall:
		Fall.BONNET:
			return way * 0.45 + Vector3(0, 2.5, 0)
		Fall.SPIN:
			return way * 0.4 + way.normalized().cross(Vector3.UP) * signf(side) * 3.0 + Vector3(0, 1, 0)
		Fall.WHEEL:
			return way * 0.15
		Fall.THROW:
			return way * 0.55 + Vector3(0, 3.2, 0)
	return way * 0.55 + Vector3(0, 0.3, 0)


## The radius of wheel `i`; `no_air` = with a flat tyre.
func wheel_radius(i: int, no_air := false) -> float:
	var r := radii[i] if radii else radius
	return r - (radius - flat_radius if no_air else 0.0)


## The y over the origin from which the spring of wheel `i` goes down.
func connect_of(i: int) -> float:
	return connect_y + (radii[i] - radius if radii else 0.0)


## How a tree takes kind `number` (tree_fall.gd): {arm, soft, pull, keep, half}; {} = as the Moskvich.
static func trees_of(number: int) -> Dictionary:
	return ROWS.get(number, {}).get("trees", {})


## The box round the vehicle.
func box() -> AABB:
	return AABB(Vector3(-half.x, box_y - half.y, box_z - half.z), 2.0 * half)
