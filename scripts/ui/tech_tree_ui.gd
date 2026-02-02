extends CanvasLayer
class_name TechTreeUI
## TechTreeUI - Interface for viewing and unlocking tech tree upgrades

signal tech_selected(tech_id: String)
signal closed

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/VBoxContainer/TitleLabel
@onready var skill_points_label: Label = $Panel/VBoxContainer/SkillPointsLabel
@onready var tree_container: Control = $Panel/VBoxContainer/TreeContainer
@onready var description_label: Label = $Panel/VBoxContainer/DescriptionLabel
@onready var unlock_button: Button = $Panel/VBoxContainer/UnlockButton
@onready var close_button: Button = $Panel/VBoxContainer/CloseButton

const TIER_SPACING := 120.0
const NODE_SPACING := 100.0

var _current_unit: BaseUnit
var _selected_tech_id: String = ""
var _tech_nodes: Dictionary = {}  # tech_id -> Control


func _ready() -> void:
	hide_ui()

	if unlock_button:
		unlock_button.pressed.connect(_on_unlock_pressed)
	if close_button:
		close_button.pressed.connect(_on_close_pressed)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("open_tech_tree"):
		if visible:
			hide_ui()
		else:
			var player := GameManager.get_local_player()
			if player and player.current_unit:
				show_ui(player.current_unit)


func show_ui(unit: BaseUnit) -> void:
	_current_unit = unit
	_selected_tech_id = ""

	_build_tech_tree()
	_update_display()

	visible = true
	if panel:
		panel.visible = true


func hide_ui() -> void:
	visible = false
	if panel:
		panel.visible = false
	closed.emit()


func _build_tech_tree() -> void:
	# Clear existing nodes
	for tech_id in _tech_nodes:
		_tech_nodes[tech_id].queue_free()
	_tech_nodes.clear()

	if not _current_unit or not tree_container:
		return

	var unit_type := _current_unit.get_unit_type()
	var tree := TechTreeManager.get_tech_tree(unit_type)
	var unlocked := TechTreeManager.get_unlocked_techs_for_unit(_current_unit)

	# Organize techs by tier
	var tiers: Dictionary = {1: [], 2: [], 3: []}
	for tech_id in tree:
		var tech: TechTreeManager.TechData = tree[tech_id]
		if tech.tier in tiers:
			tiers[tech.tier].append(tech)

	# Create nodes for each tier
	for tier in tiers:
		var techs: Array = tiers[tier]
		var tier_y := (tier - 1) * TIER_SPACING

		for i in range(techs.size()):
			var tech: TechTreeManager.TechData = techs[i]
			var node_x := (i - (techs.size() - 1) / 2.0) * NODE_SPACING + tree_container.size.x / 2

			var node := _create_tech_node(tech, unlocked)
			node.position = Vector2(node_x - 40, tier_y)
			tree_container.add_child(node)
			_tech_nodes[tech.id] = node

	# Draw prerequisite lines
	_draw_prerequisite_lines(tree)


func _create_tech_node(tech: TechTreeManager.TechData, unlocked: Array) -> Panel:
	var panel_node := Panel.new()
	panel_node.custom_minimum_size = Vector2(80, 60)

	var vbox := VBoxContainer.new()
	vbox.anchors_preset = Control.PRESET_FULL_RECT

	var name_label := Label.new()
	name_label.text = tech.name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 10)
	vbox.add_child(name_label)

	var cost_label := Label.new()
	cost_label.text = "Cost: %d" % tech.cost
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.add_theme_font_size_override("font_size", 8)
	vbox.add_child(cost_label)

	panel_node.add_child(vbox)

	# Set colors based on state
	if tech.id in unlocked:
		# Already unlocked - green
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.2, 0.6, 0.2)
		panel_node.add_theme_stylebox_override("panel", style)
	elif TechTreeManager.can_unlock_tech(_current_unit, tech.id):
		# Available to unlock - yellow
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.6, 0.6, 0.2)
		panel_node.add_theme_stylebox_override("panel", style)
	else:
		# Locked - gray
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.3, 0.3, 0.3)
		panel_node.add_theme_stylebox_override("panel", style)

	# Make clickable
	panel_node.gui_input.connect(_on_tech_node_input.bind(tech.id))

	return panel_node


func _draw_prerequisite_lines(tree: Dictionary) -> void:
	# Create a Line2D for each prerequisite connection
	for tech_id in tree:
		var tech: TechTreeManager.TechData = tree[tech_id]
		for prereq_id in tech.prerequisites:
			if prereq_id in _tech_nodes and tech_id in _tech_nodes:
				var line := Line2D.new()
				line.default_color = Color(0.5, 0.5, 0.5)
				line.width = 2.0

				var from_node: Control = _tech_nodes[prereq_id]
				var to_node: Control = _tech_nodes[tech_id]

				var from_pos := from_node.position + Vector2(40, 60)
				var to_pos := to_node.position + Vector2(40, 0)

				line.add_point(from_pos)
				line.add_point(to_pos)

				tree_container.add_child(line)
				tree_container.move_child(line, 0)  # Move behind nodes


func _on_tech_node_input(event: InputEvent, tech_id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_tech(tech_id)


func _select_tech(tech_id: String) -> void:
	_selected_tech_id = tech_id
	_update_display()
	tech_selected.emit(tech_id)


func _update_display() -> void:
	if not _current_unit:
		return

	# Update skill points
	if skill_points_label:
		skill_points_label.text = "Skill Points: %d" % _current_unit.get_skill_points()

	# Update title
	if title_label:
		title_label.text = "%s Tech Tree" % _current_unit.get_unit_type().capitalize()

	# Update description
	if description_label and _selected_tech_id:
		var tech := TechTreeManager.get_tech(_current_unit.get_unit_type(), _selected_tech_id)
		if tech:
			description_label.text = "%s\n%s" % [tech.name, tech.description]
		else:
			description_label.text = ""
	elif description_label:
		description_label.text = "Select a tech to view details"

	# Update unlock button
	if unlock_button:
		if _selected_tech_id:
			var can_unlock := TechTreeManager.can_unlock_tech(_current_unit, _selected_tech_id)
			unlock_button.disabled = not can_unlock
			unlock_button.text = "Unlock" if can_unlock else "Cannot Unlock"
		else:
			unlock_button.disabled = true
			unlock_button.text = "Select a Tech"


func _on_unlock_pressed() -> void:
	if not _current_unit or not _selected_tech_id:
		return

	if TechTreeManager.unlock_tech(_current_unit, _selected_tech_id):
		# Refresh display
		_build_tech_tree()
		_update_display()


func _on_close_pressed() -> void:
	hide_ui()
