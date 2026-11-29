class_name CutOffLook
extends RefCounted
## Where the game of a host cut off from its players may have gone on without it, GAME.md 10.8, see
## [HostHandover]: to the player it named to host after it, whom everybody else took it to as they
## lost it. Remembered while the host still hears them, as the connection forgets them once it lets
## go of them: on Steam the account the lobby names, see [constant SteamLobby.NEXT_KEY]; off Steam
## the line it last told them, each at the address it reaches them at, see
## [method HostControls.succession_line], the port and the password. Looked for once they have all
## gone quiet: on Steam the one named saying in the lobby they took the game on from this machine,
## see [constant SteamLobby.TOOK_KEY]; off Steam a game answering at the address of anybody in the
## line, on the port, see [HostProbe].

## How often what was named is taken again while the host still hears its players, in seconds; and
## how often each in line is asked again, and how long each asking waits, in milliseconds, as a
## player following the next host asks, see [HostHandover].
const REMEMBER_EVERY := 1.0
const ASK_EVERY := 1.0
const ASK_FOR := 1000

## On Steam: the account named to host next, 0 for nobody.
var named := 0
## Off Steam: the line, each by peer, address and name; the port; and the password the game had.
var line: Array = []
var port := 0
var password := ""

var _remember_left := 0.0
## The asking at each in line, by their place in it; how long until each is asked again; and this
## machine's own addresses, never asked, where its own game answers on the same port.
var _probes: Dictionary[int, HostProbe] = {}
var _ask_left: Dictionary[int, float] = {}
var _own: PackedStringArray = []


## Who hosts after the host of [param session] taken again, every [constant REMEMBER_EVERY]
## seconds, while it still hears its players.
func remember(session: NetSession, delta: float) -> void:
	_remember_left -= delta
	if _remember_left > 0.0:
		return
	_remember_left = REMEMBER_EVERY
	if Store.steam_game():
		named = Store.steam.lobbies.named_next()
		return
	line = session.host_controls.succession_line()
	var config := Game.pending_config
	port = config.port if config != null else NetSession.DEFAULT_PORT
	password = session.door.password


## Whether anybody was named to host after the host, who could have taken the game on.
func anybody() -> bool:
	if Store.steam_game():
		return named != 0 and Store.steam.lobbies.has_member(Store.steam.lobbies.id, named)
	return not line.is_empty()


## Looking started afresh.
func start() -> void:
	_probes.clear()
	_ask_left.clear()
	_own = IP.get_local_addresses()


## The game found gone on without this machine, GAME.md 10.8: on Steam the account hosting it, as
## "account"; off Steam the one in line whose game answers, as the line has them, their "address"
## and "name" among it; or empty while it is not. Off Steam everybody in line is asked at once,
## each again a moment after their asking fails, see [constant ASK_EVERY].
func look(delta: float) -> Dictionary:
	if Store.steam_game():
		var said := Store.steam.lobbies.said_by(named, SteamLobby.TOOK_KEY)
		return {"account": named} if named != 0 and said == str(Store.steam.account) else {}
	for place: int in line.size():
		var entry: Dictionary = line[place]
		var address := str(entry.get("address", ""))
		if address.is_empty() or address in _own:
			continue
		_ask_left[place] = _ask_left.get(place, 0.0) - delta
		var probe: HostProbe = _probes.get(place)
		if probe == null or (probe.failed and _ask_left[place] <= 0.0):
			probe = HostProbe.new(address, port, ASK_FOR)
			_probes[place] = probe
			_ask_left[place] = ASK_EVERY
		probe.poll()
		if probe.reached:
			return entry
	return {}
