# gdlint: disable=max-public-methods
class_name FakeSteam
extends RefCounted
## Steam as the tests see it, GAME.md 10.8: the GodotSteam methods [SteamStore] calls, by
## GodotSteam's own names, answering as Steam would and keeping what it was told, so that no test
## ever talks to the real thing.

# Every call SteamStore makes, by GodotSteam's own name, however many: the two rules off at the top.
# gdlint: disable=function-name

signal lobby_created(result: int, lobby: int)
signal lobby_joined(lobby: int, permissions: int, locked: bool, response: int)
signal join_requested(lobby: int, friend: int)
signal lobby_chat_update(lobby: int, changed: int, making_change: int, state: int)
signal floating_gamepad_text_input_dismissed
signal dlc_installed(app: int)
signal overlay_toggled(active: bool, user_initiated: bool, app_id: int)
signal lobby_match_list(lobbies: Array)
signal number_of_current_players(success: int, players: int)

## What starting answers, [constant SteamStore.STARTED] or why not.
var status := SteamStore.STARTED
## Whether Steam would rather start the game itself.
var restarts := false
var account := 76561197960287930
var persona := "Ann"
## The language the game is in on Steam, by Steam's name for it.
var game_language := "english"
## Every call made, its name and arguments, oldest first.
var calls: Array[String] = []
## The achievements the app has on Steamworks, by name; empty for an app that takes any.
var known: Array[String] = []
## Whether Steam takes nothing yet, as while it is still reading the account at the start.
var busy := false
var achieved: Dictionary[String, bool] = {}
var stats: Dictionary[String, int] = {}
## How many times it was asked to keep what it was told.
var stores := 0
## Its rich presence, key by key.
var presence: Dictionary[String, String] = {}
## The lobbies there are, by id: their data, owner, type and members, and the next id to make.
var lobbies: Dictionary[int, Dictionary] = {}
var next_lobby := 109775241000000001
## Whether Steam's overlay is up for the game, and the friends it was asked to invite.
var overlay := true
var invited: Array[int] = []
## Friends' names, by account.
var friends: Dictionary[int, String] = {}
## Steam Input's pads, by the index the engine gives each: its handle and its type.
var pad_handles: Dictionary[int, int] = {}
var pad_types: Dictionary[int, int] = {}
## Whether joining a lobby is answered, as Steam does a moment later; off, never.
var answers := true
## The DLCs the account owns.
var dlcs: Array[int] = []
## The app each friend plays and the lobby they are in, by account, and who is online.
var playing: Dictionary[int, Dictionary] = {}
var online: Array[int] = []
## Steam's own hardware the game runs on, GodotSteam's `SteamHardwareType`, 1 for a Steam Deck,
## and whether Steam is in Big Picture.
var hardware := SteamStore.NOT_STEAM_HARDWARE
var big_picture := false
## Whether Steam puts its floating keyboard up when asked, and whether it is up.
var keyboard_shows := true
var keyboard_up := false
## What it was told for the timeline of its game recording, GAME.md 10.8: every event marked,
## oldest first, with its words, icon, priority, offset, clip and handle, a stretch's length or
## whether it is still open; the game mode and tooltip it shows now; its game phases, oldest first;
## and the last handle given.
var timeline: Array[Dictionary] = []
var timeline_mode := 0
var tooltip := ""
var phases: Array[Dictionary] = []
var next_handle := 0
## The accounts the player has blocked, GAME.md 10.8.
var blocked: Array[int] = []
## Where this machine is on Steam's network, empty until measured, and the ping to each place a
## host may be, in milliseconds.
var here := "ams"
var pings: Dictionary[String, int] = {}
## Whether a list of public games is answered at once; off, only on [method answer_list]. The
## filters of the list being asked for, and how far it looks.
var lists_answer := true
var list_filters: Array[String] = []
var list_distance := -1
## How many play the game right now.
var players_now := 0
## Words Steam's text filter covers up, as a player's Steam setting has it.
var rude: Array[String] = []


func restartAppIfNecessary(app_id: int) -> bool:
	calls.append("restartAppIfNecessary %d" % app_id)
	return restarts


func steamInitEx(app_id: int, embed_callbacks: bool) -> Dictionary:
	calls.append("steamInitEx %d %s" % [app_id, embed_callbacks])
	return {"status": status, "verbal": "" if status == SteamStore.STARTED else "No Steam here"}


