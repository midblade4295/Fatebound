class_name WorldBuilder
extends ArenaBuilder
## Builds the open world: eighty kilometres of the Channel coast, with six
## airfields and ten villages (tools/blender/open_world.py makes the land).
##
## It is ArenaBuilder with three differences that come from the size:
##  - the land is in tiles, each with its own collider, so that what is out
##    of sight is not drawn;
##  - every airfield belongs to the player's side and has a name; so does
##    every village, and each is where the model says it is;
##  - trees and boulders are not scattered over the whole map when it loads
##    (there would be a third of a million). They are grown square by square
##    as the camera comes within sight of each, and cleared away behind it.
##    Each square grows from its own seed, so it is the same wood every time.

const WORLD_LAND: PackedScene = preload("res://assets/models/world/world_terrain.glb")
const WORLD_GROUND: String = "res://assets/models/world/world_ground.json"
## Tries at a tree and at a boulder in each square of the scatter (the
## arena's density), how near the camera a square has to be to be grown (in
## squares), how much further off it is cleared, and how many are grown in
## one frame.
const TREE_TRIES_PER_SQUARE: int = 420
const BOULDER_TRIES_PER_SQUARE: int = 90
const GROW_REACH: int = 5
const CLEAR_REACH: int = 7
const SQUARES_PER_FRAME: int = 1
const HOUSES_PER_VILLAGE: int = 14

## Every airfield by its name in the model ("Hawkinge", "BigginHill").
var airfield_by_name: Dictionary[String, Airfield] = {}
## Every village: {name, position (on the ground, in the world)}.
var village_sites: Array[Dictionary] = []

var _tree_mesh: Mesh
var _boulder_mesh: Mesh
var _foliage: ShaderMaterial
var _rock: Material
var _woods: FastNoiseLite = FastNoiseLite.new()
var _squares: Dictionary[Vector2i, Array] = {}
var _scatter_root: Node3D


func _ready() -> void:
	land_scene = WORLD_LAND
	ground_data = WORLD_GROUND
	super._ready()


## Where the camera is, for growing the countryside round it.
func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or ground_map == null or _scatter_root == null:
		return
	_grow_round(camera.global_position, SQUARES_PER_FRAME)


## Where the village called [param village_name] is (its green, on the
## ground), or Vector3.ZERO if there is none.
func village_position(village_name: String) -> Vector3:
	for village: Dictionary in village_sites:
		if str(village["name"]) == village_name:
			var place: Vector3 = village["position"]
			return place
	return Vector3.ZERO


## The airfield called [param site] ("Hawkinge"), or null.
func airfield_named(site: String) -> Airfield:
	return airfield_by_name.get(site)


## A name as people say it: "BigginHill" is "Biggin Hill".
static func spoken(site: String) -> String:
	var said: String = ""
	for index: int in range(site.length()):
		var letter: String = site[index]
		if index > 0 and letter == letter.to_upper() and letter != letter.to_lower() and site[index - 1] != " ":
			said += " "
		said += letter
	return said


func _found_airfields(land: Node3D, _grounds: Dictionary[String, StaticBody3D]) -> void:
	if ground_map == null:
		return
	for site: String in ground_map.airfield_levels:
		var marker: Node3D = land.get_node_or_null("Airfield_%s" % site) as Node3D
		if marker == null:
			push_warning("WorldBuilder: the land has no marker for %s" % site)
			continue
		var airfield: Airfield = Airfield.new()
		airfield.name = "%sAirfield" % site
		airfield.site_name = site
		add_child(airfield)
		airfield.global_transform = marker.global_transform.orthonormalized()
		# Every station on this coast is the player's side's.
		airfield.build(Teams.Id.TEAM_BLUE, null)
		airfields.append(airfield)
		airfield_by_name[site] = airfield


