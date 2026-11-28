class_name WorldManager
extends MatchManager5v5
## Who is flying what in the open world.
##
## The world has no battle to start and none to finish. There is the player,
## whose plane stands on the airfield they are based at, and whoever a
## mission brings: raiders, bombers, the rest of the squadron. This is the
## arena's match manager with the match taken out: it keeps the roster, the
## planes, the kill credit and the bills (repairs, fuel, the tow home), and
## drops the countdown, the sides' scores and the end.

## The airfield a new game starts at.
const FIRST_BASE: String = "Hawkinge"

## The whole map counts as the battle area.
const WORLD_CENTRE: Vector3 = Vector3(-10000.0, 0.0, 0.0)
const WORLD_RADIUS: float = 75000.0

## The bounty has been banked (so much gold), and the player has lost their
## plane (shot down, crashed or abandoned).
signal banked(gold: int)
signal player_down

var world: WorldBuilder
var weather: Weather
## Where each aeroplane a mission brought starts in the air, and the route
## of each that is a bomber, by seat number.
var _air_starts: Dictionary[int, Transform3D] = {}
var _routes: Dictionary[int, Array] = {}
## Traffic: where each starts on the ground, and its job [home, pan,
## destination, destination pan, route].
var _ground_starts: Dictionary[int, Transform3D] = {}
var _traffic: Dictionary[int, Array] = {}
var _next_index: int = 0
var _wingmen: int = 0


func _ready() -> void:
	world = arena as WorldBuilder
	weather = get_node_or_null("../Weather") as Weather
	arena_center = WORLD_CENTRE
	arena_radius = WORLD_RADIUS
	_rng.seed = int(randi()) if GameSession.match_seed == 0 else GameSession.match_seed
	phase = Phase.ACTIVE
	var slot: PilotSlot = PilotSlot.new()
	slot.index = 0
	slot.team = Teams.Id.TEAM_BLUE
	slot.seat = 0
	slot.is_human = true
	slot.is_local = true
	slot.peer_id = multiplayer.get_unique_id()
	slot.display_name = Profile.pilot_name
	slot.plane_data = Profile.selected_plane()
	_roster.append(slot)
	_spawn_plane(slot)
	insured = Profile.pay_insurance()
	slot.plane.burns_fuel = true
	slot.plane.service_on_order = true
	# In the world a pilot may land, be serviced and bank a bounty at once.
	_has_flown = true
	phase_changed.emit(phase)


func _physics_process(delta: float) -> void:
	elapsed += delta


## There is no end to the world: nothing finishes it, whoever is shot down.
func _finish_match() -> void:
	pass


## The ground crew are wanted when there is something for them to do: the
## aeroplane is hurt or thirsty, or there is a bounty to bank.
func can_service() -> bool:
	if not super.can_service():
		return false
	var plane: PlaneActor = local_slot().plane
	return plane.needs_service() or bounty > 0 or plane.service_orders != 0


## The airfield the player is based at.
func home_base() -> Airfield:
	if world == null:
		return null
	var field: Airfield = world.airfield_named(Profile.home_base)
	return field if field != null else world.airfield_named(FIRST_BASE)


func _home_airfield(_team: Teams.Id) -> Airfield:
	return home_base()


func _spawn_plane(slot: PilotSlot) -> void:
	super._spawn_plane(slot)
	slot.plane.weather = weather


## The player's own plane stands on the apron of the airfield they are based
## at; anyone else's lines up on the runway as in the arena.
func _place_plane(slot: PilotSlot, force: bool) -> bool:
	if _air_starts.has(slot.index):
		slot.plane.respawn(_air_starts[slot.index])
		slot.plane.set_gear_down(false)
		return true
	if _ground_starts.has(slot.index):
		slot.plane.respawn(_ground_starts[slot.index], true)
		return true
	var field: Airfield = home_base()
	if not slot.is_local or field == null:
		return super._place_plane(slot, force)
	slot.plane.respawn(field.apron_transform(), true)
	return true


