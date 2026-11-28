extends Node
## The open world, played through by a scripted pilot:
##   - it starts there, on foot, beside the aeroplane on Hawkinge's apron,
##     with six airfields, ten villages and the people in them;
##   - walking, getting in and getting out;
##   - the operations officer gives the first story mission; it is flown
##     (over Elmstead), reported, paid, and opens the next;
##   - the weather man's side quest: a storm is brewed, the aeroplane is
##     flown inside it (and is thrown about by the air there) until his
##     instrument has forty seconds;
##   - the third story mission: a raid of Heinkels with an escort, and the
##     squadron on the runway; the bombers are shot down and it is reported;
##   - a raid that gets through fails its mission and clears away;
##   - the fitter's workshop: a gun is bought and fitted, and the aeroplane
##     outside has it;
##   - the aeroplane is lost, and the pilot is back on the apron with
##     another.
## The flying is done by teleporting and by the plane's own trim, not by a
## pilot: this checks the rules and the wiring, not how it flies.
## Prints OPEN_WORLD_OK on success.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _world: OpenWorld
var _manager: WorldManager
var _plane: PlaneActor
var _failed_reason: String = ""


func _ready() -> void:
	Profile.persistence_enabled = false
	Profile.reset_to_new_profile(false)
	GameSession.match_seed = 7
	# This test counts the aeroplanes in the world: no background traffic.
	GameSession.world_traffic = false
	_world = (load(GameSession.SCENE_WORLD) as PackedScene).instantiate() as OpenWorld
	add_child(_world)
	_run.call_deferred()


func _run() -> void:
	await _frames(10)
	_manager = _world.world_manager
	_plane = _manager.local_slot().plane
	_world.missions.failed.connect(func(reason: String) -> void: _failed_reason = reason)
	await _the_start()
	await _walking()
	await _first_mission()
	await _storm_quest()
	await _the_raid()
	await _a_raid_that_gets_through()
	await _the_workshop()
	await _losing_the_aeroplane()
	_finish()


# ---------------------------------------------------------------------------

func _the_start() -> void:
	_check(str(ProjectSettings.get_setting("application/run/main_scene")) == GameSession.SCENE_WORLD, "the game starts in the open world, not a hangar menu")
	_check(_world.world.airfields.size() == 6, "six airfields (%d)" % _world.world.airfields.size())
	_check(_world.world.village_sites.size() == 10, "ten villages (%d)" % _world.world.village_sites.size())
	_check(_world.people.size() == 22, "an officer and a fitter at every station and someone in every village (%d)" % _world.people.size())
	var map: GroundMap = _world.world.ground_map
	_check(map.west_edge() < -39000.0 and map.coast_x(0.0) > 4000.0 and map.row_positions().size() > 600, "the land is eighty kilometres long and fifty across")
	var hawkinge: Airfield = _world.world.airfield_named("Hawkinge")
	_check(hawkinge != null and _plane.airfield_at(_plane.global_position) == hawkinge, "the aeroplane is on Hawkinge")
	_check(_plane.is_on_ground() and not _plane.is_engine_running() and _plane.global_position.distance_to(hawkinge.apron_transform().origin) < 3.0, "parked on the apron, engine off")
	var wheel: Vector3 = _plane.global_transform * _plane.visual.undercarriage_contacts()[0]
	_check(absf(wheel.y - hawkinge.ground_y(wheel)) < 0.08, "standing on its wheels (%.2f m off the ground)" % (wheel.y - hawkinge.ground_y(wheel)))
	_check(_world.mode == OpenWorld.Mode.ON_FOOT and _world.pilot.visible, "the pilot is on foot")
	_check(_world.pilot.global_position.distance_to(_plane.global_position) < OpenWorld.BOARD_REACH, "beside the aeroplane")
	_check(_world.world_hud.action_caption() == "GET IN", "and can get in (%s)" % _world.world_hud.action_caption())
	_check(_plane.weather == _manager.weather and _manager.weather != null, "the aeroplane flies in the world's weather")
	_check(_world.foot_camera.camera.current, "the camera is behind the pilot")


