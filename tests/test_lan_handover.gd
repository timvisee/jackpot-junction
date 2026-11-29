extends GdUnitTestSuite
## A game hosted at a player's machine off Steam handed to a new host as its host goes, GAME.md
## 10.8 and 9.3: whether a game is hosted at an address yet; who the host says hosts after it, at
## which address and from what; the first in line taking it on as the host goes, over a real
## connection; everybody else asking at its address and following it in once a game answers; the
## next in line taking it on when nobody does; and the game it is taken on as, its password kept.
## A host gone quiet rather than hanging up asked after at its own address first: still answering,
## it was this machine's connection that went. Over ENet on this machine.

const FreePorts := preload("res://tests/free_ports.gd")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")

var port := 0
var _host_root: Node
var _client_root: Node
var _handover: HostHandover
var _went: Array[MatchConfig] = []
var _gave_up: Array[String] = []


## Stands in for [HostHandover] at Make host: what it was handed down.
class HandedDown:
	extends Node
	var got: Array = []

	func hand_down(line: Array, port: int, plan: String) -> void:
		got = [line, port, plan]


func before_test() -> void:
	port = FreePorts.take()
	_host_root = auto_free(Node.new())
	_host_root.name = "HostRoot"
	add_child(_host_root)
	_client_root = auto_free(Node.new())
	_client_root.name = "ClientRoot"
	add_child(_client_root)
	get_tree().set_multiplayer(SceneMultiplayer.new(), _host_root.get_path())
	get_tree().set_multiplayer(SceneMultiplayer.new(), _client_root.get_path())
	_went.clear()
	_gave_up.clear()
	_handover = HostHandover.new()
	_handover.go_on = func(config: MatchConfig) -> void: _went.append(config)
	_handover.play_on = func(config: MatchConfig) -> void: _went.append(config)
	_handover.give_up_to = func(why: String) -> void: _gave_up.append(why)
	add_child(_handover)


func after_test() -> void:
	_handover.free()
	get_tree().set_multiplayer(null, _host_root.get_path())
	get_tree().set_multiplayer(null, _client_root.get_path())
	Game.pending_config = null


func _until(done: Callable, most: int) -> void:
	var waited := 0
	while not done.call() and waited < most:
		await await_millis(25)
		waited += 25


func _quick_rules() -> MatchRules:
	var rules: MatchRules = load("res://data/match/default.tres").duplicate()
	rules.countdown = 0.1
	rules.lives = 1
	rules.duration = 60.0
	return rules


## A game hosted here on [member port], a match in it with a bot.
func _a_host() -> NetSession:
	var host_match: Match = auto_free(MATCH_SCENE.instantiate())
	host_match.name = "Match"
	host_match.rules = _quick_rules()
	host_match.with_hud = false
	host_match.offer_size = 0
	_host_root.add_child(host_match)
	var inputs: Array[KartInput] = [PlayerInput.new(DeviceInput.KEYBOARD), BotInput.new()]
	host_match.start(inputs, 23)
	var host: NetSession = auto_free(NetSession.new())
	host.name = "Session"
	host.match_node = host_match
	_host_root.add_child(host)
	assert_int(host.host(port)).is_equal(OK)
	return host


## A client of it, seated, knocking with [param password], under [param root], the test's own
## client's unless another is given.
func _a_client(password := "", root: Node = null) -> NetSession:
	if root == null:
		root = _client_root
	var client_match: Match = auto_free(MATCH_SCENE.instantiate())
	client_match.name = "Match"
	client_match.rules = _quick_rules()
	client_match.with_hud = false
	root.add_child(client_match)
	client_match.start_puppet()
	var client: NetSession = auto_free(NetSession.new())
	client.name = "Session"
	client.match_node = client_match
	client.local_input = KartInput.new()
	client.password = password
	root.add_child(client)
	assert_int(client.join("127.0.0.1", port)).is_equal(OK)
	await _until(func() -> bool: return client.local_slot >= 0, 12000)
	return client


