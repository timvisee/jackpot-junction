class_name ReconnectPrompt
extends FormDialog
## The game this machine dropped out of, offered back, GAME.md 10.8, see [ReconnectOffer]: over the
## title as it comes up, see [TitleCards], over Play Online, where a lost Steam game and a handover
## given up land, and over a dedicated server's games for one of its own. The dialogs' pane, "Back
## to the table?" under a round blue sign over a line, and the game on a rain check of the House's
## paper, see [RainCheck]. Reconnect, or a click or a tap on the rain check, joins it again, and its
## host gives the player their own kart back where it still keeps it: a Steam game through its
## lobby, if it is still there, see [SteamJoins]; off Steam where it was joined is asked, with
## everybody in line to host after it, see [HostProbe], a bar easing along and Cancel meanwhile, and
## the first in that order to answer is joined. Nobody answering, the pane says "That game is gone"
## a moment, VOID struck across the rain check, and goes by itself, the offer with it. Not now, Back
## or B put it off: it is asked about no more, and waits on Play Online instead, see
## [RainCheckEntry]; Cancel goes back to the question. Over everything a screen puts up, on a layer
## of its own.

## Put away, offered and answered.
signal put_away

## Over whatever the screen under it puts up, under the handover's dialog and Steam's questions.
const LAYER := 40
## How long each place the game may be is given to answer, in milliseconds, and how long the pane
## says the game is gone before it goes, in seconds.
const PATIENCE := 3000
const GONE_FOR := 1.6
## How much more room the rain check has under it than the rows of a dialog have, before the
## buttons.
const TICKET_ROOM := 16
## How far along the bar eases while the places are asked, see [HostHandover].
const EASE_REACH := 0.9
## What it asks and says, shown through tr().
const QUESTION := "Back to the table?"
const LINE := "You dropped out. Reconnect to pick up where you left off."
const RECONNECTING := "Reconnecting..."
const GONE := "That game is gone"

## The game on its rain check, and the answers.
var ticket: RainCheck
var reconnect_button: Button
var not_now_button: Button
var bar: ProgressBar
## Where a place that answered is joined, and how a Steam game is: the waiting room, and
## [method SteamJoins.join], unless a test says otherwise.
var join_with: Callable = Game.go_to_waiting
var steam_join: Callable

var _record: Dictionary
var _layer: CanvasLayer
var _sign: RoadSign
var _places: Array = []
var _probes: Array[HostProbe] = []
## What had the cursor as it came up, for it to go back to.
var _from: Control
var _going := false
var _gone := false
var _away := false
var _easing: Tween


## Whether the game kept is to be offered over the screen [param on] is: due, see
## [method ReconnectOffer.due], with [param server] for a dedicated server's games, and no friend's
## game on Steam being joined meanwhile.
static func wanted(on: Node, server := "") -> bool:
	if not ReconnectOffer.due(server):
		return false
	var joins := (
		on.get_tree().get_first_node_in_group(&"steam_joins") if on.is_inside_tree() else null
	)
	return joins == null or not bool(joins.call(&"is_joining"))


## The prompt for the game kept, over [param parent] on a layer of its own, waiting for
## [method start]; null for none wanted, see [method wanted].
static func over(parent: Node, server := "") -> ReconnectPrompt:
	if not wanted(parent, server):
		return null
	return made_for(parent, ReconnectOffer.kept())


## The prompt for the game [param record] keeps, see [ReconnectOffer], over [param parent] on a
## layer of its own, waiting for [method start].
static func made_for(parent: Node, record: Dictionary) -> ReconnectPrompt:
	var layer := CanvasLayer.new()
	layer.name = "Reconnect"
	layer.layer = LAYER
	parent.add_child(layer)
	var screen := Control.new()
	screen.name = "Screen"
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)
	var prompt := ReconnectPrompt.new()
	prompt.name = "ReconnectPrompt"
	prompt._layer = layer
	prompt._record = record
	screen.add_child(prompt)
	prompt._build("", "")
	prompt._dress()
	return prompt


## The prompt over [param parent] and up at once, once the screen has put its own cursor where it
## goes, for the screens a drop lands on; null for none wanted.
static func offer_over(parent: Node, server := "") -> ReconnectPrompt:
	var prompt := over(parent, server)
	if prompt != null:
		prompt.start.call_deferred()
	return prompt


## What the game [param record] keeps is called, in the language spoken: whose it is, "Ann's game",
## or for a dedicated server's whose host is not known, the server's.
static func name_of(record: Dictionary) -> String:
	var host := str(record.get("host", ""))
	if host.is_empty() and str(record.get("kind", "")) == ReconnectOffer.SERVER:
		var server := str(record.get("server_name", ""))
		if server.is_empty():
			server = str(record.get("server", ""))
		# TRANSLATORS: A game at a dedicated server whose host is not known, after the server.
		return Lang.t("A game on %s") % server
	return GameList.default_title(host)


