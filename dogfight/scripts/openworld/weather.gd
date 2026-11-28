class_name Weather
extends Node3D
## The weather over the open world: storms.
##
## A storm is a cell of cloud a few kilometres across that forms somewhere,
## builds, drifts on the wind and rains itself out in a quarter of an hour,
## while another forms somewhere else. Inside one the air is not still, and
## an aeroplane flies in the air:
##  - turbulence: gusts from every side that come and go over a second or
##    two and a couple of hundred metres, knocking the plane about, changing
##    its angle of attack and with it the lift on each wing;
##  - a downdraft in the middle, under the rain, strong enough near the
##    ground to put a slow aeroplane into it, with rising air round the edge
##    that feeds the storm;
##  - and nothing to see by: rain, and cloud down to a few hundred metres.
## PlaneActor asks air_at() every tick and hands the answer to its flight
## model, which works out the forces from how the plane moves through that
## air. Nothing here pushes an aeroplane directly.
##
## The storms come from one seed and the clock, so they are the same for
## everyone who shares a world.

const STORMS: int = 3
## A storm's life (s): it builds for a fifth of it and fades for a fifth.
const LIFE: float = 900.0
const RADIUS_RANGE: Vector2 = Vector2(3200.0, 5200.0)
const CLOUD_BASE: float = 550.0
const CLOUD_TOP: float = 6500.0
## How fast storms drift (m/s) and which way (toward +X and +Z).
const DRIFT: Vector3 = Vector3(7.0, 0.0, 3.0)
## Gusts: the most the air moves up and down and from side to side in the
## worst of it (m/s), how far apart the bumps are (m) and how fast the
## pattern changes (m/s, as if it were blowing past).
const GUST_VERTICAL: float = 13.0
const GUST_HORIZONTAL: float = 8.0
const GUST_SIZE: float = 260.0
const GUST_CHURN: float = 55.0
## The air's own turning, wingtip to wingtip and nose to tail (rad/s).
const GUST_SPIN: float = 0.35
## The downdraft in the core (m/s at its strongest, low down) and the share
## of the storm's radius it fills; the updraft round it.
const DOWNDRAFT: float = 17.0
const CORE_SHARE: float = 0.38
const UPDRAFT: float = 7.0
## Storms form within this box of the map (x from, x to, z from, z to).
const BOUNDS: Rect2 = Rect2(-34000.0, -34000.0, 46000.0, 68000.0)

## x, z = where the middle is; y = radius (m); the rest is the storm's
## strength now (0 forming or gone .. 1 at its height) and when it was born.
var storms: Array[Dictionary] = []
## The world's clock (s). Tests may set it.
var clock: float = 0.0
@export var world_seed: int = 1940
## The sun (the clouds take their sunny side from it, and a storm dims it)
## and the scene's WorldEnvironment (a storm thickens its fog).
@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment
var environment: Environment

var _noise: FastNoiseLite = FastNoiseLite.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _clouds: Array[MultiMeshInstance3D] = []
var _rain: GPUParticles3D
var _clear_fog: float = 0.00012
var _clear_fog_color: Color = Color(0.68, 0.87, 1.0)
var _clear_light: float = 1.0
var _clear_ambient: float = 0.32
var _flash: float = 0.0
var _next_flash: float = 6.0


func _ready() -> void:
	_noise.seed = world_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0 / GUST_SIZE
	_rng.seed = world_seed
	if world_environment != null and world_environment.environment != null:
		# A copy: the arena shares the same resource and has no weather.
		environment = world_environment.environment.duplicate() as Environment
		world_environment.environment = environment
	if environment != null:
		_clear_fog = environment.fog_density
		_clear_fog_color = environment.fog_light_color
		_clear_ambient = environment.ambient_light_energy
	if sun != null:
		_clear_light = sun.light_energy
	for index: int in range(STORMS):
		# Staggered, so that there is always one building and one at its height.
		storms.append(_new_storm(-LIFE * float(index) / float(STORMS)))
		_clouds.append(_build_cloud())
	_build_rain()
	_update_storms(0.0)


func _physics_process(delta: float) -> void:
	clock += delta
	_update_storms(delta)


func _process(delta: float) -> void:
	_show_weather(delta)


# ---------------------------------------------------------------------------
# What a plane asks
# ---------------------------------------------------------------------------

## How much storm there is at [param place]: 0 in clear air, up to 1 in the
## middle of a storm at its height.
func storm_at(place: Vector3) -> float:
	var most: float = 0.0
	for storm: Dictionary in storms:
		most = maxf(most, _inside(storm, place))
	return most


