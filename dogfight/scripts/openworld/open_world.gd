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
## Somebody who can be talked to: what they do ("ops", "mechanic",
## "villager"), what they are called, where they stand, the airfield or
## village they belong to, and their figure.
class Person:
	var kind: String = ""
	var name: String = ""
	var position: Vector3 = Vector3.ZERO
	var site: String = ""
	var figure: Figure


## Everybody who can be talked to.
var people: Array[Person] = []

var missions: MissionRunner
## The rest of the squadron flying about, the people about the place, and
## the things that happen.
var traffic: TrafficDirector
var crowd: Crowd
var events: EventDirector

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
	world_hud.map.open_world = self
	world_hud.map_button.pressed.connect(open_map)
	# CLOSE on the map itself brings the flight controls back too.
	world_hud.map.closed.connect(func() -> void: hud.visible = _workshop == null)
	_people_the_stations()
	pilot = FootPilot.new()
	pilot.name = "Pilot"
	pilot.airfields = world.airfields
	pilot.ground_map = world.ground_map
	add_child(pilot)
	# The pilot stands on the land by arithmetic, as the aeroplanes do; only
	# buildings get in the way.
	for ground: StaticBody3D in world.ground_bodies:
		pilot.add_collision_exception_with(ground)
	foot_camera = FootCamera.new()
	foot_camera.name = "FootCamera"
	foot_camera.ground_map = world.ground_map
	add_child(foot_camera)
	missions = MissionRunner.new()
	missions.name = "Missions"
	missions.manager = world_manager
	missions.world = world
	missions.weather = world_manager.weather
	add_child(missions)
	missions.failed.connect(func(reason: String) -> void: world_hud.toast("Mission failed. %s" % reason))
	var where: Callable = func() -> Vector3: return pilot.global_position if mode == Mode.ON_FOOT else plane.global_position
	traffic = TrafficDirector.new()
	traffic.name = "Traffic"
	traffic.manager = world_manager
	traffic.world = world
	traffic.pilot_position = where
	traffic.flying = GameSession.world_traffic
	add_child(traffic)
	crowd = Crowd.new()
	crowd.name = "Crowd"
	crowd.world = world
	crowd.traffic = traffic
	crowd.pilot_position = where
	add_child(crowd)
	events = EventDirector.new()
	events.name = "Events"
	events.manager = world_manager
	events.world = world
	events.pilot_position = where
	events.set_physics_process(GameSession.world_traffic)
	add_child(events)
	events.called.connect(func(happening: EventDirector.Happening) -> void: world_hud.radio(happening.title, happening.text, events.answer))
	events.resolved.connect(_on_event_resolved)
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
	if Input.is_action_just_pressed(GameSession.ACTION_MAP):
		if world_hud.map.visible:
			close_map()
		else:
			open_map()
	if mode == Mode.ON_FOOT:
		pilot.view_yaw = foot_camera.yaw
		pilot.can_walk = not world_hud.is_talking() and _workshop == null and not world_hud.map.visible
	_offer_what_can_be_done()
	world_hud.show_place(_place_name())
	world_hud.show_task(missions.task())
	var heard: Dictionary = events.waypoint()
	world_hud.event_marker.shown = not heard.is_empty() and _workshop == null
	if not heard.is_empty():
		var heard_place: Vector3 = heard["position"]
		world_hud.event_marker.place = heard_place
		world_hud.event_marker.caption = str(heard["label"])
	var goal: Dictionary = missions.waypoint()
	world_hud.waypoint.shown = not goal.is_empty() and _workshop == null
	if not goal.is_empty():
		var goal_place: Vector3 = goal["position"]
		world_hud.waypoint.place = goal_place
		world_hud.waypoint.caption = str(goal["label"])


# ---------------------------------------------------------------------------
# In and out of the aeroplane
# ---------------------------------------------------------------------------

## True when the aeroplane is standing still on the ground: the only time a
## pilot can climb out of it.
func can_get_out() -> bool:
	return mode == Mode.FLYING and plane.alive and plane.is_on_ground() and plane.velocity.length() <= GET_OUT_SPEED \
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
	missions.on_boarded()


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
	var someone: Person = nearest_person()
	if someone != null:
		world_hud.offer("TALK TO %s" % someone.name.to_upper(), talk_to.bind(someone))
	elif can_board():
		world_hud.offer("GET IN", board)
	else:
		world_hud.offer("", Callable())


