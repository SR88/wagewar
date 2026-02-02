extends Node
## GameManager - Central game state management
## Handles game flow, player management, and team coordination

signal game_started
signal game_ended(winning_team: int)
signal player_joined(player_id: int, team: int)
signal player_left(player_id: int)
signal player_died(player_id: int)
signal player_respawned(player_id: int, unit: Node2D)

enum GameState { MENU, LOBBY, PLAYING, PAUSED, ENDED }
enum Team { TEAM_1, TEAM_2, AI }

const RESOURCE_DISTRIBUTION_INTERVAL := 5.0  # Seconds between allowance payouts
const BASE_ALLOWANCE_RATE := 10  # Base resources per distribution

var current_state: GameState = GameState.MENU
var players: Dictionary = {}  # player_id -> PlayerData
var teams: Dictionary = {
	Team.TEAM_1: [],
	Team.TEAM_2: [],
	Team.AI: []
}

var local_player_id: int = -1
var _distribution_timer: float = 0.0

class PlayerData:
	var id: int
	var username: String
	var team: Team
	var current_unit: Node2D
	var is_dead: bool = false
	var respawn_building: Node2D
	var total_experience: int = 0
	var personal_gold: int = 0
	var personal_wood: int = 0

	func _init(p_id: int, p_username: String, p_team: Team) -> void:
		id = p_id
		username = p_username
		team = p_team


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _process(delta: float) -> void:
	if current_state != GameState.PLAYING:
		return

	# Distribute resources to players periodically
	_distribution_timer += delta
	if _distribution_timer >= RESOURCE_DISTRIBUTION_INTERVAL:
		_distribution_timer = 0.0
		_distribute_resources()


func start_game() -> void:
	current_state = GameState.PLAYING
	_distribution_timer = 0.0
	game_started.emit()


func end_game(winning_team: int) -> void:
	current_state = GameState.ENDED
	game_ended.emit(winning_team)


func register_player(player_id: int, username: String, team: Team) -> void:
	var player_data := PlayerData.new(player_id, username, team)
	players[player_id] = player_data
	teams[team].append(player_id)
	player_joined.emit(player_id, team)


func unregister_player(player_id: int) -> void:
	if player_id in players:
		var player_data: PlayerData = players[player_id]
		teams[player_data.team].erase(player_id)
		players.erase(player_id)
		player_left.emit(player_id)


func get_player(player_id: int) -> PlayerData:
	return players.get(player_id)


func get_local_player() -> PlayerData:
	return players.get(local_player_id)


func set_player_unit(player_id: int, unit: Node2D) -> void:
	if player_id in players:
		players[player_id].current_unit = unit
		players[player_id].is_dead = false


func handle_player_death(player_id: int) -> void:
	if player_id in players:
		players[player_id].is_dead = true
		players[player_id].current_unit = null
		player_died.emit(player_id)


func handle_player_respawn(player_id: int, unit: Node2D) -> void:
	if player_id in players:
		players[player_id].current_unit = unit
		players[player_id].is_dead = false
		player_respawned.emit(player_id, unit)


func get_team_players(team: Team) -> Array:
	return teams.get(team, [])


func get_alive_team_players(team: Team) -> Array:
	var alive_players := []
	for player_id in teams.get(team, []):
		if player_id in players and not players[player_id].is_dead:
			alive_players.append(player_id)
	return alive_players


func _distribute_resources() -> void:
	# Distribute team resources to individual players
	for team in [Team.TEAM_1, Team.TEAM_2]:
		var team_players := get_alive_team_players(team)
		if team_players.is_empty():
			continue

		var team_gold := ResourceManager.get_team_gold(team)
		var team_wood := ResourceManager.get_team_wood(team)

		# Calculate allowance based on team resources and player count
		var gold_allowance := min(BASE_ALLOWANCE_RATE, team_gold / team_players.size())
		var wood_allowance := min(BASE_ALLOWANCE_RATE, team_wood / team_players.size())

		for player_id in team_players:
			if ResourceManager.withdraw_team_resources(team, gold_allowance, wood_allowance):
				players[player_id].personal_gold += gold_allowance
				players[player_id].personal_wood += wood_allowance


func _on_peer_connected(id: int) -> void:
	print("Peer connected: ", id)


func _on_peer_disconnected(id: int) -> void:
	print("Peer disconnected: ", id)
	unregister_player(id)


func add_player_experience(player_id: int, amount: int) -> void:
	if player_id in players:
		players[player_id].total_experience += amount
		ExperienceManager.add_experience_to_unit(players[player_id].current_unit, amount)
