extends Node
## The open world's life, checked by a scripted pilot standing at Hawkinge:
##   - the places: seven towns, fifteen landmarks, farms, villages with
##     streets; the stations' perimeter track and pans;
##   - the screen: the ground crew's panel and the guidance line sit along
##     the top in the world, not in the middle; the map opens, zooms, shows
##     every place, and closes;
##   - the squadron's traffic: aircraft stand on every station's pans; two
##     flights are in the air at the start; one sent off from Hawkinge taxis
##     out along the track, takes off and climbs away; one put on final lands
##     on its wheels, rolls out, taxis in and is parked on a pan;
##   - the people: ground crew at work on the parked aircraft, airmen walking
##     about the station, pilots at readiness;
##   - the events: a section jumped by 109s calls for help on the radio; the
##     pilot answers, a marker shows the fight, the 109s are shot down, the
##     call is resolved with thanks and gold, and the aeroplanes are cleared
##     away; a raider that reaches its target fails its call.
## Prints WORLD_LIFE_OK on success.

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _world: OpenWorld


func _ready() -> void:
	Profile.persistence_enabled = false
	Profile.reset_to_new_profile(false)
	GameSession.match_seed = 11
	GameSession.world_traffic = true
	_world = (load(GameSession.SCENE_WORLD) as PackedScene).instantiate() as OpenWorld
	add_child(_world)
	_run.call_deferred()


func _run() -> void:
	await _frames(10)
	# The background events would otherwise start at their own time.
	_world.events.postpone(1.0e9)
	_the_places()
	await _the_screen()
	await _the_traffic()
	await _the_people()
	await _the_events()
	_finish()


func _the_places() -> void:
	var world: WorldBuilder = _world.world
	_check(world.towns.size() == 7, "seven towns (%d)" % world.towns.size())
	var city: int = 0
	for town: WorldBuilder.Site in world.towns:
		if town.kind == "city":
			city += 1
		_check(not world.streets_of(town.name).is_empty(), "%s has streets" % town.name)
	_check(city == 1, "one of them a cathedral city")
	_check(world.landmarks.size() == 15, "fifteen landmarks (%d)" % world.landmarks.size())
	var kinds: Dictionary[String, bool] = {}
	for mark: WorldBuilder.Site in world.landmarks:
		kinds[mark.kind] = true
	_check(kinds.size() == 8, "of eight kinds: radar, lighthouses, a castle, Martello towers, windmills and more (%s)" % str(kinds.keys()))
	_check(world.farms.size() >= 25, "farms across the country (%d)" % world.farms.size())
	_check(world.building_count > 1000, "over a thousand buildings (%d)" % world.building_count)
	for village: Dictionary in world.village_sites:
		_check(not world.streets_of(str(village["name"])).is_empty(), "%s has a street" % village["name"])
	var hawkinge: Airfield = world.airfield_named("Hawkinge")
	_check(hawkinge.pan_count() == 10, "every station has ten dispersal pans (%d)" % hawkinge.pan_count())
	var on_track: Vector3 = hawkinge.to_global(Vector3(240.0, 0.0, 0.0))
	_check(hawkinge.contains(on_track) and hawkinge.is_on_runway(on_track), "the perimeter track is part of the airfield and hard standing")
	var grass: Vector3 = hawkinge.to_global(Vector3(120.0, 0.0, -300.0))
	_check(hawkinge.contains(grass) and not hawkinge.is_on_runway(grass), "and the grass between is grass")
	_check(hawkinge.find_child("StationDetail", false, false) != null, "hangars, watch office, huts and the rest are built")


