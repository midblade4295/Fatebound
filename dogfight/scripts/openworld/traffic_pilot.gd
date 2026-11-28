class_name TrafficPilot
extends Node
## A pilot of the squadron going about his business: he taxis out from his
## dispersal pan round the perimeter track, lines up, takes off, flies the
## route he was given (a circuit, a patrol, a ferry flight to another
## station), joins a long final for the airfield he is going to, lands, and
## taxis in to a pan there. Then he is done (see [signal parked]).
##
## The flying is the real thing: the same aeroplane, the same physics, the
## same take-off drill as every bot, and an approach flown down a glide
## path at an approach speed held on the throttle, a flare, and a roll-out
## on the brakes. Taxiing is the one thing he does not fly: the aeroplane is
## moved along the track at a walking-pace-and-a-bit, its propeller turning.
##
## If he is attacked he is not much use: he presses on. A plane that is
## damaged badly enough comes down where it can, like anyone else's.

signal parked(pilot: TrafficPilot, field: Airfield, pan: int)

enum Phase { TAXI_OUT, TAKEOFF, ENROUTE, FINAL, FLARE, ROLLOUT, TAXI_IN, PARKED }

const TAXI_SPEED: float = 12.0
const TAXI_TURN: float = 2.5
## Cruise: throttle, and how hard he turns (g).
const CRUISE_THROTTLE: float = 0.72
const CRUISE_SPEED_SHARE: float = 0.58
const CRUISE_LOAD: float = 2.2
const WAYPOINT_REACH: float = 700.0
## The approach: he joins the centre line this far out (m), at the glide
## path's height there, comes down it at this angle, and aims to touch down
## this far beyond the threshold; at this many times the stalling speed
## (wheels and flaps down).
const FINAL_LENGTH: float = 4000.0
const GLIDE_ANGLE: float = deg_to_rad(3.3)
const AIM_BEYOND_THRESHOLD: float = 200.0
const APPROACH_SPEED: float = 1.32
## He looks this far ahead along the centre line for where to point.
const LOOK_AHEAD: float = 650.0
## The flare starts with the wheels this high (m).
const FLARE_HEIGHT: float = 7.0
const GEAR_DOWN_WITHIN: float = 9000.0
## Away from the airfield he keeps this much air under him, looking this far
## ahead (s) for hills; on final he never lets the hills come within this.
const SAFE_HEIGHT: float = 220.0
const LOOK_AHEAD_TIME: Array[float] = [0.0, 6.0, 12.0, 20.0]
const FINAL_FLOOR: float = 45.0
## He goes round again if he arrives on final further off the centre line
## than this (m), or pointing further off it than this.
const FINAL_SLOP: float = 450.0
const FINAL_HEADING_SLOP: float = deg_to_rad(40.0)

var plane: PlaneActor
## Where he starts (on a pan) and where he is going: the airfield to land
## at, the pan to finish on there, and the waypoints on the way (world, with
## the height to fly at).
var home: Airfield
var home_pan: int = 0
var destination: Airfield
var destination_pan: int = 0
var route: Array[Vector3] = []

var phase: Phase = Phase.TAXI_OUT
var _taxi: PackedVector3Array = PackedVector3Array()
var _taxi_leg: int = 0
var _leg: int = 0
var _gear_wait: float = 0.0
var _stand: Vector2 = Vector2.ZERO


## Starts him off: the aeroplane is standing on [member home_pan].
func begin() -> void:
	_stand = plane.flight.standing_attitude()
	plane.set_engine_running(true)
	if not plane.is_on_ground():
		# Already on his way.
		plane.set_gear_down(false)
		plane.input.throttle = CRUISE_THROTTLE
		phase = Phase.ENROUTE
		return
	plane.input.throttle = 0.0
	_start_taxi(home.taxi_route_to_runway(plane.global_position), Phase.TAXI_OUT)


func _physics_process(delta: float) -> void:
	if plane == null or not is_instance_valid(plane) or not plane.alive:
		return
	var input: PlaneInput = plane.input
	input.firing = false
	match phase:
		Phase.TAXI_OUT, Phase.TAXI_IN:
			_drive_taxi(delta)
		Phase.TAKEOFF:
			_take_off(delta)
		Phase.ENROUTE:
			_fly_route(delta)
		Phase.FINAL:
			_fly_final(delta)
		Phase.FLARE:
			_flare()
		Phase.ROLLOUT:
			_roll_out()
		Phase.PARKED:
			pass


