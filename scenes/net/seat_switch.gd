class_name SeatSwitch
extends Node
## Playing or watching, switched from the pause menu in a game online, GAME.md 10.3: on Steam, on
## a LAN or at a dedicated server. A client playing asks the host to watch instead: its karts are
## driven by bots from there, as for somebody who leaves, see [method PeerSeats.vacate], its players
## get up from this machine, and it watches the game. A client watching asks to play, and is seated
## as a player coming back is, in a bot's kart or a free seat, see [method NetSession._seat], or is
## told there is none. Somebody let in to watch without the password the players give is not let
## play by it: they join again as a player. The host's word on both; the host's own players play.
##
## A node of the session, at the same place on every machine, for its calls to find each other.

## On a client: the switch is done, [param watching] as it is now.
signal switched(watching: bool)
## On a client: playing was refused, [param why] one of [enum Refused].
signal refused(why: int)

## Why playing was refused: no seat for it, or a password the players give that a watcher was
## never asked.
enum Refused { FULL, PASSWORD }

## On a client: asked and not answered yet.
var asking := false


func _init() -> void:
	name = "SeatSwitch"


func _ready() -> void:
	session().slot_assigned.connect(_on_seated)


## The switch of [param on]'s session.
static func of(on: NetSession) -> SeatSwitch:
	return on.get_node_or_null("SeatSwitch") as SeatSwitch


func session() -> NetSession:
	return get_parent() as NetSession


## Whether this machine can switch: a client of a game online, connected, the host's own players
## playing as they are.
func offered() -> bool:
	var on := session()
	return on != null and on.is_inside_tree() and not on.is_host and on.anybody_connected()


## Whether this machine is watching now: come to watch, switched to it, or its kart a bot's for
## being left alone, GAME.md 10.8.
func watching() -> bool:
	return session().watching


## On a client playing: asks the host to watch instead.
func watch() -> void:
	if not offered() or watching() or asking:
		return
	asking = true
	_watch_me.rpc_id(1)


## On a client watching: asks the host for a seat to play in.
func play() -> void:
	if not offered() or not watching() or asking:
		return
	asking = true
	_play_me.rpc_id(1)


## At the host: [param peer]'s players all get up, bots driving their karts on, and it watches.
@rpc("any_peer", "call_remote", "reliable")
func _watch_me() -> void:
	var on := session()
	var peer := multiplayer.get_remote_sender_id()
	on.conduct.said(peer)
	if not on.is_host or on._watchers.has(peer):
		return
	var seats := on._peer_slots
	var theirs: Dictionary = seats.held.get(peer, {})
	for number: int in theirs.keys():
		on._empty_seat(peer, number)
	seats.take_all(peer)
	on._watchers[peer] = true
	on._watch(peer)
	_watching_now.rpc_id(peer)


## At a client: its players have got up, and it watches.
@rpc("authority", "call_remote", "reliable")
func _watching_now() -> void:
	var on := session()
	for each: ClientSeat in on.seats.duplicate():
		on._here.stand_up(each, on.match_node)
	on.local_slot = -1
	on.watching = true
	asking = false
	switched.emit(true)


## At the host: [param peer], watching, is seated to play, unless it may not or there is no room.
@rpc("any_peer", "call_remote", "reliable")
func _play_me() -> void:
	var on := session()
	var peer := multiplayer.get_remote_sender_id()
	on.conduct.said(peer)
	if not on.is_host or not on._watchers.has(peer):
		return
	var door := on.door
	if not door.password.is_empty() and not door.watchers_need_password:
		_play_refused.rpc_id(peer, Refused.PASSWORD)
		return
	var benched := on.host_controls._benched.has(peer)
	on.host_controls._benched.erase(peer)
	on._watchers.erase(peer)
	on._watching_here.erase(peer)
	on._seat(peer, false)
	if not (on._peer_slots.held.get(peer, {}) as Dictionary).is_empty():
		return
	# No seat after all: watching as it was.
	if benched:
		on.host_controls._benched[peer] = true
	on._watchers[peer] = true
	on._watch(peer)
	_play_refused.rpc_id(peer, Refused.FULL)


## At a client: the host had no seat for it, or may not give it one.
@rpc("authority", "call_remote", "reliable")
func _play_refused(why: int) -> void:
	asking = false
	refused.emit(why)


## At a client that asked to play: seated, and playing from now on; a kart that was a bot's for
## being left alone is its own again, GAME.md 10.8.
func _on_seated(_index: int) -> void:
	if not asking:
		return
	var on := session()
	asking = false
	on.watching = false
	if on.host_controls.benched:
		on.host_controls.benched = false
		on.host_controls.benched_changed.emit(false)
	switched.emit(false)
