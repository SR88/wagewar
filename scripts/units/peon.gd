extends BaseUnit
class_name Peon
## Peon - Worker unit that gathers resources and constructs buildings

signal resource_gathered(resource_type: String, amount: int)
signal started_gathering(resource_node: Node2D)
signal stopped_gathering
signal started_building(building: Node2D)
signal building_complete(building: Node2D)

enum PeonState { IDLE, GATHERING, BUILDING, CARRYING, RETURNING }

@export_group("Gathering")
@export var gather_rate: float = 1.0  # Resources per second
@export var gather_amount: int = 1   # Amount per gather tick
@export var carry_capacity: int = 20  # Max resources carried
@export var gather_range: float = 40.0

@export_group("Building")
@export var build_rate: float = 10.0  # Build points per second

var current_state: PeonState = PeonState.IDLE
var carried_resource_type: String = ""
var carried_amount: int = 0

var _current_resource_node: Node2D
var _current_building_site: Node2D
var _gather_timer: float = 0.0
var _return_target: Node2D  # Town hall or drop-off point


func _ready() -> void:
	super._ready()
	unit_type = "peon"

	# Peon-specific stats
	max_health = 75
	move_speed = 180.0
	attack_damage = 5
	attack_range = 30.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)

	match current_state:
		PeonState.GATHERING:
			_process_gathering(delta)
		PeonState.BUILDING:
			_process_building(delta)
		PeonState.RETURNING:
			_process_returning(delta)


func _process_gathering(delta: float) -> void:
	if not is_instance_valid(_current_resource_node):
		stop_gathering()
		return

	# Check if still in range
	var dist := global_position.distance_to(_current_resource_node.global_position)
	if dist > gather_range * 1.5:
		stop_gathering()
		return

	# Gather resources over time
	var effective_rate := gather_rate * _stat_modifiers["gather_speed"]
	_gather_timer += delta * effective_rate

	if _gather_timer >= 1.0:
		_gather_timer -= 1.0
		_gather_resource()


func _gather_resource() -> void:
	if not is_instance_valid(_current_resource_node):
		return

	var amount := gather_amount
	var effective_capacity := int(carry_capacity * _stat_modifiers["carry_capacity"])

	# Check if we can carry more
	if carried_amount >= effective_capacity:
		# Inventory full, need to return
		start_returning()
		return

	# Try to extract from resource
	if _current_resource_node.has_method("extract_resource"):
		var extracted: Dictionary = _current_resource_node.extract_resource(amount)
		if extracted.get("amount", 0) > 0:
			var resource_type: String = extracted.get("type", "")

			# Apply resource bonuses from tech tree
			var bonus := 1.0
			if resource_type == "wood":
				bonus = _stat_modifiers["wood_bonus"]
			elif resource_type == "gold":
				bonus = _stat_modifiers["gold_bonus"]

			var final_amount := int(extracted["amount"] * bonus)

			# Handle resource type change
			if carried_resource_type != "" and carried_resource_type != resource_type:
				# Different resource type, deposit first
				start_returning()
				return

			carried_resource_type = resource_type
			carried_amount += final_amount

			resource_gathered.emit(resource_type, final_amount)

			# Award XP for gathering
			ExperienceManager.award_gathering_xp(self, resource_type, final_amount)

			if extracted.get("depleted", false):
				stop_gathering()


func _process_building(delta: float) -> void:
	if not is_instance_valid(_current_building_site):
		stop_building()
		return

	# Check if still in range
	var dist := global_position.distance_to(_current_building_site.global_position)
	if dist > gather_range * 2:
		stop_building()
		return

	# Apply build progress
	var effective_rate := build_rate * _stat_modifiers["build_speed"]
	if _current_building_site.has_method("add_build_progress"):
		var complete: bool = _current_building_site.add_build_progress(effective_rate * delta)
		if complete:
			_on_building_complete()


func _process_returning(delta: float) -> void:
	if not is_instance_valid(_return_target):
		# Find nearest drop-off point
		_return_target = _find_nearest_dropoff()
		if not _return_target:
			current_state = PeonState.IDLE
			return

	# Check if we've reached the drop-off
	var dist := global_position.distance_to(_return_target.global_position)
	if dist < gather_range:
		_deposit_resources()


