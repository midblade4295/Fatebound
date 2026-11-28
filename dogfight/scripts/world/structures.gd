class_name Structures
extends RefCounted
## Recipes for the buildings of the open world, each added to a BuildingKit
## at the kit's current frame (front toward -Z, standing on y = 0).
##
## They are what a part of Kent in 1940 had: brick, flint, white
## weatherboard and tile-hung houses under red tile and slate; flint
## churches with square towers; oast houses with their round kilns and white
## cowls; smock windmills; Martello towers and a lighthouse on the cliffs;
## the 360-foot masts of a Chain Home radar station; and on the airfields
## Bellman hangars, a watch office, Nissen huts, blister hangars, blast
## pens and gun pits. Sizes are the real ones.

const BRICK: Color = Color("a3533a")
const RENDER: Color = Color("efe3c4")
const WEATHERBOARD: Color = Color("f2efe6")
const BLACK_BOARD: Color = Color("33302c")
const FLINT: Color = Color("9c9a92")
const TILE_HUNG: Color = Color("b5603f")
const STONE: Color = Color("c9bfa6")
const RED_TILE: Color = Color("a8452c")
const BROWN_TILE: Color = Color("7a4a32")
const SLATE: Color = Color("4d5560")
const GLASS: Color = Color("2c3e50")
const FRAME: Color = Color("f4f1e8")
const DOOR_COLOURS: Array[Color] = [Color("2f5d3a"), Color("26405e"), Color("7a2a22"), Color("2b2b2b"), Color("5b3b23")]
const WALL_COLOURS: Array[Color] = [BRICK, RENDER, WEATHERBOARD, FLINT, TILE_HUNG, BRICK, RENDER]
const ROOF_COLOURS: Array[Color] = [RED_TILE, RED_TILE, BROWN_TILE, SLATE]
const AWNINGS: Array[Color] = [Color("2f6a4a"), Color("8a2c2c"), Color("2c4f86"), Color("c98a2a")]
const CAMOUFLAGE: Color = Color("5f6b4e")
const HANGAR_GREEN: Color = Color("4f5a45")
const CONCRETE: Color = Color("a7a69c")
const NISSEN: Color = Color("6f766c")
const SANDBAG: Color = Color("b49b6c")
const EARTH: Color = Color("6b7a45")
const STEEL: Color = Color("5b6168")
const WOOD: Color = Color("7a5a38")
const TARMAC: Color = Color("6b707a")
const WHITE: Color = Color("f4f1e8")
const LAMP: Color = Color("ffe9a8")


# ---------------------------------------------------------------------------
# Houses, shops, inns and churches
# ---------------------------------------------------------------------------

## A two-storey house about [param width] wide. Returns its footprint (x, z).
static func house(kit: BuildingKit, rng: RandomNumberGenerator, width: float = 0.0, wall: Color = Color.TRANSPARENT) -> Vector2:
	var w: float = width if width > 0.0 else rng.randf_range(6.5, 9.0)
	var d: float = rng.randf_range(5.6, 7.2)
	var h: float = rng.randf_range(5.2, 6.2)
	var colour: Color = wall if wall.a > 0.0 else WALL_COLOURS[rng.randi_range(0, WALL_COLOURS.size() - 1)]
	var top: Color = ROOF_COLOURS[rng.randi_range(0, ROOF_COLOURS.size() - 1)]
	kit.walls(w, h, d, Vector3.ZERO, colour)
	var pitch: float = rng.randf_range(2.6, 3.6)
	# Ridge along the front of the house.
	kit.roof(Vector3(d + 0.7, pitch, w + 0.5), Vector3(0.0, h, 0.0), top, Basis(Vector3.UP, PI * 0.5))
	kit.box(Vector3(0.75, 2.4, 0.75), Vector3(w * 0.32 * (1.0 if rng.randf() < 0.5 else -1.0), h + pitch * 0.55, 0.0), BRICK)
	var door_x: float = rng.randf_range(-w * 0.2, w * 0.2)
	kit.box(Vector3(1.05, 2.1, 0.14), Vector3(door_x, 1.05, -d * 0.5 - 0.05), DOOR_COLOURS[rng.randi_range(0, DOOR_COLOURS.size() - 1)])
	_window_row(kit, w, d, 1.5, door_x, 1.0)
	_window_row(kit, w, d, 4.0, 99.0, 1.0)
	# A window in each gable end as well.
	kit.box(Vector3(0.1, 1.1, 0.9), Vector3(-w * 0.5 - 0.05, 4.0, 0.0), GLASS)
	kit.box(Vector3(0.1, 1.1, 0.9), Vector3(w * 0.5 + 0.05, 4.0, 0.0), GLASS)
	return Vector2(w + 0.6, d + 0.6)


