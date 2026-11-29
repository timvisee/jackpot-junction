extends GdUnitTestSuite
## A Steam game handed to a new host as its host goes, GAME.md 10.8: what the host keeps in the
## lobby for the next host to take the game on with; a player whose host went waiting for the next
## and following them in, or hosting the game themselves when Steam made them its owner or the host
## named them next; the lobby kept the whole way, and coming to the new host in the end; giving up;
## the lobby handed on by Make host; a host lost without a word found gone within seconds; and a
## host whose game went on without it following it. Steam here is always [FakeSteam], and a
## connection over Steam is ENet's on this machine.

const FreePorts := preload("res://tests/free_ports.gd")
const OLD_HOST := 76561197960287931
const NEXT := 76561197960287932

var _fake: FakeSteam
var _handover: HostHandover
var _went: Array[MatchConfig] = []
var _gave_up: Array[String] = []
## Where a host and a client of their own talk side by side, in a test that has them.
var _roots: Array[Node] = []


func before_test() -> void:
	_fake = FakeSteam.new()
	Store.steam = SteamStore.new(_fake)
	Store.steam.start(3141590)
	_handover = HostHandover.new()
	_handover.go_on = func(config: MatchConfig) -> void: _went.append(config)
	_handover.give_up_to = func(why: String) -> void: _gave_up.append(why)
	add_child(_handover)
	_went.clear()
	_gave_up.clear()


func after_test() -> void:
	_handover.free()
	if Net.session != null:
		Net.close()
	for root: Node in _roots:
		get_tree().set_multiplayer(null, root.get_path())
	_roots.clear()
	SteamStore.loopback_port = 0
	Store.steam = null
	Game.pending_config = null


## A plan the old host kept in its lobby: a quick match of 3 minutes, bots making up four, the
## door of a game called Friday Karts for six, open to anyone.
func _plan() -> String:
	var config := MatchConfig.new()
	config.duration = 180.0
	config.make_up = MatchConfig.MAKE_UP
	config.quick_play = true
	config.final_hand = true
	var door := NetDoor.new()
	door.title = "Friday Karts"
	door.max_players = 6
	door.password = "secret"
	return MatchResume.plan_of(config, door, SteamLobby.Who.ANYONE)


## A client of the old host's game, in its lobby, with the plan in it.
func _a_client() -> NetSession:
	var data := {
		SteamLobby.GAME_KEY: SteamLobby.GAME, SteamLobby.VERSION_KEY: GameVersion.current()
	}
	data[SteamLobby.PLAN_KEY] = _plan()
	data[SteamLobby.HOSTED_KEY] = str(OLD_HOST)
	var lobby := _fake.friends_lobby(OLD_HOST, data)
	_fake.lobbies[lobby]["members"].append(NEXT)
	_fake.friends[NEXT] = "Bo"
	Store.steam.lobbies.join(lobby)
	Game.pending_config = SteamJoins.join_config(lobby, OLD_HOST, "Kit")
	return Net.open(null)


## What the host keeps in its lobby is what a new host takes the game on with, but for the story's
## Final Hand, which is its dealer's, and a password, which a Steam game has none of.
func test_the_plan_a_new_host_takes_on() -> void:
	var lobby := _fake.friends_lobby(OLD_HOST, {SteamLobby.PLAN_KEY: _plan()})
	var config := HostHandover.rehost_config(_fake, lobby)
	assert_bool(config.rehost).is_true()
	assert_str(config.online).is_equal("host")
	assert_bool(config.steam).is_true()
	assert_float(config.duration).is_equal(180.0)
	assert_int(config.make_up).is_equal(MatchConfig.MAKE_UP)
	assert_bool(config.quick_play).is_true()
	assert_bool(config.final_hand).is_false()
	assert_int(config.lobby_who).is_equal(SteamLobby.Who.ANYONE)
	assert_str(str(config.door_plan["title"])).is_equal("Friday Karts")
	assert_int(int(config.door_plan["max_players"])).is_equal(6)
	assert_bool(config.door_plan.has("password")).is_false()
	# A lobby saying nothing: the next host's own settings, still a game taken on.
	var bare := HostHandover.rehost_config(_fake, _fake.friends_lobby(OLD_HOST, {}))
	assert_bool(bare.rehost).is_true()
	assert_int(bare.lobby_who).is_equal(SteamLobby.Who.FRIENDS)