## Puts him on final [param out] metres from touchdown, at the glide path's
## height and the approach speed, wheels down (tests and pictures).
func put_on_final(out: float) -> void:
	var direction: Vector3 = destination.takeoff_direction()
	var spot: Vector3 = _final_point(out)
	plane.set_physics_process(true)
	plane.set_engine_running(true)
	plane.set_gear_down(true)
	plane.speed = plane.stats.landing_stall_speed * APPROACH_SPEED
	plane.teleport(Transform3D(Basis.looking_at(direction, Vector3.UP), spot))
	plane.throw(direction * plane.speed + Vector3.DOWN * plane.speed * tan(GLIDE_ANGLE))
	plane.flight.settle_trim()
	phase = Phase.FINAL


# ---------------------------------------------------------------------------
# On the ground
# ---------------------------------------------------------------------------

func _start_taxi(path: PackedVector3Array, taxi_phase: Phase) -> void:
	phase = taxi_phase
	_taxi = path
	_taxi_leg = 1
	plane.set_physics_process(false)
	plane.input.clear()


## Moves the aeroplane along the taxi route, nose along the way it is going.
func _drive_taxi(delta: float) -> void:
	if _taxi_leg >= _taxi.size():
		_end_taxi()
		return
	var here: Vector3 = plane.global_position
	var target: Vector3 = _taxi[_taxi_leg]
	var flat: Vector3 = Vector3(target.x - here.x, 0.0, target.z - here.z)
	var step: float = TAXI_SPEED * delta
	if flat.length() <= step:
		_taxi_leg += 1
		here = Vector3(target.x, here.y, target.z)
	else:
		here += flat.normalized() * step
	var field: Airfield = destination if phase == Phase.TAXI_IN else home
	var heading: float = plane.global_transform.basis.get_euler().y
	if flat.length() > 0.5:
		var wanted: float = atan2(-flat.x, -flat.z)
		heading = rotate_toward(heading, wanted, TAXI_TURN * delta)
	var ground: float = field.ground_y(here)
	plane.global_transform = Transform3D(Basis.from_euler(Vector3(_stand.x, heading, 0.0)), Vector3(here.x, ground + _stand.y, here.z))
	plane.flight.ground_gap = _stand.y
	plane.velocity = flat.normalized() * TAXI_SPEED if flat.length() > 0.5 else Vector3.ZERO


func _end_taxi() -> void:
	if phase == Phase.TAXI_OUT:
		# Lined up: the aeroplane is the physics' again, brakes off, full power.
		plane.set_physics_process(true)
		plane.tow_home(home.line_up_transform())
		plane.set_engine_running(true)
		phase = Phase.TAKEOFF
		return
	plane.set_engine_running(false)
	plane.tow_home(destination.pan_transform(destination_pan))
	phase = Phase.PARKED
	parked.emit(self, destination, destination_pan)


## The bots' drill: hold the centre line with the feet, tail up, fly it off,
## wheels up and climb straight ahead to the first waypoint's height.
func _take_off(delta: float) -> void:
	var input: PlaneInput = plane.input
	if plane.is_on_ground():
		input.throttle = 1.0
		var direction: Vector3 = home.takeoff_direction()
		var place: Vector2 = home.runway_coordinates(plane.global_position)
		var runway_yaw: float = atan2(-direction.x, -direction.z)
		var desired_yaw: float = runway_yaw - atan(-place.x / 70.0)
		var steer: Vector2 = Vector2.ZERO
		steer.x = clampf(-wrapf(desired_yaw - plane.yaw, -PI, PI) * 3.5 + plane.flight.angular_velocity.y * 1.2, -1.0, 1.0)
		var indicated: float = plane.indicated_speed()
		if indicated > 12.0:
			var nose: float = deg_to_rad(9.0) if indicated >= plane.takeoff_speed() else deg_to_rad(4.0)
			steer.y = clampf((nose - plane.pitch) * 3.0 - plane.flight.angular_velocity.x, -1.0, 1.0)
		input.steer = steer
		input.rudder = 0.0
		return
	input.throttle = 1.0
	var height: float = plane.global_position.y - home.surface_y()
	_gear_wait -= delta
	if plane.is_gear_down() and height > 25.0 and _gear_wait <= 0.0:
		input.press_gear()
		_gear_wait = 1.0
	var heading: Vector3 = home.takeoff_direction()
	var in_hand: float = clampf((plane.indicated_speed() - plane.stats.stall_speed * 1.15) / (plane.stats.stall_speed * 0.25), 0.0, 1.0)
	heading.y = lerpf(0.03, 0.14, in_hand)
	_steer(FlightPilot.fly_toward(plane, heading.normalized(), 1.6))
	if height > 150.0:
		phase = Phase.ENROUTE
		_leg = 0
	elif height > 40.0:
		_steer(FlightPilot.fly_toward(plane, Vector3(heading.x, maxf(heading.y, _climb_for_hills(120.0)), heading.z).normalized(), 1.6))