## A shop: a house whose ground floor is a shop window under an awning.
static func shop(kit: BuildingKit, rng: RandomNumberGenerator) -> Vector2:
	var w: float = rng.randf_range(6.5, 8.0)
	var d: float = rng.randf_range(7.0, 8.5)
	var h: float = rng.randf_range(6.4, 7.4)
	kit.walls(w, h, d, Vector3.ZERO, WALL_COLOURS[rng.randi_range(0, WALL_COLOURS.size() - 1)])
	kit.roof(Vector3(d + 0.6, 3.0, w + 0.3), Vector3(0.0, h, 0.0), ROOF_COLOURS[rng.randi_range(0, ROOF_COLOURS.size() - 1)], Basis(Vector3.UP, PI * 0.5))
	var awning: Color = AWNINGS[rng.randi_range(0, AWNINGS.size() - 1)]
	kit.box(Vector3(w * 0.72, 2.0, 0.12), Vector3(-w * 0.1, 1.5, -d * 0.5 - 0.05), GLASS)
	kit.box(Vector3(w * 0.8, 0.12, 1.6), Vector3(-w * 0.1, 2.9, -d * 0.5 - 0.7), awning, false, Basis(Vector3.RIGHT, -0.3))
	kit.box(Vector3(w * 0.9, 0.7, 0.16), Vector3(0.0, 3.55, -d * 0.5 - 0.06), awning.darkened(0.35))
	kit.box(Vector3(1.0, 2.2, 0.14), Vector3(w * 0.36, 1.1, -d * 0.5 - 0.05), DOOR_COLOURS[rng.randi_range(0, DOOR_COLOURS.size() - 1)])
	_window_row(kit, w, d, 4.8, 99.0, 0.9)
	return Vector2(w + 0.4, d + 0.6)


## The village inn: a long house with a sign on a post.
static func inn(kit: BuildingKit, rng: RandomNumberGenerator) -> Vector2:
	var size: Vector2 = house(kit, rng, 13.0, WEATHERBOARD if rng.randf() < 0.5 else BRICK)
	var post_x: float = size.x * 0.5 + 1.2
	kit.box(Vector3(0.22, 4.2, 0.22), Vector3(post_x, 2.1, -size.y * 0.5 - 1.5), WOOD)
	kit.box(Vector3(0.12, 1.2, 1.5), Vector3(post_x, 3.4, -size.y * 0.5 - 1.5), AWNINGS[rng.randi_range(0, AWNINGS.size() - 1)])
	return size + Vector2(3.0, 3.0)


## A parish church of flint: nave, chancel, porch, and a tower at the west
## end with battlements (or now and then a shingled spire).
static func church(kit: BuildingKit, rng: RandomNumberGenerator) -> Vector2:
	kit.walls(10.0, 8.5, 22.0, Vector3(0.0, 0.0, 2.0), FLINT)
	kit.roof(Vector3(11.0, 5.0, 22.6), Vector3(0.0, 8.5, 2.0), SLATE)
	kit.walls(7.5, 7.0, 8.0, Vector3(0.0, 0.0, 16.5), FLINT)
	kit.roof(Vector3(8.3, 3.8, 8.4), Vector3(0.0, 7.0, 16.5), SLATE)
	kit.walls(7.0, 20.0, 7.0, Vector3(0.0, 0.0, -12.5), FLINT)
	if rng.randf() < 0.3:
		kit.cylinder(4.6, 0.0, 13.0, Vector3(0.0, 20.0, -12.5), Color("8a7a62"), 8)
	else:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			kit.box(Vector3(1.4, 1.5, 1.4), Vector3(corner.x * 2.9, 20.75, -12.5 + corner.y * 2.9), FLINT)
		kit.cylinder(0.08, 0.08, 4.0, Vector3(0.0, 20.0, -12.5), STEEL, 4)
	kit.walls(3.4, 3.6, 3.6, Vector3(5.8, 0.0, -2.0), FLINT)
	kit.roof(Vector3(4.0, 1.8, 4.0), Vector3(5.8, 3.6, -2.0), SLATE, Basis(Vector3.UP, PI * 0.5))
	for side: float in [-1.0, 1.0]:
		for bay: int in range(4):
			kit.box(Vector3(0.14, 3.4, 1.3), Vector3(side * 5.05, 4.0, -5.0 + float(bay) * 5.0), GLASS)
	kit.box(Vector3(1.6, 3.2, 0.14), Vector3(0.0, 1.6, -16.05), DOOR_COLOURS[4])
	kit.box(Vector3(1.6, 3.6, 0.14), Vector3(0.0, 12.0, -16.05), GLASS)
	return Vector2(16.0, 42.0)


