class_name FootPilot
extends CharacterBody3D
## The pilot out of the aeroplane, walking.
##
## The stick walks them: forward is away from the camera. They stand on the
## ground the same way an aeroplane does (the airfield's own level, or the
## land found with a ray straight down) and are stopped by buildings, but not
## by the land itself: the edge of the cliffs and the sea are simply places
## they will not walk to.

const WALK_SPEED: float = 4.6
const TURN_RATE: float = 10.0
## How far up or down the ground may step under one stride before it counts
## as a wall (m per m).
const STEEPEST: float = 1.2

## Set by whoever puts the pilot in the world.
var airfields: Array[Airfield] = []
var ground_map: GroundMap
## The way the camera is looking, round the compass (radians): the stick's
## "forward".
var view_yaw: float = 0.0
## False while a menu is open: the pilot stands still.
var can_walk: bool = true

var figure: Figure


func _ready() -> void:
	collision_layer = 0
	collision_mask = PlaneActor.COLLISION_LAYER_WORLD
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.7
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.95
	add_child(collider)
	figure = Figure.pilot()
	add_child(figure)
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING


## Stands the pilot at [param place] (any height), facing [param yaw].
func stand_at(place: Vector3, yaw: float) -> void:
	global_position = Vector3(place.x, ground_height(place), place.z)
	rotation = Vector3(0.0, yaw, 0.0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var stick: Vector2 = Vector2.ZERO
	if can_walk:
		stick = Vector2(Input.get_axis(GameSession.ACTION_STEER_LEFT, GameSession.ACTION_STEER_RIGHT),
				Input.get_axis(GameSession.ACTION_PITCH_DOWN, GameSession.ACTION_PITCH_UP)).limit_length(1.0)
	var before: Vector3 = global_position
	# Stick up walks away from the camera; the camera looks along its -Z.
	var heading: Vector3 = Basis(Vector3.UP, view_yaw) * Vector3(stick.x, 0.0, -stick.y)
	velocity = heading * WALK_SPEED
	if heading.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-heading.x, -heading.z), clampf(TURN_RATE * delta, 0.0, 1.0))
	move_and_slide()
	var here: Vector3 = global_position
	var walked: float = Vector2(here.x - before.x, here.z - before.z).length()
	var ground: float = ground_height(here)
	# Not into the sea, off a cliff or up a wall of rock.
	var blocked: bool = ground_map != null and not ground_map.is_land(here.x, here.z) and _airfield_at(here) == null
	if blocked or absf(ground - before.y) > maxf(walked, 0.05) * STEEPEST + 0.15:
		global_position = before
		walked = 0.0
	else:
		global_position.y = ground
	figure.walk(walked, delta)


## Height of the ground under [param place].
func ground_height(place: Vector3) -> float:
	var field: Airfield = _airfield_at(place)
	if field != null:
		return field.ground_y(place)
	var about: float = ground_map.height(place.x, place.z) if ground_map != null else place.y
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(place.x, about + 60.0, place.z), Vector3(place.x, about - 60.0, place.z), PlaneActor.COLLISION_LAYER_GROUND)
	var found: Dictionary = get_world_3d().direct_space_state.intersect_ray(query) if is_inside_tree() else {}
	if found.is_empty():
		return about
	var point: Vector3 = found["position"]
	return point.y


func _airfield_at(place: Vector3) -> Airfield:
	for field: Airfield in airfields:
		if is_instance_valid(field) and field.contains(place):
			return field
	return null