func _the_screen() -> void:
	var hud: Hud = _world.hud
	var service: Control = hud.get_node("Root/ServicePanel") as Control
	_check(service.anchor_top == 0.0 and service.offset_top < 200.0, "in the world the ground crew's panel sits along the top (at %.0f)" % service.offset_top)
	var guidance: Control = hud.get_node("%SubMessage") as Control
	_check(guidance.anchor_top == 0.0 and guidance.offset_top < 100.0, "and so does the line of guidance")
	_check(_world.world_hud.map_button.visible, "there is a MAP button")
	_world.world_hud.map_button.pressed.emit()
	await _frames(3)
	var map: WorldMap = _world.world_hud.map
	_check(map.visible and not _world.hud.visible and _world.is_map_open(), "it opens the map over everything")
	_check(map.size.x > 1000.0 and map.size.y > 600.0, "full screen (%s)" % str(map.size))
	_check(not _world.pilot.can_walk, "and the pilot stands still while it is open")
	var before: float = map.span()
	map.zoom_by(2.0)
	_check(map.span() < before * 0.6, "it zooms in")
	map.zoom_by(0.1)
	_check(map.span() > before, "and out")
	var hawkinge: Airfield = _world.world.airfield_named("Hawkinge")
	map.centre_on_pilot()
	var at: Vector2 = map.to_screen(Vector2(hawkinge.global_position.x, hawkinge.global_position.z))
	_check(Rect2(Vector2.ZERO, map.size).has_point(at), "centred on the pilot, home is on it")
	map.close()
	await _frames(2)
	_check(not map.visible and _world.hud.visible, "CLOSE closes it")


func _the_traffic() -> void:
	var traffic: TrafficDirector = _world.traffic
	for field: Airfield in _world.world.airfields:
		_check(traffic.parked_at(field).size() >= 2, "aircraft stand on %s's pans (%d)" % [field.site_name, traffic.parked_at(field).size()])
	_check(traffic.live_count() == 2, "two flights are in the air from the start (%d)" % traffic.live_count())
	var airborne: int = 0
	for slot: PilotSlot in traffic.live_slots():
		if not slot.plane.is_on_ground():
			airborne += 1
	_check(airborne == 2, "really flying")
	var hawkinge: Airfield = _world.world.airfield_named("Hawkinge")
	var parked_before: int = traffic.parked_at(hawkinge).size()
	var slot: PilotSlot = traffic.depart(hawkinge)
	_check(slot != null and slot.controller is TrafficPilot, "one is sent off from Hawkinge")
	if slot == null:
		return
	_check(traffic.parked_at(hawkinge).size() == parked_before - 1, "its pan is empty")
	var pilot: TrafficPilot = slot.controller as TrafficPilot
	var plane: PlaneActor = slot.plane
	var start: Vector3 = plane.global_position
	await _frames(240)
	_check(pilot.phase == TrafficPilot.Phase.TAXI_OUT and plane.global_position.distance_to(start) > 30.0, "it taxis out (%.0f m)" % plane.global_position.distance_to(start))
	_check(plane.is_engine_running(), "engine running")
	var waited: int = 0
	while pilot.phase == TrafficPilot.Phase.TAXI_OUT and waited < 60 * 150:
		await get_tree().physics_frame
		waited += 1
	_check(pilot.phase == TrafficPilot.Phase.TAKEOFF, "and lines up on the runway")
	var line_up: Vector2 = hawkinge.runway_coordinates(plane.global_position)
	_check(absf(line_up.x) < 6.0 and line_up.y < 80.0, "at its start, on the centre line (%s)" % str(line_up))
	waited = 0
	while plane.is_on_ground() and waited < 60 * 40:
		await get_tree().physics_frame
		waited += 1
	_check(not plane.is_on_ground() and plane.alive, "it takes off (%.0f s)" % (float(waited) / 60.0))
	await _frames(1500)
	_check(plane.alive and plane.global_position.y - hawkinge.surface_y() > 100.0 and not plane.is_gear_down(), "and climbs away with its wheels up (%.0f m)" % (plane.global_position.y - hawkinge.surface_y()))
	# Then home: put on a three-kilometre final, it lands and taxis in.
	pilot.put_on_final(3000.0)
	var parked: Array[bool] = [false]
	var landed_on_wheels: Array[bool] = [false]
	pilot.parked.connect(func(_p: TrafficPilot, _f: Airfield, _n: int) -> void: parked[0] = true)
	plane.touched_down.connect(func(_p: PlaneActor, _sink: float, wheels: bool) -> void: landed_on_wheels[0] = wheels)
	waited = 0
	while not parked[0] and plane.alive and waited < 60 * 260:
		await get_tree().physics_frame
		waited += 1
	_check(landed_on_wheels[0], "it lands on its wheels")
	_check(parked[0], "rolls out, taxis in and parks on a pan (%.0f s after joining final)" % (float(waited) / 60.0))
	await _frames(5)
	_check(not traffic.live_slots().has(slot), "and stands there as a parked aircraft again")


