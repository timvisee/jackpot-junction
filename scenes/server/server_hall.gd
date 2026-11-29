class_name ServerHall
extends Node
## A dedicated server, GAME.md 9.3a: the hall players come into to see the games being played on
## it and to make one. Each game runs in a process of its own, the game itself started headless as
## a host with nobody at it on a port of its own, see [ServerGame]. The hall starts it, lists it
## while anybody is playing in it, writes down what it says, and forgets it once its process has
## ended, which it does by itself when everybody has left.
##
## A process for each game rather than a scene each in this one: a game is the whole game, its
## autoloads among it, and two sharing a process would hear each other's every kill. The hall
## itself is started without them, see [GameTree], and so names nothing of the game here: whatever
## it names, it loads, and the game's classes bring the rest of the game with them.

## How many people may be looking at the list at once.
const MOST_VISITORS := 32
## How long a new game has to say it is up, in seconds, and how long one that is up may go without
## saying anything before the hall takes it for hung.
const START_WAIT := 20.0
const QUIET_WAIT := 10.0
## Seconds between one look at every game and the next.
const TICK := 1.0
## Frames a second while nobody is at the door, enough to answer a knock or a report within a tenth
## of a second, and while anybody is: quick enough for the round trip their list times to the
## server to be the line's, not the hall's wait for its next frame, see [method
## ServerLink.round_trip].
const IDLE_FPS := 10
const LOOKED_AT_FPS := 60

var args: ServerArgs
var link: ServerLink
## Where the link hangs: a node called Net at the root, the same place a player's screen hangs
## theirs under the [Net] autoload, as a call from one to the other has to.
var home: Node
## [constant START_WAIT] and [constant QUIET_WAIT], unless a test says otherwise.
var start_wait := START_WAIT
var quiet_wait := QUIET_WAIT
## Starts a game's process with the arguments given and returns its id, or -1; says whether one is
## still running; and stops one. The operating system's, unless a test says otherwise.
var launch: Callable = _launch
var running: Callable = OS.is_process_running
var stop: Callable = OS.kill
## Whether the hall sets the frame rate, [constant IDLE_FPS] or [constant LOOKED_AT_FPS]: the
## server's own process does, and a test's is left at its own.
var paced := false

## Every game by its number: its process, port and key, who made it and when, when it was last
## heard, and how it last said it stands.
var _games: Dictionary[int, Dictionary] = {}
var _next_game := 1
var _reports := PacketPeerUDP.new()
## What each visitor gave as their name.
var _visitors: Dictionary[int, String] = {}
var _tick_left := 0.0
## The list as it was last sent, to send it again only when it changes.
var _listed := ""
## The web page a browser reaches the server by, see [ServerWeb], or null where it is off.
var _web: ServerWeb


## Opens the hall on [member args]' port, and the ear its games report to on this machine.
func open() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(args.port, MOST_VISITORS)
	if error != OK:
		return error
	NetLine.compress(peer)
	# Visitors have nothing to say to each other, so none of them is told about the others coming
	# and going, which is all the engine's relay would be doing here.
	var scene := multiplayer as SceneMultiplayer
	if scene != null:
		scene.server_relay = false
	multiplayer.multiplayer_peer = peer
	error = _reports.bind(0, "127.0.0.1")
	if error != OK:
		return error
	link = ServerLink.new()
	link.name = ServerLink.NAME
	link.hall = self
	home.add_child(link)
	var ports := args.game_ports()
	var games := "1 game on port %d" % ports[0]  # NO_TRANSLATE
	if ports.size() > 1:
		games = "%d games on ports %d to %d" % [ports.size(), ports[0], ports[-1]]  # NO_TRANSLATE
	var named := ' "%s"' % args.name if not args.name.is_empty() else ""
	_say(
		(
			"Jackpot Junction %s server%s on port %d, up to %s"  # NO_TRANSLATE
			% [GameVersion.current(), named, args.port, games]
		)
	)
	_say(listening(args.port, IP.get_local_addresses()))
	if not args.password.is_empty():
		_say("Players need the server's password to come in")  # NO_TRANSLATE
		# Its games ask for it too, at their own ports, and read it from the environment they are
		# started in, which they inherit from this one: never on a command line anybody on the
		# machine can list.
		OS.set_environment("JJ_PASSWORD", args.password)
	# The table its games set out until a host's say chooses, GAME.md 3.17, the same way.
	OS.set_environment("JJ_TABLE", args.table)
	_open_web()
	return OK