func _walking() -> void:
	var start: Vector3 = _world.pilot.global_position
	_world.foot_camera.yaw = 0.0
	Input.action_press(GameSession.ACTION_PITCH_UP)
	await _frames(90)
	Input.action_release(GameSession.ACTION_PITCH_UP)
	var walked: Vector3 = _world.pilot.global_position - start
	_check(Vector2(walked.x, walked.z).length() > 4.0, "the stick walks the pilot (%.1f m in 1.5 s)" % Vector2(walked.x, walked.z).length())
	_check(walked.z < -3.0, "away from the camera")
	var field: Airfield = _world.world.airfield_named("Hawkinge")
	_check(absf(_world.pilot.global_position.y - field.ground_y(_world.pilot.global_position)) < 0.05, "on the ground")
	_check(_world.world_hud.action_caption() == "" or _world.world_hud.action_caption().begins_with("TALK"), "too far from the aeroplane to get in")


func _first_mission() -> void:
	var ops: OpenWorld.Person = _world.person_at("ops", "Hawkinge")
	await _walk_up_to(ops)
	_check(_world.nearest_person() == ops, "the operations officer is within talking distance")
	_check(_world.world_hud.action_caption().begins_with("TALK TO"), "and the button says so (%s)" % _world.world_hud.action_caption())
	_world.world_hud.press_action()
	_check(_world.world_hud.is_talking(), "talking to him opens the conversation")
	_check(not _has_answer("Channel patrol"), "the second story mission waits for the first")
	_check(_press_answer("Know your sector"), "he has the first story mission")
	_check(_world.world_hud.is_talking() and _has_answer("I'll do it"), "a briefing, and the choice to take it")
	_press_answer("I'll do it")
	_check(_world.missions.is_active() and MissionBook.id_of(_world.missions.active) == &"s1_know_your_sector", "the mission is taken")
	_check(_world.missions.task().contains("Elmstead") and str(_world.missions.waypoint()["label"]) == "Elmstead", "it says where to go, and the marker is on it")
	# Out to the aeroplane and up.
	await _board()
	_check(_world.mode == OpenWorld.Mode.FLYING and _world.chase_camera.camera.current, "in the cockpit, with the chase camera")
	_check(_world.world_hud.action_caption() == "GET OUT", "and could get out again")
	var elmstead: Vector3 = _village("Elmstead")
	_fly_at(elmstead + Vector3(0.0, 500.0, 600.0), Vector3.FORWARD)
	await _frames(30)
	_check(_world.missions.stage == MissionRunner.Stage.REPORT, "flying over Elmstead does it")
	_check(str(_world.missions.waypoint()["label"]) == "Hawkinge" and _world.missions.task().contains("Report"), "now: back to Hawkinge to report")
	await _land_at("Hawkinge")
	var gold: int = Profile.gold
	await _walk_up_to(ops)
	_world.world_hud.press_action()
	_check(_press_answer("Report"), "back with him, there is a report to make")
	_check(Profile.is_mission_done(&"s1_know_your_sector") and Profile.gold == gold + 150, "it is done, and pays 150 gold (%d)" % (Profile.gold - gold))
	_check(not _world.missions.is_active() and _world.world_hud.is_talking(), "and he says what he thinks of it")
	_world.world_hud.close_talk()
	_world.talk_to(ops)
	_check(_has_answer("Channel patrol"), "the next story mission is on offer")
	_world.world_hud.close_talk()


