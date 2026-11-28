class_name OpenWorld
extends Node3D
## Root of the open world, and what decides whether the player is walking or
## flying.
##
## The game starts with the pilot standing beside their own aeroplane on the
## airfield they are based at. Everything is done by walking up to it: the
## aeroplane to fly, the operations hut for orders, the fitter outside the
## hangar for guns, engines and other aeroplanes. There is no menu behind
## the world.

enum Mode { ON_FOOT, FLYING }

const WORKSHOP_SCENE: PackedScene = preload("res://scenes/menu/MainMenu.tscn")
## How near the pilot has to be to get into the aeroplane, and to talk to
## somebody (m).
const BOARD_REACH: float = 6.5
const TALK_REACH: float = 3.6
## A plane has to be this still on the ground to get out of (m/s).
const GET_OUT_SPEED: float = 1.0
## A place's name is shown from this far off (m).
const AIRFIELD_NAMED_WITHIN: float = 2600.0
const VILLAGE_NAMED_WITHIN: float = 900.0
## After losing a plane the pilot is back at their own airfield this much later (s).
const RETURN_DELAY: float = 3.5

var mode: Mode = Mode.ON_FOOT
var pilot: FootPilot
var foot_camera: FootCamera
var world_hud: WorldHud
var plane: PlaneActor
## Everybody who can be talked to: {kind, name, position, site, figure}.
var people: Array[Dictionary] = []

var _workshop: Node
var _return_time: float = -1.0

@onready var world_manager: WorldManager = $MatchManager
@onready var world: WorldBuilder = $World
@onready var chase_camera: ChaseCamera = $ChaseCamera
@onready var hud: Hud = $HUD
@onready var battle_audio: BattleAudio = $BattleAudio


func _ready() -> void:
	plane = world_manager.local_slot().plane
	chase_camera.set_target(plane)
	hud.bind(world_manager, chase_camera, plane)
	hud.set_world_mode()
	battle_audio.bind(world_manager, plane)
	world_hud = WorldHud.new()
	world_hud.name = "WorldHUD"
	add_child(world_hud)
	world_hud.dialog_closed.connect(_on_dialog_closed)
	_people_the_stations()
	pilot = FootPilot.new()
	pilot.name = "Pilot"
	pilot.airfields = world.airfields
	pilot.ground_map = world.ground_map
	add_child(pilot)
	foot_camera = FootCamera.new()
	foot_camera.name = "FootCamera"
	foot_camera.ground_map = world.ground_map
	add_child(foot_camera)
	world_manager.player_down.connect(_on_player_down)
	world_manager.banked.connect(func(gold: int) -> void: world_hud.toast("Bounty banked: +%d gold" % gold))
	world_manager.recovered.connect(func(_cost: int) -> void: world_hud.blink())
	_step_out(false)


func _process(delta: float) -> void:
	if _return_time >= 0.0:
		_return_time -= delta
		if _return_time < 0.0:
			_return_to_base()
		return
	if mode == Mode.ON_FOOT:
		pilot.view_yaw = foot_camera.yaw
		pilot.can_walk = not world_hud.is_talking() and _workshop == null
	_offer_what_can_be_done()
	world_hud.show_place(_place_name())


# ---------------------------------------------------------------------------
# In and out of the aeroplane
# ---------------------------------------------------------------------------

## True when the aeroplane is standing still on the ground: the only time a
## pilot can climb out of it.
func can_get_out() -> bool:
	return mode == Mode.FLYING and plane.alive and plane.is_on_ground() and plane.speed <= GET_OUT_SPEED \
			and plane.input.throttle <= PlaneActor.BRAKE_THROTTLE


func can_board() -> bool:
	return mode == Mode.ON_FOOT and plane.alive and _workshop == null \
			and pilot.global_position.distance_to(plane.global_position) <= BOARD_REACH


func get_out() -> void:
	if can_get_out():
		_step_out(true)


func board() -> void:
	if not can_board():
		return
	mode = Mode.FLYING
	pilot.visible = false
	pilot.set_physics_process(false)
	_player_controller().set_physics_process(true)
	hud.set_on_foot(false)
	chase_camera.camera.current = true
	chase_camera.snap_to_target()
	plane.audio.cockpit = true


