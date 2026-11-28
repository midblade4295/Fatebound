class_name BomberController
extends Node
## A bomber's pilot. He flies the route he was given, straight and level at
## the height he was given, and does nothing else: no turning to fight, no
## jinking. A bomber's defence is its formation and its escort.
##
## The first point of the route is the target. Over it, [signal arrived]
## says so (whoever sent him decides what that means); he flies on along the
## rest of the route, and past its end carries straight on.

signal arrived(plane: PlaneActor)

## He turns for the next point of the route within this of the one he is
## making for (m), pulls no harder than this (g), and takes this long to
## correct a height error of a hundred metres (as a climb or descent angle).
const TURN_WITHIN: float = 700.0
const MOST_LOAD: float = 1.6
const HEIGHT_GAIN: float = 0.0012
const STEEPEST: float = 0.12

var plane: PlaneActor
## Points to fly over, in order. Their heights are the heights to fly at.
var route: Array[Vector3] = []
var throttle: float = 0.9

var _leg: int = 0
var _arrived: bool = false


func _physics_process(_delta: float) -> void:
	if plane == null or not is_instance_valid(plane):
		return
	if not plane.alive:
		plane.input.clear()
		return
	plane.input.throttle = throttle
	plane.input.firing = false
	if route.is_empty():
		return
	var target: Vector3 = route[mini(_leg, route.size() - 1)]
	var here: Vector3 = plane.global_position
	var across: Vector3 = Vector3(target.x - here.x, 0.0, target.z - here.z)
	var at_the_end: bool = false
	if across.length() < TURN_WITHIN:
		if _leg == 0 and not _arrived:
			_arrived = true
			arrived.emit(plane)
		if _leg < route.size() - 1:
			_leg += 1
		else:
			at_the_end = true
	# Past the last point he flies on the way he was going.
	var heading: Vector3 = across.normalized() if not at_the_end and across.length() > 1.0 else Vector3(plane.forward().x, 0.0, plane.forward().z).normalized()
	heading.y = clampf((target.y - here.y) * HEIGHT_GAIN, -STEEPEST, STEEPEST)
	var sticks: Vector3 = FlightPilot.fly_toward(plane, heading.normalized(), MOST_LOAD)
	plane.input.steer = Vector2(sticks.x, sticks.y)
	plane.input.rudder = sticks.z


## How far along its route the bomber is: the index of the point it is making for.
func leg() -> int:
	return _leg


func has_arrived() -> bool:
	return _arrived
