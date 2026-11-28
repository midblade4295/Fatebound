class_name EventDirector
extends Node
## Things that happen. Every few minutes, somewhere within reach of the
## pilot, the war turns up:
##   dogfight  a section of ours has been jumped by 109s. Sometimes they call
##             for help on the radio; sometimes it just happens, and the
##             pilot may see it or not.
##   raider    the Observer Corps report a lone Heinkel crossing the coast
##             for a town or a station.
##   mayday    one of ours is hit and trying to get home with two 109s after
##             him.
## A call can be answered or ignored; it goes away by itself if nobody
## answers. Answer it and a marker shows where to go, and if it comes out
## right the station pays for it. Whatever happens, it plays out among the
## aeroplanes taking part, whether the pilot is there or not. When it is
## over, and nobody is near enough to see, they are taken away again.

signal called(happening: Happening)
signal resolved(happening: Happening, success: bool, reward: int)


## One thing happening: what kind, where, who calls and what they say,
## whether the pilot answered, how long it has been going, whether it is
## over, the aeroplanes on each side, and (a raider) what it is going for.
class Happening:
	var kind: String = ""
	var place: Vector3 = Vector3.ZERO
	var title: String = ""
	var text: String = ""
	var near: String = ""
	var calls: bool = true
	var answered: bool = false
	var age: float = 0.0
	var done: bool = false
	var friends: Array[PilotSlot] = []
	var enemies: Array[PilotSlot] = []
	var target: Vector3 = Vector3.ZERO
	var target_name: String = ""

const FIRST_AFTER: float = 75.0
const EVERY: Vector2 = Vector2(150.0, 300.0)
## Where things happen: this far from the pilot (m), at this height over
## the ground.
const DISTANCE: Vector2 = Vector2(5000.0, 11000.0)
const HEIGHT: Vector2 = Vector2(1200.0, 2600.0)
## A call nobody answers is withdrawn after this long (s); an event lasts at
## most this long; and what it brought is cleared away once it is over and
## nobody is within this distance of it.
const ANSWER_WITHIN: float = 25.0
const LASTS: float = 420.0
const CLEAR_BEYOND: float = 6000.0
const REWARDS: Dictionary[String, int] = {"dogfight": 250, "raider": 300, "mayday": 350}
## The share of fights that nobody calls in.
const UNCALLED_SHARE: float = 0.35
const KINDS: Array[String] = ["dogfight", "dogfight", "raider", "mayday"]

var manager: WorldManager
var world: WorldBuilder
var pilot_position: Callable

## The event under way, or null.
var current: Happening = null
var _next: float = FIRST_AFTER
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1066 + GameSession.match_seed


func _physics_process(delta: float) -> void:
	if current == null:
		_next -= delta
		if _next <= 0.0:
			_next = _rng.randf_range(EVERY.x, EVERY.y)
			start(KINDS[_rng.randi_range(0, KINDS.size() - 1)])
		return
	current.age += delta
	_check_outcome()


## Puts off the next event by itself for [param seconds] (tests, cutscenes).
func postpone(seconds: float) -> void:
	_next = seconds


