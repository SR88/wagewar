extends BaseUnit
class_name Warrior
## Warrior - Melee combat unit with defensive and offensive abilities

signal charge_started(direction: Vector2)
signal shield_wall_activated
signal shield_wall_deactivated

enum WarriorState { NORMAL, CHARGING, SHIELDING }

@export_group("Warrior Abilities")
@export var charge_speed: float = 600.0
@export var charge_duration: float = 0.3
@export var charge_damage_bonus: float = 2.0
@export var charge_cooldown: float = 5.0
@export var shield_block_percent: float = 0.5

var warrior_state: WarriorState = WarriorState.NORMAL
var _charge_timer: float = 0.0
var _charge_cooldown_timer: float = 0.0
var _charge_direction: Vector2
var _is_shield_wall_active: bool = false
var _standing_still_timer: float = 0.0
const SHIELD_WALL_DELAY := 0.5


func _ready() -> void:
	super._ready()
	unit_type = "warrior"

	# Warrior-specific stats
	max_health = 150
	move_speed = 160.0
	attack_damage = 20
	attack_range = 50.0
	attack_cooldown = 0.8
	armor = 5


func _physics_process(delta: float) -> void:
	_update_warrior_state(delta)
	super._physics_process(delta)


func _update_warrior_state(delta: float) -> void:
	# Update cooldowns
	if _charge_cooldown_timer > 0:
		_charge_cooldown_timer -= delta

	match warrior_state:
		WarriorState.CHARGING:
			_process_charge(delta)
		WarriorState.NORMAL:
			_check_shield_wall(delta)


func _process_charge(delta: float) -> void:
	_charge_timer -= delta

	if _charge_timer <= 0:
		_end_charge()
		return

	# Override velocity during charge
	velocity = _charge_direction * charge_speed


func _check_shield_wall(delta: float) -> void:
	if not has_ability("shield_wall"):
		return

	# Check if standing still
	if velocity.length() < 10.0:
		_standing_still_timer += delta
		if _standing_still_timer >= SHIELD_WALL_DELAY and not _is_shield_wall_active:
			_activate_shield_wall()
	else:
		_standing_still_timer = 0.0
		if _is_shield_wall_active:
			_deactivate_shield_wall()


func _activate_shield_wall() -> void:
	_is_shield_wall_active = true
	shield_wall_activated.emit()


func _deactivate_shield_wall() -> void:
	_is_shield_wall_active = false
	shield_wall_deactivated.emit()


func _handle_local_input(delta: float) -> void:
	super._handle_local_input(delta)

	# Charge ability (Q key or similar - using interact for now)
	if Input.is_action_just_pressed("interact") and has_ability("charge"):
		try_charge()


func try_charge() -> void:
	if not has_ability("charge"):
		return

	if _charge_cooldown_timer > 0:
		return

	if warrior_state != WarriorState.NORMAL:
		return

	# Get charge direction from current movement or facing
	var direction := velocity.normalized()
	if direction.length() < 0.5:
		# Use mouse direction if not moving
		var mouse_pos := get_global_mouse_position()
		direction = (mouse_pos - global_position).normalized()

	start_charge(direction)
	NetworkManager.broadcast_unit_action(self, "ability", {
		"ability_name": "charge",
		"direction": {"x": direction.x, "y": direction.y}
	})


func start_charge(direction: Vector2) -> void:
	warrior_state = WarriorState.CHARGING
	_charge_direction = direction.normalized()
	_charge_timer = charge_duration
	_charge_cooldown_timer = charge_cooldown

	if _is_shield_wall_active:
		_deactivate_shield_wall()

	charge_started.emit(_charge_direction)


func _end_charge() -> void:
	warrior_state = WarriorState.NORMAL
	_charge_timer = 0.0


func _perform_ability(ability_name: String, params: Dictionary) -> void:
	match ability_name:
		"charge":
			var dir := Vector2(params.get("direction", {}).get("x", 0), params.get("direction", {}).get("y", 0))
			start_charge(dir)


func _perform_attack(target: Node2D) -> void:
	var effective_damage := int(attack_damage * _stat_modifiers["damage"])

	# Charge damage bonus
	if warrior_state == WarriorState.CHARGING:
		effective_damage = int(effective_damage * charge_damage_bonus)
		_end_charge()

	# Berserker rage bonus
	if has_passive("berserker_rage"):
		var health_percent := float(current_health) / float(max_health)
		if health_percent < 0.3:
			effective_damage = int(effective_damage * 1.5)

	_attack_timer = attack_cooldown

	# Check for cleave ability
	if has_ability("cleave"):
		_perform_cleave_attack(target, effective_damage)
	else:
		if target.has_method("take_damage"):
			target.take_damage(effective_damage, self)

	_perform_attack_animation()
	action_performed.emit("attack")


func take_damage(amount: int, attacker: Node2D = null) -> void:
	var effective_amount := amount

	# Shield wall damage reduction
	if _is_shield_wall_active:
		effective_amount = int(effective_amount * (1.0 - shield_block_percent))

	super.take_damage(effective_amount, attacker)


func _perform_attack_animation() -> void:
	# TODO: Play attack animation
	pass


func get_charge_cooldown_remaining() -> float:
	return max(0, _charge_cooldown_timer)


func is_charging() -> bool:
	return warrior_state == WarriorState.CHARGING


func is_shield_wall_active() -> bool:
	return _is_shield_wall_active