## Opens the web page a browser reaches the server by, see [ServerWeb], on its TCP port unless that
## is off; a page that will not open is said and let go, the games being what the server is for.
func _open_web() -> void:
	if args.web() <= 0:
		return
	_web = ServerWeb.new()
	var error := _web.open(args.web(), args, listing)
	if error != OK:
		var line := "No web page: could not open TCP port %d: %s"  # NO_TRANSLATE
		_say(line % [args.web(), error_string(error)])
		_web = null
		return
	_say("A web page with the games and how to join is at http://<this address>:%d/" % args.web())


## Where players reach the server, for the log as it starts: it listens on every address of the
## machine, so those are what [param addresses] has, less the ones nobody else can reach it on, the
## machine's own loopback and IPv6's link-local ones. A server behind a router is reached on the
## router's public address, which only the router knows.
static func listening(port: int, addresses: PackedStringArray) -> String:
	var reached: Array[String] = []
	for address: String in addresses:
		var local := address.begins_with("127.") or address in ["::1", "0:0:0:0:0:0:0:1"]
		if not local and not address.to_lower().begins_with("fe80:"):
			reached.append(address)
	var where := "Listening on every address of this machine, UDP port %d" % port  # NO_TRANSLATE
	if reached.is_empty():
		return where + ", and it has no address but its own loopback"  # NO_TRANSLATE
	return "%s: %s" % [where, ServerLog.listed(reached)]


func _exit_tree() -> void:
	if _web != null:
		_web.close()
	for id: int in _games.keys():
		_forget(id, "stopped with the server", true)  # NO_TRANSLATE
	if link != null and is_instance_valid(link):
		link.queue_free()
	_reports.close()
	# Closed now and taken off a frame later, once the link that called through it has gone, see
	# [NetPeer].
	NetPeer.let_go(multiplayer, multiplayer.multiplayer_peer)


## What each game is called and whose it is, and how it stands, as the Play Online screen lists
## it: the way a LAN game found on the network says it, with the port it is played on, see
## [GameList]; its people's colors, its bots and how it is played as the game said them, for its
## row to be drawn the way a Steam game's is, which the hall passes on without naming what says
## them. Only games up and with somebody playing, the ones in the lobby first.
func listing() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for id: int in _games:
		var game := _games[id]
		var state: Dictionary = game["state"]
		if not game["up"] or int(state.get("players", 0)) <= 0:
			continue
		# What the server's page calls a host with no name, and a name to anybody else.
		var host := str(state.get("name", ""))
		host = host if not host.is_empty() else "Host"  # NO_TRANSLATE
		var listed := {
			"id": id,
			"name": host,
			"title": str(state.get("title", "")),
			"map": str(state.get("map", "")),
			"version": GameVersion.current(),
			"port": game["port"],
			"players": int(state.get("players", 0)),
			"most": int(state.get("most", 0)),
			"password": bool(state.get("password", false)),
			"watching": bool(state.get("watching", true)),
			"watch_password": bool(state.get("watch_password", false)),
			"lobby": bool(state.get("lobby", true)),
		}
		if state.has("colors"):
			listed["colors"] = PackedInt32Array(state["colors"])
			listed["bots"] = int(state.get("bots", 0))
			listed["mode"] = str(state.get("mode", ""))
		found.append(listed)
	found.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if a["lobby"] != b["lobby"]:
				return a["lobby"]
			return int(a["id"]) < int(b["id"])
	)
	return found


## How many games are running, up or on their way.
func count() -> int:
	return _games.size()


## Somebody has knocked, [param named], on [param version], and was let in if [param welcome]:
## from Play Online's servers, [param listing], or from LAN games, which found a server where it
## looked for a game. [param locked] is what was wrong with the password they gave, see
## [constant ServerLink.WRONG].
func knocked(
	peer: int, named: String, version: String, welcome: bool, listing := true, locked := ""
) -> void:
	_visitors[peer] = named if not named.is_empty() else "Somebody"  # NO_TRANSLATE
	if not listing:
		var line := "Turned away %s: came from LAN games, looking for a game"  # NO_TRANSLATE
		_say(line % _visitor(peer))
	elif locked == ServerLink.WRONG:
		var wrong := "Turned away %s, from %s: the password was wrong"  # NO_TRANSLATE
		_say(wrong % [_visitor(peer), _address_of(peer)])
	elif locked == ServerLink.NEEDED:
		_say("Asked %s for the password" % _visitor(peer))  # NO_TRANSLATE
	elif not welcome:
		_say("Turned away %s: version %s" % [_visitor(peer), version])  # NO_TRANSLATE