## A cathedral: nave and choir with aisles, transepts, a great central tower
## with pinnacles, and two western towers.
static func cathedral(kit: BuildingKit) -> Vector2:
	var stone: Color = Color("d2c7ae")
	kit.walls(16.0, 24.0, 96.0, Vector3.ZERO, stone)
	kit.roof(Vector3(17.0, 9.0, 96.5), Vector3(0.0, 24.0, 0.0), SLATE)
	for side: float in [-1.0, 1.0]:
		kit.walls(7.0, 13.0, 90.0, Vector3(side * 11.5, 0.0, 0.0), stone)
		kit.roof(Vector3(7.5, 3.0, 90.0), Vector3(side * 11.5, 13.0, 0.0), SLATE)
		for bay: int in range(12):
			kit.box(Vector3(0.2, 9.0, 2.6), Vector3(side * 8.05, 17.5, -40.0 + float(bay) * 7.2), GLASS)
	kit.walls(52.0, 22.0, 15.0, Vector3(0.0, 0.0, 8.0), stone)
	kit.roof(Vector3(15.5, 8.0, 53.0), Vector3(0.0, 22.0, 8.0), SLATE, Basis(Vector3.UP, PI * 0.5))
	kit.walls(17.0, 64.0, 17.0, Vector3(0.0, 0.0, 8.0), stone)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		kit.cylinder(1.4, 0.0, 9.0, Vector3(corner.x * 7.8, 64.0, 8.0 + corner.y * 7.8), stone, 6)
		if corner.y < 0.0:
			kit.walls(6.5, 42.0, 6.5, Vector3(corner.x * 6.0, 0.0, -50.0), stone)
	kit.box(Vector3(7.0, 18.0, 0.3), Vector3(0.0, 22.0, -48.2), GLASS)
	kit.box(Vector3(4.0, 7.5, 0.3), Vector3(0.0, 3.75, -48.2), DOOR_COLOURS[4])
	return Vector2(56.0, 110.0)


## A hall with a clock: for a market town's square.
static func town_hall(kit: BuildingKit) -> Vector2:
	kit.walls(18.0, 9.0, 12.0, Vector3.ZERO, BRICK)
	kit.roof(Vector3(12.8, 4.0, 18.6), Vector3(0.0, 9.0, 0.0), SLATE, Basis(Vector3.UP, PI * 0.5))
	kit.box(Vector3(2.6, 5.0, 2.6), Vector3(0.0, 15.0, 0.0), WHITE)
	kit.cylinder(1.9, 0.0, 3.0, Vector3(0.0, 17.5, 0.0), SLATE, 8)
	kit.box(Vector3(1.6, 1.6, 0.1), Vector3(0.0, 15.2, -1.35), GLASS)
	for bay: int in range(5):
		kit.box(Vector3(1.6, 3.2, 0.12), Vector3(-7.0 + float(bay) * 3.5, 2.0, -6.05), GLASS)
		kit.box(Vector3(1.4, 2.0, 0.12), Vector3(-7.0 + float(bay) * 3.5, 6.4, -6.05), GLASS)
	return Vector2(20.0, 14.0)


## A war memorial of the last war: a stone cross on steps.
static func memorial(kit: BuildingKit) -> void:
	kit.box(Vector3(3.0, 0.5, 3.0), Vector3(0.0, 0.25, 0.0), STONE)
	kit.box(Vector3(2.0, 0.5, 2.0), Vector3(0.0, 0.75, 0.0), STONE)
	kit.box(Vector3(0.5, 4.5, 0.5), Vector3(0.0, 3.25, 0.0), STONE)
	kit.box(Vector3(1.8, 0.45, 0.5), Vector3(0.0, 4.3, 0.0), STONE)


static func _window_row(kit: BuildingKit, w: float, d: float, height: float, skip_x: float, size: float) -> void:
	var count: int = maxi(2, floori(w / 2.4))
	for index: int in range(count):
		var x: float = -w * 0.5 + w * (float(index) + 0.5) / float(count)
		if absf(x - skip_x) < 1.0:
			continue
		kit.box(Vector3(1.0 * size, 1.2 * size, 0.1), Vector3(x, height, -d * 0.5 - 0.04), GLASS)
		kit.box(Vector3(1.2 * size, 0.12, 0.22), Vector3(x, height - 0.66 * size, -d * 0.5 - 0.08), FRAME)


# ---------------------------------------------------------------------------
# The farms
# ---------------------------------------------------------------------------

## An oast house: a weatherboarded stowage with a round brick kiln, its
## conical roof and the white cowl on top.
static func oast(kit: BuildingKit, rng: RandomNumberGenerator) -> Vector2:
	kit.walls(8.0, 6.5, 13.0, Vector3(0.0, 0.0, 3.0), WEATHERBOARD)
	kit.roof(Vector3(8.8, 3.6, 13.6), Vector3(0.0, 6.5, 3.0), RED_TILE)
	var kilns: int = 1 if rng.randf() < 0.6 else 2
	for index: int in range(kilns):
		var z: float = -6.5 - float(index) * 7.6
		kit.cylinder(3.4, 3.4, 7.0 + BuildingKit.SKIRT, Vector3(0.0, -BuildingKit.SKIRT, z), BRICK, 14, true)
		kit.cylinder(3.7, 0.55, 5.6, Vector3(0.0, 7.0, z), BROWN_TILE, 14)
		kit.box(Vector3(1.1, 1.5, 1.4), Vector3(0.0, 13.2, z), WHITE)
		kit.roof(Vector3(1.4, 0.6, 1.6), Vector3(0.0, 13.95, z), WHITE)
		kit.box(Vector3(0.1, 0.1, 1.6), Vector3(0.0, 14.0, z - 1.0), WHITE)
	return Vector2(9.0, 26.0)


