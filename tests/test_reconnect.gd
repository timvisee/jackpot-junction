extends GdUnitTestSuite
## The online game this machine dropped out of, offered back, GAME.md 10.8: kept on disk while it
## plays at another's, see [ReconnectWatch], kept on after a lost connection or a handover and
## forgotten after a clean leave, see [ReconnectOffer]; and offered over the title and Play Online
## on a rain check, Reconnect joining the first of its places to answer and saying the game is gone
## when none does, see [ReconnectPrompt]. Over ENet on this machine.

const FreePorts := preload("res://tests/free_ports.gd")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const TITLE := preload("res://scenes/ui/title.tscn")
const PLAY_ONLINE := preload("res://scenes/ui/play_online.tscn")
const PATH := "user://test_reconnect.cfg"


## What stands in for the handover of a game to a new host, see [HostHandover]: handing over or not,
## with its Leave.
class Handover:
	extends Node

	var leave_button := Button.new()
	var handing := true

	func _ready() -> void:
		add_to_group(&"host_handover")
		add_child(leave_button)

	func is_handing_over() -> bool:
		return handing

	func would_take(_session: NetSession) -> bool:
		return false

	func take(_session: NetSession) -> bool:
		return false


var port := 0
var _roots: Array[Node] = []
var _settings_were: Settings
var _joined: Array = []


func before_test() -> void:
	port = FreePorts.take()
	_joined = []
	_settings_were = Game.settings
	Game.settings = Settings.new()
	Game.settings.path = PATH
	Game.pending_config = _join_config("127.0.0.1", port)


func after_test() -> void:
	for root: Node in _roots:
		get_tree().set_multiplayer(null, root.get_path())
	_roots.clear()
	Game.pending_config = null
	Settings.remove_files(PATH)
	Game.settings = _settings_were
	TitleCards.from_the_menus = false


func _join_config(address: String, at: int) -> MatchConfig:
	var config := MatchConfig.new()
	config.online = "join"
	config.address = address
	config.port = at
	return config


func _until(done: Callable, most: int) -> void:
	var waited := 0
	while not done.call() and waited < most:
		await await_millis(25)
		waited += 25


func _root(named: String) -> Node:
	var root: Node = auto_free(Node.new())
	root.name = named
	add_child(root)
	get_tree().set_multiplayer(SceneMultiplayer.new(), root.get_path())
	_roots.append(root)
	return root


func _a_match(root: Node) -> Match:
	var rules: MatchRules = load("res://data/match/default.tres").duplicate()
	rules.countdown = 0.1
	rules.duration = 120.0
	var match_node: Match = auto_free(MATCH_SCENE.instantiate())
	match_node.name = "Match"
	match_node.rules = rules
	match_node.with_hud = false
	match_node.offer_size = 0
	root.add_child(match_node)
	return match_node


## A game hosted here on [member port], a map in it with a bot.
func _a_host() -> NetSession:
	var root := _root("HostRoot")
	var host_match := _a_match(root)
	var inputs: Array[KartInput] = [PlayerInput.new(DeviceInput.KEYBOARD), BotInput.new()]
	host_match.start(inputs, 23)
	var host: NetSession = auto_free(NetSession.new())
	host.name = "Session"
	host.match_node = host_match
	root.add_child(host)
	assert_int(host.host(port)).is_equal(OK)
	return host


## What keeps the game played, watching nothing until told.
func _a_watch() -> ReconnectWatch:
	var watch: ReconnectWatch = auto_free(ReconnectWatch.new())
	watch.follows_net = false
	add_child(watch)
	return watch


## A client of the game hosted here, watched by [param watch], seated, and the game it plays kept.
func _a_client(watch: ReconnectWatch) -> NetSession:
	var root := _root("ClientRoot")
	var client_match := _a_match(root)
	client_match.start_puppet()
	var client: NetSession = auto_free(NetSession.new())
	client.name = "Session"
	client.match_node = client_match
	client.local_input = KartInput.new()
	root.add_child(client)
	watch.watch(client)
	assert_int(client.join("127.0.0.1", port)).is_equal(OK)
	await _until(func() -> bool: return client.local_slot >= 0, 12000)
	await _until(func() -> bool: return not Game.settings.reconnect.is_empty(), 4000)
	return client