## The villages now, where the map has them; trees and boulders as the
## camera comes to them.
func _scatter_countryside() -> void:
	_tree_mesh = _mesh_of(TREE_SCENE)
	_boulder_mesh = _mesh_of(BOULDER_SCENE)
	_foliage = ShaderMaterial.new()
	_foliage.shader = FOLIAGE_SHADER
	_rock = ToonMaterials.toon(ROCK_COLOR, 0.0, 0.1)
	_woods.seed = arena_seed
	_woods.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_woods.frequency = 1.0 / 900.0
	var cottages: Array[Transform3D] = []
	for village: Variant in ground_map.villages:
		var entry: Dictionary = village
		var east: float = entry["x"]
		var north: float = entry["y"]
		var village_name: String = str(entry["name"])
		var centre: Vector2 = Vector2(east, -north)
		_rng.seed = hash(village_name) + arena_seed
		cottages.append_array(_village_at(centre, HOUSES_PER_VILLAGE))
		village_sites.append({"name": village_name, "position": Vector3(centre.x, ground_map.height(centre.x, centre.y), centre.y)})
	cottage_count = cottages.size()
	_place_in_chunks("Cottages", _painted_cottage(), cottages, null, COTTAGE_SIGHT)
	_scatter_root = Node3D.new()
	_scatter_root.name = "Countryside"
	add_child(_scatter_root)


## Grows up to [param most] of the squares within sight of [param eye] that
## have not been grown yet, nearest first, and clears those left far behind.
func _grow_round(eye: Vector3, most: int) -> void:
	var middle: Vector2i = Vector2i(floori(eye.x / CHUNK_SIZE), floori(eye.z / CHUNK_SIZE))
	for square: Vector2i in _squares.keys():
		if maxi(absi(square.x - middle.x), absi(square.y - middle.y)) > CLEAR_REACH:
			for grown: Variant in _squares[square]:
				var node: Node = grown
				node.queue_free()
			_squares.erase(square)
	var grown_now: int = 0
	for ring: int in range(0, GROW_REACH + 1):
		for east: int in range(-ring, ring + 1):
			for south: int in range(-ring, ring + 1):
				if maxi(absi(east), absi(south)) != ring:
					continue
				var square: Vector2i = middle + Vector2i(east, south)
				if _squares.has(square):
					continue
				_squares[square] = _grow_square(square)
				grown_now += 1
				if grown_now >= most:
					return


## The trees and boulders of one square of the map, from its own seed.
func _grow_square(square: Vector2i) -> Array:
	var corner: Vector2 = Vector2(square) * CHUNK_SIZE
	var centre: Vector3 = Vector3(corner.x + CHUNK_SIZE * 0.5, 0.0, corner.y + CHUNK_SIZE * 0.5)
	var made: Array = []
	if not ground_map.is_land(centre.x, centre.z) and not ground_map.is_land(corner.x, corner.y):
		return made
	_rng.seed = hash(square) + arena_seed
	var trees: Array[Transform3D] = []
	for _try: int in range(TREE_TRIES_PER_SQUARE):
		var tree: Transform3D = _tree_at(corner + Vector2(_rng.randf(), _rng.randf()) * CHUNK_SIZE, _woods)
		if tree != NOWHERE:
			trees.append(tree)
	var boulders: Array[Transform3D] = []
	for _try: int in range(BOULDER_TRIES_PER_SQUARE):
		var rock: Transform3D = _boulder_at(corner + Vector2(_rng.randf(), _rng.randf()) * CHUNK_SIZE)
		if rock != NOWHERE:
			boulders.append(rock)
	tree_count += trees.size()
	boulder_count += boulders.size()
	for group: Array in [[trees, _tree_mesh, _foliage, TREE_SIGHT], [boulders, _boulder_mesh, _rock, BOULDER_SIGHT]]:
		var places: Array[Transform3D] = group[0]
		var mesh: Mesh = group[1]
		if places.is_empty() or mesh == null:
			continue
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = places.size()
		for index: int in range(places.size()):
			var place: Transform3D = places[index]
			place.origin -= centre
			multimesh.set_instance_transform(index, place)
		var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.position = centre
		instance.material_override = group[2]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visibility_range_end = group[3]
		instance.visibility_range_end_margin = 300.0
		_scatter_root.add_child(instance)
		made.append(instance)
	return made