## A big black-weatherboarded barn.
static func barn(kit: BuildingKit) -> Vector2:
	kit.walls(10.0, 6.5, 18.0, Vector3.ZERO, BLACK_BOARD)
	kit.roof(Vector3(11.0, 5.0, 18.8), Vector3(0.0, 6.5, 0.0), SLATE)
	kit.box(Vector3(4.0, 4.6, 0.14), Vector3(0.0, 2.3, -9.05), Color("4a3a2a"))
	return Vector2(11.0, 19.0)


## A rick of hay.
static func haystack(kit: BuildingKit, rng: RandomNumberGenerator) -> void:
	var r: float = rng.randf_range(2.4, 3.2)
	var hay: Color = Color("d8b65a")
	kit.cylinder(r, r * 0.95, 2.8, Vector3(0.0, -0.4, 0.0), hay, 10)
	kit.cylinder(r * 1.05, 0.2, 2.6, Vector3(0.0, 2.4, 0.0), hay.darkened(0.08), 10)


## A farmstead: a farmhouse, a barn, an oast house and ricks round a yard.
static func farm(kit: BuildingKit, rng: RandomNumberGenerator) -> void:
	var origin: Vector3 = kit.frame.origin
	var yaw: float = kit.frame.basis.get_euler().y
	var turn: Basis = Basis(Vector3.UP, yaw)
	kit.at(origin + turn * Vector3(0.0, 0.0, -14.0), yaw)
	house(kit, rng, 10.0)
	kit.at(origin + turn * Vector3(18.0, 0.0, 4.0), yaw + PI * 0.5)
	barn(kit)
	kit.at(origin + turn * Vector3(-17.0, 0.0, 8.0), yaw + PI)
	oast(kit, rng)
	for index: int in range(rng.randi_range(1, 3)):
		kit.at(origin + turn * Vector3(6.0 + float(index) * 7.0, 0.0, 22.0), 0.0)
		haystack(kit, rng)


# ---------------------------------------------------------------------------
# Landmarks
# ---------------------------------------------------------------------------

## A smock mill: a brick base, a white weatherboarded tower tapering up to
## the cap. The sails are separate (see windmill_sails) so they can turn.
static func windmill(kit: BuildingKit) -> void:
	kit.cylinder(5.0, 5.0, 3.2 + BuildingKit.SKIRT, Vector3(0.0, -BuildingKit.SKIRT, 0.0), BRICK, 8, true)
	kit.cylinder(4.3, 2.6, 13.0, Vector3(0.0, 3.2, 0.0), WEATHERBOARD, 8, true)
	kit.cylinder(5.6, 5.6, 0.3, Vector3(0.0, 3.3, 0.0), WOOD, 8)
	kit.ball(Vector3(5.4, 3.6, 6.0), Vector3(0.0, 16.6, 0.0), WHITE)
	kit.box(Vector3(1.0, 2.0, 0.12), Vector3(0.0, 1.0, -5.0), DOOR_COLOURS[0])
	for level: float in [6.0, 10.0, 13.5]:
		kit.box(Vector3(0.7, 0.9, 0.12), Vector3(0.0, level, -(4.3 - (level - 3.2) / 13.0 * 1.7) - 0.05), GLASS)


## Four sails on a cross, 22 m from tip to tip, built round their hub.
static func windmill_sails(kit: BuildingKit) -> void:
	for blade: int in range(4):
		var spin: Basis = Basis(Vector3.BACK, float(blade) * PI * 0.5)
		kit.box(Vector3(0.35, 11.0, 0.3), spin * Vector3(0.0, 5.5, 0.0), WOOD, false, spin)
		kit.box(Vector3(2.0, 8.0, 0.12), spin * Vector3(1.05, 6.6, 0.0), WHITE, false, spin)


## A lighthouse: a tapering white tower with red bands, the gallery, the
## lantern (lit) and its dome, and the keeper's cottage.
static func lighthouse(kit: BuildingKit, rng: RandomNumberGenerator) -> void:
	var red: Color = Color("b8352a")
	kit.cylinder(3.8, 2.7, 24.0 + BuildingKit.SKIRT, Vector3(0.0, -BuildingKit.SKIRT, 0.0), WHITE, 14, true)
	for band: float in [7.0, 15.0]:
		kit.cylinder(3.68 - band * 0.046, 3.5 - band * 0.046, 3.0, Vector3(0.0, band, 0.0), red, 14)
	kit.cylinder(3.6, 3.6, 0.4, Vector3(0.0, 24.0, 0.0), STEEL, 14)
	kit.cylinder(2.1, 2.1, 3.0, Vector3(0.0, 24.4, 0.0), LAMP, 12)
	kit.set_finish(LAMP, 0.6, 1.6)
	kit.cylinder(2.3, 0.4, 2.0, Vector3(0.0, 27.4, 0.0), red, 12)
	var origin: Vector3 = kit.frame.origin
	var yaw: float = kit.frame.basis.get_euler().y
	kit.at(origin + Basis(Vector3.UP, yaw) * Vector3(-12.0, 0.0, 4.0), yaw)
	house(kit, rng, 9.0, WHITE)


