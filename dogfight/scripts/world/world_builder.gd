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
## Settlements are drawn out to this far, landmarks this far (the radar
## masts further), farms this far.
const TOWN_SIGHT: float = 9000.0
const LANDMARK_SIGHT: float = 11000.0
const MAST_SIGHT: float = 22000.0
const FARM_SIGHT: float = 5000.0
## How many farmsteads there are, and how big a village is.
const FARMS: int = 34
const VILLAGE_RADIUS: float = 150.0
## Houses stand this far apart along a street, this far back from its
## middle; a street is this wide. The most buildings each kind of place has.
const HOUSE_SPACING: float = 11.0
const SETBACK: float = 8.5
const ROAD_WIDTH: float = 7.0
const MOST_BUILDINGS: Dictionary[String, int] = {"city": 460, "town": 190, "village": 26}
const ROAD_COLOR: Color = Color("6a665e")
## Every landmark kind and how much ground it keeps clear of trees.
const LANDMARK_SPREAD: Dictionary[String, float] = {"radar": 190.0, "lighthouse": 40.0, "castle": 110.0, "martello": 30.0,
		"windmill": 30.0, "observer": 30.0, "searchlight": 60.0, "flak": 70.0}
const SAIL_SPEED: float = 0.35

## A town, a village, a landmark or a farm: what it is called, what kind of
## place it is, where its middle is (on the ground) and how far it spreads.
class Site:
	var name: String = ""
	var kind: String = ""
	var position: Vector3 = Vector3.ZERO
	var radius: float = 0.0


## Every airfield by its name in the model ("Hawkinge", "BigginHill").
var airfield_by_name: Dictionary[String, Airfield] = {}
## Every village: {name, position (on the ground, in the world)}.
var village_sites: Array[Dictionary] = []
## Every town (kind "city" or "town"), landmark (kind "radar", "lighthouse",
## "castle", "martello", "windmill", "observer", "searchlight", "flak") and
## farm (kind "farm").
var towns: Array[Site] = []
var landmarks: Array[Site] = []
var farms: Array[Site] = []
## How many buildings were put up (for the tests, and for curiosity).
var building_count: int = 0

## Windmill sails, which turn.
var _sails: Array[Node3D] = []
## Every settlement's streets, by its name: each a pair of world points.
var _streets: Dictionary[String, Array] = {}
## Places where trees and boulders do not grow: (x, z, radius).
var _built_up: Array[Vector3] = []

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
func _process(delta: float) -> void:
	for sails: Node3D in _sails:
		sails.rotate_object_local(Vector3.BACK, SAIL_SPEED * delta)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or ground_map == null or _scatter_root == null:
		return
	_grow_round(camera.global_position, SQUARES_PER_FRAME)


## The streets of the town or village called [param site_name].
func streets_of(site_name: String) -> Array[PackedVector3Array]:
	var found: Array[PackedVector3Array] = []
	var stored: Array = _streets.get(site_name, [])
	found.assign(stored)
	return found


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


## The villages, towns, landmarks and farms now, where the map has them;
## trees and boulders as the camera comes to them.
func _scatter_countryside() -> void:
	_tree_mesh = _mesh_of(TREE_SCENE)
	_boulder_mesh = _mesh_of(BOULDER_SCENE)
	_foliage = ShaderMaterial.new()
	_foliage.shader = FOLIAGE_SHADER
	_rock = ToonMaterials.toon(ROCK_COLOR, 0.0, 0.1)
	_woods.seed = arena_seed
	_woods.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_woods.frequency = 1.0 / 900.0
	for village: Variant in ground_map.villages:
		var entry: Dictionary = village
		var place: Vector3 = _ground_at(entry)
		var village_name: String = str(entry["name"])
		village_sites.append({"name": village_name, "position": place})
		_settle(village_name, "village", place, VILLAGE_RADIUS)
	for town: Variant in ground_map.towns:
		var entry: Dictionary = town
		var radius: float = entry["radius"]
		var site: Site = _site(str(entry["name"]), str(entry["kind"]), _ground_at(entry), radius)
		towns.append(site)
		_settle(site.name, site.kind, site.position, radius)
	for mark: Variant in ground_map.landmarks:
		var entry: Dictionary = mark
		var kind: String = str(entry["kind"])
		var spread: float = LANDMARK_SPREAD.get(kind, 40.0)
		var site: Site = _site(str(entry["name"]), kind, _ground_at(entry), spread)
		var coast: float = entry.get("coast_x", INF)
		landmarks.append(site)
		_raise_landmark(site, coast)
	_found_farms()
	_scatter_root = Node3D.new()
	_scatter_root.name = "Countryside"
	add_child(_scatter_root)


# ---------------------------------------------------------------------------
# Settlements, landmarks and farms
# ---------------------------------------------------------------------------

## Where a site from the map is, on the ground, in the world.
func _ground_at(entry: Dictionary) -> Vector3:
	var east: float = entry["x"]
	var north: float = entry["y"]
	return Vector3(east, ground_map.height(east, -north), -north)


