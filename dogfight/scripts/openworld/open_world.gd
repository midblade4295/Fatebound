extends Node3D
## Root of the open world: wires the manager, the camera, the HUD and the
## sound together once the land is built.

@onready var world_manager: WorldManager = $MatchManager
@onready var chase_camera: ChaseCamera = $ChaseCamera
@onready var hud: Hud = $HUD
@onready var battle_audio: BattleAudio = $BattleAudio


func _ready() -> void:
	var plane: PlaneActor = world_manager.local_slot().plane
	chase_camera.set_target(plane)
	hud.bind(world_manager, chase_camera, plane)
	battle_audio.bind(world_manager, plane)
	plane.audio.cockpit = true
