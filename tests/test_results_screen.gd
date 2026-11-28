extends GdUnitTestSuite
## The results screen, GAME.md 3.8: everybody ranked by what they banked, each on a row of their
## own with their awards beside them, built like the joker detail pane so the two read as the
## same game.

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const RULES: MatchRules = preload("res://data/match/default.tres")

var _runner: GdUnitSceneRunner


## A test that hosts is on its own connection, and it goes with the test rather than being left
## open for the next one.
func after_test() -> void:
	Net.close()


func _finished_match(karts := 3) -> Match:
	var rules: MatchRules = RULES.duplicate()
	rules.countdown = 0.1
	rules.duration = 60.0
	rules.overtime = false
	rules.max_players = maxi(rules.max_players, karts)
	var match_node: Match = auto_free(MATCH_SCENE.instantiate())
	match_node.rules = rules
	match_node.with_hud = true
	match_node.offer_size = 0
	_runner = scene_runner(match_node)
	var inputs: Array[KartInput] = [PlayerInput.new()]
	for i: int in karts - 1:
		inputs.append(KartInput.new())
	match_node.start(inputs, 31, [], ["Ada", "Grace", "Linus"])
	return match_node


## The podium is held back for a couple of seconds after the whistle, GAME.md 3.8. A test that
## is about what ends up on the screen rather than about the wait skips to the end of it.
func _skip_the_pause(match_node: Match) -> void:
	match_node.hud._podium_wait = 0.0
	await _runner.simulate_frames(2, 17)


## Every label the screen carries, flattened, so a test can ask what it says without walking the
## boxes it is laid out in.
func _texts(node: Node) -> PackedStringArray:
	var found: PackedStringArray = []
	var label := node as Label
	if label != null:
		found.append(label.text)
	for child: Node in node.get_children():
		found.append_array(_texts(child))
	return found


func test_the_screen_ranks_everybody_with_their_score_and_awards() -> void:
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	match_node.slots[1].banked = 900
	match_node.slots[0].banked = 400
	match_node.slots[0].kills = 2
	match_node.slots[0].stats.add(&"crates", 9.0)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	assert_int(match_node.state).is_equal(Match.State.RESULTS)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	assert_bool(screen.visible).is_true()
	# The hand of cards belongs to a match being played, not to one that is over.
	for hand: JokerHand in match_node.hud._hands.values():
		assert_bool(hand.visible).is_false()
	var texts := _texts(screen)
	assert_array(texts).contains([ResultsScreen.TITLE, "Grace", "Ada", "900", "400", "2 kills"])
	# Ranked by what is banked, so the winner's row comes first.
	assert_int(Array(texts).find("Grace")).is_less(Array(texts).find("Ada"))
	# The award for what somebody did most of is on their row, as a chip of its own.
	assert_array(texts).contains(["Demolition Crew", "9 crates broken"])
	# The pane's foil wears the winner's color, the way the joker pane wears the kind's.
	assert_object(screen._style.frame).is_equal(
		Color(match_node.slots[1].color(), MenuTheme.PANE_FRAME)
	)
	# A payout slip, GAME.md 8.1a: paper torn along its top and foot, the winner's line stamped,
	# one page on one bill with the barcode and the small print at its foot, and no pages to turn.
	assert_bool(screen._style.torn).is_true()
	assert_object(screen.find_child("Stamp", true, false)).is_not_null()
	assert_int(screen.bill.page_count()).is_equal(1)
	assert_bool(screen.bill.find_child("Leaf0", true, false).is_ancestor_of(screen._end)).is_true()
	assert_bool(screen._pager.visible).is_false()
	# Three players have their lines at the full size; it is a room of more that has them smaller.
	assert_bool(screen.map_page.compact).is_false()
	assert_int(_name_size(screen)).is_equal(30)


