class_name MissionRunner
extends Node
## Runs the mission the pilot has taken: brings whatever it needs into the
## world, watches for what it asks to be done, says what to do next and
## where, and pays when it is reported.
##
## One mission at a time. It goes UNDERWAY when taken, REPORT when what it
## asked has been done (it then only wants telling to whoever is owed the
## news), and is finished by report(). It fails if the pilot loses their
## aeroplane, or if what it was meant to prevent happens; a failed mission
## can be taken again.

signal changed
signal failed(reason: String)
signal finished(mission: Dictionary)

enum Stage { NONE, UNDERWAY, REPORT }

## A place counts as flown over within this distance of it (m), and as
## reached, for a patrol, within this.
const OVER_WITHIN: float = 900.0
const PATROL_WITHIN: float = 7000.0
## A raid starts this far out to sea from what it is going for (m), at this
## height, in a vic this far apart.
const RAID_START: float = 21000.0
const RAID_HEIGHT: float = 2200.0
const RAID_SPACING: float = 90.0
const ESCORT_ABOVE: float = 500.0
## A storm made to order for the weather man is this far from him (m).
const STORM_AWAY: float = 9000.0
const STORM_STRENGTH: float = 0.5

const WINGMEN: Array[String] = ["Red Two", "Red Three", "Red Four", "Yellow One"]

var manager: WorldManager
var world: WorldBuilder
var weather: Weather

var active: Dictionary = {}
var stage: Stage = Stage.NONE
## Seconds spent in a storm so far, fighters still to shoot down, and so on.
var progress: float = 0.0
## True once the pilot has been in their aeroplane since taking the mission.
var boarded: bool = false

var _brought: Array[PilotSlot] = []
var _bombers: Array[PilotSlot] = []
var _raid_started: bool = false
var _patrol_met: bool = false
var _was_over: bool = false


func _ready() -> void:
	manager.takedown.connect(_on_takedown)
	manager.player_down.connect(_on_player_down)


# ---------------------------------------------------------------------------
# Taking, reporting, giving up
# ---------------------------------------------------------------------------

func is_active() -> bool:
	return stage != Stage.NONE


func accept(mission_id: StringName) -> bool:
	var mission: Dictionary = MissionBook.find(mission_id)
	if mission.is_empty() or is_active():
		return false
	active = mission
	stage = Stage.UNDERWAY
	progress = 0.0
	boarded = false
	_raid_started = false
	_patrol_met = false
	_was_over = false
	if MissionBook.text(mission, "kind") == "ferry":
		# There is nothing to do but arrive.
		stage = Stage.REPORT
	changed.emit()
	return true


## True if the active mission is ready to be reported to this person.
func can_report_to(kind: String, site: String) -> bool:
	if stage != Stage.REPORT:
		return false
	var owed: Array[String] = MissionBook.reports_to(active)
	return owed[0] == kind and owed[1] == site


## Finishes the mission and pays for it. Returns the reward (0 if it could
## not be reported).
func report() -> int:
	if stage != Stage.REPORT:
		return 0
	var mission: Dictionary = active
	var reward: int = int(MissionBook.number(mission, "reward"))
	Profile.finish_mission(MissionBook.id_of(mission), reward)
	_clear()
	finished.emit(mission)
	changed.emit()
	return reward


func abandon() -> void:
	if not is_active():
		return
	_clear()
	changed.emit()


func _fail(reason: String) -> void:
	if not is_active():
		return
	_clear()
	failed.emit(reason)
	changed.emit()


func _clear() -> void:
	for slot: PilotSlot in _brought:
		manager.remove_plane(slot)
	_brought.clear()
	_bombers.clear()
	active = {}
	stage = Stage.NONE
	progress = 0.0


# ---------------------------------------------------------------------------
# What the pilot is told
# ---------------------------------------------------------------------------

