extends GdUnitTestSuite
## A list of things that take the cursor worked by a finger, GAME.md 4.2, see [TouchScroll]: on a
## touch screen wherever its fingers come from, and on a Steam Deck, whose touch screen Steam hands
## a game as the mouse, by the mouse's left button too.

var _was_touch := false
var _was_finger := -1
var _scroll: ScrollContainer
var _buttons: Array[Button] = []
var _pressed: Array[int] = []
var _finger: TouchScroll


func before_test() -> void:
	_was_touch = TouchInput.enabled
	_was_finger = TouchScroll.mouse_finger
	TouchInput.enabled = false
	_scroll = auto_free(ScrollContainer.new())
	_scroll.size = Vector2(300.0, 200.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(300.0, 0.0)
	_scroll.add_child(column)
	_buttons.clear()
	_pressed.clear()
	for i: int in 20:
		var button := Button.new()
		button.text = str(i)
		button.custom_minimum_size = Vector2(300.0, 60.0)
		button.pressed.connect(func() -> void: _pressed.append(i))
		column.add_child(button)
		_buttons.append(button)
	_finger = TouchScroll.attach(_scroll)
	await await_idle_frame()


func after_test() -> void:
	TouchInput.enabled = _was_touch
	TouchScroll.mouse_finger = _was_finger


## The mouse's left button at [param at], put down or lifted.
func _click(at: Vector2, down: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	click.position = at
	_finger._input(click)


## The mouse moved to [param at] by [param by], its left button held.
func _move(at: Vector2, by: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.relative = by
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	_finger._input(motion)


## On a Steam Deck the mouse is a finger: dragged, it scrolls the list and presses nothing; put down
## and lifted in one place, it presses the button under it.
func test_the_mouse_is_a_finger_on_a_steam_deck() -> void:
	TouchScroll.mouse_finger = 1
	var at := Vector2(150.0, 150.0)
	_click(at, true)
	for step: int in 4:
		at -= Vector2(0.0, 40.0)
		_move(at, Vector2(0.0, -40.0))
	_click(at, false)
	assert_int(_scroll.scroll_vertical).is_greater_equal(150)
	assert_array(_pressed).is_empty()
	var tapped := Vector2(150.0, 30.0)
	_click(tapped, true)
	_click(tapped, false)
	assert_int(_pressed.size()).is_equal(1)
	assert_bool(_buttons[_pressed[0]].has_focus()).is_true()


## Elsewhere the mouse works the list as ever: the finger leaves it alone.
func test_the_mouse_is_the_mouse_elsewhere() -> void:
	TouchScroll.mouse_finger = 0
	var at := Vector2(150.0, 150.0)
	_click(at, true)
	_move(at - Vector2(0.0, 160.0), Vector2(0.0, -160.0))
	_click(at - Vector2(0.0, 160.0), false)
	assert_int(_scroll.scroll_vertical).is_equal(0)
	assert_array(_pressed).is_empty()


## A touch screen's finger scrolls the list without the game being played by touch, as on a laptop
## or a Deck set to hand its touch screen to the game as one.
func test_a_finger_scrolls_off_touch_play_too() -> void:
	TouchScroll.mouse_finger = 0
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = Vector2(150.0, 150.0)
	_finger._input(touch)
	for step: int in 4:
		var drag := InputEventScreenDrag.new()
		drag.position = Vector2(150.0, 150.0 - 40.0 * (step + 1))
		drag.relative = Vector2(0.0, -40.0)
		_finger._input(drag)
	touch.pressed = false
	touch.position = Vector2(150.0, -10.0)
	_finger._input(touch)
	assert_int(_scroll.scroll_vertical).is_greater_equal(150)
	assert_array(_pressed).is_empty()
