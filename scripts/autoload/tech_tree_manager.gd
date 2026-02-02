extends Node
## TechTreeManager - Manages tech trees for each unit type
## Players spend skill points from leveling to unlock upgrades

signal tech_unlocked(unit: Node2D, tech_id: String)
signal tech_tree_loaded(unit_type: String)

# Tech tree data structure: unit_type -> tech_id -> TechData
var _tech_trees: Dictionary = {}

# Player unlocked techs: player_id -> unit_instance_id -> [tech_ids]
var _unlocked_techs: Dictionary = {}


class TechData:
	var id: String
	var name: String
	var description: String
	var icon_path: String
	var cost: int  # Skill points required
	var prerequisites: Array[String]  # Required tech IDs
	var effects: Dictionary  # Stat modifiers and ability unlocks
	var tier: int  # 1-3, determines position in tree

	func _init(p_id: String, p_name: String, p_desc: String, p_cost: int, p_tier: int) -> void:
		id = p_id
		name = p_name
		description = p_desc
		cost = p_cost
		tier = p_tier
		prerequisites = []
		effects = {}
		icon_path = ""


func _ready() -> void:
	_initialize_default_tech_trees()


func _initialize_default_tech_trees() -> void:
	# Peon Tech Tree
	var peon_tree := {}

	# Tier 1 - Basic improvements
	var faster_gathering := TechData.new("faster_gathering", "Swift Hands",
		"Gather resources 20% faster", 1, 1)
	faster_gathering.effects = {"gather_speed": 1.2}
	peon_tree["faster_gathering"] = faster_gathering

	var stronger_back := TechData.new("stronger_back", "Strong Back",
		"Carry 50% more resources", 1, 1)
	stronger_back.effects = {"carry_capacity": 1.5}
	peon_tree["stronger_back"] = stronger_back

	var fleet_foot := TechData.new("fleet_foot", "Fleet Foot",
		"Move 15% faster", 1, 1)
	fleet_foot.effects = {"move_speed": 1.15}
	peon_tree["fleet_foot"] = fleet_foot

	# Tier 2 - Specialization
	var master_lumberjack := TechData.new("master_lumberjack", "Master Lumberjack",
		"Gain 25% bonus wood when gathering", 2, 2)
	master_lumberjack.prerequisites = ["faster_gathering"]
	master_lumberjack.effects = {"wood_bonus": 1.25}
	peon_tree["master_lumberjack"] = master_lumberjack

	var prospector := TechData.new("prospector", "Prospector",
		"Gain 25% bonus gold when mining", 2, 2)
	prospector.prerequisites = ["faster_gathering"]
	prospector.effects = {"gold_bonus": 1.25}
	peon_tree["prospector"] = prospector

	var builder := TechData.new("builder", "Master Builder",
		"Build structures 30% faster", 2, 2)
	builder.prerequisites = ["stronger_back"]
	builder.effects = {"build_speed": 1.3}
	peon_tree["builder"] = builder

	# Tier 3 - Advanced
	var efficient_worker := TechData.new("efficient_worker", "Efficient Worker",
		"All gathering and building 40% faster", 3, 3)
	efficient_worker.prerequisites = ["master_lumberjack", "builder"]
	efficient_worker.effects = {"gather_speed": 1.4, "build_speed": 1.4}
	peon_tree["efficient_worker"] = efficient_worker

	_tech_trees["peon"] = peon_tree

	# Warrior Tech Tree
	var warrior_tree := {}

	# Tier 1
	var sharp_blade := TechData.new("sharp_blade", "Sharp Blade",
		"Deal 15% more damage", 1, 1)
	sharp_blade.effects = {"damage": 1.15}
	warrior_tree["sharp_blade"] = sharp_blade

	var thick_skin := TechData.new("thick_skin", "Thick Skin",
		"Take 10% less damage", 1, 1)
	thick_skin.effects = {"damage_reduction": 0.9}
	warrior_tree["thick_skin"] = thick_skin

	var battle_rush := TechData.new("battle_rush", "Battle Rush",
		"Move 20% faster in combat", 1, 1)
	battle_rush.effects = {"combat_speed": 1.2}
	warrior_tree["battle_rush"] = battle_rush

	# Tier 2
	var cleave := TechData.new("cleave", "Cleave",
		"Attacks hit multiple enemies", 2, 2)
	cleave.prerequisites = ["sharp_blade"]
	cleave.effects = {"ability_unlock": "cleave"}
	warrior_tree["cleave"] = cleave

	var shield_wall := TechData.new("shield_wall", "Shield Wall",
		"Block 50% damage when standing still", 2, 2)
	shield_wall.prerequisites = ["thick_skin"]
	shield_wall.effects = {"ability_unlock": "shield_wall"}
	warrior_tree["shield_wall"] = shield_wall

	var charge := TechData.new("charge", "Charge",
		"Dash forward dealing bonus damage", 2, 2)
	charge.prerequisites = ["battle_rush"]
	charge.effects = {"ability_unlock": "charge"}
	warrior_tree["charge"] = charge

	# Tier 3
	var berserker := TechData.new("berserker", "Berserker",
		"Deal 50% more damage when below 30% health", 3, 3)
	berserker.prerequisites = ["cleave", "battle_rush"]
	berserker.effects = {"passive_unlock": "berserker_rage"}
	warrior_tree["berserker"] = berserker

	_tech_trees["warrior"] = warrior_tree

	# Archer Tech Tree
	var archer_tree := {}

	# Tier 1
	var steady_aim := TechData.new("steady_aim", "Steady Aim",
		"Projectiles deal 15% more damage", 1, 1)
	steady_aim.effects = {"damage": 1.15}
	archer_tree["steady_aim"] = steady_aim

	var quick_draw := TechData.new("quick_draw", "Quick Draw",
		"Attack 20% faster", 1, 1)
	quick_draw.effects = {"attack_speed": 1.2}
	archer_tree["quick_draw"] = quick_draw

	var eagle_eye := TechData.new("eagle_eye", "Eagle Eye",
		"Increase attack range by 25%", 1, 1)
	eagle_eye.effects = {"attack_range": 1.25}
	archer_tree["eagle_eye"] = eagle_eye

	# Tier 2
	var piercing_shot := TechData.new("piercing_shot", "Piercing Shot",
		"Arrows pierce through enemies", 2, 2)
	piercing_shot.prerequisites = ["steady_aim"]
	piercing_shot.effects = {"ability_unlock": "piercing_shot"}
	archer_tree["piercing_shot"] = piercing_shot

	var multishot := TechData.new("multishot", "Multishot",
		"Fire 3 arrows in a spread", 2, 2)
	multishot.prerequisites = ["quick_draw"]
	multishot.effects = {"ability_unlock": "multishot"}
	archer_tree["multishot"] = multishot

	var crippling_shot := TechData.new("crippling_shot", "Crippling Shot",
		"Slow enemies hit by 30%", 2, 2)
	crippling_shot.prerequisites = ["eagle_eye"]
	crippling_shot.effects = {"ability_unlock": "crippling_shot"}
	archer_tree["crippling_shot"] = crippling_shot

	# Tier 3
	var sniper := TechData.new("sniper", "Sniper",
		"Massive damage on first hit from stealth", 3, 3)
	sniper.prerequisites = ["piercing_shot", "eagle_eye"]
	sniper.effects = {"passive_unlock": "sniper"}
	archer_tree["sniper"] = sniper

	_tech_trees["archer"] = archer_tree

	tech_tree_loaded.emit("peon")
	tech_tree_loaded.emit("warrior")
	tech_tree_loaded.emit("archer")


