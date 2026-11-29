class_name NetPing
extends Node
## How long the line to each client takes there and back, GAME.md 10.3, so a player on a slow one
## is warned of it: in their own corner of the HUD, and beside their name in the running order on
## every screen, the host's included. The host knocks on each client twice a second and times the
## answer, and puts the time on the seats that client holds, see [member PlayerSlot.round_trip];
## it goes out with the rest of each player in the snapshot, so every list says the same.
##
## Lives under the [NetSession] at the same place on every machine, as a call from one to the
## other has to.

## Seconds between two knocks, how far a new time moves the one kept towards it, and the round trip,
## in milliseconds, past which a line is too slow to play on without being told so. A tenth of a
## second there and back is already a lot for a game this quick, well before the point where
## pickups taken at speed start to blink out rather than fly, see GAME.md 10.3.
const EVERY := 0.5
const SETTLE := 0.3
const SLOW := 100.0
## Past this an answer is not believed, being more likely made up than that slow.
const MOST := 60000.0
## Seconds since the host last knocked within which it still counts as heard lately, see
## [method heard_lately]: a few knocks' worth, well short of the wait before a connection gone quiet
## is let go of, see [constant NetLine.TIMEOUT_MIN].
const LATELY := 2.0
## Seconds of no knock after which a client of a Steam game takes its host for gone, see
## [method gone_after]: twenty knocks missed in a row, which a line through Steam's relays that only
## stalls for a few seconds does not lose; and the most one frame counts towards it, so a frame this
## machine itself took long over is not counted as the host's.
const STEAM_GONE_AFTER := 10.0
const FRAME_MOST := 0.25

## Each client's round trip in milliseconds, settled over the last few answers.
var _round_trips: Dictionary[int, float] = {}
## When the oldest knock to each client still unanswered went, in microseconds.
var _waiting: Dictionary[int, int] = {}
var _next := 0.0
## At a client: when the host last knocked, in milliseconds since the game started, see
## [method heard_lately]; how long it has not knocked since, in this machine's frames, and whether
## it was taken for gone, see [method _listen].
var _heard := 0
var _quiet := 0.0
var _gone := false


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_forget)


func _process(delta: float) -> void:
	var session := get_parent() as NetSession
	if session == null or multiplayer.multiplayer_peer == null:
		return
	if not session.is_host:
		_listen(session, delta)
		return
	_next -= delta
	if _next > 0.0:
		return
	_next = EVERY
	var now := Time.get_ticks_usec()
	for peer: int in multiplayer.get_peers():
		if not _waiting.has(peer):
			_waiting[peer] = now
		_knock.rpc_id(peer, now)
	_mark_seats(session)


## Milliseconds there and back to [param peer]: what the last answers took, or as long as the
## oldest knock has gone unanswered if that is longer, since a line gone quiet is at least as slow
## as the wait for it.
func round_trip(peer: int) -> float:
	var trip: float = _round_trips.get(peer, 0.0)
	if _waiting.has(peer):
		trip = maxf(trip, (Time.get_ticks_usec() - _waiting[peer]) / 1000.0)
	return trip


## Puts each client's round trip on the seats it holds, and none on the rest: the host's own
## players, and the bots, are at the host.
func _mark_seats(session: NetSession) -> void:
	var match_node := session.match_node
	if match_node == null:
		return
	for slot: PlayerSlot in match_node.slots:
		slot.round_trip = 0.0
	for peer: int in session._peer_slots.held:
		var trip := round_trip(peer)
		for number: int in session._peer_slots.held[peer]:
			var index: int = session._peer_slots.held[peer][number]
			if index < match_node.slots.size():
				match_node.slots[index].round_trip = trip


## Seconds of no knock after which a client takes its host for gone, GAME.md 10.8, see
## [method _listen]: [constant STEAM_GONE_AFTER] in a Steam game's lobby, and off Steam as long as
## the connection's own patience, [constant NetLine.TIMEOUT_MIN], so the watch never lets go of a
## host sooner than the connection itself would have.
static func gone_after() -> float:
	if Store.on() and Store.steam.lobbies.id != 0:
		return STEAM_GONE_AFTER
	return NetLine.TIMEOUT_MIN / 1000.0


## At a client: whether the host has knocked in the last [constant LATELY] seconds. Asked as the
## connection to it goes, it says the host hung up on purpose, rather than the line going quiet:
## the host's game gone, or this machine's connection, GAME.md 10.8, see [HostHandover].
func heard_lately() -> bool:
	return _heard > 0 and Time.get_ticks_msec() - _heard <= int(LATELY * 1000.0)


## At a client: how long the host has not knocked, in this machine's frames as [method _listen]
## counts it, for the player to be told, see [LostHostLine]; nothing once the host is taken for
## gone, the game being handed over, nor before its first knock.
func quiet_for() -> float:
	return _quiet if _heard > 0 and not _gone else 0.0


## At a client, the host's knocks listened for, GAME.md 10.8: none for [method gone_after] seconds
## and the host is taken for gone, crashed, killed or cut off, and the connection to it is put down
## as though it had hung up, for the game to be handed to its next host at once. Left to itself the
## connection only gives up on a host gone quiet after several seconds more, on Steam twenty and
## more, all of them spent driving on in a room nobody runs. Only in a game that would be handed
## over, see [method Net.can_hand_over]: one whose host is a dedicated server keeps the patience of
## its connection, as the game is over for this machine once that goes.
func _listen(session: NetSession, delta: float) -> void:
	if _heard == 0 or _gone:
		return
	_quiet += minf(delta, FRAME_MOST)
	if _quiet < gone_after() or not Net.can_hand_over(session):
		return
	_gone = true
	multiplayer.multiplayer_peer.close()


func _forget(peer: int) -> void:
	_round_trips.erase(peer)
	_waiting.erase(peer)


@rpc("authority", "call_remote", "unreliable")
func _knock(sent: int) -> void:
	_heard = Time.get_ticks_msec()
	_quiet = 0.0
	_answer.rpc_id(1, sent)


@rpc("any_peer", "call_remote", "unreliable")
func _answer(sent: int) -> void:
	var peer := multiplayer.get_remote_sender_id()
	var session := get_parent() as NetSession
	if session != null:
		session.conduct.spoke(peer)
	var trip := (Time.get_ticks_usec() - sent) / 1000.0
	if trip < 0.0 or trip > MOST:
		return
	_round_trips[peer] = lerpf(_round_trips.get(peer, trip), trip, SETTLE)
	_waiting.erase(peer)