## Starts an event of [param kind] now. Returns it.
func start(kind: String) -> Happening:
	if current != null:
		return current
	var here: Vector3 = pilot_position.call()
	var place: Vector3 = _somewhere_near(here)
	var near: String = nearest_place_name(place)
	var event: Happening = Happening.new()
	event.kind = kind
	event.place = place
	event.near = near
	var fighter: PlaneData = GameCatalog.find_plane(&"bf109")
	var ours: PlaneData = GameCatalog.find_plane(&"hurricane")
	match kind:
		"dogfight":
			event.calls = _rng.randf() > UNCALLED_SHARE
			event.title = "Blue Section"
			event.text = "Blue Leader to any station: we've been jumped by 109s over %s. Could use a hand!" % near
			for index: int in range(2):
				event.friends.append(manager.add_fighter(ours, Teams.Id.TEAM_BLUE, "Blue %d" % (index + 1),
						Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), place + Vector3(0.0, 0.0, float(index) * 120.0)), 0.5))
			for index: int in range(_rng.randi_range(2, 3)):
				event.enemies.append(manager.add_fighter(fighter, Teams.Id.TEAM_RED, "109 %d" % (index + 1),
						Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), place + Vector3(900.0, 250.0, float(index) * 150.0)), 0.45))
		"raider":
			var target: Dictionary = _target_for_raider(here)
			event.title = "Observer Corps"
			var goal: Vector3 = target["position"]
			event.target = goal
			event.target_name = str(target["name"])
			var coast: float = world.ground_map.coast_x(place.z)
			var start_at: Vector3 = Vector3(coast + 4000.0, world.ground_map.height(place.x, place.z) + 1800.0, place.z)
			event.text = "Observer Corps to all stations: a single Heinkel crossing the coast near %s at 6,000 feet, heading for %s. Any aircraft able to intercept?" % [nearest_place_name(Vector3(coast, 0.0, place.z)), target["name"]]
			var route: Array[Vector3] = [Vector3(goal.x, start_at.y, goal.z), Vector3(goal.x - 30000.0, start_at.y, goal.z)]
			var heading: Vector3 = (goal - start_at) * Vector3(1.0, 0.0, 1.0)
			var bomber: PilotSlot = manager.add_bomber(GameCatalog.find_plane(&"he111"), Teams.Id.TEAM_RED, "Raider", Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), start_at), route)
			(bomber.controller as BomberController).arrived.connect(func(_plane: PlaneActor) -> void: _raider_arrived())
			event.enemies.append(bomber)
			event.place = start_at
		"mayday":
			event.title = "Red Three"
			event.text = "Mayday, mayday, Red Three. Engine's hit and there are two 109s on my tail over %s. Heading for home!" % near
			var home: Airfield = _nearest_station(place)
			var toward: Vector3 = (home.runway_center() - place) * Vector3(1.0, 0.0, 1.0)
			var hurt: PilotSlot = manager.add_fighter(ours, Teams.Id.TEAM_BLUE, "Red Three", Transform3D(Basis.looking_at(toward.normalized(), Vector3.UP), place), 0.4)
			hurt.plane._spawn_shield = 0.0
			hurt.plane.apply_damage(hurt.plane.stats.max_hp * PlaneActor.PART_STRENGTH[PlaneActor.Part.ENGINE] * 0.55, null, PlaneActor.Part.ENGINE)
			event.friends.append(hurt)
			for index: int in range(2):
				event.enemies.append(manager.add_fighter(fighter, Teams.Id.TEAM_RED, "109 %d" % (index + 1),
						Transform3D(Basis.looking_at(toward.normalized(), Vector3.UP), place - toward.normalized() * (700.0 + 150.0 * float(index)) + Vector3.UP * 120.0), 0.45))
	current = event
	if event.calls:
		called.emit(event)
	return event


## The pilot answers the call: a marker shows the way.
func answer() -> void:
	if current != null and not current.done:
		current.answered = true


## Where the event is happening now, for the marker: {position, label}, or
## empty if there is no answered event.
func waypoint() -> Dictionary:
	if current == null or not current.answered or current.done:
		return {}
	for enemy: PilotSlot in current.enemies:
		if not enemy.out and is_instance_valid(enemy.plane):
			return {"position": enemy.plane.global_position, "label": current.title}
	return {}


## The name of the town, village, station or landmark nearest to [param place].
func nearest_place_name(place: Vector3) -> String:
	var best: String = "the coast"
	var best_distance: float = INF
	for town: WorldBuilder.Site in world.towns:
		var away: float = Vector2(town.position.x - place.x, town.position.z - place.z).length()
		if away < best_distance:
			best_distance = away
			best = town.name
	for village: Dictionary in world.village_sites:
		var spot: Vector3 = village["position"]
		var away: float = Vector2(spot.x - place.x, spot.z - place.z).length()
		if away < best_distance:
			best_distance = away
			best = str(village["name"])
	for field: Airfield in world.airfields:
		var away: float = Vector2(field.global_position.x - place.x, field.global_position.z - place.z).length()
		if away < best_distance:
			best_distance = away
			best = WorldBuilder.spoken(field.site_name)
	for mark: WorldBuilder.Site in world.landmarks:
		var away: float = Vector2(mark.position.x - place.x, mark.position.z - place.z).length()
		if away < best_distance:
			best_distance = away
			best = mark.name
	return best


