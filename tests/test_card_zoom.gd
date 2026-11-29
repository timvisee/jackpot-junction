extends GdUnitTestSuite
## A card of the catalog held up large, GAME.md 8.8, see [CardZoom]: A held on a card face up, or
## the mouse or a finger held down on it, flies it up off its place large over the dialog until let
## go, and back down onto it.

const PATH := "user://test_card_zoom.cfg"

var _settings_were: Settings
var _holder: Control
var _finger_was := -1


func before_test() -> void:
	_settings_were = Game.settings
	Game.settings = Settings.new()
	Game.settings.path = PATH
	Game.settings.load_from_disk()
	Game.settings.profile.catalog.take_joker(&"payday")
	Game.settings.profile.catalog.take_joker(&"vulture")
	_holder = Control.new()
	add_child(_holder)
	_finger_was = TouchScroll.mouse_finger
	TouchScroll.mouse_finger = 0


func after_test() -> void:
	TouchScroll.mouse_finger = _finger_was
	if is_instance_valid(_holder):
		remove_child(_holder)
		_holder.free()
	Settings.remove_files(PATH)
	Game.settings = _settings_were


func _open() -> CatalogDialog:
	var dialog := CatalogDialog.open(_holder)
	await get_tree().process_frame
	await get_tree().process_frame
	return dialog


func _accept(down: bool) -> InputEventAction:
	var press := InputEventAction.new()
	press.action = &"ui_accept"
	press.pressed = down
	return press


func _click(at: Vector2, down: bool) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	click.position = at
	click.global_position = at
	return click


func _held() -> void:
	await get_tree().create_timer(CardZoom.HOLD + 0.15).timeout


## A held on a card face up brings it up large over the dialog once held a moment, and letting go
## puts it away; a press let go sooner brings nothing up.
func test_holding_a_on_a_card_holds_it_up_large() -> void:
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	dialog.cell_of(&"payday").grab_focus()
	zoom._input(_accept(true))
	await get_tree().process_frame
	zoom._input(_accept(false))
	await _held()
	assert_object(zoom.shown).is_null()
	zoom._input(_accept(true))
	await _held()
	assert_object(zoom.shown).is_not_null()
	assert_float(zoom.shown.size.y).is_greater(JokerCard.SIZE.y * 1.5)
	assert_bool(zoom.card is JokerCard).is_true()
	zoom._input(_accept(false))
	assert_object(zoom.shown).is_null()


## The cursor moved on while A is held shows the card it comes to.
func test_moving_the_cursor_while_held_shows_the_next_card() -> void:
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	var first := dialog.cell_of(&"payday")
	var second := dialog.cell_of(&"vulture")
	first.grab_focus()
	zoom._input(_accept(true))
	await _held()
	var was := zoom.shown
	second.grab_focus()
	# Emitted before the frame's processing: the next one is after it.
	await get_tree().process_frame
	await get_tree().process_frame
	assert_object(zoom._cell).is_same(second)
	assert_object(zoom.shown).is_not_same(was)
	zoom._input(_accept(false))


## A card face down has nothing to show.
func test_a_card_face_down_shows_nothing() -> void:
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	var down: CatalogCell = null
	for cell: Control in dialog.joker_grid.cells():
		if not (cell as CatalogCell).found:
			down = cell as CatalogCell
			break
	down.grab_focus()
	zoom._input(_accept(true))
	await _held()
	assert_object(zoom.shown).is_null()
	zoom._input(_accept(false))


## The mouse held down on a card brings it up, and let go puts it away; a drag that moves before it
## comes up is scrolling the cards and brings nothing up.
func test_the_mouse_held_on_a_card_holds_it_up() -> void:
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	var at := dialog.cell_of(&"payday").get_global_rect().get_center()
	zoom._input(_click(at, true))
	var drag := InputEventMouseMotion.new()
	drag.position = at + Vector2(0.0, CardZoom.DRIFT * 2.0)
	zoom._input(drag)
	await _held()
	assert_object(zoom.shown).is_null()
	zoom._input(_click(drag.position, false))
	zoom._input(_click(at, true))
	await _held()
	assert_object(zoom.shown).is_not_null()
	zoom._input(_click(at, false))
	assert_object(zoom.shown).is_null()