## A game is found at its address once it is hosted there, and not at a port nobody hosts on: one
## held here by a socket that answers nothing, so no suite running beside this one can host there
## meanwhile, which a port only free when it was dealt let one do under load.
func test_asking_whether_a_game_is_up() -> void:
	var host := _a_host()
	var probe := HostProbe.new("127.0.0.1", port)
	await _until(
		func() -> bool:
			probe.poll()
			return probe.reached or probe.failed,
		6000
	)
	assert_bool(probe.reached).is_true()
	var silent := PacketPeerUDP.new()
	var held := FreePorts.take()
	assert_int(silent.bind(held, "127.0.0.1")).is_equal(OK)
	var nobody := HostProbe.new("127.0.0.1", held)
	await _until(
		func() -> bool:
			nobody.poll()
			return nobody.reached or nobody.failed,
		8000
	)
	silent.close()
	assert_bool(nobody.reached).is_false()
	assert_bool(HostProbe.new("", port).failed).is_true()
	host.free()


## The host tells every player who hosts after it, at the address it reaches them at, on which port,
## from what and who it is; and as the host goes, the first in line, this one, takes the game on.
func test_the_first_in_line_takes_it_on() -> void:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	host.door.password = "secret"
	var client: NetSession = await _a_client("secret")
	await _until(func() -> bool: return not client.host_controls.succession.is_empty(), 4000)
	var line := client.host_controls.succession
	assert_int(line.size()).is_equal(1)
	assert_int(int(line[0]["peer"])).is_equal(client.multiplayer.get_unique_id())
	assert_str(str(line[0]["address"])).is_equal("127.0.0.1")
	assert_int(client.host_controls.succession_port).is_equal(port)
	var plan: Dictionary = JSON.parse_string(client.host_controls.succession_plan)
	assert_str(str(plan["door"]["password"])).is_equal("secret")
	assert_str(client.host_controls.succession_host).is_not_empty()
	# The host goes, hanging up, heard from just before: the connection drops, and this player
	# hosts the game next, the room as the old host had it and its password kept.
	await _until(func() -> bool: return client.ping.heard_lately(), 2000)
	assert_bool(client.ping.heard_lately()).is_true()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.online = "join"
	Game.pending_config.address = "127.0.0.1"
	Game.pending_config.port = port
	host.multiplayer.multiplayer_peer.close()
	await _until(func() -> bool: return not _went.is_empty(), 6000)
	assert_int(_went.size()).is_equal(1)
	assert_str(_went[0].online).is_equal("host")
	assert_bool(_went[0].rehost).is_true()
	assert_bool(_went[0].steam).is_false()
	assert_int(_went[0].port).is_equal(port)
	assert_str(_went[0].password).is_equal("secret")
	assert_bool(client.host_controls.succession.is_empty()).is_false()
	# Told so as the dialog goes, on a word of its own that takes nothing and goes by itself.
	assert_bool(_handover.banner.visible).is_true()
	assert_bool(_handover.dialog.visible).is_false()


## Everybody in a game a player hosts off Steam is told who is in it and who hosts it, and offered
## the list on their pause menu; a player at a dedicated server's game is not, its host the server.
func test_everybody_sees_who_hosts() -> void:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	var client: NetSession = await _a_client()
	var told := func() -> bool: return not client.host_controls.guests().is_empty()
	await _until(told, 4000)
	var hosts := client.host_controls.guests().filter(
		func(guest: Dictionary) -> bool: return bool(guest.get("host", false))
	)
	assert_int(hosts.size()).is_equal(1)
	assert_bool(ManagePlayers.offered(client, false)).is_true()
	Game.pending_config.server = "a server"
	assert_bool(ManagePlayers.offered(client, false)).is_false()
	host.free()


## Each machine's driver license goes round, GAME.md 10.8: a client's to the host once it is seated,
## kept on its first seat, and the host's with the rest of who is in the game to the client; nobody
## is shown their own. Both ends share one profile here, so both are licensed alike.
func test_licenses_go_round() -> void:
	var kept := Game.settings.profile
	Game.settings.profile = Profile.new()
	Game.settings.license_number = "K-1"
	Game.settings.license_holder = "Ann"
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	var client: NetSession = await _a_client()
	var mine := client.local_slot
	await _until(func() -> bool: return not host.host_controls._licenses.is_empty(), 4000)
	assert_str(str(host.host_controls.license_of(mine).get("number", ""))).is_equal("K-1")
	var told := func() -> bool: return not client.host_controls.license_of(0).is_empty()
	await _until(told, 4000)
	assert_str(str(client.host_controls.license_of(0).get("name", ""))).is_equal("Ann")
	assert_dict(client.host_controls.license_of(mine)).is_empty()
	assert_dict(host.host_controls.license_of(0)).is_empty()
	host.free()
	Game.settings.profile = kept


