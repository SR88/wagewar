extends Control
class_name MainMenu
## MainMenu - Game main menu with host/join options

@onready var host_button: Button = $VBoxContainer/HostButton
@onready var join_button: Button = $VBoxContainer/JoinButton
@onready var ip_input: LineEdit = $VBoxContainer/IPContainer/IPInput
@onready var port_input: LineEdit = $VBoxContainer/PortContainer/PortInput
@onready var username_input: LineEdit = $VBoxContainer/UsernameContainer/UsernameInput
@onready var status_label: Label = $VBoxContainer/StatusLabel
@onready var quit_button: Button = $VBoxContainer/QuitButton

const GAME_SCENE := "res://scenes/game_world.tscn"


func _ready() -> void:
	if host_button:
		host_button.pressed.connect(_on_host_pressed)
	if join_button:
		join_button.pressed.connect(_on_join_pressed)
	if quit_button:
		quit_button.pressed.connect(_on_quit_pressed)

	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.connection_failed.connect(_on_connection_failed)

	# Set default values
	if ip_input:
		ip_input.text = "127.0.0.1"
	if port_input:
		port_input.text = "7777"
	if username_input:
		username_input.text = "Player"


func _on_host_pressed() -> void:
	var port := int(port_input.text) if port_input else NetworkManager.DEFAULT_PORT

	_set_status("Starting server...")
	var error := NetworkManager.host_game(port)

	if error == OK:
		_set_status("Server started! Loading game...")
		_load_game_scene()
	else:
		_set_status("Failed to start server: " + str(error))


func _on_join_pressed() -> void:
	var ip := ip_input.text if ip_input else "127.0.0.1"
	var port := int(port_input.text) if port_input else NetworkManager.DEFAULT_PORT

	_set_status("Connecting to %s:%d..." % [ip, port])
	var error := NetworkManager.join_game(ip, port)

	if error != OK:
		_set_status("Failed to connect: " + str(error))


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_connection_succeeded() -> void:
	_set_status("Connected! Loading game...")
	_load_game_scene()


func _on_connection_failed() -> void:
	_set_status("Connection failed!")


func _set_status(text: String) -> void:
	if status_label:
		status_label.text = text


func _load_game_scene() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)
