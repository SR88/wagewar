extends CharacterBody2D
class_name BaseUnit
## BaseUnit - Base class for all player-controlled and AI units
## Handles movement, combat, experience, and tech tree integration

signal health_changed(current: int, maximum: int)
signal died(killer: Node2D)
signal experience_changed(current: int, level: int)
signal skill_points_changed(points: int)
signal action_performed(action: String)

@export_group("Unit Stats")
@export var unit_type: String = "base"
@export var max_health: int = 100
@export var move_speed: float = 200.0
@export var attack_damage: int = 10
@export var attack_range: float = 50.0
@export var attack_cooldown: float = 1.0
@export var armor: int = 0

@export_group("Network")
@export var owner_player_id: int = -1
@export var team: GameManager.Team = GameManager.Team.TEAM_1

var current_health: int
var experience: int = 0
var skill_points: int = 0
var is_local_player: bool = false

# Combat state
var _attack_timer: float = 0.0
var _is_attacking: bool = false
var _current_target: Node2D

# Tech tree modifiers
var _stat_modifiers: Dictionary = {
	"damage": 1.0,
	"damage_reduction": 1.0,
	"move_speed": 1.0,
	"attack_speed": 1.0,
	"attack_range": 1.0,
	"gather_speed": 1.0,
	"build_speed": 1.0,
	"carry_capacity": 1.0,
	"wood_bonus": 1.0,
	"gold_bonus": 1.0,
	"combat_speed": 1.0
}

var _unlocked_abilities: Array[String] = []
var _unlocked_passives: Array[String] = []

# Network interpolation
var _network_position: Vector2
var _network_velocity: Vector2
var _position_sync_timer: float = 0.0
const POSITION_SYNC_INTERVAL := 0.05


func _ready() -> void:
	current_health = max_health
	_network_position = global_position

	# Determine if this is the local player's unit
	is_local_player = (owner_player_id == GameManager.local_player_id)

	add_to_group("units")
	if team == GameManager.Team.TEAM_1 or team == GameManager.Team.TEAM_2:
		add_to_group("player_units")
	else:
		add_to_group("ai_units")


func _physics_process(delta: float) -> void:
	if is_local_player:
		_handle_local_input(delta)
		_sync_position(delta)
	else:
		_interpolate_network_position(delta)

	_update_combat(delta)
	move_and_slide()


func _handle_local_input(delta: float) -> void:
	var input_dir := Vector2.ZERO

	if Input.is_action_pressed("move_up"):
		input_dir.y -= 1
	if Input.is_action_pressed("move_down"):
		input_dir.y += 1
	if Input.is_action_pressed("move_left"):
		input_dir.x -= 1
	if Input.is_action_pressed("move_right"):
		input_dir.x += 1

	input_dir = input_dir.normalized()

	var effective_speed := move_speed * _stat_modifiers["move_speed"]
	if _is_attacking and "combat_speed" in _stat_modifiers:
		effective_speed *= _stat_modifiers["combat_speed"]

	velocity = input_dir * effective_speed

	# Handle attack input
	if Input.is_action_just_pressed("attack"):
		try_attack()

	# Handle interact input
	if Input.is_action_just_pressed("interact"):
		try_interact()


func _sync_position(delta: float) -> void:
	_position_sync_timer += delta
	if _position_sync_timer >= POSITION_SYNC_INTERVAL:
		_position_sync_timer = 0.0
		NetworkManager.broadcast_unit_position(self, global_position, velocity)


func _interpolate_network_position(delta: float) -> void:
	# Smooth interpolation for remote units
	var target_pos := _network_position + _network_velocity * delta
	global_position = global_position.lerp(target_pos, 10.0 * delta)
	velocity = _network_velocity


func apply_network_state(position: Vector2, vel: Vector2) -> void:
	_network_position = position
	_network_velocity = vel


func apply_network_action(action: String, params: Dictionary) -> void:
	match action:
		"attack":
			_perform_attack_animation()
		"interact":
			_perform_interact(params.get("target_path", ""))
		"ability":
			_perform_ability(params.get("ability_name", ""), params)


func _update_combat(delta: float) -> void:
	if _attack_timer > 0:
		_attack_timer -= delta * _stat_modifiers["attack_speed"]


