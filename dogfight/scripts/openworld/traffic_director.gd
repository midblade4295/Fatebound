class_name TrafficDirector
extends Node
## The rest of the squadron, going about the day.
##
## Every station has aircraft standing on its dispersal pans. Every minute
## or so one of them is taken off its pan and flown (TrafficPilot): a
## circuit and back, a ferry flight to another station, or a patrol out
## over the coast and home. When it lands and taxis in it stands on a pan
## there. Stations near the pilot are busier than far ones, so there is
## always something to see; and a couple of flights are already in the air
## when the day starts.
##
## Aircraft standing on pans are props: just the model, posed on its wheels,
## engine stopped. Only aircraft that are moving are real aeroplanes.

signal props_changed(field: Airfield)

## Most real aeroplanes flying or taxiing at once, how often a departure is
## considered (s), how many pans of each station start with an aircraft on
## them, and the types parked about the place.
const MOST_LIVE: int = 4
const DEPARTURE_EVERY: Vector2 = Vector2(45.0, 90.0)
const PARKED_PER_STATION: int = 4
const TYPES: Array[StringName] = [&"hurricane", &"hurricane", &"spitfire"]
## Stations within this distance of the pilot are the ones that send flights
## off (the nearest most often).
const BUSY_WITHIN: float = 30000.0
## Props are drawn out to this far.
const PROP_SIGHT: float = 4500.0
const CALLSIGNS: Array[String] = ["Red Two", "Red Three", "Yellow One", "Yellow Two", "Blue One", "Blue Three", "Green Two",
		"Green Four", "Black One", "White Two"]

var manager: WorldManager
var world: WorldBuilder
## False: aircraft stand on the pans but none take off by themselves.
var flying: bool = true
## A Callable returning where the pilot is now (on foot or in the air).
var pilot_position: Callable

## Props by "<site>:<pan>": [Node3D, PlaneData].
var props: Dictionary[String, Array] = {}
var _reserved: Dictionary[String, bool] = {}
var _live: Array[PilotSlot] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_departure: float = 6.0
var _callsign: int = 0


func _ready() -> void:
	_rng.seed = 1940 + GameSession.match_seed
	for field: Airfield in world.airfields:
		var pans: Array[int] = []
		for index: int in range(field.pan_count()):
			pans.append(index)
		for _parked: int in range(mini(PARKED_PER_STATION, pans.size())):
			var pick: int = pans.pop_at(_rng.randi_range(0, pans.size() - 1))
			_park_prop(field, pick, GameCatalog.find_plane(TYPES[_rng.randi_range(0, TYPES.size() - 1)]))
	if flying:
		_start_airborne.call_deferred()


func _physics_process(delta: float) -> void:
	if not flying:
		return
	_next_departure -= delta
	for slot: PilotSlot in _live.duplicate():
		if slot.plane == null or not is_instance_valid(slot.plane) or not slot.plane.alive:
			_lost(slot)
	if _next_departure <= 0.0:
		_next_departure = _rng.randf_range(DEPARTURE_EVERY.x, DEPARTURE_EVERY.y)
		if _live.size() < MOST_LIVE:
			depart()


## How many aeroplanes the squadron has in the air or taxiing now.
func live_count() -> int:
	return _live.size()


func live_slots() -> Array[PilotSlot]:
	return _live


## Sends one aircraft off from a station near the pilot. Returns its seat,
## or null if there was nothing to send.
func depart(from: Airfield = null) -> PilotSlot:
	var field: Airfield = from if from != null else _busy_station()
	if field == null:
		return null
	var parked: Array[int] = _parked_pans(field)
	if parked.is_empty():
		return null
	var pan: int = parked[_rng.randi_range(0, parked.size() - 1)]
	var key: String = _key(field, pan)
	var data: PlaneData = props[key][1]
	# Where to: round the circuit, to another station, or a patrol.
	var roll: float = _rng.randf()
	var destination: Airfield = field
	var route: Array[Vector3] = []
	var away: Vector3 = field.takeoff_direction()
	var left: Vector3 = -away.cross(Vector3.UP)
	if roll < 0.35:
		route.append(field.runway_center() + away * 3000.0 + left * 2000.0 + Vector3.UP * 450.0)
		route.append(field.runway_center() - away * 2500.0 + left * 3500.0 + Vector3.UP * 500.0)
	elif roll < 0.75:
		destination = _other_station(field)
		var middle: Vector3 = (field.runway_center() + destination.runway_center()) * 0.5
		route.append(Vector3(middle.x, maxf(field.surface_y(), destination.surface_y()) + 900.0, middle.z))
	else:
		var mark: WorldBuilder.Site = world.landmarks[_rng.randi_range(0, world.landmarks.size() - 1)]
		route.append(Vector3(mark.position.x, mark.position.y + 1200.0, mark.position.z))
		route.append(field.runway_center() + away * 4000.0 + Vector3.UP * 900.0)
	var landing_pan: int = pan if destination == field else _free_pan(destination)
	if landing_pan < 0:
		destination = field
		landing_pan = pan
	_remove_prop(field, pan)
	_reserved[_key(destination, landing_pan)] = true
	var slot: PilotSlot = manager.add_traffic(data, _next_callsign(), field, pan, destination, landing_pan, route)
	var pilot: TrafficPilot = slot.controller as TrafficPilot
	pilot.parked.connect(_on_parked.bind(slot))
	_live.append(slot)
	return slot


