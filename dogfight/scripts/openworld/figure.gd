class_name Figure
extends Node3D
## A person: the pilot on foot, and everyone they meet. Built from a few
## rounded blocks in the game's flat colours, 1.75 m tall, standing on its
## own origin and facing -Z. It can swing its arms and legs to walk.

enum Hat { NONE, FLYING_HELMET, PEAKED_CAP, FLAT_CAP }

const SKIN: Color = Color("f0c39a")
const BOOT: Color = Color("3a2c22")
## Arms and legs swing this far (radians) at a full walk, this many times a
## metre walked.
const STRIDE_SWING: float = 0.7
const STRIDES_PER_METRE: float = 1.6

var _limbs: Array[Node3D] = []
var _phase: float = 0.0
var _swing: float = 0.0


## [param coat] is the jacket, [param trousers] the legs, [param hat_color]
## whatever is on the head.
static func make(coat: Color, trousers: Color, hat: Hat, hat_color: Color) -> Figure:
	var figure: Figure = Figure.new()
	figure._build(coat, trousers, hat, hat_color)
	return figure


## The pilot: leather flying jacket, blue-grey trousers, flying helmet.
static func pilot() -> Figure:
	return make(Color("7a5230"), Color("56647c"), Hat.FLYING_HELMET, Color("5a3d24"))


## An officer in air-force blue with a peaked cap.
static func officer() -> Figure:
	return make(Color("4c5f85"), Color("4c5f85"), Hat.PEAKED_CAP, Color("3d4d70"))


## A fitter in oil-stained overalls and a flat cap.
static func mechanic() -> Figure:
	return make(Color("6b7f8c"), Color("6b7f8c"), Hat.FLAT_CAP, Color("4a4038"))


## Somebody from the village.
static func villager(coat: Color) -> Figure:
	return make(coat, Color("5b5046"), Hat.FLAT_CAP, Color("6a5a48"))


## Moves the arms and legs for having walked [param distance] metres this
## frame (0 lets them come to rest).
func walk(distance: float, delta: float) -> void:
	var walking: float = 1.0 if distance > 0.001 else 0.0
	_swing = move_toward(_swing, walking, delta * 6.0)
	_phase += distance * STRIDES_PER_METRE * TAU * 0.5
	var angle: float = sin(_phase) * STRIDE_SWING * _swing
	for index: int in range(_limbs.size()):
		# Left leg and right arm go forward together.
		var side: float = 1.0 if index == 0 or index == 3 else -1.0
		_limbs[index].rotation.x = angle * side * (1.0 if index < 2 else 0.8)


## Working on something in front of them at chest height: arms up and busy,
## now one, now the other.
func work(delta: float) -> void:
	_phase += delta * 5.0
	_swing = 0.0
	for index: int in range(_limbs.size()):
		if index < 2:
			_limbs[index].rotation.x = 0.0
		else:
			var side: float = 1.0 if index == 2 else -1.0
			_limbs[index].rotation.x = -1.25 + sin(_phase + side * 1.7) * 0.35


## Standing about, shifting a little.
func idle(delta: float) -> void:
	_phase += delta
	for index: int in range(_limbs.size()):
		_limbs[index].rotation.x = move_toward(_limbs[index].rotation.x, sin(_phase * 0.7 + float(index)) * 0.05, delta)


func _build(coat: Color, trousers: Color, hat: Hat, hat_color: Color) -> void:
	var cloth: Material = ToonMaterials.toon(coat, 0.0, 0.15)
	var legs: Material = ToonMaterials.toon(trousers, 0.0, 0.15)
	var skin: Material = ToonMaterials.toon(SKIN, 0.0, 0.15)
	var boots: Material = ToonMaterials.toon(BOOT, 0.0, 0.1)
	# Legs hang from the hips and arms from the shoulders, so they swing.
	for side: float in [-1.0, 1.0]:
		var hip: Node3D = _joint(Vector3(side * 0.11, 0.88, 0.0))
		_block(hip, legs, Vector3(0.17, 0.74, 0.19), Vector3(0.0, -0.37, 0.0))
		_block(hip, boots, Vector3(0.18, 0.16, 0.28), Vector3(0.0, -0.80, -0.04))
		_limbs.append(hip)
	_block(self, cloth, Vector3(0.44, 0.62, 0.26), Vector3(0.0, 1.17, 0.0))
	for side: float in [-1.0, 1.0]:
		var shoulder: Node3D = _joint(Vector3(side * 0.29, 1.42, 0.0))
		_block(shoulder, cloth, Vector3(0.13, 0.58, 0.15), Vector3(0.0, -0.27, 0.0))
		_block(shoulder, skin, Vector3(0.11, 0.11, 0.12), Vector3(0.0, -0.61, 0.0))
		_limbs.append(shoulder)
	var head: MeshInstance3D = _ball(self, skin, Vector3(0.25, 0.27, 0.26), Vector3(0.0, 1.62, 0.0))
	var top: Material = ToonMaterials.toon(hat_color, 0.0, 0.15)
	match hat:
		Hat.FLYING_HELMET:
			_ball(self, top, Vector3(0.28, 0.25, 0.29), Vector3(0.0, 1.66, 0.03))
			_block(self, ToonMaterials.toon(Color("2b2f36"), 0.0, 0.3), Vector3(0.22, 0.07, 0.06), Vector3(0.0, 1.70, -0.12))
		Hat.PEAKED_CAP:
			_block(self, top, Vector3(0.27, 0.09, 0.27), Vector3(0.0, 1.78, 0.0))
			_block(self, ToonMaterials.toon(Color("20242c"), 0.0, 0.2), Vector3(0.22, 0.025, 0.12), Vector3(0.0, 1.745, -0.17))
		Hat.FLAT_CAP:
			_block(self, top, Vector3(0.27, 0.06, 0.30), Vector3(0.0, 1.765, -0.02))
		_:
			pass
	head.name = "Head"


func _joint(place: Vector3) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.position = place
	add_child(joint)
	return joint


func _block(parent: Node3D, material: Material, size: Vector3, place: Vector3) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _piece(parent, mesh, material, place)


func _ball(parent: Node3D, material: Material, size: Vector3, place: Vector3) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 5
	var piece: MeshInstance3D = _piece(parent, mesh, material, place)
	piece.scale = size
	return piece


func _piece(parent: Node3D, mesh: Mesh, material: Material, place: Vector3) -> MeshInstance3D:
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.position = place
	parent.add_child(piece)
	return piece