## Whoever is within talking distance of the pilot, nearest first; empty if
## nobody is.
func nearest_person() -> Person:
	var nearest: Person = null
	var nearest_distance: float = TALK_REACH
	for person: Person in people:
		var away: float = pilot.global_position.distance_to(person.position)
		if away < nearest_distance:
			nearest_distance = away
			nearest = person
	return nearest


func talk_to(person: Person) -> void:
	match person.kind:
		"mechanic":
			_talk_to_mechanic(person)
		"ops":
			_talk_about_missions(person, "%s  -  Operations, %s" % [person.name, WorldBuilder.spoken(person.site)],
					"Nothing on the board for you at present. Keep your aircraft serviceable and your eyes on the sun.")
		_:
			_talk_about_missions(person, "%s, %s" % [person.name, person.site],
					SMALL_TALK[absi(hash(person.site)) % SMALL_TALK.size()])


## What someone has to say about work: a mission to report to them, the one
## in hand, or the ones they have to give.
func _talk_about_missions(person: Person, heading: String, nothing: String) -> void:
	var kind: String = person.kind
	var site: String = person.site
	var answers: Array[Dictionary] = []
	var text: String = nothing
	if missions.can_report_to(kind, site):
		text = "You are back. Well?"
		answers.append({"label": "Report: %s" % MissionBook.text(missions.active, "title"), "action": _report_mission.bind(heading)})
	elif missions.is_active():
		text = "You have your orders already: %s. See them through." % MissionBook.text(missions.active, "title")
		answers.append({"label": "I cannot do it. Scrub the mission.", "action": missions.abandon})
	else:
		var offered: Array[Dictionary] = MissionBook.on_offer(kind, site)
		if not offered.is_empty():
			text = "I have something for you." if kind == "ops" else "I wonder if you could help me."
		for mission: Dictionary in offered:
			answers.append({"label": "%s%s   (%d gold)" % ["STORY:  " if MissionBook.flag(mission, "story") else "", MissionBook.text(mission, "title"), roundi(MissionBook.number(mission, "reward"))],
					"action": _brief_mission.bind(mission, heading)})
	answers.append({"label": "Goodbye"})
	world_hud.talk(heading, text, answers)


func _brief_mission(mission: Dictionary, heading: String) -> void:
	world_hud.talk("%s  -  %s" % [MissionBook.text(mission, "title").to_upper(), heading], MissionBook.text(mission, "briefing"),
			[{"label": "I'll do it", "action": missions.accept.bind(MissionBook.id_of(mission))}, {"label": "Not now"}])


func _report_mission(heading: String) -> void:
	var mission: Dictionary = missions.active
	var reward: int = missions.report()
	if reward <= 0:
		return
	world_hud.talk("%s  -  %s" % [MissionBook.text(mission, "title").to_upper(), heading], "%s\n\n+%d gold" % [MissionBook.text(mission, "debrief"), reward], [{"label": "Thank you"}])


func _talk_to_mechanic(person: Person) -> void:
	var near_enough: bool = plane.alive and plane.airfield_at(plane.global_position) != null \
			and plane.global_position.distance_to(person.position) < 400.0
	world_hud.talk("%s  -  Fitter" % person.name,
			"Guns, engines, propellers, armour, or another aeroplane altogether. Bring her onto the station and I'll see to her." if not near_enough
			else "What'll it be? I can fit anything you can pay for, and I've a Spitfire and a Mustang going if you have the gold.",
			[{"label": "Open the workshop", "action": open_workshop, "disabled": not near_enough}, {"label": "Not now"}])


# ---------------------------------------------------------------------------
# The map
# ---------------------------------------------------------------------------

func open_map() -> void:
	if _workshop != null or world_hud.is_talking():
		return
	world_hud.map.open()
	# Its own drags and pinches: the flight controls stand down meanwhile.
	hud.visible = false


func close_map() -> void:
	world_hud.map.close()
	hud.visible = _workshop == null


func is_map_open() -> bool:
	return world_hud.map.visible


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