## The storm nearest to [param place], or an empty dictionary.
func nearest_storm(place: Vector3) -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance: float = INF
	for storm: Dictionary in storms:
		if float(storm["strength"]) < 0.3:
			continue
		var away: float = Vector2(float(storm["x"]) - place.x, float(storm["z"]) - place.z).length()
		if away < nearest_distance:
			nearest_distance = away
			nearest = storm
	return nearest


## The air at [param place]: [0] is which way and how fast it is moving
## (m/s, world axes), [1] how it turns an aeroplane over (rad/s, the plane's
## own axes). [param exposed] scales it: 0 for a plane standing on the ground.
func air_at(place: Vector3, exposed: float = 1.0) -> Array[Vector3]:
	var moving: Vector3 = Vector3.ZERO
	var turning: Vector3 = Vector3.ZERO
	if exposed <= 0.0:
		return [moving, turning]
	for storm: Dictionary in storms:
		var inside: float = _inside(storm, place)
		if inside <= 0.0:
			continue
		var churn: float = clock * GUST_CHURN
		var roughness: float = inside * exposed
		moving += Vector3(_noise.get_noise_3d(place.x + churn, place.y, place.z) * GUST_HORIZONTAL,
				_noise.get_noise_3d(place.x, place.y + churn + 900.0, place.z) * GUST_VERTICAL,
				_noise.get_noise_3d(place.x, place.y, place.z + churn + 1800.0) * GUST_HORIZONTAL) * roughness
		turning += Vector3(_noise.get_noise_3d(place.x + 2700.0, place.y + churn, place.z),
				_noise.get_noise_3d(place.x, place.y + 3600.0, place.z + churn),
				_noise.get_noise_3d(place.x + churn, place.y + 4500.0, place.z)) * GUST_SPIN * roughness
		# The rain shaft comes down in the middle and the storm draws air up round it.
		var out: float = Vector2(float(storm["x"]) - place.x, float(storm["z"]) - place.z).length() / float(storm["y"])
		var strength: float = float(storm["strength"]) * exposed
		var low: float = 1.0 - smoothstep(CLOUD_BASE * 2.0, CLOUD_TOP, place.y)
		moving.y -= DOWNDRAFT * strength * low * (1.0 - smoothstep(CORE_SHARE * 0.5, CORE_SHARE, out))
		moving.y += UPDRAFT * strength * smoothstep(CORE_SHARE, 0.6, out) * (1.0 - smoothstep(0.6, 1.0, out))
	return [moving, turning]


## 0 outside a storm .. its strength in the middle of it, fading out over the
## last fifth of its radius and above its top.
func _inside(storm: Dictionary, place: Vector3) -> float:
	var strength: float = float(storm["strength"])
	if strength <= 0.0:
		return 0.0
	var radius: float = float(storm["y"])
	var out: float = Vector2(float(storm["x"]) - place.x, float(storm["z"]) - place.z).length() / radius
	if out >= 1.0 or place.y > CLOUD_TOP:
		return 0.0
	return strength * (1.0 - smoothstep(0.8, 1.0, out)) * (1.0 - smoothstep(CLOUD_TOP * 0.85, CLOUD_TOP, place.y))


# ---------------------------------------------------------------------------
# The storms' lives
# ---------------------------------------------------------------------------

func _new_storm(born: float) -> Dictionary:
	return {"x": _rng.randf_range(BOUNDS.position.x, BOUNDS.end.x), "z": _rng.randf_range(BOUNDS.position.y, BOUNDS.end.y),
			"y": _rng.randf_range(RADIUS_RANGE.x, RADIUS_RANGE.y), "born": born, "strength": 0.0}


## Puts a storm at its height over [param place] (missions and tests).
func brew_storm_at(place: Vector3, radius: float = 4200.0) -> Dictionary:
	var storm: Dictionary = storms[0]
	storm["x"] = place.x
	storm["z"] = place.z
	storm["y"] = radius
	storm["born"] = clock - LIFE * 0.3
	_update_storms(0.0)
	return storm


func _update_storms(delta: float) -> void:
	for index: int in range(storms.size()):
		var storm: Dictionary = storms[index]
		var age: float = clock - float(storm["born"])
		if age > LIFE:
			storms[index] = _new_storm(clock)
			storm = storms[index]
			age = 0.0
		storm["x"] = float(storm["x"]) + DRIFT.x * delta
		storm["z"] = float(storm["z"]) + DRIFT.z * delta
		var share: float = age / LIFE
		storm["strength"] = smoothstep(0.0, 0.2, share) * (1.0 - smoothstep(0.8, 1.0, share))


# ---------------------------------------------------------------------------
# What it looks like
# ---------------------------------------------------------------------------

