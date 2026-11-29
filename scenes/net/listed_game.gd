class_name ListedGame
extends RefCounted
## A game as the lists of games show it, GAME.md 9.3, 9.3a and 10.8: the one account a host gives
## of how its game stands, whichever way it is found. A Steam game's host writes it into its lobby,
## see [SteamPresence], a host on the network answers it to anybody looking, see [LanBeacon], and a
## game of a dedicated server tells it to its server, which lists it, see [ServerGame]; so the three
## lists say the same of a game, a row each drawn the same way, see [GameList], and never drift
## apart. [method heard] is the other end, what a list was told, cleaned: anybody on the network
## can answer a question, and say anything in their answer.

## The most bots a game is said to have: one for every seat a room can have.
const MOST_BOTS := NetDoor.MOST_PLAYERS


## How the game [param session] hosts stands, for the lists of games, as [param config] sets it up:
## what it is called, the people in it, their colors by number and how many may play, the bots, the
## map with how far into a Grand Prix it is, empty in the lobby, whether it is in the lobby, how it
## is played and whether anybody may watch. [param config] is null while how it is played is not
## known yet, at a dedicated server before the player with the say has chosen, GAME.md 9.3a: then
## the lobby is said to have no bots and nothing is said of how it is played.
static func of(session: NetSession, config: MatchConfig) -> Dictionary:
	var match_node := session.match_node
	var in_match := session.in_arena
	var colors: Array[int] = []
	var bots := 0
	if match_node != null:
		for slot: PlayerSlot in match_node.slots:
			if slot.is_human():
				colors.append(slot.color_index)
			elif in_match:
				bots += 1
	if not in_match and config != null:
		# In the lobby the bots are still to come: as many as the match settings ask for, as far as
		# there are seats for them.
		bots = clampi(config.bots_for(colors.size()), 0, maxi(config.seats - colors.size(), 0))
	var door := session.door
	return {
		"title": door.listed_title(),
		"players": colors.size(),
		"most": door.max_players,
		"colors": colors,
		"bots": bots,
		"map": LanBeacon.map_of(session),
		"lobby": not session.in_arena,
		"mode": mode_of(config),
		"watching": door.watchers_allowed,
	}


## How the game [param config] sets up is played, in a few words for the lists of games: "Grand
## Prix", "Single map, 5 min", with "Teams" after it for a game of teams; nothing for no [param
## config]. In English, since it goes to other machines, which say it in their own language, see
## [method GameList.mode_words].
static func mode_of(config: MatchConfig) -> String:
	if config == null:
		return ""
	var mode := Lang.later("Final Hand") if config.final_hand else Lang.later("Grand Prix")
	if not config.final_hand and config.rounds <= 0:
		mode = Lang.later("Single map, %d min") % roundi(config.duration / 60.0)
	return mode + (" · " + Lang.later("Teams") if config.teams > 0 else "")


## [param said], a game as a list heard it from a host on the network or a server, cleaned: its
## people's colors a list of numbers, at most one per seat, the bots no more than there are seats,
## and the counts numbers. A game that said what colors its people are in is drawn with its seats as
## chips, see [GameSeats]; one that did not, a host on a version from before they were said, keeps
## the line of words it always had. Nothing it did not say is made up, and its ping is the list's
## own to measure.
static func heard(said: Dictionary) -> Dictionary:
	var game := said.duplicate()
	game.erase("chips")
	game.erase("ping")
	if not said.has("colors"):
		game.erase("bots")
		return game
	game["colors"] = colors_in(said["colors"])
	game["bots"] = clampi(number(said.get("bots", 0)), 0, MOST_BOTS)
	game["mode"] = str(said.get("mode", ""))
	for count: String in ["players", "most"]:
		game[count] = number(said.get(count, 0))
	game["chips"] = true
	return game


## [param said] as a whole number, or 0 for anything that is not a number.
static func number(said: Variant) -> int:
	return int(said) if typeof(said) in [TYPE_INT, TYPE_FLOAT] else 0


## The colors in [param said], by number: a list of them, or a line of them with commas between,
## "0,4,5", as a Steam lobby says them; anything that is not a number left out, and no more than a
## room has seats.
static func colors_in(said: Variant) -> Array[int]:
	var each: Array = []
	if said is String:
		each = Array((said as String).split(",", false))
	elif typeof(said) in [TYPE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY]:
		each = Array(said)
	var colors: Array[int] = []
	for color: Variant in each:
		if colors.size() >= NetDoor.MOST_PLAYERS:
			break
		if color is int:
			colors.append(color)
		elif color is String and (color as String).strip_edges().is_valid_int():
			colors.append(int(color))
	return colors