## A connection dropped at the door, or a visitor shown out, see [NetGuard]: said in the log, with
## where it came from.
func dropped(address: String, why: String) -> void:
	_say("Dropped %s: %s" % [address, why])  # NO_TRANSLATE


## Shows [param peer], a visitor who is misbehaving, out: told why, and let go of a moment later.
func show_out(peer: int, why: String) -> void:
	_say("Kicked %s, from %s: %s" % [_visitor(peer), _address_of(peer), why])  # NO_TRANSLATE
	link._shown_out.rpc_id(peer, NetGuard.KICKED)
	get_tree().create_timer(0.5).timeout.connect(
		func() -> void:
			if multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(peer):
				multiplayer.multiplayer_peer.disconnect_peer(peer)
	)


func visitor_came(peer: int) -> void:
	_say("%s is looking at the games, from %s" % [_visitor(peer), _address_of(peer)])  # NO_TRANSLATE
	link._games_are.rpc_id(peer, listing())


func visitor_left(peer: int) -> void:
	if _visitors.has(peer):
		_say("%s left the list" % _visitor(peer))  # NO_TRANSLATE
	_visitors.erase(peer)


## [param peer] asks for a game of their own: started on the first free port, if there is room for
## another, and they are told its port once it says it is up. Only one at a time that nobody plays
## in yet: whoever asks goes into theirs the moment it is up, so a second is not for playing in.
func make_game(peer: int) -> void:
	for id: int in _games:
		var game := _games[id]
		if game["maker"] == peer and int((game["state"] as Dictionary).get("players", 0)) == 0:
			return
	var port := _free_port()
	if port == 0:
		# The log's, in English, NO_TRANSLATE.
		var most := "%d game%s" % [args.games, "" if args.games == 1 else "s"]
		var line := "%s asked for a game, but the server holds %s at once"
		_say(line % [_visitor(peer), most])
		var full := Lang.message_n(
			"The server is full: it holds {count} game at once",
			"The server is full: it holds {count} games at once",
			args.games
		)
		link._not_made.rpc_id(peer, full)
		return
	var id := _next_game
	_next_game += 1
	var key := "%08x%08x" % [randi(), randi()]
	var pid: int = launch.call(_game_args(id, port, key))
	if pid <= 0:
		_say("Could not start game %d for %s" % [id, _visitor(peer)])  # NO_TRANSLATE
		link._not_made.rpc_id(peer, Lang.later("The server could not start a game"))
		return
	var now := Time.get_ticks_msec()
	_games[id] = {
		"port": port,
		"pid": pid,
		"key": key,
		"maker": peer,
		"made": now,
		"heard": now,
		"from": 0,
		"up": false,
		"state": {},
		"making": ServerLink.MAKING_STARTED,
	}
	_say("%s made game %d, on port %d" % [_visitor(peer), id, port])  # NO_TRANSLATE
	link._making.rpc_id(peer, ServerLink.MAKING_STARTED)


func _free_port() -> int:
	if _games.size() >= args.games:
		return 0
	var taken: Array[int] = []
	for id: int in _games:
		taken.append(_games[id]["port"])
	for port: int in args.game_ports():
		if port not in taken:
			return port
	return 0


## What a game is started with: the game itself, headless and saying nothing on its own output,
## since what it has to say comes here and goes in the log, see [ServerGame].
func _game_args(id: int, port: int, key: String) -> PackedStringArray:
	var started := PackedStringArray(["--headless", "--quiet"])
	# Run from the project rather than from an export, the game is the project's.
	if OS.has_feature("editor"):
		started.append_array(["--path", ProjectSettings.globalize_path("res://")])
	var mine := OS.get_cmdline_args()
	var pack := mine.find("--main-pack")
	if pack >= 0 and pack + 1 < mine.size():
		started.append_array(["--main-pack", mine[pack + 1]])
	(
		started
		. append_array(
			[
				"--",
				"--server",
				"--game=%d" % id,  # NO_TRANSLATE
				"--port=%d" % port,  # NO_TRANSLATE
				"--report=%d" % _reports.get_local_port(),  # NO_TRANSLATE
				"--key=%s" % key,  # NO_TRANSLATE
			]
		)
	)
	return started


func _launch(started: PackedStringArray) -> int:
	return OS.create_process(OS.get_executable_path(), started)


func _process(delta: float) -> void:
	_pace()
	if _web != null:
		_web.poll()
	_hear_the_games()
	if link != null and link.guard != null:
		link.guard.watch(delta)
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = TICK
	_look_at_the_games()
	_send_the_list()