func _storm_quest() -> void:
	var whitlock: OpenWorld.Person = _world.person_at("villager", "Elmstead")
	_check(whitlock != null and whitlock.name == "Dr Whitlock", "Dr Whitlock lives in Elmstead")
	_world.talk_to(whitlock)
	_check(_press_answer("The weather man"), "he has a side quest")
	_press_answer("I'll do it")
	_check(MissionBook.text(_world.missions.active, "kind") == "storm", "taken")
	await _board()
	var weather: Weather = _manager.weather
	var storm: Weather.Storm = weather.nearest_storm(_plane.global_position)
	_check(storm != null and storm.distance_to(_plane.global_position) < 30000.0, "there is a storm within reach")
	_check(str(_world.missions.waypoint().get("label", "")) == "Storm", "and the marker is on it")
	# Into it, round and round in the rising air, hands off.
	var lightest: float = 9.0
	var heaviest: float = -9.0
	var worst_bank: float = 0.0
	var gusts: float = 0.0
	for lap: int in range(9):
		var radius: float = storm.radius
		var place: Vector3 = Vector3(storm.x + radius * 0.66, 2600.0, storm.z)
		_fly_at(place, Vector3.FORWARD)
		for _tick: int in range(330):
			await get_tree().physics_frame
			lightest = minf(lightest, _plane.load_factor())
			heaviest = maxf(heaviest, _plane.load_factor())
			worst_bank = maxf(worst_bank, absf(rad_to_deg(_plane.bank)))
			gusts = maxf(gusts, _plane.flight.air_velocity.length())
		if _world.missions.stage == MissionRunner.Stage.REPORT:
			break
	_check(_plane.alive, "the aeroplane came through")
	_check(gusts > 4.0, "the air in the storm moves (%.1f m/s at most)" % gusts)
	_check(heaviest - lightest > 0.5, "and throws the aeroplane about (%.2f to %.2f g, hands off)" % [lightest, heaviest])
	_check(worst_bank > 5.0, "rolling it (%.0f degrees at worst)" % worst_bank)
	_check(_world.missions.stage == MissionRunner.Stage.REPORT and _world.missions.progress >= 40.0, "forty seconds of storm are recorded (%.0f)" % _world.missions.progress)
	var clear: Vector3 = Vector3(storm.x + storm.radius * 3.0, 1500.0, storm.z)
	if weather.storm_at(clear) == 0.0:
		_check(weather.air_at(clear)[0] == Vector3.ZERO and weather.air_at(clear)[1] == Vector3.ZERO, "outside a storm the air is still")
	_check(weather.air_at(Vector3(storm.x, 1500.0, storm.z), 0.0)[0] == Vector3.ZERO, "and an aeroplane standing on the ground feels none of it")
	await _land_at("Hawkinge")
	var gold: int = Profile.gold
	_check(_world.missions.can_report_to("villager", "Elmstead") and not _world.missions.can_report_to("ops", "Hawkinge"), "it is reported to him, not to operations")
	_world.talk_to(whitlock)
	_press_answer("Report")
	_check(Profile.gold == gold + 350 and Profile.is_mission_done(&"q_storm_professor"), "he pays 350 gold")
	_world.world_hud.close_talk()


func _the_raid() -> void:
	Profile.finish_mission(&"s2_channel_patrol", 0)
	var ops: OpenWorld.Person = _world.person_at("ops", "Hawkinge")
	await _walk_up_to(ops)
	_world.talk_to(ops)
	_check(_press_answer("Scramble"), "with the patrol flown, the raid is on offer")
	_press_answer("I'll do it")
	_check(_world.missions.task().contains("aircraft"), "get to the aircraft")
	_check(_manager.get_planes().size() == 1, "nothing comes until the pilot is in the cockpit")
	await _board()
	var bombers: Array[PlaneActor] = []
	var escorts: int = 0
	var wingmen: int = 0
	for slot: PilotSlot in _manager.get_roster():
		if slot.is_local:
			continue
		if slot.controller is BomberController:
			bombers.append(slot.plane)
		elif slot.team == Teams.Id.TEAM_RED:
			escorts += 1
		elif slot.plane.is_on_ground():
			wingmen += 1
	_check(bombers.size() == 3 and escorts == 2, "three Heinkels and two 109s (%d, %d)" % [bombers.size(), escorts])
	_check(wingmen == 3, "and three of the squadron on the runway to go with the pilot (%d)" % wingmen)
	_check(bombers[0].plane_data.id == &"he111" and not bombers[0].has_guns(), "the bombers are He 111s with no forward guns")
	var target: Vector3 = _world.world.airfield_named("Hawkinge").runway_center()
	var away: float = Vector2(bombers[0].global_position.x - target.x, bombers[0].global_position.z - target.z).length()
	await _frames(600)
	var nearer: float = Vector2(bombers[0].global_position.x - target.x, bombers[0].global_position.z - target.z).length()
	_check(nearer < away - 400.0, "they come on toward Hawkinge (%.1f km to go, from %.1f)" % [nearer / 1000.0, away / 1000.0])
	_check(absf(bombers[0].global_position.y - MissionRunner.RAID_HEIGHT) < 300.0 and bombers[0].alive, "straight and level at their height (%.0f m)" % bombers[0].global_position.y)
	var starting: int = 0
	for slot: PilotSlot in _manager.get_roster():
		if not slot.is_local and slot.team == Teams.Id.TEAM_BLUE and (slot.plane.is_engine_running() or not slot.plane.is_on_ground()):
			starting += 1
	_check(starting >= 1, "the squadron is starting up to follow (%d engines running)" % starting)
	_check(str(_world.missions.waypoint().get("label", "")) == "Raid", "the marker is on the raid")
	for bomber: PlaneActor in bombers:
		bomber._die(_plane)
	await _frames(5)
	_check(_world.missions.stage == MissionRunner.Stage.REPORT, "every bomber down: the raid is stopped")
	_check(_manager.bounty > 0, "and the kills are in the bounty (%d)" % _manager.bounty)
	await _land_at("Hawkinge")
	var gold: int = Profile.gold
	await _walk_up_to(ops)
	_world.talk_to(ops)
	_press_answer("Report")
	_check(Profile.is_mission_done(&"s3_scramble") and Profile.gold == gold + 500, "reported, for 500 gold")
	_world.world_hud.close_talk()
	await _frames(2)
	_check(_manager.get_planes().size() == 1, "and everyone it brought is gone again (%d left)" % _manager.get_planes().size())