## A record of a game on the network here at [param at], held till half an hour from now.
func _kept_lan(at: int) -> Dictionary:
	var until := Time.get_unix_time_from_system() + RejoinSeats.KEPT_FOR
	var record := {"kind": ReconnectOffer.LAN, "address": "127.0.0.1", "port": at}
	record.merge({"until": until, "host": "Ann", "watching": false, "password": ""})
	Game.settings.reconnect = record
	return record


## The game played is kept on disk once the host lets this machine in: where it is and whose. Its
## connection lost, it is kept from then on, and offered at the menus.
func test_a_lost_connection_keeps_the_game_for_the_menus() -> void:
	var host := _a_host()
	var watch := _a_watch()
	var client: NetSession = await _a_client(watch)
	var kept := ReconnectOffer.kept()
	assert_str(str(kept.get("kind", ""))).is_equal(ReconnectOffer.LAN)
	assert_str(str(kept.get("address", ""))).is_equal("127.0.0.1")
	assert_int(int(kept.get("port", 0))).is_equal(port)
	var on_disk := Settings.new()
	on_disk.path = PATH
	on_disk.load_from_disk()
	assert_int(int(on_disk.reconnect.get("port", 0))).is_equal(port)
	host.multiplayer.multiplayer_peer.close()
	await _until(func() -> bool: return watch._lost, 6000)
	assert_bool(watch._lost).is_true()
	client.get_parent().remove_child(client)
	assert_dict(ReconnectOffer.kept()).is_not_empty()
	assert_bool(ReconnectOffer.due()).is_true()
	client.free()
	host.free()


## Left on purpose, Back to title, the connection still up: the game kept is forgotten, no offer.
func test_leaving_on_purpose_forgets_the_game() -> void:
	var host := _a_host()
	var watch := _a_watch()
	var client: NetSession = await _a_client(watch)
	assert_dict(ReconnectOffer.kept()).is_not_empty()
	client.get_parent().remove_child(client)
	assert_dict(Game.settings.reconnect).is_empty()
	assert_bool(ReconnectOffer.due()).is_false()
	client.free()
	host.free()


## The window closed, with its cross or Alt+F4, the whole game quitting: the game is kept, and
## offered back the next time it starts, as after a drop.
func test_closing_the_window_keeps_the_game() -> void:
	var host := _a_host()
	var watch := _a_watch()
	var client: NetSession = await _a_client(watch)
	Game._quitting = true
	client.get_parent().remove_child(client)
	Game._quitting = false
	assert_dict(ReconnectOffer.kept()).is_not_empty()
	assert_bool(ReconnectOffer.due()).is_true()
	client.free()
	host.free()


## Closed while its host's game is handed to the next, the game is kept; Leave on the handover's
## dialog forgets it.
func test_a_handover_keeps_it_and_its_leave_forgets_it() -> void:
	var handover: Handover = auto_free(Handover.new())
	add_child(handover)
	var host := _a_host()
	var watch := _a_watch()
	var client: NetSession = await _a_client(watch)
	client.get_parent().remove_child(client)
	assert_dict(ReconnectOffer.kept()).is_not_empty()
	handover.leave_button.pressed.emit()
	assert_dict(Game.settings.reconnect).is_empty()
	client.free()
	host.free()


## A machine hosting a game of its own has left whatever it dropped out of behind.
func test_hosting_forgets_the_game() -> void:
	_kept_lan(port + 1)
	var watch := _a_watch()
	var host := _a_host()
	watch.watch(host)
	await await_idle_frame()
	await await_idle_frame()
	assert_dict(Game.settings.reconnect).is_empty()
	host.free()


## Offered while it holds, with nobody else in a game here, and with a server, only a game of that
## server; a Steam game only with Steam there.
func test_it_is_offered_while_it_holds() -> void:
	assert_bool(ReconnectOffer.due()).is_false()
	_kept_lan(port)
	assert_bool(ReconnectOffer.due()).is_true()
	assert_bool(ReconnectOffer.due("127.0.0.1:%d" % port)).is_false()
	Game.settings.reconnect["kind"] = ReconnectOffer.SERVER
	Game.settings.reconnect["server"] = "10.0.0.2:7000"
	assert_bool(ReconnectOffer.due("10.0.0.2:7000")).is_true()
	assert_bool(ReconnectOffer.due("10.0.0.3:7000")).is_false()
	Game.settings.reconnect["until"] = Time.get_unix_time_from_system() - 1.0
	assert_bool(ReconnectOffer.due()).is_false()
	Game.settings.reconnect = {"kind": ReconnectOffer.STEAM, "lobby": 42, "until": 1e12}
	assert_dict(ReconnectOffer.kept()).is_not_empty()
	assert_bool(ReconnectOffer.due()).is_equal(Store.on())
	Game.settings.reconnect = {"kind": ReconnectOffer.LAN, "address": "", "port": 7, "until": 1e12}
	assert_dict(ReconnectOffer.kept()).is_empty()


