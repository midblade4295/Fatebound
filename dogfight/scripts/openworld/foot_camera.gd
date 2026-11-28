class_name FootCamera
extends Node3D
## The camera that follows the pilot on foot: over the shoulder, a few metres
## back. A drag anywhere on the open part of the screen looks round; it does
## not swing back by itself.

const DISTANCE: float = 5.2
const HEIGHT: float = 1.9
const LOOK_SPEED: float = 0.006
const LOWEST: float = deg_to_rad(-8.0)
const HIGHEST: float = deg_to_rad(55.0)
const FOLLOW: float = 12.0

var target: Node3D
## Round the compass, and above the horizontal (radians).
var yaw: float = 0.0
var pitch: float = deg_to_rad(14.0)
## The land, so the camera does not go under it.
var ground_map: GroundMap

var camera: Camera3D
var _dragging: Dictionary[int, bool] = {}
var _focus: Vector3 = Vector3.ZERO


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.near = 0.15
	camera.far = 60000.0
	add_child(camera)


## Starts following [param who], looking the way they face.
func follow(who: Node3D) -> void:
	target = who
	yaw = who.rotation.y
	_focus = who.global_position + Vector3.UP * HEIGHT
	_place(1.0)


func _unhandled_input(event: InputEvent) -> void:
	if not camera.current:
		return
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_dragging[touch.index] = true
		else:
			_dragging.erase(touch.index)
		return
	var drag: InputEventScreenDrag = event as InputEventScreenDrag
	if drag != null and _dragging.has(drag.index):
		look_by(drag.relative)
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
		look_by(motion.relative)


## Turns the view by a drag of [param pixels].
func look_by(pixels: Vector2) -> void:
	yaw = wrapf(yaw - pixels.x * LOOK_SPEED, -PI, PI)
	pitch = clampf(pitch + pixels.y * LOOK_SPEED, LOWEST, HIGHEST)


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	_place(1.0 - exp(-FOLLOW * delta))


func _place(blend: float) -> void:
	_focus = _focus.lerp(target.global_position + Vector3.UP * HEIGHT, blend)
	var back: Vector3 = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch) * Vector3(0.0, 0.0, DISTANCE)
	var eye: Vector3 = _focus + back
	if ground_map != null:
		eye.y = maxf(eye.y, ground_map.height(eye.x, eye.z) + 0.4)
	global_position = eye
	camera.look_at(_focus, Vector3.UP)
