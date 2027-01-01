class_name TownSquares
extends RefCounted
## The collision that is not built yet, in squares of 32 m. The squares round the player come first, then those round the place
## where he goes, in rings: a tile with hundreds of bodies costs nothing while they wait.

const SIZE := 32.0
const RINGS := 40              ## 1280 m: farther than any loaded tile

var _of: Dictionary[Vector2i, Array] = {}
var _at := Vector2i(1 << 20, 0)
var _ring := 0


static func square(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SIZE), floori(z / SIZE))


func add(x: float, z: float, job: Array) -> void:
	var at := square(x, z)
	_of.get_or_add(at, []).append(job)
	_ring = mini(_ring, maxi(absi(at.x - _at.x), absi(at.y - _at.y)))


func is_empty() -> bool:
	return _of.is_empty()


## The jobs of the squares that the circle touches.
func round_at(x: float, z: float, r: float) -> Array[Array]:
	var out: Array[Array] = []
	if _of.is_empty():
		return out
	var lo := square(x - r, z - r)
	var hi := square(x + r, z + r)
	for i in range(lo.x, hi.x + 1):
		for k in range(lo.y, hi.y + 1):
			out.append_array(_of.get(Vector2i(i, k), []))
	return out


## Something waits in the 9 squares round the point.
func is_near(at: Vector3) -> bool:
	return _nearest(at) != Vector2i.MAX


## The next job, taken out; [] = nothing waits. `way` = where the player will be soon, from the eye.
func next(eye: Vector3, way := Vector3.ZERO) -> Array:
	if _of.is_empty():
		return []
	var near := _nearest(eye)
	if near != Vector2i.MAX:
		return _take(near)
	var here := square(eye.x + way.x, eye.z + way.z)
	if here != _at:
		_at = here
		_ring = 0
	while _ring < RINGS:
		for i in range(-_ring, _ring + 1):
			for k: int in range(-_ring, _ring + 1) if absi(i) == _ring else [-_ring, _ring]:
				var at := here + Vector2i(i, k)
				if _of.has(at):
					return _take(at)
		_ring += 1
	_of.clear()      # of tiles that are gone
	return []


## The distance (m) of the ring where `next` looks.
func reach() -> float:
	return maxf(0.0, _ring - 1) * SIZE


func _take(at: Vector2i) -> Array:
	var job: Array = _of[at].pop_back()
	if _of[at].is_empty():
		_of.erase(at)
	return job


# of the 9 squares round the point the nearest with a job, MAX = none
func _nearest(eye: Vector3) -> Vector2i:
	var best := Vector2i.MAX
	if _of.is_empty():
		return best
	var here := square(eye.x, eye.z)
	var least := INF
	for i in range(-1, 2):
		for k in range(-1, 2):
			var at := here + Vector2i(i, k)
			if _of.has(at):
				var far := Vector2(eye.x, eye.z).distance_squared_to(Vector2(eye.x, eye.z).clamp(Vector2(at) * SIZE, Vector2(at + Vector2i.ONE) * SIZE))
				if far < least:
					least = far
					best = at
	return best
