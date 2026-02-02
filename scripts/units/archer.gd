extends BaseUnit
class_name Archer
## Archer - Ranged combat unit with various shot abilities

signal arrow_fired(direction: Vector2, arrow_type: String)
signal multishot_fired(directions: Array)

@export_group("Archer Stats")
@export var projectile_speed: float = 500.0
@export var multishot_spread: float = 20.0  # Degrees

@export_group("Ability Cooldowns")
@export var piercing_shot_cooldown: float = 8.0
@export var multishot_cooldown: float = 6.0
@export var crippling_shot_cooldown: float = 10.0

var _piercing_cooldown_timer: float = 0.0
var _multishot_cooldown_timer: float = 0.0
var _crippling_cooldown_timer: float = 0.0

var _last_attack_was_from_stealth: bool = false
var _stealth_timer: float = 0.0
const STEALTH_THRESHOLD := 3.0  # Seconds without attacking to be "in stealth"

# Arrow scene reference - will be set by scene or preloaded
var arrow_scene: PackedScene


func _ready() -> void:
	super._ready()
	unit_type = "archer"

	# Archer-specific stats
	max_health = 80
	move_speed = 200.0
	attack_damage = 15
	attack_range = 250.0
	attack_cooldown = 1.2
	armor = 0

	# Preload arrow scene
	arrow_scene = preload("res://scenes/effects/arrow.tscn") if ResourceLoader.exists("res://scenes/effects/arrow.tscn") else null


func _physics_process(delta: float) -> void:
	_update_ability_cooldowns(delta)
	_update_stealth_timer(delta)
	super._physics_process(delta)


func _update_ability_cooldowns(delta: float) -> void:
	if _piercing_cooldown_timer > 0:
		_piercing_cooldown_timer -= delta
	if _multishot_cooldown_timer > 0:
		_multishot_cooldown_timer -= delta
	if _crippling_cooldown_timer > 0:
		_crippling_cooldown_timer -= delta


func _update_stealth_timer(delta: float) -> void:
	if has_passive("sniper"):
		_stealth_timer += delta
		if _stealth_timer >= STEALTH_THRESHOLD:
			_last_attack_was_from_stealth = true


func _handle_local_input(delta: float) -> void:
	super._handle_local_input(delta)

	# Ability hotkeys - could be remapped
	if Input.is_action_just_pressed("interact"):
		# Cycle through available abilities
		if has_ability("multishot") and _multishot_cooldown_timer <= 0:
			try_multishot()
		elif has_ability("piercing_shot") and _piercing_cooldown_timer <= 0:
			try_piercing_shot()
		elif has_ability("crippling_shot") and _crippling_cooldown_timer <= 0:
			try_crippling_shot()


func try_attack() -> void:
	if _attack_timer > 0:
		return

	# Get aim direction
	var aim_direction: Vector2
	if is_local_player:
		var mouse_pos := get_global_mouse_position()
		aim_direction = (mouse_pos - global_position).normalized()
	else:
		aim_direction = velocity.normalized() if velocity.length() > 0 else Vector2.RIGHT

	# Find target in range
	var enemies := get_tree().get_nodes_in_group("ai_units")
	var effective_range := attack_range * _stat_modifiers["attack_range"]

	var nearest_enemy: Node2D = null
	var nearest_dist := effective_range

	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var dist := global_position.distance_to(enemy.global_position)
		if dist < nearest_dist:
			# Check if enemy is roughly in aim direction
			var to_enemy := (enemy.global_position - global_position).normalized()
			if aim_direction.dot(to_enemy) > 0.5:  # Within ~60 degree cone
				nearest_dist = dist
				nearest_enemy = enemy

	if nearest_enemy:
		aim_direction = (nearest_enemy.global_position - global_position).normalized()

	fire_arrow(aim_direction, "normal")
	NetworkManager.broadcast_unit_action(self, "attack", {
		"direction": {"x": aim_direction.x, "y": aim_direction.y}
	})


