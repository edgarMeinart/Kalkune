class_name Zombie
extends RefCounted
## What this page knows of one zombie of the server.

var id: int
var specialist := ""                ## the optional role within this kind
var k: int                           ## its kind
var kind: Dictionary                 ## ZombieKinds.KINDS[k]
var look: int                        ## the random number of the server
var position: Vector3                ## of the simulation (own) …
var draw: Vector3                    ## … and on the screen
var yaw := 0.0
var velocity := Vector3.ZERO
var hp: float
var most: float
var lost := 0
var own: int                         ## the player whose page moves it
var target := 0                      ## the survivor (module `folk`) or the turret (59000 to 59255) that it hunts, 0 = the players
var name := ""                       ## who it was
var tag: Label3D
var deep := false                    ## it sleeps, and only the server wakes it
var stroll: ZombieStroll             ## its way while nobody disturbs it, null = it stays at its place
var act := ZombieKinds.Act.NONE       ## what a resident does; the server decides it
var goal := Vector3.ZERO              ## … and where
var since := 0.0                      ## … by the clock of the server
var noticed := 0.0                    ## 0..1: how sure it is that it sees the own player (Sight)
var blind := INF                      ## s since it saw him
var told_at := -INF                   ## when this page told the server that it sees him
var unseen := 0.0                     ## s that it does not see its victim
var sent_at := 0.0
var food := -1                        ## the turn at the food that this page showed last
var lift := 0.0                      ## m of the ground of this page over the height of `stroll`
var how: int
var burrow := 0                       ## the hole that it climbs out of, 0 = none
var up := 0.0                        ## the time of the server when its climb starts, 0 = when this page shows it
var leads := false                   ## the first hand of a wave
var stops: Array = []                ## s after `up`: hits that stopped its climb, from the server
var turned := INF                    ## … and the moment when it lost an arm in the ground
var climb: ZombieClimb               ## how it comes out of the ground, null = it is out
var rose := 0.0                      ## s of the climb, of one without `up`
var soil_in := 0.0                   ## s to the next crumbs that fall off
var hole: Transform3D                ## the middle of its hole on the ground of this page
var ready := 0.0                     ## the time of the server when a boss of a counter attack has climbed out and hunts (BossEntrance), 0 = no such one
var scene := 0                       ## how many of the things of its entrance came
var mode := ZombieKinds.Mode.WALK
var shown := -1                      ## the mode whose clips run
var body: ZombieBody
var aside := Vector3.ZERO            ## m from `draw` to its body: a hull is where its arm would be (ZombieHulls)
var snared := 0                       ## ms: the snare of a poacher holds it until then
var held := ""                       ## the clip of a pull out of a car that runs (CarPulls), "" = none
var track := Track.new()
var way := PackedFloat32Array()      ## the next places to the player, 5 numbers each: x, y, z, door or −1, m that are left
var way_at := 0
var rage := false

# the simulation (brain.gd)
var time := 0.0                      ## s of the present mode
var rest := 0.0                      ## s since its body got its clip and its sounds
var cheap := false                    ## far from the eye: a cheap step is enough (ZombieBrain._stride)
var stride := 0                       ## counts its cheap steps: the rays take turns
var step := 1.0 / 30.0                ## s between two thoughts
var pose_each := 0.045               ## s between two poses, if it is not near
var gait := ""                       ## the clip of its walk that `gait_clip` and `gait_speed` belong to
var gait_low := false
var gait_body: ZombieBody
var gait_clip := ""
var gait_speed := 0.0                 ## m/s of the clip
var ringed := false                   ## in the ring behind the nearest ones: 15 thoughts and 30 poses in a second
var glides := false                   ## between two thoughts it needs nothing else
var thought := true                  ## since its last pose went out
var wait := 0.0                      ## s that no step used yet
var fall := 0.0
var landed := false                  ## it stood on the ground of this page once
var land_at := 0.0                   ## the next look for that ground
var cooldown := 0.0
var special := 0.0
var attack := {}                     ## {clip, a, hit, dur, t, done, then}
var sees := false
var look_in := 0.0
var stuck := {"x": 0.0, "z": 0.0, "t": 0.0}
var side := 0.0
var side_time := 0.0
# at a door (doors.gd): s until it asks again for a place there, its place, the door of it
var ask_in := 0.0
var place := Vector3.ZERO
var place_in := 0.0
var place_door := -1
# at a sandbag wall (at_walls.gd): what it does there, the same of a zombie of another page, s of its clip there (−1 = none), the blows that this page showed
var over: ZombieWalls.Over
var seen: ZombieWalls.Over
var wall_t := -1.0
var along_at := -9.0               ## when it last went along a wall to a free place
var blow := 0
var landing := 0.0                   ## s on both feet after a specialist pounce
var hop := {}                        ## {a, b, t, dur, up, hit}
var course := Vector3.ZERO           ## of a charge
var hit_one := false
var rammed := false
var smash_in := 0.0                  ## s until a charge can end the next wall
var walk: String
var slow_for := 0.0                  ## s: it gives room to one that dodges
var pace := 1.0
var woke := false
var ghost := 0.0                     ## s: this page showed its death already and waits for the server
var felled := 0.0                    ## s until it gets up after a vehicle knocked it down
var fall_yaw := 0.0                  ## it falls on its back, away from the vehicle
var fresh := true
var panic_until := 0.0               ## the fire caught it: until then it loses its head (s of the clock of the page)
var dodge: ZombieDodges.Dodge        ## it dodges the fire of a player, or waits for the start

