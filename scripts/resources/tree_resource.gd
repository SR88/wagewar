extends ResourceNode
class_name TreeResource
## TreeResource - Harvestable tree for wood gathering

func _ready() -> void:
	resource_type = "wood"
	total_resources = 300
	max_harvesters = 3
	super._ready()
