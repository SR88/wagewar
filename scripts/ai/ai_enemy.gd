extends CharacterBody2D
class_name AIEnemy
## AIEnemy - Base class for AI-controlled enemy units (monsters)

signal health_changed(current: int, maximum: int)
signal died(killer: Node2D)
signal target_acquired(target: Node2D)
signal target_lost

enum AIState { IDLE, PATROL, CHASE, ATTACK, RETURN, FLEE }

@export_group("Enemy Stats")
@export var enemy_type: String = "monster"
@export var max_health: int = 100
@export var move_speed: float = 120.0
@export var attack_damage: int = 10
@export var attack_range: float = 40.0
@export var attack_cooldown: float = 1.5
@export var armor: int = 0
@export var xp_reward: int = 20

@export_group("AI Behavior")
@export var detection_range: float = 200.0
@export var chase_range: float = 300.0
@export var patrol_radius: float = 100.0
@export var aggro_decay_time: float = 5.0

var current_health: int
var current_state: AIState = AIState.IDLE

var _current_target: Node2D
var _attack_timer: float = 0.0
var _aggro_timer: float = 0.0
var _spawn_position: Vector2
var _patrol_target: Vector2
var _patrol_wait_timer: float = 0.0

# Status effects
var _slow_percent: float = 0.0
var _slow_timer: float = 0.0


func _ready() -> void:
	current_health = max_health
	_spawn_position = global_position
	_patrol_target = global_position

	add_to_group("units")
	add_to_group("ai_units")
	add_to_group("enemies")


func _physics_process(delta: float) -> void:
	_update_status_effects(delta)
	_update_ai(delta)
	_update_combat(delta)
	move_and_slide()


func _update_status_effects(delta: float) -> void:
	if _slow_timer > 0:
		_slow_timer -= delta
		if _slow_timer <= 0:
			_slow_percent = 0.0


func _update_ai(delta: float) -> void:
	match current_state:
		AIState.IDLE:
			_process_idle(delta)
		AIState.PATROL:
			_process_patrol(delta)
		AIState.CHASE:
			_process_chase(delta)
		AIState.ATTACK:
			_process_attack(delta)
		AIState.RETURN:
			_process_return(delta)
		AIState.FLEE:
			_process_flee(delta)


func _process_idle(delta: float) -> void:
	velocity = Vector2.ZERO
	_patrol_wait_timer += delta

	# Look for targets
	var target := _find_nearest_target()
	if target:
		_set_target(target)
		return

	# Start patrolling after waiting
	if _patrol_wait_timer > 2.0:
		_start_patrol()


func _process_patrol(delta: float) -> void:
	# Check for targets while patrolling
	var target := _find_nearest_target()
	if target:
		_set_target(target)
		return

	# Move to patrol target
	var direction := (_patrol_target - global_position).normalized()
	velocity = direction * _get_effective_speed()

	# Check if reached patrol target
	if global_position.distance_to(_patrol_target) < 10.0:
		current_state = AIState.IDLE
		_patrol_wait_timer = 0.0


func _process_chase(delta: float) -> void:
	if not is_instance_valid(_current_target):
		_lose_target()
		return

	var dist := global_position.distance_to(_current_target.global_position)

	# Check if target is too far
	if dist > chase_range:
		_aggro_timer += delta
		if _aggro_timer >= aggro_decay_time:
			_lose_target()
			return
	else:
		_aggro_timer = 0.0

	# Check if in attack range
	if dist <= attack_range:
		current_state = AIState.ATTACK
		velocity = Vector2.ZERO
		return

	# Move towards target
	var direction := (_current_target.global_position - global_position).normalized()
	velocity = direction * _get_effective_speed()


func _process_attack(delta: float) -> void:
	velocity = Vector2.ZERO

	if not is_instance_valid(_current_target):
		_lose_target()
		return

	var dist := global_position.distance_to(_current_target.global_position)

	# Check if target moved out of range
	if dist > attack_range * 1.2:
		current_state = AIState.CHASE
		return

	# Attack if cooldown ready
	if _attack_timer <= 0:
		_perform_attack()


func _process_return(delta: float) -> void:
	# Check for targets while returning
	var target := _find_nearest_target()
	if target:
		_set_target(target)
		return

	# Move back to spawn
	var direction := (_spawn_position - global_position).normalized()
	velocity = direction * _get_effective_speed()

	# Check if reached spawn
	if global_position.distance_to(_spawn_position) < 20.0:
		current_state = AIState.IDLE
		_patrol_wait_timer = 0.0
		# Heal when returning home
		current_health = max_health
		health_changed.emit(current_health, max_health)


func _process_flee(delta: float) -> void:
	if not is_instance_valid(_current_target):
		current_state = AIState.RETURN
		return

	# Run away from target
	var direction := (global_position - _current_target.global_position).normalized()
	velocity = direction * _get_effective_speed() * 1.2

	# Check if we've fled far enough
	if global_position.distance_to(_current_target.global_position) > detection_range * 1.5:
		_lose_target()
		current_state = AIState.RETURN


func _update_combat(delta: float) -> void:
	if _attack_timer > 0:
		_attack_timer -= delta


func _find_nearest_target() -> Node2D:
	var players := get_tree().get_nodes_in_group("player_units")
	var nearest: Node2D = null
	var nearest_dist := detection_range

	for player in players:
		if not is_instance_valid(player):
			continue
		var dist := global_position.distance_to(player.global_position)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest = player

	return nearest


func _set_target(target: Node2D) -> void:
	_current_target = target
	_aggro_timer = 0.0
	current_state = AIState.CHASE
	target_acquired.emit(target)


func _lose_target() -> void:
	_current_target = null
	current_state = AIState.RETURN
	target_lost.emit()


func _start_patrol() -> void:
	# Pick random point within patrol radius
	var angle := randf() * TAU
	var distance := randf_range(patrol_radius * 0.5, patrol_radius)
	_patrol_target = _spawn_position + Vector2(cos(angle), sin(angle)) * distance
	current_state = AIState.PATROL


func _perform_attack() -> void:
	_attack_timer = attack_cooldown

	if is_instance_valid(_current_target) and _current_target.has_method("take_damage"):
		_current_target.take_damage(attack_damage, self)


func _get_effective_speed() -> float:
	return move_speed * (1.0 - _slow_percent)


func take_damage(amount: int, attacker: Node2D = null) -> void:
	var effective_damage := max(1, amount - armor)
	current_health -= effective_damage
	health_changed.emit(current_health, max_health)

	# Aggro on attacker
	if attacker and (not _current_target or not is_instance_valid(_current_target)):
		_set_target(attacker)
	elif attacker and is_instance_valid(_current_target):
		# Switch to closer attacker
		var current_dist := global_position.distance_to(_current_target.global_position)
		var attacker_dist := global_position.distance_to(attacker.global_position)
		if attacker_dist < current_dist * 0.7:
			_set_target(attacker)

	# Check for flee condition (low health)
	if current_health < max_health * 0.2:
		current_state = AIState.FLEE

	if current_health <= 0:
		die(attacker)


func apply_slow(percent: float, duration: float) -> void:
	_slow_percent = max(_slow_percent, percent)
	_slow_timer = max(_slow_timer, duration)


func die(killer: Node2D = null) -> void:
	died.emit(killer)

	# Award XP to killer
	if killer and killer.has_method("get_experience"):
		ExperienceManager.award_combat_xp(killer, self, false)

	queue_free()


func get_team() -> GameManager.Team:
	return GameManager.Team.AI


func get_level() -> int:
	# AI enemies have a level based on their stats
	return max(1, int(max_health / 50))
