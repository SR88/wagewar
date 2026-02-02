extends BaseBuilding
class_name ArcheryRange
## ArcheryRange - Military building for training archers

func _ready() -> void:
	building_type = "archery_range"
	building_name = "Archery Range"
	max_health = 600
	armor = 2
	build_time = 35.0
	gold_cost = 180
	wood_cost = 150

	can_produce_units = true
	produceable_unit_types = ["archer"]
	spawn_offset = Vector2(0, 60)

	super._ready()


func _get_unit_cost(unit_type: String) -> Dictionary:
	match unit_type:
		"archer":
			return {"gold": 80, "wood": 40}
		_:
			return super._get_unit_cost(unit_type)


func _get_unit_production_time(unit_type: String) -> float:
	match unit_type:
		"archer":
			return 18.0
		_:
			return super._get_unit_production_time(unit_type)
