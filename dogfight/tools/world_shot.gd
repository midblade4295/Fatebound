extends Node
## Development tool: pictures of the open world in a few set situations.
##
##   godot --rendering-method mobile --path . res://tools/WorldShot.tscn -- shot=<what> out=/tmp/shot.png [frames=N]
##
## what: start (on foot beside the aeroplane), talk (the operations officer's
## briefing), storm (in the cockpit inside a storm), raid (behind the
## Heinkels with their escort), workshop (the fitter's workshop),
## country (flying over the countryside).

var _world: OpenWorld
var _shot: String = "start"
var _out: String = "/tmp/world_shot"
var _frames: int = 150
var _frame: int = 0
## shot=view: a free camera at [_eye] looking at [_target] (world axes).
var _eye: Vector3 = Vector3.ZERO
var _target: Vector3 = Vector3.ZERO


func _vector(text: String) -> Vector3:
	var parts: PackedStringArray = text.split(",")
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


func _ready() -> void:
	Profile.persistence_enabled = false
	Profile.reset_to_new_profile(false)
	GameSession.match_seed = 7
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("shot="):
			_shot = argument.trim_prefix("shot=")
		elif argument.begins_with("out="):
			_out = argument.trim_prefix("out=")
		elif argument.begins_with("eye="):
			_eye = _vector(argument.trim_prefix("eye="))
			_shot = "view"
		elif argument.begins_with("target="):
			_target = _vector(argument.trim_prefix("target="))
		elif argument.begins_with("frames="):
			_frames = int(argument.trim_prefix("frames="))
	_world = (load(GameSession.SCENE_WORLD) as PackedScene).instantiate() as OpenWorld
	add_child(_world)


func _process(_delta: float) -> void:
	_frame += 1
	if _frame == 20:
		_set_up()
	if _frame == _frames:
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.save_png(_out)
		print("saved ", _out)
		get_tree().quit()


func _set_up() -> void:
	var plane: PlaneActor = _world.world_manager.local_slot().plane
	match _shot:
		"view":
			_world.world_hud.visible = false
			_world.hud.visible = false
			var camera: Camera3D = Camera3D.new()
			camera.far = 40000.0
			camera.fov = 60.0
			add_child(camera)
			camera.global_position = _eye
			camera.look_at(_target, Vector3.UP)
			camera.current = true
			# The countryside grows round wherever the camera is.
			_world.pilot.stand_at(_eye, 0.0)
		"map":
			_world.open_map()
		"radio":
			_world.events.start("dogfight").calls = true
			var happening: EventDirector.Happening = _world.events.current
			_world.world_hud.radio(happening.title, happening.text, _world.events.answer)
		"traffic":
			var flying: PilotSlot = _world.traffic.live_slots()[0]
			_world.chase_camera.set_target(flying.plane)
			_world.chase_camera.camera.current = true
			_world.chase_camera.snap_to_target()
		"landing":
			var hawkinge: Airfield = _world.world.airfield_named("Hawkinge")
			var lander: PilotSlot = _world.traffic.depart(hawkinge)
			(lander.controller as TrafficPilot).put_on_final(900.0)
			_world.chase_camera.set_target(lander.plane)
			_world.chase_camera.camera.current = true
			_world.chase_camera.snap_to_target()
			_world.hud.visible = false
		"crew":
			var station: Airfield = _world.world.airfield_named("Hawkinge")
			var parked: Transform3D = _world.traffic.parked_at(station)[0][0]
			_world.pilot.stand_at(parked.origin + parked.basis * Vector3(9.0, 0.0, -14.0), 0.0)
			var camera: Camera3D = Camera3D.new()
			camera.far = 20000.0
			add_child(camera)
			var flat: Basis = Basis(Vector3.UP, parked.basis.get_euler().y)
			camera.global_position = parked.origin + flat * Vector3(10.0, 3.5, -13.0)
			camera.look_at(parked.origin + Vector3(0.0, 1.0, 0.0), Vector3.UP)
			camera.current = true
			_world.world_hud.visible = false
			_world.hud.visible = false
		"start":
			_world.foot_camera.yaw = plane.global_transform.basis.get_euler().y + 0.5
		"talk":
			var ops: OpenWorld.Person = _world.person_at("ops", "Hawkinge")
			var figure: Node3D = ops.figure
			var place: Vector3 = ops.position
			_world.pilot.stand_at(place + Basis(Vector3.UP, figure.rotation.y) * Vector3(0.0, 0.0, -2.2), figure.rotation.y + PI)
			_world.foot_camera.follow(_world.pilot)
			_world.foot_camera.yaw = figure.rotation.y + PI + 0.35
			_world.talk_to(ops)
			for button: Button in _world.world_hud.answers():
				if button.text.contains("Know your sector"):
					button.pressed.emit()
		"workshop":
			_world.open_workshop()
		"storm", "raid", "country":
			_world.pilot.stand_at(plane.global_position - plane.global_transform.basis.x * 3.0, 0.0)
			if _shot == "raid":
				Profile.finish_mission(&"s1_know_your_sector", 0)
				Profile.finish_mission(&"s2_channel_patrol", 0)
				_world.missions.accept(&"s3_scramble")
			elif _shot == "storm":
				Profile.finish_mission(&"s1_know_your_sector", 0)
				_world.missions.accept(&"q_storm_professor")
			_world.board()
			var place: Vector3
			var heading: Vector3 = Vector3.FORWARD
			if _shot == "storm":
				var storm: Weather.Storm = _world.world_manager.weather.brew_storm_at(plane.global_position + Vector3(-9000.0, 0.0, 6000.0))
				place = Vector3(storm.x + storm.radius * 0.55, 1600.0, storm.z)
			elif _shot == "raid":
				var leader: PlaneActor = null
				for slot: PilotSlot in _world.world_manager.get_roster():
					if slot.controller is BomberController:
						leader = slot.plane
						break
				heading = -leader.global_transform.basis.z
				place = leader.global_position - heading * 260.0 + Vector3(-30.0, 40.0, 0.0)
				# The bombers are slower: give them the same speed for the picture.
				for slot: PilotSlot in _world.world_manager.get_roster():
					if slot.controller is BomberController:
						(slot.controller as BomberController).throttle = 1.0
			else:
				place = Vector3(-9000.0, 700.0, 18000.0)
			plane.set_engine_running(true)
			plane.set_gear_down(false)
			plane.input.throttle = 0.55 if _shot == "raid" else 0.8
			plane.speed = 95.0 if _shot != "raid" else 88.0
			plane.teleport(Transform3D(Basis.looking_at(heading, Vector3.UP), place))
			plane.throw(heading * plane.speed)
			_world.chase_camera.snap_to_target()