## Its places: where it was joined, and on the network here everybody in line to host it after,
## as the rejoin secret has them, should the secret hold there at all.
func test_its_places_go_down_the_line() -> void:
	var record := _kept_lan(7000)
	var line := [{"peer": 4, "address": "10.0.0.5"}, {"peer": 5, "address": "10.0.0.6"}]
	RejoinSeats.remember("secret", _join_config("127.0.0.1", 7000), line, 7001)
	var places := ReconnectOffer.places(record)
	assert_array(places).is_equal([["127.0.0.1", 7000], ["10.0.0.5", 7001], ["10.0.0.6", 7001]])
	RejoinSeats.remember("other", _join_config("127.0.0.2", 7000), line, 7001)
	assert_array(ReconnectOffer.places(record)).is_equal([["127.0.0.1", 7000]])
	record["kind"] = ReconnectOffer.SERVER
	assert_array(ReconnectOffer.places(record)).is_equal([["127.0.0.1", 7000]])


## The rejoin secret kept as long as the game is, for a game played longer than it holds.
func test_the_secret_lasts_as_long_as_the_game() -> void:
	var config := _join_config("127.0.0.1", 7000)
	RejoinSeats.remember("secret", config, [], 7000)
	Game.settings.rejoin["until"] = Time.get_unix_time_from_system() + 10.0
	var later := Time.get_unix_time_from_system() + RejoinSeats.KEPT_FOR
	RejoinSeats.still_in(config, later)
	assert_float(float(Game.settings.rejoin["until"])).is_equal_approx(later, 0.01)
	RejoinSeats.still_in(_join_config("127.0.0.9", 7000), later + 99.0)
	assert_float(float(Game.settings.rejoin["until"])).is_equal_approx(later, 0.01)


## The prompt over a screen: the question, the game on its rain check, Reconnect with the cursor,
## a dialog to a screen reader named for what it asks and says, and the pointing hand over what a
## click acts on.
func test_the_prompt_asks_and_names_the_game() -> void:
	var screen: Control = auto_free(Control.new())
	add_child(screen)
	var prompt := ReconnectPrompt.made_for(screen, _kept_lan(port))
	prompt.start()
	await await_idle_frame()
	assert_bool(prompt.visible).is_true()
	assert_bool(prompt.reconnect_button.has_focus()).is_true()
	assert_str(prompt.ticket.game).is_equal(tr("%s's game") % "Ann")
	assert_bool(prompt.ticket.till.contains(":")).is_true()
	assert_array(Array(prompt.ticket.where)).is_equal([tr("LAN"), tr("THIS NETWORK")])
	assert_str(prompt.accessibility_name).is_equal(tr(ReconnectPrompt.QUESTION))
	assert_str(prompt.accessibility_description).contains(prompt.ticket.game)
	var hand := Control.CURSOR_POINTING_HAND
	assert_int(prompt.ticket.mouse_default_cursor_shape).is_equal(hand)
	assert_int(prompt.reconnect_button.mouse_default_cursor_shape).is_equal(hand)
	assert_int(prompt.not_now_button.mouse_default_cursor_shape).is_equal(hand)


## Not now, and Back as it, put the game off and the prompt away: it is asked about no more, and
## waits on Play Online instead.
func test_not_now_and_back_put_it_off() -> void:
	for back: bool in [false, true]:
		var screen: Control = auto_free(Control.new())
		add_child(screen)
		var prompt := ReconnectPrompt.made_for(screen, _kept_lan(port))
		prompt.start()
		await await_idle_frame()
		var away := [false]
		prompt.put_away.connect(func() -> void: away[0] = true)
		if back:
			var cancel := InputEventAction.new()
			cancel.action = &"ui_cancel"
			cancel.pressed = true
			prompt._unhandled_input(cancel)
		else:
			prompt.not_now_button.pressed.emit()
		assert_dict(ReconnectOffer.kept()).is_not_empty()
		assert_bool(ReconnectOffer.due()).is_false()
		assert_bool(ReconnectOffer.waiting()).is_true()
		assert_bool(away[0]).is_true()