## A Martello tower: squat, round, thick-walled, with a gun on the roof.
static func martello(kit: BuildingKit) -> void:
	kit.cylinder(9.5, 8.2, 10.0 + BuildingKit.SKIRT, Vector3(0.0, -BuildingKit.SKIRT, 0.0), STONE, 16, true)
	kit.cylinder(8.4, 8.4, 1.2, Vector3(0.0, 10.0, 0.0), STONE.darkened(0.08), 16)
	kit.cylinder(1.4, 1.4, 1.2, Vector3(0.0, 10.0, 0.0), STEEL, 8)
	kit.cylinder(0.25, 0.25, 4.0, Vector3(0.0, 10.8, 0.0), STEEL, 6, false, Basis(Vector3.RIGHT, -1.25))
	kit.box(Vector3(1.4, 2.4, 0.3), Vector3(0.0, 5.0, -8.95), DOOR_COLOURS[3])


## A castle on the cliffs: a great square keep with corner turrets, inside
## a curtain wall of towers.
static func castle(kit: BuildingKit) -> void:
	var stone: Color = Color("bdb6a4")
	kit.walls(26.0, 26.0, 26.0, Vector3.ZERO, stone)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		kit.walls(6.0, 31.0, 6.0, Vector3(corner.x * 12.0, 0.0, corner.y * 12.0), stone)
	for step: int in range(8):
		for side: float in [-1.0, 1.0]:
			var along: float = -9.0 + float(step) * 2.6
			kit.box(Vector3(1.2, 1.4, 1.0), Vector3(along, 26.7, side * 12.6), stone)
			kit.box(Vector3(1.0, 1.4, 1.2), Vector3(side * 12.6, 26.7, along), stone)
	var ring: int = 10
	for index: int in range(ring):
		var angle: float = TAU * float(index) / float(ring)
		var next: float = TAU * float(index + 1) / float(ring)
		var a: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * 72.0
		var b: Vector3 = Vector3(cos(next), 0.0, sin(next)) * 72.0
		var middle: Vector3 = (a + b) * 0.5
		var yaw: float = atan2(b.x - a.x, b.z - a.z)
		if index != 7:
			kit.box(Vector3(3.5, 9.0 + BuildingKit.SKIRT, a.distance_to(b)), middle + Vector3(0.0, (9.0 - BuildingKit.SKIRT) * 0.5, 0.0), stone, true, Basis(Vector3.UP, yaw))
		kit.cylinder(5.0, 5.0, 13.0 + BuildingKit.SKIRT, a + Vector3(0.0, -BuildingKit.SKIRT, 0.0), stone, 10, true)
	kit.box(Vector3(18.0, 0.3, 18.0), Vector3(0.0, 0.1, -76.0), Color("8b8676"))


## A Chain Home radar station: three steel transmitter masts 110 m high in a
## line, four wooden receiver towers 73 m high, and the blast-walled blocks.
static func radar_station(kit: BuildingKit) -> void:
	for index: int in range(3):
		_lattice_mast(kit, Vector3(-55.0 + float(index) * 55.0, 0.0, -40.0), 110.0, 6.0, STEEL, true)
	for index: int in range(4):
		_lattice_mast(kit, Vector3(-60.0 + float(index) * 40.0, 0.0, 70.0), 73.0, 3.6, WOOD, false)
	kit.at(kit.frame * Vector3(-20.0, 0.0, 15.0), kit.frame.basis.get_euler().y)
	kit.walls(20.0, 5.0, 11.0, Vector3.ZERO, CONCRETE)
	kit.box(Vector3(21.0, 0.6, 12.0), Vector3(0.0, 5.3, 0.0), CONCRETE.darkened(0.1))
	kit.walls(24.0, 3.5, 1.2, Vector3(0.0, 0.0, -8.5), EARTH)
	kit.at(kit.frame * Vector3(48.0, 0.0, 0.0), kit.frame.basis.get_euler().y)
	nissen_hut(kit)
	kit.at(kit.frame * Vector3(9.0, 0.0, 0.0), kit.frame.basis.get_euler().y)
	nissen_hut(kit)


