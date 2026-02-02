extends Node2D
class_name AISpawner
## AISpawner - Spawns AI enemies at specified locations

signal enemy_spawned(enemy: Node2D)
signal wave_started(wave_number: int)
signal wave_completed(wave_number: int)
signal all_waves_completed

@export_group("Spawn Settings")
@export var enemy_scenes: Array[PackedScene] = []
@export var spawn_points: Array[Marker2D] = []
@export var spawn_radius: float = 50.0
@export var max_enemies: int = 20

@export_group("Wave Settings")
@export var use_waves: bool = true
@export var wave_interval: float = 60.0
@export var enemies_per_wave: int = 5
@export var wave_scaling: float = 1.2  # Multiplier per wave
@export var max_waves: int = 10  # 0 = infinite

@export_group("Continuous Spawn")
@export var continuous_spawn: bool = false
@export var spawn_interval: float = 10.0
@export var min_enemies: int = 3

var current_wave: int = 0
var _active_enemies: Array[Node2D] = []
var _wave_timer: float = 0.0
var _spawn_timer: float = 0.0
var _wave_enemies_remaining: int = 0
var _is_wave_active: bool = false


func _ready() -> void:
	# Auto-find spawn points if not set
	if spawn_points.is_empty():
		for child in get_children():
			if child is Marker2D:
				spawn_points.append(child)


func _process(delta: float) -> void:
	_clean_dead_enemies()

	if use_waves:
		_process_waves(delta)
	elif continuous_spawn:
		_process_continuous_spawn(delta)


func _process_waves(delta: float) -> void:
	if _is_wave_active:
		# Check if wave is complete
		if _wave_enemies_remaining <= 0 and _active_enemies.is_empty():
			_complete_wave()
	else:
		# Wait for next wave
		_wave_timer += delta
		if _wave_timer >= wave_interval:
			_start_next_wave()


func _process_continuous_spawn(delta: float) -> void:
	if _active_enemies.size() < min_enemies:
		_spawn_enemy()
		return

	if _active_enemies.size() >= max_enemies:
		return

	_spawn_timer += delta
	if _spawn_timer >= spawn_interval:
		_spawn_timer = 0.0
		_spawn_enemy()


func _clean_dead_enemies() -> void:
	_active_enemies = _active_enemies.filter(func(e): return is_instance_valid(e))


func _start_next_wave() -> void:
	current_wave += 1
	_wave_timer = 0.0
	_is_wave_active = true

	# Calculate enemies for this wave
	var base_enemies := enemies_per_wave
	var scaled_enemies := int(base_enemies * pow(wave_scaling, current_wave - 1))
	_wave_enemies_remaining = min(scaled_enemies, max_enemies - _active_enemies.size())

	wave_started.emit(current_wave)

	# Spawn wave enemies
	for i in range(_wave_enemies_remaining):
		_spawn_enemy()
		_wave_enemies_remaining -= 1


func _complete_wave() -> void:
	_is_wave_active = false
	wave_completed.emit(current_wave)

	if max_waves > 0 and current_wave >= max_waves:
		all_waves_completed.emit()


func _spawn_enemy() -> Node2D:
	if enemy_scenes.is_empty():
		push_error("No enemy scenes configured for spawner")
		return null

	if _active_enemies.size() >= max_enemies:
		return null

	# Pick random enemy type
	var scene: PackedScene = enemy_scenes[randi() % enemy_scenes.size()]

	# Pick spawn position
	var spawn_pos: Vector2
	if spawn_points.is_empty():
		spawn_pos = global_position
	else:
		var point: Marker2D = spawn_points[randi() % spawn_points.size()]
		spawn_pos = point.global_position

	# Add random offset within spawn radius
	var offset := Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf() * spawn_radius
	spawn_pos += offset

	# Instantiate enemy
	var enemy: Node2D = scene.instantiate()
	enemy.global_position = spawn_pos

	# Scale enemy stats based on wave
	if use_waves and enemy.has_method("scale_for_wave"):
		enemy.scale_for_wave(current_wave)

	get_tree().current_scene.add_child(enemy)
	_active_enemies.append(enemy)

	# Connect death signal
	if enemy.has_signal("died"):
		enemy.died.connect(_on_enemy_died.bind(enemy))

	enemy_spawned.emit(enemy)
	return enemy


func _on_enemy_died(killer: Node2D, enemy: Node2D) -> void:
	_active_enemies.erase(enemy)


func start_spawning() -> void:
	if use_waves:
		_start_next_wave()
	elif continuous_spawn:
		# Spawn initial enemies
		for i in range(min_enemies):
			_spawn_enemy()


func stop_spawning() -> void:
	_is_wave_active = false
	continuous_spawn = false


func get_active_enemy_count() -> int:
	_clean_dead_enemies()
	return _active_enemies.size()


func force_spawn_wave(enemy_count: int) -> void:
	for i in range(enemy_count):
		if _active_enemies.size() >= max_enemies:
			break
		_spawn_enemy()