func _the_people() -> void:
	_world.pilot.stand_at(_world.world.airfield_named("Hawkinge").apron_transform().origin + Vector3(20.0, 0.0, 0.0), 0.0)
	await _frames(90)
	var people: Array = _world.crowd.at_station("Hawkinge")
	var working: int = 0
	var walking: int = 0
	var pilots: int = 0
	for person: Variant in people:
		var walker: Walker = person as Walker
		if walker == null:
			continue
		if walker.working:
			working += 1
		elif walker.stops.size() > 1:
			walking += 1
		else:
			pilots += 1
	_check(working >= 4, "ground crew are at work on the parked aircraft (%d)" % working)
	_check(walking >= 4, "airmen walk about the station (%d)" % walking)
	_check(pilots >= 3, "and some stand about, pilots at readiness among them (%d)" % pilots)
	var someone: Walker = null
	for person: Variant in people:
		var walker: Walker = person as Walker
		if walker != null and walker.stops.size() > 1:
			someone = walker
	# An aircraft leaving its pan moves only the ground crew.
	_world.traffic.depart(_world.world.airfield_named("Hawkinge"))
	await _frames(70)
	_check(is_instance_valid(someone), "an aircraft leaving does not send the airmen away")
	var before: Vector3 = someone.global_position
	await _frames(600)
	_check(someone.global_position.distance_to(before) > 1.0, "they do walk")
	var field: Airfield = _world.world.airfield_named("Hawkinge")
	_check(absf(someone.global_position.y - field.ground_y(someone.global_position)) < 0.1, "on the ground")
	_check(_world.crowd.at_station("BigginHill").is_empty() and _world.crowd.count() > 0, "nobody is put about where the pilot cannot see them (Biggin Hill is 40 km off)")


func _the_events() -> void:
	var events: EventDirector = _world.events
	var gold: int = Profile.gold
	var fight: EventDirector.Happening = events.start("dogfight")
	if not fight.calls:
		# This one did not call: start another that does.
		fight.calls = true
		_world.world_hud.radio(fight.title, fight.text, events.answer)
	await _frames(3)
	_check(fight.friends.size() == 2 and fight.enemies.size() >= 2, "a section of ours and some 109s, fighting (%d, %d)" % [fight.friends.size(), fight.enemies.size()])
	_check(_world.world_hud.is_radio_asking(), "there is a call on the radio, to answer or ignore")
	_check(fight.text.contains("over "), "saying where (%s)" % fight.text)
	_world.world_hud.answer_radio()
	await _frames(3)
	_check(fight.answered and _world.world_hud.event_marker.shown, "answered, a marker shows the fight")
	for enemy: PilotSlot in fight.enemies:
		enemy.plane._die(_world.plane)
	await _frames(5)
	_check(fight.done and Profile.gold == gold + EventDirector.REWARDS["dogfight"], "the 109s down, it is over and pays %d gold" % (Profile.gold - gold))
	_check(_world.world_hud.is_radio_open() and not _world.world_hud.is_radio_asking(), "with thanks on the radio")
	# Nobody near: the fight's aeroplanes are taken away.
	_world.pilot.stand_at(_world.world.airfield_named("BigginHill").apron_transform().origin + Vector3(20.0, 0.0, 0.0), 0.0)
	await _frames(5)
	_check(events.current == null, "and cleared away once nobody can see")
	var raid: EventDirector.Happening = events.start("raider")
	events.answer()
	var bomber: PlaneActor = raid.enemies[0].plane
	bomber.teleport(Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), raid.target + Vector3(1100.0, 1800.0, 0.0)))
	await _frames(900)
	_check(raid.done and raid.text.contains(raid.target_name), "a raider that gets through fails its call (%s)" % raid.text)


func _frames(count: int) -> void:
	for _tick: int in range(count):
		await get_tree().physics_frame


func _finish() -> void:
	if _failures.is_empty():
		print("%d checks passed" % _checks)
		print("WORLD_LIFE_OK")
	else:
		for failure: String in _failures:
			print("FAIL: " + failure)
		print("WORLD_LIFE_FAILED")
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
