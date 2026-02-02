extends CanvasLayer
class_name GameHUD
## GameHUD - Main game interface showing resources, health, XP, abilities

@onready var health_bar: ProgressBar = $TopLeft/HealthBar
@onready var health_label: Label = $TopLeft/HealthBar/HealthLabel
@onready var xp_bar: ProgressBar = $TopLeft/XPBar
@onready var xp_label: Label = $TopLeft/XPBar/XPLabel
@onready var level_label: Label = $TopLeft/LevelLabel
@onready var skill_points_label: Label = $TopLeft/SkillPointsLabel

@onready var team_gold_label: Label = $TopRight/TeamGoldLabel
@onready var team_wood_label: Label = $TopRight/TeamWoodLabel
@onready var personal_gold_label: Label = $TopRight/PersonalGoldLabel
@onready var personal_wood_label: Label = $TopRight/PersonalWoodLabel

@onready var ability_container: HBoxContainer = $Bottom/AbilityContainer
@onready var carried_resources_label: Label = $Bottom/CarriedResourcesLabel

var _current_unit: BaseUnit


func _ready() -> void:
	GameManager.player_respawned.connect(_on_player_respawned)
	GameManager.player_died.connect(_on_player_died)
	ResourceManager.team_resources_changed.connect(_on_team_resources_changed)

	_update_resource_display()


func _process(_delta: float) -> void:
	if _current_unit and is_instance_valid(_current_unit):
		_update_unit_display()


func set_current_unit(unit: BaseUnit) -> void:
	# Disconnect from old unit
	if _current_unit and is_instance_valid(_current_unit):
		if _current_unit.health_changed.is_connected(_on_health_changed):
			_current_unit.health_changed.disconnect(_on_health_changed)
		if _current_unit.experience_changed.is_connected(_on_experience_changed):
			_current_unit.experience_changed.disconnect(_on_experience_changed)
		if _current_unit.skill_points_changed.is_connected(_on_skill_points_changed):
			_current_unit.skill_points_changed.disconnect(_on_skill_points_changed)

	_current_unit = unit

	if _current_unit:
		# Connect signals
		_current_unit.health_changed.connect(_on_health_changed)
		_current_unit.experience_changed.connect(_on_experience_changed)
		_current_unit.skill_points_changed.connect(_on_skill_points_changed)

		# Initial update
		_on_health_changed(_current_unit.current_health, _current_unit.max_health)
		_on_experience_changed(_current_unit.experience, _current_unit.get_level())
		_on_skill_points_changed(_current_unit.skill_points)

		_setup_ability_display()


func _update_unit_display() -> void:
	# Update carried resources for peons
	if _current_unit is Peon:
		var peon: Peon = _current_unit as Peon
		var carried := peon.get_carried_resources()
		if carried["amount"] > 0:
			if carried_resources_label:
				carried_resources_label.text = "Carrying: %d %s" % [carried["amount"], carried["type"]]
				carried_resources_label.visible = true
		else:
			if carried_resources_label:
				carried_resources_label.visible = false
	else:
		if carried_resources_label:
			carried_resources_label.visible = false


func _update_resource_display() -> void:
	var player := GameManager.get_local_player()
	if not player:
		return

	var team_res := ResourceManager.get_team_resources(player.team)

	if team_gold_label:
		team_gold_label.text = "Team Gold: %d" % team_res["gold"]
	if team_wood_label:
		team_wood_label.text = "Team Wood: %d" % team_res["wood"]
	if personal_gold_label:
		personal_gold_label.text = "Your Gold: %d" % player.personal_gold
	if personal_wood_label:
		personal_wood_label.text = "Your Wood: %d" % player.personal_wood


func _setup_ability_display() -> void:
	# Clear existing ability icons
	if ability_container:
		for child in ability_container.get_children():
			child.queue_free()

	if not _current_unit:
		return

	# Add ability indicators based on unit type
	var unit_type := _current_unit.get_unit_type()
	var tech_tree := TechTreeManager.get_tech_tree(unit_type)

	for tech_id in tech_tree:
		var tech: TechTreeManager.TechData = tech_tree[tech_id]
		if "ability_unlock" in tech.effects:
			var ability_panel := _create_ability_panel(tech)
			if ability_container:
				ability_container.add_child(ability_panel)


func _create_ability_panel(tech: TechTreeManager.TechData) -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(60, 60)

	var label := Label.new()
	label.text = tech.name.substr(0, 3).to_upper()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(label)

	# Check if unlocked
	var unlocked := TechTreeManager.get_unlocked_techs_for_unit(_current_unit)
	if tech.id not in unlocked:
		panel.modulate = Color(0.3, 0.3, 0.3)

	return panel


func _on_health_changed(current: int, maximum: int) -> void:
	if health_bar:
		health_bar.max_value = maximum
		health_bar.value = current
	if health_label:
		health_label.text = "%d / %d" % [current, maximum]


func _on_experience_changed(current: int, level: int) -> void:
	var progress := ExperienceManager.get_xp_progress(current)

	if xp_bar:
		if progress["is_max_level"]:
			xp_bar.value = xp_bar.max_value
		else:
			xp_bar.max_value = progress["xp_for_next"] - progress["xp_for_current"]
			xp_bar.value = current - progress["xp_for_current"]

	if xp_label:
		if progress["is_max_level"]:
			xp_label.text = "MAX"
		else:
			xp_label.text = "%d / %d" % [current - progress["xp_for_current"], progress["xp_for_next"] - progress["xp_for_current"]]

	if level_label:
		level_label.text = "Level %d" % level


func _on_skill_points_changed(points: int) -> void:
	if skill_points_label:
		skill_points_label.text = "Skill Points: %d" % points
		skill_points_label.visible = points > 0


func _on_team_resources_changed(team: int, gold: int, wood: int) -> void:
	var player := GameManager.get_local_player()
	if player and team == player.team:
		_update_resource_display()


func _on_player_respawned(player_id: int, unit: Node2D) -> void:
	if player_id == GameManager.local_player_id and unit is BaseUnit:
		set_current_unit(unit as BaseUnit)
		visible = true


func _on_player_died(player_id: int) -> void:
	if player_id == GameManager.local_player_id:
		_current_unit = null
		visible = false