func getSteamID() -> int:
	return account


func getPersonaName() -> String:
	return persona


func getCurrentGameLanguage() -> String:
	return game_language


func setAchievement(achievement_name: String) -> bool:
	calls.append("setAchievement %s" % achievement_name)
	if busy or (not known.is_empty() and achievement_name not in known):
		return false
	achieved[achievement_name] = true
	return true


func getAchievement(achievement_name: String) -> Dictionary:
	var there := known.is_empty() or achievement_name in known
	return {"ret": there, "achieved": achieved.get(achievement_name, false)}


func setStatInt(stat_name: String, value: int) -> bool:
	calls.append("setStatInt %s %d" % [stat_name, value])
	if busy:
		return false
	stats[stat_name] = value
	return true


func getStatInt(stat_name: String) -> int:
	return stats.get(stat_name, 0)


func storeStats() -> bool:
	stores += 1
	return true


func getNumAchievements() -> int:
	return known.size()


func getAchievementName(achievement_index: int) -> String:
	return known[achievement_index]


func resetAllStats(_achievements_too: bool) -> bool:
	achieved.clear()
	stats.clear()
	return true


func setRichPresence(key: String, value: String) -> bool:
	calls.append("setRichPresence %s %s" % [key, value])
	if value.is_empty():
		presence.erase(key)
	else:
		presence[key] = value
	return true


func clearRichPresence() -> void:
	presence.clear()


func createLobby(lobby_type: int, max_members: int) -> void:
	calls.append("createLobby %d %d" % [lobby_type, max_members])
	var lobby := next_lobby
	next_lobby += 1
	lobbies[lobby] = {"data": {}, "owner": account, "type": lobby_type, "members": [account]}
	lobby_created.emit(1, lobby)


func joinLobby(lobby: int) -> void:
	calls.append("joinLobby %d" % lobby)
	if lobbies.has(lobby):
		lobbies[lobby]["members"].append(account)
	if answers:
		lobby_joined.emit(lobby, 0, false, 1 if lobbies.has(lobby) else 2)


func leaveLobby(lobby: int) -> void:
	calls.append("leaveLobby %d" % lobby)
	if lobbies.has(lobby):
		lobbies[lobby]["members"].erase(account)


## Only the lobby's owner may, as on Steam.
func setLobbyData(lobby: int, key: String, value: String) -> bool:
	if not lobbies.has(lobby) or lobbies[lobby]["owner"] != account:
		return false
	lobbies[lobby]["data"][key] = value
	return true


func getLobbyData(lobby: int, key: String) -> String:
	return lobbies[lobby]["data"].get(key, "") if lobbies.has(lobby) else ""


func getLobbyOwner(lobby: int) -> int:
	return lobbies[lobby]["owner"] if lobbies.has(lobby) else 0


func setLobbyMemberData(lobby: int, key: String, value: String) -> void:
	member_says(lobby, account, key, value)


func getLobbyMemberData(lobby: int, member: int, key: String) -> String:
	if not lobbies.has(lobby):
		return ""
	var said: Dictionary = lobbies[lobby].get("member_data", {})
	return str((said.get(member, {}) as Dictionary).get(key, ""))


## What [param member] says of themselves in [param lobby], [param value] under [param key], as
## their own game would, for a test to set another player's.
func member_says(lobby: int, member: int, key: String, value: String) -> void:
	if not lobbies.has(lobby):
		return
	var said: Dictionary = lobbies[lobby].get_or_add("member_data", {})
	(said.get_or_add(member, {}) as Dictionary)[key] = value


func getFriendPersonaName(friend: int) -> String:
	return friends.get(friend, "")


func isOverlayEnabled() -> bool:
	return overlay


func activateGameOverlayInviteDialog(lobby: int) -> void:
	calls.append("activateGameOverlayInviteDialog %d" % lobby)


func activateGameOverlayToStore(app: int, flag: int) -> void:
	calls.append("activateGameOverlayToStore %d %d" % [app, flag])


func activateGameOverlayToUser(kind: String, steam_id: int) -> void:
	calls.append("activateGameOverlayToUser %s %d" % [kind, steam_id])


func inviteUserToLobby(_lobby: int, friend: int) -> bool:
	invited.append(friend)
	return true