## GAME.md 3.8: past four players the slip's lines are compact, and on a screen too short for them
## all down shows the rest of the page and up goes back to its top, on the keys or a pad; a finger
## dragged on it moves it too, wherever on the bill it is put down, a player's line included, and a
## pad's right stick scrolls it smoothly; and on a touch screen the arrows stand beside it and step
## down it too.
func test_a_room_of_eight_has_compact_lines_that_scroll() -> void:
	var root := get_tree().root
	var scale_was := root.content_scale_factor
	root.content_scale_factor = 3.0
	var match_node := _finished_match(8)
	await _runner.simulate_frames(12, 17)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	assert_bool(screen.map_page.compact).is_true()
	assert_int(screen.map_page.rows.get_child_count()).is_equal(8)
	assert_int(_name_size(screen)).is_equal(SlipPage.COMPACT_NAME)
	await _runner.simulate_frames(3, 17)
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	screen._input(down)
	await await_millis(int(PayoutBill.TURN * 1000.0) + 200)
	assert_int(screen.bill.scrolled()).is_greater(0)
	var up := InputEventAction.new()
	up.action = &"ui_up"
	up.pressed = true
	screen._input(up)
	await await_millis(int(PayoutBill.TURN * 1000.0) + 200)
	assert_int(screen.bill.scrolled()).is_equal(0)
	var line := screen.map_page.rows.get_child(1) as Control
	var at := line.get_global_transform_with_canvas() * (line.size * 0.5)
	var finger := InputEventScreenTouch.new()
	finger.pressed = true
	finger.position = at
	screen.bill._input(finger)
	var drag := InputEventScreenDrag.new()
	drag.position = at + Vector2(0.0, -120.0)
	drag.relative = Vector2(0.0, -120.0)
	screen.bill._input(drag)
	assert_int(screen.bill.scrolled()).is_greater(0)
	finger.pressed = false
	screen.bill._input(finger)
	# A pad's right stick scrolls it smoothly, as far as it is pushed; resting, not at all.
	screen.bill.scroll_by(-100000)
	screen.bill.scroll_with_stick(PayoutBill.STICK_REST * 0.5, 0.5)
	assert_int(screen.bill.scrolled()).is_equal(0)
	screen.bill.scroll_with_stick(1.0, 0.04)
	var pushed := screen.bill.scrolled()
	assert_int(pushed).is_equal(roundi(PayoutBill.STICK_RATE * 0.04))
	screen.bill.scroll_with_stick(0.6, 0.04)
	assert_int(screen.bill.scrolled() - pushed).is_between(1, pushed - 1)
	screen.bill.scroll_with_stick(-1.0, 1.0)
	assert_int(screen.bill.scrolled()).is_equal(0)
	# On a touch screen the arrows stand beside a bill that does not fit, one page and all, and
	# step down it a screen at a time.
	var was_touch := TouchInput.enabled
	TouchInput.enabled = true
	assert_int(screen.bill.page_count()).is_equal(1)
	screen.bill.scroll_by(-100000)
	await _runner.simulate_frames(2, 17)
	assert_bool(screen._pager.visible).is_true()
	assert_bool(screen._pager.on.disabled).is_false()
	assert_bool(screen._pager.back.disabled).is_true()
	screen._pager.on.pressed.emit()
	await await_millis(int(PayoutBill.TURN * 1000.0) + 200)
	assert_int(screen.bill.scrolled()).is_greater(0)
	await _runner.simulate_frames(2, 17)
	assert_bool(screen._pager.back.disabled).is_false()
	TouchInput.enabled = was_touch
	root.content_scale_factor = scale_was


## GAME.md 3.8: on a short screen, a phone's under a big UI scale, the slip of a small room is
## printed short too: its lines compact and its podium smaller, so more than two lines fit.
func test_a_short_screen_prints_the_slip_short() -> void:
	var root := get_tree().root
	var scale_was := root.content_scale_factor
	root.content_scale_factor = 3.0
	var match_node := _finished_match(3)
	await _runner.simulate_frames(12, 17)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	assert_bool(screen.short_screen()).is_true()
	assert_bool(screen.map_page.compact).is_true()
	assert_int(_name_size(screen)).is_equal(SlipPage.COMPACT_NAME)
	assert_float(screen.map_page.podium.custom_minimum_size.y).is_equal_approx(
		ResultsPodium.SIZE.y * SlipPage.SHORT_PODIUM, 0.5
	)
	root.content_scale_factor = scale_was


## On a screen too narrow for the players' corners beside the slip, as a handheld's under its UI
## scale is, they go while it is up, rather than standing half under it, and come back once it goes.
func test_a_narrow_screen_clears_the_corners_off_the_slip() -> void:
	var root := get_tree().root
	var scale_was := root.content_scale_factor
	root.content_scale_factor = 3.0
	var match_node := _finished_match(2)
	await _runner.simulate_frames(12, 17)
	var corner := match_node.hud.get_node("Block0") as Control
	assert_bool(corner.visible).is_true()
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	assert_bool(screen.visible).is_true()
	assert_bool(corner.get_global_rect().intersects(screen.paper_column())).is_true()
	assert_bool(corner.visible).is_false()
	screen.visible = false
	assert_bool(corner.visible).is_true()
	root.content_scale_factor = scale_was


