extends StaticBody2D
class_name BaseBuilding
## BaseBuilding - Base class for all RTS buildings

signal health_changed(current: int, maximum: int)
signal destroyed
signal construction_started
signal construction_progress_changed(progress: float)
signal construction_completed
signal unit_queued(unit_type: String, player_id: int)
signal unit_spawned(unit: Node2D)

enum BuildingState { CONSTRUCTING, ACTIVE, DESTROYED }

@export_group("Building Properties")
@export var building_type: String = "base"
@export var building_name: String = "Building"
@export var max_health: int = 500
@export var armor: int = 2
@export var build_time: float = 30.0  # Total build points needed
@export var gold_cost: int = 100
@export var wood_cost: int = 50

@export_group("Unit Production")
@export var can_produce_units: bool = false
@export var produceable_unit_types: Array[String] = []
@export var spawn_offset: Vector2 = Vector2(0, 50)

@export_group("Network")
@export var team: GameManager.Team = GameManager.Team.TEAM_1

var current_health: int
var current_state: BuildingState = BuildingState.CONSTRUCTING
var build_progress: float = 0.0

# Unit production queue
var _production_queue: Array = []  # [{unit_type: String, player_id: int, progress: float, time: float}]
var _is_producing: bool = false


func _ready() -> void:
	current_health = 0 if current_state == BuildingState.CONSTRUCTING else max_health

	add_to_group("buildings")
	if current_state == BuildingState.CONSTRUCTING:
		add_to_group("construction_sites")

	if building_type in ["town_hall", "keep", "castle"]:
		add_to_group("resource_dropoff")


func _process(delta: float) -> void:
	if current_state == BuildingState.ACTIVE:
		_process_production_queue(delta)


func _process_production_queue(delta: float) -> void:
	if _production_queue.is_empty():
		_is_producing = false
		return

	_is_producing = true
	var current_production: Dictionary = _production_queue[0]
	current_production["progress"] += delta

	if current_production["progress"] >= current_production["time"]:
		_complete_production(current_production)
		_production_queue.pop_front()


func _complete_production(production_data: Dictionary) -> void:
	var unit_type: String = production_data["unit_type"]
	var player_id: int = production_data["player_id"]

	var unit := _spawn_unit(unit_type, player_id)
	if unit:
		unit_spawned.emit(unit)
		NetworkManager.sync_unit_spawned.rpc(player_id, str(unit.get_path()))


func _spawn_unit(unit_type: String, player_id: int) -> Node2D:
	var scene_path := "res://scenes/units/%s.tscn" % unit_type
	if not ResourceLoader.exists(scene_path):
		push_error("Unit scene not found: ", scene_path)
		return null

	var scene := load(scene_path) as PackedScene
	var unit: Node2D = scene.instantiate()

	unit.global_position = global_position + spawn_offset
	unit.owner_player_id = player_id
	unit.team = team

	# Determine if this is the local player's unit
	unit.is_local_player = (player_id == GameManager.local_player_id)

	get_tree().current_scene.add_child(unit)

	# Update GameManager
	GameManager.set_player_unit(player_id, unit)

	return unit


func add_build_progress(amount: float) -> bool:
	if current_state != BuildingState.CONSTRUCTING:
		return false

	build_progress += amount
	construction_progress_changed.emit(build_progress / build_time)

	# Also gradually increase health during construction
	current_health = int((build_progress / build_time) * max_health)
	health_changed.emit(current_health, max_health)

	if build_progress >= build_time:
		complete_construction()
		return true

	return false


func complete_construction() -> void:
	current_state = BuildingState.ACTIVE
	build_progress = build_time
	current_health = max_health

	remove_from_group("construction_sites")
	construction_completed.emit()


func start_construction() -> void:
	current_state = BuildingState.CONSTRUCTING
	build_progress = 0.0
	current_health = 0
	add_to_group("construction_sites")
	construction_started.emit()


func queue_unit(player_id: int, unit_type: String) -> bool:
	if current_state != BuildingState.ACTIVE:
		return false

	if not can_produce_units:
		return false

	if unit_type not in produceable_unit_types:
		return false

	# Get unit cost
	var cost := _get_unit_cost(unit_type)
	if not ResourceManager.can_afford(team, cost["gold"], cost["wood"]):
		return false

	# Spend resources
	ResourceManager.spend_resources(team, cost["gold"], cost["wood"])

	# Add to queue
	var production_time := _get_unit_production_time(unit_type)
	_production_queue.append({
		"unit_type": unit_type,
		"player_id": player_id,
		"progress": 0.0,
		"time": production_time
	})

	unit_queued.emit(unit_type, player_id)
	return true


func _get_unit_cost(unit_type: String) -> Dictionary:
	# Define costs for each unit type
	match unit_type:
		"peon":
			return {"gold": 50, "wood": 0}
		"warrior":
			return {"gold": 100, "wood": 20}
		"archer":
			return {"gold": 80, "wood": 40}
		_:
			return {"gold": 50, "wood": 0}


func _get_unit_production_time(unit_type: String) -> float:
	match unit_type:
		"peon":
			return 15.0
		"warrior":
			return 25.0
		"archer":
			return 22.0
		_:
			return 20.0


func take_damage(amount: int, attacker: Node2D = null) -> void:
	var effective_damage := max(1, amount - armor)
	current_health -= effective_damage
	health_changed.emit(current_health, max_health)

	if current_health <= 0:
		destroy()


func repair(amount: int) -> void:
	if current_state == BuildingState.DESTROYED:
		return

	current_health = min(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)


func destroy() -> void:
	current_state = BuildingState.DESTROYED
	destroyed.emit()
	# Don't immediately free - allow for visual destruction
	# queue_free()


func get_team() -> GameManager.Team:
	return team


func get_production_queue() -> Array:
	return _production_queue.duplicate()


func get_current_production_progress() -> float:
	if _production_queue.is_empty():
		return 0.0
	var current: Dictionary = _production_queue[0]
	return current["progress"] / current["time"]


func is_producing() -> bool:
	return _is_producing


func cancel_production(index: int = -1) -> bool:
	if _production_queue.is_empty():
		return false

	if index < 0:
		index = _production_queue.size() - 1

	if index >= _production_queue.size():
		return false

	var cancelled: Dictionary = _production_queue[index]

	# Refund partial resources
	var cost := _get_unit_cost(cancelled["unit_type"])
	var refund_percent := 0.75 if index > 0 else (1.0 - cancelled["progress"] / cancelled["time"]) * 0.75
	ResourceManager.add_team_resources(team, int(cost["gold"] * refund_percent), int(cost["wood"] * refund_percent))

	_production_queue.remove_at(index)
	return true