## Somebody watching, let in without the password, is told who hosts next but not the password.
func test_watchers_are_not_told_the_password() -> void:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	host.door.password = "secret"
	host.door.watchers_need_password = false
	var client_match: Match = auto_free(MATCH_SCENE.instantiate())
	client_match.name = "Match"
	client_match.rules = _quick_rules()
	client_match.with_hud = false
	_client_root.add_child(client_match)
	client_match.start_puppet()
	var watcher: NetSession = auto_free(NetSession.new())
	watcher.name = "Session"
	watcher.match_node = client_match
	watcher.watching = true
	_client_root.add_child(watcher)
	assert_int(watcher.join("127.0.0.1", port)).is_equal(OK)
	var told := func() -> bool: return not watcher.host_controls.succession_plan.is_empty()
	await _until(told, 8000)
	var plan: Dictionary = JSON.parse_string(watcher.host_controls.succession_plan)
	assert_bool((plan["door"] as Dictionary).has("password")).is_false()
	assert_int(watcher.host_controls.succession_port).is_equal(port)
	host.free()


## Make host off Steam: the player made host put first in line, everybody told so before the game
## is handed down to them, from the room as it is, its password with it.
func test_make_host_hands_it_down() -> void:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	host.door.password = "secret"
	var client: NetSession = await _a_client("secret")
	await _until(func() -> bool: return not client.host_controls.succession.is_empty(), 4000)
	_handover.remove_from_group(HostHandover.GROUP)
	var stub: HandedDown = auto_free(HandedDown.new())
	stub.add_to_group(HostHandover.GROUP)
	add_child(stub)
	var peer := client.multiplayer.get_unique_id()
	# During a map as anywhere else: at once.
	host.in_arena = true
	host.host_controls.hand_on(peer)
	assert_int(stub.got.size()).is_equal(3)
	assert_int(int((stub.got[0] as Array)[0]["peer"])).is_equal(peer)
	assert_int(int(stub.got[1])).is_equal(port)
	var plan: Dictionary = JSON.parse_string(str(stub.got[2]))
	assert_str(str(plan["door"]["password"])).is_equal("secret")
	# Told before it was handed down: the order as of now has gone to the client already.
	assert_str(str(host.host_controls._succession_told.get(peer, ""))).contains(str(peer))
	# With a secret of its own, sent to it alone, which only the proof of goes down the line, for
	# the new host to know it by as it comes back.
	await _until(func() -> bool: return not client.host_controls.rejoin_token.is_empty(), 4000)
	var secret := client.host_controls.rejoin_token
	assert_int(secret.length()).is_equal(32)
	assert_str(str((stub.got[0] as Array)[0]["proof"])).is_equal(secret.sha256_text())
	assert_str(str(stub.got)).not_contains(secret)
	assert_str(host.host_controls.rejoin_token).is_not_empty()
	assert_str(host.host_controls.rejoin_token).is_not_equal(secret)
	# And that the host's players play on, for their karts to be kept for them.
	var proof := host.host_controls.rejoin_token.sha256_text()
	var stays := func() -> bool:
		for guest: Dictionary in client.host_controls.guests():
			if guest.has("stays") and str(guest.get("proof", "")) == proof:
				return true
		return false
	await _until(stays, 4000)
	assert_bool(stays.call()).is_true()
	host.free()


