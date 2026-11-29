extends GdUnitTestSuite
## A game as the lists of games show it, GAME.md 9.3, 9.3a and 10.8: the one account a host gives
## of how its game stands, the same for a Steam lobby, a LAN host's answer and a dedicated server's
## list; what a list makes of what it heard; the ping a list shows; and a row of it, which keeps its
## place when only its ping changes.

const MATCH_SCENE := preload("res://scenes/match/match.tscn")


## A host's room: a person at the keyboard and a bot, in the lobby unless [param in_arena].
func _session(in_arena := false) -> NetSession:
	var host_match: Match = auto_free(MATCH_SCENE.instantiate())
	host_match.with_hud = false
	host_match.offer_size = 0
	add_child(host_match)
	var inputs: Array[KartInput] = [PlayerInput.new(DeviceInput.KEYBOARD), BotInput.new()]
	host_match.start(inputs, 23)
	var session: NetSession = auto_free(NetSession.new())
	session.match_node = host_match
	session.in_arena = in_arena
	session.door.max_players = 6
	return session


func _grand_prix() -> MatchConfig:
	var config := MatchConfig.new()
	config.rounds = 3
	config.bot_count = 2
	config.make_up = 0
	config.seats = 4
	return config


## In the lobby a game says its people by their colors and the bots still to come, as the match
## settings ask for them, and how it is played; with no match chosen yet, neither.
func test_a_game_in_its_lobby() -> void:
	var session := _session()
	var said := ListedGame.of(session, _grand_prix())
	var color := session.match_node.slots[0].color_index
	assert_array(said["colors"]).is_equal([color])
	assert_int(said["players"]).is_equal(1)
	assert_int(said["most"]).is_equal(6)
	assert_int(said["bots"]).is_equal(2)
	assert_str(said["mode"]).is_equal("Grand Prix")
	assert_str(said["map"]).is_empty()
	assert_bool(said["lobby"]).is_true()
	assert_bool(said["watching"]).is_true()
	var unknown := ListedGame.of(session, null)
	assert_int(unknown["bots"]).is_equal(0)
	assert_str(unknown["mode"]).is_empty()


## On a map the bots are the ones driving, and the map is said with how far into a Grand Prix.
func test_a_game_on_a_map() -> void:
	var session := _session(true)
	var said := ListedGame.of(session, _grand_prix())
	assert_int(said["bots"]).is_equal(1)
	assert_bool(said["lobby"]).is_false()
	assert_str(said["map"]).is_equal(LanBeacon.map_of(session))
	assert_str(said["map"]).is_not_empty()


## A Steam lobby says the same, in words: the colors a line of numbers, watching "1" or "0".
func test_a_steam_lobby_says_it_in_words() -> void:
	var session := _session()
	session.door.watchers_allowed = false
	var said := SteamPresence.lobby_says(session, _grand_prix())
	var color := session.match_node.slots[0].color_index
	assert_str(said[SteamLobby.COLORS_KEY]).is_equal(str(color))
	assert_str(said[SteamLobby.WATCHING_KEY]).is_equal("0")
	assert_str(said[SteamLobby.MODE_KEY]).is_equal("Grand Prix")
	assert_int(said[SteamLobby.BOTS_KEY]).is_equal(2)
	assert_bool(said.has("lobby")).is_false()
	# Read back as a list reads a lobby, the colors are the same numbers again.
	assert_array(ListedGame.colors_in(said[SteamLobby.COLORS_KEY])).is_equal([color])


