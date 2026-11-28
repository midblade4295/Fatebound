class_name Crowd
extends Node3D
## The people of the world, wherever the pilot is near enough to see them.
##
## At a station: fitters at work on the aircraft standing on the pans (one
## at the engine, one at a wing), a bowser and its driver; airmen walking
## between the huts, the watch office, the hangars and the apron; pilots at
## readiness outside the huts. In a town or a village: people walking up and
## down its streets. On a farm: a hand going between the barn, the oast and
## the house.
##
## A place is peopled when the pilot comes within PEOPLE_WITHIN of it and
## emptied again when they are further than PEOPLE_UNTIL away, so the cost
## is only ever where somebody might see it.

const PEOPLE_WITHIN: float = 1800.0
const PEOPLE_UNTIL: float = 2600.0
const CHECK_EVERY: float = 1.0
const TOWN_WALKERS: int = 12
const VILLAGE_WALKERS: int = 5
const STATION_WALKERS: int = 6
const PILOTS_AT_READINESS: int = 3
const COATS: Array[Color] = [Color("6b4a3a"), Color("3f5470"), Color("7a6a4a"), Color("5a3f5f"), Color("4a5a3a"), Color("8a5a3a"), Color("2f3a4a")]
const BOWSER: Color = Color("4f5a3c")

var world: WorldBuilder
var traffic: TrafficDirector
## Where the pilot is (a Callable returning a Vector3).
var pilot_position: Callable

## People by the place they belong to.
var _peopled: Dictionary[String, Array] = {}
var _check: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	if traffic != null:
		traffic.props_changed.connect(_on_props_changed)


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_EVERY
	var here: Vector3 = pilot_position.call()
	for field: Airfield in world.airfields:
		_consider("station:" + field.site_name, field.global_position, here, _people_station.bind(field))
		_consider("crew:" + field.site_name, field.global_position, here, _people_crew.bind(field))
	for town: WorldBuilder.Site in world.towns:
		_consider("town:" + town.name, town.position, here, _people_streets.bind(town.name, town.position, TOWN_WALKERS))
	for village: Dictionary in world.village_sites:
		var place: Vector3 = village["position"]
		var village_name: String = str(village["name"])
		_consider("village:" + village_name, place, here, _people_streets.bind(village_name, place, VILLAGE_WALKERS))
	for farm: WorldBuilder.Site in world.farms:
		_consider("farm:" + farm.name, farm.position, here, _people_farm.bind(farm))


## How many people there are about now (for the tests).
func count() -> int:
	var total: int = 0
	for group: Array in _peopled.values():
		total += group.size()
	return total


## The people at the station called [param site], if it is peopled: those
## about the station and the ground crew at the aircraft.
func at_station(site: String) -> Array:
	var about: Array = _peopled.get("station:" + site, [])
	var crew: Array = _peopled.get("crew:" + site, [])
	return about + crew


func _consider(key: String, place: Vector3, here: Vector3, populate: Callable) -> void:
	var away: float = Vector2(place.x - here.x, place.z - here.z).length()
	if away < PEOPLE_WITHIN and not _peopled.has(key):
		_rng.seed = hash(key)
		var group: Array = []
		populate.call(group)
		for person: Node3D in group:
			add_child(person)
		_peopled[key] = group
	elif away > PEOPLE_UNTIL and _peopled.has(key):
		_clear(key)


func _clear(key: String) -> void:
	for person: Variant in _peopled[key]:
		var node: Node = person
		if is_instance_valid(node):
			node.queue_free()
	_peopled.erase(key)


## An aircraft has left a pan or come to one: its ground crew go to where
## the aircraft now are. (Everybody else carries on.)
func _on_props_changed(field: Airfield) -> void:
	var key: String = "crew:" + field.site_name
	if _peopled.has(key):
		_clear(key)
		_check = 0.0


# ---------------------------------------------------------------------------

func _people_crew(group: Array, field: Airfield) -> void:
	var height: Callable = func(spot: Vector3) -> float: return field.ground_y(spot)
	if traffic == null:
		return
	# At work on the parked aircraft: one at the engine, one at a wing root
	# (on the far side), and now and then the bowser and its driver.
	for parked: Array in traffic.parked_at(field):
		var place: Transform3D = parked[0]
		var flat: Basis = Basis(Vector3.UP, place.basis.get_euler().y)
		var engine_side: Vector3 = place.origin + flat * Vector3(0.9, 0.0, -3.2)
		var fitter: Walker = Walker.make(Figure.mechanic(), height, PackedVector3Array([engine_side]), true, _rng.randi())
		fitter.rotation.y = flat.get_euler().y + PI * 0.6
		group.append(fitter)
		var rigger: Walker = Walker.make(Figure.mechanic(), height, PackedVector3Array([place.origin + flat * Vector3(-3.4, 0.0, 0.4)]), true, _rng.randi())
		rigger.rotation.y = flat.get_euler().y - PI * 0.5
		group.append(rigger)
		if _rng.randf() < 0.4:
			var kit: BuildingKit = BuildingKit.new()
			var bowser_at: Vector3 = place.origin + flat * Vector3(6.5, 0.0, -2.0)
			bowser_at.y = field.ground_y(bowser_at)
			kit.at(bowser_at, flat.get_euler().y + 0.3)
			kit.box(Vector3(2.4, 2.2, 6.4), Vector3(0.0, 1.6, 0.8), BOWSER)
			kit.box(Vector3(2.4, 2.0, 2.0), Vector3(0.0, 1.5, -3.2), BOWSER.darkened(0.15))
			kit.box(Vector3(2.0, 0.8, 0.1), Vector3(0.0, 2.0, -4.25), Structures.GLASS)
			for wheel: Vector2 in [Vector2(-1.2, -3.0), Vector2(1.2, -3.0), Vector2(-1.2, 2.4), Vector2(1.2, 2.4)]:
				kit.cylinder(0.5, 0.5, 0.35, Vector3(wheel.x, 0.5, wheel.y), Structures.STEEL, 10, false, Basis(Vector3.BACK, PI * 0.5))
			kit.cylinder(0.08, 0.08, 4.0, Vector3(-1.2, 1.0, 0.0), Color("1a1a1a"), 6, false, Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, 0.4))
			group.append(kit.build("Bowser", 3000.0))
			var driver: Walker = Walker.make(Figure.mechanic(), height, PackedVector3Array([bowser_at + flat * Vector3(-1.8, 0.0, -1.0)]), false, _rng.randi())
			group.append(driver)