## A tower of four legs braced by platforms, [param height] high and
## [param width] across at the foot.
static func _lattice_mast(kit: BuildingKit, base: Vector3, height: float, width: float, colour: Color, arms: bool) -> void:
	var half: float = width * 0.5
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		kit.box(Vector3(0.45, height + BuildingKit.SKIRT, 0.45), base + Vector3(corner.x * half, (height - BuildingKit.SKIRT) * 0.5, corner.y * half), colour)
	var levels: int = floori(height / 14.0)
	for level: int in range(1, levels + 1):
		var y: float = float(level) * height / float(levels)
		kit.box(Vector3(width + 0.6, 0.3, width + 0.6), base + Vector3(0.0, y, 0.0), colour)
		if arms and level >= levels - 2:
			kit.box(Vector3(width + 14.0, 0.35, 0.5), base + Vector3(0.0, y - 1.5, 0.0), colour)
	# Diagonal bracing on two faces, so it reads as a lattice from afar.
	var bays: int = floori(height / 7.0)
	for bay: int in range(bays):
		var y: float = (float(bay) + 0.5) * height / float(bays)
		var rise: float = height / float(bays)
		var lean: float = atan2(width, rise)
		var length: float = sqrt(width * width + rise * rise)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(0.18, length, 0.18), base + Vector3(0.0, y, side * half), colour, false, Basis(Vector3.BACK, lean * (1.0 if bay % 2 == 0 else -1.0)))
	kit.solids.append([kit.frame * Transform3D(Basis.IDENTITY, base + Vector3(0.0, height * 0.5, 0.0)), Vector3(width, height, width)])


## A Royal Observer Corps post on a hilltop: a sandbagged ring with the
## plotting instrument, a hut and the flag.
static func observer_post(kit: BuildingKit, rng: RandomNumberGenerator) -> void:
	sandbag_ring(kit, Vector3.ZERO, 3.2)
	kit.box(Vector3(0.7, 1.0, 0.7), Vector3(0.0, 0.5, 0.0), WOOD)
	kit.box(Vector3(0.15, 0.4, 0.9), Vector3(0.0, 1.2, 0.0), STEEL)
	kit.walls(3.0, 2.4, 2.4, Vector3(6.0, 0.0, 2.0), WOOD)
	kit.roof(Vector3(3.2, 0.8, 2.8), Vector3(6.0, 2.4, 2.0), BLACK_BOARD, Basis(Vector3.UP, PI * 0.5))
	kit.cylinder(0.07, 0.07, 7.0, Vector3(-4.0, 0.0, 2.0), WHITE, 4)
	kit.box(Vector3(1.6, 0.9, 0.05), Vector3(-3.15, 6.4, 2.0), Color("2b4a8a"))
	# The tent the observers sleep in.
	kit.roof(Vector3(2.4, 1.8, 3.2 + rng.randf()), Vector3(-6.0, 0.0, -3.0), Color("6b6b4a"))


## A searchlight battery: four sandbagged lights pointing up, the generator
## lorry and a hut.
static func searchlight_battery(kit: BuildingKit) -> void:
	for index: int in range(4):
		var at: Vector3 = Vector3(-27.0 + float(index) * 18.0, 0.0, float(index % 2) * 10.0)
		sandbag_ring(kit, at, 3.0)
		kit.cylinder(1.05, 1.05, 1.8, at + Vector3(0.0, 1.1, 0.0), STEEL, 10, false, Basis(Vector3.RIGHT, -0.9))
		kit.cylinder(0.95, 0.95, 0.06, at + Vector3(0.0, 1.1, 0.0) + Basis(Vector3.RIGHT, -0.9) * Vector3(0.0, 1.8, 0.0), LAMP, 10, false, Basis(Vector3.RIGHT, -0.9))
	kit.set_finish(LAMP, 0.6, 0.6)
	kit.box(Vector3(2.4, 2.6, 6.5), Vector3(4.0, 1.3, -14.0), CAMOUFLAGE)
	kit.at(kit.frame * Vector3(-12.0, 0.0, -18.0), kit.frame.basis.get_euler().y)
	nissen_hut(kit)


## A heavy anti-aircraft gun site: four 3.7-inch guns in sandbagged pits
## round a command post, and the huts.
static func gun_site(kit: BuildingKit) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var pit: Vector3 = Vector3(corner.x * 26.0, 0.0, corner.y * 22.0)
		gun_pit(kit, pit, Basis(Vector3.UP, atan2(corner.x, corner.y)))
	kit.walls(8.0, 2.6, 6.0, Vector3.ZERO, CONCRETE)
	kit.box(Vector3(8.6, 0.4, 6.6), Vector3(0.0, 2.8, 0.0), CONCRETE.darkened(0.1))
	kit.at(kit.frame * Vector3(0.0, 0.0, 48.0), kit.frame.basis.get_euler().y)
	nissen_hut(kit)
	kit.at(kit.frame * Vector3(9.0, 0.0, 0.0), kit.frame.basis.get_euler().y)
	nissen_hut(kit)


