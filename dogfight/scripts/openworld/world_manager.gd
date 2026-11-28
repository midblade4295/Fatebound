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