func _find_nearest_dropoff() -> Node2D:
	var dropoffs := get_tree().get_nodes_in_group("resource_dropoff")
	var nearest: Node2D = null
	var nearest_dist := INF

	for dropoff in dropoffs:
		if not is_instance_valid(dropoff):
			continue
		# Only consider friendly dropoffs
		if dropoff.has_method("get_team") and dropoff.get_team() != team:
			continue

		var dist := global_position.distance_to(dropoff.global_position)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest = dropoff

	return nearest


func _deposit_resources() -> void:
	if carried_amount <= 0:
		current_state = PeonState.IDLE
		return

	# Add to team resources
	if carried_resource_type == "wood":
		ResourceManager.add_team_wood(team, carried_amount, owner_player_id)
	elif carried_resource_type == "gold":
		ResourceManager.add_team_gold(team, carried_amount, owner_player_id)

	carried_resource_type = ""
	carried_amount = 0
	current_state = PeonState.IDLE

	# Return to gathering if resource node still exists
	if is_instance_valid(_current_resource_node):
		start_gathering(_current_resource_node)


func _on_building_complete() -> void:
	building_complete.emit(_current_building_site)
	ExperienceManager.award_construction_xp(self)
	stop_building()


func try_interact() -> void:
	# Look for nearby interactable objects
	var interaction_range := gather_range * 1.5

	# First, check for resources
	var resources := get_tree().get_nodes_in_group("resources")
	for resource in resources:
		if not is_instance_valid(resource):
			continue
		var dist := global_position.distance_to(resource.global_position)
		if dist < interaction_range:
			start_gathering(resource)
			NetworkManager.broadcast_unit_action(self, "interact", {"target_path": str(resource.get_path()), "action": "gather"})
			return

	# Check for construction sites
	var buildings := get_tree().get_nodes_in_group("construction_sites")
	for building in buildings:
		if not is_instance_valid(building):
			continue
		if building.has_method("get_team") and building.get_team() != team:
			continue
		var dist := global_position.distance_to(building.global_position)
		if dist < interaction_range:
			start_building(building)
			NetworkManager.broadcast_unit_action(self, "interact", {"target_path": str(building.get_path()), "action": "build"})
			return

	# Check for drop-off if carrying resources
	if carried_amount > 0:
		var dropoffs := get_tree().get_nodes_in_group("resource_dropoff")
		for dropoff in dropoffs:
			if not is_instance_valid(dropoff):
				continue
			var dist := global_position.distance_to(dropoff.global_position)
			if dist < interaction_range:
				_deposit_resources()
				return


func _perform_interact(target_path: String) -> void:
	var target := get_node_or_null(target_path)
	if not target:
		return

	if target.is_in_group("resources"):
		start_gathering(target)
	elif target.is_in_group("construction_sites"):
		start_building(target)


func start_gathering(resource_node: Node2D) -> void:
	if current_state == PeonState.BUILDING:
		stop_building()

	_current_resource_node = resource_node
	current_state = PeonState.GATHERING
	_gather_timer = 0.0
	started_gathering.emit(resource_node)


func stop_gathering() -> void:
	_current_resource_node = null
	if current_state == PeonState.GATHERING:
		current_state = PeonState.IDLE
	stopped_gathering.emit()


func start_building(building_site: Node2D) -> void:
	if current_state == PeonState.GATHERING:
		stop_gathering()

	_current_building_site = building_site
	current_state = PeonState.BUILDING
	started_building.emit(building_site)


func stop_building() -> void:
	_current_building_site = null
	if current_state == PeonState.BUILDING:
		current_state = PeonState.IDLE


func start_returning() -> void:
	stop_gathering()
	stop_building()
	_return_target = _find_nearest_dropoff()
	current_state = PeonState.RETURNING


func get_carried_resources() -> Dictionary:
	return {
		"type": carried_resource_type,
		"amount": carried_amount
	}


func is_carrying_resources() -> bool:
	return carried_amount > 0