## A ring of sandbags round [param centre], [param radius] across inside.
static func sandbag_ring(kit: BuildingKit, centre: Vector3, radius: float) -> void:
	var bags: int = maxi(8, roundi(radius * 3.0))
	for index: int in range(bags):
		var angle: float = TAU * float(index) / float(bags)
		var spot: Vector3 = centre + Vector3(cos(angle), 0.0, sin(angle)) * (radius + 0.5)
		kit.box(Vector3(TAU * radius / float(bags) + 0.3, 1.2, 1.0), spot + Vector3(0.0, 0.5, 0.0), SANDBAG, false, Basis(Vector3.UP, -angle + PI * 0.5))


## A gun in a pit, its barrel up at forty degrees toward [param facing].
static func gun_pit(kit: BuildingKit, centre: Vector3, facing: Basis) -> void:
	sandbag_ring(kit, centre, 4.2)
	kit.box(Vector3(2.2, 1.2, 3.0), centre + Vector3(0.0, 0.6, 0.0), STEEL, false, facing)
	var elevation: Basis = facing * Basis(Vector3.RIGHT, -0.85)
	kit.cylinder(0.16, 0.13, 5.0, centre + Vector3(0.0, 1.3, 0.0), STEEL, 6, false, elevation)


# ---------------------------------------------------------------------------
# On the airfields
# ---------------------------------------------------------------------------

## A Bellman hangar: steel walls, a shallow arched roof in bays, the great
## doors across the front and a band of windows along each side.
static func hangar(kit: BuildingKit, width: float = 36.0, length: float = 46.0) -> void:
	var height: float = 8.5
	kit.walls(width, height, length, Vector3.ZERO, HANGAR_GREEN)
	var rise: float = 4.0
	var radius: float = (width * width * 0.25 + rise * rise) / (2.0 * rise)
	var spread: float = asin(width * 0.5 / radius)
	var slabs: int = 8
	for index: int in range(slabs):
		var angle: float = -spread + spread * 2.0 * (float(index) + 0.5) / float(slabs)
		var spot: Vector3 = Vector3(sin(angle) * radius, height + rise - radius + cos(angle) * radius, 0.0)
		kit.box(Vector3(width / float(slabs) * 1.06, 0.4, length + 0.6), spot, Color("59624e"), false, Basis(Vector3.BACK, -angle))
	kit.box(Vector3(width - 2.0, height - 0.6, 0.2), Vector3(0.0, (height - 0.6) * 0.5, -length * 0.5 - 0.1), Color("3c4436"))
	for panel: int in range(1, 6):
		kit.box(Vector3(0.18, height - 0.6, 0.3), Vector3(-width * 0.5 + 1.0 + (width - 2.0) * float(panel) / 6.0, (height - 0.6) * 0.5, -length * 0.5 - 0.15), Color("6d7663"))
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.15, 1.2, length - 4.0), Vector3(side * width * 0.5 + side * 0.05, height - 1.6, 0.0), GLASS)


## A blister hangar: a single arch of corrugated steel down to the ground.
static func blister_hangar(kit: BuildingKit) -> void:
	var arch: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	kit.cylinder(10.5, 10.5, 14.0, Vector3(0.0, 0.0, 7.0), NISSEN, 16, false, arch)
	kit.solids.append([kit.frame * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.5, 0.0)), Vector3(20.0, 7.0, 14.0)])


## A Nissen hut: a half-cylinder of corrugated iron with brick ends.
static func nissen_hut(kit: BuildingKit) -> void:
	var arch: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	kit.cylinder(2.75, 2.75, 11.0, Vector3(0.0, 0.0, 5.5), NISSEN, 12, false, arch)
	kit.box(Vector3(5.4, 2.7, 0.22), Vector3(0.0, 1.0, -5.5), BRICK)
	kit.box(Vector3(1.0, 2.0, 0.1), Vector3(0.0, 1.0, -5.65), DOOR_COLOURS[0])
	kit.box(Vector3(0.9, 0.7, 0.1), Vector3(1.6, 1.6, -5.65), GLASS)
	kit.box(Vector3(0.9, 0.7, 0.1), Vector3(-1.6, 1.6, -5.65), GLASS)
	kit.solids.append([kit.frame * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.3, 0.0)), Vector3(5.4, 2.6, 11.0)])


