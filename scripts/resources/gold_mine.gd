extends ResourceNode
class_name GoldMine
## GoldMine - Harvestable gold deposit for gold gathering

func _ready() -> void:
	resource_type = "gold"
	total_resources = 2000
	max_harvesters = 5
	super._ready()