## How a radio call came out: thanks and gold if the pilot answered it.
func _on_event_resolved(happening: EventDirector.Happening, success: bool, reward: int) -> void:
	if not happening.answered:
		return
	var kind: String = happening.kind
	var text: String
	if success:
		match kind:
			"raider":
				text = "Observer Corps: the Heinkel is down. Well done. +%d gold" % reward
			"mayday":
				text = "Red Three: they've gone! Thanks, old boy. I owe you a pint. +%d gold" % reward
			_:
				text = "Blue Leader: that's the lot of them. Much obliged! +%d gold" % reward
	else:
		match kind:
			"raider":
				text = happening.text
			"mayday":
				text = "Ops: we've lost contact with Red Three."
			_:
				text = "Ops: Blue Section did not come back."
	world_hud.radio(happening.title if success else "Operations", text)


# ---------------------------------------------------------------------------
# People and places
# ---------------------------------------------------------------------------

const SMALL_TALK: Array[String] = [
	"Lovely day for it. Mind the cows if you put down in the top field.",
	"We watch you all go over every morning and we count you back in the evening.",
	"My boy is in the Navy. You look after yourselves up there.",
	"They came over last night. Went for the railway, missed, and killed a horse.",
]
const OFFICERS: Array[String] = ["Sqn Ldr Hale", "Flt Lt Marsh", "Wg Cdr Ashdown", "Flt Lt Pryce", "Sqn Ldr Carew", "Gp Capt Fenwick"]
const FITTERS: Array[String] = ["Chiefy Briggs", "Corporal Tate", "Sergeant Mull", "Chiefy Rowe", "Corporal Finch", "Sergeant Okafor"]
## One for each village, in the map's order: Elmstead has the weather man
## and Chalkwell the postmistress (see MissionBook).
const VILLAGERS: Array[String] = ["Dr Whitlock", "The Postmistress", "Old Tom", "The Vicar", "Farmer Giles", "Miss Pettigrew", "Mrs Dalloway", "Constable Reed", "Mr Hobbs", "Nell the Landgirl"]


func _people_the_stations() -> void:
	for index: int in range(world.airfields.size()):
		var field: Airfield = world.airfields[index]
		field.build_station()
		_add_person("ops", OFFICERS[index % OFFICERS.size()], field.ops_desk(), field.ops_facing(), field.site_name, Figure.officer())
		_add_person("mechanic", FITTERS[index % FITTERS.size()], field.mechanic_spot(), field.ops_facing() + PI * 0.5, field.site_name, Figure.mechanic())
	for index: int in range(world.village_sites.size()):
		var village: Dictionary = world.village_sites[index]
		var place: Vector3 = village["position"]
		var village_name: String = str(village["name"])
		var coat: Color = Color.from_hsv(fmod(float(index) * 0.17, 1.0), 0.35, 0.6)
		_add_person("villager", VILLAGERS[index % VILLAGERS.size()], place, float(index), village_name, Figure.villager(coat))


func _add_person(kind: String, person_name: String, place: Vector3, facing: float, site: String, figure: Figure) -> void:
	figure.name = person_name.replace(" ", "")
	add_child(figure)
	figure.global_position = place
	figure.rotation.y = facing
	var person: Person = Person.new()
	person.kind = kind
	person.name = person_name
	person.position = place
	person.site = site
	person.figure = figure
	people.append(person)


## The person of [param kind] at the airfield or village called [param site].
func person_at(kind: String, site: String) -> Person:
	for person: Person in people:
		if person.kind == kind and person.site == site:
			return person
	return null


func _place_name() -> String:
	var here: Vector3 = pilot.global_position if mode == Mode.ON_FOOT else plane.global_position
	for field: Airfield in world.airfields:
		if Vector2(field.global_position.x - here.x, field.global_position.z - here.z).length() < AIRFIELD_NAMED_WITHIN:
			return "RAF %s" % WorldBuilder.spoken(field.site_name)
	for village: Dictionary in world.village_sites:
		var place: Vector3 = village["position"]
		if Vector2(place.x - here.x, place.z - here.z).length() < VILLAGE_NAMED_WITHIN:
			return str(village["name"])
	return ""
