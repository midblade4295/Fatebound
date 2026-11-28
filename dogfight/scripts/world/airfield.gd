class_name Airfield
extends Node3D
## One team's home base: three hard runways laid out as a triangle on a level
## stretch of the countryside, where that team's planes start the battle and
## where they come back to, to be repaired and refuelled or to cash out.
##
## The ground, the runways and their paint are part of the terrain model
## (tools/blender/coast_world.py makes them, to real scale: a wartime RAF
## fighter station). This node is what the game knows about them. It sits at
## the middle of the main runway, on its surface, and its local -Z is the
## take-off direction; ArenaBuilder puts it on the marker the model carries.
## The numbers below have to match the ones in that script.
##
## Planes do not find the airfield through the physics engine: PlaneActor
## asks contains() / ground_y() directly. That keeps wheels-on-the-ground
## exact and the same on every peer. The level ground still has a collider
## on the world layer for bullets, the camera and the bots' look-ahead rays;
## planes are told to ignore it (see ground_body). The hangars and the tower
## are ordinary obstacles.

const YARD: float = 0.9144
## Main runway 1,600 yards, the two others 1,100, all 50 yards wide.
const RUNWAY_LENGTH: float = 1600.0 * YARD
const RUNWAY_WIDTH: float = 50.0 * YARD
## A runway's surface stands this far proud of the grass round it, and meets
## it over this distance at its edge.
const RUNWAY_LIFT: float = 0.12
const RUNWAY_SHOULDER: float = 1.5
const SECONDARY_LENGTH: float = 1100.0 * YARD
## The middle of each of the other two is this far to the left of the main
## runway's centre line and this far up or down it from its middle, and they
## cross it at this angle.
const SECONDARY_SIDE: float = 260.0
const SECONDARY_ALONG: float = 250.0
const SECONDARY_ANGLE: float = PI / 3.0
## The ground is dead level, and planes are "on the airfield", within this
## many metres of any runway's centre line.
const LEVEL_REACH: float = 130.0
## The grass off each end of the main runway is airfield too, this far out:
## for landing short, or running long.
const OVERRUN: float = 400.0
## Where planes line up at the start end of the runway, one entry per seat:
## x = metres right of the centre line, y = metres from the start end. Seat 0
## (the player's) is alone on the centre line at the front. The last two are
## spares for when a seat's own spot is busy.
const PARKING_SPOTS: Array[Vector2] = [
	Vector2(0.0, 120.0), Vector2(-16.0, 88.0), Vector2(16.0, 88.0), Vector2(-16.0, 54.0), Vector2(16.0, 54.0),
	Vector2(-16.0, 20.0), Vector2(16.0, 20.0),
]

# --- The station, in the open world (see build_station) -------------------------
## Places are x = metres right of the main runway's centre line, y = metres
## along it from the start end. The pilot's own aeroplane stands on the
## apron, in front of the hangars; the operations hut is by the start end
## and the fitter is found outside the first hangar.
const APRON_STAND: Vector2 = Vector2(76.0, 96.0)
const OPS_HUT: Vector2 = Vector2(62.0, 34.0)
const OPS_HUT_SIZE: Vector3 = Vector3(9.0, 3.2, 7.0)
const MECHANIC_SPOT: Vector2 = Vector2(96.0, 118.0)
## The perimeter track round the runways (open world): its corners as
## (x right of the main runway's centre line, z along it toward its start
## end, as this node's local axes), how wide it is, and how far from it
## still counts as the airfield. Dispersal pans hang off it.
const TRACK_CORNERS: Array[Vector2] = [Vector2(0.0, 800.0), Vector2(240.0, 560.0), Vector2(240.0, -560.0),
		Vector2(0.0, -800.0), Vector2(-780.0, 0.0)]
const TRACK_WIDTH: float = 15.0
const TRACK_REACH: float = 40.0
const PAN_RADIUS: float = 14.0
## Pans off the track: where each is (local x, z) and whether it has a blast
## pen round it.
const PANS: Array[Vector3] = [Vector3(268.0, 400.0, 1.0), Vector3(268.0, 240.0, 0.0), Vector3(268.0, 80.0, 1.0),
		Vector3(268.0, -80.0, 0.0), Vector3(268.0, -240.0, 1.0), Vector3(268.0, -400.0, 0.0),
		Vector3(-240.0, -585.0, 1.0), Vector3(-500.0, -320.0, 0.0), Vector3(-500.0, 320.0, 1.0), Vector3(-240.0, 585.0, 0.0)]
