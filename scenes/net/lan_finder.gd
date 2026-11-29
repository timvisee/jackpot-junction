class_name LanFinder
extends Node
## The LAN games screen looking for games on the network, GAME.md 9.3: asking about once a second,
## on [constant LanBeacon.PORT] of every machine the network reaches and of this one, and keeping
## whatever answers, for as long as it goes on answering. See [LanBeacon] for the other end.
##
## Each answer is timed, from the question going out to the answer coming in, which is the ping:
## the round trip to the host and back, its frame there included, as a game played with it has it
## too. The first answer of a game to each question counts, and the middle one of the last few, see
## [RoundTrips].

## Something has been found, or has gone.
signal changed

## How often it asks, and how long a game that has stopped answering stays in the list.
const ASK_EVERY := 1.0
const FORGET_AFTER := 3.5
## Where it asks: every machine on the network, and this one, which a broadcast does not always
## reach on its own.
const EVERYWHERE := "255.255.255.255"
const HERE := "127.0.0.1"

## The port hosts listen on, [constant LanBeacon.PORT] unless a test says otherwise.
var listen := LanBeacon.PORT

var _udp := PacketPeerUDP.new()
var _ask_left := 0.0
## Each game heard, by its beacon's id: its answer, the address it came from and when.
var _heard: Dictionary[int, Dictionary] = {}
## When the last question went out, in microseconds; how many have gone out; each game's latest
## round trips, by its beacon's id; and the question each game last answered.
var _asked_at := 0
var _asked := 0
var _round_trips: Dictionary[int, RoundTrips] = {}
var _answered: Dictionary[int, int] = {}


func _ready() -> void:
	_udp.set_broadcast_enabled(true)
	_udp.bind(0)


func _exit_tree() -> void:
	_udp.close()


## The games answering, the ones in the lobby first, then by what they are called: what each
## said, where it is and its ping, see [method ListedGame.heard].
func games() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for game: Dictionary in _heard.values():
		var listed := game.duplicate()
		listed.erase("seen")
		found.append(listed)
	found.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if a["lobby"] != b["lobby"]:
				return a["lobby"]
			return GameList.title_of(a).to_lower() < GameList.title_of(b).to_lower()
	)
	return found


func _process(delta: float) -> void:
	_hear()
	# Asked after what has come in is heard, so nothing that answered the last question is timed
	# from this one.
	_ask_left -= delta
	if _ask_left <= 0.0:
		_ask_left = ASK_EVERY
		for where: String in [EVERYWHERE, HERE]:
			_udp.set_dest_address(where, listen)
			_udp.put_packet(LanBeacon.QUESTION.to_utf8_buffer())
		_asked_at = Time.get_ticks_usec()
		_asked += 1


func _hear() -> void:
	var now := Time.get_ticks_msec()
	var moved := false
	while _udp.get_available_packet_count() > 0:
		var packet := _udp.get_packet()
		var address := _udp.get_packet_ip()
		var said: Variant = bytes_to_var(packet)
		if not said is Dictionary or (said as Dictionary).get("game", "") != LanBeacon.ANSWER:
			continue
		var game := ListedGame.heard(said)
		var id := int(game.get("id", 0))
		var known: Dictionary = _heard.get(id, {})
		# One game heard by the network and by this machine's own address is one game, found at
		# the address the network gave it, which the others can reach too.
		if known.has("address") and address == HERE and known["address"] != HERE:
			address = known["address"]
		game["address"] = address
		game["seen"] = now
		game["ping"] = _timed(id, known.get("ping", SteamPublic.NO_PING))
		moved = moved or known.is_empty() or _changed(known, game)
		_heard[id] = game
	for id: int in _heard.keys():
		if now - int(_heard[id]["seen"]) > FORGET_AFTER * 1000.0:
			_heard.erase(id)
			_round_trips.erase(id)
			_answered.erase(id)
			moved = true
	if moved:
		changed.emit()


## The ping of the game [param id], which was [param was], with the answer just heard from it timed
## if it is its first to the last question.
func _timed(id: int, was: int) -> int:
	if _asked == 0 or _answered.get(id, 0) == _asked:
		return was
	_answered[id] = _asked
	if not _round_trips.has(id):
		_round_trips[id] = RoundTrips.new()
	_round_trips[id].add(roundi((Time.get_ticks_usec() - _asked_at) / 1000.0))
	return _round_trips[id].middle()


## Whether a game says anything different from last time, whatever it is: everything but when it
## was heard, so a field a host starts sending is never one the list misses.
static func _changed(was: Dictionary, now: Dictionary) -> bool:
	var before := was.duplicate()
	var after := now.duplicate()
	before.erase("seen")
	after.erase("seen")
	return before != after
