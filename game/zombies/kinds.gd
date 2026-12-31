class_name ZombieKinds
extends RefCounted
## The kinds of zombies: the numbers that the page needs (zombieKinds.js; the server has the health and the damage). The index is
## the number `k` of the server.

## speed: m/s; reach: m from the body to the chest of the victim; cd: s between two attacks; attacks: the clips; r, h: the
## capsule of the walk; kg: what a vehicle feels; voice, cry, hurt, die: sounds; scream, spit: s between two.
const KINDS: Array[Dictionary] = [
	{"id": "walker", "kg": 75, "speed": 1.3, "reach": 1.5, "cd": 1.6, "attacks": ["AttackR", "AttackL", "AttackBoth", "Bite"], "walk": ["Walk1", "Walk3", "Walk2"], "r": 0.3, "h": 1.7, "voice": "z_idle", "cry": "z_attack"},
	{"id": "runner", "kg": 62, "speed": 5.0, "reach": 1.5, "cd": 1.0, "attacks": ["AttackR", "AttackL"], "walk": ["Run1", "Run2"], "run": true, "r": 0.27, "h": 1.7, "voice": "z_thin", "cry": "z_run"},
	{"id": "fat", "kg": 165, "speed": 1.0, "reach": 1.7, "cd": 2.2, "attacks": ["AttackBoth", "AttackR"], "walk": ["BellyWalk"], "r": 0.42, "h": 1.75, "voice": "z_fat", "cry": "z_attack", "rate": 0.8},
	{"id": "crawler", "kg": 55, "speed": 1.0, "reach": 1.3, "cd": 1.4, "attacks": ["CrawlAttack"], "walk": ["Crawl"], "low": true, "r": 0.3, "h": 0.7, "voice": "z_crawl", "cry": "z_bite"},
	{"id": "maimed", "kg": 65, "speed": 1.9, "reach": 1.5, "cd": 1.5, "attacks": ["AttackR", "Bite"], "walk": ["Walk2"], "r": 0.3, "h": 1.7, "voice": "z_idle", "cry": "z_attack"},
	{"id": "lurker", "kg": 65, "speed": 5.4, "reach": 1.6, "cd": 1.6, "attacks": ["AttackBoth", "AttackR"], "walk": ["Run2"], "run": true, "r": 0.27, "h": 1.7, "voice": "z_thin", "cry": "z_leap", "leap": true},
	{"id": "screamer", "kg": 58, "speed": 2.6, "reach": 1.5, "cd": 1.6, "attacks": ["AttackR", "Bite"], "walk": ["Walk3"], "r": 0.28, "h": 1.6, "voice": "z_idle_f", "cry": "z_attack_f", "scream": 15.0},
	{"id": "brute", "kg": 420, "boss": true, "speed": 2.2, "charge": 8.0, "reach": 2.6, "cd": 2.6, "attacks": ["Slam", "AttackR"], "walk": ["BruteWalk"], "r": 0.5, "h": 2.3, "voice": "boss_brute_hurt", "cry": "boss_brute_roar", "hurt": "boss_brute_hurt", "die": "boss_brute_death"},
	{"id": "siren", "kg": 150, "boss": true, "speed": 3.2, "rage": 6.5, "reach": 2.0, "cd": 1.4, "attacks": ["AttackBoth", "AttackR", "AttackL"], "walk": ["Walk3"], "r": 0.32, "h": 2.0, "voice": "", "cry": "z_attack_f", "scream": 16.0, "hurt": "boss_siren_hurt", "die": "boss_siren_death"},
	{"id": "glutton", "kg": 560, "boss": true, "speed": 1.1, "reach": 2.4, "cd": 2.8, "attacks": ["AttackBoth", "AttackR"], "walk": ["BellyWalk"], "r": 0.55, "h": 2.1, "voice": "boss_glutton_idle", "cry": "boss_glutton_idle", "spit": 5.0, "hurt": "boss_glutton_hurt", "die": "boss_glutton_death"},
]
const FAT := 2
const HEAVY_FAT := 1.6            ## what a vehicle loses more at a fat one, at a boss
const HEAVY_BOSS := 2.5
const SCREAMER := 6
const BRUTE := 7
const SIREN := 8
const GLUTTON := 9
const KILL_ZOMBIE := 230          ## `kill.w`: 230 + the kind
const KILL_ACID := 240
## Revision 1 of the local preview. The server sends these causes only
## for its own specialists. A gas cloud can outlive its carrier.
const KILL_SPECIAL := {
	241: "z.special.sprinter", 242: "z.special.jumper", 243: "z.special.frog",
	244: "z.special.vomit", 245: "z.special.gas", 246: "z.special.sharkhead",
	247: "z.special.chainsawhead", 248: "z.special.pinhead", 249: "z.special.succubus",
	250: "z.special.incubus", 251: "z.special.witch", 252: "z.fumes",
}

enum How { FIELD, DIG, DEAD, HIDE, STAND }
enum Mode { IDLE, WALK, RUN, CRAWL, BASH, HIDDEN, DEAD, RISE, AIR, CHARGE, EAT, STAGGER }
## What a resident of held land does (`Act` of src/game/roam.rs on the server). NONE = it is no resident.
enum Act { NONE = -1, WANDER, SLEEP, FEED, LISTEN, LOOK, HUNT, SEARCH, HOME }
enum Attack { RIGHT, LEFT, BOTH, BITE, SLAM, SPIT, SCREAM, LEAP, ROAR }
const ATTACKS := {"AttackR": Attack.RIGHT, "AttackL": Attack.LEFT, "AttackBoth": Attack.BOTH, "Bite": Attack.BITE, "CrawlAttack": Attack.BITE, "Slam": Attack.SLAM,
	"Spit": Attack.SPIT, "Scream": Attack.SCREAM, "Leap": Attack.LEAP, "Roar": Attack.ROAR}
const CLIPS := ["AttackR", "AttackL", "AttackBoth", "Bite", "Slam", "Spit", "Scream", "Leap", "Roar"]

const HEAD := 1
const ARM_L := 2
const ARM_R := 4
const LEG_L := 8
const LEG_R := 16
const LEGS := LEG_L | LEG_R
const ARMS := ARM_L | ARM_R
## The part of the server (0..5) -> the capsule that shows it.
const PARTS := ["chest", "head", "lowerarm_l", "lowerarm_r", "calf_l", "calf_r"]


## The part on the wire of a body part (`Actor.BODY`).
static func wire(part: String) -> int:
	if part == "head":
		return 1
	var left := part.ends_with("_l")
	if part.contains("arm_"):
		return 2 if left else 3
	if part.begins_with("thigh_") or part.begins_with("calf_"):
		return 4 if left else 5
	return 0


static func crawls(kind: int, lost: int) -> bool:
	return KINDS[kind].has("low") or lost & LEGS != 0


## The text key of what killed a player (`kill.w`), "" = no zombie.
static func killer(w: int) -> String:
	if w > KILL_ACID:
		return KILL_SPECIAL.get(w, "")
	return "z.acid" if w == KILL_ACID else "z.%s" % KINDS[w - KILL_ZOMBIE].id if w >= KILL_ZOMBIE and w < KILL_ZOMBIE + KINDS.size() else ""