func _people_station(group: Array, field: Airfield) -> void:
	var height: Callable = func(spot: Vector3) -> float: return field.ground_y(spot)
	# Airmen about the station.
	var points: PackedVector3Array = PackedVector3Array()
	for spot: Vector2 in [Airfield.TOWER_SPOT + Vector2(14.0, 0.0), Airfield.HUT_SPOTS[0] + Vector2(10.0, 0.0), Airfield.HANGAR_SPOTS[0] + Vector2(-28.0, 0.0),
			Airfield.HANGAR_SPOTS[1] + Vector2(-28.0, 0.0), Airfield.OPS_HUT + Vector2(0.0, -8.0), Airfield.APRON_STAND + Vector2(-10.0, 0.0),
			Airfield.FUEL_SPOT + Vector2(12.0, 0.0), Airfield.WATER_TOWER_SPOT + Vector2(8.0, 0.0)]:
		points.append(field.station_point(spot))
	for index: int in range(STATION_WALKERS):
		var route: PackedVector3Array = PackedVector3Array()
		for _stop: int in range(3):
			route.append(points[_rng.randi_range(0, points.size() - 1)])
		var airman: Figure = Figure.make(Color("4c5f85"), Color("4c5f85"), Figure.Hat.NONE if index % 2 == 0 else Figure.Hat.PEAKED_CAP, Color("3d4d70"))
		group.append(Walker.make(airman, height, route, false, _rng.randi()))
	# Pilots at readiness, in their flying kit, by the huts.
	for index: int in range(PILOTS_AT_READINESS):
		var spot: Vector3 = field.station_point(Airfield.HUT_SPOTS[1] + Vector2(9.0 + float(index) * 1.4, float(index % 2) * 1.6))
		var waiting: Walker = Walker.make(Figure.pilot(), height, PackedVector3Array([spot]), false, _rng.randi())
		waiting.rotation.y = field.ops_facing() + PI * 0.5 + _rng.randf_range(-0.8, 0.8)
		group.append(waiting)


func _people_streets(group: Array, site_name: String, centre: Vector3, walkers: int) -> void:
	var streets: Array[PackedVector3Array] = world.streets_of(site_name)
	if streets.is_empty():
		return
	var map: GroundMap = world.ground_map
	var height: Callable = func(spot: Vector3) -> float: return map.height(spot.x, spot.z)
	for index: int in range(walkers):
		var street: PackedVector3Array = streets[_rng.randi_range(0, streets.size() - 1)]
		var along: Vector3 = (street[1] - street[0])
		var side: Vector3 = Vector3(along.z, 0.0, -along.x).normalized() * (4.2 if _rng.randf() < 0.5 else -4.2)
		var a: Vector3 = street[0].lerp(street[1], _rng.randf_range(0.1, 0.45)) + side
		var b: Vector3 = street[0].lerp(street[1], _rng.randf_range(0.55, 0.9)) + side
		if Vector2(a.x - centre.x, a.z - centre.z).length() > 900.0:
			continue
		var coat: Color = COATS[_rng.randi_range(0, COATS.size() - 1)]
		var who: Figure = Figure.villager(coat) if _rng.randf() < 0.7 else Figure.make(coat, Color("3a3a3a"), Figure.Hat.NONE, coat)
		group.append(Walker.make(who, height, PackedVector3Array([a, b]), false, _rng.randi()))


func _people_farm(group: Array, farm: WorldBuilder.Site) -> void:
	var map: GroundMap = world.ground_map
	var height: Callable = func(spot: Vector3) -> float: return map.height(spot.x, spot.z)
	var route: PackedVector3Array = PackedVector3Array([farm.position + Vector3(4.0, 0.0, -4.0), farm.position + Vector3(14.0, 0.0, 6.0),
			farm.position + Vector3(-12.0, 0.0, 10.0)])
	group.append(Walker.make(Figure.villager(Color("6a5a3a")), height, route, false, _rng.randi()))