## Puts the pilot on the ground beside the aeroplane, engine stopped.
func _step_out(from_cockpit: bool) -> void:
	mode = Mode.ON_FOOT
	if from_cockpit:
		plane.set_engine_running(false)
	plane.input.clear()
	plane.input.throttle = 0.0
	_player_controller().set_physics_process(false)
	# Down off the trailing edge of the left wing.
	var left: Vector3 = -plane.global_transform.basis.x
	var back: Vector3 = plane.global_transform.basis.z
	var beside: Vector3 = plane.global_position + Vector3(left.x, 0.0, left.z).normalized() * 3.2 + Vector3(back.x, 0.0, back.z).normalized() * 1.5
	pilot.visible = true
	pilot.set_physics_process(true)
	pilot.stand_at(beside, plane.global_transform.basis.get_euler().y)
	foot_camera.follow(pilot)
	foot_camera.camera.current = true
	hud.set_on_foot(true)
	plane.audio.cockpit = false
	# Where a pilot gets out is where they are based.
	var field: Airfield = plane.airfield_at(plane.global_position)
	if field != null and field.team == plane.team and field.site_name != "":
		Profile.set_home_base(field.site_name)


func _player_controller() -> Node:
	return world_manager.local_slot().controller


# ---------------------------------------------------------------------------
# What there is to do here
# ---------------------------------------------------------------------------

func _offer_what_can_be_done() -> void:
	if world_hud.is_talking() or _workshop != null:
		world_hud.offer("", Callable())
		return
	if mode == Mode.FLYING:
		if can_get_out():
			world_hud.offer("GET OUT", get_out)
		else:
			world_hud.offer("", Callable())
		return
	var someone: Dictionary = nearest_person()
	if not someone.is_empty():
		world_hud.offer("TALK TO %s" % String(someone["name"]).to_upper(), talk_to.bind(someone))
	elif can_board():
		world_hud.offer("GET IN", board)
	else:
		world_hud.offer("", Callable())


## Whoever is within talking distance of the pilot, nearest first; empty if
## nobody is.
func nearest_person() -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance: float = TALK_REACH
	for person: Dictionary in people:
		var place: Vector3 = person["position"]
		var away: float = pilot.global_position.distance_to(place)
		if away < nearest_distance:
			nearest_distance = away
			nearest = person
	return nearest


func talk_to(person: Dictionary) -> void:
	match String(person["kind"]):
		"mechanic":
			_talk_to_mechanic(person)
		"ops":
			_talk_to_ops(person)
		_:
			world_hud.talk(String(person["name"]), "Lovely day for it. Mind the cows if you put down in the top field.", [{"label": "Good day"}])


func _talk_to_ops(person: Dictionary) -> void:
	world_hud.talk("%s  -  Operations, %s" % [person["name"], WorldBuilder.spoken(String(person["site"]))],
			"Nothing on the board for you yet. Get to know the aeroplane: take her up and bring her back in one piece.",
			[{"label": "Right-o"}])


func _talk_to_mechanic(person: Dictionary) -> void:
	var near_enough: bool = plane.alive and plane.airfield_at(plane.global_position) != null \
			and plane.global_position.distance_to(person["position"]) < 400.0
	world_hud.talk("%s  -  Fitter" % person["name"],
			"Guns, engines, propellers, armour, or another aeroplane altogether. Bring her onto the station and I'll see to her." if not near_enough
			else "What'll it be? I can fit anything you can pay for, and I've a Spitfire and a Mustang going if you have the gold.",
			[{"label": "Open the workshop", "action": open_workshop, "disabled": not near_enough}, {"label": "Not now"}])


# ---------------------------------------------------------------------------
# The workshop (the old hangar screen, laid over the world)
# ---------------------------------------------------------------------------

func open_workshop() -> void:
	if _workshop != null:
		return
	var screen: Node = WORKSHOP_SCENE.instantiate()
	# It brings a stage of its own for the hangar; out here the aeroplane is real.
	for unwanted: String in ["WorldEnvironment", "Sun", "RimLight", "Stage", "Camera3D"]:
		var node: Node = screen.get_node_or_null(unwanted)
		if node != null:
			screen.remove_child(node)
			node.free()
	screen.set(&"workshop", true)
	_workshop = screen
	add_child(screen)
	screen.connect(&"closed", close_workshop)
	Profile.changed.connect(_on_workshop_change)
	hud.visible = false
	world_hud.visible = false


