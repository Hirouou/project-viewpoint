extends Node
## Lobby / connection layer. The host phone runs the simulation; friends on the
## same Wi-Fi find it automatically through a UDP broadcast, or type its IP.

signal players_changed
signal joined
signal join_failed
signal host_lost
signal game_started(mission: int)
signal peer_ready(id: int)

const PORT := 24890
const DISC_PORT := 24891
const MAX_PLAYERS := 4
const HAT_COLORS := [Color(0.55, 0.16, 0.1), Color(0.33, 0.38, 0.22), Color(0.25, 0.3, 0.38), Color(0.62, 0.48, 0.16)]

var my_name := "Tanquista"
var players := {}  # peer id -> {name, idx}
var found := {}  # ip -> {name, count, time}
var in_game := false

var _peer: ENetMultiplayerPeer
var _bcast: PacketPeerUDP
var _listen: PacketPeerUDP
var _bcast_t := 0.0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _reset(); join_failed.emit())
	multiplayer.server_disconnected.connect(func(): _reset(); host_lost.emit())


func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


func local_ips() -> Array:
	var out := []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			out.append(ip)
	return out


func host() -> int:
	_reset()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(PORT, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = _peer
	players = {1: {"name": my_name, "idx": 0}}
	_bcast = PacketPeerUDP.new()
	_bcast.set_broadcast_enabled(true)
	_bcast.set_dest_address("255.255.255.255", DISC_PORT)
	players_changed.emit()
	return OK


func solo() -> void:
	_reset()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players = {1: {"name": my_name, "idx": 0}}


func join(ip: String) -> int:
	_reset()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = _peer
	return OK


func start_listening() -> void:
	if _listen:
		return
	_listen = PacketPeerUDP.new()
	if _listen.bind(DISC_PORT) != OK:
		_listen = null


func stop_listening() -> void:
	if _listen:
		_listen.close()
		_listen = null


func leave() -> void:
	_reset()


func _reset() -> void:
	in_game = false
	if _bcast:
		_bcast.close()
		_bcast = null
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players = {}


func _process(delta: float) -> void:
	if _bcast and is_host() and not in_game:
		_bcast_t -= delta
		if _bcast_t <= 0.0:
			_bcast_t = 1.0
			var msg := "FORNALHA|%s|%d" % [my_name.replace("|", " "), players.size()]
			_bcast.put_packet(msg.to_utf8_buffer())
	if _listen:
		while _listen.get_available_packet_count() > 0:
			var pkt := _listen.get_packet().get_string_from_utf8()
			var ip := _listen.get_packet_ip()
			var parts := pkt.split("|")
			if parts.size() == 3 and parts[0] == "FORNALHA":
				found[ip] = {"name": parts[1], "count": int(parts[2]), "time": Time.get_ticks_msec()}
		for ip in found.keys():
			if Time.get_ticks_msec() - found[ip].time > 4000:
				found.erase(ip)


func _on_connected() -> void:
	_register.rpc_id(1, my_name)
	joined.emit()


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if is_host() and players.has(id):
		players.erase(id)
		_sync_players.rpc(players)
		players_changed.emit()


@rpc("any_peer", "reliable")
func _register(pname: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if in_game or players.size() >= MAX_PLAYERS:
		_kick.rpc_id(id, "Partida cheia ou já começou")
		return
	var used := []
	for p in players.values():
		used.append(p.idx)
	var idx := 0
	while idx in used:
		idx += 1
	players[id] = {"name": pname.substr(0, 16), "idx": idx}
	_sync_players.rpc(players)
	players_changed.emit()


@rpc("authority", "reliable")
func _sync_players(p: Dictionary) -> void:
	players = p
	players_changed.emit()


@rpc("authority", "reliable")
func _kick(_why: String) -> void:
	_reset()
	join_failed.emit()


func start_game(mission: int) -> void:
	if not is_host():
		return
	in_game = true
	_begin.rpc(mission)
	_begin(mission)


@rpc("authority", "reliable")
func _begin(mission: int) -> void:
	in_game = true
	game_started.emit(mission)


## Phones report in once their city is built; the host waits for them.
@rpc("any_peer", "reliable")
func im_ready() -> void:
	peer_ready.emit(multiplayer.get_remote_sender_id())


func hat_color(id: int) -> Color:
	if players.has(id):
		return HAT_COLORS[int(players[id].idx) % HAT_COLORS.size()]
	return HAT_COLORS[0]


## Pick a post in the lobby. The host has the last word on clashes.
func choose_post(p: String) -> void:
	if is_host():
		_set_post(my_id(), p)
	else:
		_ask_post.rpc_id(1, p)


@rpc("any_peer", "reliable")
func _ask_post(p: String) -> void:
	if is_host():
		_set_post(multiplayer.get_remote_sender_id(), p)


func _set_post(id: int, p: String) -> void:
	if not players.has(id) or not p in ["mot", "ati", "cap", "fog"]:
		return
	for o in players:
		if o != id and players[o].get("post", "") == p:
			return
	players[id].post = p
	if multiplayer.get_peers().size() > 0:
		_sync_players.rpc(players)
	players_changed.emit()


func pname(id: int) -> String:
	return players[id].name if players.has(id) else "?"