func _site(site_name: String, kind: String, place: Vector3, radius: float) -> Site:
	var site: Site = Site.new()
	site.name = site_name
	site.kind = kind
	site.position = place
	site.radius = radius
	_built_up.append(Vector3(place.x, place.z, radius * 1.05))
	return site


## Trees and boulders keep out of towns, villages, landmarks and farmyards.
func _is_open_ground(place: Vector2, steepest: float, from_cliff: float, airfield_margin: float = 1.0) -> bool:
	for spot: Vector3 in _built_up:
		if Vector2(spot.x - place.x, spot.y - place.y).length_squared() < spot.z * spot.z:
			return false
	return super._is_open_ground(place, steepest, from_cliff, airfield_margin)


## Lays out a village, a town or a city round [param centre]: its streets,
## then houses and shops along both sides of them facing the road, and the
## buildings a place of its kind has in the middle (a church and an inn; a
## town hall and a war memorial; a cathedral).
func _settle(site_name: String, kind: String, centre: Vector3, radius: float) -> void:
	_rng.seed = hash(site_name) + arena_seed
	if kind == "village":
		_built_up.append(Vector3(centre.x, centre.z, radius * 1.1))
	var kit: BuildingKit = BuildingKit.new()
	var heading: float = _rng.randf_range(0.0, PI)
	var along: Vector3 = Vector3(sin(heading), 0.0, cos(heading))
	var across: Vector3 = Vector3(along.z, 0.0, -along.x)
	# Streets: [middle, direction, length].
	var streets: Array[Array] = [[centre, along, radius * 1.9]]
	match kind:
		"village":
			streets.append([centre + across * radius * 0.35, across, radius * 0.7])
		"town":
			streets.append([centre, across, radius * 1.6])
			streets.append([centre + across * 60.0, along, radius * 1.1])
			streets.append([centre - across * 60.0, along, radius * 1.1])
		"city":
			for offset: float in [-220.0, -110.0, 110.0, 220.0]:
				streets.append([centre + across * offset, along, radius * 1.6])
			for offset: float in [-240.0, 0.0, 240.0]:
				streets.append([centre + along * offset, across, radius * 1.5])
	var taken: Array[Vector3] = []
	var road_y: float = centre.y + 0.06
	for street: Array in streets:
		var middle: Vector3 = street[0]
		var direction: Vector3 = street[1]
		var length: float = street[2]
		kit.at(Vector3.ZERO, 0.0)
		var from: Vector3 = middle - direction * length * 0.5
		var to: Vector3 = middle + direction * length * 0.5
		kit.strip(Vector3(from.x, road_y, from.z), Vector3(to.x, road_y, to.z), ROAD_WIDTH, ROAD_COLOR)
		if not _streets.has(site_name):
			_streets[site_name] = []
		_streets[site_name].append(PackedVector3Array([Vector3(from.x, road_y, from.z), Vector3(to.x, road_y, to.z)]))
	# The buildings in the middle first, so the houses fit round them.
	var big: Array[Array] = []
	match kind:
		"village":
			big = [["church", centre + across * 24.0 + along * 30.0], ["inn", centre - across * (SETBACK + 2.0) - along * 10.0]]
		"town":
			big = [["hall", centre + across * 16.0 + along * 26.0], ["church", centre - across * 30.0 - along * 70.0],
					["memorial", centre + across * 9.0], ["inn", centre - across * (SETBACK + 2.0) + along * 30.0]]
		"city":
			big = [["cathedral", centre + across * 165.0 + along * 120.0], ["hall", centre + across * 16.0 + along * 26.0],
					["church", centre - across * 165.0 - along * 300.0], ["church", centre + across * 60.0 - along * 380.0],
					["memorial", centre + across * 9.0], ["inn", centre - across * (SETBACK + 2.0) + along * 40.0],
					["inn", centre + across * 120.0 - along * (SETBACK + 2.0)]]
	for building: Array in big:
		var what: String = building[0]
		var spot: Vector3 = building[1]
		spot.y = ground_map.height(spot.x, spot.z)
		kit.at(spot, heading + PI * 0.5)
		var size: Vector2 = Vector2(6.0, 6.0)
		match what:
			"church":
				size = Structures.church(kit, _rng)
			"cathedral":
				size = Structures.cathedral(kit)
			"hall":
				size = Structures.town_hall(kit)
			"inn":
				size = Structures.inn(kit, _rng)
			"memorial":
				Structures.memorial(kit)
		taken.append(Vector3(spot.x, spot.z, size.length() * 0.5))
		building_count += 1
	# Houses along both sides of every street, shops near the middle.
	var most: int = MOST_BUILDINGS.get(kind, 30)
	var built: int = 0
	for street: Array in streets:
		var middle: Vector3 = street[0]
		var direction: Vector3 = street[1]
		var length: float = street[2]
		var side_way: Vector3 = Vector3(direction.z, 0.0, -direction.x)
		var steps: int = floori(length / HOUSE_SPACING)
		for step: int in range(steps):
			for side: float in [-1.0, 1.0]:
				if built >= most or _rng.randf() < 0.1:
					continue
				var along_street: float = -length * 0.5 + (float(step) + 0.5) * HOUSE_SPACING
				var spot: Vector3 = middle + direction * along_street + side_way * side * SETBACK
				if Vector2(spot.x - centre.x, spot.z - centre.z).length() > radius or not ground_map.is_land(spot.x, spot.z) \
						or ground_map.coast_x(spot.z) - spot.x < 60.0 or _crowded(taken, spot, 7.0):
					continue
				spot.y = ground_map.height(spot.x, spot.z)
				# The front door faces the street.
				var facing: Vector3 = -side_way * side
				kit.at(spot, atan2(-facing.x, -facing.z))
				var near_middle: bool = Vector2(spot.x - centre.x, spot.z - centre.z).length() < radius * 0.35
				if kind != "village" and near_middle and _rng.randf() < 0.7:
					Structures.shop(kit, _rng)
				else:
					Structures.house(kit, _rng)
				taken.append(Vector3(spot.x, spot.z, 6.0))
				built += 1
	building_count += built
	if kind == "village":
		cottage_count += built
	add_child(kit.build("%s_%s" % [kind.capitalize(), site_name.replace(" ", "")], TOWN_SIGHT, PlaneActor.COLLISION_LAYER_WORLD))


