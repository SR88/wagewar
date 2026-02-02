extends StaticBody2D
class_name ResourceNode
## ResourceNode - Base class for harvestable resource nodes (trees, gold mines, etc.)

signal resource_extracted(amount: int, resource_type: String)
signal depleted

@export_group("Resource Properties")
@export var resource_type: String = "wood"  # "wood" or "gold"
@export var total_resources: int = 500
@export var max_harvesters: int = 5

var remaining_resources: int
var _current_harvesters: Array[Node2D] = []


func _ready() -> void:
	remaining_resources = total_resources
	add_to_group("resources")
	add_to_group("resource_" + resource_type)


func extract_resource(amount: int) -> Dictionary:
	if remaining_resources <= 0:
		return {"amount": 0, "type": resource_type, "depleted": true}

	var extracted := min(amount, remaining_resources)
	remaining_resources -= extracted

	resource_extracted.emit(extracted, resource_type)

	var is_depleted := remaining_resources <= 0
	if is_depleted:
		_on_depleted()

	return {
		"amount": extracted,
		"type": resource_type,
		"depleted": is_depleted
	}


func _on_depleted() -> void:
	depleted.emit()
	remove_from_group("resources")
	# Visual feedback - could fade out or play animation
	# For now, just hide and queue free after delay
	visible = false
	var timer := get_tree().create_timer(1.0)
	timer.timeout.connect(queue_free)


func get_remaining_resources() -> int:
	return remaining_resources


func get_resource_percentage() -> float:
	return float(remaining_resources) / float(total_resources)


func can_harvest() -> bool:
	return remaining_resources > 0 and _current_harvesters.size() < max_harvesters


func register_harvester(harvester: Node2D) -> bool:
	if not can_harvest():
		return false
	if harvester in _current_harvesters:
		return true
	_current_harvesters.append(harvester)
	return true


func unregister_harvester(harvester: Node2D) -> void:
	_current_harvesters.erase(harvester)


func get_harvester_count() -> int:
	return _current_harvesters.size()
