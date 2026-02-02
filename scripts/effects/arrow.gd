extends Area2D
class_name Arrow
## Arrow - Projectile fired by archer units

signal hit_target(target: Node2D)

@export var speed: float = 500.0
@export var damage: int = 15
@export var lifetime: float = 3.0

var direction: Vector2 = Vector2.RIGHT
var owner_team: GameManager.Team = GameManager.Team.TEAM_1
var arrow_type: String = "normal"
var is_piercing: bool = false
var bonus_effects: Dictionary = {}

var _hit_targets: Array[Node2D] = []
var _lifetime_timer: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	rotation = direction.angle()

	_lifetime_timer += delta
	if _lifetime_timer >= lifetime:
		queue_free()


func setup(dir: Vector2, spd: float, dmg: int, team: GameManager.Team, type: String = "normal", effects: Dictionary = {}) -> void:
	direction = dir.normalized()
	speed = spd
	damage = dmg
	owner_team = team
	arrow_type = type
	bonus_effects = effects
	rotation = direction.angle()


func set_piercing(piercing: bool) -> void:
	is_piercing = piercing


func _on_body_entered(body: Node2D) -> void:
	_handle_collision(body)


func _on_area_entered(area: Area2D) -> void:
	if area.get_parent():
		_handle_collision(area.get_parent())


func _handle_collision(target: Node2D) -> void:
	# Ignore already hit targets (for piercing)
	if target in _hit_targets:
		return

	# Check if it's a valid target
	if not target.has_method("take_damage"):
		# Hit terrain or invalid target
		if not is_piercing:
			queue_free()
		return

	# Check team - don't hit friendlies
	if target.has_method("get_team"):
		if target.get_team() == owner_team:
			return

	# Check if target is AI or enemy player
	var is_valid_target := false
	if target.is_in_group("ai_units"):
		is_valid_target = true
	elif target.is_in_group("player_units"):
		if target.has_method("get_team") and target.get_team() != owner_team:
			is_valid_target = true

	if not is_valid_target:
		return

	# Apply damage
	target.take_damage(damage, self)
	_hit_targets.append(target)

	# Apply bonus effects
	if "slow_percent" in bonus_effects and "slow_duration" in bonus_effects:
		if target.has_method("apply_slow"):
			target.apply_slow(bonus_effects["slow_percent"], bonus_effects["slow_duration"])

	hit_target.emit(target)

	# Destroy if not piercing
	if not is_piercing:
		queue_free()


func get_team() -> GameManager.Team:
	return owner_team
