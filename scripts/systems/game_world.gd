extends Node2D
class_name GameWorld
## GameWorld - Main game scene controller

signal game_ready

@export_group("World Setup")
@export var team1_spawn: Marker2D
@export var team2_spawn: Marker2D
@export var ai_spawners: Array[AISpawner] = []

@export_group("Scenes")
@export var peon_scene: PackedScene
@export var warrior_scene: PackedScene
@export var archer_scene: PackedScene

var _is_initialized: bool = false


func _ready() -> void:
	# Wait for network to be ready
	await get_tree().create_timer(0.5).timeout
	_initialize_game()


func _initialize_game() -> void:
	if _is_initialized:
		return

	_is_initialized = true

	# Spawn initial unit for local player
	if multiplayer.is_server():
		_spawn_initial_units()
		_start_ai_spawners()

		# Start game
		NetworkManager.sync_game_start.rpc()
	else:
		# Client waits for server to spawn units
		pass

	game_ready.emit()


func _spawn_initial_units() -> void:
	# Spawn a peon for each player
	for player_id in GameManager.players:
		var player_data: GameManager.PlayerData = GameManager.players[player_id]
		var spawn_pos: Vector2

		if player_data.team == GameManager.Team.TEAM_1 and team1_spawn:
			spawn_pos = team1_spawn.global_position
		elif player_data.team == GameManager.Team.TEAM_2 and team2_spawn:
			spawn_pos = team2_spawn.global_position
		else:
			spawn_pos = Vector2(400, 300)

		# Add some random offset
		spawn_pos += Vector2(randf_range(-50, 50), randf_range(-50, 50))

		_spawn_unit_for_player(player_id, "peon", spawn_pos)


func _spawn_unit_for_player(player_id: int, unit_type: String, position: Vector2) -> Node2D:
	var scene: PackedScene

	match unit_type:
		"peon":
			scene = peon_scene if peon_scene else preload("res://scenes/units/peon.tscn") if ResourceLoader.exists("res://scenes/units/peon.tscn") else null
		"warrior":
			scene = warrior_scene if warrior_scene else preload("res://scenes/units/warrior.tscn") if ResourceLoader.exists("res://scenes/units/warrior.tscn") else null
		"archer":
			scene = archer_scene if archer_scene else preload("res://scenes/units/archer.tscn") if ResourceLoader.exists("res://scenes/units/archer.tscn") else null
		_:
			push_error("Unknown unit type: ", unit_type)
			return null

	if not scene:
		push_error("Scene not found for unit type: ", unit_type)
		return null

	var unit: BaseUnit = scene.instantiate()
	unit.global_position = position
	unit.owner_player_id = player_id

	var player_data: GameManager.PlayerData = GameManager.get_player(player_id)
	if player_data:
		unit.team = player_data.team

	unit.is_local_player = (player_id == GameManager.local_player_id)

	add_child(unit)

	GameManager.set_player_unit(player_id, unit)
	NetworkManager.sync_unit_spawned.rpc(player_id, str(unit.get_path()))

	return unit


func _start_ai_spawners() -> void:
	for spawner in ai_spawners:
		if spawner:
			spawner.start_spawning()


func get_spawn_position_for_team(team: GameManager.Team) -> Vector2:
	if team == GameManager.Team.TEAM_1 and team1_spawn:
		return team1_spawn.global_position
	elif team == GameManager.Team.TEAM_2 and team2_spawn:
		return team2_spawn.global_position
	return Vector2(400, 300)