## On a small screen, or with the UI drawn bigger, the card held up takes more of the dialog.
func test_a_card_is_held_up_bigger_on_a_small_screen() -> void:
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	dialog.cell_of(&"payday").grab_focus()
	zoom._input(_accept(true))
	await _held()
	var plain := zoom.shown.size.y
	zoom._input(_accept(false))
	Game.settings.ui_scale = 1.5
	zoom._input(_accept(true))
	await _held()
	assert_float(zoom.shown.size.y).is_greater(plain * 1.3)
	zoom._input(_accept(false))


## The cards' finger, see [TouchScroll].
static func _finger_of(dialog: CatalogDialog) -> TouchScroll:
	return CardZoom._well_of(dialog.joker_grid).get_node("TouchScroll") as TouchScroll


static func _touch(finger: TouchScroll, at: Vector2, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = down
	touch.position = at
	finger._input(touch)


static func _drag(finger: TouchScroll, at: Vector2, by: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.position = at
	drag.relative = by
	finger._input(drag)


## A finger held on a card brings it up, and the finger is the card's till it is lifted: moving it
## scrolls nothing, and lifting it puts the card away without tapping the card under it. One that
## moves first is scrolling the cards, and brings nothing up.
func test_a_finger_held_on_a_card_holds_it_up() -> void:
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	var finger := _finger_of(dialog)
	var cell := dialog.cell_of(&"payday")
	var at := cell.get_global_rect().get_center()
	_touch(finger, at, true)
	_drag(finger, at + Vector2(0.0, -CardZoom.DRIFT * 2.0), Vector2(0.0, -CardZoom.DRIFT * 2.0))
	await _held()
	assert_object(zoom.shown).is_null()
	_touch(finger, at, false)
	_touch(finger, at, true)
	await _held()
	assert_object(zoom.shown).is_not_null()
	assert_bool(finger.kept).is_true()
	var well := CardZoom._well_of(dialog.joker_grid)
	var was := well.scroll_vertical
	_drag(finger, at + Vector2(0.0, -80.0), Vector2(0.0, -80.0))
	assert_int(well.scroll_vertical).is_equal(was)
	_touch(finger, at, false)
	assert_object(zoom.shown).is_null()
	assert_bool(finger.kept).is_false()


## On a Steam Deck the mouse is a finger, and held on a card it brings it up as one does.
func test_the_mouse_held_on_a_steam_deck_holds_it_up() -> void:
	TouchScroll.mouse_finger = 1
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	var finger := _finger_of(dialog)
	var at := dialog.cell_of(&"payday").get_global_rect().get_center()
	# The zoom leaves the mouse to the cards' finger there.
	zoom._input(_click(at, true))
	finger._input(_click(at, true))
	await _held()
	assert_object(zoom.shown).is_not_null()
	assert_str(zoom.holding).is_equal("finger")
	finger._input(_click(at, false))
	assert_object(zoom.shown).is_null()


## The card flies up off its place, as big as it is there, to the middle at its own size, its place
## left empty meanwhile; and back down onto it when let go, its place shown again once it is there.
func test_the_card_flies_up_off_its_place_and_back() -> void:
	var dialog := await _open()
	var zoom := dialog.get_node("Zoom") as CardZoom
	var cell := dialog.cell_of(&"payday")
	cell.grab_focus()
	zoom._input(_accept(true))
	await get_tree().create_timer(CardZoom.HOLD + 0.03).timeout
	assert_object(zoom.shown).is_not_null()
	assert_bool(cell.lifted).is_true()
	assert_float(zoom.shown.scale.x).is_less(0.9)
	var start := zoom.shown.get_global_rect().get_center()
	assert_float(start.distance_to(cell.get_global_rect().get_center())).is_less(
		start.distance_to(zoom.get_global_rect().get_center())
	)
	await get_tree().create_timer(CardZoom.FLY + 0.1).timeout
	assert_float(zoom.shown.scale.x).is_equal_approx(1.0, 0.001)
	var middle := zoom.shown.get_global_rect().get_center()
	assert_vector(middle).is_equal_approx(zoom.get_global_rect().get_center(), Vector2.ONE)
	zoom._input(_accept(false))
	assert_object(zoom.shown).is_null()
	assert_bool(cell.lifted).is_true()
	await get_tree().create_timer(CardZoom.FLY_BACK + 0.1).timeout
	assert_bool(cell.lifted).is_false()
	assert_object(zoom.get_node_or_null("Shown")).is_null()