## The host gone: the session closed with the lobby kept, the dialog up, and once the next host's
## game is up, in after them.
func test_a_player_follows_the_next_host() -> void:
	var session := _a_client()
	var lobby := Store.steam.lobby()
	assert_bool(_handover.take(session)).is_true()
	assert_bool(_handover.dialog.is_open()).is_true()
	assert_str(_handover.dialog._title.text).is_equal("Kit left")
	await await_idle_frame()
	assert_object(Net.session).is_null()
	assert_int(Store.steam.lobby()).is_equal(lobby)
	assert_array(_fake.calls).not_contains(["leaveLobby %d" % lobby])
	# Steam makes Bo the owner; until Bo's game is up, nobody goes anywhere.
	_fake.lobbies[lobby]["owner"] = NEXT
	await await_idle_frame()
	assert_array(_went).is_empty()
	assert_str(_handover.dialog._line.text).is_equal("Migrating host to Bo...")
	_fake.lobbies[lobby]["data"][SteamLobby.HOSTED_KEY] = str(NEXT)
	await await_idle_frame()
	assert_array(_went).has_size(1)
	assert_str(_went[0].online).is_equal("join")
	assert_int(_went[0].steam_host).is_equal(NEXT)
	assert_int(_went[0].steam_lobby).is_equal(lobby)
	assert_bool(_handover.is_handing_over()).is_false()
	assert_bool(_handover.dialog.visible).is_false()


## Steam makes this player the owner: the game hosted here afresh, as the lobby says.
func test_the_next_host_takes_it_on() -> void:
	var session := _a_client()
	var lobby := Store.steam.lobby()
	_handover.take(session)
	await await_idle_frame()
	_fake.lobbies[lobby]["owner"] = _fake.account
	await await_idle_frame()
	assert_array(_went).has_size(1)
	assert_bool(_went[0].rehost).is_true()
	assert_bool(_went[0].quick_play).is_true()
	assert_bool(Store.steam.lobbies.hosting).is_true()
	assert_int(Store.steam.lobbies.who).is_equal(SteamLobby.Who.ANYONE)
	Store.steam.lobbies.hosted_here()
	assert_str(_fake.getLobbyData(lobby, SteamLobby.HOSTED_KEY)).is_equal(str(_fake.account))


## Leave, or nobody taking it on: the lobby left, and back to Play Online saying the game is over.
func test_giving_up() -> void:
	var session := _a_client()
	var lobby := Store.steam.lobby()
	_handover.take(session)
	await await_idle_frame()
	# The host still in the lobby: this machine lost its connection rather than the host going.
	_handover.leave_button.pressed.emit()
	assert_array(_gave_up).is_equal(["The connection to the game was lost"])
	assert_array(_fake.calls).contains(["leaveLobby %d" % lobby])
	assert_bool(_handover.is_handing_over()).is_false()
	# Not a Steam game's client, nothing to take.
	assert_bool(_handover.take(null)).is_false()


## The host gone from the lobby and nobody taking it on: the game is over, saying who left.
func test_giving_up_once_the_host_is_gone() -> void:
	var session := _a_client()
	var lobby := Store.steam.lobby()
	_fake.lobbies[lobby]["members"].erase(OLD_HOST)
	_handover.take(session)
	await await_idle_frame()
	_handover.give_up()
	assert_array(_gave_up).is_equal(["Kit left, so the game is over."])


## Make host: the lobby handed to the player, the game's session closed with the lobby kept once
## everybody has heard this machine's players play on, and this machine following them as the
## others do.
func test_make_host_hands_the_lobby_on() -> void:
	Game.pending_config = SteamJoins.host_config()
	Store.steam.lobbies.host(8, SteamLobby.Who.FRIENDS)
	var lobby := Store.steam.lobby()
	Net.open(null).is_host = true
	_handover.hand_to(NEXT)
	assert_array(_fake.calls).contains(["setLobbyOwner %d %d" % [lobby, NEXT]])
	assert_str(_fake.getLobbyData(lobby, SteamLobby.NEXT_KEY)).is_equal(str(NEXT))
	assert_bool(_handover.is_handing_over()).is_true()
	await await_idle_frame()
	assert_object(Net.session).is_not_null()
	await await_millis(roundi(HostHandover.TOLD_FOR * 1000.0) + 200)
	assert_object(Net.session).is_null()
	assert_array(_fake.calls).not_contains(["leaveLobby %d" % lobby])
	_fake.lobbies[lobby]["data"][SteamLobby.HOSTED_KEY] = str(NEXT)
	await await_millis(100)
	assert_array(_went).has_size(1)
	assert_int(_went[0].steam_host).is_equal(NEXT)


