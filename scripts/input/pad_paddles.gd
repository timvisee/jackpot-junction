class_name PadPaddles
extends RefCounted
## The buttons behind a pad, read by the engine itself rather than through Steam Input, GAME.md 8.3:
## each repeats the face button Steam's layout gives it, see [constant SteamActions.FOUR_BACK], so
## a thumb never leaves its stick to fire or to open the jokers, with Steam or without it. The
## Steam Controller of 2026 has four, read so since Godot 4.8, and so have an Xbox Elite pad and a
## DualSense Edge: the upper two A and Y, the lower two X and B, the right hand's first.
##
## A paddle bound to something of its own in the controls keeps to that, and is not repeated; nor
## is one pressed while a rebind is listening, see [member held_by], so it can be bound.

## Each paddle, as the engine numbers SDL's, and the face button it repeats: the right upper, the
## left upper, the right lower and the left lower.
const REPEATS: Dictionary[JoyButton, JoyButton] = {
	JOY_BUTTON_PADDLE1: JOY_BUTTON_A,
	JOY_BUTTON_PADDLE2: JOY_BUTTON_Y,
	JOY_BUTTON_PADDLE3: JOY_BUTTON_X,
	JOY_BUTTON_PADDLE4: JOY_BUTTON_B,
}

## A rebind listening for the next press, which takes a paddle's as the paddle's; null for none.
static var held_by: Node


## The press of a face button [param event] stands in for, when it is a paddle's that nothing is
## bound to; otherwise null.
static func stand_in(event: InputEvent) -> InputEventJoypadButton:
	var paddle := event as InputEventJoypadButton
	if paddle == null or not REPEATS.has(paddle.button_index):
		return null
	if is_instance_valid(held_by) and held_by.is_inside_tree():
		return null
	for action: StringName in InputMap.get_actions():
		if InputMap.action_has_event(action, paddle) or InputMap.event_is_action(paddle, action):
			return null
	var face := paddle.duplicate() as InputEventJoypadButton
	face.button_index = REPEATS[paddle.button_index]
	return face