## One storm's cloud: a dark flat-bottomed mass with towers on it, as a
## cluster of spheres a kilometre and more across, modelled for a storm of
## radius 1 (it is scaled to its storm).
func _build_cloud() -> MultiMeshInstance3D:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 14
	sphere.rings = 7
	var puffs: Array[Transform3D] = []
	for _puff: int in range(46):
		var angle: float = _rng.randf_range(0.0, TAU)
		var out: float = sqrt(_rng.randf()) * 0.82
		var width: float = _rng.randf_range(0.34, 0.62) * (1.0 - out * 0.35)
		# Tall in the middle, lower toward the edge.
		var height: float = width * _rng.randf_range(0.55, 1.5) * (1.3 - out)
		puffs.append(Transform3D(Basis.from_scale(Vector3(width, height, width)), Vector3(cos(angle) * out, height * 0.42, sin(angle) * out)))
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = sphere
	multimesh.instance_count = puffs.size()
	for index: int in range(puffs.size()):
		multimesh.set_instance_transform(index, puffs[index])
	var cloud: MultiMeshInstance3D = MultiMeshInstance3D.new()
	cloud.name = "StormCloud%d" % _clouds.size()
	cloud.multimesh = multimesh
	var paint: ShaderMaterial = ToonMaterials.cloud(sun.global_transform.basis.z if sun != null else Vector3(0.4, 0.8, 0.3))
	paint.set_shader_parameter(&"top_color", Color(0.74, 0.77, 0.84))
	paint.set_shader_parameter(&"shade_color", Color(0.20, 0.23, 0.31))
	paint.set_shader_parameter(&"sun_tint", Color(0.86, 0.84, 0.82))
	cloud.material_override = paint
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cloud)
	return cloud


func _build_rain() -> void:
	var streak: QuadMesh = QuadMesh.new()
	streak.size = Vector2(0.035, 1.6)
	var wet: StandardMaterial3D = StandardMaterial3D.new()
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wet.albedo_color = Color(0.82, 0.88, 0.95, 0.35)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	wet.billboard_keep_scale = true
	streak.material = wet
	var fall: ParticleProcessMaterial = ParticleProcessMaterial.new()
	fall.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fall.emission_box_extents = Vector3(34.0, 4.0, 34.0)
	fall.direction = Vector3(0.12, -1.0, 0.05)
	fall.spread = 3.0
	fall.initial_velocity_min = 30.0
	fall.initial_velocity_max = 38.0
	fall.gravity = Vector3.ZERO
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 900
	_rain.lifetime = 1.1
	_rain.process_material = fall
	_rain.draw_pass_1 = streak
	_rain.visibility_aabb = AABB(Vector3(-60.0, -60.0, -60.0), Vector3(120.0, 120.0, 120.0))
	_rain.emitting = false
	_rain.top_level = true
	add_child(_rain)


func _show_weather(delta: float) -> void:
	for index: int in range(storms.size()):
		var storm: Dictionary = storms[index]
		var cloud: MultiMeshInstance3D = _clouds[index]
		var strength: float = float(storm["strength"])
		cloud.visible = strength > 0.02
		var radius: float = float(storm["y"])
		cloud.position = Vector3(float(storm["x"]), CLOUD_BASE, float(storm["z"]))
		cloud.scale = Vector3(radius, (CLOUD_TOP - CLOUD_BASE) * lerpf(0.35, 1.0, strength), radius)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye: Vector3 = camera.global_position
	var here: float = storm_at(eye)
	# Rain where the camera is, falling round it.
	_rain.emitting = here > 0.15
	_rain.global_position = eye + Vector3(0.0, 16.0, 0.0) - camera.global_transform.basis.z * 14.0
	_rain.amount_ratio = clampf(here * 1.3, 0.1, 1.0)
	# Murk, and now and then a flash that lights all of it.
	_next_flash -= delta * (1.0 if here > 0.3 else 0.0)
	if _next_flash <= 0.0:
		_next_flash = _rng.randf_range(3.0, 11.0)
		_flash = 1.0
	_flash = maxf(_flash - delta * 5.0, 0.0)
	if environment != null:
		environment.fog_density = lerpf(_clear_fog, 0.0045, here)
		environment.fog_light_color = _clear_fog_color.lerp(Color(0.21, 0.24, 0.30), here).lerp(Color(0.95, 0.96, 1.0), _flash * here)
		environment.background_energy_multiplier = lerpf(1.0, 0.45, here)
		environment.ambient_light_energy = lerpf(_clear_ambient, _clear_ambient * 0.6, here)
	if sun != null:
		sun.light_energy = lerpf(_clear_light, 0.3, here) + _flash * here * 2.0
