extends Node
## NetworkManager - Handles all multiplayer networking
## Server-authoritative architecture for game state

signal connection_succeeded
signal connection_failed
signal server_disconnected
signal player_list_updated

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 8

var is_server := false
var server_ip := "127.0.0.1"
var server_port := DEFAULT_PORT

var _peer: ENetMultiplayerPeer


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(port: int = DEFAULT_PORT) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var error := _peer.create_server(port, MAX_PLAYERS)

	if error != OK:
		push_error("Failed to create server: ", error)
		return error

	multiplayer.multiplayer_peer = _peer
	is_server = true
	server_port = port

	# Register host as player
	GameManager.local_player_id = 1
	GameManager.register_player(1, "Host", GameManager.Team.TEAM_1)

	print("Server started on port ", port)
	connection_succeeded.emit()
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var error := _peer.create_client(ip, port)

	if error != OK:
		push_error("Failed to create client: ", error)
		return error

	multiplayer.multiplayer_peer = _peer
	is_server = false
	server_ip = ip
	server_port = port

	print("Connecting to ", ip, ":", port)
	return OK


func disconnect_from_game() -> void:
	if _peer:
		_peer.close()
		_peer = null

	multiplayer.multiplayer_peer = null
	is_server = false
	GameManager.current_state = GameManager.GameState.MENU


func _on_connected_to_server() -> void:
	GameManager.local_player_id = multiplayer.get_unique_id()
	print("Connected to server with ID: ", GameManager.local_player_id)
	connection_succeeded.emit()

	# Request to join a team
	_request_join_team.rpc_id(1, "Player_" + str(GameManager.local_player_id))


func _on_connection_failed() -> void:
	push_error("Connection to server failed")
	connection_failed.emit()
	disconnect_from_game()


func _on_server_disconnected() -> void:
	print("Disconnected from server")
	server_disconnected.emit()
	disconnect_from_game()


@rpc("any_peer", "reliable")
func _request_join_team(username: String) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()

	# Assign to team with fewer players
	var team: GameManager.Team
	if GameManager.teams[GameManager.Team.TEAM_1].size() <= GameManager.teams[GameManager.Team.TEAM_2].size():
		team = GameManager.Team.TEAM_1
	else:
		team = GameManager.Team.TEAM_2

	GameManager.register_player(sender_id, username, team)

	# Notify all clients about the new player
	_sync_player_joined.rpc(sender_id, username, team)

	# Send existing players to new client
	for player_id in GameManager.players:
		if player_id != sender_id:
			var player_data: GameManager.PlayerData = GameManager.players[player_id]
			_sync_player_joined.rpc_id(sender_id, player_id, player_data.username, player_data.team)


@rpc("authority", "reliable", "call_local")
func _sync_player_joined(player_id: int, username: String, team: GameManager.Team) -> void:
	if player_id not in GameManager.players:
		GameManager.register_player(player_id, username, team)
	player_list_updated.emit()


@rpc("authority", "reliable", "call_local")
func sync_game_start() -> void:
	GameManager.start_game()


func request_spawn_unit(building_node_path: String, unit_type: String) -> void:
	_request_spawn_unit.rpc_id(1, building_node_path, unit_type)


@rpc("any_peer", "reliable")
func _request_spawn_unit(building_node_path: String, unit_type: String) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	var building := get_node_or_null(building_node_path)

	if building and building.has_method("queue_unit"):
		building.queue_unit(sender_id, unit_type)


@rpc("authority", "reliable")
func sync_unit_spawned(player_id: int, unit_path: String) -> void:
	var unit := get_node_or_null(unit_path)
	if unit:
		GameManager.set_player_unit(player_id, unit)


@rpc("any_peer", "unreliable_ordered")
func sync_unit_position(unit_path: String, position: Vector2, velocity: Vector2) -> void:
	var unit := get_node_or_null(unit_path)
	if unit and unit.has_method("apply_network_state"):
		unit.apply_network_state(position, velocity)


@rpc("any_peer", "reliable")
func sync_unit_action(unit_path: String, action: String, params: Dictionary) -> void:
	var unit := get_node_or_null(unit_path)
	if unit and unit.has_method("apply_network_action"):
		unit.apply_network_action(action, params)


func broadcast_unit_position(unit: Node2D, position: Vector2, velocity: Vector2) -> void:
	sync_unit_position.rpc(unit.get_path(), position, velocity)


func broadcast_unit_action(unit: Node2D, action: String, params: Dictionary = {}) -> void:
	sync_unit_action.rpc(unit.get_path(), action, params)


@rpc("authority", "reliable", "call_local")
func sync_player_death(player_id: int) -> void:
	GameManager.handle_player_death(player_id)


@rpc("authority", "reliable", "call_local")
func sync_resource_update(team: int, gold: int, wood: int) -> void:
	ResourceManager.set_team_resources(team, gold, wood)
