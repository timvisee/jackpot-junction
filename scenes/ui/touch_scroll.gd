class_name TouchScroll
extends Node
## A finger on a touch screen working a list of things that take the cursor, a [ScrollContainer] of
## them, GAME.md 4.2: dragged, it scrolls the list, up and down, or along for a list that only goes
## across, as the kart dialog's rack does, a swipe let go carrying it on a little, slowing;
## and only a tap, a finger let go about where it was put down, picks the thing under it, giving it
## the cursor as a click would. Heard before the list is: without it the first touch of a swipe gave
## the card under it the cursor, which the list then scrolled to keep in sight, and the mouse a
## phone makes of a finger gave every card it passed over the cursor too, so that mouse is left
## alone over the list. A touch screen's fingers are heard wherever they come, a laptop's too; on a
## Steam Deck, whose touch screen Steam hands a game as the mouse, the mouse's left button is a
## finger as well, see [method mouse_is_finger]. Elsewhere the mouse and the keys work the list as
## ever.

## A finger put down on the list at [param at], a point on the screen; moved there; and lifted:
## for whatever a finger held on the list does besides, a card held up large, see [CardZoom].
signal finger_down(at: Vector2)
signal finger_moved(at: Vector2)
signal finger_up

## How far a finger may move, in the interface's units, and still be a tap.
const SLOP := 12.0
## How fast a swipe let go slows, each second, and the slowest it goes on at, in pixels a second.
const FLING_SLOWS := 5.0
const FLING_LEAST := 40.0
## The finger the mouse is, on a Steam Deck: no index a touch screen gives one.
const MOUSE := 1000

## Whether the mouse is a finger on this machine, see [method mouse_is_finger]: -1 until it is
## worked out, then 0 or 1, and set for the tests.
static var mouse_finger := -1

var scroll: ScrollContainer
## Whether the finger on the list is kept by something else till it is lifted, a card held up
## large, see [CardZoom]: it neither scrolls the list nor taps what it was put down on.
var kept := false

## The finger on the list, or -1; where it was put down; and whether it has moved far enough to be
## a drag rather than a tap.
var _finger := -1
var _from := Vector2.ZERO
var _dragged := false
## How fast the list goes on once let go, in pixels a second, and the part of a pixel it has gone
## on and not yet moved.
var _fling := 0.0
var _fling_over := 0.0


## Works [param list] by finger.
static func attach(list: ScrollContainer) -> TouchScroll:
	var made := TouchScroll.new()
	made.name = "TouchScroll"
	made.scroll = list
	list.add_child(made)
	return made


## Whether the mouse's left button is a finger on this machine: on a Steam Deck, whose touch screen
## Steam hands a game as the mouse unless the player has asked for it as a touch screen.
static func mouse_is_finger() -> bool:
	if mouse_finger < 0:
		var deck := OS.get_environment(Game.STEAM_DECK_ENV) == "1"
		mouse_finger = 1 if deck or Store.hardware() == ViewChoices.STEAM_DECK else 0
	return mouse_finger == 1


func _input(event: InputEvent) -> void:
	if scroll == null or not scroll.is_visible_in_tree():
		return
	# Under a dialog that keeps the touches, such as the kart dialog over a room's menu.
	if TouchInput.kept_from(scroll):
		return
	var mouse := event as InputEventMouse
	if mouse != null:
		# The mouse made of a finger, over the list: the finger itself is heard.
		if mouse.device == InputEvent.DEVICE_ID_EMULATION:
			if _finger >= 0 or _over(mouse.position):
				get_viewport().set_input_as_handled()
		elif mouse_is_finger():
			_mouse_as_finger(mouse)
		return
	var touch := event as InputEventScreenTouch
	if touch != null:
		_touched(touch.index, touch.pressed, touch.position)
		return
	var drag := event as InputEventScreenDrag
	if drag != null and drag.index == _finger:
		_moved(drag.position, drag.relative, drag.velocity)