# the sounds
var voice_in := 0.0
var walked := 0.0
var roared := false                  ## a Brute roared at the BTR: over the open ground he charges again and again
var plan := {}                       ## what a Brute wants to do to the vehicle of the own player: {do, side, f, until}
var asked := -INF                    ## when it asked for a place on a vehicle
var up_for := 0.0                    ## s that it is on a vehicle
var beat_in := 0.0                   ## s until its next blow on a vehicle is heard


func _init(e: Dictionary) -> void:
	id = int(e.id)
	k = int(e.k)
	kind = ZombieKinds.KINDS[k]
	var role := str(e.get("specialist", ""))
	if ZombieSpecialists.accepts(role, k):
		specialist = role
		kind = kind.merged(ZombieSpecialists.ROLES[role], true)
	look = int(e.v)
	position = Vector3(e.p[0], e.p[1], e.p[2])
	draw = position
	yaw = e.yaw
	hp = e.hp
	most = e.max
	lost = int(e.get("lost", 0))
	own = int(e.own)
	target = int(e.get("tgt", 0))
	name = str(e.get("name", ""))
	deep = e.get("deep", false)
	how = int(e.how)
	if e.get("act"):
		does(e.act)
	if e.get("walk"):
		stroll = ZombieStroll.new(e.walk)
	burrow = int(e.get("b", 0))
	up = e.get("up", 0.0)
	leads = e.get("h1", false)
	stops = e.get("hold", [])
	turned = e.get("back", INF)
	ready = e.get("ready", 0.0)
	mode = [ZombieKinds.Mode.WALK, ZombieKinds.Mode.RISE, ZombieKinds.Mode.DEAD, ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.HIDDEN][how]
	if mode == ZombieKinds.Mode.WALK and crawls():
		mode = ZombieKinds.Mode.CRAWL
	walk = kind.walk.pick_random()
	pace = randf_range(0.88, 1.12)
	# they think at different times, also the far ones: no frame has all of them. Who climbs out feels the ground at once
	wait = randf() / 30.0 if int(e.get("how", 0)) == ZombieKinds.How.DIG else -randf() / 10.0
	cooldown = randf_range(0.0, 0.5)
	look_in = randf() * 0.2
	special = randf_range(3.0, 7.0)
	if specialist:
		pace = 1.0
		special = 0.0 if specialist == "sprinter" else randf_range(0.65, 1.6)
	voice_in = randf_range(0.5, 6.0)
	stuck.x = position.x
	stuck.z = position.z
	track.reset(position, yaw)


func does(row: Array) -> void:
	act = int(row[0])
	goal = Vector3(row[1][0], row[1][1], row[1][2])
	since = row[2]


## A resident that looks for somebody or goes home: it hunts nobody.
func seeks() -> bool:
	return act >= ZombieKinds.Act.LISTEN and act != ZombieKinds.Act.HUNT


## A resident that nobody disturbed, or that listens: no page moves it.
func idles() -> bool:
	return deep and own == 0


func crawls() -> bool:
	return kind.has("low") or lost & ZombieKinds.LEGS != 0


func title_key() -> String:
	return "z.special." + specialist if specialist else "z." + str(kind.id)


func boss() -> bool:
	return kind.has("boss")


func height() -> float:
	return kind.h