## A friend's lobby, as another game made it, for a test to join.
func friends_lobby(owner: int, data: Dictionary) -> int:
	var lobby := next_lobby
	next_lobby += 1
	lobbies[lobby] = {"data": data.duplicate(), "owner": owner, "type": 1, "members": [owner]}
	return lobby


func getFriendCount(_flags: int) -> int:
	return friends.size()


func getFriendByIndex(index: int, _flags: int) -> int:
	return friends.keys()[index]


func getFriendGamePlayed(friend: int) -> Dictionary:
	return playing.get(friend, {})


func getFriendPersonaState(friend: int) -> int:
	return 1 if friend in online else 0


func requestLobbyData(lobby: int) -> bool:
	calls.append("requestLobbyData %d" % lobby)
	return true


func setLobbyType(lobby: int, lobby_type: int) -> bool:
	calls.append("setLobbyType %d %d" % [lobby, lobby_type])
	if lobbies.has(lobby):
		lobbies[lobby]["type"] = lobby_type
	return true


## A stranger's public game, as another game made it, for a test to find on the list: as far away
## as [param distance], [constant SteamPublic.CLOSE] and the rest.
func public_lobby(owner: int, data: Dictionary, distance := SteamPublic.CLOSE) -> int:
	var lobby := friends_lobby(owner, data)
	lobbies[lobby]["type"] = SteamLobby.PUBLIC
	lobbies[lobby]["distance"] = distance
	return lobby


func setLobbyOwner(lobby: int, owner: int) -> bool:
	calls.append("setLobbyOwner %d %d" % [lobby, owner])
	if not lobbies.has(lobby):
		return false
	lobbies[lobby]["owner"] = owner
	return true


func getNumLobbyMembers(lobby: int) -> int:
	return (lobbies[lobby]["members"] as Array).size() if lobbies.has(lobby) else 0


func getLobbyMemberByIndex(lobby: int, index: int) -> int:
	return int(lobbies[lobby]["members"][index]) if lobbies.has(lobby) else 0


func initRelayNetworkAccess() -> void:
	calls.append("initRelayNetworkAccess")


func getFriendRelationship(steam_id: int) -> int:
	if steam_id in blocked:
		return SteamLobby.BLOCKED
	return 3 if friends.has(steam_id) else 0


func addRequestLobbyListStringFilter(key: String, value: String, comparison: int) -> void:
	list_filters.append("%s=%s" % [key, value] if comparison == SteamPublic.EQUAL else key)


func addRequestLobbyListDistanceFilter(distance: int) -> void:
	list_distance = distance


func addRequestLobbyListResultCountFilter(_count: int) -> void:
	pass


func requestLobbyList() -> void:
	calls.append("requestLobbyList %d" % list_distance)
	if lists_answer:
		answer_list()


## The public lobbies the list asked for says, as Steam answers a moment later.
func answer_list() -> void:
	var found: Array = []
	for lobby: int in lobbies:
		var each: Dictionary = lobbies[lobby]
		if each["type"] != SteamLobby.PUBLIC or int(each.get("distance", 0)) > list_distance:
			continue
		var fits := true
		for filter: String in list_filters:
			var said := filter.split("=")
			if said.size() == 2 and str(each["data"].get(said[0], "")) != said[1]:
				fits = false
		if fits:
			found.append(lobby)
	list_filters.clear()
	lobby_match_list.emit(found)


func getLocalPingLocation() -> Dictionary:
	return {"location": here.to_utf8_buffer(), "age": 1} if not here.is_empty() else {}


func convertPingLocationToString(location: PackedByteArray) -> String:
	return location.get_string_from_utf8()


func parsePingLocationString(string: String) -> Dictionary:
	return {"success": true, "ping_location": string.to_utf8_buffer()}


func estimatePingTimeFromLocalHost(location: PackedByteArray) -> int:
	return pings.get(location.get_string_from_utf8(), -1)


func getNumberOfCurrentPlayers() -> void:
	number_of_current_players.emit(1, players_now)


func setPlayedWith(steam_id: int) -> void:
	calls.append("setPlayedWith %d" % steam_id)


func initFilterText() -> bool:
	return true


func filterText(_context: int, _steam_id: int, message: String) -> String:
	var said := message
	for word: String in rude:
		said = said.replace(word, "*".repeat(word.length()))
	return said


func inputInit(_explicitly_call_run_frame: bool) -> bool:
	calls.append("inputInit")
	return true