## The host gone without handing the lobby on, quiet rather than hanging up: the player it named
## next takes the game on without waiting for Steam to let go of the old host, as soon as another
## player in the lobby says they lost the host too; and says so in the lobby as itself, the lobby
## not its own to write in yet.
func test_the_one_named_next_takes_it_on() -> void:
	var session := _a_client()
	var lobby := Store.steam.lobby()
	var me := _fake.account
	_fake.lobbies[lobby]["data"][SteamLobby.NEXT_KEY] = str(me)
	assert_bool(_handover.take(session)).is_true()
	assert_str(_fake.getLobbyMemberData(lobby, me, SteamLobby.LOST_KEY)).is_equal(str(OLD_HOST))
	await await_millis(200)
	# Only this machine has lost the host so far: it may be its own connection that went.
	assert_array(_went).is_empty()
	_fake.member_says(lobby, NEXT, SteamLobby.LOST_KEY, str(OLD_HOST))
	await await_millis(100)
	assert_array(_went).has_size(1)
	assert_bool(_went[0].rehost).is_true()
	assert_bool(_went[0].quick_play).is_true()
	assert_int(_fake.getLobbyOwner(lobby)).is_equal(OLD_HOST)
	assert_bool(Store.steam.lobbies.hosting).is_true()
	assert_str(_fake.getLobbyMemberData(lobby, me, SteamLobby.LOST_KEY)).is_empty()
	Store.steam.lobbies.hosted_here()
	assert_str(_fake.getLobbyMemberData(lobby, me, SteamLobby.TOOK_KEY)).is_equal(str(OLD_HOST))
	assert_str(_fake.getLobbyData(lobby, SteamLobby.HOSTED_KEY)).is_equal(str(OLD_HOST))


## The one named next, nobody else saying they lost the host, is sure once the old host is out of
## the lobby; and at once when the host hung up, heard from just before, or with nobody else in the
## lobby to say.
func test_the_one_named_next_is_sure() -> void:
	var session := _a_client()
	var lobby := Store.steam.lobby()
	_fake.lobbies[lobby]["data"][SteamLobby.NEXT_KEY] = str(_fake.account)
	_handover.take(session)
	await await_millis(200)
	assert_array(_went).is_empty()
	_fake.lobbies[lobby]["members"].erase(OLD_HOST)
	await await_millis(100)
	assert_array(_went).has_size(1)
	# Hung up on purpose, the host's last knock just heard: the lobby is told nothing of it.
	_went.clear()
	Store.steam.lobbies.leave()
	session = _a_client()
	lobby = Store.steam.lobby()
	_fake.lobbies[lobby]["data"][SteamLobby.NEXT_KEY] = str(_fake.account)
	session.ping._heard = Time.get_ticks_msec()
	_handover.take(session)
	assert_str(_fake.getLobbyMemberData(lobby, _fake.account, SteamLobby.LOST_KEY)).is_empty()
	await await_millis(100)
	assert_array(_went).has_size(1)
	# Nobody else in the lobby.
	_went.clear()
	Store.steam.lobbies.leave()
	session = _a_client()
	lobby = Store.steam.lobby()
	_fake.lobbies[lobby]["data"][SteamLobby.NEXT_KEY] = str(_fake.account)
	_fake.lobbies[lobby]["members"].erase(NEXT)
	_handover.take(session)
	await await_millis(100)
	assert_array(_went).has_size(1)