## Where the station's buildings stand, as station places (metres right of
## the centre line, metres along from the start end).
const HANGAR_SPOTS: Array[Vector2] = [Vector2(125.0, 110.0), Vector2(125.0, 188.0)]
const TOWER_SPOT: Vector2 = Vector2(-104.0, 190.0)
const SIGNALS_SPOT: Vector2 = Vector2(-82.0, 230.0)
const WINDSOCK_SPOT: Vector2 = Vector2(-60.0, 320.0)
const HUT_SPOTS: Array[Vector2] = [Vector2(-160.0, 140.0), Vector2(-160.0, 158.0), Vector2(-160.0, 176.0), Vector2(-160.0, 194.0)]
const FUEL_SPOT: Vector2 = Vector2(-170.0, 300.0)
const WATER_TOWER_SPOT: Vector2 = Vector2(-130.0, 262.0)
const BLISTER_SPOTS: Array[Vector2] = [Vector2(-205.0, 255.0), Vector2(-238.0, 305.0)]
const BOFORS_SPOTS: Array[Vector2] = [Vector2(300.0, 120.0), Vector2(-120.0, 1300.0), Vector2(-300.0, 730.0)]
const TRACK_COLOR: Color = Color("6e737b")

const HUT_COLOR: Color = Color("8d7a5b")
const HUT_ROOF_COLOR: Color = Color("4f5d4a")

const APRON_COLOR: Color = Color("6c7480")
## The station's buildings are drawn out to this far (m).
const STATION_SIGHT: float = 7000.0
const STEEL_COLOR: Color = Color("8e9aa8")

var team: Teams.Id = Teams.Id.TEAM_BLUE
## What the airfield is called, in the open world ("" in the arena).
var site_name: String = ""
## The collider of the level ground. Planes add a collision exception for it.
var ground_body: StaticBody3D

## Each runway's centre line as [start, end] in this node's own x and z.
var _runways: Array[PackedVector2Array] = []
## The same, with the main runway's overruns: the lines the level ground is
## measured from.
var _ground_lines: Array[PackedVector2Array] = []
## The perimeter track, its links and the dispersal pans (open world only),
## in this node's own x and z.
var _track_lines: Array[PackedVector2Array] = []
var _pans: Array[Vector2] = []
var _box: BoxMesh = BoxMesh.new()


## Sets the airfield up. Call once, after the node has been placed and
## turned. [param ground] is the collider of its level ground.
func build(owner_team: Teams.Id, ground: StaticBody3D) -> void:
	team = owner_team
	ground_body = ground
	add_to_group(&"airfields")
	var half: float = RUNWAY_LENGTH * 0.5
	_runways = [PackedVector2Array([Vector2(0.0, half), Vector2(0.0, -half)])]
	for side: float in [1.0, -1.0]:
		var middle: Vector2 = Vector2(-SECONDARY_SIDE, -SECONDARY_ALONG * side)
		var along: Vector2 = Vector2(sin(SECONDARY_ANGLE * side), -cos(SECONDARY_ANGLE * side)) * SECONDARY_LENGTH * 0.5
		_runways.append(PackedVector2Array([middle - along, middle + along]))
	_ground_lines = _runways.duplicate()
	_ground_lines.append(PackedVector2Array([Vector2(0.0, half + OVERRUN), Vector2(0.0, -half - OVERRUN)]))
	_build_buildings()


## Height of the runways and the level ground round them, in the world.
func surface_y() -> float:
	return global_position.y


## Height of the ground under [param world_position]: a runway's surface, or
## the grass a little below it.
func ground_y(world_position: Vector3) -> float:
	var past_the_edge: float = distance_to_runways(world_position) - RUNWAY_WIDTH * 0.5
	return surface_y() - RUNWAY_LIFT * smoothstep(-RUNWAY_SHOULDER * 0.5, RUNWAY_SHOULDER * 0.5, past_the_edge)


## Each runway's centre line from end to end, in the world.
func runways_in_world() -> Array[PackedVector3Array]:
	var lines: Array[PackedVector3Array] = []
	for runway: PackedVector2Array in _runways:
		lines.append(PackedVector3Array([to_global(Vector3(runway[0].x, 0.0, runway[0].y)), to_global(Vector3(runway[1].x, 0.0, runway[1].y))]))
	return lines