func try_attack() -> void:
	if _attack_timer > 0:
		return

	# Find nearest enemy in range
	var enemies := get_tree().get_nodes_in_group("ai_units")
	var effective_range := attack_range * _stat_modifiers["attack_range"]

	var nearest_enemy: Node2D = null
	var nearest_dist := effective_range

	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var dist := global_position.distance_to(enemy.global_position)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest_enemy = enemy

	if nearest_enemy:
		_perform_attack(nearest_enemy)
		NetworkManager.broadcast_unit_action(self, "attack", {"target": nearest_enemy.get_path()})


func _perform_attack(target: Node2D) -> void:
	_attack_timer = attack_cooldown
	_is_attacking = true

	var effective_damage := int(attack_damage * _stat_modifiers["damage"])

	# Check for cleave ability
	if "cleave" in _unlocked_abilities:
		_perform_cleave_attack(target, effective_damage)
	else:
		if target.has_method("take_damage"):
			target.take_damage(effective_damage, self)

	_perform_attack_animation()
	action_performed.emit("attack")


func _perform_cleave_attack(primary_target: Node2D, damage: int) -> void:
	var enemies := get_tree().get_nodes_in_group("ai_units")
	var cleave_range := attack_range * 1.5

	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var dist := global_position.distance_to(enemy.global_position)
		if dist < cleave_range and enemy.has_method("take_damage"):
			var dmg := damage if enemy == primary_target else int(damage * 0.5)
			enemy.take_damage(dmg, self)


func _perform_attack_animation() -> void:
	# Override in subclasses for specific animations
	pass


func try_interact() -> void:
	# Override in subclasses for specific interactions
	pass


func _perform_interact(target_path: String) -> void:
	# Override in subclasses
	pass


func _perform_ability(ability_name: String, params: Dictionary) -> void:
	# Override in subclasses
	pass


func take_damage(amount: int, attacker: Node2D = null) -> void:
	var effective_damage := int(amount * _stat_modifiers["damage_reduction"])

	# Armor reduction
	effective_damage = max(1, effective_damage - armor)

	# Berserker passive check
	if "berserker_rage" in _unlocked_passives:
		var health_percent := float(current_health) / float(max_health)
		if health_percent < 0.3:
			# Already being applied via modifiers, just visual feedback
			pass

	current_health -= effective_damage
	health_changed.emit(current_health, max_health)

	if current_health <= 0:
		die(attacker)


func heal(amount: int) -> void:
	current_health = min(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)


func die(killer: Node2D = null) -> void:
	died.emit(killer)

	if is_local_player:
		GameManager.handle_player_death(owner_player_id)

	# Award XP to killer
	if killer and killer.has_method("get_experience"):
		var is_player := owner_player_id >= 0
		ExperienceManager.award_combat_xp(killer, self, is_player)

	queue_free()


# Experience and leveling
func get_experience() -> int:
	return experience


func set_experience(value: int) -> void:
	var old_level := get_level()
	experience = value
	var new_level := get_level()
	experience_changed.emit(experience, new_level)


func get_level() -> int:
	return ExperienceManager.get_level_from_xp(experience)


func get_skill_points() -> int:
	return skill_points


func add_skill_points(amount: int) -> void:
	skill_points += amount
	skill_points_changed.emit(skill_points)


func spend_skill_points(amount: int) -> bool:
	if skill_points >= amount:
		skill_points -= amount
		skill_points_changed.emit(skill_points)
		return true
	return false


# Tech tree integration
func get_unit_type() -> String:
	return unit_type


func get_owner_id() -> int:
	return owner_player_id


func apply_tech_effects(effects: Dictionary) -> void:
	for key in effects:
		if key in _stat_modifiers:
			_stat_modifiers[key] *= effects[key]
		elif key == "ability_unlock":
			_unlocked_abilities.append(effects[key])
		elif key == "passive_unlock":
			_unlocked_passives.append(effects[key])
			_apply_passive(effects[key])


func _apply_passive(passive_name: String) -> void:
	match passive_name:
		"berserker_rage":
			# Handled dynamically in combat
			pass
		"sniper":
			# Handled in attack logic
			pass


func has_ability(ability_name: String) -> bool:
	return ability_name in _unlocked_abilities


func has_passive(passive_name: String) -> bool:
	return passive_name in _unlocked_passives


func get_stat_modifier(stat: String) -> float:
	return _stat_modifiers.get(stat, 1.0)