## What a list heard, cleaned: anybody on the network can answer, and say anything.
func test_what_a_list_heard_is_cleaned() -> void:
	var said := {"id": 7, "players": 2, "most": 4, "colors": "0,x,4", "bots": 99, "ping": 3}
	var game := ListedGame.heard(said)
	assert_array(game["colors"]).is_equal([0, 4])
	assert_int(game["bots"]).is_equal(ListedGame.MOST_BOTS)
	assert_bool(game["chips"]).is_true()
	# Its ping is the list's own to time.
	assert_bool(game.has("ping")).is_false()
	assert_array(ListedGame.colors_in(["1", 2, 3.5, null, "y"])).is_equal([1, 2])
	assert_array(ListedGame.colors_in(PackedInt32Array([5, 6]))).is_equal([5, 6])
	assert_array(ListedGame.colors_in(range(20))).has_size(NetDoor.MOST_PLAYERS)
	assert_array(ListedGame.colors_in(12)).is_empty()
	var junk := ListedGame.heard({"colors": [1], "bots": "lots", "players": "two", "mode": 3})
	assert_int(junk["bots"]).is_equal(0)
	assert_int(junk["players"]).is_equal(0)
	assert_str(junk["mode"]).is_equal("3")
	# A host from before the colors were said keeps the row it had, nothing made up for it.
	var older := ListedGame.heard({"players": 2, "most": 4, "bots": 1, "chips": true})
	assert_bool(older.has("chips")).is_false()
	assert_bool(older.has("bots")).is_false()
	assert_bool(older.has("colors")).is_false()


## The ping a list shows is the middle one of the last few round trips, so one late answer does not
## move it; none before one was timed.
func test_the_ping_is_the_middle_of_the_last_few_round_trips() -> void:
	var trips := RoundTrips.new()
	assert_int(trips.middle()).is_equal(SteamPublic.NO_PING)
	trips.add(0)
	assert_int(trips.middle()).is_equal(1)
	for ms: int in [12, 900, 14, 13]:
		trips.add(ms)
	assert_int(trips.middle()).is_equal(13)
	for ms: int in [40, 41, 42]:
		trips.add(ms)
	assert_int(trips.middle()).is_equal(40)


## A row timed again keeps its place, its seats showing the new ping and its button saying it; a
## ping nobody could tell is left off; anything else changed makes the row again.
func test_a_row_timed_again_keeps_its_place() -> void:
	var list: GameList = auto_free(GameList.new())
	add_child(list)
	var game := {"id": 4, "name": "Ann", "title": "", "lobby": true, "map": "", "players": 1}
	game.merge({"most": 4, "password": false, "version": Game.version(), "watching": true})
	game.merge({"colors": [2], "bots": 1, "mode": "Grand Prix", "chips": true, "ping": 12})
	list.show_games([game], null)
	var join := list.find_child("Join4", true, false) as Button
	var seats := join.find_child("Seats", true, false) as GameSeats
	assert_int(seats.ping).is_equal(12)
	assert_str(join.accessibility_description).contains("12 ms")
	var again := game.duplicate()
	again["ping"] = 30
	list.show_games([again], null)
	assert_object(list.find_child("Join4", true, false)).is_same(join)
	assert_int(seats.ping).is_equal(30)
	assert_str(join.accessibility_description).contains("30 ms")
	again["ping"] = SteamPublic.NO_PING
	list.show_games([again], null)
	assert_int(seats.ping).is_equal(SteamPublic.NO_PING)
	assert_str(join.accessibility_description).not_contains(" ms")
	again["players"] = 2
	again["colors"] = [2, 5]
	list.show_games([again], null)
	assert_object(list.find_child("Join4", true, false)).is_not_same(join)
	# The old row let go of at the end of the frame.
	await await_idle_frame()


## A game with a password wears a padlock after its name, and the word is left to the screen
## reader rather than said twice.
func test_a_game_with_a_password_wears_a_padlock() -> void:
	var list: GameList = auto_free(GameList.new())
	add_child(list)
	var game := {"id": 5, "name": "Bo", "title": "", "lobby": true, "map": "", "players": 1}
	game.merge({"most": 4, "password": true, "version": Game.version(), "watching": true})
	game.merge({"colors": [1], "bots": 0, "mode": "", "chips": true, "ping": 9})
	list.show_games([game], null)
	var join := list.find_child("Join5", true, false) as Button
	assert_object(join.find_child("Padlock", true, false)).is_not_null()
	assert_str(list.row_text(5)).is_equal("Bo's game\nIn the lobby")
	assert_str(join.accessibility_description).contains("In the lobby · password")
