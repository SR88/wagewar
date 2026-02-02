extends Node
## ExperienceManager - Handles unit experience, leveling, and XP distribution
## XP is earned through various activities: gathering, building, combat

signal experience_gained(unit: Node2D, amount: int, source: String)
signal unit_leveled_up(unit: Node2D, new_level: int)
signal skill_points_available(unit: Node2D, points: int)

enum XPSource {
	WOOD_GATHERING,
	GOLD_GATHERING,
	BUILDING_CONSTRUCTION,
	BUILDING_REPAIR,
	MONSTER_KILL,
	PLAYER_KILL,
	OBJECTIVE_COMPLETE
}

# XP rewards for different activities
const XP_REWARDS := {
	XPSource.WOOD_GATHERING: 2,       # Per wood gathered
	XPSource.GOLD_GATHERING: 3,       # Per gold gathered
	XPSource.BUILDING_CONSTRUCTION: 25,
	XPSource.BUILDING_REPAIR: 5,
	XPSource.MONSTER_KILL: 15,
	XPSource.PLAYER_KILL: 50,
	XPSource.OBJECTIVE_COMPLETE: 100
}

# XP required for each level (index = level - 1)
const LEVEL_THRESHOLDS := [
	0,      # Level 1 (starting)
	100,    # Level 2
	250,    # Level 3
	500,    # Level 4
	850,    # Level 5
	1300,   # Level 6
	1900,   # Level 7
	2650,   # Level 8
	3550,   # Level 9
	4600    # Level 10 (max)
]

const MAX_LEVEL := 10
const SKILL_POINTS_PER_LEVEL := 1


func get_xp_reward(source: XPSource) -> int:
	return XP_REWARDS.get(source, 0)


func get_level_from_xp(total_xp: int) -> int:
	for i in range(LEVEL_THRESHOLDS.size() - 1, -1, -1):
		if total_xp >= LEVEL_THRESHOLDS[i]:
			return i + 1
	return 1


func get_xp_for_level(level: int) -> int:
	if level < 1 or level > MAX_LEVEL:
		return 0
	return LEVEL_THRESHOLDS[level - 1]


func get_xp_progress(total_xp: int) -> Dictionary:
	var current_level := get_level_from_xp(total_xp)
	var current_threshold := LEVEL_THRESHOLDS[current_level - 1]

	if current_level >= MAX_LEVEL:
		return {
			"level": current_level,
			"current_xp": total_xp,
			"xp_for_current": current_threshold,
			"xp_for_next": current_threshold,
			"progress": 1.0,
			"is_max_level": true
		}

	var next_threshold := LEVEL_THRESHOLDS[current_level]
	var xp_in_level := total_xp - current_threshold
	var xp_needed := next_threshold - current_threshold
	var progress: float = float(xp_in_level) / float(xp_needed)

	return {
		"level": current_level,
		"current_xp": total_xp,
		"xp_for_current": current_threshold,
		"xp_for_next": next_threshold,
		"progress": progress,
		"is_max_level": false
	}


func add_experience_to_unit(unit: Node2D, amount: int, source_type: XPSource = XPSource.MONSTER_KILL) -> void:
	if not unit or not unit.has_method("get_experience"):
		return

	var old_xp: int = unit.get_experience()
	var old_level := get_level_from_xp(old_xp)

	var new_xp := old_xp + amount
	unit.set_experience(new_xp)

	var new_level := get_level_from_xp(new_xp)

	experience_gained.emit(unit, amount, XPSource.keys()[source_type])

	# Check for level up
	if new_level > old_level:
		var levels_gained := new_level - old_level
		var skill_points := levels_gained * SKILL_POINTS_PER_LEVEL

		if unit.has_method("add_skill_points"):
			unit.add_skill_points(skill_points)

		unit_leveled_up.emit(unit, new_level)
		skill_points_available.emit(unit, skill_points)


func award_gathering_xp(unit: Node2D, resource_type: String, amount: int) -> void:
	var source: XPSource
	var xp_per_resource: int

	if resource_type == "wood":
		source = XPSource.WOOD_GATHERING
	elif resource_type == "gold":
		source = XPSource.GOLD_GATHERING
	else:
		return

	xp_per_resource = XP_REWARDS[source]
	var total_xp := amount * xp_per_resource

	add_experience_to_unit(unit, total_xp, source)


func award_construction_xp(unit: Node2D) -> void:
	add_experience_to_unit(unit, XP_REWARDS[XPSource.BUILDING_CONSTRUCTION], XPSource.BUILDING_CONSTRUCTION)


func award_combat_xp(killer: Node2D, victim: Node2D, is_player: bool) -> void:
	var source := XPSource.PLAYER_KILL if is_player else XPSource.MONSTER_KILL
	var base_xp := XP_REWARDS[source]

	# Bonus XP based on victim level
	var bonus_multiplier := 1.0
	if victim.has_method("get_level"):
		bonus_multiplier = 1.0 + (victim.get_level() - 1) * 0.1

	var total_xp := int(base_xp * bonus_multiplier)
	add_experience_to_unit(killer, total_xp, source)