## Everybody else follows the one the host named next, once they say they took the game on from
## this host: not on their word of another host, and not hosting it themselves when Steam makes
## them the lobby's owner meanwhile.
func test_following_the_one_named_next() -> void:
	var session := _a_client()
	var lobby := Store.steam.lobby()
	_fake.lobbies[lobby]["data"][SteamLobby.NEXT_KEY] = str(NEXT)
	_handover.take(session)
	await await_millis(100)
	assert_bool(_handover.dialog.is_open()).is_true()
	assert_str(_handover.dialog._line.text).is_equal("Migrating host to Bo...")
	_fake.member_says(lobby, NEXT, SteamLobby.TOOK_KEY, "76561197960287999")
	_fake.lobbies[lobby]["members"].erase(OLD_HOST)
	_fake.lobbies[lobby]["owner"] = _fake.account
	await await_millis(200)
	assert_array(_went).is_empty()
	assert_bool(Store.steam.lobbies.hosting).is_false()
	_fake.member_says(lobby, NEXT, SteamLobby.TOOK_KEY, str(OLD_HOST))
	await await_millis(100)
	assert_array(_went).has_size(1)
	assert_str(_went[0].online).is_equal("join")
	assert_int(_went[0].steam_host).is_equal(NEXT)
	assert_int(Store.steam.lobbies.host_account).is_equal(NEXT)


## Steam makes a player who followed the new host the lobby's owner, as it lets go of the old host
## at last: the lobby handed to the player hosting the game. Nothing of the kind while the lobby is
## not theirs.
func test_the_lobby_comes_to_its_new_host() -> void:
	_a_client()
	var lobby := Store.steam.lobby()
	Store.steam.lobbies.host_account = NEXT
	var looked := roundi(HostHandover.LOOK_EVERY * 1000.0) + 200
	await await_millis(looked)
	assert_array(_fake.calls).not_contains(["setLobbyOwner %d %d" % [lobby, NEXT]])
	_fake.lobbies[lobby]["members"].erase(OLD_HOST)
	_fake.lobbies[lobby]["owner"] = _fake.account
	await await_millis(looked)
	assert_array(_fake.calls).contains(["setLobbyOwner %d %d" % [lobby, NEXT]])
	assert_int(_fake.getLobbyOwner(lobby)).is_equal(NEXT)


## A host whose players found it gone, its connection cut for a few seconds, and went on to the
## player it named next: once that player says they took the game on from it, the game is handed
## to them, the lobby with it, and this machine follows. Their word of another host is nothing to
## it.
func test_a_host_the_game_went_on_without() -> void:
	Game.pending_config = SteamJoins.host_config()
	Store.steam.lobbies.host(8, SteamLobby.Who.FRIENDS)
	var lobby := Store.steam.lobby()
	_fake.lobbies[lobby]["members"].append(NEXT)
	_fake.friends[NEXT] = "Bo"
	Net.open(null).is_host = true
	Store.steam.lobbies.describe({SteamLobby.NEXT_KEY: str(NEXT)})
	_fake.member_says(lobby, NEXT, SteamLobby.TOOK_KEY, str(OLD_HOST))
	var looked := roundi(HostHandover.LOOK_EVERY * 1000.0) + 200
	await await_millis(looked)
	assert_bool(_handover.is_handing_over()).is_false()
	assert_array(_went).is_empty()
	_fake.member_says(lobby, NEXT, SteamLobby.TOOK_KEY, str(_fake.account))
	await await_millis(looked)
	assert_array(_fake.calls).contains(["setLobbyOwner %d %d" % [lobby, NEXT]])
	# Their game up already, followed in at once, the session here closed and the lobby kept.
	assert_array(_went).has_size(1)
	assert_int(_went[0].steam_host).is_equal(NEXT)
	assert_object(Net.session).is_null()
	assert_int(Store.steam.lobby()).is_equal(lobby)
	assert_bool(Store.steam.lobbies.hosting).is_false()


