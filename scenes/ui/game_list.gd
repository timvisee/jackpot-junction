class_name GameList
extends VBoxContainer
## Games there are to join, a row each, GAME.md 9.3: a button with the game's name, the one its host
## gave it or else whose it is, over a smaller line in gray saying whether it is in the lobby or on
## which map, how many play in it of how many may and whether it wants a password, which joins it;
## and an eye beside it, which watches it instead. A game this version cannot play can be neither,
## and one whose host lets nobody watch cannot be watched. Play Online's Steam tab lists Steam
## games in one, 10.8, its LAN tab the games found on the network, 9.3, and a server's games screen
## that server's, 9.3a.
##
## A game that says the colors of its people, see [ListedGame], which every host on this version
## does, says how it is played rather than how many play in it, and draws its seats and ping at the
## row's end instead, see [GameSeats], with a padlock after its name when it wants a password and
## Friend when a Steam friend is in it. A full one cannot be joined, says so, and can still be
## watched. A row only timed again keeps its place and the cursor, its ping changed where it is.

## [param game] chosen, to play in, [param mode] "join", or to watch, "watch".
signal chosen(game: Dictionary, mode: String)

## The longest map a game is said to be on, "Crossfire, map 2 of 3", as a host on the network says
## it.
const MAP_LENGTH := 48
## The Friend and Full tags: their ink, the gold's, and a full game's gray; and the padlock's ink
## and how big it is.
const FRIEND_FILL := Palette.CHIP_GOLD
const FULL_FILL := Color(0.36, 0.35, 0.4)
const LOCK_INK := Color(0.72, 0.71, 0.77)
const LOCK_SIZE := 18.0
## The tags, by what their labels are named; what each says is [method tag_words]'s. NO_TRANSLATE
const FRIEND_TAG := "Friend"
const FULL_TAG := "Full"
## How a game is played on a single map, as [method ListedGame.mode_of] says it, shown through
## tr().
const SINGLE_MAP := "Single map, %d min"

## The games as last shown, each without its ping, to tell a list only timed again from a new one.
var _shown: Array = []


func _init() -> void:
	add_theme_constant_override("separation", 8)


## The rows made again for [param games], which is while a pad's cursor may be on one: it stays on
## the same button of the same game if that is still there, and goes to [param fallback] if not.
## The same games with nothing but their ping changed keep their rows, the ping changed on them.
func show_games(games: Array[Dictionary], fallback: Control) -> void:
	var unpinged := games.map(
		func(game: Dictionary) -> Dictionary:
			var without := game.duplicate()
			without.erase("ping")
			return without
	)
	if unpinged == _shown and get_child_count() == games.size():
		for game: Dictionary in games:
			_timed_again(game)
		return
	_shown = unpinged
	var had := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var kept := ""
	if had != null and is_ancestor_of(had):
		kept = String(had.name)
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	for game: Dictionary in games:
		add_child(_row(game))
	if kept.is_empty():
		return
	var again := find_child(kept, true, false) as Button
	if again != null and not again.disabled:
		again.grab_focus()
	elif fallback != null:
		fallback.grab_focus()


## What [param game] is called: the name its host gave it, or else whose it is, "Ann's game".
static func title_of(game: Dictionary) -> String:
	# As this player's Steam filter lets them be seen, GAME.md 10.8, written by the host.
	var host := int(game.get("steam_host", 0))
	var given := SteamWords.heard(str(game.get("title", "")), host)
	var title := PlayerNames.clean(given, PlayerNames.TITLE_LENGTH)
	if not title.is_empty():
		return title
	return default_title(SteamWords.heard(str(game.get("name", "")), host))


## What a game hosted by [param host] is called when it was given no name, or by a host with none.
static func default_title(host: String) -> String:
	var named := PlayerNames.clean(host)
	if named.is_empty():
		# TRANSLATORS: A game in a list of games, named after its host, who has no name.
		return Lang.t("Host's game")
	# TRANSLATORS: A game in a list of games with no name of its own, named after its host: Ann's.
	return Lang.t("%s's game") % named


