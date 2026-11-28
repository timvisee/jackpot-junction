class_name SeatSwitchButton
extends Node
## The pause menu's way between playing and watching in a game online, GAME.md 3.8 and 10.3, see
## [SeatSwitch]: Watch instead for a client playing, on Steam, on a LAN or at a dedicated server,
## and Play for one watching; not at the host, whose players play its game. Watching from the
## middle of a map asks first, a bot driving the kart for the rest of it; playing is asked of the
## host, the button waiting meanwhile, and a refusal is said on it for a moment. Either way done,
## the menu is put away for the game to be seen.

## The button's words, shown through tr(): playing, watching, asking the host, and why it said no.
const WATCH := "Watch instead"
const PLAY := "Play instead"
const WAITING := "Asking the host..."
const FULL := "No seat free"
const LOCKED := "Join again as a player to play"
## What watching from the middle of a map asks first, shown through tr().
const WATCH_SURE := "Watch instead?"
const WATCH_LINE := "A bot drives your kart for the rest of the map. Play again from here."
const WATCH_YES := "Watch"
const WATCH_NO := "Stay"
## How long a refusal is said on the button, in seconds.
const SAID_FOR := 2.5

var button: Button
var _menu: PauseMenu
## The switch whose word it heeds, see [method _heed]: the session's, which a game handed to
## another host replaces.
var _heard: SeatSwitch
var _said := ""
var _said_left := 0.0


## The button, among [param buttons] of [param menu], below Manage players.
static func add_to(menu: PauseMenu, buttons: Container) -> SeatSwitchButton:
	var switch := SeatSwitchButton.new()
	switch.name = "SeatSwitchButton"
	switch._menu = menu
	switch.button = MenuTheme.button(Lang.t(WATCH))
	switch.button.name = "SeatSwitch"
	switch.button.visible = false
	switch.button.pressed.connect(switch._on_pressed)
	buttons.add_child(switch.button)
	menu.add_child(switch)
	return switch


func _switch() -> SeatSwitch:
	return SeatSwitch.of(_menu.session) if _menu.session != null else null


func _process(delta: float) -> void:
	var switch := _switch()
	_heed(switch)
	button.visible = switch != null and switch.offered()
	if not button.visible:
		return
	_said_left = maxf(_said_left - delta, 0.0)
	var words := PLAY if switch.watching() else WATCH
	if switch.asking:
		words = WAITING
	elif _said_left > 0.0:
		words = _said
	button.text = tr(words)
	button.disabled = switch.asking or _said_left > 0.0


## Hears [param switch] say it is done or refused, and no longer the one before it.
func _heed(switch: SeatSwitch) -> void:
	if switch == _heard:
		return
	if is_instance_valid(_heard):
		_heard.switched.disconnect(_on_switched)
		_heard.refused.disconnect(_on_refused)
	_heard = switch
	if switch != null:
		switch.switched.connect(_on_switched)
		switch.refused.connect(_on_refused)


func _on_pressed() -> void:
	var switch := _switch()
	if switch == null or switch.asking:
		return
	if switch.watching():
		switch.play()
	elif _in_a_map():
		var words: Array[String] = [tr(WATCH_SURE), tr(WATCH_LINE), tr(WATCH_YES), tr(WATCH_NO)]
		_menu.ask(words, switch.watch, button)
	else:
		switch.watch()


## Whether a map is being played here rather than the lobby, where watching costs nothing: asked
## of the match, as a client come to watch is never told it is in the arena.
func _in_a_map() -> bool:
	var played := _menu.session.match_node
	return played != null and played.state != Match.State.LOBBY


## Playing or watching now: the menu put away, for the game to be seen as it now is.
func _on_switched(_watching: bool) -> void:
	_menu.set_paused(false)


func _on_refused(why: int) -> void:
	_said = FULL if why == SeatSwitch.Refused.FULL else LOCKED
	_said_left = SAID_FOR
