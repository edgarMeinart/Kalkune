class_name Sight
extends RefCounted
## How a resident sees the own player (#311): not at once. The sense of one zombie fills from 0 to 1, slower the farther he is, holds for a moment
## without a sight and then goes back. Pure functions; the numbers are `quiet.sight`, `quiet.touch` and `horde.sees` of the server.

enum Light { DARK = -1, AS_HOUR, LAMP }

const FAR := 55.0                    ## degrees to each side
## m by day and by night: how far it sees the player who stands, crouches, lies.
const SEES := [[26.0, 13.0, 6.0], [14.0, 7.0, 3.0]]

static var near_s := 0.35            ## s until it is sure: with his face before it …
static var more_s := 1.65            ## … and so much more at the end of its sight
static var break_s := 0.25           ## s without a sight that change nothing
static var fade_s := 1.0             ## s from sure to nothing
static var touch := [2.0, 1.0]       ## m: who stands wakes it by his touch; who is low behind its back


static func take(rule: Dictionary) -> void:
	var s: Dictionary = rule.get("sight", {})
	near_s = s.get("near_s", 0.35)
	more_s = s.get("more_s", 1.65)
	break_s = s.get("break_s", 0.25)
	fade_s = s.get("fade_s", 1.0)
	touch = rule.get("touch", [2.0, 1.0])


## 0 stands, 1 crouches, 2 lies, by the height of his eye.
static func stance(eye: float) -> int:
	return 0 if eye > 1.0 else 1 if eye > 0.5 else 2


## How far a resident sees him. A lamp makes the night a day, a dark hall makes the day a night.
static func reach(stands: int, night: bool, light: int) -> float:
	var dark := night and light != Light.LAMP or light == Light.DARK
	return SEES[int(dark)][stands]


static func full_in(d: float, far: float) -> float:
	return near_s + more_s * clampf(d / maxf(far, 0.1), 0.0, 1.0)


## The sense `was` after `h` s. `blind` = s since it saw him last.
static func step(was: float, seen: bool, blind: float, d: float, far: float, h: float) -> float:
	if seen:
		return minf(1.0, was + h / full_in(d, far))
	return was if blind <= break_s else maxf(0.0, was - h / fade_s)


## `at` is behind the back of one that looks along `yaw`; `rear` = the angle there, degrees.
static func behind(place: Vector3, yaw: float, at: Vector3, rear: float) -> bool:
	var way := Vector2(at.x - place.x, at.z - place.z)
	return way.length() > 0.01 and way.normalized().dot(Vector2(sin(yaw), cos(yaw))) >= cos(deg_to_rad(rear / 2.0))