## How far [param world_position] is, over the ground, from the nearest
## runway's centre line.
func distance_to_runways(world_position: Vector3) -> float:
	return _distance_to(_runways, world_position)


## True when [param world_position] is above (or below) the level ground:
## round the runways, and off the ends of the main one.
func contains(world_position: Vector3) -> bool:
	return _distance_to(_ground_lines, world_position) <= LEVEL_REACH \
			or (not _track_lines.is_empty() and _distance_to(_track_lines, world_position) <= TRACK_REACH)


## True on a hard runway; everywhere else on the airfield is rough grass.
func is_on_runway(world_position: Vector3) -> bool:
	if distance_to_runways(world_position) <= RUNWAY_WIDTH * 0.5:
		return true
	# The perimeter track and the dispersal pans are hard standing too.
	if _track_lines.is_empty():
		return false
	if _distance_to(_track_lines, world_position) <= TRACK_WIDTH * 0.5:
		return true
	var local: Vector3 = to_local(world_position)
	for pan: Vector2 in _pans:
		if Vector2(local.x, local.z).distance_to(pan) <= PAN_RADIUS:
			return true
	return false


func _distance_to(lines: Array[PackedVector2Array], world_position: Vector3) -> float:
	var local: Vector3 = to_local(world_position)
	var place: Vector2 = Vector2(local.x, local.z)
	var nearest: float = INF
	for line: PackedVector2Array in lines:
		nearest = minf(nearest, place.distance_to(Geometry2D.get_closest_point_to_segment(place, line[0], line[1])))
	return nearest


## Unit vector along the main runway in the take-off direction.
func takeoff_direction() -> Vector3:
	return -global_transform.basis.z.normalized()


## Middle of the main runway, on the surface.
func runway_center() -> Vector3:
	return global_position


## The end planes start their take-off run from.
func runway_start() -> Vector3:
	return runway_center() - takeoff_direction() * RUNWAY_LENGTH * 0.5


## The end they should be off the ground before.
func runway_end() -> Vector3:
	return runway_center() + takeoff_direction() * RUNWAY_LENGTH * 0.5


## How far along the main runway [param world_position] is, in metres from
## the start end, and how far to the right of the centre line (x = right,
## y = along).
func runway_coordinates(world_position: Vector3) -> Vector2:
	var local: Vector3 = to_local(world_position)
	return Vector2(local.x, RUNWAY_LENGTH * 0.5 - local.z)


func parking_spot_count() -> int:
	return PARKING_SPOTS.size()


## Where a plane waits before take-off: on the surface (y is the ground, the
## plane adds its own wheel height), nose down the runway.
func parking_transform(spot: int) -> Transform3D:
	var place: Vector2 = PARKING_SPOTS[posmod(spot, PARKING_SPOTS.size())]
	var direction: Vector3 = takeoff_direction()
	var right: Vector3 = direction.cross(Vector3.UP).normalized()
	var origin: Vector3 = runway_start() + direction * place.y + right * place.x
	return Transform3D(Basis.looking_at(direction, Vector3.UP), origin)


# ---------------------------------------------------------------------------
# The station (open world)
# ---------------------------------------------------------------------------

## A point on this airfield's ground, from a place given as metres right of
## the main runway's centre line and metres along it from the start end.
func station_point(place: Vector2) -> Vector3:
	var spot: Vector3 = to_global(Vector3(place.x, 0.0, RUNWAY_LENGTH * 0.5 - place.y))
	return Vector3(spot.x, ground_y(spot), spot.z)


## Where the pilot's own aeroplane stands: on the apron, nose the way the
## runway runs.
func apron_transform() -> Transform3D:
	return Transform3D(Basis.looking_at(takeoff_direction(), Vector3.UP), station_point(APRON_STAND))


## Where the operations officer stands (inside the hut, behind the desk),
## and where the fitter stands.
func ops_desk() -> Vector3:
	return station_point(OPS_HUT + Vector2(0.0, -1.6))


func mechanic_spot() -> Vector3:
	return station_point(MECHANIC_SPOT)