## One or two lines for the corner of the screen.
func task() -> String:
	if not is_active():
		return ""
	var title: String = MissionBook.text(active, "title").to_upper()
	if stage == Stage.REPORT:
		var owed: Array[String] = MissionBook.reports_to(active)
		var where: String = WorldBuilder.spoken(owed[1])
		if MissionBook.text(active, "kind") == "ferry":
			return "%s\nFly to %s, land, and report to operations" % [title, where]
		return "%s\nDone. Report to %s at %s" % [title, "operations" if owed[0] == "ops" else "the one who asked", where]
	match MissionBook.text(active, "kind"):
		"circuit":
			return "%s\nFly over %s" % [title, MissionBook.text(active, "over")]
		"patrol":
			if not _patrol_met:
				return "%s\nFly out to the patrol line over the Channel" % title
			return "%s\nShoot down the Messerschmitts: %d left" % [title, _enemies_left()]
		"intercept":
			if not _raid_started:
				return "%s\nGet to your aircraft" % title
			return "%s\nStop the bombers before they reach %s: %d left" % [title, WorldBuilder.spoken(MissionBook.text(active, "target")), _bombers_left()]
		"storm":
			return "%s\nFly inside a storm: %d of %d seconds recorded" % [title, floori(progress), roundi(MissionBook.number(active, "seconds"))]
	return title


## Where to go: {"position": Vector3, "label": String}, or empty.
func waypoint() -> Dictionary:
	if not is_active():
		return {}
	if stage == Stage.REPORT:
		var owed: Array[String] = MissionBook.reports_to(active)
		var place: Vector3 = _site_position(owed[1])
		return {"position": place, "label": WorldBuilder.spoken(owed[1])}
	match MissionBook.text(active, "kind"):
		"circuit":
			return {"position": _site_position(MissionBook.text(active, "over")) + Vector3.UP * 300.0, "label": MissionBook.text(active, "over")}
		"patrol":
			if not _patrol_met:
				var area: Vector3 = active["area"]
				return {"position": area, "label": "Patrol line"}
		"intercept":
			for slot: PilotSlot in _bombers:
				if not slot.out and is_instance_valid(slot.plane):
					return {"position": slot.plane.global_position, "label": "Raid"}
		"storm":
			var storm: Weather.Storm = weather.nearest_storm(_player().global_position) if weather != null else null
			if storm != null:
				return {"position": Vector3(storm.x, 1500.0, storm.z), "label": "Storm"}
	return {}


# ---------------------------------------------------------------------------
# Watching it happen
# ---------------------------------------------------------------------------

## The pilot has climbed into their aeroplane.
func on_boarded() -> void:
	if not is_active():
		return
	boarded = true
	if stage == Stage.UNDERWAY and MissionBook.text(active, "kind") == "intercept" and not _raid_started:
		_start_raid()
	if stage == Stage.UNDERWAY and MissionBook.text(active, "kind") == "storm" and weather != null:
		# If the sky is clear, one is building not far away.
		var near: Weather.Storm = weather.nearest_storm(_player().global_position)
		var away: float = INF if near == null else near.distance_to(_player().global_position)
		if away > STORM_AWAY * 2.0:
			weather.brew_storm_at(_player().global_position + Vector3(-STORM_AWAY * 0.7, 0.0, STORM_AWAY * 0.7))
		changed.emit()


func _physics_process(delta: float) -> void:
	if stage != Stage.UNDERWAY:
		return
	var plane: PlaneActor = _player()
	if plane == null or not plane.alive:
		return
	match MissionBook.text(active, "kind"):
		"circuit":
			var over: Vector3 = _site_position(MissionBook.text(active, "over"))
			var flying: bool = boarded and not plane.is_on_ground()
			if flying and Vector2(over.x - plane.global_position.x, over.z - plane.global_position.z).length() < OVER_WITHIN:
				_done()
		"patrol":
			var area: Vector3 = active["area"]
			if not _patrol_met and boarded and Vector2(area.x - plane.global_position.x, area.z - plane.global_position.z).length() < PATROL_WITHIN:
				_meet_patrol(area)
			elif _patrol_met and _enemies_left() == 0:
				_done()
		"intercept":
			if _raid_started and _bombers_left() == 0:
				_done()
		"storm":
			if weather != null and boarded and not plane.is_on_ground() and weather.storm_at(plane.global_position) >= STORM_STRENGTH:
				var before: int = floori(progress)
				progress += delta
				if floori(progress) != before:
					changed.emit()
				if progress >= MissionBook.number(active, "seconds"):
					_done()


func _done() -> void:
	stage = Stage.REPORT
	changed.emit()


func _enemies_left() -> int:
	var left: int = 0
	for slot: PilotSlot in _brought:
		if slot.team == Teams.Id.TEAM_RED and not slot.out:
			left += 1
	return left