## Reconnect asks its places, the first in order to answer joined once the ones before it have not:
## a host gone first, then the next in line answering, on this machine at the port it hosts on.
func test_reconnect_joins_the_first_place_to_answer() -> void:
	var host := _a_host()
	var record := _kept_lan(port + 1)
	RejoinSeats.remember("secret", _join_config("127.0.0.1", port + 1), [], port)
	var places: PackedStringArray = Game.settings.rejoin["places"]
	places.append("127.0.0.1:%d" % port)
	Game.settings.rejoin["places"] = places
	var screen: Control = auto_free(Control.new())
	add_child(screen)
	var prompt := ReconnectPrompt.made_for(screen, record)
	prompt.join_with = func(config: MatchConfig) -> void: _joined.append(config)
	prompt.start()
	prompt.reconnect_button.pressed.emit()
	assert_bool(prompt.is_knocking()).is_true()
	assert_bool(prompt.bar.visible).is_true()
	assert_str(prompt.not_now_button.text).is_equal(tr("Cancel"))
	await _until(func() -> bool: return not _joined.is_empty(), 8000)
	assert_int(_joined.size()).is_equal(1)
	var config: MatchConfig = _joined[0]
	assert_str(config.online).is_equal("join")
	assert_str(config.address).is_equal("127.0.0.1")
	assert_int(config.port).is_equal(port)
	assert_dict(Game.settings.reconnect).is_empty()
	host.free()


## Cancel while its places are asked goes back to the question, the game still offered.
func test_cancel_goes_back_to_the_question() -> void:
	var screen: Control = auto_free(Control.new())
	add_child(screen)
	var prompt := ReconnectPrompt.made_for(screen, _kept_lan(port))
	prompt.start()
	prompt.reconnect_button.pressed.emit()
	prompt.not_now_button.pressed.emit()
	assert_bool(prompt.is_knocking()).is_false()
	assert_bool(prompt.reconnect_button.visible).is_true()
	assert_bool(prompt.bar.visible).is_false()
	assert_dict(Game.settings.reconnect).is_not_empty()


## Nobody answering at any place: the game is gone, said a moment with nothing to press, and the
## prompt goes by itself, the offer with it.
func test_a_game_gone_is_said_and_forgotten() -> void:
	var screen: Control = auto_free(Control.new())
	add_child(screen)
	var prompt := ReconnectPrompt.made_for(screen, _kept_lan(port))
	var away := [false]
	prompt.put_away.connect(func() -> void: away[0] = true)
	prompt.start()
	prompt.ticket.chosen.emit()
	assert_bool(prompt.is_knocking()).is_true()
	await _until(func() -> bool: return not prompt.is_knocking(), 8000)
	assert_str(prompt._title.text).is_equal(tr(ReconnectPrompt.GONE))
	assert_bool(prompt.reconnect_button.visible).is_false()
	assert_bool(prompt.not_now_button.visible).is_false()
	assert_dict(Game.settings.reconnect).is_empty()
	await _until(func() -> bool: return away[0], 4000)
	assert_bool(away[0]).is_true()
	assert_array(_joined).is_empty()


## A Steam game is joined through its lobby, to play or to watch as before.
func test_a_steam_game_is_joined_through_its_lobby() -> void:
	var record := {"kind": ReconnectOffer.STEAM, "lobby": 4242, "account": 7, "host": "Bo"}
	record.merge({"watching": true, "until": Time.get_unix_time_from_system() + 60.0})
	Game.settings.reconnect = record
	var screen: Control = auto_free(Control.new())
	add_child(screen)
	var prompt := ReconnectPrompt.made_for(screen, record)
	prompt.steam_join = func(lobby: int, watching: bool) -> void: _joined.append([lobby, watching])
	prompt.start()
	assert_array(Array(prompt.ticket.where)).contains(["STEAM"])
	prompt.reconnect_button.pressed.emit()
	assert_array(_joined).is_equal([[4242, true]])
	assert_dict(Game.settings.reconnect).is_empty()


## It fits a handheld's screen at its UI scale, GAME.md 8.5, with room round it.
func test_it_fits_a_small_screen() -> void:
	var screen: Control = auto_free(Control.new())
	add_child(screen)
	var record := _kept_lan(port)
	record["host"] = "Wolfeschlegelsteinhausen"
	var prompt := ReconnectPrompt.made_for(screen, record)
	prompt.start()
	await await_idle_frame()
	var needs := prompt._pane.get_combined_minimum_size()
	var handheld := Vector2(1920.0, 1080.0) / ViewChoices.SCREEN_UI_SCALES[2]
	assert_float(needs.x).is_less(handheld.x - 64.0)
	assert_float(needs.y).is_less(handheld.y - 64.0)