## The way someone standing at the ops desk faces: out through the door.
func ops_facing() -> float:
	var direction: Vector3 = takeoff_direction()
	return atan2(-direction.x, -direction.z)


## Builds what a station has that the arena's bare airfield does not: an
## operations hut a pilot can walk into, and signs.
func build_station() -> void:
	var size: Vector3 = OPS_HUT_SIZE
	var wall: float = 0.25
	var door: float = 2.4
	var hut: StaticBody3D = StaticBody3D.new()
	hut.name = "OpsHut"
	hut.position = Vector3(OPS_HUT.x, -RUNWAY_LIFT, RUNWAY_LENGTH * 0.5 - OPS_HUT.y)
	hut.collision_layer = PlaneActor.COLLISION_LAYER_WORLD
	hut.collision_mask = 0
	add_child(hut)
	# Floor and roof, then three walls and a fourth with a doorway in it,
	# which faces down the runway (local -Z) toward the apron.
	_add_box(hut, "Floor", APRON_COLOR, Vector3(size.x, 0.12, size.z), Vector3(0.0, 0.06, 0.0))
	_add_box(hut, "Roof", HUT_ROOF_COLOR, Vector3(size.x + 1.0, 0.3, size.z + 1.0), Vector3(0.0, size.y + 0.15, 0.0), false)
	var side: float = (size.x - door) * 0.5
	var walls: Array[Array] = [
		[Vector3(size.x, size.y, wall), Vector3(0.0, size.y * 0.5, size.z * 0.5)],
		[Vector3(wall, size.y, size.z), Vector3(-size.x * 0.5, size.y * 0.5, 0.0)],
		[Vector3(wall, size.y, size.z), Vector3(size.x * 0.5, size.y * 0.5, 0.0)],
		[Vector3(side, size.y, wall), Vector3(-(door + side) * 0.5, size.y * 0.5, -size.z * 0.5)],
		[Vector3(side, size.y, wall), Vector3((door + side) * 0.5, size.y * 0.5, -size.z * 0.5)],
		[Vector3(door, size.y - 2.2, wall), Vector3(0.0, size.y - (size.y - 2.2) * 0.5, -size.z * 0.5)],
	]
	for index: int in range(walls.size()):
		var wall_size: Vector3 = walls[index][0]
		var wall_place: Vector3 = walls[index][1]
		_add_box(hut, "Wall%d" % index, HUT_COLOR, wall_size, wall_place, false)
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = wall_size
		var collider: CollisionShape3D = CollisionShape3D.new()
		collider.shape = shape
		collider.position = wall_place
		hut.add_child(collider)
	# A desk across the back of the room, with a map on it.
	_add_box(hut, "Desk", Color("6a4a2c"), Vector3(3.2, 0.85, 1.0), Vector3(0.0, 0.52, 0.6), false)
	_add_box(hut, "Map", Color("e8dfc4"), Vector3(1.6, 0.03, 0.7), Vector3(0.0, 0.96, 0.6))
	_add_sign(hut, "OPERATIONS", Vector3(0.0, size.y + 0.75, -size.z * 0.5 - 0.1), PI, 1.1)
	if site_name != "":
		_add_sign(hut, "RAF %s" % WorldBuilder.spoken(site_name).to_upper(), Vector3(0.0, size.y + 1.9, -size.z * 0.5 - 0.1), PI, 1.5)
	_build_station_detail()