## The size the first line's name is written at.
func _name_size(screen: ResultsScreen) -> int:
	var line := screen.map_page.rows.get_child(0).get_child(0).get_child(0)
	return (line.find_child("Name", true, false) as Label).get_theme_font_size("font_size")


## The same screen filled in twice says the same thing, which is what a client does every time
## the host repeats that the match is over.
func test_filling_the_screen_in_again_does_not_double_it_up() -> void:
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	var before := _texts(screen).size()
	screen.fill_in()
	assert_int(_texts(screen).size()).is_equal(before)


## GAME.md 3.8: the top three stand on a podium, the winner on the tallest step in the middle,
## which is where the photo finish's lamps are aimed.
func test_the_top_three_stand_on_the_podium() -> void:
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	match_node.slots[1].banked = 900
	match_node.slots[0].banked = 400
	match_node.slots[2].banked = 100
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var podium: ResultsPodium = match_node.hud._results.map_page.podium
	assert_bool(podium.visible).is_true()
	assert_int(podium._karts.size()).is_equal(3)
	# The winner is in the middle on the tallest step, and the steps come down from there.
	assert_float(podium._karts[0].position.x).is_equal(0.0)
	assert_float(podium._karts[0].position.y).is_greater(podium._karts[1].position.y)
	assert_float(podium._karts[1].position.y).is_greater(podium._karts[2].position.y)
	# And second and third stand on opposite sides of the winner.
	assert_float(podium._karts[1].position.x * podium._karts[2].position.x).is_less(0.0)
	var backdrop: PhotoBackdrop = match_node.hud._results.map_page.photo.find_child(
		"Backdrop", true, false
	)
	assert_float(backdrop.aim().x).is_equal_approx(0.5, 0.02)
	# They turn on the spot, so the karts are looked at rather than merely listed.
	var facing := podium._karts[0].rotation.y
	await _runner.simulate_frames(20, 17)
	assert_float(podium._karts[0].rotation.y).is_not_equal(facing)


## A match of two has two on the podium rather than an empty step, the two of them in the middle
## of the picture and so the winner to one side of it, where the photo finish's lamps are aimed;
## and filling the screen in twice does not stack a second podium on the first.
func test_the_podium_only_holds_who_is_there() -> void:
	var rules: MatchRules = RULES.duplicate()
	rules.countdown = 0.1
	rules.duration = 60.0
	rules.overtime = false
	var match_node: Match = auto_free(MATCH_SCENE.instantiate())
	match_node.rules = rules
	match_node.with_hud = true
	match_node.offer_size = 0
	_runner = scene_runner(match_node)
	var inputs: Array[KartInput] = [KartInput.new(), KartInput.new()]
	match_node.start(inputs, 31)
	await _runner.simulate_frames(12, 17)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var podium: ResultsPodium = match_node.hud._results.map_page.podium
	assert_int(podium._karts.size()).is_equal(2)
	assert_float(podium.winner_at().x).is_greater(0.55)
	var backdrop: PhotoBackdrop = match_node.hud._results.map_page.photo.find_child(
		"Backdrop", true, false
	)
	assert_float(backdrop.aim().x).is_greater(0.55)
	match_node.hud._results.fill_in()
	assert_int(podium._karts.size()).is_equal(2)


## GAME.md 3.8: the whistle is not the podium. The karts roll to a halt and the rig swings onto
## the winner first, and the screen comes up into a quieter room a couple of seconds later.
func test_the_podium_waits_for_the_whistle_to_finish() -> void:
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	var hud := match_node.hud
	assert_int(match_node.state).is_equal(Match.State.RESULTS)
	assert_bool(hud._results.visible).is_false()
	assert_bool(hud._podium_pending).is_true()
	# The cards are still the player's while the karts are still rolling.
	for hand: JokerHand in hud._hands.values():
		assert_bool(hand.visible).is_true()
	await _skip_the_pause(match_node)
	assert_bool(hud._results.visible).is_true()
	for hand: JokerHand in hud._hands.values():
		assert_bool(hand.visible).is_false()
	# And the music steps back under it.
	assert_float(Audio._duck_target).is_equal_approx(Audio.PODIUM_DUCK_DB, 0.001)
	Audio.duck_music(false)


## GAME.md 3.8: the podium comes up on its own, so it hands the cursor to Rematch rather than
## leaving a pad holder hunting for a button.
func test_the_podium_points_at_the_rematch_button() -> void:
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	assert_object(screen._rematch.get_viewport().gui_get_focus_owner()).is_equal(screen._rematch)