## The one in line is somebody else: asked at their address until a game answers there, and
## followed in as the player this one was; nobody answering, the next in line, this one, takes it
## on.
func test_following_down_the_line() -> void:
	var host := _a_host()
	_handover._kind = HostHandover.Kind.LAN
	_handover._me = 9
	_handover._password = "secret"
	_handover._port = port
	_handover._line = [{"peer": 5, "address": "127.0.0.1", "name": "Bo"}]
	await _until(func() -> bool: return not _went.is_empty(), 6000)
	assert_str(_handover.dialog._line.text).is_equal("Migrating host to Bo...")
	assert_int(_went.size()).is_equal(1)
	assert_str(_went[0].online).is_equal("join")
	assert_str(_went[0].address).is_equal("127.0.0.1")
	assert_int(_went[0].port).is_equal(port)
	assert_str(_went[0].password).is_equal("secret")
	assert_int(_went[0].was_peer).is_equal(9)
	host.free()
	# Nobody answering at the first in line: past their wait, the next, this one, hosts.
	_went.clear()
	_handover._kind = HostHandover.Kind.LAN
	_handover._me = 9
	_handover._line = [
		{"peer": 5, "address": "127.0.0.1", "name": "Bo"},
		{"peer": 9, "address": "127.0.0.1", "name": "Ann"},
	]
	_handover._port = FreePorts.take()
	_handover._stage = 0
	_handover._stage_left = 0.3
	await _until(func() -> bool: return not _went.is_empty(), 6000)
	assert_int(_went.size()).is_equal(1)
	assert_str(_went[0].online).is_equal("host")
	# Nobody left in line at all: the game is over.
	_handover._kind = HostHandover.Kind.LAN
	_handover._line = []
	await await_millis(100)
	assert_array(_gave_up).has_size(1)


## A host whose knocks stop, its connection still standing as a hung game's or a cut-off machine's
## does for a while: found gone a few seconds later, the connection put down and the game handed
## over, the dialog up, rather than played on until the connection gives up. Here the old host is
## still there when asked after, so it was this machine's connection. A long frame here is not
## counted as the host's silence; and at a dedicated server's game, whose host is the server and
## which is never handed over, the connection keeps its own patience, the player told meanwhile that
## the host has gone quiet.
func test_a_host_gone_quiet_is_found_gone() -> void:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	var client: NetSession = await _a_client()
	await _until(func() -> bool: return not client.host_controls.succession.is_empty(), 4000)
	await _until(func() -> bool: return client.ping.heard_lately(), 2000)
	Game.pending_config.online = "join"
	Game.pending_config.address = "127.0.0.1"
	Game.pending_config.server = "a server"
	var stopped := NetPing.gone_after() * 1000.0 + 600.0
	host.ping.process_mode = Node.PROCESS_MODE_DISABLED
	await await_millis(roundi(stopped))
	assert_int(client.multiplayer.multiplayer_peer.get_connection_status()).is_equal(
		MultiplayerPeer.CONNECTION_CONNECTED
	)
	assert_bool(_handover.is_handing_over()).is_false()
	# The player told meanwhile, the seconds counting, and no longer once the host knocks again.
	_handover.lost_line.follow(client)
	assert_bool(_handover.lost_line.visible).is_true()
	assert_str(_handover.lost_line._time.text).is_equal("%d s" % floori(client.ping.quiet_for()))
	host.ping.process_mode = Node.PROCESS_MODE_INHERIT
	await _until(func() -> bool: return client.ping.heard_lately(), 2000)
	_handover.lost_line.follow(client)
	assert_bool(_handover.lost_line.visible).is_false()
	client.ping._listen(client, 10.0)
	assert_float(client.ping._quiet).is_less(NetPing.gone_after())
	Game.pending_config.server = ""
	host.ping.process_mode = Node.PROCESS_MODE_DISABLED
	var since := Time.get_ticks_msec()
	var taken := func() -> bool: return _handover.is_handing_over() or not _gave_up.is_empty()
	await _until(taken, roundi(stopped))
	assert_bool(taken.call()).is_true()
	var took := Time.get_ticks_msec() - since
	assert_int(took).is_between(roundi(NetPing.gone_after() * 1000.0) - 300, roundi(stopped))
	assert_int(client.multiplayer.multiplayer_peer.get_connection_status()).is_equal(
		MultiplayerPeer.CONNECTION_DISCONNECTED
	)
	# The old host asked after, which answers at once on this machine.
	await _until(func() -> bool: return not _gave_up.is_empty(), 6000)
	assert_array(_gave_up).contains_exactly([HostHandover.LOST])
	host.free()


