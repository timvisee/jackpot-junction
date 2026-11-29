extends GdUnitTestSuite
## Playing or watching, switched from the pause menu online, GAME.md 10.3, see [SeatSwitch]: over
## ENet on this machine, a host and a client each in a tree of its own, as test_steam_idle.gd plays.

const FreePorts := preload("res://tests/free_ports.gd")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")

var port := 0
var _host_root: Node
var _client_root: Node
var _host_match: Match
var _host: NetSession
var _client: NetSession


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


func after_test() -> void:
	get_tree().set_multiplayer(null, _host_root.get_path())
	get_tree().set_multiplayer(null, _client_root.get_path())
	Net.session = null
	Game.pending_config = null


## A host with a game going and a client joined to it, playing or, with [param watching], come to
## watch; the host's lobby locked with [param password] for its players, watchers let in without
## it unless [param watchers_too].
func _game(watching: bool, password := "", watchers_too := true) -> void:
	_host_match = auto_free(MATCH_SCENE.instantiate())
	_host_match.name = "Match"
	_host_match.rules = _quick_rules()
	_host_match.with_hud = false
	_host_match.offer_size = 0
	_host_root.add_child(_host_match)
	var inputs: Array[KartInput] = [PlayerInput.new(DeviceInput.KEYBOARD), BotInput.new()]
	_host_match.start(inputs, 23)
	_host = auto_free(NetSession.new())
	_host.name = "Session"
	_host.match_node = _host_match
	_host.door.password = password
	_host.door.watchers_need_password = watchers_too
	_host_root.add_child(_host)
	assert_int(_host.host(port)).is_equal(OK)
	var client_match: Match = auto_free(MATCH_SCENE.instantiate())
	client_match.name = "Match"
	client_match.rules = _quick_rules()
	client_match.with_hud = false
	_client_root.add_child(client_match)
	client_match.start_puppet()
	_client = auto_free(NetSession.new())
	_client.name = "Session"
	_client.match_node = client_match
	_client.local_input = KartInput.new()
	_client.watching = watching
	_client.password = password if watchers_too or not watching else ""
	_client_root.add_child(_client)
	assert_int(_client.join("127.0.0.1", port)).is_equal(OK)


## A client playing switches to watching: its kart is a bot's at the host, its player gets up here
## and it watches; switched back, it is seated again and plays.
func test_a_player_watches_and_plays_again() -> void:
	await _game(false)
	await _until(func() -> bool: return _client.local_slot >= 0, 12000)
	var slot := _client.local_slot
	var switch := SeatSwitch.of(_client)
	assert_bool(switch.offered()).is_true()
	assert_bool(SeatSwitch.of(_host).offered()).is_false()
	var heard: Array[bool] = []
	switch.switched.connect(func(now: bool) -> void: heard.append(now))
	switch.watch()
	await _until(func() -> bool: return _client.watching, 4000)
	assert_int(_client.local_slot).is_equal(-1)
	assert_bool(_host_match.slots[slot].is_human()).is_false()
	assert_bool(_host._watchers.has(_host.multiplayer.get_peers()[0])).is_true()
	assert_array(heard).is_equal([true])
	switch.play()
	await _until(func() -> bool: return _client.local_slot >= 0, 4000)
	assert_bool(_client.watching).is_false()
	assert_bool(_host_match.slots[_client.local_slot].input is NetInput).is_true()
	assert_array(heard).is_equal([true, false])


## Two players at a client switch to watching together: neither kart is theirs at the host any more,
## and nobody here plays, the second player's corner gone with the first's.
func test_every_player_at_a_client_gets_up_to_watch() -> void:
	await _game(false)
	await _until(func() -> bool: return _client.local_slot >= 0, 12000)
	_client.add_seat(0)
	await _until(
		func() -> bool: return _client.seats.size() == 2 and _client.seats[1].slot >= 0, 4000
	)
	var slots: Array[int] = [_client.seats[0].slot, _client.seats[1].slot]
	assert_int(slots[1]).is_greater_equal(0)
	SeatSwitch.of(_client).watch()
	await _until(func() -> bool: return _client.watching, 4000)
	for index: int in slots:
		assert_bool(_host_match.slots[index].input is NetInput).is_false()
		assert_bool(_client.match_node.is_local_seat(index)).is_false()
	assert_int(_client.local_slot).is_equal(-1)
	var peer := _host.multiplayer.get_peers()[0]
	assert_bool(_host._peer_slots.has(peer)).is_false()
	await await_millis(1500)
	for index: int in slots:
		assert_bool(_host_match.slots[index].input is NetInput).is_false()
	assert_bool(_host._peer_slots.has(peer)).is_false()


## Somebody let in to watch without the password the players give is not let play by it.
func test_a_watcher_let_in_without_the_password_may_not_play() -> void:
	await _game(true, "sesame", false)
	await _until(func() -> bool: return _host._watchers.size() == 1, 12000)
	var switch := SeatSwitch.of(_client)
	var why: Array[int] = []
	switch.refused.connect(func(reason: int) -> void: why.append(reason))
	switch.play()
	await _until(func() -> bool: return not why.is_empty(), 4000)
	assert_array(why).is_equal([SeatSwitch.Refused.PASSWORD])
	assert_bool(_client.watching).is_true()
	assert_int(_client.local_slot).is_equal(-1)


## Somebody who came to watch past the players' own password may play.
func test_a_watcher_who_gave_the_password_plays() -> void:
	await _game(true, "sesame", true)
	await _until(func() -> bool: return _host._watchers.size() == 1, 12000)
	SeatSwitch.of(_client).play()
	await _until(func() -> bool: return _client.local_slot >= 0, 4000)
	assert_bool(_client.watching).is_false()


## The pause menu's button, see [SeatSwitchButton]: Watch instead for a client playing, asking first
## in a map, and Play instead once it watches; none at the host, whose players play its game.
func test_the_menu_switches_between_playing_and_watching() -> void:
	await _game(false)
	await _until(func() -> bool: return _client.local_slot >= 0, 12000)
	var at_host := PauseMenu.add_to(_host_root, _host)
	var menu := PauseMenu.add_to(_client_root, _client)
	for frame: int in 3:
		await await_idle_frame()
	var switch := menu.find_child("SeatSwitch", true, false) as Button
	assert_bool(switch.visible).is_true()
	assert_str(switch.text).is_equal(SeatSwitchButton.WATCH)
	assert_bool((at_host.find_child("SeatSwitch", true, false) as Button).visible).is_false()
	await _until(func() -> bool: return _client.match_node.state != Match.State.LOBBY, 4000)
	switch.pressed.emit()
	assert_bool(menu.asking()).is_true()
	menu._confirm.yes_button().pressed.emit()
	await _until(func() -> bool: return _client.watching, 4000)
	await await_idle_frame()
	assert_str(switch.text).is_equal(SeatSwitchButton.PLAY)
	switch.pressed.emit()
	await _until(func() -> bool: return _client.local_slot >= 0, 4000)
	await await_idle_frame()
	assert_str(switch.text).is_equal(SeatSwitchButton.WATCH)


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