## The title puts it up as its card, first of what it has to put up, and a visit back from the
## menus none.
func test_the_title_offers_it_first() -> void:
	_kept_lan(port)
	var title: Control = auto_free(TITLE.instantiate())
	add_child(title)
	await await_idle_frame()
	assert_bool(title.cards.mail is ReconnectPrompt).is_true()
	assert_bool(title.cards.mail.visible).is_true()
	assert_bool(title.play_button.has_focus()).is_false()
	# Back, as a key sends it, is the prompt's Not now before anything of the title's hears it.
	title.show_clubhouse(true)
	title.get_viewport().gui_release_focus()
	for down: bool in [true, false]:
		var cancel := InputEventAction.new()
		cancel.action = &"ui_cancel"
		cancel.pressed = down
		title.get_viewport().push_input(cancel)
	assert_bool(title.in_clubhouse()).is_true()
	assert_bool(ReconnectOffer.waiting()).is_true()
	await await_idle_frame()
	assert_object(title.cards.mail).is_null()
	assert_object(title.find_child("ReconnectPrompt", true, false)).is_null()
	remove_child(title)
	# Put off, the title asks no more.
	var again: Control = auto_free(TITLE.instantiate())
	add_child(again)
	await await_idle_frame()
	assert_object(again.cards.mail).is_null()
	remove_child(again)
	_kept_lan(port)
	TitleCards.from_the_menus = true
	var quiet: Control = auto_free(TITLE.instantiate())
	add_child(quiet)
	await await_idle_frame()
	assert_object(quiet.cards.mail).is_null()
	remove_child(quiet)


## Play Online, where a dropped Steam game or a handover given up lands, puts it up over its tabs.
func test_play_online_offers_it() -> void:
	_kept_lan(port)
	var screen: Control = auto_free(PLAY_ONLINE.instantiate())
	add_child(screen)
	await await_idle_frame()
	await await_idle_frame()
	var prompt := screen.find_child("ReconnectPrompt", true, false) as ReconnectPrompt
	assert_object(prompt).is_not_null()
	assert_bool(prompt.visible).is_true()
	assert_bool(prompt.reconnect_button.has_focus()).is_true()
	remove_child(screen)


## Put off, the game waits beside Play Online's title on its rain check, asked about no more:
## pressed, it asks again, Reconnect having the cursor; put off again, it stays; gone back to, it
## goes.
func test_play_online_keeps_a_game_put_off() -> void:
	_kept_lan(port)
	ReconnectOffer.put_off()
	var screen: Control = auto_free(PLAY_ONLINE.instantiate())
	add_child(screen)
	await await_idle_frame()
	await await_idle_frame()
	assert_object(screen.find_child("ReconnectPrompt", true, false)).is_null()
	var entry := screen.find_child(RainCheckEntry.NAME, true, false) as RainCheckEntry
	assert_object(entry).is_not_null()
	assert_str(entry.ticket.game).is_equal("Ann's game")
	entry.pressed.emit()
	await await_idle_frame()
	var prompt := entry.prompt
	assert_object(prompt).is_not_null()
	assert_bool(prompt.reconnect_button.has_focus()).is_true()
	prompt.not_now_button.pressed.emit()
	await get_tree().create_timer(0.6).timeout
	assert_bool(is_instance_valid(entry) and entry.is_inside_tree()).is_true()
	ReconnectOffer.drop()
	entry.pressed.emit()
	await await_idle_frame()
	assert_bool(is_instance_valid(entry) and entry.is_inside_tree()).is_false()
	remove_child(screen)


## Not now over Play Online leaves the game beside its title.
func test_not_now_over_play_online_leaves_it_there() -> void:
	_kept_lan(port)
	var screen: Control = auto_free(PLAY_ONLINE.instantiate())
	add_child(screen)
	await await_idle_frame()
	await await_idle_frame()
	var prompt := screen.find_child("ReconnectPrompt", true, false) as ReconnectPrompt
	prompt.not_now_button.pressed.emit()
	await get_tree().create_timer(0.6).timeout
	assert_object(screen.find_child(RainCheckEntry.NAME, true, false)).is_not_null()
	remove_child(screen)
