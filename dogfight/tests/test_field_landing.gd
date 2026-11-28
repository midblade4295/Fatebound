extends Node
## Coming down away from home, three times over by a scripted player:
##   1. A good landing in a field. The plane is in one piece and its wheels
##      are on the ground that is drawn; there is no ground crew, only a fee
##      to be towed home. Paid, the plane is on its own airfield as it was,
##      and the landing menu opens.
##   2. Wheels up in a field. It slides to a stop, is towed home on its
##      belly, and is jacked up and mended there.
##   3. Down in a field with nothing to pay with: the tow is refused, and the
##      plane is abandoned.
## Meanwhile a plane with nobody flying it is sent into the cliffs from the
## sea, which does destroy it.
## The bots are stood down: this is about the rules, not the fighting.
## Prints FIELD_LANDING_OK on success.

enum Step { SET_UP, LANDING, DOWN, MENU, HOME, MENDING, DONE }

const GOLD_AT_START: int = 1000

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0
var _arena: Node
var _manager: MatchManager5v5
var _hud: Hud
var _player: PlaneActor
var _into_the_cliff: PlaneActor
var _cliff_death: Vector3 = Vector3.INF
var _step: Step = Step.SET_UP
var _step_time: float = 0.0
var _sortie: int = 0
var _field_spot: Vector3 = Vector3.ZERO
var _touchdowns: int = 0
var _serviced: int = 0
var _gold_before: int = 0
var _bounty_before: int = 0
var _fuel_before: float = 0.0
var _damage_before: float = 0.0
var _cost: int = 0


func _ready() -> void:
	Profile.persistence_enabled = false
	Profile.reset_to_new_profile(false)
	Profile.gold = GOLD_AT_START
	GameSession.local_player_enabled = true
	GameSession.ground_start = true
	GameSession.bot_skill = 0.0
	_start_sortie()


func _start_sortie() -> void:
	if _arena != null:
		remove_child(_arena)
		_arena.queue_free()
	_sortie += 1
	GameSession.match_seed = 40 + _sortie
	_arena = (load(GameSession.SCENE_ARENA) as PackedScene).instantiate()
	add_child(_arena)
	_manager = _arena.get_node("MatchManager") as MatchManager5v5
	_hud = _arena.get_node("HUD") as Hud
	_player = _manager.local_slot().plane
	_into_the_cliff = null
	for slot: PilotSlot in _manager.get_roster():
		if slot.controller is SquadAIController:
			slot.controller.queue_free()
			slot.controller = null
			if _into_the_cliff == null and slot.team != _player.team:
				_into_the_cliff = slot.plane
	_touchdowns = 0
	_serviced = 0
	_player.touched_down.connect(func(_plane: PlaneActor, _sink: float, _on_wheels: bool) -> void: _touchdowns += 1)
	_player.serviced.connect(func(_plane: PlaneActor) -> void: _serviced += 1)
	_step = Step.SET_UP
	_step_time = 0.0


func _physics_process(delta: float) -> void:
	if _step == Step.DONE or _manager == null:
		return
	_step_time += delta
	if _manager.phase == MatchManager5v5.Phase.COUNTDOWN:
		return
	match _step:
		Step.SET_UP:
			_set_up()
		Step.LANDING:
			_player.input.throttle = 0.0
			# Hold the nose up as it settles, as a pilot does.
			_player.input.steer = Vector2(0.0, 0.35 if not _player.is_on_ground() else 0.6)
			if _sortie == 1 and _into_the_cliff != null and not _into_the_cliff.alive and not _cliff_death.is_finite():
				_cliff_death = _into_the_cliff.global_position
			if _manager.can_recover():
				_next(Step.DOWN)
			elif not _player.alive or _step_time > 60.0:
				_check(false, "sortie %d: the plane never came to rest in the field (alive %s, speed %.1f, on ground %s, height %.1f)" % [
						_sortie, _player.alive, _player.speed, _player.is_on_ground(), _player.height_above_surface()])
				_finish()
		Step.DOWN:
			# The menu waits a moment for the plane to be properly still.
			if _step_time > Hud.RECOVERY_MENU_DELAY + 0.5:
				_check_down()
		Step.HOME:
			# (A moment for the screen to catch up with where the plane is.)
			if _step_time > 1.0:
				_check_home()
		Step.MENDING:
			if _serviced >= 1:
				_check(_player.gear_usable() and not _player.needs_repair(), "at home the ground crew jack it up and mend it")
				var stand: float = rad_to_deg(_player.pitch)
				_check(stand > 9.0 and stand < 15.0, "and it stands on its wheels again (%.1f degrees nose-up)" % stand)
				_check(_manager.cash_out() and _manager.outcome == MatchManager5v5.Outcome.HOME, "and the pilot can cash out")
				Profile.gold = 20
				_start_sortie()
			elif _step_time > 60.0:
				_check(false, "the wreck was never mended at home")
				_finish()