func close_workshop() -> void:
	if _workshop == null:
		return
	Profile.changed.disconnect(_on_workshop_change)
	_workshop.queue_free()
	_workshop = null
	hud.visible = true
	world_hud.visible = true
	world_manager.refit_player_plane()


## Something was bought, fitted or taken off: the aeroplane outside changes.
func _on_workshop_change() -> void:
	world_manager.refit_player_plane()


func is_workshop_open() -> bool:
	return _workshop != null


# ---------------------------------------------------------------------------
# Losing the aeroplane
# ---------------------------------------------------------------------------

func _on_player_down() -> void:
	_return_time = RETURN_DELAY
	world_hud.offer("", Callable())
	var lost: PlaneData = world_manager.local_slot().plane_data
	if world_manager.plane_lost:
		world_hud.toast("%s lost. A new one is %d gold." % [lost.display_name, lost.price])
	elif world_manager.insured:
		world_hud.toast("%s lost. The insurance replaces it." % lost.display_name)
	else:
		world_hud.toast("%s lost. Another has been issued to you." % lost.display_name)


## Back on their own airfield with whatever they fly now.
func _return_to_base() -> void:
	world_hud.blink()
	world_manager.issue_plane()
	_step_out(false)


func _on_dialog_closed() -> void:
	pass


# ---------------------------------------------------------------------------
# People and places
# ---------------------------------------------------------------------------

const OFFICERS: Array[String] = ["Sqn Ldr Hale", "Flt Lt Marsh", "Wg Cdr Ashdown", "Flt Lt Pryce", "Sqn Ldr Carew", "Gp Capt Fenwick"]
const FITTERS: Array[String] = ["Chiefy Briggs", "Corporal Tate", "Sergeant Mull", "Chiefy Rowe", "Corporal Finch", "Sergeant Okafor"]
const VILLAGERS: Array[String] = ["Mrs Dalloway", "Old Tom", "The Vicar", "Dr Whitlock", "Farmer Giles", "Miss Pettigrew", "The Postmistress", "Constable Reed", "Mr Hobbs", "Nell the Landgirl"]


func _people_the_stations() -> void:
	for index: int in range(world.airfields.size()):
		var field: Airfield = world.airfields[index]
		field.build_station()
		_add_person("ops", OFFICERS[index % OFFICERS.size()], field.ops_desk(), field.ops_facing(), field.site_name, Figure.officer())
		_add_person("mechanic", FITTERS[index % FITTERS.size()], field.mechanic_spot(), field.ops_facing() + PI * 0.5, field.site_name, Figure.mechanic())
	for index: int in range(world.village_sites.size()):
		var village: Dictionary = world.village_sites[index]
		var place: Vector3 = village["position"]
		var coat: Color = Color.from_hsv(fmod(float(index) * 0.17, 1.0), 0.35, 0.6)
		_add_person("villager", VILLAGERS[index % VILLAGERS.size()], place, float(index), String(village["name"]), Figure.villager(coat))


func _add_person(kind: String, person_name: String, place: Vector3, facing: float, site: String, figure: Figure) -> void:
	figure.name = person_name.replace(" ", "")
	add_child(figure)
	figure.global_position = place
	figure.rotation.y = facing
	people.append({"kind": kind, "name": person_name, "position": place, "site": site, "figure": figure})


## The person of [param kind] at the airfield or village called [param site].
func person_at(kind: String, site: String) -> Dictionary:
	for person: Dictionary in people:
		if person["kind"] == kind and person["site"] == site:
			return person
	return {}


func _place_name() -> String:
	var here: Vector3 = pilot.global_position if mode == Mode.ON_FOOT else plane.global_position
	for field: Airfield in world.airfields:
		if Vector2(field.global_position.x - here.x, field.global_position.z - here.z).length() < AIRFIELD_NAMED_WITHIN:
			return "RAF %s" % WorldBuilder.spoken(field.site_name)
	for village: Dictionary in world.village_sites:
		var place: Vector3 = village["position"]
		if Vector2(place.x - here.x, place.z - here.z).length() < VILLAGE_NAMED_WITHIN:
			return String(village["name"])
	return ""