## The host gone quiet, not heard from as the connection went: asked after at its own address
## first. A game still answering there means it was this machine's connection that went, and it is
## out of the game; nobody answering, the game goes down the line, this machine first in it.
func test_asking_after_a_quiet_host() -> void:
	var host := _a_host()
	_handover._kind = HostHandover.Kind.LAN
	_handover._me = 9
	_handover._port = FreePorts.take()
	_handover._line = [{"peer": 9, "address": "127.0.0.1", "name": "Ann"}]
	_handover._old_address = "127.0.0.1"
	_handover._old_port = port
	_handover._asking_old = true
	await _until(func() -> bool: return not _gave_up.is_empty(), 6000)
	assert_array(_gave_up).contains_exactly([HostHandover.LOST])
	assert_array(_went).is_empty()
	host.free()
	# Its game gone from there too: this machine, first in line, takes it on.
	_handover._kind = HostHandover.Kind.LAN
	_handover._line = [{"peer": 9, "address": "127.0.0.1", "name": "Ann"}]
	_handover._old_port = FreePorts.take()
	_handover._asking_old = true
	await _until(func() -> bool: return not _went.is_empty(), 9000)
	assert_int(_went.size()).is_equal(1)
	assert_str(_went[0].online).is_equal("host")
	assert_bool(_handover._asking_old).is_false()


## The game a new host off Steam takes on: the old host's match and door, its password with it.
func test_the_game_taken_on() -> void:
	var config := MatchConfig.new()
	config.duration = 180.0
	var door := NetDoor.new()
	door.password = "secret"
	door.max_players = 6
	var plan := MatchResume.plan_of(config, door, -1, true)
	var taken := HostHandover.line_config(plan, 7790)
	assert_str(taken.online).is_equal("host")
	assert_int(taken.port).is_equal(7790)
	assert_float(taken.duration).is_equal(180.0)
	assert_str(taken.password).is_equal("secret")
	assert_int(int(taken.door_plan["max_players"])).is_equal(6)
	assert_bool(taken.rehost).is_true()
	# A Steam game's plan says no password.
	var steam := JSON.parse_string(MatchResume.plan_of(config, door, 1)) as Dictionary
	assert_bool((steam["door"] as Dictionary).has("password")).is_false()
	var follow := HostHandover.follow_config("10.0.0.7", 7790, "secret", 4, true, "mine")
	assert_bool(follow.watching).is_true()
	assert_int(follow.was_peer).is_equal(4)
	assert_str(follow.was_token).is_equal("mine")


## Nobody but the host hands the game over, GAME.md 10.8. A client asking a player's host to make it
## host is not heard; one telling the host, or another client through it, that it hosts next is not
## believed, the host passing nothing on from one client to another; and nothing is handed down.
func test_no_client_hands_the_game_over() -> void:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	assert_bool((host.multiplayer as SceneMultiplayer).server_relay).is_false()
	var honest: NetSession = await _a_client()
	var other: Node = auto_free(Node.new())
	other.name = "OtherRoot"
	add_child(other)
	get_tree().set_multiplayer(SceneMultiplayer.new(), other.get_path())
	var bad: NetSession = await _a_client("", other)
	var both := func() -> bool: return honest.host_controls.succession.size() == 2
	await _until(both, 4000)
	assert_int(honest.host_controls.succession.size()).is_equal(2)
	_handover.remove_from_group(HostHandover.GROUP)
	var stub: HandedDown = auto_free(HandedDown.new())
	stub.add_to_group(HostHandover.GROUP)
	add_child(stub)
	var me := bad.multiplayer.get_unique_id()
	var fake := [{"peer": me, "address": "10.0.0.66", "name": "Mallory", "seats": {}}]
	bad.host_controls._make_host.rpc_id(1, me)
	bad.host_controls._succession_is.rpc_id(1, fake, port + 1, "{}", "Mallory")
	var to := honest.multiplayer.get_unique_id()
	bad.host_controls._succession_is.rpc_id(to, fake, port + 1, "{}", "Mallory")
	await await_millis(600)
	assert_array(stub.got).is_empty()
	assert_bool(host.is_host).is_true()
	assert_array(host.host_controls.succession).is_empty()
	assert_int(honest.host_controls.succession_port).is_equal(port)
	assert_int(honest.host_controls.succession.size()).is_equal(2)
	for each: Dictionary in honest.host_controls.succession:
		assert_str(str(each["name"])).is_not_equal("Mallory")
	host.free()
	get_tree().set_multiplayer(null, other.get_path())