func _a_raid_that_gets_through() -> void:
	var ops: OpenWorld.Person = _world.person_at("ops", "Manston")
	_world.talk_to(ops)
	_check(_press_answer("milk-train"), "Manston has its own trouble")
	_press_answer("I'll do it")
	await _board()
	var bomber: PlaneActor = null
	for slot: PilotSlot in _manager.get_roster():
		if slot.controller is BomberController:
			bomber = slot.plane
	_check(bomber != null, "the raider comes")
	var target: Vector3 = _world.world.airfield_named("Manston").runway_center()
	bomber.speed = 90.0
	bomber.teleport(Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), Vector3(target.x + 1200.0, MissionRunner.RAID_HEIGHT, target.z)))
	await _frames(720)
	_check(not _world.missions.is_active() and _failed_reason.contains("Manston"), "nobody stopped him: the mission is failed (%s)" % _failed_reason)
	_check(not Profile.is_mission_done(&"q_lone_raider"), "and can be tried again")
	await _frames(2)
	_check(_manager.get_planes().size() == 1, "the raider is taken away")
	await _land_at("Hawkinge")


func _the_workshop() -> void:
	var fitter: OpenWorld.Person = _world.person_at("mechanic", "Hawkinge")
	await _walk_up_to(fitter)
	_check(_world.world_hud.action_caption() == "TALK TO %s" % fitter.name.to_upper(), "the fitter is outside the hangar")
	_world.world_hud.press_action()
	var workshop: Button = _answer("workshop")
	_check(workshop != null and not workshop.disabled, "with the aeroplane on the station he will open the workshop")
	workshop.pressed.emit()
	await _frames(2)
	_check(_world.is_workshop_open() and not _world.hud.visible, "the workshop is open over the world")
	_check(not _world.pilot.can_walk, "and the pilot stands still while it is")
	_check(Profile.try_buy_card(&"gun_browning_m2") and Profile.equip_card(2, &"gun_browning_m2"), "a Browning .50 is bought and fitted to the left outer station")
	await _frames(2)
	_check(_plane.fitting_ids.has(&"gun_browning_m2") and _plane.visual.has_model_piece(&"GunL2_50"), "the aeroplane outside has it")
	_check(_plane.is_on_ground() and _plane.alive, "and is still standing on the apron")
	var done: Button = _world.find_child("BattleButton", true, false) as Button
	_check(done != null and done.text == "DONE", "DONE closes it")
	done.pressed.emit()
	await _frames(2)
	_check(not _world.is_workshop_open() and _world.hud.visible, "back in the world")


