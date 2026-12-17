extends Node3D
## Root world scene bootstrap for GTA HK.

@onready var world_environment: WorldEnvironment = $EnvironmentRoot/WorldEnvironment
@onready var world_root: Node3D = $WorldRoot
@onready var entities_root: Node3D = $EntitiesRoot
@onready var ui_root: CanvasLayer = $UIRoot


func _ready() -> void:
	if world_environment and world_environment.environment:
		world_environment.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	assert(EventBus != null, "EventBus autoload must be initialized.")
	assert(GameState != null, "GameState autoload must be initialized.")