## A host listening for its players, GAME.md 10.8: one that hangs up is gone; one that goes quiet,
## crashed or cut off, is lost once the connection lets go of it, still listened for; and once none
## has answered for as long as they wait for the host, the host takes it that it is the one cut
## off. Written off, nobody is listened for until they answer again.
func test_a_host_hears_its_players_go_quiet() -> void:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	var client: NetSession = await _a_client()
	var other: Node = auto_free(Node.new())
	other.name = "OtherRoot"
	add_child(other)
	get_tree().set_multiplayer(SceneMultiplayer.new(), other.get_path())
	var leaving: NetSession = await _a_client("", other)
	await _until(func() -> bool: return host.ping._round_trips.size() == 2, 3000)
	assert_int(host.ping.listened_for()).is_equal(2)
	assert_bool(host.ping.cut_off()).is_false()
	# Hung up: gone, not lost.
	leaving.free()
	await _until(func() -> bool: return host.multiplayer.get_peers().size() == 1, 3000)
	assert_dict(host.ping._lost).is_empty()
	assert_int(host.ping.listened_for()).is_equal(1)
	# Gone quiet: its machine says nothing more, the connection left standing as a crash leaves it.
	var peer := client.multiplayer.get_unique_id()
	var held := client.multiplayer
	client.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().set_multiplayer(SceneMultiplayer.new(), _client_root.get_path())
	var since := Time.get_ticks_msec()
	var gone := roundi(NetPing.gone_after() * 1000.0)
	await _until(func() -> bool: return host.ping.cut_off(), gone + 3000)
	assert_bool(host.ping.cut_off()).is_true()
	assert_int(Time.get_ticks_msec() - since).is_greater_equal(gone - 300)
	assert_int(host.ping.listened_for()).is_equal(1)
	await _until(func() -> bool: return host.multiplayer.get_peers().is_empty(), 15000)
	assert_bool(host.ping._lost.has(peer)).is_true()
	assert_int(host.ping.listened_for()).is_equal(1)
	assert_bool(host.ping.cut_off()).is_true()
	host.ping.write_off()
	assert_int(host.ping.listened_for()).is_equal(0)
	assert_bool(host.ping.cut_off()).is_false()
	assert_object(held).is_not_null()
	host.free()
	get_tree().set_multiplayer(null, other.get_path())


## A host and one client, the host remembering who it named next and then deaf to them, as though
## its own connection were cut: [param others] more machines lost besides. The client here is not
## the one cut off, and never takes its host for gone, as at a dedicated server's game.
func _a_cut_off_host(others := 0) -> NetSession:
	var host := _a_host()
	Game.pending_config = MatchConfig.new()
	Game.pending_config.port = port
	Game.pending_config.server = "never handed over"
	var client: NetSession = await _a_client()
	await _until(func() -> bool: return not host.ping._round_trips.is_empty(), 3000)
	_handover._listen_to_players(host, CutOffLook.REMEMBER_EVERY)
	assert_int(_handover._cut.line.size()).is_equal(1)
	assert_int(int(_handover._cut.line[0]["peer"])).is_equal(client.multiplayer.get_unique_id())
	assert_int(_handover._cut.port).is_equal(port)
	host.ping.process_mode = Node.PROCESS_MODE_DISABLED
	for lost: int in others:
		host.ping._lost[1000 + lost] = true
	host.ping._deaf = NetPing.gone_after()
	_handover._listen_to_players(host, 0.0)
	return host