func _losing_the_aeroplane() -> void:
	await _board()
	_fly_at(_village("Wyebourne") + Vector3(0.0, 800.0, 0.0), Vector3.LEFT)
	await _frames(5)
	_plane._die(null)
	await _frames(30)
	_check(_world.mode == OpenWorld.Mode.FLYING or _world.mode == OpenWorld.Mode.ON_FOOT, "lost")
	await _frames(int(OpenWorld.RETURN_DELAY * 60.0) + 30)
	var hawkinge: Airfield = _world.world.airfield_named("Hawkinge")
	_check(_plane.alive and _plane.is_on_ground() and _plane.airfield_at(_plane.global_position) == hawkinge, "the pilot has another aeroplane, on the apron at Hawkinge")
	_check(_world.mode == OpenWorld.Mode.ON_FOOT and _world.pilot.global_position.distance_to(_plane.global_position) < OpenWorld.BOARD_REACH, "and is standing beside it")


# ---------------------------------------------------------------------------
# A pilot's hands and feet
# ---------------------------------------------------------------------------

func _frames(count: int) -> void:
	for _tick: int in range(count):
		await get_tree().physics_frame


## Stands the pilot (on foot) a couple of paces in front of [param person].
func _walk_up_to(person: OpenWorld.Person) -> void:
	if _world.mode == OpenWorld.Mode.FLYING:
		_world.get_out()
	var figure: Node3D = person.figure
	var place: Vector3 = person.position
	_world.pilot.stand_at(place + Basis(Vector3.UP, figure.rotation.y) * Vector3(0.0, 0.0, -2.0), figure.rotation.y + PI)
	await _frames(3)


func _board() -> void:
	if _world.mode == OpenWorld.Mode.FLYING:
		return
	_world.pilot.stand_at(_plane.global_position - _plane.global_transform.basis.x * 3.0, 0.0)
	await _frames(2)
	_world.board()
	await _frames(2)


## Puts the aeroplane in the air at [param place], flying along [param heading].
func _fly_at(place: Vector3, heading: Vector3) -> void:
	_plane.set_engine_running(true)
	_plane.set_gear_down(false)
	_plane.input.throttle = 0.75
	_plane.speed = 95.0
	_plane.teleport(Transform3D(Basis.looking_at(heading, Vector3.UP), place))
	_plane.throw(heading * 95.0)


## Brings the aeroplane down on the apron at [param site] (as if landed and
## taxied in) and gets out.
func _land_at(site: String) -> void:
	_plane.tow_home(_world.world.airfield_named(site).apron_transform())
	for tick: int in range(20):
		await get_tree().physics_frame
		if OS.get_cmdline_user_args().has("verbose=1") and tick % 4 == 0:
			print("  tick %d v=%s w=%s on_ground=%s weight=%.2f gap=%.2f engine=%s brake=%.2f stage=%d planes=%d" % [tick, str(_plane.velocity.snapped(Vector3.ONE * 0.01)),
					str(_plane.flight.angular_velocity.snapped(Vector3.ONE * 0.01)), _plane.is_on_ground(), _plane.flight.weight_on_ground, _plane.flight.ground_gap, _plane.is_engine_running(), _plane.flight.brake, _world.missions.stage, _manager.get_planes().size()])
	_check(_world.can_get_out(), "standing on the apron at %s, the pilot can get out (on ground %s, %.1f m/s, throttle %.2f, alive %s)" % [
			site, _plane.is_on_ground(), _plane.speed, _plane.input.throttle, _plane.alive])
	_world.get_out()
	await _frames(2)


func _village(village_name: String) -> Vector3:
	for village: Dictionary in _world.world.village_sites:
		if village["name"] == village_name:
			return village["position"]
	return Vector3.ZERO


func _answer(containing: String) -> Button:
	for button: Button in _world.world_hud.answers():
		if button.text.contains(containing):
			return button
	return null


func _has_answer(containing: String) -> bool:
	return _answer(containing) != null


func _press_answer(containing: String) -> bool:
	var button: Button = _answer(containing)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _finish() -> void:
	if _failures.is_empty():
		print("%d checks passed" % _checks)
		print("OPEN_WORLD_OK")
	else:
		for failure: String in _failures:
			print("FAIL: " + failure)
		print("OPEN_WORLD_FAILED")
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