func _crowded(taken: Array[Vector3], spot: Vector3, room: float) -> bool:
	for other: Vector3 in taken:
		var apart: float = Vector2(other.x - spot.x, other.y - spot.z).length()
		if apart < other.z + room:
			return true
	return false


## A landmark, facing the sea if it is on the coast.
func _raise_landmark(site: Site, coast: float) -> void:
	_rng.seed = hash(site.name) + arena_seed
	var kit: BuildingKit = BuildingKit.new()
	var facing: float = -PI * 0.5 if is_finite(coast) and coast - site.position.x < 3000.0 else _rng.randf_range(0.0, TAU)
	kit.at(site.position, facing)
	var sight: float = LANDMARK_SIGHT
	match site.kind:
		"radar":
			Structures.radar_station(kit)
			sight = MAST_SIGHT
		"lighthouse":
			Structures.lighthouse(kit, _rng)
		"castle":
			Structures.castle(kit)
		"martello":
			Structures.martello(kit)
		"windmill":
			Structures.windmill(kit)
			var sails: BuildingKit = BuildingKit.new()
			Structures.windmill_sails(sails)
			var turning: Node3D = sails.build("Sails", LANDMARK_SIGHT)
			turning.position = site.position + Basis(Vector3.UP, facing) * Vector3(0.0, 16.6, -3.4)
			turning.rotation.y = facing
			add_child(turning)
			_sails.append(turning)
		"observer":
			Structures.observer_post(kit, _rng)
		"searchlight":
			Structures.searchlight_battery(kit)
		"flak":
			Structures.gun_site(kit)
	building_count += 1
	add_child(kit.build("Landmark_%s" % site.name.replace(" ", "").replace(".", ""), sight, PlaneActor.COLLISION_LAYER_WORLD))


## Farmsteads across the country: on gentle ground, clear of everything else.
func _found_farms() -> void:
	_rng.seed = arena_seed + 77
	var names: Array[String] = ["Yew Tree Farm", "Court Lodge", "Pested Farm", "Brook Farm", "Hollow Lane Farm", "Bushy Ruff",
			"Coldharbour Farm", "Little Chart", "Mill Farm", "Nackholt", "Oxen Hoath", "Priory Farm", "Rook Hall", "Street Farm",
			"Tong Farm", "Upper Hayes", "Wenderton", "Westwell Farm", "Bilting", "Chequer Tree", "Dane Court", "Eastling",
			"Faggs Wood", "Gore Farm", "Hayle Place", "Ivy Farm", "Jarvis Farm", "Knowlton", "Lynsted", "Marley Farm",
			"Nethersole", "Oakhurst", "Perry Court", "Quested"]
	var tries: int = 0
	while farms.size() < FARMS and tries < FARMS * 60:
		tries += 1
		var place: Vector2 = Vector2(_rng.randf_range(ground_map.west_edge() + 2000.0, 9000.0), _rng.randf_range(-37000.0, 37000.0))
		if not _is_open_ground(place, 5.0, 500.0, 3.5):
			continue
		var spot: Vector3 = Vector3(place.x, ground_map.height(place.x, place.y), place.y)
		var site: Site = _site(names[farms.size() % names.size()], "farm", spot, 45.0)
		farms.append(site)
		var kit: BuildingKit = BuildingKit.new()
		kit.at(spot, _rng.randf_range(0.0, TAU))
		Structures.farm(kit, _rng)
		building_count += 4
		add_child(kit.build("Farm_%d" % farms.size(), FARM_SIGHT, PlaneActor.COLLISION_LAYER_WORLD))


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