## A plane down in the country is fetched to the nearest airfield, and the
## pilot is based there from then on.
func _recovery_field(player: PilotSlot) -> Airfield:
	return player.plane.home_airfield()


func _recovery_stand(field: Airfield, _player: PilotSlot) -> Transform3D:
	Profile.set_home_base(field.site_name)
	return field.apron_transform()


# ---------------------------------------------------------------------------
# Aeroplanes that missions bring
# ---------------------------------------------------------------------------

## Puts another aeroplane into the world, already flying at [param place]
## (nose along its -Z) with a fighter pilot of [param skill] (0..1) in it.
## Returns its seat.
func add_fighter(data: PlaneData, team: Teams.Id, pilot: String, place: Transform3D, skill: float) -> PilotSlot:
	var slot: PilotSlot = _new_seat(data, team, pilot)
	slot.bot_skill = skill
	slot.grade = 2
	_air_starts[slot.index] = place
	_spawn_plane(slot)
	return slot


## One of the squadron going about his business: standing on dispersal pan
## [param pan] at [param field], to fly [param route] and land at
## [param destination] (on its pan [param destination_pan]). He starts at once.
func add_traffic(data: PlaneData, pilot_name: String, field: Airfield, pan: int, destination: Airfield,
		destination_pan: int, route: Array[Vector3]) -> PilotSlot:
	var slot: PilotSlot = _new_seat(data, Teams.Id.TEAM_BLUE, pilot_name)
	slot.grade = 3
	_ground_starts[slot.index] = field.pan_transform(pan)
	_traffic[slot.index] = [field, pan, destination, destination_pan, route]
	_spawn_plane(slot)
	return slot


## One of the squadron already in the air at [param place], on his way to
## land at [param destination] on pan [param destination_pan].
func add_traffic_in_air(data: PlaneData, pilot_name: String, place: Transform3D, destination: Airfield, destination_pan: int) -> PilotSlot:
	var slot: PilotSlot = _new_seat(data, Teams.Id.TEAM_BLUE, pilot_name)
	slot.grade = 3
	_air_starts[slot.index] = place
	var route: Array[Vector3] = []
	_traffic[slot.index] = [destination, -1, destination, destination_pan, route]
	_spawn_plane(slot)
	return slot


## The same, standing on the runway of the player's airfield, to take off
## with them: the rest of the squadron.
func add_wingman(data: PlaneData, pilot: String, skill: float) -> PilotSlot:
	var slot: PilotSlot = _new_seat(data, Teams.Id.TEAM_BLUE, pilot)
	slot.bot_skill = skill
	slot.grade = 3
	slot.seat = 1 + _wingmen
	_wingmen += 1
	_spawn_plane(slot)
	return slot


## A bomber, already flying at [param place], that will fly [param route]
## and nothing else.
func add_bomber(data: PlaneData, team: Teams.Id, pilot: String, place: Transform3D, route: Array[Vector3]) -> PilotSlot:
	var slot: PilotSlot = _new_seat(data, team, pilot)
	_air_starts[slot.index] = place
	_routes[slot.index] = route
	_spawn_plane(slot)
	return slot


## Takes an aeroplane a mission brought out of the world again.
func remove_plane(slot: PilotSlot) -> void:
	if slot == null or slot.is_local or not _roster.has(slot):
		return
	_roster.erase(slot)
	_air_starts.erase(slot.index)
	_ground_starts.erase(slot.index)
	_routes.erase(slot.index)
	_traffic.erase(slot.index)
	if slot.controller != null and is_instance_valid(slot.controller):
		slot.controller.queue_free()
	var plane: PlaneActor = slot.plane
	if plane != null and is_instance_valid(plane):
		_planes.erase(plane)
		if bullet_system != null and bullet_system.has_method(&"unregister_plane"):
			bullet_system.call(&"unregister_plane", plane)
		if midair_collisions != null and midair_collisions.has_method(&"unregister_plane"):
			midair_collisions.call(&"unregister_plane", plane)
		plane.queue_free()
	if slot.team == Teams.Id.TEAM_BLUE:
		_wingmen = maxi(_wingmen - 1, 0)