## Everything else a fighter station had, in place of the arena's plain
## boxes: Bellman hangars, the watch office and its signals square, Nissen
## huts, blister hangars, fuel, water, Bofors pits, the windsock; the
## perimeter track with its dispersal pans and blast pens; and the edge
## lines and threshold markings on every runway.
func _build_station_detail() -> void:
	for plain: String in ["Hangar0", "Hangar1", "Tower"]:
		var old: Node = get_node_or_null(plain)
		if old != null:
			remove_child(old)
			old.free()
	var kit: BuildingKit = BuildingKit.new()
	var ground: float = -RUNWAY_LIFT
	# Toward the runway: the hangars on the right face -X, the tower on the left +X.
	for index: int in range(HANGAR_SPOTS.size()):
		kit.at(_station_local(HANGAR_SPOTS[index], ground), PI * 0.5)
		Structures.hangar(kit)
	kit.at(_station_local(TOWER_SPOT, ground), -PI * 0.5)
	Structures.watch_office(kit)
	kit.at(_station_local(SIGNALS_SPOT, ground), -PI * 0.5)
	Structures.signals_square(kit)
	kit.at(_station_local(WINDSOCK_SPOT, ground), 0.0)
	Structures.windsock(kit)
	for spot: Vector2 in HUT_SPOTS:
		kit.at(_station_local(spot, ground), -PI * 0.5)
		Structures.nissen_hut(kit)
	kit.at(_station_local(FUEL_SPOT, ground), 0.0)
	Structures.fuel_dump(kit)
	kit.at(_station_local(WATER_TOWER_SPOT, ground), 0.0)
	Structures.water_tower(kit)
	for spot: Vector2 in BLISTER_SPOTS:
		kit.at(_station_local(spot, ground), -PI * 0.5)
		Structures.blister_hangar(kit)
	for spot: Vector2 in BOFORS_SPOTS:
		kit.at(_station_local(spot, ground), 0.0)
		Structures.bofors_pit(kit)
	# The perimeter track: round the outside of the runways, with a link to
	# the apron and to each end of the main runway.
	kit.at(Vector3.ZERO, 0.0)
	var track_y: float = ground + 0.05
	var half: float = RUNWAY_LENGTH * 0.5
	for index: int in range(TRACK_CORNERS.size()):
		var a: Vector2 = TRACK_CORNERS[index]
		var b: Vector2 = TRACK_CORNERS[(index + 1) % TRACK_CORNERS.size()]
		_track_lines.append(PackedVector2Array([a, b]))
		kit.strip(Vector3(a.x, track_y, a.y), Vector3(b.x, track_y, b.y), TRACK_WIDTH, TRACK_COLOR)
	var apron_end: Vector2 = Vector2(131.0, half - 150.0)
	var links: Array[PackedVector2Array] = [PackedVector2Array([apron_end, Vector2(240.0, apron_end.y)]),
			PackedVector2Array([Vector2(0.0, half), TRACK_CORNERS[0]]), PackedVector2Array([Vector2(0.0, -half), TRACK_CORNERS[3]])]
	for link: PackedVector2Array in links:
		_track_lines.append(link)
		kit.strip(Vector3(link[0].x, track_y, link[0].y), Vector3(link[1].x, track_y, link[1].y), TRACK_WIDTH, TRACK_COLOR)
	for pan: Vector3 in PANS:
		var centre: Vector2 = Vector2(pan.x, pan.y)
		_pans.append(centre)
		var nearest: Vector2 = _nearest_on_track(centre)
		kit.at(Vector3.ZERO, 0.0)
		kit.strip(Vector3(nearest.x, track_y, nearest.y), Vector3(centre.x, track_y, centre.y), 10.0, TRACK_COLOR)
		kit.cylinder(PAN_RADIUS, PAN_RADIUS, 0.08, Vector3(centre.x, track_y - 0.03, centre.y), TRACK_COLOR, 20)
		if pan.z > 0.5:
			# Open toward the track.
			var out: Vector2 = (centre - nearest).normalized()
			kit.at(Vector3(centre.x, ground, centre.y) + Vector3(out.x, 0.0, out.y) * 4.0, atan2(out.x, out.y))
			Structures.blast_pen(kit)
	# Runway markings: an edge line down each side and the "piano keys" at
	# each threshold.
	kit.at(Vector3.ZERO, 0.0)
	for runway: PackedVector2Array in _runways:
		var start: Vector2 = runway[0]
		var finish: Vector2 = runway[1]
		var along: Vector2 = (finish - start).normalized()
		var across: Vector2 = Vector2(along.y, -along.x)
		var yaw: float = atan2(along.x, along.y)
		var length: float = start.distance_to(finish)
		for side: float in [-1.0, 1.0]:
			var edge: Vector2 = (start + finish) * 0.5 + across * side * (RUNWAY_WIDTH * 0.5 - 1.6)
			kit.box(Vector3(0.9, 0.05, length - 8.0), Vector3(edge.x, 0.045, edge.y), Structures.WHITE, false, Basis(Vector3.UP, yaw))
		for end: int in range(2):
			var tip: Vector2 = start if end == 0 else finish
			var inward: Vector2 = along if end == 0 else -along
			var middle: Vector2 = tip + inward * 38.0
			for key: int in range(6):
				for side: float in [-1.0, 1.0]:
					var spot: Vector2 = middle + across * side * (3.4 + float(key) * 3.15)
					kit.box(Vector3(1.8, 0.05, 30.0), Vector3(spot.x, 0.045, spot.y), Structures.WHITE, false, Basis(Vector3.UP, yaw))
	var detail: Node3D = kit.build("StationDetail", STATION_SIGHT, PlaneActor.COLLISION_LAYER_WORLD)
	add_child(detail)
	var sign_at: Vector3 = _station_local(HANGAR_SPOTS[0], ground)
	_add_sign(self, "WORKSHOP", sign_at + Vector3(-23.3, 10.0, 0.0), -PI * 0.5, 2.6)