## Quick while anybody is connected or knocking, and slow again once nobody is, if [member paced].
func _pace() -> void:
	if not paced:
		return
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var anybody := enet != null and enet.host != null and not enet.host.get_peers().is_empty()
	Engine.max_fps = LOOKED_AT_FPS if anybody else IDLE_FPS


## What the games have said: a line for the log, how far along one being made is, how one stands,
## or that it is over.
func _hear_the_games() -> void:
	var along: Array[int] = []
	while _reports.get_available_packet_count() > 0:
		var said: Variant = bytes_to_var(_reports.get_packet())
		var from := _reports.get_packet_port()
		if not said is Dictionary:
			continue
		var words: Dictionary = said
		var id := int(words.get("game", 0))
		if not _games.has(id) or str(words.get("key", "")) != _games[id]["key"]:
			continue
		var game := _games[id]
		game["heard"] = Time.get_ticks_msec()
		game["from"] = from
		if words.has("log"):
			ServerLog.say("game %d" % id, str(words["log"]))  # NO_TRANSLATE
		if words.has("making") and float(words["making"]) > float(game["making"]):
			game["making"] = float(words["making"])
			if id not in along:
				along.append(id)
		if words.get("state") is Dictionary:
			game["state"] = words["state"]
			if not game["up"]:
				game["up"] = true
				_tell_the_maker(id)
	# Once a frame at most, however many phases a game has got through since the last one.
	for id: int in along:
		if _games.has(id) and not _games[id]["up"]:
			_tell_the_maker_how_far(id)


## The game [param id] is up: whoever asked for it is told where it is, and goes to it.
func _tell_the_maker(id: int) -> void:
	var maker: int = _games[id]["maker"]
	if multiplayer.get_peers().has(maker):
		link._made.rpc_id(maker, _games[id]["port"])


func _tell_the_maker_how_far(id: int) -> void:
	var maker: int = _games[id]["maker"]
	if multiplayer.get_peers().has(maker):
		link._making.rpc_id(maker, _games[id]["making"])


## Every game in turn: told the hall is still here, and forgotten once its process has ended, or it
## never came up, or it has gone quiet.
func _look_at_the_games() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _games.keys():
		var game := _games[id]
		if not running.call(game["pid"]):
			if not game["up"]:
				_let_the_maker_down(id)
			_forget(id, "over" if game["up"] else "ended before it was up")  # NO_TRANSLATE
		elif not game["up"] and now - int(game["made"]) > start_wait * 1000.0:
			_let_the_maker_down(id)
			_forget(id, "never started", true)  # NO_TRANSLATE
		elif game["up"] and now - int(game["heard"]) > quiet_wait * 1000.0:
			_forget(id, "stopped answering", true)  # NO_TRANSLATE
		elif int(game["from"]) > 0:
			_reports.set_dest_address("127.0.0.1", game["from"])
			_reports.put_packet(var_to_bytes({"alive": true}))


## Whoever asked for game [param id] is told it could not be made, if they are still here to hear
## it.
func _let_the_maker_down(id: int) -> void:
	var maker: int = _games[id]["maker"]
	if multiplayer.get_peers().has(maker):
		link._not_made.rpc_id(maker, Lang.later("The server could not start a game"))


func _forget(id: int, why: String, stopping := false) -> void:
	if stopping:
		stop.call(_games[id]["pid"])
	_games.erase(id)
	_say("Game %d is %s" % [id, why] if why == "over" else "Game %d %s" % [id, why])  # NO_TRANSLATE


func _send_the_list() -> void:
	var now := listing()
	var said := str(now)
	if said == _listed:
		return
	_listed = said
	# To each visitor still connected: one that has just gone is still counted until the wire says
	# so, and a word to it is an error for nothing.
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	for peer: int in multiplayer.get_peers():
		var connection := enet.get_peer(peer) if enet != null else null
		if connection != null and connection.get_state() == ENetPacketPeer.STATE_CONNECTED:
			link._games_are.rpc_id(peer, now)


func _visitor(peer: int) -> String:
	return _visitors.get(peer, "Somebody")  # NO_TRANSLATE: the log's.


func _address_of(peer: int) -> String:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var connection := enet.get_peer(peer) if enet != null else null
	return connection.get_remote_address() if connection != null else "somewhere"


## A line for the server's log, which is in English whatever the machine speaks, GAME.md 10.9.
func _say(text: String) -> void:
	ServerLog.say("server", text)