## How [param game] stands, in a line under its name: in the lobby or on which map, how many play
## in it and may, and the rest; whether it wants a password only with [param locked], which a row
## with a padlock leaves to it.
static func describe(game: Dictionary, locked := true) -> String:
	var where := Lang.t("In the lobby")
	if not game["lobby"]:
		var map := map_words(PlayerNames.clean(str(game.get("map", "")), MAP_LENGTH))
		where = Lang.t("Playing %s") % map if not map.is_empty() else Lang.t("Playing")
	var parts: PackedStringArray = [where]
	if bool(game.get("chips", false)):
		var mode := mode_words(PlayerNames.clean(str(game.get("mode", "")), MAP_LENGTH))
		if not mode.is_empty():
			parts.append(mode)
	else:
		var most := int(game["most"])
		var count := Lang.tn("{players}/{most} player", "{players}/{most} players", most)
		parts.append(count.format({"players": int(game["players"]), "most": most}))
	if game["password"] and locked:
		# TRANSLATORS: In the line under a game's name in a list of games: it wants a password.
		parts.append(Lang.t("password"))
	if not NetDoor.compatible(Game.version(), str(game["version"])):
		# TRANSLATORS: In the line under a game's name in a list of games: the version it plays.
		parts.append(Lang.t("version %s") % game["version"])
	return " · ".join(parts)


## [param said], the map a game on the network says it is on, in the language spoken: written in
## English on the wire, "Crossfire, map 2 of 3" in a Grand Prix, see [method LanBeacon.map_of], and
## read back here into the map and how far along it is.
static func map_words(said: String) -> String:
	var parts := said.split(", map ", true, 1)
	var leg := parts[1].split(" of ") if parts.size() == 2 else PackedStringArray()
	if leg.size() != 2 or not leg[0].is_valid_int() or not leg[1].is_valid_int():
		return Lang.t(said)
	var words := Lang.t("{map}, map {leg} of {legs}")
	return words.format({"map": Lang.t(parts[0]), "leg": int(leg[0]), "legs": int(leg[1])})


## What the tag [param tag] says, in the language spoken.
static func tag_words(tag: String) -> String:
	if tag == FULL_TAG:
		# TRANSLATORS: A tag after a game's name in a list of games: every seat in it is taken.
		return Lang.t("Full", &"game")
	# TRANSLATORS: A tag after a game's name in a list of games: a Steam friend is in it.
	return Lang.t("Friend")


## How a game is played, as its host said it in English, see [method ListedGame.mode_of], in the
## language spoken: "Single map, 5 min · Teams" a part at a time.
static func mode_words(said: String) -> String:
	var parts := PackedStringArray()
	var before := SINGLE_MAP.get_slice("%d", 0)
	var after := SINGLE_MAP.get_slice("%d", 1)
	for part: String in said.split(" · ", false):
		var minutes := part.trim_prefix(before).trim_suffix(after)
		if part.begins_with(before) and part.ends_with(after) and minutes.is_valid_int():
			parts.append(Lang.t(SINGLE_MAP) % int(minutes))
		else:
			parts.append(Lang.t(part))
	return " · ".join(parts)


## Where [param game] is hosted, for its tooltip: the host's address and port, for a game found on
## the network, or nothing for a server's, which is at the server's address already said over the
## list.
static func where(game: Dictionary) -> String:
	if not game.has("address"):
		return ""
	return Lang.t("Host: %s") % ("%s:%d" % [game["address"], int(game["port"])])