func fire_arrow(direction: Vector2, arrow_type: String = "normal", bonus_effects: Dictionary = {}) -> void:
	_attack_timer = attack_cooldown / _stat_modifiers["attack_speed"]

	# Reset stealth
	_stealth_timer = 0.0

	var damage := int(attack_damage * _stat_modifiers["damage"])

	# Sniper bonus for first attack from stealth
	if _last_attack_was_from_stealth and has_passive("sniper"):
		damage *= 3  # Triple damage from stealth
		_last_attack_was_from_stealth = false

	# Spawn arrow projectile
	if arrow_scene:
		var arrow: Node2D = arrow_scene.instantiate()
		arrow.global_position = global_position
		arrow.setup(direction, projectile_speed, damage, team, arrow_type, bonus_effects)

		# Set piercing
		if arrow_type == "piercing" or has_ability("piercing_shot"):
			arrow.set_piercing(true)

		get_tree().current_scene.add_child(arrow)

	arrow_fired.emit(direction, arrow_type)
	action_performed.emit("attack")


func try_piercing_shot() -> void:
	if not has_ability("piercing_shot"):
		return
	if _piercing_cooldown_timer > 0:
		return

	var aim_direction := _get_aim_direction()
	_piercing_cooldown_timer = piercing_shot_cooldown

	fire_arrow(aim_direction, "piercing")
	NetworkManager.broadcast_unit_action(self, "ability", {
		"ability_name": "piercing_shot",
		"direction": {"x": aim_direction.x, "y": aim_direction.y}
	})


func try_multishot() -> void:
	if not has_ability("multishot"):
		return
	if _multishot_cooldown_timer > 0:
		return

	var aim_direction := _get_aim_direction()
	_multishot_cooldown_timer = multishot_cooldown

	# Fire 3 arrows in a spread
	var directions: Array[Vector2] = []
	var spread_rad := deg_to_rad(multishot_spread)

	for i in range(3):
		var angle_offset := (i - 1) * spread_rad
		var rotated_dir := aim_direction.rotated(angle_offset)
		directions.append(rotated_dir)
		fire_arrow(rotated_dir, "normal")

	multishot_fired.emit(directions)
	NetworkManager.broadcast_unit_action(self, "ability", {
		"ability_name": "multishot",
		"direction": {"x": aim_direction.x, "y": aim_direction.y}
	})


func try_crippling_shot() -> void:
	if not has_ability("crippling_shot"):
		return
	if _crippling_cooldown_timer > 0:
		return

	var aim_direction := _get_aim_direction()
	_crippling_cooldown_timer = crippling_shot_cooldown

	fire_arrow(aim_direction, "crippling", {"slow_percent": 0.3, "slow_duration": 3.0})
	NetworkManager.broadcast_unit_action(self, "ability", {
		"ability_name": "crippling_shot",
		"direction": {"x": aim_direction.x, "y": aim_direction.y}
	})


func _get_aim_direction() -> Vector2:
	if is_local_player:
		var mouse_pos := get_global_mouse_position()
		return (mouse_pos - global_position).normalized()
	return velocity.normalized() if velocity.length() > 0 else Vector2.RIGHT


func _perform_ability(ability_name: String, params: Dictionary) -> void:
	var dir := Vector2(params.get("direction", {}).get("x", 0), params.get("direction", {}).get("y", 0))

	match ability_name:
		"piercing_shot":
			_piercing_cooldown_timer = piercing_shot_cooldown
			fire_arrow(dir, "piercing")
		"multishot":
			_multishot_cooldown_timer = multishot_cooldown
			var spread_rad := deg_to_rad(multishot_spread)
			for i in range(3):
				var angle_offset := (i - 1) * spread_rad
				fire_arrow(dir.rotated(angle_offset), "normal")
		"crippling_shot":
			_crippling_cooldown_timer = crippling_shot_cooldown
			fire_arrow(dir, "crippling", {"slow_percent": 0.3, "slow_duration": 3.0})


func get_piercing_cooldown_remaining() -> float:
	return max(0, _piercing_cooldown_timer)


func get_multishot_cooldown_remaining() -> float:
	return max(0, _multishot_cooldown_timer)


func get_crippling_cooldown_remaining() -> float:
	return max(0, _crippling_cooldown_timer)


func is_in_stealth() -> bool:
	return has_passive("sniper") and _stealth_timer >= STEALTH_THRESHOLD
