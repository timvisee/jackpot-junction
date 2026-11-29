class_name ReconnectOffer
extends RefCounted
## The game this machine dropped out of, offered back, GAME.md 10.8. A client of a game hosted
## somewhere else, on Steam, on the network here or at a dedicated server, that left it other than
## on purpose, its connection lost, the handover to a new host given up, or the game crashed or
## killed, is offered a way back in at the menus, see [ReconnectPrompt]. What it plays is kept on
## disk while it plays, see [ReconnectWatch], and a clean leave forgets it: Leave, Quit, the game
## over, shown out. Whatever is left behind is the drop. It holds for
## [constant RejoinSeats.KEPT_FOR] after this machine was last in the game, as the rejoin secret
## that gets the player their own kart back does. Put off with Not now, it is asked no more, and
## waits on Play Online instead, see [method put_off] and [RainCheckEntry].

## What kind of game it was: one through a Steam lobby, one at a player's machine on the game's own
## network, or one of a dedicated server's.
const STEAM := "steam"
const LAN := "lan"
const SERVER := "server"


## Keeps the game [param session] plays at another's, as [param config] joined it, for
## [constant RejoinSeats.KEPT_FOR] from now: where it is, whose it is, and how to knock there again.
## The rejoin secret this machine holds for it is kept as long.
static func keep(session: NetSession, config: MatchConfig) -> void:
	var settings := Game.settings
	if settings == null or session == null or session.is_host or config == null:
		return
	if config.online != "join" or config.dedicated or Demo.on:
		return
	var until := Time.get_unix_time_from_system() + RejoinSeats.KEPT_FOR
	var record := {"until": until, "watching": session.watching}
	if config.steam:
		var lobby := config.steam_lobby
		if lobby == 0 and Store.on():
			lobby = Store.steam.lobbies.id
		if lobby == 0:
			return
		record.merge({"kind": STEAM, "lobby": lobby, "account": config.steam_host})
	elif config.address.is_empty():
		return
	else:
		var kind := LAN if config.server.is_empty() else SERVER
		record.merge({"kind": kind, "address": config.address, "port": config.port})
		record["password"] = config.password
		if kind == SERVER:
			record.merge({"server": config.server, "server_name": config.server_name})
			record["server_password"] = config.server_password
		RejoinSeats.still_in(config, until)
	record["host"] = host_of(session, config)
	# The host's name comes a moment after the game does: one known before is not forgotten.
	var before := settings.reconnect
	if str(record["host"]).is_empty() and same(before, record):
		record["host"] = str(before.get("host", ""))
	settings.reconnect = record
	settings.save_to_disk()


## Whether [param one] and [param other] are the same game, by where it is.
static func same(one: Dictionary, other: Dictionary) -> bool:
	for key: String in ["kind", "lobby", "address", "port", "server"]:
		if str(one.get(key, "")) != str(other.get(key, "")):
			return false
	return true


## Whose the game [param session] plays is, by name, as [param config] joined it or the host has
## told it since; empty while nobody has said.
static func host_of(session: NetSession, config: MatchConfig) -> String:
	if config.steam and not config.steam_name.is_empty():
		return PlayerNames.clean(config.steam_name)
	var named := session.host_controls.succession_host
	if named.is_empty():
		for guest: Dictionary in session.host_controls.guests():
			if bool(guest.get("host", false)):
				named = str(guest.get("name", ""))
	return PlayerNames.clean(named)


## Put off: asked about no more, over the title or anywhere else, but kept on Play Online for the
## player to go back to while it holds, see [method waiting].
static func put_off() -> void:
	var settings := Game.settings
	if settings == null or settings.reconnect.is_empty():
		return
	settings.reconnect["put_off"] = true
	settings.save_to_disk()


## Forgotten: left on purpose, or offered and answered.
static func drop() -> void:
	var settings := Game.settings
	if settings == null or settings.reconnect.is_empty():
		return
	settings.reconnect = {}
	settings.save_to_disk()


## The game kept, while it holds, or empty.
static func kept() -> Dictionary:
	var settings := Game.settings
	if settings == null:
		return {}
	var record := settings.reconnect
	if float(record.get("until", 0.0)) < Time.get_unix_time_from_system():
		return {}
	var kind := str(record.get("kind", ""))
	if kind == STEAM:
		return record if int(record.get("lobby", 0)) != 0 else {}
	if kind not in [LAN, SERVER] or str(record.get("address", "")).is_empty():
		return {}
	var port := int(record.get("port", 0))
	return record if port > 0 and port <= 65535 else {}


## Whether the game kept is to be asked about now: one holds and is not put off, see
## [method put_off], this machine plays in no game, the demo for a booth is not running, and Steam
## is there for a Steam game; with [param server], only a game of the dedicated server at that
## address and port.
static func due(server := "") -> bool:
	return _can_go_back() and not bool(kept().get("put_off", false)) and _of_server(server)


## Whether the game kept was put off and waits on Play Online to be gone back to, see
## [method put_off]: as [method due] has it otherwise.
static func waiting() -> bool:
	return _can_go_back() and bool(kept().get("put_off", false))


## Whether there is a game kept to go back to now: one holds, this machine plays in no game, the
## demo for a booth is not running, and Steam is there for a Steam game.
static func _can_go_back() -> bool:
	var record := kept()
	if record.is_empty() or Net.online() or Demo.on:
		return false
	return str(record["kind"]) != STEAM or Store.on()


## Whether the game kept is one of the dedicated server [param server], an address and a port, or
## [param server] is empty.
static func _of_server(server: String) -> bool:
	return server.is_empty() or str(kept().get("server", "")) == server


## Where the game [param record] keeps may be found off Steam, in order, each an address and a
## port: where it was joined, and on the game's own network everybody in line to host it after, as
## the rejoin secret has them, should its host have gone since.
static func places(record: Dictionary) -> Array:
	var address := str(record.get("address", ""))
	var port := int(record.get("port", 0))
	var first := "%s:%d" % [address, port]
	var found: Array = [[address, port]]
	if str(record.get("kind", "")) != LAN:
		return found
	var held: Variant = Game.settings.rejoin.get("places", PackedStringArray())
	if not (held is PackedStringArray or held is Array) or first not in held:
		return found
	for each: Variant in held:
		var place := str(each)
		var split := place.rfind(":")
		if place != first and split > 0:
			found.append([place.left(split), int(place.substr(split + 1))])
	return found


## The configuration for joining the game [param record] keeps again, at [param address] and
## [param port], one of its [method places], to play in it or to watch it as before; for a Steam
## game, through its lobby.
static func config_at(record: Dictionary, address: String, port: int) -> MatchConfig:
	var config := MatchConfig.from_settings(Game.settings)
	config.online = "join"
	config.watching = bool(record.get("watching", false))
	var named: Array[String] = [PlayerNames.clean(Game.settings.player_names[0])]
	config.human_names = named
	if str(record.get("kind", "")) == STEAM:
		config.steam = true
		config.steam_lobby = int(record.get("lobby", 0))
		config.steam_host = int(record.get("account", 0))
		config.steam_name = str(record.get("host", ""))
		return config
	config.address = address
	config.port = port
	config.password = str(record.get("password", ""))
	config.server = str(record.get("server", ""))
	config.server_name = str(record.get("server_name", ""))
	config.server_password = str(record.get("server_password", ""))
	return config