# ---------------------------------------------------------------------------

## One kill for a bounty, some damage, and then the player is put on a short
## final approach to a field a long way from either airfield.
func _set_up() -> void:
	var map: GroundMap = _player.ground_map
	_check(map != null, "there is land to come down on")
	_field_spot = _find_a_field(map)
	_check(_field_spot.is_finite() and _player.airfield_at(_field_spot) == null and map.is_land(_field_spot.x, _field_spot.z),
			"a field well away from the airfields (%.0f, %.0f)" % [_field_spot.x, _field_spot.z])
	if _sortie < 3:
		for slot: PilotSlot in _manager.get_roster():
			if slot.team != _player.team and slot.plane != _into_the_cliff:
				slot.plane._die(_player)
				break
		_check(_manager.bounty == 100, "one kill: a bounty of 100")
	if _sortie == 1 and _into_the_cliff != null:
		# Nobody at the controls, low over the sea, flying at the cliffs.
		var coast: float = map.coast_x(0.0)
		_into_the_cliff.speed = 80.0
		_into_the_cliff.teleport(Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), Vector3(coast + 500.0, 30.0, 0.0)))
		_into_the_cliff.set_engine_running(true)
		_into_the_cliff.input.throttle = 0.7
	_player._spawn_shield = 0.0
	_player.apply_damage(_player.stats.max_hp * PlaneActor.PART_STRENGTH[PlaneActor.Part.FUSELAGE] * 0.3, null, PlaneActor.Part.FUSELAGE)
	_player.set_engine_running(true)
	_player.set_gear_down(_sortie != 2)
	_player.input.throttle = 0.0
	_player.throttle = 0.0
	_player.speed = (_player.stats.landing_stall_speed if _sortie != 2 else _player.stats.stall_speed) * 1.12
	var direction: Vector3 = Vector3.FORWARD
	_player.teleport(Transform3D(Basis.looking_at(direction, Vector3.UP) * Basis.from_euler(Vector3(deg_to_rad(8.0), 0.0, 0.0)), _field_spot + Vector3.UP * 12.0))
	_player.gear_deploy = 1.0 if _sortie != 2 else 0.0
	_player.global_position.y -= _player.height_above_ground() - 0.7
	_player.throw(direction * _player.speed + Vector3.DOWN * 1.2)
	_player.fuel = 0.5
	_check(not _manager.can_recover() and not _manager.can_service(), "in the air there is no menu of any kind")
	_next(Step.LANDING)


## Level-ish ground with room to roll, off the airfields and inland.
func _find_a_field(map: GroundMap) -> Vector3:
	for east: int in range(0, 12):
		for south: int in range(-6, 7):
			var x: float = -2600.0 + float(east) * 180.0
			var z: float = float(south) * 150.0
			var flat: bool = true
			# Flat all the way along where it will run.
			for ahead: int in range(0, 9):
				var spot_z: float = z - float(ahead) * 60.0
				if not map.is_land(x, spot_z) or map.slope(x, spot_z, 20.0) > deg_to_rad(2.2) or _player.airfield_at(Vector3(x, 0.0, spot_z)) != null:
					flat = false
					break
			if flat:
				return Vector3(x, map.height(x, z), z)
	return Vector3.INF