# ---------------------------------------------------------------------------
# In the air
# ---------------------------------------------------------------------------

func _fly_route(delta: float) -> void:
	var input: PlaneInput = plane.input
	# A steady cruise: a little over half his top speed, held on the throttle.
	var cruise: float = plane.stats.top_speed * CRUISE_SPEED_SHARE
	input.throttle = clampf(CRUISE_THROTTLE + (cruise - plane.indicated_speed()) * 0.03, 0.25, 1.0)
	_gear_wait -= delta
	if plane.is_gear_down() and _gear_wait <= 0.0:
		input.press_gear()
		_gear_wait = 1.0
	var points: Array[Vector3] = route.duplicate()
	# The last two points are always the way onto final.
	points.append(_final_point(FINAL_LENGTH + 2500.0))
	points.append(_final_point(FINAL_LENGTH))
	if _leg >= points.size():
		phase = Phase.FINAL
		return
	var target: Vector3 = points[_leg]
	var here: Vector3 = plane.global_position
	var across: Vector3 = Vector3(target.x - here.x, 0.0, target.z - here.z)
	if across.length() < WAYPOINT_REACH:
		_leg += 1
		return
	var heading: Vector3 = across.normalized()
	heading.y = clampf((target.y - here.y) * 0.0015, -0.1, 0.16)
	heading.y = maxf(heading.y, _climb_for_hills(SAFE_HEIGHT))
	_steer(FlightPilot.fly_toward(plane, heading.normalized(), CRUISE_LOAD))
	if _climb_for_hills(SAFE_HEIGHT * 0.5) > 0.0:
		# The ground is coming up: wings level and climb, whatever else.
		input.throttle = 1.0
		_steer(FlightPilot.pull_up(plane, 2.5))
	if plane.is_stalling():
		_steer(Vector3(0.0, -0.3, 0.0))
	if _leg == points.size() - 1 and not _lined_up():
		# Coming onto final from the wrong side: round again.
		_leg = maxi(points.size() - 2, 0)


## How steeply he must climb (as the up share of his heading) to keep
## [param clearance] metres over the hills under him and ahead; 0 if none.
func _climb_for_hills(clearance: float) -> float:
	var here: Vector3 = plane.global_position
	var flat: Vector3 = Vector3(plane.velocity.x, 0.0, plane.velocity.z)
	var highest: float = -INF
	for time: float in LOOK_AHEAD_TIME:
		var spot: Vector3 = here + flat * time
		highest = maxf(highest, plane.surface_height_at(spot))
	var short: float = clearance - (here.y - highest)
	return clampf(short * 0.004, 0.0, 0.25) if short > 0.0 else -1.0


## True when he is near enough the extended centre line, behind the runway,
## and pointing along it, to fly the final from here.
func _lined_up() -> bool:
	var direction: Vector3 = destination.takeoff_direction()
	var aim: Vector3 = destination.runway_start() + direction * AIM_BEYOND_THRESHOLD
	var offset: Vector3 = plane.global_position - aim
	var along: float = offset.dot(direction)
	var across: float = absf(offset.dot(direction.cross(Vector3.UP)))
	var nose: Vector3 = Vector3(plane.velocity.x, 0.0, plane.velocity.z).normalized()
	return along < -FINAL_LENGTH * 0.6 and across < FINAL_SLOP * 2.5 and nose.angle_to(direction) < deg_to_rad(80.0)


## A point on the extended centre line [param out] metres before the touchdown
## aim point, at the glide path's height there.
func _final_point(out: float) -> Vector3:
	var direction: Vector3 = destination.takeoff_direction()
	var aim: Vector3 = destination.runway_start() + direction * AIM_BEYOND_THRESHOLD
	var spot: Vector3 = aim - direction * out
	spot.y = destination.surface_y() + out * tan(GLIDE_ANGLE) + 2.0
	return spot