## One game: the button that joins it, saying what it is, and where it is hosted when a pointer
## rests on it, and the eye beside it.
func _row(game: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var playable := NetDoor.compatible(Game.version(), str(game["version"]))
	var join := MenuTheme.button("", Type.BODY)
	join.name = "Join%d" % int(game["id"])
	var chips := bool(game.get("chips", false))
	MenuTheme.two_lines(join, title_of(game), describe(game, not chips), ServerList.WHERE_INK)
	var full := is_full(game)
	if chips:
		_seats_on(join, game, full)
	# Its words dimmed with it, which are not the button's own.
	if not playable or full:
		join.get_node("Words").modulate.a = 0.5
	join.custom_minimum_size = Vector2(0.0, 64.0)
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join.disabled = not playable or full
	join.tooltip_text = where(game)
	join.pressed.connect(func() -> void: chosen.emit(game, "join"))
	row.add_child(join)
	var watch := IconButton.of(IconButton.Kind.EYE, tr("Watch"))
	watch.name = "Watch%d" % int(game["id"])
	watch.disabled = not playable or not bool(game.get("watching", true))
	watch.tooltip_text = (
		tr("Watch without a kart") if not watch.disabled else tr("Not open to watchers")
	)
	watch.pressed.connect(func() -> void: chosen.emit(game, "watch"))
	row.add_child(watch)
	return row


## Whether [param game] has no seat left, a Steam game's, GAME.md 10.8: it can only be watched.
static func is_full(game: Dictionary) -> bool:
	var most := int(game.get("most", 0))
	return bool(game.get("chips", false)) and most > 0 and int(game.get("players", 0)) >= most


## A row of a game that says its people's colors: its words on the left, the seats and the ping at
## the end, see [GameSeats], and after its name a padlock and its tags; its whole standing said in
## words for a screen reader.
func _seats_on(join: Button, game: Dictionary, full: bool) -> void:
	var words := join.get_node("Words") as VBoxContainer
	words.offset_left = 22.0
	words.offset_right = -(GameSeats.WIDTH + 22.0)
	for line: Node in words.get_children():
		(line as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var tags := _tags_of(game, full)
	var locked := bool(game["password"])
	if not tags.is_empty() or locked:
		var named := words.get_node("Name") as Label
		var row := HBoxContainer.new()
		row.name = "NameRow"
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.add_child(row)
		words.move_child(row, named.get_index())
		words.remove_child(named)
		row.add_child(named)
		# As wide as its words beside the tags, where trimming would shrink it to nothing.
		named.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		if locked:
			row.add_child(_padlock())
		for tag: String in tags:
			row.add_child(_tag(tag, FULL_FILL if tag == FULL_TAG else FRIEND_FILL))
	var seats := GameSeats.of(game)
	seats.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	seats.offset_left = -(GameSeats.WIDTH + 18.0)
	seats.offset_right = -18.0
	join.add_child(seats)
	_say_row(join, game, full)


## The tags after [param game]'s name: Friend for a Steam friend's, and Full for a [param full] one.
static func _tags_of(game: Dictionary, full: bool) -> Array[String]:
	var tags: Array[String] = []
	if bool(game.get("friend", false)):
		tags.append(FRIEND_TAG)
	if full:
		tags.append(FULL_TAG)
	return tags


## [param game]'s whole standing on its button [param join], in words for a screen reader: how it
## stands, how many are in it, its ping and its tags.
func _say_row(join: Button, game: Dictionary, full: bool) -> void:
	var most := int(game.get("most", 0))
	var seated := tr_n("{people} of {most} player", "{people} of {most} players", most)
	var standing: PackedStringArray = [
		seated.format({"people": int(game.get("players", 0)), "most": most})
	]
	var bots := int(game.get("bots", 0))
	if bots > 0:
		standing.append(tr_n("%d bot", "%d bots", bots) % bots)
	var ping := int(game.get("ping", SteamPublic.NO_PING))
	if ping >= 0:
		standing.append(tr("%d ms") % ping)
	var parts: PackedStringArray = [describe(game), ", ".join(standing)]
	var tags := _tags_of(game, full)
	if not tags.is_empty():
		parts.append(
			", ".join(
				PackedStringArray(tags.map(func(tag: String) -> String: return tag_words(tag)))
			)
		)
	ScreenReader.name(join, title_of(game), " · ".join(parts))


## [param game] timed again, its row kept: the ping its seats show, and what its button says.
func _timed_again(game: Dictionary) -> void:
	var join := find_child("Join%d" % int(game["id"]), true, false) as Button
	var seats := join.get_node_or_null("Seats") as GameSeats if join != null else null
	var ping := int(game.get("ping", SteamPublic.NO_PING))
	if seats == null or seats.ping == ping:
		return
	seats.ping = ping
	seats.queue_redraw()
	_say_row(join, game, is_full(game))


## The padlock after the name of a game that wants a password, in the gray of the line under it.
static func _padlock() -> Control:
	var lock := Control.new()
	lock.name = "Padlock"
	lock.custom_minimum_size = Vector2(LOCK_SIZE, LOCK_SIZE)
	lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.draw.connect(
		func() -> void:
			var box := Rect2(Vector2.ZERO, lock.size)
			IconPress.draw(lock, box, &"ui_padlock", LOCK_INK, IconPress.Ground.PAPER)
	)
	return lock


## A tag after a game's name, its word in small capitals on [param fill].
static func _tag(word: String, fill: Color) -> Label:
	var tag := Label.new()
	tag.name = word + "Tag"  # NO_TRANSLATE
	tag.text = tag_words(word).to_upper()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Type.set_font(tag, Type.STRONG, Type.SMALL - 2)
	Type.ink(tag, HouseTheme.ON_FOIL if fill == FRIEND_FILL else HouseTheme.WORDS)
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(4)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	tag.add_theme_stylebox_override("normal", style)
	return tag


## What the row of the game [param id] says, its name over how it stands, for asking what it shows.
func row_text(id: int) -> String:
	return MenuTheme.lines_of(find_child("Join%d" % id, true, false) as Button)
