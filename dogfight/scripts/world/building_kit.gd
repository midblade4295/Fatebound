class_name BuildingKit
extends RefCounted
## Builds a group of structures (a station, a town, a landmark) out of simple
## shapes in flat colours, and turns the lot into ONE mesh instance with a
## surface per colour, plus one static body holding a box for every part
## that should be solid. A town of a hundred houses is a dozen draw calls.
##
## Shapes are placed in the frame set by at(): its origin and which way it
## faces (yaw). A structure is modelled with its front toward local -Z, its
## sides along X and up along Y, standing on y = 0.
##
## Walls are usually given a skirt: they carry on a few metres below y = 0,
## so a building on uneven ground never shows daylight under it.

const SKIRT: float = 3.0

## Boxes to make solid: [Transform3D (in the kit's own space), size].
var solids: Array[Array] = []
var frame: Transform3D = Transform3D.IDENTITY

var _tools: Dictionary[String, SurfaceTool] = {}
var _colours: Dictionary[String, Color] = {}
var _shininess: Dictionary[String, float] = {}
var _glow: Dictionary[String, float] = {}


## Sets where the next shapes go: [param origin] in the kit's space, turned
## [param yaw] round the vertical.
func at(origin: Vector3, yaw: float = 0.0) -> BuildingKit:
	frame = Transform3D(Basis(Vector3.UP, yaw), origin)
	return self


## A box [param size] with its middle at [param centre], turned by [param tilt].
func box(size: Vector3, centre: Vector3, colour: Color, solid: bool = false, tilt: Basis = Basis.IDENTITY) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	_add(mesh, Transform3D(tilt, centre), colour)
	if solid:
		solids.append([frame * Transform3D(tilt, centre), size])


## Walls from the ground (and a skirt below it) up to [param height].
func walls(width: float, height: float, depth: float, centre: Vector3, colour: Color, solid: bool = true) -> void:
	box(Vector3(width, height + SKIRT, depth), centre + Vector3(0.0, (height - SKIRT) * 0.5, 0.0), colour, solid)


## A pitched roof: a triangular prism [param size] (x across the gable, y
## up to the ridge, z along the ridge) whose base is centred on [param base].
func roof(size: Vector3, base: Vector3, colour: Color, tilt: Basis = Basis.IDENTITY) -> void:
	var mesh: PrismMesh = PrismMesh.new()
	mesh.size = size
	_add(mesh, Transform3D(tilt, base + tilt * Vector3(0.0, size.y * 0.5, 0.0)), colour)


## A cylinder (or a cone, with one radius 0) standing on [param base].
func cylinder(bottom_radius: float, top_radius: float, height: float, base: Vector3, colour: Color,
		segments: int = 12, solid: bool = false, tilt: Basis = Basis.IDENTITY) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.bottom_radius = bottom_radius
	mesh.top_radius = top_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	_add(mesh, Transform3D(tilt, base + tilt * Vector3(0.0, height * 0.5, 0.0)), colour)
	if solid:
		var widest: float = maxf(bottom_radius, top_radius) * 1.6
		solids.append([frame * Transform3D(tilt, base + tilt * Vector3(0.0, height * 0.5, 0.0)), Vector3(widest, height, widest)])


## A ball squashed to [param size] across, centred on [param centre].
func ball(size: Vector3, centre: Vector3, colour: Color, segments: int = 10) -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = segments
	mesh.rings = maxi(segments >> 1, 3)
	_add(mesh, Transform3D(Basis.from_scale(size), centre), colour)


## A flat ribbon on the ground from [param from] to [param to] (y is the
## height to lay it at), [param width] across: a road, a taxiway, a path.
func strip(from: Vector3, to: Vector3, width: float, colour: Color) -> void:
	var along: Vector3 = to - from
	var length: float = Vector2(along.x, along.z).length()
	if length < 0.01:
		return
	var yaw: float = atan2(along.x, along.z)
	box(Vector3(width, 0.08, length + width * 0.5), (from + to) * 0.5, colour, false, Basis(Vector3.UP, yaw))


## Makes the parts of glass glint a little, and those of a lamp glow.
func set_finish(colour: Color, shininess: float, glow: float = 0.0) -> void:
	var key: String = colour.to_html()
	_shininess[key] = shininess
	_glow[key] = glow


## True if nothing has been added.
func is_empty() -> bool:
	return _tools.is_empty()


## The finished group: a node holding the mesh (drawn out to [param sight]
## metres) and a body with the solid parts.
func build(group_name: String, sight: float, solid_layer: int = 1) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = group_name
	var mesh: ArrayMesh = ArrayMesh.new()
	for key: String in _tools:
		var tool: SurfaceTool = _tools[key]
		tool.commit(mesh)
		var glow: float = _glow.get(key, 0.0)
		var shine: float = _shininess.get(key, 0.1)
		mesh.surface_set_material(mesh.get_surface_count() - 1, ToonMaterials.toon(_colours[key], glow, shine))
	var shapes: MeshInstance3D = MeshInstance3D.new()
	shapes.name = "Shapes"
	shapes.mesh = mesh
	shapes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	shapes.visibility_range_end = sight
	shapes.visibility_range_end_margin = 400.0
	group.add_child(shapes)
	if not solids.is_empty():
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "Solid"
		body.collision_layer = solid_layer
		body.collision_mask = 0
		for solid: Array in solids:
			var place: Transform3D = solid[0]
			var size: Vector3 = solid[1]
			var shape: BoxShape3D = BoxShape3D.new()
			shape.size = size
			var collider: CollisionShape3D = CollisionShape3D.new()
			collider.shape = shape
			collider.transform = place
			body.add_child(collider)
		group.add_child(body)
	return group


func _add(mesh: PrimitiveMesh, place: Transform3D, colour: Color) -> void:
	var key: String = colour.to_html()
	if not _tools.has(key):
		var tool: SurfaceTool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = tool
		_colours[key] = colour
	_tools[key].append_from(mesh, 0, frame * place)
