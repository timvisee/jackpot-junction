extends GdUnitTestSuite
## The buttons behind a pad, read without Steam, repeat the face buttons Steam's layout gives them,
## GAME.md 8.3, unless the controls bind one to something of its own or a rebind is listening.

const ACTION := &"test_paddle_action"


func after_test() -> void:
	if InputMap.has_action(ACTION):
		InputMap.erase_action(ACTION)
	PadPaddles.held_by = null


func _paddle(button: JoyButton, pressed := true) -> InputEventJoypadButton:
	var press := InputEventJoypadButton.new()
	press.button_index = button
	press.pressed = pressed
	press.device = 2
	return press


## As Steam's layout has them: the upper two A and Y, the lower two X and B, the right hand's
## first; pressed and let go alike, on the same pad.
func test_each_paddle_repeats_its_face_button() -> void:
	var wanted := {
		JOY_BUTTON_PADDLE1: JOY_BUTTON_A,
		JOY_BUTTON_PADDLE2: JOY_BUTTON_Y,
		JOY_BUTTON_PADDLE3: JOY_BUTTON_X,
		JOY_BUTTON_PADDLE4: JOY_BUTTON_B,
	}
	for paddle: JoyButton in wanted:
		var face := PadPaddles.stand_in(_paddle(paddle))
		assert_int(face.button_index).is_equal(wanted[paddle])
		assert_bool(face.pressed).is_true()
		assert_int(face.device).is_equal(2)
		assert_bool(PadPaddles.stand_in(_paddle(paddle, false)).pressed).is_false()
	for button: JoyButton in SteamActions.FOUR_BACK.values():
		assert_bool(button in wanted.values()).is_true()


func test_other_buttons_and_events_stand_in_for_nothing() -> void:
	assert_object(PadPaddles.stand_in(_paddle(JOY_BUTTON_A))).is_null()
	assert_object(PadPaddles.stand_in(_paddle(JOY_BUTTON_MISC1))).is_null()
	assert_object(PadPaddles.stand_in(InputEventKey.new())).is_null()


## A paddle the player bound keeps to its own binding, and one pressed while a rebind listens is
## left to be bound.
func test_a_bound_or_listened_for_paddle_is_its_own() -> void:
	InputMap.add_action(ACTION)
	InputMap.action_add_event(ACTION, _paddle(JOY_BUTTON_PADDLE3))
	assert_object(PadPaddles.stand_in(_paddle(JOY_BUTTON_PADDLE3))).is_null()
	assert_object(PadPaddles.stand_in(_paddle(JOY_BUTTON_PADDLE1))).is_not_null()
	var listener: Node = auto_free(Node.new())
	add_child(listener)
	PadPaddles.held_by = listener
	assert_object(PadPaddles.stand_in(_paddle(JOY_BUTTON_PADDLE1))).is_null()
	remove_child(listener)
	assert_object(PadPaddles.stand_in(_paddle(JOY_BUTTON_PADDLE1))).is_not_null()