## Down the glide path: point at a spot on it a little way ahead, and hold
## the approach speed with the throttle.
func _fly_final(delta: float) -> void:
	var input: PlaneInput = plane.input
	var direction: Vector3 = destination.takeoff_direction()
	var aim: Vector3 = destination.runway_start() + direction * AIM_BEYOND_THRESHOLD
	var here: Vector3 = plane.global_position
	var along: float = (here - aim).dot(direction)
	_gear_wait -= delta
	if not plane.is_gear_down() and -along < GEAR_DOWN_WITHIN and _gear_wait <= 0.0:
		input.press_gear()
		_gear_wait = 1.0
	var ahead: float = minf(along + LOOK_AHEAD, -60.0)
	var target: Vector3 = aim + direction * ahead
	target.y = destination.surface_y() + maxf(-ahead, 0.0) * tan(GLIDE_ANGLE) + 1.0
	var wanted: float = plane.stats.landing_stall_speed * APPROACH_SPEED
	var short: float = (target.y - here.y) * 0.002
	input.throttle = clampf(0.32 + (wanted - plane.indicated_speed()) * 0.07 + short * 20.0, 0.0, 1.0)
	var path: Vector3 = (target - here).normalized()
	# Never steeper than the glide path's own angle and a bit, and never into
	# a hill short of the airfield.
	path.y = maxf(path.y, -tan(GLIDE_ANGLE) * 2.2)
	if -along > 1300.0:
		path.y = maxf(path.y, _climb_for_hills(FINAL_FLOOR))
	_steer(FlightPilot.fly_toward(plane, path.normalized(), 1.8))
	var across: float = absf((here - aim).dot(direction.cross(Vector3.UP)))
	var nose: Vector3 = Vector3(plane.velocity.x, 0.0, plane.velocity.z).normalized()
	if along > -200.0 and plane.height_above_ground() > FLARE_HEIGHT * 3.0 or (-along > 1500.0 and (across > FINAL_SLOP * 2.0 or nose.angle_to(direction) > FINAL_HEADING_SLOP * 1.5)):
		# Too high over the runway, or wandered off the line: round again.
		_go_around()
		return
	if plane.height_above_ground() < FLARE_HEIGHT and -along < 1200.0:
		phase = Phase.FLARE


## Power on, wheels up, climb away and come round onto final again.
func _go_around() -> void:
	plane.input.throttle = 1.0
	if plane.is_gear_down():
		plane.input.press_gear()
	phase = Phase.ENROUTE
	route.clear()
	route.append(destination.runway_center() + destination.takeoff_direction() * 3000.0 + Vector3.UP * 450.0)
	_leg = 0


## Throttle closed, the nose brought up toward the attitude it sits at on
## its wheels as the ground comes up, wings level, nose straight.
func _flare() -> void:
	var input: PlaneInput = plane.input
	input.throttle = 0.0
	var height: float = maxf(plane.height_above_ground(), 0.0)
	var nose: float = lerpf(deg_to_rad(2.0), _stand.x * 0.95, clampf(1.0 - height / FLARE_HEIGHT, 0.0, 1.0))
	var pull: float = clampf((nose - plane.pitch) * 3.0 - plane.flight.angular_velocity.x * 0.9, -1.0, 1.0)
	var direction: Vector3 = destination.takeoff_direction()
	var runway_yaw: float = atan2(-direction.x, -direction.z)
	input.steer = Vector2(FlightPilot.hold_wings_level(plane.flight), pull)
	input.rudder = clampf(wrapf(runway_yaw - plane.yaw, -PI, PI) * -2.0, -1.0, 1.0)
	if plane.is_on_ground():
		phase = Phase.ROLLOUT


## On the brakes (throttle closed), stick back, feet keeping it straight.
func _roll_out() -> void:
	var input: PlaneInput = plane.input
	input.throttle = 0.0
	input.rudder = 0.0
	var direction: Vector3 = destination.takeoff_direction()
	var runway_yaw: float = atan2(-direction.x, -direction.z)
	var feet: float = clampf(-wrapf(runway_yaw - plane.yaw, -PI, PI) * 3.5 + plane.flight.angular_velocity.y * 1.2, -1.0, 1.0)
	input.steer = Vector2(feet, 0.5)
	if not plane.is_on_ground():
		# Bounced: fly it down again.
		phase = Phase.FLARE
		return
	if plane.velocity.length() < 2.5:
		_start_taxi(destination.taxi_route_to_pan(plane.global_position, destination_pan), Phase.TAXI_IN)


func _steer(sticks: Vector3) -> void:
	plane.input.steer = Vector2(sticks.x, sticks.y)
	plane.input.rudder = sticks.z