# ---------------------------------------------------------------------------

func _check_outcome() -> void:
	var event: Happening = current
	if not event.done:
		var enemies_left: int = _left(event.enemies)
		var friends_left: int = _left(event.friends)
		if not event.answered and event.calls and event.age > ANSWER_WITHIN:
			event.calls = false  # Withdrawn: it plays out without the pilot.
		if enemies_left == 0 and (event.kind != "mayday" or friends_left > 0):
			_finish(true)
		elif (event.kind == "mayday" or event.kind == "dogfight") and friends_left == 0:
			_finish(false)
		elif event.age > LASTS:
			_finish(false)
		return
	# Over: clear away what it brought once nobody can see it go.
	var here: Vector3 = pilot_position.call()
	var anyone_near: bool = false
	for seat: PilotSlot in event.friends + event.enemies:
		if is_instance_valid(seat.plane) and seat.plane.global_position.distance_to(here) < CLEAR_BEYOND:
			anyone_near = true
	if not anyone_near or event.age > LASTS + 180.0:
		for seat: PilotSlot in event.friends + event.enemies:
			manager.remove_plane(seat)
		current = null


func _finish(success: bool) -> void:
	var event: Happening = current
	event.done = true
	var reward: int = 0
	if success and event.answered:
		reward = REWARDS.get(event.kind, 200)
		Profile.add_gold(reward)
	resolved.emit(event, success, reward)
	# The surviving 109s turn for home and stop fighting.
	for enemy: PilotSlot in event.enemies:
		if not enemy.out and enemy.controller is SquadAIController:
			(enemy.controller as SquadAIController).set_physics_process(false)
			enemy.plane.input.clear()


func _raider_arrived() -> void:
	if current == null or current.done:
		return
	current.text = "Bombs have fallen on %s." % current.target_name
	_finish(false)


func _left(group: Array[PilotSlot]) -> int:
	var left: int = 0
	for seat: PilotSlot in group:
		if not seat.out and is_instance_valid(seat.plane) and seat.plane.alive:
			left += 1
	return left


func _somewhere_near(here: Vector3) -> Vector3:
	var map: GroundMap = world.ground_map
	for _try: int in range(30):
		var angle: float = _rng.randf_range(0.0, TAU)
		var spot: Vector3 = here + Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(DISTANCE.x, DISTANCE.y)
		if spot.x > map.west_edge() + 3000.0 and absf(spot.z) < 36000.0:
			spot.y = map.height(spot.x, spot.z) + _rng.randf_range(HEIGHT.x, HEIGHT.y)
			return spot
	return here + Vector3(0.0, 1500.0, 0.0)


func _target_for_raider(here: Vector3) -> Dictionary:
	var choices: Array[Dictionary] = []
	for town: WorldBuilder.Site in world.towns:
		if Vector2(town.position.x - here.x, town.position.z - here.z).length() < 30000.0:
			choices.append({"name": town.name, "position": town.position})
	for field: Airfield in world.airfields:
		if Vector2(field.global_position.x - here.x, field.global_position.z - here.z).length() < 30000.0:
			choices.append({"name": "RAF " + WorldBuilder.spoken(field.site_name), "position": field.runway_center()})
	if choices.is_empty():
		var field: Airfield = _nearest_station(here)
		return {"name": "RAF " + WorldBuilder.spoken(field.site_name), "position": field.runway_center()}
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _nearest_station(place: Vector3) -> Airfield:
	var best: Airfield = world.airfields[0]
	for field: Airfield in world.airfields:
		if field.global_position.distance_to(place) < best.global_position.distance_to(place):
			best = field
	return best
