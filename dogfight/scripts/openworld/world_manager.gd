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

var world: WorldBuilder


func _ready() -> void:
	world = arena as WorldBuilder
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