## The game on its rain check under the line, a round blue sign before the question, and under them
## Reconnect, in foil, beside Not now.
func _dress() -> void:
	set_title(tr(QUESTION), tr(LINE))
	_column.remove_child(_title)
	var heading := MenuTheme.signed(_title, RoadSign.Kind.QUESTION)
	_sign = heading.get_child(0) as RoadSign
	_column.add_child(heading)
	_column.move_child(heading, 0)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.custom_minimum_size.x = RainCheck.SIZE.x
	ticket = RainCheck.new()
	ticket.name = "RainCheck"
	ticket.show_for(_record)
	ticket.chosen.connect(_reconnect)
	var room := MarginContainer.new()
	room.name = "TicketRoom"
	room.add_theme_constant_override("margin_bottom", TICKET_ROOM)
	room.add_child(ticket)
	_rows.add_child(room)
	bar = add_bar()
	bar.visible = false
	reconnect_button = add_button(tr("Reconnect"), true)
	reconnect_button.name = "Reconnect"
	reconnect_button.pressed.connect(_reconnect)
	not_now_button = add_button(tr("Not now"))
	not_now_button.name = "NotNow"
	not_now_button.pressed.connect(_not_now)


func _notification(what: int) -> void:
	ScreenReader.dialog(self, what)


## Up, the cursor on Reconnect.
func start() -> void:
	if not is_inside_tree() or _away:
		return
	_from = get_viewport().gui_get_focus_owner()
	open(reconnect_button)
	var more := ScreenReader.line(PackedStringArray([_line.text, ticket.read_out()]))
	ScreenReader.name(self, _title.text, more)


## The game the prompt offers, see [ReconnectOffer].
func record() -> Dictionary:
	return _record


## Whether its places are being asked just now.
func is_knocking() -> bool:
	return not _probes.is_empty()


## Back or B: Cancel while the places are asked, and Not now otherwise; and the page keys turn no
## tabs under it. Nothing while it says the game is gone, which goes by itself.
func _unhandled_input(event: InputEvent) -> void:
	if not visible or _away:
		return
	var turning := (
		event.is_action_pressed(InputActions.MENU_PAGE_PREV)
		or event.is_action_pressed(InputActions.MENU_PAGE_NEXT)
	)
	if turning:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _gone:
			MenuTheme.back_sound()
			_not_now()


## Reconnect: a Steam game through its lobby, and off Steam its places asked.
func _reconnect() -> void:
	if _going or _gone or _away or is_knocking():
		return
	if str(_record.get("kind", "")) == ReconnectOffer.STEAM:
		_join_steam()
		return
	_places = ReconnectOffer.places(_record)
	for place: Array in _places:
		_probes.append(HostProbe.new(str(place[0]), int(place[1]), PATIENCE))
	set_title(tr(RECONNECTING), _line.text)
	reconnect_button.visible = false
	not_now_button.text = tr("Cancel")
	bar.visible = true
	bar.value = 0.0
	if _easing != null:
		_easing.kill()
	_easing = create_tween()
	_easing.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_easing.tween_property(bar, "value", EASE_REACH, PATIENCE / 1000.0)
	focus(not_now_button)


## The places asked heard: the first in order to answer joined once every one before it has not,
## and with none answering the game is gone.
func _process(_delta: float) -> void:
	if not is_knocking():
		return
	for probe: HostProbe in _probes:
		probe.poll()
	for i: int in _probes.size():
		if _probes[i].reached:
			var place: Array = _places[i]
			_probes.clear()
			_going = true
			bar.value = 1.0
			ReconnectOffer.drop()
			join_with.call(ReconnectOffer.config_at(_record, str(place[0]), int(place[1])))
			return
		if not _probes[i].failed:
			return
	_probes.clear()
	_say_gone()


## A Steam game joined through its lobby, which says on Play Online why not should it be gone.
func _join_steam() -> void:
	_going = true
	ReconnectOffer.drop()
	var lobby := int(_record.get("lobby", 0))
	var watching := bool(_record.get("watching", false))
	if steam_join.is_valid():
		steam_join.call(lobby, watching)
		return
	var joins := get_tree().get_first_node_in_group(&"steam_joins")
	if joins == null or not Store.on():
		_going = false
		_say_gone()
		return
	joins.call(&"join", lobby, watching)


## Not now, or Cancel while the places are asked, which goes back to the question. Not now puts the
## game off, see [method ReconnectOffer.put_off].
func _not_now() -> void:
	if _gone or _away:
		return
	if is_knocking():
		_probes.clear()
		if _easing != null:
			_easing.kill()
		set_title(tr(QUESTION), _line.text)
		bar.visible = false
		reconnect_button.visible = true
		not_now_button.text = tr("Not now")
		focus(reconnect_button)
		return
	ReconnectOffer.put_off()
	_put_away()


## The game is gone: said a moment under the warning diamond, VOID struck across the rain check,
## nothing to press, and the prompt away by itself, the offer forgotten.
func _say_gone() -> void:
	_gone = true
	ReconnectOffer.drop()
	if _easing != null:
		_easing.kill()
	set_title(tr(GONE), "")
	_sign.kind = RoadSign.Kind.WARNING
	ticket.voided = true
	Audio.play_sfx(&"stamp", -6.0, 0.05)
	_line.visible = false
	bar.visible = false
	reconnect_button.visible = false
	not_now_button.visible = false
	CursorHold.take(self)
	ScreenReader.say(self, tr(GONE), true)
	get_tree().create_timer(GONE_FOR, true).timeout.connect(_put_away)


## Put away, the cursor back where it was, and told.
func _put_away() -> void:
	if _away:
		return
	_away = true
	_probes.clear()
	var gone := func() -> void:
		visible = false
		if _from != null and is_instance_valid(_from) and _from.is_visible_in_tree():
			_from.grab_focus()
		put_away.emit()
		if is_instance_valid(_layer):
			_layer.queue_free()
	MenuTheme.put_away(_pane, gone, [_shade])