func _new_seat(data: PlaneData, team: Teams.Id, pilot: String) -> PilotSlot:
	var slot: PilotSlot = PilotSlot.new()
	_next_index += 1
	slot.index = _next_index
	slot.team = team
	slot.seat = 0
	slot.display_name = pilot
	slot.plane_data = data
	_roster.append(slot)
	return slot


## A bomber carries no forward guns, and nothing a fitter would call an option.
func _build_bot_stats(data: PlaneData, grade: int) -> PlaneStats:
	if data.base_mass < 8000.0:
		return super._build_bot_stats(data, grade)
	var fittings: Array[ComponentCard] = GameCatalog.stock_fittings()
	for mount: int in range(PlaneMounts.MOUNT_COUNT):
		if PlaneMounts.is_gun_station(mount):
			fittings[mount] = null
	return data.build_stats(fittings, GameCatalog.stock_marks())


func _attach_controller(slot: PilotSlot) -> void:
	if _traffic.has(slot.index):
		var job: Array = _traffic[slot.index]
		var traffic: TrafficPilot = TrafficPilot.new()
		traffic.name = "Traffic_%d" % slot.index
		traffic.plane = slot.plane
		traffic.home = job[0]
		traffic.home_pan = job[1]
		traffic.destination = job[2]
		traffic.destination_pan = job[3]
		var route: Array[Vector3] = []
		var stored: Array = job[4]
		route.assign(stored)
		traffic.route = route
		controllers_root.add_child(traffic)
		slot.controller = traffic
		traffic.begin()
		return
	if not _routes.has(slot.index):
		super._attach_controller(slot)
		return
	var pilot: BomberController = BomberController.new()
	pilot.name = "Bomber_%d" % slot.index
	pilot.plane = slot.plane
	var route: Array[Vector3] = []
	route.assign(_routes[slot.index])
	pilot.route = route
	controllers_root.add_child(pilot)
	slot.controller = pilot


## Banks the bounty. In the world that ends nothing: the pilot is simply
## home, with the gold.
func cash_out() -> bool:
	if not can_service() or bounty <= 0:
		return false
	final_bounty = bounty
	Profile.bank_bounty(bounty)
	bounty = 0
	bounty_changed.emit(bounty)
	banked.emit(final_bounty)
	return true


## The player has been killed, or has walked away from the plane. The bounty
## they were carrying is gone and, without insurance, so is the plane; they
## themselves turn up back at their own airfield (see OpenWorld).
func _lose_sortie(player: PilotSlot) -> void:
	final_bounty = bounty
	bounty = 0
	plane_lost = false
	if not insured:
		plane_lost = Profile.lose_plane(player.plane_data.id)
	bounty_changed.emit(bounty)
	player_down.emit()


## Gives the player the aeroplane they now fly (another of the same if it
## was insured, a Hurricane if not) on their own airfield's apron.
func issue_plane() -> void:
	var slot: PilotSlot = local_slot()
	slot.plane_data = Profile.selected_plane()
	slot.out = false
	abandoned = false
	outcome = Outcome.FLYING
	slot.plane.respawn(home_base().apron_transform(), true)
	slot.plane.refit(Profile.selected_plane(), Profile.build_player_stats())
	insured = Profile.pay_insurance()


## Fits the player's standing plane out as the workshop has left it.
func refit_player_plane() -> void:
	var slot: PilotSlot = local_slot()
	slot.plane_data = Profile.selected_plane()
	slot.plane.refit(Profile.selected_plane(), Profile.build_player_stats())
