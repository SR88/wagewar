extends BaseBuilding
class_name Barracks
## Barracks - Military building for training warriors

func _ready() -> void:
	building_type = "barracks"
	building_name = "Barracks"
	max_health = 800
	armor = 3
	build_time = 40.0
	gold_cost = 200
	wood_cost = 100

	can_produce_units = true
	produceable_unit_types = ["warrior"]
	spawn_offset = Vector2(0, 60)

	super._ready()


func _get_unit_cost(unit_type: String) -> Dictionary:
	match unit_type:
		"warrior":
			return {"gold": 100, "wood": 20}
		_:
			return super._get_unit_cost(unit_type)


func _get_unit_production_time(unit_type: String) -> float:
	match unit_type:
		"warrior":
			return 20.0
		_:
			return super._get_unit_production_time(unit_type)