## A station place (metres right of the centre line, metres along from the
## start end) in this node's own axes, at height [param y].
func _station_local(place: Vector2, y: float) -> Vector3:
	return Vector3(place.x, y, RUNWAY_LENGTH * 0.5 - place.y)


# ---------------------------------------------------------------------------
# Dispersal and taxiing (open world)
# ---------------------------------------------------------------------------

func pan_count() -> int:
	return _pans.size()


## Where an aeroplane stands on dispersal pan [param index]: in the middle
## of it, on the ground, nose toward the perimeter track.
func pan_transform(index: int) -> Transform3D:
	var centre: Vector2 = _pans[index]
	var toward: Vector2 = (_nearest_on_track(centre) - centre).normalized()
	var spot: Vector3 = to_global(Vector3(centre.x, 0.0, centre.y))
	var facing: Vector3 = global_transform.basis * Vector3(toward.x, 0.0, toward.y)
	return Transform3D(Basis.looking_at(facing.normalized(), Vector3.UP), Vector3(spot.x, ground_y(spot), spot.z))


## Where an aeroplane lines up to take off: on the centre line just inside
## the start end of the main runway, pointing down it.
func line_up_transform() -> Transform3D:
	return Transform3D(Basis.looking_at(takeoff_direction(), Vector3.UP), runway_start() + takeoff_direction() * 30.0)


## The way from [param from] (anywhere on the airfield, in the world) round
## the perimeter track to the start of the main runway, as points on the
## ground in the world.
func taxi_route_to_runway(from: Vector3) -> PackedVector3Array:
	var local: Vector3 = to_local(from)
	var start: Vector2 = Vector2(0.0, RUNWAY_LENGTH * 0.5 - 30.0)
	var route: PackedVector2Array = PackedVector2Array([Vector2(local.x, local.z)])
	route.append_array(_route_on_track(Vector2(local.x, local.z), TRACK_CORNERS[0]))
	route.append(Vector2(0.0, RUNWAY_LENGTH * 0.5))
	route.append(start)
	return _to_world(route)


## The way from an aeroplane that has landed and stopped at [param from] to
## dispersal pan [param pan]: off the runway across the grass to the nearest
## stretch of the perimeter track, as grass-field pilots did, and round it.
func taxi_route_to_pan(from: Vector3, pan: int) -> PackedVector3Array:
	var local: Vector3 = to_local(from)
	var here: Vector2 = Vector2(local.x, local.z)
	var route: PackedVector2Array = PackedVector2Array([here])
	var pan_spot: Vector2 = _pans[pan]
	route.append_array(_route_on_track(here, _nearest_on_track(pan_spot)))
	route.append(pan_spot)
	return _to_world(route)