func getControllerForGamepadIndex(index: int) -> int:
	return pad_handles.get(index, 0)


func getInputTypeForHandle(handle: int) -> int:
	return pad_types.get(handle, 0)


func isDLCInstalled(dlc: int) -> bool:
	return dlc in dlcs


func isRunningOnSteamHardware() -> int:
	return hardware


func isSteamInBigPictureMode() -> bool:
	return big_picture


func showFloatingGamepadTextInput(
	input_mode: int,
	text_field_x_position: int,
	text_field_y_position: int,
	text_field_width: int,
	text_field_height: int
) -> bool:
	var rect := [text_field_x_position, text_field_y_position, text_field_width, text_field_height]
	calls.append("showFloatingGamepadTextInput %d %d %d %d %d" % ([input_mode] + rect))
	keyboard_up = keyboard_up or keyboard_shows
	return keyboard_shows


func dismissFloatingGamepadTextInput() -> bool:
	calls.append("dismissFloatingGamepadTextInput")
	var was := keyboard_up
	keyboard_up = false
	return was


## The player putting the floating keyboard away, by its own close, as Steam tells the game.
func close_keyboard() -> void:
	keyboard_up = false
	floating_gamepad_text_input_dismissed.emit()


func addInstantaneousTimelineEvent(
	title: String,
	description: String,
	icon: String,
	icon_priority: int,
	start_offset_seconds: float,
	possible_clip: int
) -> int:
	return _marked(title, description, icon, icon_priority, start_offset_seconds, possible_clip)


func addRangeTimelineEvent(
	title: String,
	description: String,
	icon: String,
	icon_priority: int,
	start_offset_seconds: float,
	duration_seconds: float,
	possible_clip: int
) -> int:
	var handle := _marked(
		title, description, icon, icon_priority, start_offset_seconds, possible_clip
	)
	timeline[-1]["lasting"] = duration_seconds
	return handle


func startRangeTimelineEvent(
	title: String,
	description: String,
	icon: String,
	icon_priority: int,
	start_offset_seconds: float,
	possible_clip: int
) -> int:
	var handle := _marked(
		title, description, icon, icon_priority, start_offset_seconds, possible_clip
	)
	timeline[-1]["open"] = true
	return handle


func endRangeTimelineEvent(event: int, end_offset_seconds: float) -> void:
	calls.append("endRangeTimelineEvent %d %s" % [event, end_offset_seconds])
	for marked: Dictionary in timeline:
		if marked["handle"] == event:
			marked["open"] = false


func setTimelineGameMode(mode: int) -> void:
	calls.append("setTimelineGameMode %d" % mode)
	timeline_mode = mode


func setTimelineTooltip(description: String, _time_delta: float) -> void:
	calls.append("setTimelineTooltip %s" % description)
	tooltip = description


func clearTimelineTooltip(_time_delta: float) -> void:
	calls.append("clearTimelineTooltip")
	tooltip = ""


func startGamePhase() -> void:
	calls.append("startGamePhase")
	phases.append({"id": "", "tags": [], "attributes": {}, "open": true})


func endGamePhase() -> void:
	calls.append("endGamePhase")
	if not phases.is_empty():
		phases[-1]["open"] = false


func setGamePhaseID(phase_id: String) -> void:
	calls.append("setGamePhaseID %s" % phase_id)
	if not phases.is_empty():
		phases[-1]["id"] = phase_id


func addGamePhaseTag(tag_name: String, tag_icon: String, tag_group: String, priority: int) -> void:
	calls.append("addGamePhaseTag %s %s %s %d" % [tag_name, tag_icon, tag_group, priority])
	if not phases.is_empty():
		(phases[-1]["tags"] as Array).append([tag_group, tag_name])


func setGamePhaseAttribute(attribute_group: String, attribute_value: String, priority: int) -> void:
	calls.append("setGamePhaseAttribute %s %s %d" % [attribute_group, attribute_value, priority])
	if not phases.is_empty():
		phases[-1]["attributes"][attribute_group] = attribute_value


func _marked(
	title: String, description: String, icon: String, priority: int, offset: float, clip: int
) -> int:
	next_handle += 1
	var event := {"title": title, "description": description, "icon": icon, "priority": priority}
	event.merge({"offset": offset, "clip": clip, "handle": next_handle})
	timeline.append(event)
	calls.append("timeline %s" % title)
	return next_handle