## A quick match's podium goes back to the lobby as well as to a rematch or the title, GAME.md 3.8.
## The host of an online one takes everybody back to the waiting room with it, and the cursor
## starts there, since that is where a room of people wanting another go goes next; on one machine
## it starts on Rematch, and Back to lobby is beside it.
func test_a_quick_match_goes_back_to_the_lobby() -> void:
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	var session := Net.open(match_node)
	assert_int(session.host(preload("res://tests/free_ports.gd").take())).is_equal(OK)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	assert_bool(screen._lobby.visible).is_true()
	assert_object(screen._lobby.get_viewport().gui_get_focus_owner()).is_equal(screen._lobby)
	Net.close()
	screen.fill_in()
	assert_bool(screen._lobby.visible).is_true()
	assert_bool(screen._rematch.visible).is_true()
	assert_object(screen._lobby.get_viewport().gui_get_focus_owner()).is_equal(screen._rematch)


## GAME.md 3.8: the player's own line carries the little license too, once they hold one, and it
## holds up their own card as the title does, the story's marks and all.
func test_the_slip_holds_up_the_players_own_license() -> void:
	var kept := Game.settings.profile
	Game.settings.profile = Profile.new()
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	(match_node.slots[0].input as PlayerInput).seat = 0
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	var mine := func() -> Button:
		for button: Node in screen.find_children("License", "Button", true, false):
			if (button as Button).tooltip_text == "Ada's license":
				return button
		return null
	assert_object(mine.call()).is_null()
	Game.settings.license_number = "JJ-100001"
	screen.fill_in()
	var license: Button = mine.call()
	assert_object(license).is_not_null()
	license.pressed.emit()
	var view := get_tree().root.find_child("LicenseView", true, false) as LicenseView
	assert_object(view).is_not_null()
	assert_str(view.card.number).is_equal("JJ-100001")
	assert_bool(view.card.bot).is_false()
	view.get_parent().free()
	Game.settings.profile = kept


## GAME.md 8.9: on a pad the cursor reaches the pins of the nearest bets on the program's page, up
## from the ways on under the bill, marked as a button is; up and down go between them, past the
## ends back to the ways on, and left too; and accept pins as a click does.
func test_a_pad_reaches_the_slips_pins() -> void:
	var settings_were := Game.settings
	Game.settings = Settings.new()
	Game.settings.path = "user://test_slip_pins.cfg"
	var profile := Game.settings.profile
	profile.loyalty.welcomed = true
	profile.loyalty.win(&"slip_road")
	var open := LoyaltyList.open_bets(profile)
	var match_node := _finished_match()
	await _runner.simulate_frames(12, 17)
	match_node.time_left = 0.02
	await _runner.simulate_frames(10, 17)
	await _skip_the_pause(match_node)
	var screen: ResultsScreen = match_node.hud._results
	var report: Array[Dictionary] = [
		{"profile": profile, "name": "Ann", "won": [], "kit": [], "nearer": [open[0], open[1]]}
	]
	var page := LoyaltySlipPage.create()
	page.fill(report)
	screen.loyalty_page = page
	screen.bill.set_pages([page] as Array[Control], screen._end)
	await _runner.simulate_frames(4, 17)
	var pins := page.pins()
	assert_int(pins.size()).is_equal(2)
	# Marked by its own drawing, with no box of a button's round it.
	for look: StringName in [&"focus", &"hover", &"pressed", &"normal"]:
		assert_bool(pins[0].get_theme_stylebox(look) is StyleBoxEmpty).is_true()
	var foot := get_viewport().gui_get_focus_owner()
	assert_bool(foot in [screen._rematch, screen._lobby, screen._quit]).is_true()
	var up := InputEventAction.new()
	up.action = &"ui_up"
	up.pressed = true
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	screen._input(up)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(pins[1])
	screen._input(up)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(pins[0])
	screen._input(down)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(pins[1])
	screen._input(down)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(foot)
	screen._input(up)
	pins[1].pressed.emit()
	assert_str(String(profile.loyalty.pinned)).is_equal(String(open[1].id))
	var left := InputEventAction.new()
	left.action = &"ui_left"
	left.pressed = true
	screen._input(left)
	assert_object(get_viewport().gui_get_focus_owner()).is_same(foot)
	Settings.remove_files(Game.settings.path)
	Game.settings = settings_were
