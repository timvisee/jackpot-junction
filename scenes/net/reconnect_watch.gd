class_name ReconnectWatch
extends Node
## Keeps the game this machine plays at another's, for the menus to offer it back after a drop,
## GAME.md 10.8, see [ReconnectOffer]: as the host lets it in to each room, a moment after the first
## for the host's name, which comes a moment later, and again every [constant STAMP_EVERY] seconds
## while it plays there. As the session goes it is kept from then on if the connection was lost, the
## game is being handed to a new host, or the whole game is quitting, its window closed with its
## cross or Alt+F4, see [method Game.is_quitting]; and forgotten if this machine left on purpose:
## Back to title, the game over, shown out, or Leave on the handover's dialog. A crash or a kill
## leaves it as it was last kept, which is the drop the game started again offers back. A machine
## hosting a game of its own forgets it too. Made by [Game] from its path, so nothing it names is
## compiled with the autoloads, and kept across scenes.

## How often the game played is kept again, and how soon after it was first, in seconds.
const STAMP_EVERY := 300.0
const FIRST_STAMP := 5.0

## Whether the session watched is the one [Net] holds, unless a test hands it one.
var follows_net := true

## The session watched, by its instance; whether the game it plays has been kept, whether its
## connection was lost, and whether it hosts.
var _watched := 0
var _kept := false
var _lost := false
var _hosting := false
var _stamp_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if follows_net:
		var now := Net.session.get_instance_id() if Net.session != null else 0
		if now != _watched:
			watch(Net.session)
	var session := instance_from_id(_watched) as NetSession if _watched != 0 else null
	if session == null:
		return
	if session.is_host and not _hosting:
		# This machine hosts now: whatever it dropped out of before is behind it.
		_hosting = true
		if not session.dedicated:
			ReconnectOffer.drop()
	if not _kept or _lost:
		return
	_stamp_left -= delta
	if _stamp_left <= 0.0:
		_stamp_left = STAMP_EVERY
		ReconnectOffer.keep(session, Game.pending_config)


## Watches [param session], or nothing.
func watch(session: NetSession) -> void:
	_watched = session.get_instance_id() if session != null else 0
	_kept = false
	_lost = false
	_hosting = false
	if session == null:
		return
	session.rules_applied.connect(_let_in.bind(session))
	session.disconnected.connect(_on_lost.bind(session))
	session.tree_exiting.connect(_closing.bind(session))


## The host has let [param session] into a room: the game kept, from now.
func _let_in(session: NetSession) -> void:
	if session.get_instance_id() != _watched or session.is_host:
		return
	_kept = true
	_stamp_left = FIRST_STAMP
	ReconnectOffer.keep(session, Game.pending_config)


func _on_lost(session: NetSession) -> void:
	if session.get_instance_id() == _watched:
		_lost = true


## [param session] is closing: the game it played kept from now on after a drop or with the window
## closed, or forgotten after a clean leave.
func _closing(session: NetSession) -> void:
	if session.get_instance_id() != _watched:
		return
	_watched = 0
	# Kept as it was last when the whole tree goes down without the session closed first.
	if not _kept or not is_inside_tree():
		return
	_kept = false
	var handover := get_tree().get_first_node_in_group(&"host_handover")
	var handing := handover != null and bool(handover.call(&"is_handing_over"))
	if not _lost and not handing and not Game.is_quitting():
		ReconnectOffer.drop()
		return
	ReconnectOffer.keep(session, Game.pending_config)
	# Leave on the handover's dialog is leaving on purpose.
	var leave: Variant = handover.get("leave_button") if handing else null
	if leave is Button and not (leave as Button).pressed.is_connected(_left):
		(leave as Button).pressed.connect(_left)


func _left() -> void:
	ReconnectOffer.drop()