func _check_down() -> void:
	var what: String = "a wheels-up arrival" if _sortie == 2 else "a landing"
	_check(_player.alive and _touchdowns >= 1, "%s in a field does not destroy the plane" % what)
	_check(_player.is_down_in_the_country() and _player.airfield_at(_player.global_position) == null, "it is down in the country, on no airfield")
	_check(not _player.is_parked_at_home() and not _manager.can_service(), "there is no ground crew out here: nothing to repair, refuel or cash out")
	_check(not (_hud.get_node("Root/ServicePanel") as Control).visible, "so no landing menu")
	if _sortie == 1:
		_check(_player.gear_usable() and not _player.is_propeller_broken(), "a gentle landing in a field leaves the undercarriage and the propeller alone")
		# The wheels are on the land that is drawn, not near it.
		var contacts: Array[Vector3] = _player.visual.undercarriage_contacts()
		for index: int in range(contacts.size()):
			var wheel: Vector3 = _player.global_transform * contacts[index]
			var ground: float = _player._land_height(wheel, wheel.y)
			_check(absf(wheel.y - ground) < 0.08, "its %s is on the ground (%.2f m off it)" % ["main wheel" if index == 0 else "tail wheel", wheel.y - ground])
		var stand: float = rad_to_deg(_player.pitch)
		_check(stand > 7.0 and stand < 17.0, "and it sits on its tail wheel as the field slopes (%.1f degrees nose-up)" % stand)
	elif _sortie == 2:
		_check(not _player.is_gear_down() and _player.is_propeller_broken(), "wheels up, it slid in on its belly and bent the propeller")
	_cost = _manager.recovery_cost()
	var away: Vector3 = _player.global_position - _player.home_airfield().runway_center()
	var kilometres: float = Vector2(away.x, away.z).length() / 1000.0
	_check(_cost == _player.recovery_cost() and absi(_cost - (PlaneActor.RECOVERY_PRICE + roundi(float(PlaneActor.RECOVERY_PRICE_PER_KM) * kilometres))) <= 3 and _cost > PlaneActor.RECOVERY_PRICE,
			"being fetched %.1f km home costs %d gold" % [kilometres, _cost])
	var panel: Control = _hud.get_node("Root/RecoveryPanel") as Control
	var tow: Button = panel.find_child("TowButton", true, false) as Button
	var abandon: Button = panel.find_child("AbandonButton", true, false) as Button
	_check(panel.visible and tow != null and abandon != null, "the screen offers a tow home, or to abandon the plane")
	_gold_before = Profile.gold
	_bounty_before = _manager.bounty
	_fuel_before = _player.fuel
	_damage_before = _player.part_damage[PlaneActor.Part.FUSELAGE]
	if _sortie == 3:
		_check(_cost > _manager.funds() and tow.disabled, "with %d gold the tow cannot be afforded, and the button says so" % _manager.funds())
		_check(not _manager.buy_recovery() and Profile.gold == _gold_before and _player.is_down_in_the_country(), "so nothing is charged and nothing is fetched")
		abandon.pressed.emit()
		_check(_manager.outcome == MatchManager5v5.Outcome.LOST and _manager.abandoned and _manager.phase == MatchManager5v5.Phase.FINISHED, "abandoning it ends the sortie, lost")
		_check((_hud.get_node("%ResultTitle") as Label).text == "ABANDONED", "the screen says ABANDONED")
		_check(Profile.owns_plane(&"hurricane"), "(a Hurricane is always replaced)")
		_finish()
		return
	_check(tow.text.contains(str(_cost)) and not tow.disabled, "the tow button names the price")
	tow.pressed.emit()
	_next(Step.HOME)


func _check_home() -> void:
	var paid_from_bounty: int = mini(_cost, _bounty_before)
	_check(_manager.bounty == _bounty_before - paid_from_bounty and Profile.gold == _gold_before - (_cost - paid_from_bounty),
			"the fee comes out of the bounty first (%d) and the pilot's gold after (%d)" % [paid_from_bounty, _cost - paid_from_bounty])
	_check(_manager.recovery_spent == _cost, "and is remembered for the final account")
	_check(_player.alive and _player.is_parked_at_home(), "the plane is on its own airfield")
	_check(not _player.is_engine_running(), "engine stopped")
	_check(is_equal_approx(_player.fuel, _fuel_before) and is_equal_approx(_player.part_damage[PlaneActor.Part.FUSELAGE], _damage_before), "exactly as it was: no fuel added, nothing mended")
	_check(not _manager.can_recover() and not _manager.buy_recovery(), "it cannot be towed twice")
	_check(_manager.can_service(), "and now the ground crew can be paid as usual")
	if _sortie == 1:
		_check((_hud.get_node("Root/ServicePanel") as Control).visible and not (_hud.get_node("Root/RecoveryPanel") as Control).visible, "the landing menu has taken the tow menu's place")
		_check(_player.gear_usable() and absf(rad_to_deg(_player.bank)) < 2.0, "it stands level on its wheels")
		_check(_cliff_death.is_finite(), "meanwhile the plane flown at the cliffs from the sea was destroyed")
		if _cliff_death.is_finite():
			var coast: float = _player.ground_map.coast_x(_cliff_death.z)
			_check(absf(_cliff_death.x - coast) < 40.0, "at the cliff (%.0f m from its lip)" % (_cliff_death.x - coast))
		_bounty_before = _manager.bounty
		_gold_before = Profile.gold
		_check(_manager.cash_out() and Profile.gold == _gold_before + _bounty_before, "what is left of the bounty can be banked")
		Profile.gold = 2000
		_start_sortie()
		return
	# Sortie 2: it came home on its belly.
	_check(not _player.gear_usable() or _player.is_propeller_broken(), "the wreck was set down as it was")
	_check(_manager.buy_service(true, false), "repairs can be bought")
	_next(Step.MENDING)


func _next(step: Step) -> void:
	_step = step
	_step_time = 0.0


func _finish() -> void:
	_step = Step.DONE
	if _failures.is_empty():
		print("%d checks passed" % _checks)
		print("FIELD_LANDING_OK")
	else:
		for failure: String in _failures:
			print("FAIL: " + failure)
		print("FIELD_LANDING_FAILED")
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