func _bombers_left() -> int:
	var left: int = 0
	for slot: PilotSlot in _bombers:
		if not slot.out:
			left += 1
	return left


## Fighters over the patrol line, coming the other way.
func _meet_patrol(area: Vector3) -> void:
	_patrol_met = true
	var fighter: PlaneData = GameCatalog.find_plane(&"bf109")
	var toward_player: Vector3 = _player().global_position - area
	toward_player.y = 0.0
	var heading: Basis = Basis.looking_at(toward_player.normalized() if toward_player.length() > 1.0 else Vector3.LEFT, Vector3.UP)
	for index: int in range(int(MissionBook.number(active, "fighters"))):
		var place: Vector3 = area + heading * Vector3((float(index) - 0.5) * 140.0, 250.0, 2500.0)
		_brought.append(manager.add_fighter(fighter, Teams.Id.TEAM_RED, "Jagdflieger %d" % (index + 1), Transform3D(heading, place), MissionBook.number(active, "enemy_skill")))
	changed.emit()


## Bombers in a vic out over the sea, making for the target; their escort
## above and behind; and the rest of the squadron on the runway.
func _start_raid() -> void:
	_raid_started = true
	var field: Airfield = world.airfield_named(MissionBook.text(active, "target"))
	var target: Vector3 = field.runway_center()
	# They come in from the sea: east, and a little south.
	var from: Vector3 = Vector3(0.92, 0.0, 0.39).normalized()
	var start: Vector3 = target + from * RAID_START + Vector3.UP * (RAID_HEIGHT - target.y)
	var heading: Basis = Basis.looking_at(-from, Vector3.UP)
	var over_target: Vector3 = Vector3(target.x, RAID_HEIGHT, target.z)
	var beyond: Vector3 = over_target - from * 30000.0
	var bomber: PlaneData = GameCatalog.find_plane(&"he111")
	var fighter: PlaneData = GameCatalog.find_plane(&"bf109")
	for index: int in range(int(MissionBook.number(active, "bombers"))):
		# The leader, then one off each wing and back.
		var rank: int = ceili(float(index) / 2.0)
		var side: float = 0.0 if index == 0 else (1.0 if index % 2 == 1 else -1.0)
		var offset: Vector3 = heading * Vector3(side * RAID_SPACING * float(rank), 0.0, RAID_SPACING * float(rank))
		var route: Array[Vector3] = [over_target + offset, beyond + offset]
		var slot: PilotSlot = manager.add_bomber(bomber, Teams.Id.TEAM_RED, "Heinkel %d" % (index + 1), Transform3D(heading, start + offset), route)
		(slot.controller as BomberController).arrived.connect(_on_bomber_arrived)
		_bombers.append(slot)
		_brought.append(slot)
	for index: int in range(int(MissionBook.number(active, "escorts"))):
		var place: Vector3 = start + heading * Vector3((float(index) - 0.5) * 220.0, ESCORT_ABOVE, 500.0)
		_brought.append(manager.add_fighter(fighter, Teams.Id.TEAM_RED, "Escort %d" % (index + 1), Transform3D(heading, place), MissionBook.number(active, "enemy_skill")))
	var own: PlaneData = GameCatalog.find_plane(GameCatalog.STARTER_PLANE_ID)
	for index: int in range(int(MissionBook.number(active, "wingmen"))):
		_brought.append(manager.add_wingman(own, WINGMEN[index % WINGMEN.size()], 0.55))
	changed.emit()


func _on_bomber_arrived(_plane: PlaneActor) -> void:
	if stage == Stage.UNDERWAY and MissionBook.text(active, "kind") == "intercept":
		_fail("The bombers got through to %s." % WorldBuilder.spoken(MissionBook.text(active, "target")))


func _on_takedown(_victim: PilotSlot, _killer: PilotSlot) -> void:
	if is_active():
		changed.emit()


func _on_player_down() -> void:
	_fail("You did not come back from it.")


func _player() -> PlaneActor:
	return manager.local_slot().plane


## Where an airfield or a village is, by name.
func _site_position(site: String) -> Vector3:
	var field: Airfield = world.airfield_named(site)
	if field != null:
		return field.runway_center()
	return world.village_position(site)
