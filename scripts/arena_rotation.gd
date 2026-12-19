extends Node
## A listen host owns the itinerary. Peers receive only the current ballot,
## on the same reliable channel as arena loading and return to lobby.
signal tally_changed

const PROTOCOL := 1
var host_supports_votes := false
const CORE := ["sector7_ruins", "foundry_09", "bio_vault", "deadlock_bridge"]
var itinerary: Array = []
var index := 0
var choices: Array = []
var votes: Dictionary = {}
var round_id := 0
@onready var network = get_parent()


static func valid(order: Array) -> bool:
	return order.size() == 3 and order.all(func(id): return id in CORE and order.count(id) == 1)


static func supports(mode: String) -> bool:
	return mode in [GameConfig.MODE_FFA, GameConfig.MODE_TDM, GameConfig.MODE_COOP]


func start(order: Array) -> void:
	if not network.is_multiplayer_active() or not multiplayer.is_server() or network.is_dedicated_server:
		return
	if GameConfig.private_yard or network.get_match_state_name() != "lobby" or not supports(network.game_mode) or not valid(order):
		return
	reset()
	itinerary = order.duplicate()
	network.set_selected_map(order[0])


func reset() -> void:
	host_supports_votes = false
	itinerary = []
	index = 0
	clear_ballot()


func clear_ballot() -> void:
	round_id = 0
	choices = []
	votes = {}


func deployed(id: int) -> void:
	clear_ballot()
	if itinerary.is_empty() or index == 2:
		return
	var spare := CORE.duplicate()
	for arena in itinerary:
		spare.erase(arena)
	round_id = id
	choices = [itinerary[index + 1], spare.front()]
	for peer in _voters():
		_rpc_ballot.rpc_id(peer, id, choices)


# Older builds understand the six-field roster but have no ArenaRotation node.
func _voters() -> Array[int]:
	var peers: Array[int] = []
	for peer in network.players:
		if peer != 1 and network.players[peer].get("rotation_protocol", 0) == PROTOCOL:
			peers.append(peer)
	return peers


@rpc("authority", "reliable")
func _rpc_ballot(id: int, options: Array) -> void:
	if host_supports_votes and id == network._round_id and network.get_match_state_name() == "loading" and round_id == 0:
		round_id = id
		choices = options


func cast(id: int, choice: int) -> void:
	if multiplayer.is_server():
		_accept(1, id, choice)
	elif host_supports_votes and id == round_id and not choices.is_empty():
		_rpc_vote.rpc_id(1, id, choice)


@rpc("any_peer", "reliable")
func _rpc_vote(id: int, choice: int) -> void:
	if multiplayer.is_server():
		_accept(multiplayer.get_remote_sender_id(), id, choice)


func _accept(peer: int, id: int, choice: int) -> void:
	if id != round_id or id != network._round_id or network.get_match_state_name() != "post_match":
		return
	if not network.players.has(peer) or votes.has(peer) or choice < 0 or choice >= choices.size():
		return
	if peer != 1 and peer not in _voters():
		return
	votes[peer] = choice
	_publish()


func departed(peer: int) -> void:
	if votes.erase(peer):
		_publish()


func _publish() -> void:
	for peer in _voters():
		_rpc_tally.rpc_id(peer, round_id, votes)
	tally_changed.emit()


@rpc("authority", "reliable")
func _rpc_tally(id: int, ballot: Dictionary) -> void:
	if id == round_id and id != 0 and network.get_match_state_name() == "post_match":
		votes = ballot
		tally_changed.emit()


func count(choice: int) -> int:
	return votes.values().count(choice)


## Called once, before the normal return RPC and final roster broadcast.
func advance() -> void:
	if itinerary.is_empty():
		return
	if index == 2:
		reset()
	elif round_id == network._round_id and not choices.is_empty():
		index += 1
		# The displaced arena becomes the spare, so a winning alternate
		# cannot be offered again immediately. The saved order stays intact.
		itinerary[index] = choices[1 if count(1) > count(0) else 0]
		GameConfig.selected_map_id = itinerary[index]
		clear_ballot()