## The watch office (control tower) of 1939: two storeys, rendered, with a
## balcony and railings across the front and a glazed room on the roof.
static func watch_office(kit: BuildingKit) -> void:
	kit.walls(13.0, 7.6, 9.0, Vector3.ZERO, RENDER)
	kit.box(Vector3(13.8, 0.35, 9.8), Vector3(0.0, 7.75, 0.0), WHITE)
	for floor_y: float in [1.8, 5.4]:
		kit.box(Vector3(11.5, 1.4, 0.1), Vector3(0.0, floor_y, -4.55), GLASS)
		kit.box(Vector3(0.1, 1.4, 6.5), Vector3(-6.55, floor_y, 0.0), GLASS)
		kit.box(Vector3(0.1, 1.4, 6.5), Vector3(6.55, floor_y, 0.0), GLASS)
	kit.box(Vector3(13.0, 0.25, 2.2), Vector3(0.0, 3.85, -5.6), WHITE)
	for post: int in range(9):
		kit.box(Vector3(0.08, 1.0, 0.08), Vector3(-6.4 + float(post) * 1.6, 4.45, -6.6), WHITE)
	kit.box(Vector3(13.0, 0.08, 0.08), Vector3(0.0, 4.95, -6.6), WHITE)
	for post: int in range(9):
		kit.box(Vector3(0.08, 1.0, 0.08), Vector3(-6.4 + float(post) * 1.6, 8.4, -4.8), WHITE)
	kit.box(Vector3(13.0, 0.08, 0.08), Vector3(0.0, 8.9, -4.8), WHITE)
	kit.box(Vector3(5.0, 2.4, 4.0), Vector3(2.5, 9.1, 1.5), GLASS)
	kit.box(Vector3(5.6, 0.3, 4.6), Vector3(2.5, 10.45, 1.5), WHITE)
	kit.box(Vector3(1.2, 2.2, 0.12), Vector3(-4.5, 1.1, -4.56), DOOR_COLOURS[1])
	kit.box(Vector3(1.0, 0.25, 6.0), Vector3(7.2, 2.0, 1.0), CONCRETE, false, Basis(Vector3.RIGHT, 0.62))


## The signals square in front of the watch office, and the mast beside it.
static func signals_square(kit: BuildingKit) -> void:
	kit.box(Vector3(12.0, 0.1, 12.0), Vector3(0.0, 0.05, 0.0), Color("1f2226"))
	kit.box(Vector3(1.4, 0.12, 9.0), Vector3(-2.5, 0.06, 0.0), WHITE)
	kit.box(Vector3(1.4, 0.12, 9.0), Vector3(2.5, 0.06, 0.0), WHITE)
	kit.box(Vector3(5.0, 0.12, 1.4), Vector3(0.0, 0.06, 0.0), WHITE)
	kit.cylinder(0.12, 0.08, 14.0, Vector3(8.0, 0.0, 0.0), WHITE, 6)
	kit.box(Vector3(5.0, 0.12, 0.12), Vector3(8.0, 11.5, 0.0), WHITE)


## A windsock on its pole, streaming downwind (along +Z).
static func windsock(kit: BuildingKit) -> void:
	kit.cylinder(0.1, 0.07, 8.0, Vector3.ZERO, WHITE, 6)
	var stream: Basis = Basis(Vector3.RIGHT, PI * 0.5 + 0.18)
	kit.cylinder(0.55, 0.25, 1.5, Vector3(0.0, 7.8, 0.0), Color("e8662a"), 8, false, stream)
	kit.cylinder(0.25, 0.15, 1.5, Vector3(0.0, 7.8, 0.0) + stream * Vector3(0.0, 1.5, 0.0), WHITE, 8, false, stream)


## Aviation fuel: three tanks on cradles inside an earth bank.
static func fuel_dump(kit: BuildingKit) -> void:
	for index: int in range(3):
		var tank: Basis = Basis(Vector3.BACK, PI * 0.5)
		kit.cylinder(1.6, 1.6, 9.0, Vector3(-4.5, 1.9, -5.0 + float(index) * 5.0), Color("7a8268"), 12, false, tank)
	kit.walls(16.0, 2.2, 1.2, Vector3(0.0, 0.0, -9.0), EARTH)
	kit.walls(16.0, 2.2, 1.2, Vector3(0.0, 0.0, 9.0), EARTH)
	kit.walls(1.2, 2.2, 19.0, Vector3(-8.0, 0.0, 0.0), EARTH)


## A water tower: a tank on four legs.
static func water_tower(kit: BuildingKit) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		kit.box(Vector3(0.4, 12.0 + BuildingKit.SKIRT, 0.4), Vector3(corner.x * 2.4, (12.0 - BuildingKit.SKIRT) * 0.5, corner.y * 2.4), STEEL)
	kit.box(Vector3(6.2, 4.0, 6.2), Vector3(0.0, 14.0, 0.0), Color("7d8478"), true)


## An E-shaped blast pen of earth, open toward -Z, for a fighter at dispersal.
static func blast_pen(kit: BuildingKit) -> void:
	kit.walls(26.0, 3.2, 3.5, Vector3(0.0, 0.0, 9.0), EARTH)
	kit.walls(3.5, 3.2, 18.0, Vector3(-13.0, 0.0, 1.0), EARTH)
	kit.walls(3.5, 3.2, 18.0, Vector3(13.0, 0.0, 1.0), EARTH)
	kit.walls(3.0, 2.4, 9.0, Vector3(0.0, 0.0, 5.0), EARTH, false)


## A Bofors gun in a sandbagged pit, for the airfield's defence.
static func bofors_pit(kit: BuildingKit) -> void:
	gun_pit(kit, Vector3.ZERO, Basis.IDENTITY)