## The whole of it over a connection, as a Steam game is played: the host's game hangs, or its
## machine is cut off, saying nothing and leaving the lobby as it was, and is found gone ten seconds
## after its knocks stop rather than once Steam notices, the dialog up; and the player
## it named next, nobody else in the lobby to ask, hosts the game.
func test_a_host_lost_without_a_word() -> void:
	SteamStore.loopback_port = FreePorts.take()
	for named: String in ["HostRoot", "ClientRoot"]:
		var root: Node = auto_free(Node.new())
		root.name = named
		add_child(root)
		get_tree().set_multiplayer(SceneMultiplayer.new(), root.get_path())
		_roots.append(root)
	var host: NetSession = auto_free(NetSession.new())
	host.name = "Session"
	_roots[0].add_child(host)
	assert_int(host.host_steam()).is_equal(OK)
	var data := {
		SteamLobby.GAME_KEY: SteamLobby.GAME, SteamLobby.VERSION_KEY: GameVersion.current()
	}
	data[SteamLobby.PLAN_KEY] = _plan()
	data[SteamLobby.NEXT_KEY] = str(_fake.account)
	var lobby := _fake.friends_lobby(OLD_HOST, data)
	Store.steam.lobbies.join(lobby)
	assert_int(Store.steam.lobby()).is_equal(lobby)
	Game.pending_config = SteamJoins.join_config(lobby, OLD_HOST, "Kit")
	var client: NetSession = auto_free(NetSession.new())
	client.name = "Session"
	_roots[1].add_child(client)
	assert_int(client.join_steam(OLD_HOST)).is_equal(OK)
	await _until(func() -> bool: return client.ping.heard_lately(), 6000)
	assert_bool(client.ping.heard_lately()).is_true()
	host.ping.process_mode = Node.PROCESS_MODE_DISABLED
	var since := Time.get_ticks_msec()
	var gone := roundi(NetPing.gone_after() * 1000.0)
	assert_int(gone).is_equal(roundi(NetPing.STEAM_GONE_AFTER * 1000.0))
	var taken := func() -> bool: return _handover.is_handing_over() or not _went.is_empty()
	await _until(taken, gone + 2000)
	assert_int(Time.get_ticks_msec() - since).is_between(gone - 300, gone + 1500)
	await _until(func() -> bool: return not _went.is_empty(), 2000)
	assert_array(_went).has_size(1)
	assert_bool(_went[0].rehost).is_true()
	assert_int(client.multiplayer.multiplayer_peer.get_connection_status()).is_equal(
		MultiplayerPeer.CONNECTION_DISCONNECTED
	)


## A Steam host deaf to its players, as though its own connection were cut, while the lobby names
## who hosts after it: it says so at the top of the screen, its room going on, while it looks for
## the game there; with
## one other machine all it could lose, it plays on a few seconds later, still looking; and once
## the one named says in the lobby they took the game on from it, it follows them, the lobby
## handed to them as at Make host. Their word of another host is nothing to it.
func test_a_cut_off_host_follows_the_one_named() -> void:
	Game.pending_config = SteamJoins.host_config()
	Store.steam.lobbies.host(8, SteamLobby.Who.FRIENDS)
	var lobby := Store.steam.lobby()
	_fake.lobbies[lobby]["members"].append(NEXT)
	_fake.friends[NEXT] = "Bo"
	var session := Net.open(null)
	session.is_host = true
	Store.steam.lobbies.describe({SteamLobby.NEXT_KEY: str(NEXT)})
	await _until(func() -> bool: return _handover._cut.named == NEXT, 2000)
	assert_int(_handover._cut.named).is_equal(NEXT)
	assert_float(NetPing.gone_after()).is_equal(NetPing.STEAM_GONE_AFTER)
	session.ping.process_mode = Node.PROCESS_MODE_DISABLED
	session.ping._deaf = NetPing.gone_after()
	await _until(func() -> bool: return _handover.is_handing_over(), 1000)
	await await_idle_frame()
	assert_bool(_handover.dialog.visible).is_false()
	assert_str(_handover.lost_line._words.text).is_equal(LostHostLine.CUT_WORDS)
	_fake.member_says(lobby, NEXT, SteamLobby.TOOK_KEY, "76561197960287999")
	var alone := roundi(HostHandover.LOOK_ALONE * 1000.0)
	await _until(func() -> bool: return not _handover.is_handing_over(), alone + 1000)
	assert_bool(_handover.is_handing_over()).is_false()
	assert_bool(_handover.dialog.visible).is_false()
	assert_array(_went).is_empty()
	assert_array(_gave_up).is_empty()
	assert_bool(Store.steam.lobbies.hosting).is_true()
	_fake.member_says(lobby, NEXT, SteamLobby.TOOK_KEY, str(_fake.account))
	await _until(func() -> bool: return not _went.is_empty(), 2000)
	assert_array(_fake.calls).contains(["setLobbyOwner %d %d" % [lobby, NEXT]])
	assert_array(_went).has_size(1)
	assert_int(_went[0].steam_host).is_equal(NEXT)
	assert_object(Net.session).is_null()
	assert_int(Store.steam.lobby()).is_equal(lobby)
	assert_str(_handover.dialog._title.text).is_equal("Lost connection to the players")


func _until(done: Callable, most: int) -> void:
	var waited := 0
	while not done.call() and waited < most:
		await await_millis(25)
		waited += 25
