extends CanvasLayer
class_name RespawnUI
## RespawnUI - Shows when player dies, allows selecting building and unit type for respawn

signal respawn_requested(building: Node2D, unit_type: String)

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/VBoxContainer/TitleLabel
@onready var buildings_container: VBoxContainer = $Panel/VBoxContainer/BuildingsContainer
@onready var unit_selection: HBoxContainer = $Panel/VBoxContainer/UnitSelection
@onready var respawn_button: Button = $Panel/VBoxContainer/RespawnButton
@onready var respawn_timer_label: Label = $Panel/VBoxContainer/TimerLabel

const RESPAWN_DELAY := 5.0  # Seconds before can respawn
const BUILDING_BUTTON_SCENE := preload("res://scenes/ui/building_button.tscn") if ResourceLoader.exists("res://scenes/ui/building_button.tscn") else null

var _selected_building: Node2D
var _selected_unit_type: String = "peon"
var _respawn_timer: float = 0.0
var _is_active: bool = false
var _building_buttons: Array[Button] = []
var _unit_buttons: Dictionary = {}


func _ready() -> void:
	hide_ui()
	GameManager.player_died.connect(_on_player_died)
	GameManager.player_respawned.connect(_on_player_respawned)

	if respawn_button:
		respawn_button.pressed.connect(_on_respawn_pressed)


func _process(delta: float) -> void:
	if not _is_active:
		return

	if _respawn_timer > 0:
		_respawn_timer -= delta
		_update_timer_label()

		if _respawn_timer <= 0:
			_enable_respawn()


func show_ui() -> void:
	_is_active = true
	_respawn_timer = RESPAWN_DELAY
	_selected_building = null
	_selected_unit_type = "peon"

	_populate_buildings()
	_populate_unit_types()
	_update_respawn_button()
	_update_timer_label()

	visible = true
	if panel:
		panel.visible = true


func hide_ui() -> void:
	_is_active = false
	visible = false
	if panel:
		panel.visible = false


func _populate_buildings() -> void:
	# Clear existing buttons
	for button in _building_buttons:
		button.queue_free()
	_building_buttons.clear()

	if not buildings_container:
		return

	# Get all friendly buildings that can produce units
	var player := GameManager.get_local_player()
	if not player:
		return

	var buildings := get_tree().get_nodes_in_group("buildings")
	for building in buildings:
		if not is_instance_valid(building):
			continue
		if not building.has_method("get_team"):
			continue
		if building.get_team() != player.team:
			continue
		if not building.can_produce_units:
			continue
		if building.current_state != BaseBuilding.BuildingState.ACTIVE:
			continue

		var button := Button.new()
		button.text = building.building_name
		button.custom_minimum_size = Vector2(200, 40)
		button.pressed.connect(_on_building_selected.bind(building))
		buildings_container.add_child(button)
		_building_buttons.append(button)

	# Select first building by default
	if not _building_buttons.is_empty():
		_on_building_selected(buildings[0] if buildings.size() > 0 else null)


func _populate_unit_types() -> void:
	# Clear existing buttons
	for key in _unit_buttons:
		_unit_buttons[key].queue_free()
	_unit_buttons.clear()

	if not unit_selection:
		return

	_update_available_units()


func _update_available_units() -> void:
	if not _selected_building:
		return

	# Clear existing
	for key in _unit_buttons:
		_unit_buttons[key].queue_free()
	_unit_buttons.clear()

	# Add buttons for each produceable unit type
	for unit_type in _selected_building.produceable_unit_types:
		var button := Button.new()
		button.text = unit_type.capitalize()
		button.custom_minimum_size = Vector2(100, 40)
		button.toggle_mode = true
		button.pressed.connect(_on_unit_type_selected.bind(unit_type))
		unit_selection.add_child(button)
		_unit_buttons[unit_type] = button

	# Select first unit type
	if not _selected_building.produceable_unit_types.is_empty():
		_selected_unit_type = _selected_building.produceable_unit_types[0]
		if _selected_unit_type in _unit_buttons:
			_unit_buttons[_selected_unit_type].button_pressed = true


func _on_building_selected(building: Node2D) -> void:
	_selected_building = building

	# Update button visuals
	for button in _building_buttons:
		button.modulate = Color.WHITE

	# Highlight selected
	var index := _building_buttons.find(building)
	if index >= 0 and index < _building_buttons.size():
		_building_buttons[index].modulate = Color.YELLOW

	_update_available_units()
	_update_respawn_button()


func _on_unit_type_selected(unit_type: String) -> void:
	_selected_unit_type = unit_type

	# Update button visuals
	for key in _unit_buttons:
		_unit_buttons[key].button_pressed = (key == unit_type)

	_update_respawn_button()


func _on_respawn_pressed() -> void:
	if not _selected_building or _respawn_timer > 0:
		return

	# Request respawn through network
	NetworkManager.request_spawn_unit(str(_selected_building.get_path()), _selected_unit_type)
	respawn_requested.emit(_selected_building, _selected_unit_type)


func _update_respawn_button() -> void:
	if not respawn_button:
		return

	var can_respawn := _selected_building != null and _respawn_timer <= 0
	respawn_button.disabled = not can_respawn

	if _selected_building and _selected_unit_type:
		var cost := _selected_building._get_unit_cost(_selected_unit_type)
		respawn_button.text = "Respawn as %s (G:%d W:%d)" % [_selected_unit_type.capitalize(), cost["gold"], cost["wood"]]
	else:
		respawn_button.text = "Select a building"


func _update_timer_label() -> void:
	if not respawn_timer_label:
		return

	if _respawn_timer > 0:
		respawn_timer_label.text = "Respawn available in: %.1f" % _respawn_timer
		respawn_timer_label.visible = true
	else:
		respawn_timer_label.visible = false


func _enable_respawn() -> void:
	_update_respawn_button()


func _on_player_died(player_id: int) -> void:
	if player_id == GameManager.local_player_id:
		show_ui()


func _on_player_respawned(player_id: int, unit: Node2D) -> void:
	if player_id == GameManager.local_player_id:
		hide_ui()
