class_name Walker
extends Node3D
## Somebody going about their business: walks from one place to the next
## on [member stops], pausing at each, round and round; or, with no stops,
## stands where they are working (see [member working]).

const SPEED: float = 1.35
const TURN: float = 6.0

var figure: Figure
## Places to walk between (world, any height: they are put on the ground).
var stops: PackedVector3Array = PackedVector3Array()
## Standing still busy with their hands rather than walking.
var working: bool = false
## Gives the height of the ground at a point.
var ground: Callable

var _next: int = 1
var _wait: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func make(who: Figure, height_at: Callable, places: PackedVector3Array, busy: bool, seed_value: int) -> Walker:
	var walker: Walker = Walker.new()
	walker.figure = who
	walker.ground = height_at
	walker.stops = places
	walker.working = busy
	walker._rng.seed = seed_value
	walker.add_child(who)
	return walker


func _ready() -> void:
	if not stops.is_empty():
		position = _on_ground(stops[0])
		_wait = _rng.randf_range(0.0, 4.0)


func _process(delta: float) -> void:
	if working:
		figure.work(delta)
		return
	if stops.size() < 2:
		figure.idle(delta)
		return
	if _wait > 0.0:
		_wait -= delta
		figure.walk(0.0, delta)
		return
	var target: Vector3 = stops[_next]
	var flat: Vector3 = Vector3(target.x - position.x, 0.0, target.z - position.z)
	var step: float = SPEED * delta
	if flat.length() <= step:
		_next = (_next + 1) % stops.size()
		_wait = _rng.randf_range(1.5, 7.0)
		figure.walk(0.0, delta)
		return
	var move: Vector3 = flat.normalized() * step
	position = _on_ground(position + move)
	rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), clampf(TURN * delta, 0.0, 1.0))
	figure.walk(step, delta)


func _on_ground(spot: Vector3) -> Vector3:
	var height: float = ground.call(spot)
	return Vector3(spot.x, height, spot.z)