## Points along the track from [param from] to [param to] (both on or near
## it), the shorter way round, ending at [param to]'s place on the track.
func _route_on_track(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a: Array = _track_projection(from)
	var b: Array = _track_projection(to)
	var a_point: Vector2 = a[0]
	var b_point: Vector2 = b[0]
	var a_segment: int = a[1]
	var b_segment: int = b[1]
	var count: int = TRACK_CORNERS.size()
	if a_segment == b_segment:
		return PackedVector2Array([a_point, b_point])
	var forward: PackedVector2Array = PackedVector2Array([a_point])
	var index: int = a_segment
	while index != b_segment:
		index = (index + 1) % count
		forward.append(TRACK_CORNERS[index])
	forward.append(b_point)
	var backward: PackedVector2Array = PackedVector2Array([a_point])
	index = a_segment
	while index != b_segment:
		backward.append(TRACK_CORNERS[index])
		index = (index - 1 + count) % count
	backward.append(TRACK_CORNERS[(b_segment + 1) % count])
	backward.append(b_point)
	return forward if _length(forward) <= _length(backward) else backward


## [point on the track nearest to spot, index of the stretch it is on].
func _track_projection(spot: Vector2) -> Array:
	var best: Vector2 = TRACK_CORNERS[0]
	var best_segment: int = 0
	for index: int in range(TRACK_CORNERS.size()):
		var a: Vector2 = TRACK_CORNERS[index]
		var b: Vector2 = TRACK_CORNERS[(index + 1) % TRACK_CORNERS.size()]
		var point: Vector2 = Geometry2D.get_closest_point_to_segment(spot, a, b)
		if point.distance_to(spot) < best.distance_to(spot):
			best = point
			best_segment = index
	return [best, best_segment]


static func _length(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for index: int in range(points.size() - 1):
		total += points[index].distance_to(points[index + 1])
	return total


func _to_world(points: PackedVector2Array) -> PackedVector3Array:
	var result: PackedVector3Array = PackedVector3Array()
	for point: Vector2 in points:
		var spot: Vector3 = to_global(Vector3(point.x, 0.0, point.y))
		if result.is_empty() or result[result.size() - 1].distance_to(spot) > 1.0:
			result.append(Vector3(spot.x, ground_y(spot), spot.z))
	return result


## The point on the perimeter track (corners only) nearest to [param spot].
func _nearest_on_track(spot: Vector2) -> Vector2:
	var best: Vector2 = TRACK_CORNERS[0]
	for index: int in range(TRACK_CORNERS.size()):
		var a: Vector2 = TRACK_CORNERS[index]
		var b: Vector2 = TRACK_CORNERS[(index + 1) % TRACK_CORNERS.size()]
		var point: Vector2 = Geometry2D.get_closest_point_to_segment(spot, a, b)
		if point.distance_to(spot) < best.distance_to(spot):
			best = point
	return best


func _add_sign(parent: Node3D, text: String, place: Vector3, turn: float, height: float) -> void:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.outline_size = 18
	label.modulate = Color("f4f1e4")
	label.outline_modulate = Color("1c2430")
	label.position = place
	label.rotation.y = turn
	label.double_sided = true
	parent.add_child(label)


# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------

## [param flat] is for paint and tarmac lying on the ground (no rim light).
func _add_box(parent: Node3D, box_name: String, color: Color, size: Vector3, center: Vector3, flat: bool = true) -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = box_name
	instance.mesh = _box
	instance.material_override = ToonMaterials.toon(color, 0.0, 0.0, 0.0) if flat else ToonMaterials.toon(color, 0.0, 0.2)
	instance.scale = size
	instance.position = center
	parent.add_child(instance)


## Hangars in the team colour and a control tower by the start end of the
## main runway, well clear of it, with an apron in front of the hangars.
func _build_buildings() -> void:
	var start_z: float = RUNWAY_LENGTH * 0.5
	_add_box(self, "Apron", APRON_COLOR, Vector3(70.0, 0.3, 150.0), Vector3(96.0, -0.1, start_z - 150.0))
	for index: int in range(2):
		_add_building("Hangar%d" % index, Teams.color_of(team), Vector3(34.0, 17.0, 44.0), Vector3(118.0, 0.0, start_z - 110.0 - float(index) * 78.0))
	_add_building("Tower", STEEL_COLOR, Vector3(13.0, 30.0, 13.0), Vector3(-104.0, 0.0, start_z - 190.0))
	var tower: Node3D = get_node("Tower") as Node3D
	_add_box(tower, "Cab", Teams.color_of(team), Vector3(18.0, 7.0, 18.0), Vector3(0.0, 33.0, 0.0), false)


func _add_building(building_name: String, color: Color, size: Vector3, base: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = building_name
	body.position = base
	body.collision_layer = PlaneActor.COLLISION_LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	_add_box(body, "Walls", color, size, Vector3(0.0, size.y * 0.5, 0.0), false)
	_add_box(body, "Roof", color.darkened(0.3), Vector3(size.x + 2.0, 1.6, size.z + 2.0), Vector3(0.0, size.y + 0.8, 0.0), false)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.shape = shape
	collider.position.y = size.y * 0.5
	body.add_child(collider)