func get_tech_tree(unit_type: String) -> Dictionary:
	return _tech_trees.get(unit_type.to_lower(), {})


func get_tech(unit_type: String, tech_id: String) -> TechData:
	var tree := get_tech_tree(unit_type)
	return tree.get(tech_id)


func can_unlock_tech(unit: Node2D, tech_id: String) -> bool:
	if not unit.has_method("get_unit_type") or not unit.has_method("get_skill_points"):
		return false

	var unit_type: String = unit.get_unit_type()
	var tech := get_tech(unit_type, tech_id)

	if not tech:
		return false

	# Check skill points
	if unit.get_skill_points() < tech.cost:
		return false

	# Check prerequisites
	var unlocked := get_unlocked_techs_for_unit(unit)
	for prereq in tech.prerequisites:
		if prereq not in unlocked:
			return false

	# Check not already unlocked
	if tech_id in unlocked:
		return false

	return true


func unlock_tech(unit: Node2D, tech_id: String) -> bool:
	if not can_unlock_tech(unit, tech_id):
		return false

	var unit_type: String = unit.get_unit_type()
	var tech := get_tech(unit_type, tech_id)

	# Spend skill points
	unit.spend_skill_points(tech.cost)

	# Record unlock
	var unit_id := unit.get_instance_id()
	var player_id := unit.get_owner_id() if unit.has_method("get_owner_id") else -1

	if player_id not in _unlocked_techs:
		_unlocked_techs[player_id] = {}
	if unit_id not in _unlocked_techs[player_id]:
		_unlocked_techs[player_id][unit_id] = []

	_unlocked_techs[player_id][unit_id].append(tech_id)

	# Apply effects to unit
	if unit.has_method("apply_tech_effects"):
		unit.apply_tech_effects(tech.effects)

	tech_unlocked.emit(unit, tech_id)
	return true


func get_unlocked_techs_for_unit(unit: Node2D) -> Array:
	var unit_id := unit.get_instance_id()
	var player_id := unit.get_owner_id() if unit.has_method("get_owner_id") else -1

	if player_id in _unlocked_techs and unit_id in _unlocked_techs[player_id]:
		return _unlocked_techs[player_id][unit_id]

	return []


func get_available_techs(unit: Node2D) -> Array:
	if not unit.has_method("get_unit_type"):
		return []

	var unit_type: String = unit.get_unit_type()
	var tree := get_tech_tree(unit_type)
	var unlocked := get_unlocked_techs_for_unit(unit)
	var available := []

	for tech_id in tree:
		if tech_id not in unlocked and can_unlock_tech(unit, tech_id):
			available.append(tech_id)

	return available
