extends Node
## ResourceManager - Handles team resource pools and transactions
## Resources are collected for the team and distributed to players

signal team_resources_changed(team: int, gold: int, wood: int)
signal resource_collected(team: int, resource_type: String, amount: int, collector_id: int)

enum ResourceType { GOLD, WOOD }

const STARTING_GOLD := 100
const STARTING_WOOD := 100

# Team resource pools
var _team_resources: Dictionary = {
	GameManager.Team.TEAM_1: {"gold": STARTING_GOLD, "wood": STARTING_WOOD},
	GameManager.Team.TEAM_2: {"gold": STARTING_GOLD, "wood": STARTING_WOOD},
	GameManager.Team.AI: {"gold": STARTING_GOLD, "wood": STARTING_WOOD}
}


func _ready() -> void:
	GameManager.game_started.connect(_on_game_started)


func _on_game_started() -> void:
	# Reset resources at game start
	for team in _team_resources:
		_team_resources[team] = {"gold": STARTING_GOLD, "wood": STARTING_WOOD}
		team_resources_changed.emit(team, STARTING_GOLD, STARTING_WOOD)


func get_team_gold(team: GameManager.Team) -> int:
	return _team_resources.get(team, {}).get("gold", 0)


func get_team_wood(team: GameManager.Team) -> int:
	return _team_resources.get(team, {}).get("wood", 0)


func get_team_resources(team: GameManager.Team) -> Dictionary:
	return _team_resources.get(team, {"gold": 0, "wood": 0}).duplicate()


func set_team_resources(team: int, gold: int, wood: int) -> void:
	if team in _team_resources:
		_team_resources[team]["gold"] = gold
		_team_resources[team]["wood"] = wood
		team_resources_changed.emit(team, gold, wood)


func add_team_gold(team: GameManager.Team, amount: int, collector_id: int = -1) -> void:
	if team in _team_resources:
		_team_resources[team]["gold"] += amount
		var new_gold: int = _team_resources[team]["gold"]
		var wood: int = _team_resources[team]["wood"]
		team_resources_changed.emit(team, new_gold, wood)
		resource_collected.emit(team, "gold", amount, collector_id)

		if multiplayer.is_server():
			NetworkManager.sync_resource_update.rpc(team, new_gold, wood)


func add_team_wood(team: GameManager.Team, amount: int, collector_id: int = -1) -> void:
	if team in _team_resources:
		_team_resources[team]["wood"] += amount
		var gold: int = _team_resources[team]["gold"]
		var new_wood: int = _team_resources[team]["wood"]
		team_resources_changed.emit(team, gold, new_wood)
		resource_collected.emit(team, "wood", amount, collector_id)

		if multiplayer.is_server():
			NetworkManager.sync_resource_update.rpc(team, gold, new_wood)


func add_team_resources(team: GameManager.Team, gold: int, wood: int, collector_id: int = -1) -> void:
	if team in _team_resources:
		_team_resources[team]["gold"] += gold
		_team_resources[team]["wood"] += wood
		var new_gold: int = _team_resources[team]["gold"]
		var new_wood: int = _team_resources[team]["wood"]
		team_resources_changed.emit(team, new_gold, new_wood)

		if gold > 0:
			resource_collected.emit(team, "gold", gold, collector_id)
		if wood > 0:
			resource_collected.emit(team, "wood", wood, collector_id)

		if multiplayer.is_server():
			NetworkManager.sync_resource_update.rpc(team, new_gold, new_wood)


func withdraw_team_resources(team: GameManager.Team, gold: int, wood: int) -> bool:
	if team not in _team_resources:
		return false

	var current_gold: int = _team_resources[team]["gold"]
	var current_wood: int = _team_resources[team]["wood"]

	if current_gold < gold or current_wood < wood:
		return false

	_team_resources[team]["gold"] -= gold
	_team_resources[team]["wood"] -= wood

	var new_gold: int = _team_resources[team]["gold"]
	var new_wood: int = _team_resources[team]["wood"]
	team_resources_changed.emit(team, new_gold, new_wood)

	if multiplayer.is_server():
		NetworkManager.sync_resource_update.rpc(team, new_gold, new_wood)

	return true


func can_afford(team: GameManager.Team, gold_cost: int, wood_cost: int) -> bool:
	if team not in _team_resources:
		return false

	return _team_resources[team]["gold"] >= gold_cost and _team_resources[team]["wood"] >= wood_cost


func spend_resources(team: GameManager.Team, gold_cost: int, wood_cost: int) -> bool:
	if not can_afford(team, gold_cost, wood_cost):
		return false

	return withdraw_team_resources(team, gold_cost, wood_cost)