## A host that hears none of its players while one of them was named to host next says so at the
## top of the screen and looks for the game, its room going on meanwhile, nothing stopped and no
## dialog up till the game is found; with one other machine all it could lose, which may as well
## have crashed, it plays on a few seconds later, rather than be thrown out of its own game.
func test_a_cut_off_host_plays_on_alone() -> void:
	var host: NetSession = await _a_cut_off_host()
	assert_bool(_handover.is_handing_over()).is_true()
	await _until(func() -> bool: return _handover.lost_line.visible, 500)
	assert_bool(_handover.dialog.visible).is_false()
	assert_dict(_handover._stopped).is_empty()
	assert_bool(_handover.lost_line.visible).is_true()
	assert_str(_handover.lost_line._words.text).is_equal(LostHostLine.CUT_WORDS)
	assert_bool(_handover._alone).is_true()
	# Its own address is not asked, where its own game answers.
	await await_millis(roundi(HostHandover.LOOK_ALONE * 1000.0) - 1000)
	assert_bool(_handover.is_handing_over()).is_true()
	await _until(func() -> bool: return not _handover.is_handing_over(), 2000)
	assert_bool(_handover.is_handing_over()).is_false()
	assert_bool(_handover.dialog.visible).is_false()
	await _until(func() -> bool: return not _handover.lost_line.visible, 500)
	assert_bool(_handover.lost_line.visible).is_false()
	assert_array(_went).is_empty()
	assert_array(_gave_up).is_empty()
	# Nobody listened for any longer, so it is not taken for cut off again.
	assert_int(host.ping.listened_for()).is_equal(0)
	assert_bool(host.ping.cut_off()).is_false()
	host.free()


## A cut-off host whose players answer again plays on where it stopped; with nothing heard and
## nothing found in time, among several machines lost, the game is over for it. With nobody named
## to host next, nobody could have taken the game on, and it plays on.
func test_a_cut_off_host_heard_again_or_not() -> void:
	var host: NetSession = await _a_cut_off_host(1)
	assert_bool(_handover._alone).is_false()
	host.ping.process_mode = Node.PROCESS_MODE_INHERIT
	await _until(func() -> bool: return not _handover.is_handing_over(), 3000)
	assert_bool(_handover.is_handing_over()).is_false()
	assert_dict(host.ping._lost).is_empty()
	assert_array(_gave_up).is_empty()
	# Deaf again, and this time nothing comes back.
	host.ping.process_mode = Node.PROCESS_MODE_DISABLED
	host.ping._lost[1000] = true
	host.ping._deaf = NetPing.gone_after()
	_handover._listen_to_players(host, 0.0)
	assert_bool(_handover.is_handing_over()).is_true()
	_handover._waited = HostHandover.CUT_GIVE_UP - 0.1
	await _until(func() -> bool: return not _gave_up.is_empty(), 2000)
	assert_array(_gave_up).contains_exactly([HostHandover.LOST])
	assert_array(_went).is_empty()
	# Nobody named.
	_handover._cut.line = []
	host.ping._deaf = NetPing.gone_after()
	_handover._listen_to_players(host, 0.0)
	assert_bool(_handover.is_handing_over()).is_false()
	assert_bool(host.ping.cut_off()).is_false()
	host.free()


## A cut-off host finds the game gone on without it at the address of the one it named, and
## follows it in there, as the player it was.
func test_a_cut_off_host_follows_its_game() -> void:
	var host: NetSession = await _a_cut_off_host()
	var elsewhere := FreePorts.take()
	var taken := ENetMultiplayerPeer.new()
	assert_int(taken.create_server(elsewhere)).is_equal(OK)
	NetLine.compress(taken)
	# Their machine at another port of this one, which is not asked otherwise.
	_handover._cut._own = PackedStringArray()
	_handover._cut.port = elsewhere
	var named := str(_handover._cut.line[0]["name"])
	await _until(
		func() -> bool:
			taken.poll()
			return not _went.is_empty(),
		3000
	)
	assert_int(_went.size()).is_equal(1)
	assert_str(_went[0].online).is_equal("join")
	assert_str(_went[0].address).is_equal("127.0.0.1")
	assert_int(_went[0].port).is_equal(elsewhere)
	assert_int(_went[0].was_peer).is_equal(1)
	assert_bool(_handover.is_handing_over()).is_false()
	assert_str(_handover.dialog._line.text).is_equal("Migrating host to %s..." % named)
	taken.close()
	host.free()