## The finger [param index] put down at [param at] or, not [param down], lifted there: put down on
## the list, it is the list's; lifted where it was put down, it taps what is under it.
func _touched(index: int, down: bool, at: Vector2) -> void:
	if down and _finger < 0 and _over(at):
		_finger = index
		_from = at
		_dragged = false
		_fling = 0.0
		kept = false
		get_viewport().set_input_as_handled()
		finger_down.emit(at)
	elif not down and index == _finger:
		_finger = -1
		get_viewport().set_input_as_handled()
		var was_kept := kept
		kept = false
		finger_up.emit()
		if not _dragged and not was_kept:
			_tap(at)


## The finger on the list moved to [param at], by [param relative] since it was last heard, at
## [param velocity]: past [constant SLOP], a drag scrolling the list.
func _moved(at: Vector2, relative: Vector2, velocity: Vector2) -> void:
	get_viewport().set_input_as_handled()
	finger_moved.emit(at)
	if kept:
		return
	var tall := _scale()
	if not _dragged and at.distance_to(_from) > SLOP * tall:
		_dragged = true
	if _dragged:
		var along := relative.x if _across() else relative.y
		_scrolled(-roundi(along / tall))
		_fling = -(velocity.x if _across() else velocity.y) / tall


## [param mouse] as a finger, on a Steam Deck: its left button put down and lifted, and the mouse
## moved while it is down. Moved with the button up, it points as ever.
func _mouse_as_finger(mouse: InputEventMouse) -> void:
	var button := mouse as InputEventMouseButton
	if button != null:
		if button.button_index == MOUSE_BUTTON_LEFT:
			_touched(MOUSE, button.pressed, button.position)
		return
	var motion := mouse as InputEventMouseMotion
	if motion != null and _finger == MOUSE:
		_moved(motion.position, motion.relative, motion.velocity)


## The list going on after a swipe, slowing, until it is slow enough to stop or a finger has it.
func _process(delta: float) -> void:
	if _finger >= 0 or absf(_fling) < FLING_LEAST:
		_fling = 0.0
		_fling_over = 0.0
		return
	_fling_over += _fling * delta
	var step := roundi(_fling_over)
	_fling_over -= step
	if step != 0 and not _scrolled(step):
		_fling = 0.0
	_fling *= exp(-FLING_SLOWS * delta)


## The thing in the list under [param at], a point on the screen, given the cursor: the deepest one
## that can take it; a button pressed too.
func _tap(at: Vector2) -> void:
	var picked: Control = null
	for each: Node in scroll.find_children("*", "Control", true, false):
		var control := each as Control
		if control.focus_mode == Control.FOCUS_NONE or not control.is_visible_in_tree():
			continue
		var local := control.get_global_transform_with_canvas().affine_inverse() * at
		if Rect2(Vector2.ZERO, control.size).has_point(local):
			picked = control
	if picked == null:
		return
	picked.grab_focus()
	# A button tapped is pressed, as a click would press it.
	var button := picked as BaseButton
	if button != null and not button.disabled:
		button.pressed.emit()


## Whether the list goes across rather than up and down: one that cannot scroll up and down.
func _across() -> bool:
	return scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED


## The list scrolled [param by] pixels its own way; whether it moved, not at its end already.
func _scrolled(by: int) -> bool:
	if _across():
		var was := scroll.scroll_horizontal
		scroll.scroll_horizontal += by
		return scroll.scroll_horizontal != was
	var before := scroll.scroll_vertical
	scroll.scroll_vertical += by
	return scroll.scroll_vertical != before


## Whether [param at], a point on the screen, is on the list.
func _over(at: Vector2) -> bool:
	var local := scroll.get_global_transform_with_canvas().affine_inverse() * at
	return Rect2(Vector2.ZERO, scroll.size).has_point(local)


## How many of the screen's pixels a unit of the list is drawn over.
func _scale() -> float:
	return maxf(scroll.get_global_transform_with_canvas().get_scale().y, 0.001)
