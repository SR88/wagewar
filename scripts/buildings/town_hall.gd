extends BaseBuilding
class_name TownHall
## TownHall - Main base building, resource drop-off, and peon production

func _ready() -> void:
	building_type = "town_hall"
	building_name = "Town Hall"
	max_health = 1500
	armor = 5
	build_time = 60.0
	gold_cost = 400
	wood_cost = 200

	can_produce_units = true
	produceable_unit_types = ["peon"]
	spawn_offset = Vector2(0, 80)

	# Town Hall starts already constructed
	current_state = BuildingState.ACTIVE
	build_progress = build_time

	super._ready()

	# Make sure it's a resource dropoff
	if not is_in_group("resource_dropoff"):
		add_to_group("resource_dropoff")


func _get_unit_cost(unit_type: String) -> Dictionary:
	match unit_type:
		"peon":
			return {"gold": 50, "wood": 0}
		_:
			return super._get_unit_cost(unit_type)


func _get_unit_production_time(unit_type: String) -> float:
	match unit_type:
		"peon":
			return 12.0
		_:
			return super._get_unit_production_time(unit_type)