## A flight already on its way when the day starts, so the sky is not empty:
## two ferry flights crossing near the pilot.
func _start_airborne() -> void:
	var here: Vector3 = pilot_position.call()
	for index: int in range(2):
		var from: Airfield = world.airfields[_rng.randi_range(0, world.airfields.size() - 1)]
		var to: Airfield = _other_station(from)
		var landing_pan: int = _free_pan(to)
		if landing_pan < 0:
			continue
		var start: Vector3 = here + Vector3(_rng.randf_range(-6000.0, 6000.0), 0.0, _rng.randf_range(-6000.0, 6000.0))
		start.y = world.ground_map.height(start.x, start.z) + 700.0 + 200.0 * float(index)
		var heading: Vector3 = to.runway_center() - start
		heading.y = 0.0
		_reserved[_key(to, landing_pan)] = true
		var data: PlaneData = GameCatalog.find_plane(TYPES[_rng.randi_range(0, TYPES.size() - 1)])
		var slot: PilotSlot = manager.add_traffic_in_air(data, _next_callsign(), Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), start), to, landing_pan)
		(slot.controller as TrafficPilot).parked.connect(_on_parked.bind(slot))
		_live.append(slot)


func _on_parked(_pilot: TrafficPilot, field: Airfield, pan: int, slot: PilotSlot) -> void:
	var data: PlaneData = slot.plane_data
	_live.erase(slot)
	_reserved.erase(_key(field, pan))
	manager.remove_plane(slot)
	_park_prop(field, pan, data)


## Shot down, crashed, or taken off the map: its pan is free again.
func _lost(slot: PilotSlot) -> void:
	_live.erase(slot)
	var pilot: TrafficPilot = slot.controller as TrafficPilot
	if pilot != null and is_instance_valid(pilot):
		_reserved.erase(_key(pilot.destination, pilot.destination_pan))
	# The wreck stays a while; the seat goes when it does.
	get_tree().create_timer(20.0).timeout.connect(manager.remove_plane.bind(slot))


# ---------------------------------------------------------------------------
# Props
# ---------------------------------------------------------------------------

## An aircraft standing on a pan: the model only, on its wheels, engine off.
func _park_prop(field: Airfield, pan: int, data: PlaneData) -> void:
	var visual: PlaneVisual = PlaneVisual.new()
	visual.name = "Parked_%s_%d" % [field.site_name, pan]
	add_child(visual)
	visual.build(data, Teams.Id.TEAM_BLUE, GameCatalog.stock_fittings())
	visual.set_gear(1.0)
	visual.set_propeller(0.0, true)
	var stand: Vector2 = standing_pose(visual)
	var place: Transform3D = field.pan_transform(pan)
	visual.global_transform = Transform3D(place.basis * Basis(Vector3.RIGHT, stand.x), place.origin + Vector3.UP * stand.y)
	for piece: Node in visual.find_children("*", "GeometryInstance3D", true, false):
		var shape: GeometryInstance3D = piece as GeometryInstance3D
		shape.visibility_range_end = PROP_SIGHT
	props[_key(field, pan)] = [visual, data]
	props_changed.emit(field)


func _remove_prop(field: Airfield, pan: int) -> void:
	var key: String = _key(field, pan)
	if not props.has(key):
		return
	var visual: Node3D = props[key][0]
	visual.queue_free()
	props.erase(key)
	props_changed.emit(field)


## How a model stands on its wheels: x = nose-up angle, y = height of its
## origin over the ground.
static func standing_pose(visual: PlaneVisual) -> Vector2:
	var contacts: Array[Vector3] = visual.undercarriage_contacts()
	if contacts.size() < 2:
		return Vector2(deg_to_rad(11.0), 1.8)
	var main: Vector3 = contacts[0]
	var tail: Vector3 = contacts[1]
	var line: Vector2 = Vector2(tail.z - main.z, tail.y - main.y)
	return Vector2(atan2(line.y, line.x), absf(main.z * tail.y - main.y * tail.z) / maxf(line.length(), 0.01))


## The parked aircraft at [param field]: [Transform3D of each, its pan].
func parked_at(field: Airfield) -> Array[Array]:
	var found: Array[Array] = []
	for pan: int in _parked_pans(field):
		var visual: Node3D = props[_key(field, pan)][0]
		found.append([visual.global_transform, pan])
	return found


# ---------------------------------------------------------------------------

func _busy_station() -> Airfield:
	var here: Vector3 = pilot_position.call()
	var choices: Array[Airfield] = []
	for field: Airfield in world.airfields:
		var away: float = Vector2(field.global_position.x - here.x, field.global_position.z - here.z).length()
		if away > BUSY_WITHIN or _parked_pans(field).is_empty():
			continue
		# The nearer, the more chances it gets.
		for _chance: int in range(1 + roundi(3.0 * (1.0 - away / BUSY_WITHIN))):
			choices.append(field)
	return choices[_rng.randi_range(0, choices.size() - 1)] if not choices.is_empty() else null


func _other_station(field: Airfield) -> Airfield:
	var others: Array[Airfield] = []
	for other: Airfield in world.airfields:
		if other != field:
			others.append(other)
	return others[_rng.randi_range(0, others.size() - 1)]


func _parked_pans(field: Airfield) -> Array[int]:
	var pans: Array[int] = []
	for index: int in range(field.pan_count()):
		if props.has(_key(field, index)):
			pans.append(index)
	return pans


func _free_pan(field: Airfield) -> int:
	var free: Array[int] = []
	for index: int in range(field.pan_count()):
		var key: String = _key(field, index)
		if not props.has(key) and not _reserved.has(key):
			free.append(index)
	return free[_rng.randi_range(0, free.size() - 1)] if not free.is_empty() else -1


func _key(field: Airfield, pan: int) -> String:
	return "%s:%d" % [field.site_name, pan]


func _next_callsign() -> String:
	_callsign += 1
	return CALLSIGNS[_callsign % CALLSIGNS.size()]
